import 'local_media_state_store.dart';
import 'media_source.dart';

class RemoteMediaStateController {
  RemoteMediaStateController({
    required this.connectionId,
    LocalMediaStateStore? store,
  }) : _store = store ?? LocalMediaStateStore();

  final String connectionId;
  final LocalMediaStateStore _store;
  final Map<String, MediaUserState> _states = {};
  Future<void>? _loading;
  Future<void> _writes = Future<void>.value();

  String get _stateKey => 'remote-media-source:$connectionId';

  Future<void> load() => _loading ??= _load();

  Future<void> _load() async {
    _states.addAll(await _store.readStates(_stateKey));
  }

  MediaUserState stateFor(String resourceId) =>
      _states[resourceId] ?? const MediaUserState();

  Iterable<MapEntry<String, MediaUserState>> get entries => _states.entries;

  Future<void> setFavorite(String resourceId, bool value) async {
    await load();
    final current = stateFor(resourceId);
    _states[resourceId] = _copy(current, isFavorite: value);
    await _persist();
  }

  Future<void> setPlayed(String resourceId, bool value) async {
    await load();
    final current = stateFor(resourceId);
    _states[resourceId] = _copy(
      current,
      resumePosition: value ? Duration.zero : current.resumePosition,
      isPlayed: value,
    );
    await _persist();
  }

  Future<void> record(String resourceId, MediaPlaybackProgress progress) async {
    await load();
    if (progress.position.isNegative || progress.duration?.isNegative == true) {
      throw const MediaSourceException(
        'Playback positions cannot be negative.',
      );
    }
    final current = stateFor(resourceId);
    final duration = progress.duration;
    final position = duration != null && progress.position > duration
        ? duration
        : progress.position;
    final completed =
        progress.completed || (duration != null && position >= duration);
    _states[resourceId] = _copy(
      current,
      resumePosition: completed ? Duration.zero : position,
      lastPlayedAt: progress.updatedAt ?? DateTime.now().toUtc(),
      isPlayed: completed || current.isPlayed,
    );
    await _persist();
  }

  Future<void> rememberSubtitle(String resourceId, String? label) async {
    await load();
    final normalized = label?.trim();
    final current = stateFor(resourceId);
    _states[resourceId] = MediaUserState(
      isFavorite: current.isFavorite,
      resumePosition: current.resumePosition,
      lastPlayedAt: current.lastPlayedAt,
      isPlayed: current.isPlayed,
      externalSubtitleLabel: normalized?.isNotEmpty == true ? normalized : null,
      externalSubtitlesDisabled: normalized == null || normalized.isEmpty,
    );
    await _persist();
  }

  MediaUserState _copy(
    MediaUserState value, {
    bool? isFavorite,
    Duration? resumePosition,
    DateTime? lastPlayedAt,
    bool? isPlayed,
    String? externalSubtitleLabel,
    bool? externalSubtitlesDisabled,
  }) => MediaUserState(
    isFavorite: isFavorite ?? value.isFavorite,
    resumePosition: resumePosition ?? value.resumePosition,
    lastPlayedAt: lastPlayedAt ?? value.lastPlayedAt,
    isPlayed: isPlayed ?? value.isPlayed,
    externalSubtitleLabel: externalSubtitleLabel ?? value.externalSubtitleLabel,
    externalSubtitlesDisabled:
        externalSubtitlesDisabled ?? value.externalSubtitlesDisabled,
  );

  Future<void> _persist() {
    _writes = _writes.then(
      (_) => _store.writeStates(_stateKey, Map.of(_states)),
      onError: (_, _) => _store.writeStates(_stateKey, Map.of(_states)),
    );
    return _writes;
  }
}
