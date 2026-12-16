import 'package:cove_player/features/player/sleep_timer.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('offers the four supported quick durations', () {
    expect(SleepTimerPreset.options.map((preset) => preset.minutes), [
      15,
      30,
      45,
      60,
    ]);
  });

  test('starts a positive custom countdown and pauses once at expiry', () {
    final timers = _FakeTimerFactory();
    var elapsed = 0;
    final controller = SleepTimerController(
      timerFactory: timers.call,
      onElapsed: () => elapsed += 1,
    );

    controller.start(const Duration(seconds: 3));

    expect(controller.state.mode, SleepTimerMode.countdown);
    expect(controller.state.duration, const Duration(seconds: 3));
    expect(timers.timer.duration, const Duration(seconds: 3));

    timers.timer.fire();
    timers.timer.fire();

    expect(elapsed, 1);
    expect(controller.state, const SleepTimerState.inactive());
    controller.dispose();
  });

  test('rejects a zero or negative custom duration', () {
    final controller = SleepTimerController(
      timerFactory: _FakeTimerFactory().call,
    );

    expect(() => controller.start(Duration.zero), throwsArgumentError);
    expect(
      () => controller.start(const Duration(seconds: -1)),
      throwsArgumentError,
    );
    controller.dispose();
  });

  test(
    'replacing a playback run cancels its timer and ignores stale expiry',
    () {
      final timers = _FakeTimerFactory();
      var elapsed = 0;
      final controller = SleepTimerController(
        timerFactory: timers.call,
        onElapsed: () => elapsed += 1,
      );

      controller.startPreset(SleepTimerPreset.options.first);
      final timer = timers.timer;
      controller.cancelForPlaybackReplacement();
      timer.fire();

      expect(timer.isCancelled, isTrue);
      expect(elapsed, 0);
      expect(controller.state, const SleepTimerState.inactive());
      controller.dispose();
    },
  );

  test('after-current-item mode is consumed before autoplay can run', () {
    final timers = _FakeTimerFactory();
    final controller = SleepTimerController(timerFactory: timers.call);

    controller.stopAfterCurrentItem();

    expect(controller.state.stopsAfterCurrentItem, isTrue);
    expect(timers.timers, isEmpty);
    expect(controller.completeCurrentItem(), isTrue);
    expect(controller.completeCurrentItem(), isFalse);
    expect(controller.state, const SleepTimerState.inactive());
    controller.dispose();
  });

  test('dispose cancels an active timer and ignores a late callback', () {
    final timers = _FakeTimerFactory();
    var elapsed = 0;
    final controller = SleepTimerController(
      timerFactory: timers.call,
      onElapsed: () => elapsed += 1,
    );

    controller.start(const Duration(minutes: 15));
    final timer = timers.timer;
    controller.dispose();
    timer.fire();

    expect(timer.isCancelled, isTrue);
    expect(elapsed, 0);
  });
}

class _FakeTimerFactory {
  final List<_FakeTimer> timers = [];

  _FakeTimer get timer => timers.single;

  SleepTimerHandle call(Duration duration, void Function() onElapsed) {
    final timer = _FakeTimer(duration, onElapsed);
    timers.add(timer);
    return timer;
  }
}

class _FakeTimer implements SleepTimerHandle {
  _FakeTimer(this.duration, this._onElapsed);

  final Duration duration;
  final void Function() _onElapsed;
  var isCancelled = false;

  void fire() => _onElapsed();

  @override
  void cancel() {
    isCancelled = true;
  }
}
