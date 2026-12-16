enum PlaybackCompletionAction {
  stop,
  pauseForSleepTimer,
  repeatCurrent,
  advanceImmediately,
  showAdvanceCountdown,
}

/// Keeps end-of-item behavior independent from platform player callbacks.
class PlaybackCompletionPolicy {
  const PlaybackCompletionPolicy._();

  static PlaybackCompletionAction resolve({
    required bool stopAfterCurrentItem,
    required bool repeatCurrent,
    required bool hasCompletionTarget,
    required bool isAudio,
  }) {
    if (stopAfterCurrentItem) {
      return PlaybackCompletionAction.pauseForSleepTimer;
    }
    if (repeatCurrent) return PlaybackCompletionAction.repeatCurrent;
    if (!hasCompletionTarget) return PlaybackCompletionAction.stop;
    return isAudio
        ? PlaybackCompletionAction.advanceImmediately
        : PlaybackCompletionAction.showAdvanceCountdown;
  }
}
