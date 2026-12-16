import '../../core/simkl/simkl_service.dart';
import '../library/media_item.dart';

class SimklPlaybackReporter {
  SimklPlaybackReporter(this.simkl);

  final SimklService simkl;
  Future<void> _operation = Future<void>.value();
  _SimklPlaybackSession? _session;
  bool _failed = false;

  bool get hasSession => _session != null;

  void update({
    required MediaItem item,
    required String serverId,
    required bool playing,
    required bool buffering,
    required Duration position,
    required Duration duration,
    required Map<String, Object> media,
    required int syncRevision,
  }) {
    if (_failed) return;
    if (!simkl.playbackSyncEnabled ||
        syncRevision != simkl.playbackSyncRevision) {
      _session = null;
      return;
    }
    if (item.type != 'Episode' && item.type != 'Movie') return;
    if (duration <= Duration.zero) return;
    var session = _session;
    if (session != null &&
        (session.itemId != item.id || session.serverId != serverId)) {
      stop(position: session.position, duration: session.duration);
      session = null;
    }
    if (session == null) {
      if (buffering || !playing) return;
      session = _SimklPlaybackSession(
        itemId: item.id,
        serverId: serverId,
        media: media,
        syncRevision: syncRevision,
        position: position,
        duration: duration,
      );
      _session = session;
    }
    session.position = position;
    session.duration = duration;
    if (buffering || session.playing == playing) return;
    if (!playing && session.playing != true) return;
    session.playing = playing;
    _send(session, playing ? 'start' : 'pause', position, duration);
  }

  void stop({
    required Duration position,
    required Duration duration,
    bool completed = false,
  }) {
    final session = _session;
    _session = null;
    if (session == null) return;
    final effectiveDuration = duration > Duration.zero
        ? duration
        : session.duration;
    final effectivePosition = completed ? effectiveDuration : position;
    _send(session, 'stop', effectivePosition, effectiveDuration);
  }

  Future<bool> waitForPending() async {
    await _operation;
    return !_failed;
  }

  void abandonSession() => _session = null;

  void saveProgress({required Duration position, required Duration duration}) {
    final session = _session;
    _session = null;
    if (session == null) return;
    final effectiveDuration = duration > Duration.zero
        ? duration
        : session.duration;
    _send(session, 'pause', position, effectiveDuration);
  }

  void switchSource({required String itemId, required String serverId}) {
    final session = _session;
    if (session == null) return;
    session.itemId = itemId;
    session.serverId = serverId;
  }

  void acknowledgeFailure() => _failed = false;

  void _send(
    _SimklPlaybackSession session,
    String action,
    Duration position,
    Duration duration,
  ) {
    final progress = position.inMilliseconds * 100 / duration.inMilliseconds;
    _operation = _operation.then((_) async {
      if (_failed) return;
      try {
        await simkl.scrobble(
          action: action,
          progress: progress,
          media: session.media,
          syncRevision: session.syncRevision,
        );
      } on Object catch (error) {
        _failed = true;
        simkl.reportSyncError(error);
      }
    });
  }
}

class _SimklPlaybackSession {
  _SimklPlaybackSession({
    required this.itemId,
    required this.serverId,
    required this.media,
    required this.syncRevision,
    required this.position,
    required this.duration,
  });

  String itemId;
  String serverId;
  final Map<String, Object> media;
  final int syncRevision;

  Duration position;
  Duration duration;
  bool? playing;
}
