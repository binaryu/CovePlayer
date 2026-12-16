import 'package:cove_player/features/player/playback_completion_policy.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('sleep after current item wins over looping and automatic advance', () {
    expect(
      PlaybackCompletionPolicy.resolve(
        stopAfterCurrentItem: true,
        repeatCurrent: true,
        hasCompletionTarget: true,
        isAudio: true,
      ),
      PlaybackCompletionAction.pauseForSleepTimer,
    );
  });

  test('audio queues advance immediately while video keeps a countdown', () {
    expect(
      PlaybackCompletionPolicy.resolve(
        stopAfterCurrentItem: false,
        repeatCurrent: false,
        hasCompletionTarget: true,
        isAudio: true,
      ),
      PlaybackCompletionAction.advanceImmediately,
    );
    expect(
      PlaybackCompletionPolicy.resolve(
        stopAfterCurrentItem: false,
        repeatCurrent: false,
        hasCompletionTarget: true,
        isAudio: false,
      ),
      PlaybackCompletionAction.showAdvanceCountdown,
    );
  });

  test('repeat one does not advance the queue', () {
    expect(
      PlaybackCompletionPolicy.resolve(
        stopAfterCurrentItem: false,
        repeatCurrent: true,
        hasCompletionTarget: true,
        isAudio: false,
      ),
      PlaybackCompletionAction.repeatCurrent,
    );
  });
}
