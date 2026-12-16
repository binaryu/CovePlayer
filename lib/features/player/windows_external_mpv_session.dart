import 'dart:async';

import '../../core/diagnostics/runtime_diagnostic_log.dart';
import '../../core/storage/app_preferences.dart';
import '../library/local_media_state_store.dart';
import '../library/media_item.dart';
import '../library/media_server_repository.dart';
import '../servers/server.dart';
import 'danmaku/danmaku_models.dart';
import 'danmaku_ass_exporter.dart';
import 'playback_session_reporter.dart';
import 'playback_target.dart';
import 'windows_external_mpv_backend.dart';
import 'windows_external_mpv_config.dart';

class WindowsExternalMpvException implements Exception {
  const WindowsExternalMpvException(this.message);

  final String message;

  @override
  String toString() => message;
}

class WindowsExternalMpvReportingSession {
  const WindowsExternalMpvReportingSession({
    required this.reporter,
    required this.dispose,
  });

  final PlaybackSessionReporter reporter;
  final void Function() dispose;
}

typedef WindowsExternalMpvReportingSessionFactory =
    WindowsExternalMpvReportingSession Function(
      Server server,
      PlaybackTarget target,
    );

class WindowsExternalMpvSessionManager {
  WindowsExternalMpvSessionManager({
    WindowsExternalMpvBackend? backend,
    Future<WindowsExternalMpvConfig> Function()? loadConfig,
    WindowsExternalMpvReportingSessionFactory? reportingSessionFactory,
  }) : _backend = backend ?? createWindowsExternalMpvBackend(),
       _loadConfig = loadConfig ?? _loadSharedConfig,
       _reportingSessionFactory =
           reportingSessionFactory ?? _createReportingSession;

  static final shared = WindowsExternalMpvSessionManager();

  final WindowsExternalMpvBackend _backend;
  final Future<WindowsExternalMpvConfig> Function() _loadConfig;
  final WindowsExternalMpvReportingSessionFactory _reportingSessionFactory;
  WindowsExternalMpvSession? _activeSession;

  bool get hasActiveSession => _activeSession != null;

  Future<void> initialize() async {
    try {
      await _backend.cleanupStaleSessions();
    } on Object {
      // Stale temp cleanup cannot make application startup fail.
    }
  }

  Future<WindowsExternalMpvSession> launch({
    required Server server,
    required PlaybackTarget target,
    required PlaybackPreferences playbackPreferences,
    required bool ignoreInvalidCertificates,
    required String title,
    MediaItem? historyItem,
    MediaItem? historySeries,
    Iterable<DanmakuComment> danmakuComments = const [],
    bool startPaused = false,
    bool reportPlayback = true,
  }) async {
    if (_activeSession != null) {
      throw const WindowsExternalMpvException('已有受管 mpv 会话，请先关闭该 mpv 窗口');
    }
    final config = await _loadConfig();
    if (!config.isConfigured) {
      throw const WindowsExternalMpvException('请先在设置的 MPV 页面选择外部 mpv 可执行文件');
    }

    final comments = danmakuComments.toList(growable: false);
    final assContents = comments.isEmpty
        ? null
        : DanmakuAssExporter.export(
            comments,
            options: DanmakuAssOptions(
              timeOffsetMilliseconds:
                  playbackPreferences.danmakuTimeOffsetMilliseconds,
              filterRules: playbackPreferences.danmakuFilterRules,
              mergeDuplicates: playbackPreferences.danmakuMergeDuplicates,
              showScroll: playbackPreferences.danmakuShowScroll,
              showTop: playbackPreferences.danmakuShowTop,
              showBottom: playbackPreferences.danmakuShowBottom,
              fontSize: playbackPreferences.danmakuFontSize,
              area: playbackPreferences.danmakuArea,
              opacity: playbackPreferences.danmakuOpacity,
              bold: playbackPreferences.danmakuBold,
              strokeWidth: playbackPreferences.danmakuStrokeWidth,
              shadow: playbackPreferences.danmakuShadow,
              lineHeight: playbackPreferences.danmakuLineHeight,
              avoidOverlap: playbackPreferences.danmakuAvoidOverlap,
              maxRows: playbackPreferences.danmakuMaxRows,
              scrollMaxRows: playbackPreferences.danmakuScrollMaxRows,
              topMaxRows: playbackPreferences.danmakuTopMaxRows,
              bottomMaxRows: playbackPreferences.danmakuBottomMaxRows,
              convertToSimplified:
                  playbackPreferences.danmakuConvertToSimplified,
            ),
          );
    final spec = WindowsExternalMpvLaunchSpec(
      config: config,
      source: target.source,
      title: title,
      startPosition: target.resumePosition,
      ignoreInvalidCertificates: ignoreInvalidCertificates,
      mediaHeaders: target.mediaHeaders,
      assContents: assContents,
    );

    WindowsExternalMpvManagedProcess process;
    try {
      process = await _backend.launch(spec);
    } on WindowsExternalMpvBackendException catch (error) {
      throw WindowsExternalMpvException(error.message);
    } on Object {
      throw const WindowsExternalMpvException('无法启动受管 mpv 会话');
    }
    final reporting = reportPlayback
        ? _reportingSessionFactory(server, target)
        : null;
    final historyReporting = historyItem == null
        ? null
        : _createHistoryReportingSession(
            server,
            target,
            historyItem,
            historySeries,
          );
    final session = WindowsExternalMpvSession._(
      process,
      target.resumePosition,
      reporting,
      historyReporting,
      _release,
    );
    _activeSession = session;
    try {
      await session._initialize();
      if (!startPaused) await session.resume();
      return session;
    } on Object {
      await session._cancelBootstrap();
      rethrow;
    }
  }

  Future<void> detachForAppExit() async {
    final session = _activeSession;
    _activeSession = null;
    await session?._abandon();
  }

  void _release(WindowsExternalMpvSession session) {
    if (identical(_activeSession, session)) _activeSession = null;
  }

  static Future<WindowsExternalMpvConfig> _loadSharedConfig() async {
    final store = WindowsExternalMpvConfigStore.shared;
    await store.restore();
    return store.config;
  }

  static WindowsExternalMpvReportingSession _createReportingSession(
    Server server,
    PlaybackTarget target,
  ) {
    final repository = MediaServerRepository();

    Future<void> ignoreFailure(Future<void> report) async {
      try {
        await report;
      } on Object catch (error) {
        RuntimeDiagnosticLog.instance.record(
          level: RuntimeDiagnosticLevel.warning,
          category: RuntimeDiagnosticCategory.playback,
          event: 'playback_report_failed',
          fields: {'error': error},
        );
        // External playback remains usable when server reporting is unavailable.
      }
    }

    return WindowsExternalMpvReportingSession(
      reporter: PlaybackSessionReporter(
        onStart: (snapshot) => ignoreFailure(
          repository.reportStart(server, target, snapshot.position),
        ),
        onProgress: (snapshot) => ignoreFailure(
          repository.reportProgress(
            server,
            target,
            snapshot.position,
            isPaused: snapshot.isPaused,
          ),
        ),
        onStop: (snapshot) => ignoreFailure(
          repository.reportStopped(server, target, snapshot.position),
        ),
      ),
      dispose: repository.dispose,
    );
  }

  static WindowsExternalMpvReportingSession _createHistoryReportingSession(
    Server server,
    PlaybackTarget target,
    MediaItem item,
    MediaItem? series,
  ) {
    final store = LocalMediaStateStore.shared;

    Future<void> record(PlaybackSessionSnapshot snapshot) async {
      try {
        await store.recordServerPlayback(
          server: server,
          item: item,
          series: series,
          position: snapshot.position,
          duration:
              snapshot.duration ??
              target.mediaDuration ??
              (item.runtimeTicks == null
                  ? null
                  : Duration(microseconds: item.runtimeTicks! ~/ 10)),
        );
      } on Object catch (error) {
        RuntimeDiagnosticLog.instance.record(
          level: RuntimeDiagnosticLevel.warning,
          category: RuntimeDiagnosticCategory.playback,
          event: 'local_playback_history_write_failed',
          fields: {'error': error},
        );
      }
    }

    return WindowsExternalMpvReportingSession(
      reporter: PlaybackSessionReporter(
        onStart: record,
        onProgress: record,
        onStop: record,
      ),
      dispose: () {},
    );
  }
}

class WindowsExternalMpvSession {
  WindowsExternalMpvSession._(
    this._process,
    Duration initialPosition,
    this._reporting,
    this._historyReporting,
    this._onFinished,
  ) : _position = initialPosition;

  final WindowsExternalMpvManagedProcess _process;
  final WindowsExternalMpvReportingSession? _reporting;
  final WindowsExternalMpvReportingSession? _historyReporting;
  final void Function(WindowsExternalMpvSession session) _onFinished;
  StreamSubscription<Map<String, Object?>>? _eventSubscription;
  var _position = Duration.zero;
  var _duration = Duration.zero;
  var _paused = true;
  var _resumed = false;
  var _finished = false;
  var _abandoned = false;
  Future<void>? _finishFuture;

  int get processId => _process.pid;
  Duration get position => _position;
  Duration get duration => _duration;
  bool get isPaused => _paused;
  bool get isFinished => _finished;

  Future<void> _initialize() async {
    _eventSubscription = _process.events.listen(
      _handleEvent,
      onError: (_) => unawaited(_finish()),
      onDone: () => unawaited(_finish()),
    );
    unawaited(_process.exitCode.then((_) => _finish()));
    await Future.wait([
      _observeProperty(1, 'time-pos'),
      _observeProperty(2, 'pause'),
      _observeProperty(3, 'duration'),
    ]);
  }

  Future<void> resume() async {
    if (_finished) {
      throw const WindowsExternalMpvException('mpv 会话已经结束');
    }
    if (_resumed) return;
    _resumed = true;
    _paused = false;
    final snapshot = _snapshot();
    final reportStart = _reporting?.reporter.onReady(snapshot);
    final historyStart = _historyReporting?.reporter.onReady(snapshot);
    await _sendCommand(['set_property', 'pause', false]);
    await Future.wait([?reportStart, ?historyStart]);
  }

  Future<void> cancelPreparedLaunch() async {
    if (_resumed || _finished) return;
    await _cancelBootstrap();
  }

  Future<void> _observeProperty(int id, String name) =>
      _sendCommand(['observe_property', id, name]);

  Future<void> _sendCommand(List<Object?> command) =>
      _process.send({'command': command});

  void _handleEvent(Map<String, Object?> event) {
    if (_finished) return;
    if (event['event'] == 'shutdown') {
      unawaited(_finish());
      return;
    }
    if (event['event'] != 'property-change') return;
    final name = event['name'];
    final data = event['data'];
    switch (name) {
      case 'time-pos':
        if (data is num && data.isFinite && data >= 0) {
          _position = Duration(
            microseconds: (data.toDouble() * Duration.microsecondsPerSecond)
                .round(),
          );
          _reporting?.reporter.updateSnapshot(_snapshot());
          _historyReporting?.reporter.updateSnapshot(_snapshot());
        }
      case 'duration':
        if (data is num && data.isFinite && data >= 0) {
          _duration = Duration(
            microseconds: (data.toDouble() * Duration.microsecondsPerSecond)
                .round(),
          );
        }
      case 'pause':
        if (data is bool) {
          _paused = data;
          if (_resumed) {
            unawaited(_reportPlaybackStateChanged(_snapshot()));
          }
        }
    }
  }

  PlaybackSessionSnapshot _snapshot() => PlaybackSessionSnapshot(
    position: _position,
    isPaused: _paused,
    duration: _duration > Duration.zero ? _duration : null,
  );

  Future<void> _reportPlaybackStateChanged(PlaybackSessionSnapshot snapshot) =>
      Future.wait([
        ?_reporting?.reporter.onPlaybackStateChanged(snapshot),
        ?_historyReporting?.reporter.onPlaybackStateChanged(snapshot),
      ]);

  Future<void> _finish() {
    final existing = _finishFuture;
    if (existing != null) return existing;
    return _finishFuture = _finishImpl();
  }

  Future<void> _finishImpl() async {
    if (_finished) return;
    _finished = true;
    await _eventSubscription?.cancel();
    if (!_abandoned) {
      final snapshot = _snapshot();
      await Future.wait([
        ?_reporting?.reporter.stop(snapshot: snapshot),
        ?_historyReporting?.reporter.stop(snapshot: snapshot),
      ]);
    }
    _reporting?.dispose();
    _historyReporting?.dispose();
    _onFinished(this);
  }

  Future<void> _cancelBootstrap() async {
    try {
      await _sendCommand(const ['quit']);
    } on Object {
      // Never force-kill mpv when graceful rollback is unavailable.
    }
    await _process.disconnect();
    await _finish();
  }

  Future<void> _abandon() async {
    if (_finished) return;
    _abandoned = true;
    await _historyReporting?.reporter.stop(snapshot: _snapshot());
    _historyReporting?.dispose();
    await _eventSubscription?.cancel();
    await _process.disconnect();
    // The application process is exiting. Do not emit a false Stopped report
    // for mpv, which intentionally continues independently.
    _finished = true;
    _onFinished(this);
  }
}
