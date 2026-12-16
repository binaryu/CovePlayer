import 'dart:async';

import 'package:cove_player/core/storage/app_preferences.dart';
import 'package:cove_player/features/player/playback_session_reporter.dart';
import 'package:cove_player/features/player/playback_target.dart';
import 'package:cove_player/features/player/windows_external_mpv_backend_contract.dart';
import 'package:cove_player/features/player/windows_external_mpv_config.dart';
import 'package:cove_player/features/player/windows_external_mpv_session.dart';
import 'package:cove_player/features/servers/server.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const server = Server(
    id: 'server',
    kind: ServerKind.emby,
    url: 'https://media.example.com/emby',
    token: 'token',
    userId: 'user',
    userName: 'User',
    deviceId: 'device',
    serverName: 'Server',
  );
  final target = PlaybackTarget(
    itemId: 'item',
    mediaSourceId: 'source',
    playSessionId: 'session',
    playMethod: 'DirectPlay',
    source: Uri.parse(
      'https://media.example.com/emby/Videos/item/stream?api_key=redacted',
    ),
    externalSubtitles: const [],
    resumePosition: const Duration(seconds: 12),
  );

  test(
    'builds managed arguments after user options and protects media input',
    () {
      final spec = WindowsExternalMpvLaunchSpec(
        ignoreInvalidCertificates: false,
        config: WindowsExternalMpvConfig(
          executablePath: 'mpv.exe',
          arguments: const ['--profile=gpu-hq'],
        ),
        source: target.source,
        title: 'Episode\n1',
        startPosition: const Duration(milliseconds: 12500),
        assContents: 'ass',
      );

      final arguments = WindowsExternalMpvArguments.build(
        spec: spec,
        pipePath: r'\\.\pipe\cove-test',
        assPath: r'C:\Temp\danmaku.ass',
      );

      expect(arguments.first, '--profile=gpu-hq');
      expect(arguments, contains('--user-agent=CovePlayer/0.1'));
      expect(arguments, contains('--pause=yes'));
      expect(arguments, contains('--start=12.500'));
      expect(arguments, contains(r'--input-ipc-server=\\.\pipe\cove-test'));
      expect(arguments, contains(r'--sub-file=C:\Temp\danmaku.ass'));
      expect(arguments[arguments.length - 2], '--');
      expect(arguments.last, target.source.toString());
    },
  );

  test('starts reporting only after paused handoff resumes', () async {
    final backend = _FakeBackend();
    final starts = <PlaybackSessionSnapshot>[];
    final progress = <PlaybackSessionSnapshot>[];
    final stops = <PlaybackSessionSnapshot>[];
    final manager = WindowsExternalMpvSessionManager(
      backend: backend,
      loadConfig: () async => WindowsExternalMpvConfig(
        executablePath: 'mpv.exe',
        arguments: const ['--profile=gpu-hq'],
      ),
      reportingSessionFactory: (_, _) => WindowsExternalMpvReportingSession(
        reporter: PlaybackSessionReporter(
          onStart: starts.add,
          onProgress: progress.add,
          onStop: stops.add,
          progressInterval: const Duration(days: 1),
        ),
        dispose: () {},
      ),
    );
    final preferences = AppPreferences();

    final session = await manager.launch(
      ignoreInvalidCertificates: false,
      server: server,
      target: target,
      playbackPreferences: preferences.playbackPreferences(),
      title: 'Episode 1',
      startPaused: true,
    );

    expect(starts, isEmpty);
    expect(
      backend.process.commands.where(
        (message) =>
            (message['command'] as List<Object?>?)?.first == 'observe_property',
      ),
      hasLength(3),
    );

    await session.resume();
    expect(starts.single.position, const Duration(seconds: 12));
    expect(backend.process.commands.last['command'], [
      'set_property',
      'pause',
      false,
    ]);

    backend.process.emit({
      'event': 'property-change',
      'name': 'time-pos',
      'data': 42.25,
    });
    backend.process.emit({
      'event': 'property-change',
      'name': 'pause',
      'data': true,
    });
    await Future<void>.delayed(Duration.zero);
    expect(progress.single.isPaused, isTrue);
    expect(progress.single.position, const Duration(milliseconds: 42250));

    await backend.process.exit(0);
    await Future<void>.delayed(Duration.zero);
    expect(stops.single.position, const Duration(milliseconds: 42250));
    expect(manager.hasActiveSession, isFalse);
    preferences.dispose();
  });
}

class _FakeBackend implements WindowsExternalMpvBackend {
  final process = _FakeManagedProcess();
  WindowsExternalMpvLaunchSpec? launchSpec;
  var cleanupCalls = 0;

  @override
  Future<void> cleanupStaleSessions() async => cleanupCalls++;

  @override
  Future<WindowsExternalMpvManagedProcess> launch(
    WindowsExternalMpvLaunchSpec spec,
  ) async {
    launchSpec = spec;
    return process;
  }
}

class _FakeManagedProcess implements WindowsExternalMpvManagedProcess {
  final _events = StreamController<Map<String, Object?>>();
  final _exitCode = Completer<int>();
  final commands = <Map<String, Object?>>[];
  var disconnected = false;

  @override
  int get pid => 1234;

  @override
  Stream<Map<String, Object?>> get events => _events.stream;

  @override
  Future<int> get exitCode => _exitCode.future;

  @override
  Future<void> send(Map<String, Object?> message) async =>
      commands.add(message);

  void emit(Map<String, Object?> event) => _events.add(event);

  Future<void> exit(int code) async {
    await _events.close();
    _exitCode.complete(code);
  }

  @override
  Future<void> disconnect() async {
    disconnected = true;
    if (!_events.isClosed) await _events.close();
  }
}
