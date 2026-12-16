import 'package:cove_player/core/diagnostics/crash_report.dart';
import 'package:cove_player/core/diagnostics/crash_report_store.dart';
import 'package:cove_player/core/diagnostics/crash_reporter.dart';
import 'package:flutter_test/flutter_test.dart';

class _RemoteSink implements CrashRemoteSink {
  _RemoteSink({this.isAvailable = true});

  final bool isAvailable;
  var starts = 0;
  var stops = 0;
  final captured = <CrashReport>[];

  @override
  bool get configured => isAvailable;

  @override
  bool get available => isAvailable;

  @override
  Future<void> start(CrashEnvironment environment) async {
    starts++;
  }

  @override
  Future<void> stop() async {
    stops++;
  }

  @override
  Future<void> capture(CrashReport report) async {
    captured.add(report);
  }
}

class _ThrowingStore implements CrashReportStore {
  @override
  Future<void> initialize() async {
    throw StateError('storage unavailable');
  }

  @override
  List<CrashReport> readAll() => throw StateError('storage unavailable');

  @override
  void write(CrashReport report) {}

  @override
  void clear() {}
}

class _ReadThrowingStore implements CrashReportStore {
  @override
  Future<void> initialize() async {}

  @override
  List<CrashReport> readAll() => throw StateError('read unavailable');

  @override
  void write(CrashReport report) {}

  @override
  void clear() {}
}

CrashReporter _reporter({
  required CrashReportSettingsStore settings,
  required _RemoteSink remote,
  CrashReportStore? reportStore,
  Future<CrashEnvironment> Function()? environmentLoader,
  Future<PreviousExitInfo?> Function()? previousExitLoader,
}) => CrashReporter(
  reportStore: reportStore ?? MemoryCrashReportStore(),
  settingsStore: settings,
  remoteSink: remote,
  previousExitLoader: previousExitLoader ?? (() async => null),
  environmentLoader:
      environmentLoader ??
      (() async => const CrashEnvironment(
        appVersion: '0.1.1',
        platform: 'android',
        platformVersion: '14',
        deviceModel: 'Test device',
      )),
);

void main() {
  test(
    'captures an unhandled report with player context and breadcrumbs',
    () async {
      final remote = _RemoteSink();
      final reporter = _reporter(
        settings: MemoryCrashReportSettingsStore(),
        remote: remote,
      );
      await reporter.initialize(installGlobalHandlers: false);
      reporter.setPlaybackContext(engine: 'Media3', playMethod: 'DirectPlay');
      reporter.recordBreadcrumb(CrashBreadcrumbKind.playerBuffering);
      await reporter.captureUnhandled(
        StateError('https://private.example/Items/1?api_key=secret'),
        StackTrace.current,
        source: CrashReportSource.zone,
        fatal: true,
      );

      expect(reporter.reports, hasLength(1));
      expect(
        reporter.reports.single.message,
        isNot(contains('private.example')),
      );
      expect(reporter.reports.single.message, isNot(contains('secret')));
      expect(reporter.reports.single.engine, 'Media3');
      expect(reporter.reports.single.playMethod, 'DirectPlay');
      expect(remote.captured, isEmpty);
    },
  );

  test('requires an available sink and persists remote consent', () async {
    final settings = MemoryCrashReportSettingsStore();
    final unavailable = _RemoteSink(isAvailable: false);
    final reporter = _reporter(settings: settings, remote: unavailable);
    await reporter.initialize(installGlobalHandlers: false);
    expect(await reporter.setRemoteEnabled(true), isFalse);
    expect(reporter.remoteEnabled, isFalse);

    final available = _RemoteSink();
    final second = _reporter(settings: settings, remote: available);
    await second.initialize(installGlobalHandlers: false);
    expect(second.remoteEnabled, isFalse);
    expect(await second.setRemoteEnabled(true), isTrue);
    expect(available.starts, 1);
    expect(await second.setRemoteEnabled(false), isTrue);
    expect(available.stops, 1);
  });

  test(
    'startup storage and environment failures fall back without blocking',
    () async {
      final reporter = _reporter(
        settings: MemoryCrashReportSettingsStore(),
        remote: _RemoteSink(),
        reportStore: _ThrowingStore(),
        environmentLoader: () async =>
            throw StateError('device info unavailable'),
        previousExitLoader: () async => PreviousExitInfo(platform: PreviousExitPlatform.android,
          occurredAt: DateTime.utc(2026, 8, 22, 2),
          kind: PreviousExitKind.anr,
        ),
      );

      await reporter.initialize(installGlobalHandlers: false);

      expect(reporter.initialized, isTrue);
      expect(reporter.reports, hasLength(1));
      expect(
        reporter.reports.single.source,
        CrashReportSource.androidExitReason,
      );
      expect(reporter.reports.single.exceptionType, 'AndroidAnr');
      expect(reporter.reports.single.platform, 'Unknown');
    },
  );

  test('falls back when an initialized store cannot be read', () async {
    final reporter = _reporter(
      settings: MemoryCrashReportSettingsStore(),
      remote: _RemoteSink(),
      reportStore: _ReadThrowingStore(),
    );

    await reporter.initialize(installGlobalHandlers: false);
    await reporter.captureUnhandled(
      StateError('read failure'),
      StackTrace.current,
      source: CrashReportSource.zone,
      fatal: true,
    );

    expect(reporter.reports, hasLength(1));
    expect(reporter.reports.single.message, contains('read failure'));
  });

  test('does not duplicate a native report matching the exit reason', () async {
    final occurredAt = DateTime.utc(2026, 8, 22, 3);
    final store = MemoryCrashReportStore();
    store.write(
      CrashReport(
        id: 'native-uncaught',
        occurredAt: occurredAt,
        source: CrashReportSource.androidUncaught,
        fatal: true,
        exceptionType: 'AndroidException',
        message: 'Unhandled Android exception',
        stackTrace: 'stack',
        appVersion: '0.1.1',
        platform: 'android',
        platformVersion: '14',
        deviceModel: 'Test device',
      ),
    );
    final reporter = _reporter(
      settings: MemoryCrashReportSettingsStore(),
      remote: _RemoteSink(),
      reportStore: store,
      previousExitLoader: () async =>
          PreviousExitInfo(platform: PreviousExitPlatform.android, occurredAt: occurredAt, kind: PreviousExitKind.crash),
    );

    await reporter.initialize(installGlobalHandlers: false);

    expect(reporter.reports, hasLength(1));
    expect(reporter.reports.single.source, CrashReportSource.androidUncaught);
  });
}
