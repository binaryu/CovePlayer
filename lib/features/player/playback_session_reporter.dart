import 'dart:async';

/// The reporting data shared by Start, Progress, and Stop callbacks.
class PlaybackSessionSnapshot {
  const PlaybackSessionSnapshot({
    required this.position,
    required this.isPaused,
    this.duration,
    this.audioStreamIndex,
    this.subtitleStreamIndex,
  });

  final Duration position;
  final bool isPaused;
  final Duration? duration;
  final int? audioStreamIndex;
  final int? subtitleStreamIndex;
}

/// Sends one lifecycle report without coupling the reporter to transport code.
typedef PlaybackSessionReport =
    FutureOr<void> Function(PlaybackSessionSnapshot snapshot);

/// A cancellable periodic trigger used by [PlaybackSessionReporter].
abstract interface class PlaybackSessionTimer {
  void cancel();
}

/// Creates the periodic trigger used for progress reports.
typedef PlaybackSessionTimerFactory =
    PlaybackSessionTimer Function(
      Duration interval,
      Future<void> Function() onTick,
    );

/// Coordinates one server playback session.
///
/// Call [onReady] when the player first becomes ready, call
/// [onPlaybackStateChanged] for play and pause transitions, and keep the
/// position current with [updateSnapshot]. A reporter represents one session;
/// after [stop], it cannot be started again.
class PlaybackSessionReporter {
  PlaybackSessionReporter({
    required this.onStart,
    required this.onProgress,
    required this.onStop,
    this.progressInterval = const Duration(seconds: 5),
    PlaybackSessionTimerFactory? timerFactory,
  }) : _timerFactory = timerFactory ?? _createPeriodicTimer {
    if (progressInterval <= Duration.zero) {
      throw ArgumentError.value(
        progressInterval,
        'progressInterval',
        'must be greater than zero',
      );
    }
  }

  final PlaybackSessionReport onStart;
  final PlaybackSessionReport onProgress;
  final PlaybackSessionReport onStop;
  final Duration progressInterval;
  final PlaybackSessionTimerFactory _timerFactory;

  PlaybackSessionSnapshot? _snapshot;
  PlaybackSessionTimer? _timer;
  Future<void> _pending = Future<void>.value();
  Future<void>? _stopFuture;
  var _started = false;
  var _stopped = false;
  bool? _lastReportedIsPaused;

  bool get isStarted => _started;
  bool get isStopped => _stopped;

  /// Replaces the snapshot used by the next periodic or final report.
  void updateSnapshot(PlaybackSessionSnapshot snapshot) {
    if (_stopped) return;
    _snapshot = snapshot;
  }

  /// Starts reporting after the player is ready. Repeated ready events are
  /// intentionally ignored.
  Future<void> onReady(PlaybackSessionSnapshot snapshot) {
    if (_stopped) return Future<void>.value();
    _snapshot = snapshot;
    return _startIfNeeded();
  }

  /// Reports a play or pause transition immediately after a session starts.
  ///
  /// A first playing event may start the session when a ready event is not
  /// available from the underlying player.
  Future<void> onPlaybackStateChanged(PlaybackSessionSnapshot snapshot) {
    if (_stopped) return Future<void>.value();
    _snapshot = snapshot;
    if (!_started) {
      return snapshot.isPaused ? Future<void>.value() : _startIfNeeded();
    }
    if (_lastReportedIsPaused != snapshot.isPaused) {
      _lastReportedIsPaused = snapshot.isPaused;
      return _reportProgress();
    }
    return Future<void>.value();
  }

  /// Stops the session once and waits for its final report to finish.
  Future<void> stop({PlaybackSessionSnapshot? snapshot}) {
    final existingStop = _stopFuture;
    if (existingStop != null) return existingStop;

    if (snapshot != null) _snapshot = snapshot;
    _stopped = true;
    _timer?.cancel();
    _timer = null;

    final latest = _snapshot;
    if (!_started || latest == null) {
      return _stopFuture = Future<void>.value();
    }
    return _stopFuture = _enqueue(() => onStop(latest));
  }

  /// An alias for [stop] for owners that dispose their player resources.
  Future<void> dispose({PlaybackSessionSnapshot? snapshot}) =>
      stop(snapshot: snapshot);

  Future<void> _startIfNeeded() {
    if (_started || _stopped) return Future<void>.value();
    final snapshot = _snapshot;
    if (snapshot == null) return Future<void>.value();

    _started = true;
    _lastReportedIsPaused = snapshot.isPaused;
    _timer = _timerFactory(progressInterval, _reportProgress);
    return _enqueue(() => onStart(snapshot));
  }

  Future<void> _reportProgress() {
    if (!_started || _stopped) return Future<void>.value();
    final snapshot = _snapshot;
    if (snapshot == null) return Future<void>.value();
    return _enqueue(() => onProgress(snapshot));
  }

  Future<void> _enqueue(FutureOr<void> Function() callback) {
    final report = _pending.then<void>((_) => Future<void>.sync(callback));
    _pending = report.then<void>(
      (_) {},
      onError: (Object error, StackTrace stackTrace) {
        // 继续执行队列，但不能让未 await 的定时上报静默失败。
        Zone.current.handleUncaughtError(error, stackTrace);
      },
    );
    return report;
  }

  static PlaybackSessionTimer _createPeriodicTimer(
    Duration interval,
    Future<void> Function() onTick,
  ) => _PeriodicPlaybackSessionTimer(interval, onTick);
}

class _PeriodicPlaybackSessionTimer implements PlaybackSessionTimer {
  _PeriodicPlaybackSessionTimer(
    Duration interval,
    Future<void> Function() onTick,
  ) {
    late void Function() dispatchTick;
    void finishTick() {
      _pendingTick = null;
      if (_missedTick && _timer.isActive) {
        _missedTick = false;
        dispatchTick();
      }
    }

    dispatchTick = () {
      if (_pendingTick != null) {
        _missedTick = true;
        return;
      }
      final tick = onTick();
      _pendingTick = tick;
      unawaited(
        tick.then<void>(
          (_) => finishTick(),
          onError: (Object error, StackTrace stackTrace) => finishTick(),
        ),
      );
    };
    _timer = Timer.periodic(interval, (_) => dispatchTick());
  }

  late final Timer _timer;
  Future<void>? _pendingTick;
  bool _missedTick = false;

  @override
  void cancel() => _timer.cancel();
}
