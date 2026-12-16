import 'dart:async';
import 'dart:collection';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../core/network/cove_http_client.dart';
import '../../core/network/cove_user_agent.dart';
import 'directory_listing_cache.dart';
import 'local_subtitle_matcher.dart';
import 'media_source.dart';
import 'remote_media_connection.dart';
import 'remote_media_state_controller.dart';

class AlistMediaSource
    implements
        MediaSource,
        MediaPlayedStateSource,
        DisposableMediaSource,
        CancellableMediaSource {
  AlistMediaSource({required this.connection, http.Client? client})
    : _root = connection.normalizedAlistRoot,
      _base = Uri.parse(
        connection.endpoint.endsWith('/')
            ? connection.endpoint
            : '${connection.endpoint}/',
      ),
      _token = connection.accessToken,
      _states = RemoteMediaStateController(connectionId: connection.id),
      _client = client ?? CoveNetworkSecurity.createClient(),
      _ownsClient = client == null,
      descriptor = MediaSourceDescriptor(
        id: 'alist-${connection.id}',
        name: connection.name,
        kind: MediaSourceKind.remote,
      ) {
    if (connection.protocol != RemoteMediaProtocol.alist) {
      throw ArgumentError.value(connection.protocol, 'connection');
    }
  }

  static const _pageSize = 200;
  static const _maximumSearchDirectories = 200;
  static const _video = {
    'avi',
    'flv',
    'm4v',
    'mkv',
    'mov',
    'mp4',
    'mpeg',
    'mpg',
    'ts',
    'webm',
    'wmv',
  };
  static const _audio = {
    'aac',
    'alac',
    'flac',
    'm4a',
    'mp3',
    'ogg',
    'opus',
    'wav',
    'wma',
  };

  final RemoteMediaConnection connection;
  final String _root;
  final Uri _base;
  final RemoteMediaStateController _states;
  final http.Client _client;
  final bool _ownsClient;
  final DirectoryListingCache<String, _AlistFile> _directoryCache =
      DirectoryListingCache<String, _AlistFile>();
  final Set<Completer<void>> _pendingAborts = {};
  final Map<String, _AlistFile> _known = {};
  String _token;
  Future<void>? _loginInProgress;
  _AlistListing? _listing;
  bool _disposed = false;

  @override
  final MediaSourceDescriptor descriptor;

  Future<String> authorize({String otpCode = ''}) async {
    if (connection.username.isEmpty) {
      _token = '';
    } else {
      await _login(otpCode);
    }
    return _token;
  }

  Future<void> checkRoot() async {
    await _post('api/fs/list', {
      'path': _root,
      'password': connection.directoryPassword,
      'page': 1,
      'per_page': 1,
      'refresh': false,
    });
  }

  Future<void> _login(String otpCode) async {
    final data = await _post('api/auth/login', {
      'username': connection.username,
      'password': connection.password,
      'otp_code': otpCode,
    }, authenticated: false);
    final token = data['token'];
    if (token is! String || token.isEmpty) {
      throw const MediaSourceException('AList/OpenList 登录响应不完整');
    }
    _token = token;
  }

  Future<Map<String, dynamic>> _post(
    String path,
    Map<String, Object> body, {
    bool authenticated = true,
    bool retry = true,
  }) async {
    _ensureActive();
    final token = _token;
    final abort = Completer<void>();
    final request =
        http.AbortableRequest(
            'POST',
            _base.resolve(path),
            abortTrigger: abort.future,
          )
          ..followRedirects = false
          ..headers.addAll(
            withCovePlayerUserAgent({
              'Content-Type': 'application/json',
              'Client-Id': 'cove-${connection.id}',
              if (authenticated && token.isNotEmpty) 'Authorization': token,
            }),
          )
          ..body = jsonEncode(body);
    http.Response response;
    _pendingAborts.add(abort);
    try {
      response = await http.Response.fromStream(
        await _client.send(request).timeout(const Duration(seconds: 30)),
      ).timeout(const Duration(seconds: 30));
    } on TimeoutException {
      throw const MediaSourceException('AList/OpenList 请求超时');
    } on http.RequestAbortedException {
      throw const MediaSourceException('AList/OpenList 请求已取消');
    } on http.ClientException {
      throw const MediaSourceException('无法连接 AList/OpenList，请检查地址和网络');
    } finally {
      _pendingAborts.remove(abort);
      if (!abort.isCompleted) abort.complete();
    }
    _ensureActive();
    Object? decoded;
    try {
      decoded = jsonDecode(response.body);
    } on FormatException {
      throw MediaSourceException(
        'AList/OpenList 返回无效数据（HTTP ${response.statusCode}）',
      );
    }
    if (decoded is! Map) {
      throw const MediaSourceException('AList/OpenList 返回无效数据');
    }
    final code = decoded['code'];
    if (authenticated &&
        retry &&
        (code == 401 || response.statusCode == 401) &&
        connection.username.isNotEmpty) {
      if (_token == token) {
        final login = _loginInProgress ??= _login('');
        try {
          await login;
        } finally {
          if (identical(_loginInProgress, login)) _loginInProgress = null;
        }
      }
      return _post(path, body, retry: false);
    }
    if (code == 402) {
      throw const MediaSourceException('需要两步验证码，请编辑连接并填写验证码');
    }
    if (code != 200 ||
        response.statusCode < 200 ||
        response.statusCode >= 300) {
      final message = decoded['message'];
      throw MediaSourceException(
        message is String && message.trim().isNotEmpty
            ? 'AList/OpenList：${message.trim()}'
            : 'AList/OpenList 请求失败（${code ?? response.statusCode}）',
      );
    }
    final data = decoded['data'];
    if (data is! Map) {
      throw const MediaSourceException('AList/OpenList 响应不完整');
    }
    return Map<String, dynamic>.from(data);
  }

  @override
  Future<MediaBrowsePage> browse(MediaBrowseRequest request) async {
    _ensureActive();
    if (request.offset < 0 || request.limit <= 0 || request.limit > 5000) {
      throw const MediaSourceException('无效的 AList/OpenList 页面范围');
    }
    if (request.scope != MediaBrowseScope.children && request.parent != null) {
      throw const MediaSourceException('此列表不能指定目录');
    }
    await _states.load();
    final query = request.query?.trim().toLowerCase() ?? '';
    if (request.scope != MediaBrowseScope.children) {
      final items = <MediaResource>[];
      for (final entry in _states.entries) {
        final include = switch (request.scope) {
          MediaBrowseScope.favorites => entry.value.isFavorite,
          MediaBrowseScope.history => entry.value.lastPlayedAt != null,
          MediaBrowseScope.continueWatching => entry.value.hasResume,
          MediaBrowseScope.children => false,
        };
        if (!include) continue;
        if (_root != '/' &&
            entry.key != _root &&
            !entry.key.startsWith('$_root/')) {
          continue;
        }
        final path = _ownedPath(_ref(entry.key));
        final item = _resource(_AlistFile(path, _name(path), false));
        if (item != null && item.title.toLowerCase().contains(query)) {
          items.add(item);
        }
      }
      items.sort(
        (a, b) => (b.userState.lastPlayedAt ?? DateTime(1970)).compareTo(
          a.userState.lastPlayedAt ?? DateTime(1970),
        ),
      );
      return _page(items, request, complete: true);
    }
    final parent = request.parent == null ? _root : _ownedPath(request.parent!);
    if (request.offset == 0 ||
        _listing?.parent != parent ||
        _listing?.query != query) {
      _listing = _AlistListing(parent, query);
    }
    final listing = _listing!;
    await _fill(listing, request.offset + request.limit + 1);
    return _page(listing.items, request, complete: listing.complete);
  }

  MediaBrowsePage _page(
    List<MediaResource> items,
    MediaBrowseRequest request, {
    required bool complete,
  }) {
    final start = request.offset.clamp(0, items.length);
    final end = (start + request.limit).clamp(start, items.length);
    return MediaBrowsePage(
      items: List.unmodifiable(items.sublist(start, end)),
      total: items.length + (complete ? 0 : 1),
    );
  }

  Future<void> _fill(_AlistListing listing, int target) async {
    while (!listing.complete && listing.items.length < target) {
      if (listing.current == null) {
        if (listing.pending.isEmpty) {
          listing.complete = true;
          break;
        }
        if (listing.visited >= _maximumSearchDirectories) {
          throw const MediaSourceException('搜索范围超过 200 个目录，请进入更具体的目录后搜索');
        }
        listing.current = listing.pending.removeFirst();
        listing.visited++;
        listing.page = 1;
        listing.currentRawFiles.clear();
      }
      final parent = listing.current!;
      final data = await _post('api/fs/list', {
        'path': parent,
        'password': connection.directoryPassword,
        'page': listing.page,
        'per_page': _pageSize,
        'refresh': false,
      });
      final total = data['total'];
      final content = data['content'];
      if (total is! num ||
          total < 0 ||
          (content is! List && !(content == null && total == 0))) {
        throw const MediaSourceException('AList/OpenList 文件列表响应不完整');
      }
      final entries = content as List? ?? const [];
      if (entries.isEmpty && (listing.page - 1) * _pageSize < total) {
        throw const MediaSourceException('AList/OpenList 文件列表分页响应不完整');
      }
      for (final value in entries) {
        final file = _AlistFile.fromJson(parent, value);
        if (file == null) {
          throw const MediaSourceException('AList/OpenList 文件信息不完整');
        }
        _known[file.path] = file;
        listing.currentRawFiles.add(file);
        if (listing.query.isNotEmpty && file.folder) {
          listing.pending.add(file.path);
        }
        final item = _resource(file);
        if (item != null && item.title.toLowerCase().contains(listing.query)) {
          listing.items.add(item);
        }
      }
      if (listing.page * _pageSize >= total) {
        if (listing.query.isEmpty) {
          _directoryCache.put(parent, listing.currentRawFiles);
        }
        listing.current = null;
      } else {
        listing.page++;
      }
    }
    if (listing.current == null && listing.pending.isEmpty) {
      listing.complete = true;
    }
  }

  @override
  Future<MediaResourceDetail> detail(MediaResourceRef resource) async {
    await _states.load();
    final item = _resource(await _file(resource));
    if (item == null) throw const MediaSourceException('不支持此文件类型');
    return MediaResourceDetail(resource: item);
  }

  @override
  Future<MediaImage?> imageFor(
    MediaResourceRef resource, {
    required MediaImageKind kind,
  }) async {
    _ownedPath(resource);
    return null;
  }

  @override
  Future<MediaQueue> queueFor(MediaResourceRef resource) async {
    await _states.load();
    final file = await _file(resource);
    if (file.folder) throw const MediaSourceException('文件夹不能播放');
    final files = await _listDirectoryFiles(_parent(file.path));
    final items = files
        .map(_resource)
        .whereType<MediaResource>()
        .where((item) => item.isPlayable)
        .toList();
    final index = items.indexWhere((item) => item.ref == resource);
    if (index < 0) throw const MediaSourceException('找不到当前播放文件');
    return MediaQueue(items: List.unmodifiable(items), currentIndex: index);
  }

  @override
  Future<MediaPlayback> resolvePlayback(MediaResourceRef resource) async {
    await _states.load();
    final path = _ownedPath(resource);
    final parent = _parent(path);
    final data = await _get(path);
    final file = _AlistFile.fromJson(parent, data);
    if (file == null ||
        file.path != path ||
        file.folder ||
        _resource(file) == null) {
      throw const MediaSourceException('此文件不能播放');
    }
    final uri = _validatePlaybackUri(data['raw_url']);
    if (uri == null) {
      throw const MediaSourceException('AList/OpenList 未返回有效的播放地址');
    }
    _known[path] = file;
    final headers = _extractPlaybackHeaders(data['header']);
    var sidecars = (
      subtitles: const <MediaExternalSubtitle>[],
      audio: const <MediaExternalAudio>[],
      danmakuUri: null as Uri?,
      danmakuHeaders: const <String, String>{},
    );
    try {
      sidecars = await _sidecars(parent, file.name);
    } on Object {
      // Sibling discovery is optional; the primary video URL remains playable.
    }
    _ensureActive();
    return MediaPlayback(
      resource: resource,
      uri: uri,
      method: MediaPlaybackMethod.direct,
      headers: headers,
      resumePosition: _states.stateFor(path).resumePosition,
      externalSubtitles: sidecars.subtitles,
      externalAudioTracks: sidecars.audio,
      danmakuUri: sidecars.danmakuUri,
      danmakuHeaders: sidecars.danmakuHeaders,
    );
  }

  Uri? _validatePlaybackUri(Object? value) {
    if (value is! String || value.isEmpty) return null;
    final uri = _base.resolve(value);
    if (!uri.hasAuthority ||
        (uri.scheme != 'http' && uri.scheme != 'https') ||
        uri.userInfo.isNotEmpty) {
      return null;
    }
    return uri;
  }

  Map<String, String> _extractPlaybackHeaders(Object? rawHeaders) {
    final headers = <String, String>{};
    var hasUserAgent = false;
    if (rawHeaders is Map) {
      for (final entry in rawHeaders.entries) {
        final key = '${entry.key}'.trim();
        if (key.isEmpty) continue;
        final value = entry.value;
        String? headerValue;
        if (value is String) {
          headerValue = value.trim();
        } else if (value is List) {
          final joined = value
              .map((item) => '$item'.trim())
              .where((item) => item.isNotEmpty)
              .join(', ');
          if (joined.isNotEmpty) headerValue = joined;
        }
        if (headerValue == null || headerValue.isEmpty) continue;
        if (key.toLowerCase() == 'user-agent') {
          hasUserAgent = true;
        }
        headers[key] = headerValue;
      }
    }
    if (!hasUserAgent) {
      headers['User-Agent'] = covePlayerUserAgent;
    }
    return Map.unmodifiable(headers);
  }

  Future<List<_AlistFile>> _listDirectoryFiles(String parent) {
    return _directoryCache.getOrLoad(parent, () async {
      final files = <_AlistFile>[];
      var page = 1;
      while (true) {
        final data = await _post('api/fs/list', {
          'path': parent,
          'password': connection.directoryPassword,
          'page': page,
          'per_page': _pageSize,
          'refresh': false,
        });
        final total = data['total'];
        final content = data['content'];
        if (total is! num ||
            total < 0 ||
            (content is! List && !(content == null && total == 0))) {
          throw const MediaSourceException('AList/OpenList 文件列表响应不完整');
        }
        final entries = content as List? ?? const [];
        if (entries.isEmpty && (page - 1) * _pageSize < total) {
          throw const MediaSourceException('AList/OpenList 文件列表分页响应不完整');
        }
        for (final value in entries) {
          final entry = _AlistFile.fromJson(parent, value);
          if (entry == null) {
            throw const MediaSourceException('AList/OpenList 文件信息不完整');
          }
          _known[entry.path] = entry;
          files.add(entry);
        }
        if (page * _pageSize >= total) break;
        page++;
      }
      return files;
    });
  }

  Future<({Uri uri, Map<String, String> headers})?> _resolveSidecarUri(
    String siblingPath,
  ) async {
    try {
      final data = await _get(siblingPath);
      final uri = _validatePlaybackUri(data['raw_url']);
      if (uri == null) return null;
      return (uri: uri, headers: _extractPlaybackHeaders(data['header']));
    } on Object {
      return null;
    }
  }

  Future<
    ({
      List<MediaExternalSubtitle> subtitles,
      List<MediaExternalAudio> audio,
      Uri? danmakuUri,
      Map<String, String> danmakuHeaders,
    })
  >
  _sidecars(String parent, String mediaName) async {
    final entries = await _listDirectoryFiles(parent);
    final subtitleCandidates = <LocalSubtitleCandidate>[];
    final audioCandidates = <LocalAudioCandidate>[];
    for (final entry in entries) {
      if (entry.folder) continue;
      final syntheticUri = Uri(scheme: 'cove-alist', path: entry.path);
      subtitleCandidates.add(
        LocalSubtitleCandidate(uri: syntheticUri, name: entry.name),
      );
      audioCandidates.add(
        LocalAudioCandidate(uri: syntheticUri, name: entry.name),
      );
    }
    final matchedSubtitles = matchLocalExternalSubtitles(
      mediaName: mediaName,
      candidates: subtitleCandidates,
    );
    final matchedAudio = matchLocalExternalAudio(
      mediaName: mediaName,
      candidates: audioCandidates,
    );
    final matchedDanmaku = matchLocalExternalDanmaku(
      mediaName: mediaName,
      candidates: subtitleCandidates,
    );

    final subtitles = <MediaExternalSubtitle>[];
    for (final subtitle in matchedSubtitles) {
      final resolved = await _resolveSidecarUri(subtitle.uri.path);
      if (resolved == null) continue;
      Uri? companionUri;
      if (subtitle.companionUri != null) {
        companionUri = (await _resolveSidecarUri(
          subtitle.companionUri!.path,
        ))?.uri;
      }
      subtitles.add(
        MediaExternalSubtitle(
          uri: resolved.uri,
          label: subtitle.label,
          codec: subtitle.codec,
          companionUri: companionUri,
          selectedByDefault: subtitle.selectedByDefault,
          cues: subtitle.cues,
        ),
      );
    }

    final audioTracks = <MediaExternalAudio>[];
    for (final track in matchedAudio) {
      final resolved = await _resolveSidecarUri(track.uri.path);
      if (resolved == null) continue;
      audioTracks.add(
        MediaExternalAudio(
          uri: resolved.uri,
          label: track.label,
          codec: track.codec,
          language: track.language,
          selectedByDefault: track.selectedByDefault,
        ),
      );
    }

    Uri? danmakuUri;
    var danmakuHeaders = const <String, String>{};
    if (matchedDanmaku != null) {
      final resolved = await _resolveSidecarUri(matchedDanmaku.uri.path);
      if (resolved != null) {
        danmakuUri = resolved.uri;
        danmakuHeaders = resolved.headers;
      }
    }

    return (
      subtitles: List<MediaExternalSubtitle>.unmodifiable(subtitles),
      audio: List<MediaExternalAudio>.unmodifiable(audioTracks),
      danmakuUri: danmakuUri,
      danmakuHeaders: danmakuHeaders,
    );
  }

  @override
  Future<void> setFavorite(
    MediaResourceRef resource, {
    required bool isFavorite,
  }) async {
    final file = await _file(resource);
    if (file.folder) throw const MediaSourceException('不能收藏文件夹');
    await _states.setFavorite(file.path, isFavorite);
  }

  @override
  Future<void> setPlayed(
    MediaResourceRef resource, {
    required bool isPlayed,
  }) async {
    final file = await _file(resource);
    if (file.folder) throw const MediaSourceException('不能设置文件夹的观看状态');
    await _states.setPlayed(file.path, isPlayed);
  }

  @override
  Future<void> recordPlayback(
    MediaResourceRef resource,
    MediaPlaybackProgress progress,
  ) async {
    final file = await _file(resource);
    if (file.folder) throw const MediaSourceException('不能记录文件夹的播放进度');
    await _states.record(file.path, progress);
  }

  Future<Map<String, dynamic>> _get(String path) => _post('api/fs/get', {
    'path': path,
    'password': connection.directoryPassword,
  });

  Future<_AlistFile> _file(MediaResourceRef resource) async {
    final path = _ownedPath(resource);
    final known = _known[path];
    if (known != null) return known;
    final file = _AlistFile.fromJson(_parent(path), await _get(path));
    if (file == null || file.path != path) {
      throw const MediaSourceException('AList/OpenList 文件信息不完整');
    }
    return _known[path] = file;
  }

  MediaResource? _resource(_AlistFile file) {
    final dot = file.name.lastIndexOf('.');
    final ext = dot < 0 ? '' : file.name.substring(dot + 1).toLowerCase();
    final kind = file.folder
        ? MediaResourceKind.folder
        : _video.contains(ext)
        ? MediaResourceKind.video
        : _audio.contains(ext)
        ? MediaResourceKind.audio
        : null;
    if (kind == null) return null;
    final parent = _parent(file.path);
    return MediaResource(
      ref: _ref(file.path),
      title: file.name,
      kind: kind,
      parent: parent == _root ? null : _ref(parent),
      userState: _states.stateFor(file.path),
    );
  }

  MediaResourceRef _ref(String path) =>
      MediaResourceRef(sourceId: descriptor.id, resourceId: path);

  String _ownedPath(MediaResourceRef ref) {
    final path = ref.resourceId;
    if (ref.sourceId != descriptor.id ||
        !path.startsWith('/') ||
        path.split('/').any((part) => part == '.' || part == '..') ||
        path.contains('//') ||
        !(_root == '/' || path == _root || path.startsWith('$_root/'))) {
      throw const MediaSourceException('文件不在 AList/OpenList 根目录内');
    }
    return path;
  }

  String _parent(String path) {
    final index = path.lastIndexOf('/');
    return index <= 0 ? '/' : path.substring(0, index);
  }

  String _name(String path) => path.substring(path.lastIndexOf('/') + 1);

  void _ensureActive() {
    if (_disposed) throw const MediaSourceException('AList/OpenList 连接已关闭');
  }

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _directoryCache.clear();
    cancelPendingRequests();
    if (_ownsClient) _client.close();
  }

  @override
  void cancelPendingRequests() {
    for (final abort in _pendingAborts.toList()) {
      if (!abort.isCompleted) abort.complete();
    }
  }
}

class _AlistListing {
  _AlistListing(this.parent, this.query) : pending = Queue.of([parent]);

  final String parent;
  final String query;
  final Queue<String> pending;
  final List<MediaResource> items = [];
  final List<_AlistFile> currentRawFiles = [];
  String? current;
  int page = 1;
  int visited = 0;
  bool complete = false;
}

class _AlistFile {
  const _AlistFile(this.path, this.name, this.folder);

  final String path;
  final String name;
  final bool folder;

  static _AlistFile? fromJson(String parent, Object? value) {
    if (value is! Map) return null;
    final name = value['name'];
    final folder = value['is_dir'];
    if (name is! String ||
        name.isEmpty ||
        name == '.' ||
        name == '..' ||
        name.contains('/') ||
        folder is! bool) {
      return null;
    }
    return _AlistFile(parent == '/' ? '/$name' : '$parent/$name', name, folder);
  }
}
