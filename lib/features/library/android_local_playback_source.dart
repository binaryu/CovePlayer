import 'package:flutter/services.dart';

import '../../player/platform_channel_contract.dart';
import 'local_media_state_store.dart';
import 'local_subtitle_matcher.dart';
import 'local_subtitle_text_cache.dart';
import 'media_source.dart';

const androidMediaChannel = MethodChannel(
  CovePlatformChannels.androidMediaOpen,
);
const _documentChannel = MethodChannel(CovePlatformChannels.documentTree);

class AndroidLocalPlaybackSource implements MediaSource {
  AndroidLocalPlaybackSource(
    List<Map> items, {
    this.startIndex = 0,
    this.startPosition,
    this.subtitles = const [],
    this.headers = const {},
    LocalMediaStateStore? stateStore,
  }) : _items = items,
       _store = stateStore ?? LocalMediaStateStore.shared;

  final List<Map> _items;
  final LocalMediaStateStore _store;
  final int startIndex;
  final Duration? startPosition;
  final List<MediaExternalSubtitle> subtitles;
  final Map<String, String> headers;
  final _subtitleCache = LocalSubtitleTextCache();
  var _initialOptionsUsed = false;

  @override
  MediaSourceDescriptor get descriptor => const MediaSourceDescriptor(
    id: 'android-open',
    name: 'Android local playback',
    kind: MediaSourceKind.local,
  );

  MediaResource get initial => resourceAt(startIndex);

  Uri uriFor(MediaResourceRef ref) => Uri.parse(_entry(ref)['uri'] as String);

  MediaResource resourceAt(int index, [MediaUserState? state]) {
    final entry = _items[index];
    final uri = Uri.parse(entry['uri'] as String);
    return MediaResource(
      ref: MediaResourceRef(sourceId: descriptor.id, resourceId: '$index'),
      title:
          (entry['title'] as String?) ??
          (entry['name'] as String?) ??
          (uri.pathSegments.where((part) => part.isNotEmpty).lastOrNull ??
              (uri.host.isEmpty ? '本地视频' : uri.host)),
      kind: MediaResourceKind.video,
      userState: state ?? const MediaUserState(),
    );
  }

  int _index(MediaResourceRef ref) {
    final index = int.tryParse(ref.resourceId);
    if (ref.sourceId != descriptor.id ||
        index == null ||
        index < 0 ||
        index >= _items.length) {
      throw const MediaSourceException('视频不属于当前播放队列。');
    }
    return index;
  }

  Map _entry(MediaResourceRef ref) => _items[_index(ref)];

  String? _stateId(Map entry) {
    final value = entry['uri'] as String;
    final uri = Uri.parse(value);
    if (uri.scheme != 'content') return null;
    return (entry['identity'] as String?) ??
        LocalMediaStateStore.androidDocumentStateId(uri) ??
        value;
  }

  @override
  Future<MediaBrowsePage> browse(MediaBrowseRequest request) async {
    final states = await _store.readAndroidStates();
    final query = request.query?.trim().toLowerCase() ?? '';
    final items =
        [
          for (var index = 0; index < _items.length; index++)
            resourceAt(index, states[_stateId(_items[index])]),
        ].where((item) {
          if (request.parent != null ||
              !item.title.toLowerCase().contains(query)) {
            return false;
          }
          return switch (request.scope) {
            MediaBrowseScope.children => true,
            MediaBrowseScope.favorites => item.userState.isFavorite,
            MediaBrowseScope.history => item.userState.lastPlayedAt != null,
            MediaBrowseScope.continueWatching => item.userState.hasResume,
          };
        }).toList();
    return MediaBrowsePage(
      items: items.skip(request.offset).take(request.limit).toList(),
      total: items.length,
    );
  }

  @override
  Future<MediaResourceDetail> detail(MediaResourceRef ref) async {
    final index = _index(ref);
    final states = await _store.readAndroidStates();
    return MediaResourceDetail(
      resource: resourceAt(index, states[_stateId(_items[index])]),
    );
  }

  @override
  Future<MediaImage?> imageFor(
    MediaResourceRef ref, {
    required MediaImageKind kind,
  }) async => null;

  @override
  Future<MediaQueue> queueFor(MediaResourceRef ref) async {
    final states = await _store.readAndroidStates();
    return MediaQueue(
      items: [
        for (var index = 0; index < _items.length; index++)
          resourceAt(index, states[_stateId(_items[index])]),
      ],
      currentIndex: _index(ref),
    );
  }

  @override
  Future<MediaPlayback> resolvePlayback(MediaResourceRef ref) async {
    final index = _index(ref);
    final entry = _items[index];
    final uri = uriFor(ref);
    final isLocal = uri.scheme == 'content';
    final details = isLocal
        ? await androidMediaChannel.invokeMapMethod<Object?, Object?>(
                'videoDetails',
                {'uri': '$uri'},
              ) ??
              const {}
        : const <Object?, Object?>{};
    if (details['identity'] is String && entry['identity'] == null) {
      _items[index] = {...entry, 'identity': details['identity']};
    }
    final states = await _store.readAndroidStates();
    final state =
        states[_stateId(_items[index])] ??
        (isLocal ? states['$uri'] : null) ??
        const MediaUserState();
    final sidecars = await _discoverSidecars(
      (details['name'] as String?) ?? resourceAt(index).title,
      details['siblings'],
      state,
    );
    final useInitialOptions = index == startIndex && !_initialOptionsUsed;
    if (useInitialOptions) _initialOptionsUsed = true;
    final initialSubtitles = useInitialOptions
        ? subtitles
        : const <MediaExternalSubtitle>[];
    final suppliedUris = initialSubtitles
        .map((subtitle) => subtitle.uri)
        .toSet();
    final selectedExternally = initialSubtitles.any(
      (subtitle) => subtitle.selectedByDefault,
    );
    return MediaPlayback(
      resource: ref,
      uri: uri,
      method: MediaPlaybackMethod.direct,
      headers: isLocal ? const {} : headers,
      resumePosition:
          (useInitialOptions ? startPosition : null) ?? state.resumePosition,
      externalSubtitles: [
        ...initialSubtitles,
        if (!selectedExternally)
          ...sidecars.where((subtitle) => !suppliedUris.contains(subtitle.uri))
        else
          for (final subtitle in sidecars.where(
            (subtitle) => !suppliedUris.contains(subtitle.uri),
          ))
            MediaExternalSubtitle(
              uri: subtitle.uri,
              label: subtitle.label,
              codec: subtitle.codec,
              companionUri: subtitle.companionUri,
              cues: subtitle.cues,
            ),
      ],
    );
  }

  Future<List<MediaExternalSubtitle>> _discoverSidecars(
    String name,
    Object? siblings,
    MediaUserState state,
  ) async {
    if (siblings is! Map || siblings['files'] is! List) return const [];
    final candidates = <LocalSubtitleCandidate>[];
    for (final file in (siblings['files'] as List).whereType<Map>()) {
      if (file['isDirectory'] == true) continue;
      final uri = Uri.tryParse(file['uri'] as String? ?? '');
      final name = file['name'];
      if (uri == null || name is! String) continue;
      candidates.add(LocalSubtitleCandidate(uri: uri, name: name));
    }
    final treeUri = siblings['treeUri'] as String?;
    return _subtitleCache.normalize(
      applyLocalSubtitlePreference(
        matchLocalExternalSubtitles(mediaName: name, candidates: candidates),
        state,
      ),
      bytesLoader: treeUri == null
          ? null
          : (uri) async {
              final bytes = await _documentChannel.invokeMethod<Uint8List>(
                'readBytes',
                {
                  'treeUri': treeUri,
                  'documentUri': '$uri',
                  'maxBytes': LocalSubtitleTextCache.maximumSubtitleBytes,
                },
              );
              if (bytes == null) throw const MediaSourceException('字幕文件不可读。');
              return bytes;
            },
    );
  }

  @override
  Future<void> setFavorite(
    MediaResourceRef ref, {
    required bool isFavorite,
  }) async {
    final id = _stateId(_entry(ref));
    if (id == null) return;
    await _store.updateAndroidState(
      id,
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
  Future<void> recordPlayback(
    MediaResourceRef ref,
    MediaPlaybackProgress progress,
  ) async {
    final id = _stateId(_entry(ref));
    if (id == null) return;
    final completed =
        progress.completed ||
        (progress.duration != null && progress.position >= progress.duration!);
    await _store.updateAndroidState(
      id,
      (current) => MediaUserState(
        isFavorite: current.isFavorite,
        resumePosition: completed ? Duration.zero : progress.position,
        lastPlayedAt: progress.updatedAt ?? DateTime.now().toUtc(),
        isPlayed: completed || current.isPlayed,
        externalSubtitleLabel: current.externalSubtitleLabel,
        externalSubtitlesDisabled: current.externalSubtitlesDisabled,
      ),
    );
  }
}
