import '../../core/network/cove_user_agent.dart';
import 'cloud115_api.dart';
import 'directory_listing_cache.dart';
import 'local_subtitle_matcher.dart';
import 'media_source.dart';
import 'remote_media_connection.dart';
import 'remote_media_state_controller.dart';

class Cloud115MediaSource
    implements MediaSource, MediaPlayedStateSource, DisposableMediaSource {
  Cloud115MediaSource({
    required RemoteMediaConnection connection,
    required RemoteMediaConnectionStore store,
    Cloud115Api? api,
  }) : _api = api ?? Cloud115Api(connection: connection, store: store),
       _ownsApi = api == null,
       _states = RemoteMediaStateController(connectionId: connection.id),
       descriptor = MediaSourceDescriptor(
         id: 'cloud115-${connection.id}',
         name: connection.name,
         kind: MediaSourceKind.remote,
       );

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

  final Cloud115Api _api;
  final bool _ownsApi;
  final RemoteMediaStateController _states;
  final DirectoryListingCache<String, _Cloud115File> _directoryCache =
      DirectoryListingCache<String, _Cloud115File>();
  final Map<String, _Cloud115File> _known = {};
  _Cloud115Listing? _listing;
  bool _disposed = false;

  @override
  final MediaSourceDescriptor descriptor;

  @override
  Future<MediaBrowsePage> browse(MediaBrowseRequest request) async {
    _ensureActive();
    if (request.offset < 0 || request.limit <= 0 || request.limit > 5000) {
      throw const MediaSourceException('无效的 115 页面范围');
    }
    if (request.scope != MediaBrowseScope.children && request.parent != null) {
      throw const MediaSourceException('此列表不能指定目录');
    }
    await _states.load();
    if (request.scope != MediaBrowseScope.children) {
      final values = <MediaResource>[];
      for (final entry in _states.entries) {
        final include = switch (request.scope) {
          MediaBrowseScope.favorites => entry.value.isFavorite,
          MediaBrowseScope.history => entry.value.lastPlayedAt != null,
          MediaBrowseScope.continueWatching => entry.value.hasResume,
          MediaBrowseScope.children => false,
        };
        if (!include) continue;
        final item = _resource(await _file(_ref(entry.key)));
        if (item != null &&
            item.isPlayable &&
            (request.query?.trim().isEmpty != false ||
                item.title.toLowerCase().contains(
                  request.query!.trim().toLowerCase(),
                ))) {
          values.add(item);
        }
      }
      values.sort(
        (a, b) => (b.userState.lastPlayedAt ?? DateTime(1970)).compareTo(
          a.userState.lastPlayedAt ?? DateTime(1970),
        ),
      );
      final start = request.offset.clamp(0, values.length);
      final end = (start + request.limit).clamp(start, values.length);
      return MediaBrowsePage(
        items: values.sublist(start, end),
        total: values.length,
      );
    }
    final parentId = request.parent == null ? '0' : _ownedId(request.parent!);
    final query = request.query?.trim() ?? '';
    if (request.offset == 0 ||
        _listing?.parentId != parentId ||
        _listing?.query != query) {
      _listing = _Cloud115Listing(parentId, query);
    }
    final listing = _listing!;
    await _fill(listing, request.offset + request.limit + 1);
    _ensureActive();
    final start = request.offset.clamp(0, listing.items.length);
    final end = (start + request.limit).clamp(start, listing.items.length);
    return MediaBrowsePage(
      items: listing.items
          .sublist(start, end)
          .map(_resource)
          .whereType<MediaResource>()
          .toList(),
      total: listing.items.length + (listing.complete ? 0 : 1),
    );
  }

  Future<void> _fill(
    _Cloud115Listing listing,
    int target, {
    int pageSize = 200,
  }) async {
    final effectivePageSize = pageSize.clamp(1, 1150);
    while (!listing.complete && listing.items.length < target) {
      final search = listing.query.isNotEmpty;
      final limit = search
          ? (10000 - listing.offset).clamp(0, effectivePageSize)
          : effectivePageSize;
      if (limit == 0) {
        listing.complete = true;
        break;
      }
      final response = await _api.get(
        search ? '/open/ufile/search' : '/open/ufile/files',
        {
          'cid': listing.parentId,
          'limit': '$limit',
          'offset': '${listing.offset}',
          if (search)
            'search_value': String.fromCharCodes(listing.query.runes.take(40)),
          if (!search) ...{
            'show_dir': '1',
            'cur': '1',
            'o': 'file_name',
            'asc': '1',
            'custom_order': '1',
          },
        },
      );
      final raw = response['data'];
      final count = int.tryParse('${response['count']}');
      if (raw is! List || count == null) {
        throw const Cloud115Exception('115 文件列表响应不完整');
      }
      listing.offset += raw.length;
      listing.complete =
          raw.isEmpty ||
          listing.offset >= count ||
          (search && listing.offset >= 10000);
      for (final value in raw) {
        final file = _Cloud115File.fromList(value, search: search);
        if (file == null) throw const Cloud115Exception('115 文件列表响应不完整');
        _known[file.id] = file;
        if (!listing.seenIds.add(file.id)) continue;
        listing.rawFiles.add(file);
        if (_resource(file) != null &&
            (!search ||
                file.name.toLowerCase().contains(
                  listing.query.toLowerCase(),
                ))) {
          listing.items.add(file);
        }
      }
      if (!search && listing.complete) {
        _directoryCache.put(listing.parentId, listing.rawFiles);
      }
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
    _ownedId(resource);
    return null;
  }

  @override
  Future<MediaQueue> queueFor(MediaResourceRef resource) async {
    await _states.load();
    final file = await _file(resource);
    if (file.folder) throw const MediaSourceException('文件夹不能播放');
    final files = await _listDirectoryFiles(file.parentId);
    final items = files
        .map(_resource)
        .whereType<MediaResource>()
        .where((item) => item.isPlayable)
        .toList();
    final index = items.indexWhere((item) => item.ref == resource);
    if (index < 0) throw const MediaSourceException('找不到当前播放文件');
    return MediaQueue(items: items, currentIndex: index);
  }

  @override
  Future<MediaPlayback> resolvePlayback(MediaResourceRef resource) async {
    await _states.load();
    var file = await _file(resource);
    if (file.folder || _resource(file) == null) {
      throw const MediaSourceException('此文件不能播放');
    }
    if (file.pickCode.isEmpty) {
      _known.remove(file.id);
      file = await _file(resource);
      if (file.pickCode.isEmpty) {
        throw const Cloud115Exception('115 未返回文件提取码');
      }
    }
    final uri = _validateDownloadUri(await _api.download(file.pickCode), file.id);
    if (uri == null) {
      throw const Cloud115Exception('115 未返回有效的播放地址');
    }
    var sidecars = (
      subtitles: const <MediaExternalSubtitle>[],
      audio: const <MediaExternalAudio>[],
      danmakuUri: null as Uri?,
    );
    try {
      sidecars = await _sidecars(file.parentId, file.name);
    } on Object {
      // Sibling discovery is optional; the primary download URL remains playable.
    }
    _ensureActive();
    final playbackHeaders = withCovePlayerUserAgent();
    return MediaPlayback(
      resource: resource,
      uri: uri,
      method: MediaPlaybackMethod.direct,
      headers: playbackHeaders,
      resumePosition: _states.stateFor(file.id).resumePosition,
      externalSubtitles: sidecars.subtitles,
      externalAudioTracks: sidecars.audio,
      danmakuUri: sidecars.danmakuUri,
      danmakuHeaders: sidecars.danmakuUri != null ? playbackHeaders : const {},
    );
  }

  Uri? _validateDownloadUri(Object? response, String fileId) {
    final data = response is Map ? response['data'] : null;
    final item = data is Map ? data[fileId] : null;
    final url = item is Map && item['url'] is Map ? item['url']['url'] : null;
    final uri = url is String ? Uri.tryParse(url) : null;
    if (uri == null ||
        !uri.hasAuthority ||
        (uri.scheme != 'https' && uri.scheme != 'http')) {
      return null;
    }
    return uri;
  }

  Future<List<_Cloud115File>> _listDirectoryFiles(String parentId) {
    return _directoryCache.getOrLoad(parentId, () async {
      final listing = _Cloud115Listing(parentId, '');
      await _fill(listing, 1 << 30, pageSize: 1150);
      return listing.rawFiles;
    });
  }

  Future<Uri?> _resolveSiblingUri(_Cloud115File sibling) async {
    try {
      var pickCode = sibling.pickCode;
      if (pickCode.isEmpty) {
        final refreshed = await _file(_ref(sibling.id));
        pickCode = refreshed.pickCode;
      }
      if (pickCode.isEmpty) return null;
      return _validateDownloadUri(await _api.download(pickCode), sibling.id);
    } on Object {
      return null;
    }
  }

  Future<
    ({
      List<MediaExternalSubtitle> subtitles,
      List<MediaExternalAudio> audio,
      Uri? danmakuUri,
    })
  >
  _sidecars(String parentId, String mediaName) async {
    final files = await _listDirectoryFiles(parentId);
    final siblingById = <String, _Cloud115File>{};
    final subtitleCandidates = <LocalSubtitleCandidate>[];
    final audioCandidates = <LocalAudioCandidate>[];
    for (final entry in files) {
      if (entry.folder) continue;
      siblingById[entry.id] = entry;
      final syntheticUri = Uri(scheme: 'cove-115', path: '/${entry.id}');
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

    String idFromSynthetic(Uri uri) => uri.pathSegments.last;

    final subtitles = <MediaExternalSubtitle>[];
    for (final subtitle in matchedSubtitles) {
      final sibling = siblingById[idFromSynthetic(subtitle.uri)];
      if (sibling == null) continue;
      final uri = await _resolveSiblingUri(sibling);
      if (uri == null) continue;
      Uri? companionUri;
      if (subtitle.companionUri != null) {
        final companion = siblingById[idFromSynthetic(subtitle.companionUri!)];
        if (companion != null) {
          companionUri = await _resolveSiblingUri(companion);
        }
      }
      subtitles.add(
        MediaExternalSubtitle(
          uri: uri,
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
      final sibling = siblingById[idFromSynthetic(track.uri)];
      if (sibling == null) continue;
      final uri = await _resolveSiblingUri(sibling);
      if (uri == null) continue;
      audioTracks.add(
        MediaExternalAudio(
          uri: uri,
          label: track.label,
          codec: track.codec,
          language: track.language,
          selectedByDefault: track.selectedByDefault,
        ),
      );
    }

    Uri? danmakuUri;
    if (matchedDanmaku != null) {
      final sibling = siblingById[idFromSynthetic(matchedDanmaku.uri)];
      if (sibling != null) {
        danmakuUri = await _resolveSiblingUri(sibling);
      }
    }

    return (
      subtitles: List<MediaExternalSubtitle>.unmodifiable(subtitles),
      audio: List<MediaExternalAudio>.unmodifiable(audioTracks),
      danmakuUri: danmakuUri,
    );
  }

  @override
  Future<void> setFavorite(
    MediaResourceRef resource, {
    required bool isFavorite,
  }) async {
    final file = await _file(resource);
    if (file.folder) throw const MediaSourceException('不能收藏文件夹');
    await _states.setFavorite(file.id, isFavorite);
  }

  @override
  Future<void> setPlayed(
    MediaResourceRef resource, {
    required bool isPlayed,
  }) async {
    final file = await _file(resource);
    if (file.folder) throw const MediaSourceException('不能设置文件夹的观看状态');
    await _states.setPlayed(file.id, isPlayed);
  }

  @override
  Future<void> recordPlayback(
    MediaResourceRef resource,
    MediaPlaybackProgress progress,
  ) async {
    final file = await _file(resource);
    if (file.folder) throw const MediaSourceException('不能记录文件夹的播放进度');
    await _states.record(file.id, progress);
  }

  Future<_Cloud115File> _file(MediaResourceRef resource) async {
    _ensureActive();
    final id = _ownedId(resource);
    final known = _known[id];
    if (known != null) return known;
    final response = await _api.get('/open/folder/get_info', {'file_id': id});
    final file = _Cloud115File.fromDetail(response['data']);
    if (file == null || file.id != id) {
      throw const Cloud115Exception('115 文件详情响应不完整');
    }
    _known[id] = file;
    return file;
  }

  MediaResource? _resource(_Cloud115File file) {
    final ext = file.name.contains('.')
        ? file.name.split('.').last.toLowerCase()
        : '';
    final kind = file.folder
        ? MediaResourceKind.folder
        : _video.contains(ext)
        ? MediaResourceKind.video
        : _audio.contains(ext)
        ? MediaResourceKind.audio
        : null;
    if (kind == null) return null;
    return MediaResource(
      ref: _ref(file.id),
      title: file.name,
      kind: kind,
      parent: file.parentId == '0' ? null : _ref(file.parentId),
      duration: file.duration > 0 ? Duration(seconds: file.duration) : null,
      userState: _states.stateFor(file.id),
    );
  }

  MediaResourceRef _ref(String id) =>
      MediaResourceRef(sourceId: descriptor.id, resourceId: id);

  String _ownedId(MediaResourceRef ref) {
    if (ref.sourceId != descriptor.id ||
        !RegExp(r'^\d+$').hasMatch(ref.resourceId)) {
      throw const MediaSourceException('无效的 115 文件标识');
    }
    return ref.resourceId;
  }

  void _ensureActive() {
    if (_disposed) throw const MediaSourceException('115 连接已关闭');
  }

  @override
  void dispose() {
    _disposed = true;
    _directoryCache.clear();
    if (_ownsApi) _api.dispose();
  }
}

class _Cloud115Listing {
  _Cloud115Listing(this.parentId, this.query);
  final String parentId;
  final String query;
  final List<_Cloud115File> items = [];
  final List<_Cloud115File> rawFiles = [];
  final Set<String> seenIds = {};
  int offset = 0;
  bool complete = false;
}

class _Cloud115File {
  const _Cloud115File({
    required this.id,
    required this.parentId,
    required this.name,
    required this.folder,
    required this.pickCode,
    required this.duration,
  });

  final String id;
  final String parentId;
  final String name;
  final bool folder;
  final String pickCode;
  final int duration;

  static _Cloud115File? fromList(Object? value, {required bool search}) {
    if (value is! Map) return null;
    final id = '${value[search ? 'file_id' : 'fid'] ?? ''}';
    final parent = '${value[search ? 'parent_id' : 'pid'] ?? ''}';
    final name = value[search ? 'file_name' : 'fn'];
    final category = '${value[search ? 'file_category' : 'fc'] ?? ''}';
    if (!RegExp(r'^\d+$').hasMatch(id) ||
        !RegExp(r'^\d+$').hasMatch(parent) ||
        name is! String ||
        name.isEmpty ||
        (category != '0' && category != '1')) {
      return null;
    }
    return _Cloud115File(
      id: id,
      parentId: parent,
      name: name,
      folder: category == '0',
      pickCode: '${value[search ? 'pick_code' : 'pc'] ?? ''}',
      duration: int.tryParse('${value['play_long']}') ?? 0,
    );
  }

  static _Cloud115File? fromDetail(Object? value) {
    if (value is! Map) return null;
    final paths = value['paths'];
    if (paths is! List) return null;
    final parent = paths.isEmpty
        ? '0'
        : paths.last is Map
        ? '${(paths.last as Map)['file_id'] ?? ''}'
        : '';
    return fromList({
      'file_id': value['file_id'],
      'parent_id': parent,
      'file_name': value['file_name'],
      'file_category': value['file_category'],
      'pick_code': value['pick_code'],
      'play_long': value['play_long'],
    }, search: true);
  }
}
