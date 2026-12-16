/// Owns the generation of the currently rendered playback session.
///
/// Negotiating a replacement is asynchronous. A token makes the caller prove
/// that it still owns the current session before it stops the old player or
/// installs a newly negotiated source.
class PlaybackRunToken {
  const PlaybackRunToken._({required this.run, required this.transition});

  final int run;
  final int transition;
}

class PlaybackRunGuard {
  int _run = 0;
  int _transition = 0;

  int get run => _run;

  PlaybackRunToken snapshot() =>
      PlaybackRunToken._(run: _run, transition: _transition);

  PlaybackRunToken beginReplacement() =>
      PlaybackRunToken._(run: _run, transition: ++_transition);

  void invalidatePendingReplacements() {
    _transition += 1;
  }

  bool isCurrent(PlaybackRunToken token) =>
      token.run == _run && token.transition == _transition;

  /// Commits a source replacement and advances the renderer session.
  ///
  /// Returns false when a newer transition has superseded [token].
  bool commit(PlaybackRunToken token) {
    if (!isCurrent(token)) return false;
    _run += 1;
    return true;
  }
}
