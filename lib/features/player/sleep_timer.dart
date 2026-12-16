import 'dart:async';

import 'package:flutter/foundation.dart';

/// The quick durations shown in the player sleep-timer panel.
class SleepTimerPreset {
  const SleepTimerPreset(this.minutes) : assert(minutes > 0);

  static const options = <SleepTimerPreset>[
    SleepTimerPreset(15),
    SleepTimerPreset(30),
    SleepTimerPreset(45),
    SleepTimerPreset(60),
  ];

  final int minutes;

  Duration get duration => Duration(minutes: minutes);
}

enum SleepTimerMode { inactive, countdown, afterCurrentItem }

/// Immutable state exposed by a [SleepTimerController].
class SleepTimerState {
  const SleepTimerState._({required this.mode, this.duration})
    : assert(
        mode != SleepTimerMode.countdown ||
            (duration != null && duration > Duration.zero),
      );

  const SleepTimerState.inactive() : this._(mode: SleepTimerMode.inactive);

  const SleepTimerState.countdown(Duration duration)
    : this._(mode: SleepTimerMode.countdown, duration: duration);

  const SleepTimerState.afterCurrentItem()
    : this._(mode: SleepTimerMode.afterCurrentItem);

  final SleepTimerMode mode;
  final Duration? duration;

  bool get isActive => mode != SleepTimerMode.inactive;
  bool get isCountdown => mode == SleepTimerMode.countdown;
  bool get stopsAfterCurrentItem => mode == SleepTimerMode.afterCurrentItem;

  @override
  bool operator ==(Object other) =>
      other is SleepTimerState &&
      other.mode == mode &&
      other.duration == duration;

  @override
  int get hashCode => Object.hash(mode, duration);
}

/// A cancellable one-shot trigger used by [SleepTimerController].
abstract interface class SleepTimerHandle {
  void cancel();
}

typedef SleepTimerHandleFactory =
    SleepTimerHandle Function(Duration duration, VoidCallback onElapsed);

/// Owns one player-session sleep timer.
///
/// The timer intentionally has no persistence. Call
/// [cancelForPlaybackReplacement] before replacing a player source, engine,
/// or playback run. [completeCurrentItem] consumes the after-current-item
/// mode so the caller can pause playback before any autoplay or repeat logic.
class SleepTimerController extends ChangeNotifier {
  SleepTimerController({SleepTimerHandleFactory? timerFactory, this.onElapsed})
    : _timerFactory = timerFactory ?? _createTimer;

  final SleepTimerHandleFactory _timerFactory;
  final VoidCallback? onElapsed;

  SleepTimerHandle? _timer;
  SleepTimerState _state = const SleepTimerState.inactive();
  final Stopwatch _countdownClock = Stopwatch();
  var _generation = 0;
  var _disposed = false;

  SleepTimerState get state => _state;

  Duration? get remaining {
    final duration = _state.duration;
    if (!_state.isCountdown || duration == null) return null;
    final remaining = duration - _countdownClock.elapsed;
    return remaining.isNegative ? Duration.zero : remaining;
  }

  /// Starts a countdown for one of [SleepTimerPreset.options].
  void startPreset(SleepTimerPreset preset) => start(preset.duration);

  /// Starts a positive, session-only countdown.
  void start(Duration duration) {
    _checkNotDisposed();
    if (duration <= Duration.zero) {
      throw ArgumentError.value(
        duration,
        'duration',
        'must be greater than zero',
      );
    }

    _cancelTimer();
    final generation = ++_generation;
    _state = SleepTimerState.countdown(duration);
    _countdownClock.start();
    _timer = _timerFactory(duration, () => _expireCountdown(generation));
    notifyListeners();
  }

  /// Pauses when the current item reports completion instead of advancing or
  /// repeating. It does not start a wall-clock timer.
  void stopAfterCurrentItem() {
    _checkNotDisposed();
    _cancelTimer();
    _generation += 1;
    _state = const SleepTimerState.afterCurrentItem();
    notifyListeners();
  }

  /// Consumes an active after-current-item timer.
  ///
  /// Returns `true` only once, allowing the player to pause and skip its
  /// normal completion behavior.
  bool completeCurrentItem() {
    if (_disposed || !_state.stopsAfterCurrentItem) return false;
    _deactivate();
    return true;
  }

  /// Clears either sleep-timer mode. Repeated cancellation is a no-op.
  void cancel() {
    if (_disposed || !_state.isActive) return;
    _deactivate();
  }

  /// Clears the timer at the boundary between two playback runs.
  void cancelForPlaybackReplacement() => cancel();

  void _expireCountdown(int generation) {
    if (_disposed || generation != _generation || !_state.isCountdown) {
      return;
    }
    _timer = null;
    _countdownClock
      ..stop()
      ..reset();
    _generation += 1;
    _state = const SleepTimerState.inactive();
    notifyListeners();
    onElapsed?.call();
  }

  void _deactivate() {
    _cancelTimer();
    _generation += 1;
    _state = const SleepTimerState.inactive();
    notifyListeners();
  }

  void _cancelTimer() {
    _timer?.cancel();
    _timer = null;
    _countdownClock
      ..stop()
      ..reset();
  }

  void _checkNotDisposed() {
    if (_disposed) {
      throw StateError('SleepTimerController has been disposed.');
    }
  }

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _cancelTimer();
    _generation += 1;
    _state = const SleepTimerState.inactive();
    super.dispose();
  }

  static SleepTimerHandle _createTimer(
    Duration duration,
    VoidCallback onElapsed,
  ) => _OneShotSleepTimer(duration, onElapsed);
}

class _OneShotSleepTimer implements SleepTimerHandle {
  _OneShotSleepTimer(Duration duration, VoidCallback onElapsed)
    : _timer = Timer(duration, onElapsed);

  final Timer _timer;

  @override
  void cancel() => _timer.cancel();
}
