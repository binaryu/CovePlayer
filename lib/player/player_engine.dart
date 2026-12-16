import '../core/domain/danmaku_models.dart';
import '../core/domain/media_source.dart';

enum PlayerEngineType { media3, mpv, mdk }

const playerMinimumSpeed = 0.25;
const playerMaximumSpeed = 8.0;
const playerSpeedPresets = <double>[
  0.25,
  0.5,
  0.75,
  1.0,
  1.25,
  1.5,
  2.0,
  3.0,
  5.0,
  8.0,
];

double? parsePlayerSpeed(String value) {
  final speed = double.tryParse(value.trim());
  if (speed == null || !speed.isFinite) return null;
  if (speed < playerMinimumSpeed || speed > playerMaximumSpeed) return null;
  return speed;
}

enum PlayerPlaybackState { idle, ready, playing, paused, completed, failed }

class PlayerCapabilities {
  const PlayerCapabilities({
    required this.supportsFrameStep,
    required this.supportsExternalAudio,
    required this.supportsVolume,
  });

  const PlayerCapabilities.media3()
    : supportsFrameStep = false,
      supportsExternalAudio = false,
      supportsVolume = false;

  const PlayerCapabilities.mpv()
    : supportsFrameStep = true,
      supportsExternalAudio = true,
      supportsVolume = true;

  factory PlayerCapabilities.forEngine(PlayerEngineType type) => switch (type) {
    PlayerEngineType.media3 => const PlayerCapabilities.media3(),
    PlayerEngineType.mpv => const PlayerCapabilities.mpv(),
    PlayerEngineType.mdk => const PlayerCapabilities(
      supportsFrameStep: true,
      supportsExternalAudio: true,
      supportsVolume: true,
    ),
  };

  final bool supportsFrameStep;
  final bool supportsExternalAudio;
  final bool supportsVolume;
}

enum PlayerCommand {
  setSpeed,
  setVolume,
  frameStep,
  selectTrack,
  addSubtitle,
  addExternalAudio,
}

/// Commands shared by the player surface and each native playback backend.
/// The page does not need to know whether a command is a MethodChannel call
/// or a media_kit operation.
abstract interface class PlayerCommandExecutor {
  PlayerCapabilities get capabilities;

  Future<void> execute(
    PlayerCommand command, {
    Map<String, Object?> arguments = const {},
  });
}

class PlayerSource {
  const PlayerSource({
    required this.url,
    this.title = '未命名媒体',
    this.subtitle,
    this.artworkUri,
    this.headers = const {},
    this.mediaHeaders,
    this.externalSubtitles = const [],
    this.externalAudioTracks = const [],
    this.externalAudioFailures = const [],
    this.danmakuComments = const [],
    this.danmakuProvider,
    this.danmakuTracks = const [],
    this.offlineCacheKey,
    this.offlineOnly = false,
  });

  final Uri url;
  final String title;
  final String? subtitle;
  final Uri? artworkUri;
  final Map<String, String> headers;
  final Map<String, String>? mediaHeaders;

  Map<String, String> get requestHeaders => mediaHeaders ?? headers;
  final List<PlayerSubtitle> externalSubtitles;
  final List<PlayerAudioTrack> externalAudioTracks;
  final List<PlayerAudioTrackFailure> externalAudioFailures;

  /// Explicitly supplied comments. Emby/Jellyfin do not expose a danmaku API.
  final List<DanmakuComment> danmakuComments;
  final DanmakuProvider? danmakuProvider;
  final List<DanmakuTrack> danmakuTracks;
  final String? offlineCacheKey;
  final bool offlineOnly;

  PlayerSource copyWith({
    Uri? url,
    String? title,
    String? subtitle,
    Uri? artworkUri,
    Map<String, String>? headers,
    Map<String, String>? mediaHeaders,
    List<PlayerSubtitle>? externalSubtitles,
    List<PlayerAudioTrack>? externalAudioTracks,
    List<PlayerAudioTrackFailure>? externalAudioFailures,
    List<DanmakuComment>? danmakuComments,
    DanmakuProvider? danmakuProvider,
    List<DanmakuTrack>? danmakuTracks,
    String? offlineCacheKey,
    bool? offlineOnly,
  }) => PlayerSource(
    url: url ?? this.url,
    title: title ?? this.title,
    subtitle: subtitle ?? this.subtitle,
    artworkUri: artworkUri ?? this.artworkUri,
    headers: headers ?? this.headers,
    mediaHeaders: mediaHeaders ?? this.mediaHeaders,
    externalSubtitles: externalSubtitles ?? this.externalSubtitles,
    externalAudioTracks: externalAudioTracks ?? this.externalAudioTracks,
    externalAudioFailures: externalAudioFailures ?? this.externalAudioFailures,
    danmakuComments: danmakuComments ?? this.danmakuComments,
    danmakuProvider: danmakuProvider ?? this.danmakuProvider,
    danmakuTracks: danmakuTracks ?? this.danmakuTracks,
    offlineCacheKey: offlineCacheKey ?? this.offlineCacheKey,
    offlineOnly: offlineOnly ?? this.offlineOnly,
  );
}

class PlayerSubtitle {
  const PlayerSubtitle({
    required this.url,
    required this.label,
    this.codec,
    this.companionUrl,
    this.selectedByDefault = false,
    this.cues = const [],
  });

  final Uri url;
  final String label;
  final String? codec;
  final Uri? companionUrl;
  final bool selectedByDefault;
  final List<MediaSubtitleCue> cues;

  bool get isVobSubSidecar =>
      codec?.trim().toLowerCase() == 'vobsub' ||
      (url.pathSegments.isNotEmpty &&
          url.pathSegments.last.toLowerCase().endsWith('.idx'));
}

class PlayerAudioTrack {
  const PlayerAudioTrack({
    required this.url,
    required this.label,
    this.codec,
    this.language,
    this.selectedByDefault = false,
  });

  final Uri url;
  final String label;
  final String? codec;
  final String? language;
  final bool selectedByDefault;
}

/// A source-provided external audio track that the active backend could not
/// open. It remains visible for diagnosis without becoming selectable.
class PlayerAudioTrackFailure {
  const PlayerAudioTrackFailure({
    required this.label,
    required this.message,
    this.codec,
    this.language,
    this.sourceKey,
  });

  final String label;
  final String message;
  final String? codec;
  final String? language;

  /// Opaque, in-memory identity used to keep distinct sidecars separate.
  /// It must never be displayed or written to diagnostics.
  final String? sourceKey;
}

List<PlayerAudioTrack> deduplicatePlayerAudioTracks(
  Iterable<PlayerAudioTrack> tracks,
) {
  final values = <PlayerAudioTrack>[];
  final indexes = <String, int>{};
  for (final track in tracks) {
    final key = track.url.toString();
    final existing = indexes[key];
    if (existing == null) {
      indexes[key] = values.length;
      values.add(track);
      continue;
    }
    if (track.selectedByDefault && !values[existing].selectedByDefault) {
      values[existing] = track;
    }
  }
  return List.unmodifiable(values);
}

String playerAudioTrackFailureIdentity(PlayerAudioTrackFailure failure) {
  final sourceKey = failure.sourceKey?.trim();
  if (sourceKey != null && sourceKey.isNotEmpty) return sourceKey;
  return '${failure.label}\u0000${failure.codec ?? ''}\u0000'
      '${failure.language ?? ''}\u0000${failure.message}';
}

class PlayerState {
  const PlayerState({
    required this.engine,
    required this.playbackState,
    this.position = Duration.zero,
    this.duration,
    this.error,
  });

  const PlayerState.idle({required PlayerEngineType engine})
    : this(engine: engine, playbackState: PlayerPlaybackState.idle);

  final PlayerEngineType engine;
  final PlayerPlaybackState playbackState;
  final Duration position;
  final Duration? duration;
  final String? error;

  bool get isPlaying => playbackState == PlayerPlaybackState.playing;

  PlayerState copyWith({
    PlayerPlaybackState? playbackState,
    Duration? position,
    Duration? duration,
    String? error,
  }) {
    return PlayerState(
      engine: engine,
      playbackState: playbackState ?? this.playbackState,
      position: position ?? this.position,
      duration: duration ?? this.duration,
      error: error,
    );
  }
}

abstract interface class PlayerEngine {
  PlayerEngineType get type;
  PlayerCapabilities get capabilities;
  PlayerCommandExecutor get commands;
  Stream<PlayerState> get states;

  Future<void> load(PlayerSource source);
  Future<void> play();
  Future<void> pause();
  Future<void> seek(Duration position);
  Future<void> dispose();
}
