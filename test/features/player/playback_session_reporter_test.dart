import 'dart:async';

import 'package:cove_player/features/player/playback_session_reporter.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('PlaybackSessionReporter', () {
    test(
      'starts once when playing arrives before repeated ready events',
      () async {
        final starts = <PlaybackSessionSnapshot>[];
        final timers = _FakeTimerFactory();
        final reporter = _reporter(timers, onStart: starts.add);

        await reporter.onPlaybackStateChanged(_snapshot(seconds: 1));
        await reporter.onReady(_snapshot(seconds: 2));
        await reporter.onPlaybackStateChanged(_snapshot(seconds: 3));

        expect(starts, hasLength(1));
        expect(starts.single.position, const Duration(seconds: 1));
        expect(timers.timers, hasLength(1));
        await reporter.stop();
      },
    );

    test(
      'uses the latest snapshot for progress on the five second ticker',
      () async {
        final progress = <PlaybackSessionSnapshot>[];
        final timers = _FakeTimerFactory();
        final reporter = _reporter(timers, onProgress: progress.add);

        await reporter.onReady(_snapshot(seconds: 1));
        reporter.updateSnapshot(_snapshot(seconds: 7));
        await timers.timer.fire();

        expect(timers.timer.interval, const Duration(seconds: 5));
        expect(progress, hasLength(1));
        expect(progress.single.position, const Duration(seconds: 7));
        await reporter.stop();
        expect(timers.timer.isCancelled, isTrue);
      },
    );

    test(
      'reports play and pause transitions without duplicating a state',
      () async {
        final progress = <PlaybackSessionSnapshot>[];
        final timers = _FakeTimerFactory();
        final reporter = _reporter(timers, onProgress: progress.add);

        await reporter.onReady(_snapshot(seconds: 1));
        reporter.updateSnapshot(_snapshot(seconds: 2, isPaused: true));
        await reporter.onPlaybackStateChanged(
          _snapshot(seconds: 2, isPaused: true),
        );
        await reporter.onPlaybackStateChanged(
          _snapshot(seconds: 3, isPaused: true),
        );
        await reporter.onPlaybackStateChanged(_snapshot(seconds: 4));

        expect(progress.map((snapshot) => snapshot.isPaused), [true, false]);
        await reporter.stop();
      },
    );

    test(
      'stops once, cancels the ticker, and waits for queued reports',
      () async {
        final events = <String>[];
        final startCompleter = Completer<void>();
        final timers = _FakeTimerFactory();
        final reporter = PlaybackSessionReporter(
          onStart: (_) async {
            events.add('start');
            await startCompleter.future;
          },
          onProgress: (_) {},
          onStop: (_) => events.add('stop'),
          timerFactory: timers.call,
        );

        final ready = reporter.onReady(_snapshot(seconds: 1));
        final firstStop = reporter.stop(snapshot: _snapshot(seconds: 9));
        final secondStop = reporter.stop(snapshot: _snapshot(seconds: 10));

        expect(identical(firstStop, secondStop), isTrue);
        expect(timers.timer.isCancelled, isTrue);
        startCompleter.complete();
        await Future.wait([ready, firstStop, secondStop]);

        expect(events, ['start', 'stop']);
      },
    );
  });
}

PlaybackSessionReporter _reporter(
  _FakeTimerFactory timers, {
  PlaybackSessionReport? onStart,
  PlaybackSessionReport? onProgress,
  PlaybackSessionReport? onStop,
}) => PlaybackSessionReporter(
  onStart: onStart ?? (_) {},
  onProgress: onProgress ?? (_) {},
  onStop: onStop ?? (_) {},
  timerFactory: timers.call,
);

PlaybackSessionSnapshot _snapshot({int seconds = 0, bool isPaused = false}) =>
    PlaybackSessionSnapshot(
      position: Duration(seconds: seconds),
      isPaused: isPaused,
    );

class _FakeTimerFactory {
  final List<_FakeTimer> timers = [];

  _FakeTimer get timer => timers.single;

  PlaybackSessionTimer call(Duration interval, Future<void> Function() onTick) {
    final timer = _FakeTimer(interval, onTick);
    timers.add(timer);
    return timer;
  }
}

class _FakeTimer implements PlaybackSessionTimer {
  _FakeTimer(this.interval, this._onTick);

  final Duration interval;
  final Future<void> Function() _onTick;
  var isCancelled = false;

  Future<void> fire() => _onTick();

  @override
  void cancel() {
    isCancelled = true;
  }
}
