import 'dart:async';

typedef LinuxMprisCommandHandler = FutureOr<void> Function();
typedef LinuxMprisSeekHandler = FutureOr<void> Function(Duration target);

class LinuxMprisSnapshot {
  const LinuxMprisSnapshot({
    this.title = '',
    this.subtitle = '',
    this.artworkUrl,
    this.playing = false,
    this.position = Duration.zero,
    this.duration = Duration.zero,
    this.canGoNext = false,
    this.canGoPrevious = false,
    this.canSeek = false,
    this.speed = 1.0,
  });

  final String title;
  final String subtitle;
  final String? artworkUrl;
  final bool playing;
  final Duration position;
  final Duration duration;
  final bool canGoNext;
  final bool canGoPrevious;
  final bool canSeek;
  final double speed;
}

class LinuxMprisService {
  LinuxMprisService({
    this.onPlay,
    this.onPause,
    this.onPlayPause,
    this.onStop,
    this.onNext,
    this.onPrevious,
    this.onSeek,
  });

  final LinuxMprisCommandHandler? onPlay;
  final LinuxMprisCommandHandler? onPause;
  final LinuxMprisCommandHandler? onPlayPause;
  final LinuxMprisCommandHandler? onStop;
  final LinuxMprisCommandHandler? onNext;
  final LinuxMprisCommandHandler? onPrevious;
  final LinuxMprisSeekHandler? onSeek;

  Future<void> start() async {}

  void update(LinuxMprisSnapshot snapshot) {}

  Future<void> dispose() async {}
}
