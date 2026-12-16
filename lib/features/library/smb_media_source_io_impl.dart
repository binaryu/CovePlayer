part of 'smb_media_source_io.dart';

class SmbMediaSource
    implements
        MediaSource,
        MediaPlayedStateSource,
        MediaSubtitlePreferenceSource,
        DisposableMediaSource,
        CancellableMediaSource {
  SmbMediaSource({
    required RemoteMediaConnection connection,
    SmbBackend? backend,
    SmbRangeProxy? proxy,
    LocalMediaStateStore? stateStore,
    LocalSubtitleTextCache? subtitleTextCache,
  }) : connection = connection,
       _root = connection.normalizedSmbRoot,
       _backend = backend ?? SmbConnectBackend(connection),
       _proxy = proxy ?? SmbRangeProxy(),
       _ownsProxy = proxy == null,
       _states = RemoteMediaStateController(
         connectionId: connection.id,
         store: stateStore,
       ),
       _subtitleTextCache = subtitleTextCache ?? LocalSubtitleTextCache() {
    if (connection.protocol != RemoteMediaProtocol.smb) {
      throw ArgumentError.value(connection.protocol, 'connection');
    }
    _proxyToken = _proxy.register(_backend);
    descriptor = MediaSourceDescriptor(
      id: 'smb-${connection.id}',
      name: connection.name,
      kind: MediaSourceKind.remote,
    );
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
  final String _root;
  final SmbBackend _backend;
  final SmbRangeProxy _proxy;
  final bool _ownsProxy;
  final RemoteMediaStateController _states;
  final LocalSubtitleTextCache _subtitleTextCache;
  final DirectoryListingCache<String, SmbEntry> _directoryCache =
      DirectoryListingCache<String, SmbEntry>();
  final Map<String, SmbEntry> _known = {};
  late final String _proxyToken;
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
    final parent = request.parent == null ? _root : _ownedPath(request.parent!);
    final query = request.query?.trim().toLowerCase();
    if (query == null || query.isEmpty) {
      if (request.refresh) _directoryCache.invalidate(_ownedPathRaw(parent));
      return _listResources(parent);
    }
    final result = <MediaResource>[];
    final pending = <String>[parent];
    var directories = 0;
    while (pending.isNotEmpty && directories < _maximumSearchDirectories) {
      final current = pending.removeAt(0);
      directories++;
      if (request.refresh) _directoryCache.invalidate(_ownedPathRaw(current));
      for (final resource in await _listResources(current)) {
        if (resource.isContainer) pending.add(resource.ref.resourceId);
        if (resource.title.toLowerCase().contains(query)) result.add(resource);
        if (result.length >= _pageLimit) return result;
      }
    }
    return result;
  }

  Future<List<SmbEntry>> _listEntries(String directory) {
    final normalized = _ownedPathRaw(directory);
    return _directoryCache.getOrLoad(normalized, () => _backend.list(normalized));
  }

  Future<List<MediaResource>> _listResources(String directory) async {
    final result = <MediaResource>[];
    for (final entry in await _listEntries(directory)) {
      if (!_isOwnedPath(entry.path)) continue;
      _known[entry.path] = entry;
      final resource = _resourceForEntry(entry);
      if (resource != null) result.add(resource);
    }
    return result;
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
            _known[value.key] ?? await _backend.stat(_ownedPathRaw(value.key));
        _known[value.key] = entry;
        final resource = _resourceForEntry(entry);
        if (resource != null && resource.isPlayable) result.add(resource);
      } on Object {
        // Preserve stale state until the share becomes available again.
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
        ? current.path
        : _parentPath(current.path);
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
        return MediaImage(uri: await _proxy.urlFor(_proxyToken, entry.path));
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
    final items = (await _listResources(
      _parentPath(resource.resourceId),
    )).where((entry) => entry.isPlayable).toList();
    _sort(items);
    final index = items.indexWhere((entry) => entry.ref == resource);
    if (index < 0) {
      throw const MediaSourceException('The selected SMB file is not queued.');
    }
    _ensureActive();
    return MediaQueue(items: List.unmodifiable(items), currentIndex: index);
  }

  @override
  Future<MediaPlayback> resolvePlayback(MediaResourceRef resource) async {
    _ensureActive();
    final generation = _lifecycleGeneration;
    final leasedUris = <Uri>[];
    final lease = _SmbPlaybackLease(_proxy, leasedUris);
    try {
      await _states.load();
      final current = await _resource(resource);
      _ensureActive(generation);
      if (!current.isPlayable) {
        throw const MediaSourceException('Folders cannot be played directly.');
      }
      final path = _ownedPath(resource);
      final primaryUri = await _proxy.urlFor(_proxyToken, path);
      leasedUris.add(primaryUri);
      _ensureActive(generation);
      var sidecars = (
        subtitles: <MediaExternalSubtitle>[],
        audio: <MediaExternalAudio>[],
        danmakuPath: null as String?,
      );
      try {
        sidecars = await _sidecars(path);
      } on Object {
        // Sibling discovery is optional; the primary SMB URL remains usable.
      }
      _ensureActive(generation);
      final normalizedSubtitles = await _subtitleTextCache.normalize(
        applyLocalSubtitlePreference(sidecars.subtitles, current.userState),
        bytesLoader: (uri) {
          return _backend.readBytes(
            _ownedPathRaw(uri.path),
            maximumBytes: LocalSubtitleTextCache.maximumSubtitleBytes,
          );
        },
      );
      _ensureActive(generation);
      final subtitles = await _proxySubtitles(normalizedSubtitles, leasedUris);
      _ensureActive(generation);
      final audioResult = await _proxyAudioTracks(sidecars.audio, leasedUris);
      _ensureActive(generation);
      Uri? danmakuUri;
      if (sidecars.danmakuPath != null) {
        try {
          danmakuUri = await _proxy.urlFor(_proxyToken, sidecars.danmakuPath!);
          leasedUris.add(danmakuUri);
        } on Object {
          danmakuUri = null;
        }
      }
      _ensureActive(generation);
      return MediaPlayback(
        resource: resource,
        uri: primaryUri,
        method: MediaPlaybackMethod.direct,
        resumePosition: current.userState.resumePosition,
        externalSubtitles: subtitles,
        externalAudioTracks: audioResult.tracks,
        externalAudioFailures: audioResult.failures,
        danmakuUri: danmakuUri,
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
      String? danmakuPath,
    })
  >
  _sidecars(String media) async {
    final subtitleCandidates = <LocalSubtitleCandidate>[];
    final audioCandidates = <LocalAudioCandidate>[];
    for (final entry in await _listEntries(_parentPath(media))) {
      if (entry.isDirectory) continue;
      final uri = Uri(scheme: 'cove-smb', path: entry.path);
      subtitleCandidates.add(
        LocalSubtitleCandidate(uri: uri, name: entry.name),
      );
      audioCandidates.add(LocalAudioCandidate(uri: uri, name: entry.name));
    }
    final mediaName = media.split('/').last;
    return (
      subtitles: matchLocalExternalSubtitles(
        mediaName: mediaName,
        candidates: subtitleCandidates,
      ),
      audio: matchLocalExternalAudio(
        mediaName: mediaName,
        candidates: audioCandidates,
      ),
      danmakuPath: matchLocalExternalDanmaku(
        mediaName: mediaName,
        candidates: subtitleCandidates,
      )?.uri.path,
    );
  }

  Future<List<MediaExternalSubtitle>> _proxySubtitles(
    Iterable<MediaExternalSubtitle> subtitles,
    List<Uri> leasedUris,
  ) async {
    final values = <MediaExternalSubtitle>[];
    for (final subtitle in subtitles) {
      if (subtitle.uri.scheme != 'cove-smb') {
        values.add(subtitle);
        continue;
      }
      try {
        final uri = await _proxy.urlFor(_proxyToken, subtitle.uri.path);
        leasedUris.add(uri);
        values.add(
          MediaExternalSubtitle(
            uri: uri,
            label: subtitle.label,
            codec: subtitle.codec,
            companionUri: subtitle.companionUri == null
                ? null
                : await _proxy.urlFor(_proxyToken, subtitle.companionUri!.path),
            selectedByDefault: subtitle.selectedByDefault,
            cues: subtitle.cues,
          ),
        );
        final companionUri = values.last.companionUri;
        if (companionUri != null) leasedUris.add(companionUri);
      } on Object {
        // An unavailable subtitle must not stop the primary media.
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
    final values = <MediaExternalAudio>[];
    final failures = <MediaExternalAudioFailure>[];
    for (final track in tracks) {
      try {
        final uri = await _proxy.urlFor(_proxyToken, track.uri.path);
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
      throw const MediaSourceException('The SMB file type is unsupported.');
    }
    return result;
  }

  Future<SmbEntry> _entry(MediaResourceRef resource) async {
    _ensureActive();
    final path = _ownedPath(resource);
    return _known[path] ?? await _backend.stat(path);
  }

  MediaResource? _resourceForEntry(SmbEntry entry) {
    final kind = entry.isDirectory
        ? MediaResourceKind.folder
        : _kind(entry.name);
    if (kind == null) return null;
    return MediaResource(
      ref: MediaResourceRef(sourceId: descriptor.id, resourceId: entry.path),
      title: entry.name,
      kind: kind,
      parent: entry.path == _root
          ? null
          : MediaResourceRef(
              sourceId: descriptor.id,
              resourceId: _parentPath(entry.path),
            ),
      userState: _states.stateFor(entry.path),
    );
  }

  String _ownedPath(MediaResourceRef resource) {
    if (resource.sourceId != descriptor.id) {
      throw const MediaSourceException(
        'The resource belongs to another source.',
      );
    }
    return _ownedPathRaw(resource.resourceId);
  }

  String _ownedPathRaw(String value) {
    final path = _normalizeSmbPath(value);
    if (!_isOwnedPath(path)) {
      throw const MediaSourceException(
        'The SMB resource is outside the configured root.',
      );
    }
    return path;
  }

  bool _isOwnedPath(String value) =>
      _root == '/' || value == _root || value.startsWith('$_root/');

  String _parentPath(String value) {
    final normalized = _ownedPathRaw(value);
    if (normalized == _root) return _root;
    final slash = normalized.lastIndexOf('/');
    final parent = slash <= 0 ? '/' : normalized.substring(0, slash);
    return _isOwnedPath(parent) ? parent : _root;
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
        final result = (right.userState.lastPlayedAt ?? DateTime(1970))
            .compareTo(left.userState.lastPlayedAt ?? DateTime(1970));
        if (result != 0) return result;
      }
      if (left.isContainer != right.isContainer) {
        return left.isContainer ? -1 : 1;
      }
      return left.title.toLowerCase().compareTo(right.title.toLowerCase());
    });
  }

  MediaResourceKind? _kind(String name) {
    final extension = _extension(name);
    if (_videoExtensions.contains(extension)) return MediaResourceKind.video;
    if (_audioExtensions.contains(extension)) return MediaResourceKind.audio;
    return null;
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
    _proxy.unregister(_proxyToken);
    if (_ownsProxy) unawaited(_proxy.dispose());
  }

  @override
  void cancelPendingRequests() {
    final backend = _backend;
    if (backend case final CancellableSmbBackend cancellable) {
      cancellable.cancelPendingRequests();
    }
  }

  void _ensureActive([int? generation]) {
    if (_disposed ||
        (generation != null && generation != _lifecycleGeneration)) {
      throw const MediaSourceException('The SMB media source is closed.');
    }
  }
}
