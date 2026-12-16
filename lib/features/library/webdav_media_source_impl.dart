part of 'webdav_media_source.dart';

class WebDavMediaSource
    implements
        MediaSource,
        MediaPlayedStateSource,
        MediaSubtitlePreferenceSource,
        DisposableMediaSource,
        CancellableMediaSource {
  WebDavMediaSource({
    required RemoteMediaConnection connection,
    WebDavTransport? transport,
    WebDavRangeProxy? proxy,
    LocalMediaStateStore? stateStore,
    LocalSubtitleTextCache? subtitleTextCache,
  }) : connection = connection,
       _root = connection.webDavRoot,
       _transport =
           transport ??
           HttpWebDavTransport(
             root: connection.webDavRoot,
             username: connection.username,
             password: connection.password,
           ),
       _ownsTransport = transport == null,
       _states = RemoteMediaStateController(
         connectionId: connection.id,
         store: stateStore,
       ),
       _subtitleTextCache = subtitleTextCache ?? LocalSubtitleTextCache() {
    if (connection.protocol != RemoteMediaProtocol.webDav) {
      throw ArgumentError.value(connection.protocol, 'connection');
    }
    descriptor = MediaSourceDescriptor(
      id: 'webdav-${connection.id}',
      name: connection.name,
      kind: MediaSourceKind.remote,
    );
    _proxy =
        proxy ??
        WebDavRangeProxy(
          stat: (uri) async {
            final entry = await _transport.stat(uri);
            return WebDavProxyFile(
              name: entry.name,
              size: entry.size ?? -1,
              isDirectory: entry.isDirectory,
            );
          },
          openRead: _transport.openRead,
        );
    _ownsProxy = proxy == null;
  }

  static const _pageLimit = 5000;
  static const _maximumSearchDirectories = 200;
  static const _videoExtensions = {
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
  static const _audioExtensions = {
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
  static const _imageExtensions = {'jpg', 'jpeg', 'png', 'webp'};

  final RemoteMediaConnection connection;
  final Uri _root;
  final WebDavTransport _transport;
  final bool _ownsTransport;
  final RemoteMediaStateController _states;
  final LocalSubtitleTextCache _subtitleTextCache;
  final DirectoryListingCache<Uri, WebDavEntry> _directoryCache =
      DirectoryListingCache<Uri, WebDavEntry>();
  final Map<String, WebDavEntry> _known = {};
  late final WebDavRangeProxy _proxy;
  late final bool _ownsProxy;
  var _disposed = false;
  var _lifecycleGeneration = 0;

  @override
  late final MediaSourceDescriptor descriptor;

  @override
  Future<MediaBrowsePage> browse(MediaBrowseRequest request) async {
    _ensureActive();
    _validateRequest(request);
    await _states.load();
    final resources = switch (request.scope) {
      MediaBrowseScope.children => await _browseChildren(request),
      MediaBrowseScope.favorites => await _stateResources(
        (state) => state.isFavorite,
      ),
      MediaBrowseScope.history => await _stateResources(
        (state) => state.lastPlayedAt != null,
      ),
      MediaBrowseScope.continueWatching => await _stateResources(
        (state) => state.hasResume,
      ),
    };
    _sort(resources, byHistory: request.scope != MediaBrowseScope.children);
    final start = request.offset.clamp(0, resources.length);
    final end = (start + request.limit).clamp(start, resources.length);
    _ensureActive();
    return MediaBrowsePage(
      items: List.unmodifiable(resources.sublist(start, end)),
      total: resources.length,
    );
  }

  Future<List<MediaResource>> _browseChildren(
    MediaBrowseRequest request,
  ) async {
    final parent = request.parent == null ? _root : _ownedUri(request.parent!);
    final query = request.query?.trim().toLowerCase();
    if (query == null || query.isEmpty) {
      if (request.refresh) _directoryCache.invalidate(parent);
      return _listResources(parent);
    }
    final result = <MediaResource>[];
    final pending = <Uri>[parent];
    var directories = 0;
    while (pending.isNotEmpty && directories < _maximumSearchDirectories) {
      final current = pending.removeAt(0);
      directories++;
      if (request.refresh) _directoryCache.invalidate(current);
      for (final resource in await _listResources(current)) {
        if (resource.isContainer) {
          pending.add(Uri.parse(resource.ref.resourceId));
        }
        if (resource.title.toLowerCase().contains(query)) result.add(resource);
        if (result.length >= _pageLimit) return result;
      }
    }
    return result;
  }

  Future<List<WebDavEntry>> _listEntries(Uri directory) =>
      _directoryCache.getOrLoad(directory, () => _transport.list(directory));

  Future<List<MediaResource>> _listResources(Uri directory) async {
    final entries = await _listEntries(directory);
    final resources = <MediaResource>[];
    for (final entry in entries) {
      if (_sameResource(entry.uri, directory)) continue;
      _known[entry.uri.toString()] = entry;
      final resource = _resourceForEntry(entry);
      if (resource != null) resources.add(resource);
    }
    return resources;
  }

  Future<List<MediaResource>> _stateResources(
    bool Function(MediaUserState state) include,
  ) async {
    final result = <MediaResource>[];
    for (final value in _states.entries.where(
      (entry) => include(entry.value),
    )) {
      try {
        final entry =
            _known[value.key] ?? await _transport.stat(_ownedUriRaw(value.key));
        _known[value.key] = entry;
        final resource = _resourceForEntry(entry);
        if (resource != null && resource.isPlayable) result.add(resource);
      } on Object {
        // Stale state remains recoverable if the remote resource returns later.
      }
    }
    return result;
  }

  @override
  Future<MediaResourceDetail> detail(MediaResourceRef resource) async {
    _ensureActive();
    await _states.load();
    final result = await _resource(resource);
    _ensureActive();
    return MediaResourceDetail(resource: result);
  }

  @override
  Future<MediaImage?> imageFor(
    MediaResourceRef resource, {
    required MediaImageKind kind,
  }) async {
    _ensureActive();
    final current = await _entry(resource);
    final directory = current.isDirectory
        ? current.uri
        : current.uri.resolve('.');
    final stem = current.isDirectory ? '' : _stem(current.name).toLowerCase();
    final names = kind == MediaImageKind.primary
        ? {'poster', 'cover', 'folder', if (stem.isNotEmpty) '$stem-poster'}
        : {
            'backdrop',
            'fanart',
            'background',
            if (stem.isNotEmpty) '$stem-fanart',
          };
    final entries = await _listEntries(directory);
    _ensureActive();
    for (final entry in entries) {
      if (entry.isDirectory ||
          !_imageExtensions.contains(_extension(entry.name))) {
        continue;
      }
      if (names.contains(_stem(entry.name).toLowerCase())) {
        return MediaImage(uri: entry.uri, headers: _transport.playbackHeaders);
      }
    }
    return null;
  }

  @override
  Future<MediaQueue> queueFor(MediaResourceRef resource) async {
    _ensureActive();
    final current = await _resource(resource);
    if (!current.isPlayable) {
      throw const MediaSourceException('Only playable files have a queue.');
    }
    final items = await _listResources(
      Uri.parse(current.ref.resourceId).resolve('.'),
    );
    final playable = items.where((entry) => entry.isPlayable).toList();
    _sort(playable);
    final index = playable.indexWhere((entry) => entry.ref == resource);
    if (index < 0) {
      throw const MediaSourceException(
        'The selected remote file is not queued.',
      );
    }
    _ensureActive();
    return MediaQueue(items: List.unmodifiable(playable), currentIndex: index);
  }

  @override
  Future<MediaPlayback> resolvePlayback(MediaResourceRef resource) async {
    _ensureActive();
    final generation = _lifecycleGeneration;
    final leasedUris = <Uri>[];
    final lease = _WebDavPlaybackLease(_proxy, leasedUris);
    try {
      await _states.load();
      final current = await _resource(resource);
      _ensureActive(generation);
      if (!current.isPlayable) {
        throw const MediaSourceException('Folders cannot be played directly.');
      }
      final uri = _ownedUri(resource);
      final primaryUri = _proxy.isSupported ? await _proxy.urlFor(uri) : uri;
      if (_proxy.isSupported) leasedUris.add(primaryUri);
      _ensureActive(generation);
      var sidecars = (
        subtitles: <MediaExternalSubtitle>[],
        audio: <MediaExternalAudio>[],
        danmakuUri: null as Uri?,
      );
      try {
        sidecars = await _sidecars(uri);
      } on Object {
        // Sibling discovery is optional; the primary WebDAV URL remains usable.
      }
      _ensureActive(generation);
      final normalizedSubtitles = await _subtitleTextCache.normalize(
        applyLocalSubtitlePreference(sidecars.subtitles, current.userState),
        bytesLoader: (subtitle) => _transport.readBytes(
          subtitle,
          maximumBytes: LocalSubtitleTextCache.maximumSubtitleBytes,
        ),
      );
      _ensureActive(generation);
      final subtitles = await _proxySubtitles(normalizedSubtitles, leasedUris);
      _ensureActive(generation);
      final audioResult = await _proxyAudioTracks(sidecars.audio, leasedUris);
      _ensureActive(generation);
      Uri? danmakuUri = sidecars.danmakuUri;
      if (danmakuUri != null && _proxy.isSupported && danmakuUri.scheme != 'file') {
        try {
          danmakuUri = await _proxy.urlFor(danmakuUri);
          leasedUris.add(danmakuUri);
        } on Object {
          danmakuUri = sidecars.danmakuUri;
        }
      }
      _ensureActive(generation);
      return MediaPlayback(
        resource: resource,
        uri: primaryUri,
        method: MediaPlaybackMethod.direct,
        headers: _proxy.isSupported ? const {} : _transport.playbackHeaders,
        resumePosition: current.userState.resumePosition,
        externalSubtitles: subtitles,
        externalAudioTracks: audioResult.tracks,
        externalAudioFailures: audioResult.failures,
        danmakuUri: danmakuUri,
        danmakuHeaders:
            danmakuUri != null && !_proxy.isSupported
                ? _transport.playbackHeaders
                : const {},
        lease: lease,
      );
    } catch (_) {
      await lease.release();
      rethrow;
    }
  }

  Future<
    ({
      List<MediaExternalSubtitle> subtitles,
      List<MediaExternalAudio> audio,
      Uri? danmakuUri,
    })
  >
  _sidecars(Uri media) async {
    final subtitleCandidates = <LocalSubtitleCandidate>[];
    final audioCandidates = <LocalAudioCandidate>[];
    for (final entry in await _listEntries(media.resolve('.'))) {
      if (entry.isDirectory) continue;
      subtitleCandidates.add(
        LocalSubtitleCandidate(uri: entry.uri, name: entry.name),
      );
      audioCandidates.add(
        LocalAudioCandidate(uri: entry.uri, name: entry.name),
      );
    }
    final mediaName = media.pathSegments.last;
    return (
      subtitles: matchLocalExternalSubtitles(
        mediaName: mediaName,
        candidates: subtitleCandidates,
      ),
      audio: matchLocalExternalAudio(
        mediaName: mediaName,
        candidates: audioCandidates,
      ),
      danmakuUri: matchLocalExternalDanmaku(
        mediaName: mediaName,
        candidates: subtitleCandidates,
      )?.uri,
    );
  }

  Future<List<MediaExternalSubtitle>> _proxySubtitles(
    Iterable<MediaExternalSubtitle> subtitles,
    List<Uri> leasedUris,
  ) async {
    final values = <MediaExternalSubtitle>[];
    for (final subtitle in subtitles) {
      if (!_proxy.isSupported || subtitle.uri.scheme == 'file') {
        values.add(subtitle);
        continue;
      }
      try {
        final uri = await _proxy.urlFor(subtitle.uri);
        leasedUris.add(uri);
        values.add(
          MediaExternalSubtitle(
            uri: uri,
            label: subtitle.label,
            codec: subtitle.codec,
            companionUri: subtitle.companionUri == null
                ? null
                : await _proxy.urlFor(subtitle.companionUri!),
            selectedByDefault: subtitle.selectedByDefault,
            cues: subtitle.cues,
          ),
        );
        final companionUri = values.last.companionUri;
        if (companionUri != null) leasedUris.add(companionUri);
      } on Object {
        // A remote sidecar failure must not change the primary media state.
      }
    }
    return List.unmodifiable(values);
  }

  Future<
    ({
      List<MediaExternalAudio> tracks,
      List<MediaExternalAudioFailure> failures,
    })
  >
  _proxyAudioTracks(
    Iterable<MediaExternalAudio> tracks,
    List<Uri> leasedUris,
  ) async {
    // A browser cannot host the source-owned proxy and must not expose the
    // authenticated WebDAV URL as an audio sidecar to the player.
    if (!_proxy.isSupported) {
      return (
        tracks: const <MediaExternalAudio>[],
        failures: const <MediaExternalAudioFailure>[],
      );
    }
    final values = <MediaExternalAudio>[];
    final failures = <MediaExternalAudioFailure>[];
    for (final track in tracks) {
      try {
        final uri = await _proxy.urlFor(track.uri);
        leasedUris.add(uri);
        values.add(
          MediaExternalAudio(
            uri: uri,
            label: track.label,
            codec: track.codec,
            language: track.language,
            selectedByDefault: track.selectedByDefault,
          ),
        );
      } on Object {
        failures.add(
          MediaExternalAudioFailure(
            label: track.label,
            codec: track.codec,
            language: track.language,
            message: '外挂音轨无法打开',
          ),
        );
      }
    }
    return (
      tracks: List<MediaExternalAudio>.unmodifiable(values),
      failures: List<MediaExternalAudioFailure>.unmodifiable(failures),
    );
  }

  @override
  Future<void> setFavorite(
    MediaResourceRef resource, {
    required bool isFavorite,
  }) async {
    _ensureActive();
    final item = await _resource(resource);
    if (!item.isPlayable) {
      throw const MediaSourceException('Folders cannot be favorited.');
    }
    await _states.setFavorite(resource.resourceId, isFavorite);
  }

  @override
  Future<void> setPlayed(
    MediaResourceRef resource, {
    required bool isPlayed,
  }) async {
    _ensureActive();
    final item = await _resource(resource);
    if (!item.isPlayable) {
      throw const MediaSourceException('Folders cannot have a watched state.');
    }
    await _states.setPlayed(resource.resourceId, isPlayed);
  }

  @override
  Future<void> recordPlayback(
    MediaResourceRef resource,
    MediaPlaybackProgress progress,
  ) async {
    _ensureActive();
    final item = await _resource(resource);
    if (!item.isPlayable) {
      throw const MediaSourceException('Folders cannot have playback history.');
    }
    await _states.record(resource.resourceId, progress);
  }

  @override
  Future<void> rememberExternalSubtitle(
    MediaResourceRef resource, {
    required String? label,
  }) async {
    _ensureActive();
    await _resource(resource);
    await _states.rememberSubtitle(resource.resourceId, label);
  }

  Future<MediaResource> _resource(MediaResourceRef resource) async {
    final entry = await _entry(resource);
    final result = _resourceForEntry(entry);
    if (result == null) {
      throw const MediaSourceException('The remote file type is unsupported.');
    }
    return result;
  }

  Future<WebDavEntry> _entry(MediaResourceRef resource) async {
    _ensureActive();
    final uri = _ownedUri(resource);
    return _known[uri.toString()] ?? await _transport.stat(uri);
  }

  MediaResource? _resourceForEntry(WebDavEntry entry) {
    final kind = entry.isDirectory
        ? MediaResourceKind.folder
        : _kind(entry.name);
    if (kind == null) return null;
    final id = entry.uri.toString();
    return MediaResource(
      ref: MediaResourceRef(sourceId: descriptor.id, resourceId: id),
      title: entry.name,
      kind: kind,
      parent: _sameResource(entry.uri.resolve('.'), _root)
          ? null
          : MediaResourceRef(
              sourceId: descriptor.id,
              resourceId: entry.uri.resolve('.').toString(),
            ),
      userState: _states.stateFor(id),
    );
  }

  Uri _ownedUri(MediaResourceRef resource) {
    if (resource.sourceId != descriptor.id) {
      throw const MediaSourceException(
        'The resource belongs to another source.',
      );
    }
    return _ownedUriRaw(resource.resourceId);
  }

  Uri _ownedUriRaw(String value) {
    final uri = Uri.tryParse(value);
    if (uri == null ||
        uri.scheme != _root.scheme ||
        uri.host.toLowerCase() != _root.host.toLowerCase() ||
        uri.port != _root.port ||
        !(uri.path == _root.path || uri.path.startsWith(_root.path)) ||
        uri.userInfo.isNotEmpty ||
        uri.hasQuery ||
        uri.hasFragment) {
      throw const MediaSourceException(
        'The WebDAV resource is outside the configured root.',
      );
    }
    return uri;
  }

  void _validateRequest(MediaBrowseRequest request) {
    if (request.offset < 0 ||
        request.limit <= 0 ||
        request.limit > _pageLimit) {
      throw const MediaSourceException('Invalid remote media page.');
    }
    if (request.scope != MediaBrowseScope.children && request.parent != null) {
      throw const MediaSourceException('Only child browsing accepts a parent.');
    }
  }

  void _sort(List<MediaResource> values, {bool byHistory = false}) {
    values.sort((left, right) {
      if (byHistory) {
        final date = (right.userState.lastPlayedAt ?? DateTime(1970)).compareTo(
          left.userState.lastPlayedAt ?? DateTime(1970),
        );
        if (date != 0) return date;
      }
      if (left.isContainer != right.isContainer) {
        return left.isContainer ? -1 : 1;
      }
      return left.title.toLowerCase().compareTo(right.title.toLowerCase());
    });
  }

  bool _sameResource(Uri left, Uri right) =>
      left.replace(path: left.path.replaceFirst(RegExp(r'/$'), '')) ==
      right.replace(path: right.path.replaceFirst(RegExp(r'/$'), ''));

  MediaResourceKind? _kind(String name) {
    final extension = _extension(name);
    if (_videoExtensions.contains(extension)) return MediaResourceKind.video;
    if (_audioExtensions.contains(extension)) return MediaResourceKind.audio;
    return null;
  }

  String _extension(String name) {
    final dot = name.lastIndexOf('.');
    return dot < 0 ? '' : name.substring(dot + 1).toLowerCase();
  }

  String _stem(String name) {
    final dot = name.lastIndexOf('.');
    return dot <= 0 ? name : name.substring(0, dot);
  }

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _lifecycleGeneration++;
    _directoryCache.clear();
    _known.clear();
    cancelPendingRequests();
    if (_ownsTransport) _transport.dispose();
    if (_ownsProxy) unawaited(_proxy.dispose());
  }

  @override
  void cancelPendingRequests() {
    final transport = _transport;
    if (transport case final CancellableWebDavTransport cancellable) {
      cancellable.cancelPendingRequests();
    }
  }

  void _ensureActive([int? generation]) {
    if (_disposed ||
        (generation != null && generation != _lifecycleGeneration)) {
      throw const MediaSourceException('The WebDAV media source is closed.');
    }
  }
}
