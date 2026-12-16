enum LanRemoteCommandType {
  togglePlayback,
  play,
  pause,
  seekBy,
  seekTo,
  setVolume,
  previous,
  next,
  navigateUp,
  navigateDown,
  navigateLeft,
  navigateRight,
  activate,
  back,
}

class LanRemoteCommand {
  const LanRemoteCommand(this.type, {this.value});

  final LanRemoteCommandType type;
  final double? value;
}

class LanRemotePlaybackState {
  const LanRemotePlaybackState({
    required this.available,
    this.title,
    this.subtitle,
    this.position = Duration.zero,
    this.duration = Duration.zero,
    this.playing = false,
    this.canSeek = false,
    this.canSetVolume = false,
    this.volume = 100,
    this.canGoPrevious = false,
    this.canGoNext = false,
  });

  const LanRemotePlaybackState.unavailable() : this(available: false);

  final bool available;
  final String? title;
  final String? subtitle;
  final Duration position;
  final Duration duration;
  final bool playing;
  final bool canSeek;
  final bool canSetVolume;
  final double volume;
  final bool canGoPrevious;
  final bool canGoNext;

  Map<String, Object?> toJson() => {
    'available': available,
    'title': title,
    'subtitle': subtitle,
    'positionMs': position.inMilliseconds,
    'durationMs': duration.inMilliseconds,
    'playing': playing,
    'canSeek': canSeek,
    'canSetVolume': canSetVolume,
    'volume': volume,
    'canGoPrevious': canGoPrevious,
    'canGoNext': canGoNext,
  };
}
