import 'dart:async';
import 'dart:io';

import 'local_media_state_store.dart';
import 'local_media_identity.dart';
import 'local_media_policy.dart';
import 'media_source.dart';
import 'local_subtitle_matcher.dart';
import 'local_subtitle_text_cache.dart';
import 'local_video_thumbnail_cache.dart';

/// A deliberately small, filesystem-only implementation of [MediaSource].
///
/// It does not request platform permissions or inspect media containers.
/// A bounded filesystem index is persisted with the local user
/// state so history and favorites do not recursively scan the whole tree on
/// every query.
class LocalMediaSource
    implements
        MediaSource,
        MediaPlayedStateSource,
        MediaSubtitlePreferenceSource {
  LocalMediaSource({
    required Directory root,
    required String sourceId,
    String? name,
    LocalMediaStateStore? stateStore,
    LocalSubtitleTextCache? subtitleTextCache,
  }) : _root = root.absolute,
       // Keep the public constructor name while retaining private ownership.
       // ignore: prefer_initializing_formals
       _stateStore = stateStore,
       _subtitleTextCache = subtitleTextCache ?? LocalSubtitleTextCache() {
    if (sourceId.trim().isEmpty) {
      throw ArgumentError.value(sourceId, 'sourceId', 'must not be empty');
    }
    descriptor = MediaSourceDescriptor(
      id: sourceId,
      name: name?.trim().isNotEmpty == true ? name!.trim() : 'Local media',
      kind: MediaSourceKind.local,
    );
  }

  static const _imageExtensions = {'jpg', 'jpeg', 'png', 'webp'};

  final Directory _root;
  final LocalMediaStateStore? _stateStore;
  final LocalSubtitleTextCache _subtitleTextCache;
  final Map<String, MediaUserState> _states = {};
  final Map<String, LocalMediaIndexEntry> _index = {};
  Future<void>? _stateLoad;
  Future<void>? _metadataWrite;
  var _statesLoaded = false;
  var _indexRefreshInFlight = false;

  @override
  late final MediaSourceDescriptor descriptor;

  @override
  Future<MediaBrowsePage> browse(MediaBrowseRequest request) async {
    await _ensureStatesLoaded();
    _validatePage(request);
    if (request.scope != MediaBrowseScope.children && request.parent != null) {
      throw const MediaSourceException(
        'A non-child browse scope cannot have a parent resource.',
      );
    }

    final hasQuery = request.query?.trim().isNotEmpty == true;
    final resources = switch (request.scope) {
      MediaBrowseScope.children => await _scan(
        await _directoryForParent(request.parent),
        recursive: hasQuery,
        includeFolders: !hasQuery,
      ),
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
    if (_stateStore != null && request.scope == MediaBrowseScope.children) {
      unawaited(_refreshIndex().catchError((_) {}));
    }
    final filtered = _filter(resources, request.query);
    _sort(
      filtered,
      byHistory: switch (request.scope) {
        MediaBrowseScope.history || MediaBrowseScope.continueWatching => true,
        _ => false,
      },
    );
    return _page(filtered, request);
  }

  @override
  Future<MediaResourceDetail> detail(MediaResourceRef resource) async {
    await _ensureStatesLoaded();
    return MediaResourceDetail(resource: await _resourceForRef(resource));
  }

  @override
  Future<MediaImage?> imageFor(
    MediaResourceRef resource, {
    required MediaImageKind kind,
  }) async {
    await _ensureStatesLoaded();
    await _resourceForRef(resource);
    final entity = await _entityFor(resource);
    final candidates = _imageCandidates(entity, kind);
    for (final candidate in candidates) {
      if (await FileSystemEntity.type(candidate, followLinks: false) ==
          FileSystemEntityType.file) {
        return MediaImage(uri: Uri.file(candidate));
      }
    }
    if (kind == MediaImageKind.primary &&
        entity is File &&
        _kindForFile(entity) == MediaResourceKind.video) {
      final stat = await entity.stat();
      return LocalVideoThumbnailCache.instance.imageFor(
        entity.uri,
        version: '${stat.size}:${stat.modified.microsecondsSinceEpoch}',
      );
    }
    return null;
  }

  @override
  Future<MediaQueue> queueFor(MediaResourceRef resource) async {
    await _ensureStatesLoaded();
    final current = await _resourceForRef(resource);
    if (!current.isPlayable) {
      throw const MediaSourceException('Only playable files have a queue.');
    }
    final parentId = _parentId(current.ref.resourceId);
    final parent = parentId == null
        ? _root
        : await _directoryForParent(
            MediaResourceRef(sourceId: descriptor.id, resourceId: parentId),
          );
    final items = await _scan(parent, includeFolders: false);
    _sort(items);
    final currentIndex = items.indexWhere(
      (item) => item.ref.resourceId == current.ref.resourceId,
    );
    if (currentIndex < 0) {
      throw const MediaSourceException(
        'The selected file is no longer queued.',
      );
    }
    return MediaQueue(
      items: List.unmodifiable(items),
      currentIndex: currentIndex,
    );
  }

  @override
  Future<MediaPlayback> resolvePlayback(MediaResourceRef resource) async {
    await _ensureStatesLoaded();
    final item = await _resourceForRef(resource);
    if (!item.isPlayable) {
      throw const MediaSourceException('Folders cannot be played directly.');
    }
    final entity = await _entityFor(resource);
    if (entity is! File) {
      throw const MediaSourceException('The selected resource is not a file.');
    }
    final sidecars = await _sidecars(entity);
    return MediaPlayback(
      resource: item.ref,
      uri: entity.uri,
      method: MediaPlaybackMethod.direct,
      resumePosition: item.userState.resumePosition,
      externalSubtitles: await _subtitleTextCache.normalize(
        applyLocalSubtitlePreference(sidecars.subtitles, item.userState),
      ),
      externalAudioTracks: sidecars.audio,
    );
  }

  Future<
    ({List<MediaExternalSubtitle> subtitles, List<MediaExternalAudio> audio})
  >
  _sidecars(File media) async {
    try {
      final subtitleCandidates = <LocalSubtitleCandidate>[];
      final audioCandidates = <LocalAudioCandidate>[];
      await for (final entity in media.parent.list(
        recursive: false,
        followLinks: false,
      )) {
        if (entity is! File) continue;
        final name = entity.uri.pathSegments.last;
        subtitleCandidates.add(
          LocalSubtitleCandidate(uri: entity.uri, name: name),
        );
        audioCandidates.add(LocalAudioCandidate(uri: entity.uri, name: name));
      }
      return (
        subtitles: matchLocalExternalSubtitles(
          mediaName: media.uri.pathSegments.last,
          candidates: subtitleCandidates,
        ),
        audio: matchLocalExternalAudio(
          mediaName: media.uri.pathSegments.last,
          candidates: audioCandidates,
        ),
      );
    } on FileSystemException {
      // A subtitle scan must not make an otherwise readable media file fail.
      return (
        subtitles: const <MediaExternalSubtitle>[],
        audio: const <MediaExternalAudio>[],
      );
    }
  }

  @override
  Future<void> setFavorite(
    MediaResourceRef resource, {
    required bool isFavorite,
  }) async {
    await _ensureStatesLoaded();
    final item = await _resourceForRef(resource);
    final current = item.userState;
    _states[item.ref.resourceId] = MediaUserState(
      isFavorite: isFavorite,
      resumePosition: current.resumePosition,
      lastPlayedAt: current.lastPlayedAt,
      isPlayed: current.isPlayed,
      externalSubtitleLabel: current.externalSubtitleLabel,
      externalSubtitlesDisabled: current.externalSubtitlesDisabled,
    );
    await _persistStates();
    await _ensureStateIdentity(item.ref.resourceId);
  }

  @override
  Future<void> setPlayed(
    MediaResourceRef resource, {
    required bool isPlayed,
  }) async {
    await _ensureStatesLoaded();
    final item = await _resourceForRef(resource);
    if (!item.isPlayable) {
      throw const MediaSourceException('Folders cannot have a watched state.');
    }
    final current = item.userState;
    _states[item.ref.resourceId] = MediaUserState(
      isFavorite: current.isFavorite,
      resumePosition: isPlayed ? Duration.zero : current.resumePosition,
      lastPlayedAt: current.lastPlayedAt,
      isPlayed: isPlayed,
      externalSubtitleLabel: current.externalSubtitleLabel,
      externalSubtitlesDisabled: current.externalSubtitlesDisabled,
    );
    await _persistStates();
    await _ensureStateIdentity(item.ref.resourceId);
  }

  @override
  Future<void> recordPlayback(
    MediaResourceRef resource,
    MediaPlaybackProgress progress,
  ) async {
    await _ensureStatesLoaded();
    if (progress.position.isNegative || progress.duration?.isNegative == true) {
      throw const MediaSourceException(
        'Playback positions cannot be negative.',
      );
    }
    final item = await _resourceForRef(resource);
    if (!item.isPlayable) {
      throw const MediaSourceException('Folders cannot have playback history.');
    }
    final duration = progress.duration;
    final position = duration != null && progress.position > duration
        ? duration
        : progress.position;
    final completed =
        progress.completed || (duration != null && position >= duration);
    final current = item.userState;
    _states[item.ref.resourceId] = MediaUserState(
      isFavorite: current.isFavorite,
      resumePosition: completed ? Duration.zero : position,
      lastPlayedAt: progress.updatedAt ?? DateTime.now().toUtc(),
      isPlayed: completed || current.isPlayed,
      externalSubtitleLabel: current.externalSubtitleLabel,
      externalSubtitlesDisabled: current.externalSubtitlesDisabled,
    );
    await _persistStates();
    await _ensureStateIdentity(item.ref.resourceId);
  }

  @override
  Future<void> rememberExternalSubtitle(
    MediaResourceRef resource, {
    required String? label,
  }) async {
    await _ensureStatesLoaded();
    final item = await _resourceForRef(resource);
    final current = item.userState;
    final normalized = label?.trim();
    _states[item.ref.resourceId] = MediaUserState(
      isFavorite: current.isFavorite,
      resumePosition: current.resumePosition,
      lastPlayedAt: current.lastPlayedAt,
      isPlayed: current.isPlayed,
      externalSubtitleLabel: normalized == null || normalized.isEmpty
          ? null
          : normalized,
      externalSubtitlesDisabled: normalized == null || normalized.isEmpty,
    );
    await _persistStates();
    await _ensureStateIdentity(item.ref.resourceId);
  }

  Future<void> _ensureStatesLoaded() {
    if (_statesLoaded || _stateStore == null) {
      _statesLoaded = true;
      return Future<void>.value();
    }
    return _stateLoad ??= _loadSourceState();
  }

  Future<void> _loadSourceState() async {
    final store = _stateStore;
    if (store == null) return;
    try {
      final values = await Future.wait([
        store.readStates(_root.path),
        store.readIndex(_root.path),
      ]);
      _states.addAll(values[0] as Map<String, MediaUserState>);
      _index.addAll(values[1] as Map<String, LocalMediaIndexEntry>);
    } finally {
      _statesLoaded = true;
    }
  }

  Future<void> _persistStates() async {
    final store = _stateStore;
    if (store == null) return;
    final previous = _metadataWrite ?? Future<void>.value();
    final write = previous.then<void>(
      (_) => store.writeStates(
        _root.path,
        Map<String, MediaUserState>.from(_states),
      ),
      onError: (_, _) => store.writeStates(
        _root.path,
        Map<String, MediaUserState>.from(_states),
      ),
    );
    _metadataWrite = write.catchError((_) {});
    await write;
  }

  Future<List<MediaResource>> _stateResources(
    bool Function(MediaUserState state) include,
  ) async {
    if (_stateStore == null) {
      final resources = await _scan(
        _root,
        recursive: true,
        includeFolders: false,
      );
      return resources
          .where((resource) => include(resource.userState))
          .toList();
    }
    if (_index.isEmpty) {
      await _refreshIndex();
    }
    final resources = _resourcesFromIndex();
    return resources.where((resource) => include(resource.userState)).toList();
  }

  List<MediaResource> _resourcesFromIndex() {
    final resources = <MediaResource>[];
    for (final entry in _index.values) {
      final resource = _resourceForEntity(
        entry.isDirectory
            ? Directory(_pathForResourceId(entry.resourceId))
            : File(_pathForResourceId(entry.resourceId)),
      );
      if (resource != null && resource.isPlayable) resources.add(resource);
    }
    return resources;
  }

  Future<void> _refreshIndex() async {
    if (_stateStore == null || _indexRefreshInFlight) return;
    _indexRefreshInFlight = true;
    try {
      await _ensureRoot();
      final previousIndex = Map<String, LocalMediaIndexEntry>.of(_index);
      final next = Map<String, LocalMediaIndexEntry>.of(_index);
      final seen = <String>{};
      await _walkIndex(_root, next, seen);
      next.removeWhere((resourceId, _) => !seen.contains(resourceId));
      final statesMigrated = _migrateMovedStates(previousIndex, next);
      _index
        ..clear()
        ..addAll(next);
      if (statesMigrated) await _persistStates();
      await _persistIndex();
    } finally {
      _indexRefreshInFlight = false;
    }
  }

  Future<void> _walkIndex(
    Directory directory,
    Map<String, LocalMediaIndexEntry> next,
    Set<String> seen,
  ) async {
    await for (final entity in directory.list(
      recursive: false,
      followLinks: false,
    )) {
      final resource = _resourceForEntity(entity);
      final resourceId = _resourceIdFor(entity);
      if (resource == null) continue;
      final stat = await entity.stat();
      final previous = next[resourceId];
      final metadataChanged =
          previous == null ||
          previous.isDirectory != (entity is Directory) ||
          previous.modifiedMilliseconds !=
              stat.modified.millisecondsSinceEpoch ||
          previous.size != (entity is File ? stat.size : 0);
      // New paths need an identity even before they have user state. The
      // migration pass uses it to match a removed stateful path after a move.
      final identity =
          entity is File &&
              (previous?.contentIdentity == null || metadataChanged)
          ? await LocalMediaIdentity.forFile(entity)
          : previous?.contentIdentity;
      final entry = LocalMediaIndexEntry(
        resourceId: resourceId,
        isDirectory: entity is Directory,
        modifiedMilliseconds: stat.modified.millisecondsSinceEpoch,
        size: entity is File ? stat.size : 0,
        contentIdentity: identity,
      );
      seen.add(resourceId);
      next[resourceId] = entry;
      if (entity is Directory) {
        final unchanged =
            previous != null &&
            previous.isDirectory &&
            previous.modifiedMilliseconds == entry.modifiedMilliseconds &&
            previous.size == entry.size;
        if (unchanged) {
          final prefix = '$resourceId/';
          for (final existingId in next.keys) {
            if (existingId.startsWith(prefix)) seen.add(existingId);
          }
        } else {
          await _walkIndex(entity, next, seen);
        }
      }
    }
  }

  bool _migrateMovedStates(
    Map<String, LocalMediaIndexEntry> previous,
    Map<String, LocalMediaIndexEntry> current,
  ) {
    final removedByIdentity = <String, List<String>>{};
    final addedByIdentity = <String, List<String>>{};
    for (final entry in previous.entries) {
      final identity = entry.value.contentIdentity;
      if (current.containsKey(entry.key) ||
          identity == null ||
          !_states.containsKey(entry.key)) {
        continue;
      }
      (removedByIdentity[identity] ??= []).add(entry.key);
    }
    for (final entry in current.entries) {
      final identity = entry.value.contentIdentity;
      if (previous.containsKey(entry.key) || identity == null) continue;
      (addedByIdentity[identity] ??= []).add(entry.key);
    }
    var migrated = false;
    for (final entry in removedByIdentity.entries) {
      final destinations = addedByIdentity[entry.key];
      if (entry.value.length != 1 || destinations?.length != 1) continue;
      final from = entry.value.single;
      final to = destinations!.single;
      if (_states.containsKey(to)) continue;
      final state = _states.remove(from);
      if (state == null) continue;
      _states[to] = state;
      migrated = true;
    }
    return migrated;
  }

  Future<void> _ensureStateIdentity(String resourceId) async {
    if (_stateStore == null || _index[resourceId]?.contentIdentity != null) {
      return;
    }
    final file = File(_pathForResourceId(resourceId));
    if (await FileSystemEntity.type(file.path, followLinks: false) !=
        FileSystemEntityType.file) {
      return;
    }
    final identity = await LocalMediaIdentity.forFile(file);
    if (identity == null) return;
    final stat = await file.stat();
    _index[resourceId] = LocalMediaIndexEntry(
      resourceId: resourceId,
      isDirectory: false,
      modifiedMilliseconds: stat.modified.millisecondsSinceEpoch,
      size: stat.size,
      contentIdentity: identity,
    );
    await _persistIndex();
  }

  Future<void> _persistIndex() async {
    final store = _stateStore;
    if (store == null) return;
    final previous = _metadataWrite ?? Future<void>.value();
    final write = previous.then<void>(
      (_) => store.writeIndex(_root.path, Map.of(_index)),
      onError: (_, _) => store.writeIndex(_root.path, Map.of(_index)),
    );
    _metadataWrite = write.catchError((_) {});
    await write;
  }

  Future<Directory> _directoryForParent(MediaResourceRef? parent) async {
    await _ensureRoot();
    if (parent == null) return _root;
    final entity = await _entityFor(parent);
    if (entity is! Directory) {
      throw const MediaSourceException('The requested parent is not a folder.');
    }
    return entity;
  }

  Future<MediaResource> _resourceForRef(MediaResourceRef resource) async {
    final entity = await _entityFor(resource);
    final item = _resourceForEntity(entity);
    if (item == null) {
      throw const MediaSourceException(
        'The selected file type is unsupported.',
      );
    }
    return item;
  }

  Future<FileSystemEntity> _entityFor(MediaResourceRef resource) async {
    _assertOwned(resource);
    await _ensureRoot();
    final path = _pathForResourceId(resource.resourceId);
    final type = await FileSystemEntity.type(path, followLinks: false);
    return switch (type) {
      FileSystemEntityType.directory => Directory(path),
      FileSystemEntityType.file => File(path),
      _ => throw const MediaSourceException(
        'The local resource is unavailable.',
      ),
    };
  }

  Future<void> _ensureRoot() async {
    if (!await _root.exists()) {
      throw const MediaSourceException(
        'The local media folder is unavailable.',
      );
    }
  }

  Future<List<MediaResource>> _scan(
    Directory directory, {
    bool recursive = false,
    bool includeFolders = true,
  }) async {
    final resources = <MediaResource>[];
    try {
      await for (final entity in directory.list(
        recursive: recursive,
        followLinks: false,
      )) {
        final resource = _resourceForEntity(entity);
        if (resource != null && (includeFolders || resource.isPlayable)) {
          resources.add(resource);
        }
      }
    } on FileSystemException {
      throw const MediaSourceException(
        'Unable to read the local media folder.',
      );
    }
    return resources;
  }

  MediaResource? _resourceForEntity(FileSystemEntity entity) {
    if (entity is! Directory && entity is! File) return null;
    final resourceId = _resourceIdFor(entity);
    if (resourceId.contains('\\')) return null;
    final isDirectory = entity is Directory;
    final kind = isDirectory
        ? MediaResourceKind.folder
        : _kindForFile(entity as File);
    if (kind == null) return null;
    final filename = resourceId.split('/').last;
    final title = isDirectory ? filename : _titleForFile(filename);
    final parentId = _parentId(resourceId);
    return MediaResource(
      ref: MediaResourceRef(sourceId: descriptor.id, resourceId: resourceId),
      title: title,
      kind: kind,
      parent: parentId == null
          ? null
          : MediaResourceRef(sourceId: descriptor.id, resourceId: parentId),
      userState: _states[resourceId] ?? const MediaUserState(),
    );
  }

  MediaResourceKind? _kindForFile(File file) =>
      LocalMediaPolicy.kindForPath(file.path);

  String _resourceIdFor(FileSystemEntity entity) {
    final rootPath = _normalizePath(_root.path);
    final entityPath = _normalizePath(entity.absolute.path);
    final prefix = rootPath.endsWith('/') ? rootPath : '$rootPath/';
    final comparisonPrefix = Platform.isWindows ? prefix.toLowerCase() : prefix;
    final comparisonPath = Platform.isWindows
        ? entityPath.toLowerCase()
        : entityPath;
    if (!comparisonPath.startsWith(comparisonPrefix)) {
      throw const MediaSourceException(
        'The local resource is outside its source.',
      );
    }
    return entityPath.substring(prefix.length);
  }

  String _pathForResourceId(String resourceId) {
    final segments = resourceId.split('/');
    if (resourceId.isEmpty ||
        resourceId.contains('\\') ||
        segments.any(
          (segment) => segment.isEmpty || segment == '.' || segment == '..',
        )) {
      throw const MediaSourceException('The local resource id is invalid.');
    }
    return '${_root.path}${Platform.pathSeparator}${segments.join(Platform.pathSeparator)}';
  }

  void _assertOwned(MediaResourceRef resource) {
    if (resource.sourceId != descriptor.id) {
      throw const MediaSourceException(
        'The resource belongs to a different source.',
      );
    }
  }

  void _validatePage(MediaBrowseRequest request) {
    if (request.offset < 0 || request.limit <= 0) {
      throw const MediaSourceException('Browse pagination is invalid.');
    }
  }

  List<MediaResource> _filter(List<MediaResource> items, String? query) {
    final normalized = query?.trim().toLowerCase();
    if (normalized == null || normalized.isEmpty) return items;
    return items
        .where((item) => item.title.toLowerCase().contains(normalized))
        .toList();
  }

  void _sort(List<MediaResource> items, {bool byHistory = false}) {
    items.sort((left, right) {
      if (byHistory) {
        final leftTime = left.userState.lastPlayedAt;
        final rightTime = right.userState.lastPlayedAt;
        if (leftTime != null && rightTime != null) {
          final comparison = rightTime.compareTo(leftTime);
          if (comparison != 0) return comparison;
        }
      }
      if (left.isContainer != right.isContainer) {
        return left.isContainer ? -1 : 1;
      }
      final title = left.title.toLowerCase().compareTo(
        right.title.toLowerCase(),
      );
      return title != 0
          ? title
          : left.ref.resourceId.compareTo(right.ref.resourceId);
    });
  }

  MediaBrowsePage _page(List<MediaResource> items, MediaBrowseRequest request) {
    final total = items.length;
    final start = request.offset.clamp(0, total).toInt();
    final end = (start + request.limit).clamp(start, total).toInt();
    return MediaBrowsePage(
      items: List.unmodifiable(items.sublist(start, end)),
      total: total,
    );
  }

  String? _parentId(String resourceId) {
    final index = resourceId.lastIndexOf('/');
    return index < 0 ? null : resourceId.substring(0, index);
  }

  String _titleForFile(String filename) {
    final index = filename.lastIndexOf('.');
    return index <= 0 ? filename : filename.substring(0, index);
  }

  Iterable<String> _imageCandidates(
    FileSystemEntity entity,
    MediaImageKind kind,
  ) sync* {
    final directory = entity is Directory ? entity.path : entity.parent.path;
    if (entity is Directory) {
      final names = kind == MediaImageKind.primary
          ? const ['poster', 'cover', 'folder']
          : const ['backdrop', 'fanart', 'background'];
      for (final name in names) {
        for (final extension in _imageExtensions) {
          yield '$directory${Platform.pathSeparator}$name.$extension';
        }
      }
      return;
    }

    final file = entity as File;
    final filename = file.uri.pathSegments.last;
    final extensionIndex = filename.lastIndexOf('.');
    final stem = extensionIndex <= 0
        ? filename
        : filename.substring(0, extensionIndex);
    final suffixes = kind == MediaImageKind.primary
        ? const ['', '.poster', '-poster']
        : const ['.backdrop', '-backdrop', '.fanart', '-fanart'];
    for (final suffix in suffixes) {
      for (final extension in _imageExtensions) {
        yield '$directory${Platform.pathSeparator}$stem$suffix.$extension';
      }
    }
    // A folder-level backdrop is a useful fallback for episodes and tracks.
    if (kind == MediaImageKind.backdrop) {
      for (final name in const ['backdrop', 'fanart', 'background']) {
        for (final extension in _imageExtensions) {
          yield '$directory${Platform.pathSeparator}$name.$extension';
        }
      }
    }
  }

  String _normalizePath(String path) => path.replaceAll('\\', '/');
}
