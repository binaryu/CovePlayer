import 'package:flutter/services.dart';

import 'android_local_playback_source.dart';
import 'local_media_state_store.dart';
import 'media_source.dart';
import 'local_subtitle_matcher.dart';
import 'local_subtitle_text_cache.dart';
import 'local_video_thumbnail_cache.dart';
import '../../player/platform_channel_contract.dart';

enum AndroidVideoView { folders, tree, videos }

/// Android Storage Access Framework implementation for a selected document tree.
///
/// Document tree URIs are intentionally opaque. They are never converted to a
/// filesystem path, which keeps scoped-storage grants valid across restarts.
class AndroidDocumentTreeSource
    implements
        MediaSource,
        MediaPlayedStateSource,
        MediaSubtitlePreferenceSource {
  AndroidDocumentTreeSource({
    required this.treeUri,
    required String sourceId,
    String? name,
    this._stateStore,
    this.mediaStoreView,
    this.excludedFolders = const {},
    LocalSubtitleTextCache? subtitleTextCache,
  }) : descriptor = MediaSourceDescriptor(
         id: sourceId,
         name: name?.trim().isNotEmpty == true ? name!.trim() : 'Local media',
         kind: MediaSourceKind.local,
       ),
       _subtitleTextCache = subtitleTextCache ?? LocalSubtitleTextCache() {
    if (!treeUri.startsWith('content://')) {
      throw ArgumentError.value(treeUri, 'treeUri', 'must be a document tree');
    }
  }

  static const _channel = MethodChannel(CovePlatformChannels.documentTree);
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

  static const mediaStoreRoot = 'content://cove.local/videos';

  final String treeUri;
  final AndroidVideoView? mediaStoreView;
  final Set<String> excludedFolders;
  final _documents = <String, Map<Object?, Object?>>{};
  Future<List<dynamic>>? _videoIndex;
  final LocalMediaStateStore? _stateStore;
  final LocalSubtitleTextCache _subtitleTextCache;
  final Map<String, MediaUserState> _states = {};
  final Map<String, String?> _parents = {};
  final Map<String, String> _names = {};

  @override
  final MediaSourceDescriptor descriptor;

  static Future<String?> pickTree() => _channel.invokeMethod<String>('pick');

  static Future<bool> canRead(String treeUri) async =>
      await _channel.invokeMethod<bool>('canRead', {'treeUri': treeUri}) ??
      false;

  @override
  Future<MediaBrowsePage> browse(MediaBrowseRequest request) async {
    await _loadStates();
    if (request.offset < 0 || request.limit <= 0) {
      throw const MediaSourceException('Browse pagination is invalid.');
    }
    if (request.scope != MediaBrowseScope.children && request.parent != null) {
      throw const MediaSourceException(
        'A non-child browse scope cannot have a parent resource.',
      );
    }
    final query = request.query?.trim().toLowerCase();
    final hasQuery = query != null && query.isNotEmpty;
    final resources = switch (request.scope) {
      MediaBrowseScope.children =>
        hasQuery
            ? await _recursive(request.parent?.resourceId)
            : await _children(request.parent?.resourceId),
      MediaBrowseScope.favorites => await _recursive().then(
        (items) => items.where((item) => item.userState.isFavorite).toList(),
      ),
      MediaBrowseScope.history => await _recursive().then(
        (items) =>
            items.where((item) => item.userState.lastPlayedAt != null).toList(),
      ),
      MediaBrowseScope.continueWatching => await _recursive().then(
        (items) => items.where((item) => item.userState.hasResume).toList(),
      ),
    };
    final filtered = !hasQuery
        ? resources
        : resources
              .where((item) => item.title.toLowerCase().contains(query))
              .toList();
    filtered.sort((left, right) {
      if (request.scope == MediaBrowseScope.history ||
          request.scope == MediaBrowseScope.continueWatching) {
        final history =
            (right.userState.lastPlayedAt ??
                    DateTime.fromMillisecondsSinceEpoch(0))
                .compareTo(
                  left.userState.lastPlayedAt ??
                      DateTime.fromMillisecondsSinceEpoch(0),
                );
        if (history != 0) return history;
      }
      if (left.isContainer != right.isContainer) {
        return left.isContainer ? -1 : 1;
      }
      return left.title.toLowerCase().compareTo(right.title.toLowerCase());
    });
    final start = request.offset.clamp(0, filtered.length).toInt();
    final end = (start + request.limit).clamp(start, filtered.length).toInt();
    return MediaBrowsePage(
      items: List.unmodifiable(filtered.sublist(start, end)),
      total: filtered.length,
    );
  }

  @override
  Future<MediaResourceDetail> detail(MediaResourceRef resource) async =>
      MediaResourceDetail(resource: await _resource(resource));

  @override
  Future<MediaImage?> imageFor(
    MediaResourceRef resource, {
    required MediaImageKind kind,
  }) async {
    if (kind != MediaImageKind.primary) return null;
    _assertOwned(resource);
    final entry = await _document(resource.resourceId);
    final cover = entry?['cover'];
    final document = cover is Map ? cover : entry;
    if (document == null ||
        _kind(document['name'] as String, document['mimeType'] as String?) !=
            MediaResourceKind.video) {
      return null;
    }
    return LocalVideoThumbnailCache.instance.imageFor(
      Uri.parse(document['uri'] as String),
      treeUri: mediaStoreView == null ? treeUri : null,
      version: '${document['size']}:${document['lastModified']}',
    );
  }

  @override
  Future<MediaQueue> queueFor(MediaResourceRef resource) async {
    final current = await _resource(resource);
    if (!current.isPlayable) {
      throw const MediaSourceException('Only playable files have a queue.');
    }
    final parent = current.parent?.resourceId;
    final items =
        (await _children(parent)).where((item) => item.isPlayable).toList()
          ..sort(
            (left, right) =>
                left.title.toLowerCase().compareTo(right.title.toLowerCase()),
          );
    final index = items.indexWhere((item) => item.ref == resource);
    if (index < 0) {
      throw const MediaSourceException(
        'The selected file is no longer queued.',
      );
    }
    return MediaQueue(items: List.unmodifiable(items), currentIndex: index);
  }

  @override
  Future<MediaPlayback> resolvePlayback(MediaResourceRef resource) async {
    final item = await _resource(resource);
    if (!item.isPlayable) {
      throw const MediaSourceException('Folders cannot be played directly.');
    }
    if (mediaStoreView != null) {
      return AndroidLocalPlaybackSource([
            Map.of(_documents[resource.resourceId]!),
          ], stateStore: _stateStore)
          .resolvePlayback(
            const MediaResourceRef(sourceId: 'android-open', resourceId: '0'),
          )
          .then(
            (plan) => MediaPlayback(
              resource: resource,
              uri: plan.uri,
              method: plan.method,
              resumePosition: plan.resumePosition,
              externalSubtitles: plan.externalSubtitles,
              externalAudioTracks: plan.externalAudioTracks,
            ),
          );
    }
    final sidecars = await _sidecars(
      _names[resource.resourceId] ?? item.title,
      item.parent?.resourceId ?? _parents[resource.resourceId],
    );
    return MediaPlayback(
      resource: resource,
      uri: Uri.parse(resource.resourceId),
      method: MediaPlaybackMethod.direct,
      resumePosition: item.userState.resumePosition,
      externalSubtitles: await _subtitleTextCache.normalize(
        applyLocalSubtitlePreference(sidecars.subtitles, item.userState),
        bytesLoader: _readSubtitleBytes,
      ),
      externalAudioTracks: sidecars.audio,
    );
  }

  Future<
    ({List<MediaExternalSubtitle> subtitles, List<MediaExternalAudio> audio})
  >
  _sidecars(String mediaName, String? parentUri) async {
    try {
      final values = await _channel.invokeListMethod<dynamic>('list', {
        'treeUri': treeUri,
        'parentUri': parentUri,
      });
      final subtitleCandidates = <LocalSubtitleCandidate>[];
      final audioCandidates = <LocalAudioCandidate>[];
      for (final value in values ?? const []) {
        if (value is! Map || value['isDirectory'] == true) continue;
        final uri = value['uri'];
        final name = value['name'];
        final parsed = uri is String ? Uri.tryParse(uri) : null;
        if (parsed == null || name is! String) continue;
        subtitleCandidates.add(LocalSubtitleCandidate(uri: parsed, name: name));
        audioCandidates.add(
          LocalAudioCandidate(
            uri: parsed,
            name: name,
            language: value['language'] is String
                ? (value['language'] as String).trim()
                : null,
          ),
        );
      }
      return (
        subtitles: matchLocalExternalSubtitles(
          mediaName: mediaName,
          candidates: subtitleCandidates,
        ),
        audio: matchLocalExternalAudio(
          mediaName: mediaName,
          candidates: audioCandidates,
        ),
      );
    } on PlatformException {
      // A provider can expose the selected file while rejecting sibling reads.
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
    await _resource(resource);
    await _updateState(
      resource,
      (current) => MediaUserState(
        isFavorite: isFavorite,
        resumePosition: current.resumePosition,
        lastPlayedAt: current.lastPlayedAt,
        isPlayed: current.isPlayed,
        externalSubtitleLabel: current.externalSubtitleLabel,
        externalSubtitlesDisabled: current.externalSubtitlesDisabled,
      ),
    );
  }

  @override
  Future<void> setPlayed(
    MediaResourceRef resource, {
    required bool isPlayed,
  }) async {
    final item = await _resource(resource);
    if (!item.isPlayable) {
      throw const MediaSourceException('Folders cannot have a watched state.');
    }
    await _updateState(
      resource,
      (current) => MediaUserState(
        isFavorite: current.isFavorite,
        resumePosition: isPlayed ? Duration.zero : current.resumePosition,
        lastPlayedAt: current.lastPlayedAt,
        isPlayed: isPlayed,
        externalSubtitleLabel: current.externalSubtitleLabel,
        externalSubtitlesDisabled: current.externalSubtitlesDisabled,
      ),
    );
  }

  @override
  Future<void> recordPlayback(
    MediaResourceRef resource,
    MediaPlaybackProgress progress,
  ) async {
    final item = await _resource(resource);
    if (!item.isPlayable ||
        progress.position.isNegative ||
        progress.duration?.isNegative == true) {
      throw const MediaSourceException('Playback progress is invalid.');
    }
    final position =
        progress.duration != null && progress.position > progress.duration!
        ? progress.duration!
        : progress.position;
    final completed =
        progress.completed ||
        (progress.duration != null && position >= progress.duration!);
    await _updateState(
      resource,
      (current) => MediaUserState(
        isFavorite: current.isFavorite,
        resumePosition: completed ? Duration.zero : position,
        lastPlayedAt: progress.updatedAt ?? DateTime.now().toUtc(),
        isPlayed: completed || current.isPlayed,
        externalSubtitleLabel: current.externalSubtitleLabel,
        externalSubtitlesDisabled: current.externalSubtitlesDisabled,
      ),
    );
  }

  @override
  Future<void> rememberExternalSubtitle(
    MediaResourceRef resource, {
    required String? label,
  }) async {
    await _resource(resource);
    final normalized = label?.trim();
    await _updateState(
      resource,
      (current) => MediaUserState(
        isFavorite: current.isFavorite,
        resumePosition: current.resumePosition,
        lastPlayedAt: current.lastPlayedAt,
        isPlayed: current.isPlayed,
        externalSubtitleLabel: normalized == null || normalized.isEmpty
            ? null
            : normalized,
        externalSubtitlesDisabled: normalized == null || normalized.isEmpty,
      ),
    );
  }

  Future<List<int>> _readSubtitleBytes(Uri uri) async {
    final bytes = await _channel.invokeMethod<Uint8List>('readBytes', {
      'treeUri': treeUri,
      'documentUri': uri.toString(),
      'maxBytes': LocalSubtitleTextCache.maximumSubtitleBytes,
    });
    if (bytes == null) {
      throw const MediaSourceException('The subtitle file is unavailable.');
    }
    return bytes;
  }

  void invalidateVideoIndex() {
    _videoIndex = null;
  }

  String? parentOf(String uri) => _parents[uri];

  String? indexedFolderOf(String uri) => _documents[uri]?['folder'] as String?;

  int? indexedVideoCount(String uri) => _documents[uri]?['videoCount'] as int?;

  Future<List<MediaResource>> _children(String? parentUri) async {
    if (mediaStoreView != null) {
      final pending = _videoIndex ??= androidMediaChannel
          .invokeListMethod<dynamic>('listVideos')
          .then((value) => value ?? []);
      final List<dynamic> videos;
      try {
        videos = await pending;
      } catch (_) {
        if (identical(_videoIndex, pending)) _videoIndex = null;
        rethrow;
      }
      final visible = videos.whereType<Map>().where((video) {
        final folder = _folderKey(video);
        return !excludedFolders.any(
          (excluded) => folder == excluded || folder.startsWith('$excluded/'),
        );
      });
      final result = <MediaResource>[];
      final folders = <String, Map<Object?, Object?>>{};
      final parentFolder = _documents[parentUri]?['folder'] as String?;
      for (final video in visible) {
        final folder = _folderKey(video);
        String? childFolder;
        switch (mediaStoreView!) {
          case AndroidVideoView.videos:
            if (parentUri != null) continue;
          case AndroidVideoView.folders:
            if (parentFolder == null) {
              childFolder = folder;
            } else if (folder != parentFolder) {
              continue;
            }
          case AndroidVideoView.tree:
            final prefix = parentFolder == null ? '' : '$parentFolder/';
            if (folder != parentFolder) {
              if (!folder.startsWith(prefix)) continue;
              childFolder =
                  '$prefix${folder.substring(prefix.length).split('/').first}';
            }
        }
        if (childFolder != null) {
          final existing = folders[childFolder];
          if (existing != null) {
            existing['videoCount'] = (existing['videoCount'] as int) + 1;
            continue;
          }
          final parts = childFolder.split('/');
          final name = parts.length == 1
              ? parts.first == 'external_primary'
                    ? '内部存储'
                    : parts.first
              : parts.last;
          final entry = <Object?, Object?>{
            'uri': '$mediaStoreRoot/folder/${Uri.encodeComponent(childFolder)}',
            'name': name,
            'folder': childFolder,
            'cover': video,
            'videoCount': 1,
            'isDirectory': true,
          };
          folders[childFolder] = entry;
          result.add(_fromMap(entry, parentUri)!);
        } else {
          result.add(
            _fromMap({
              ...video,
              'isDirectory': false,
              'mimeType': 'video/*',
            }, parentUri)!,
          );
        }
      }
      return result;
    }
    final values = await _channel.invokeListMethod<dynamic>('list', {
      'treeUri': treeUri,
      'parentUri': parentUri,
    });
    return values
            ?.whereType<Map>()
            .map(
              (value) => _fromMap(Map<Object?, Object?>.from(value), parentUri),
            )
            .whereType<MediaResource>()
            .toList() ??
        [];
  }

  Future<List<MediaResource>> _recursive([String? parentUri]) async {
    final result = <MediaResource>[];
    final children = await _children(parentUri);
    for (final child in children) {
      if (child.isContainer) {
        result.addAll(await _recursive(child.ref.resourceId));
      } else {
        result.add(child);
      }
    }
    return result;
  }

  Future<MediaResource> _resource(MediaResourceRef resource) async {
    await _loadStates();
    _assertOwned(resource);
    final knownParent = _parents[resource.resourceId];
    final value = await _document(resource.resourceId);
    final item = value == null ? null : _fromMap(value, knownParent);
    if (item == null) {
      throw const MediaSourceException('The local media file is unavailable.');
    }
    return item;
  }

  MediaResource? _fromMap(Map<Object?, Object?> value, String? parentUri) {
    final uri = value['uri'];
    final name = value['name'];
    final mimeType = value['mimeType'];
    final isDirectory = value['isDirectory'];
    if (uri is! String || name is! String || isDirectory is! bool) return null;
    final kind = isDirectory
        ? MediaResourceKind.folder
        : _kind(name, mimeType as String?);
    if (kind == null) return null;
    _documents[uri] = value;
    _parents[uri] = parentUri;
    _names[uri] = name;
    return MediaResource(
      ref: MediaResourceRef(sourceId: descriptor.id, resourceId: uri),
      title: isDirectory ? name : _title(name),
      kind: kind,
      parent: parentUri == null
          ? null
          : MediaResourceRef(sourceId: descriptor.id, resourceId: parentUri),
      duration: value['duration'] is int && (value['duration'] as int) > 0
          ? Duration(milliseconds: value['duration'] as int)
          : null,
      userState:
          _states[_stateId(uri)] ?? _states[uri] ?? const MediaUserState(),
    );
  }

  MediaResourceKind? _kind(String name, String? mimeType) {
    if (mimeType?.startsWith('video/') == true ||
        _videoExtensions.contains(_extension(name))) {
      return MediaResourceKind.video;
    }
    if (mimeType?.startsWith('audio/') == true ||
        _audioExtensions.contains(_extension(name))) {
      return MediaResourceKind.audio;
    }
    return null;
  }

  Future<Map<Object?, Object?>?> _document(String uri) async {
    if (mediaStoreView != null) return _documents[uri];
    return _channel.invokeMapMethod<Object?, Object?>('document', {
      'treeUri': treeUri,
      'documentUri': uri,
    });
  }

  String _folderKey(Map video) {
    final volume = video['volume'] as String? ?? 'external_primary';
    final folder = video['folder'] as String? ?? '';
    return folder.isEmpty ? volume : '$volume/$folder';
  }

  String _stateId(String uri) =>
      (_documents[uri]?['identity'] as String?) ??
      LocalMediaStateStore.androidDocumentStateId(Uri.parse(uri)) ??
      uri;

  Future<void> _loadStates() async {
    final store = _stateStore;
    if (store == null) return;
    final saved = await store.readAndroidStates();
    _states
      ..clear()
      ..addAll(saved);
  }

  Future<void> _updateState(
    MediaResourceRef resource,
    MediaUserState Function(MediaUserState current) update,
  ) async {
    final id = _stateId(resource.resourceId);
    final store = _stateStore;
    if (store == null) {
      _states[id] = update(_states[id] ?? const MediaUserState());
    } else {
      await store.updateAndroidState(id, update);
    }
  }

  void _assertOwned(MediaResourceRef resource) {
    if (resource.sourceId != descriptor.id ||
        !resource.resourceId.startsWith('content://')) {
      throw const MediaSourceException(
        'The resource belongs to a different source.',
      );
    }
  }

  String _title(String name) => name.replaceFirst(RegExp(r'\.[^.]+$'), '');
  String _extension(String name) => name.split('.').last.toLowerCase();
}
