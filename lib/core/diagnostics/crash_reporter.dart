import 'dart:async';

import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'package:sentry_flutter/sentry_flutter.dart';

import '../../app/app_version.dart';
import '../../player/platform_channel_contract.dart';
import '../storage/cove_secure_storage.dart';
import 'crash_report.dart';
import 'crash_report_store.dart';

class CrashReporter extends ChangeNotifier {
  CrashReporter({
    CrashReportStore? reportStore,
    CrashReportSettingsStore? settingsStore,
    CrashRemoteSink? remoteSink,
    Future<CrashEnvironment> Function()? environmentLoader,
    Future<PreviousExitInfo?> Function()? previousExitLoader,
    DateTime Function()? clock,
  }) : _reportStore = reportStore ?? createCrashReportStore(),
       _settingsStore = settingsStore ?? SecureCrashReportSettingsStore(),
       _remoteSink = remoteSink ?? SentryCrashRemoteSink(),
       _environmentLoader = environmentLoader ?? loadCrashEnvironment,
       _previousExitLoader = previousExitLoader ?? loadPreviousPlatformExit,
       _clock = clock ?? DateTime.now;

  static final instance = CrashReporter();

  void configureSentryDsn(String dsn) {
    final sink = _remoteSink;
    if (sink is SentryCrashRemoteSink) sink.configureDsn(dsn);
  }

  static const maximumBreadcrumbs = 16;

  final CrashReportSettingsStore _settingsStore;
  final CrashRemoteSink _remoteSink;
  final Future<CrashEnvironment> Function() _environmentLoader;
  final Future<PreviousExitInfo?> Function() _previousExitLoader;
  final DateTime Function() _clock;
  CrashReportStore _reportStore;

  CrashEnvironment _environment = const CrashEnvironment.fallback();
  List<CrashReport> _reports = const [];
  final List<CrashBreadcrumb> _breadcrumbs = [];
  DateTime? _reviewedAt;
  DateTime? _lastPreviousExitAt;
  bool _initialized = false;
  bool _remoteConsent = false;
  bool _remoteActive = false;
  bool _handlersInstalled = false;
  String? _engine;
  String? _playMethod;

  List<CrashReport> get reports => _reports;
  bool get initialized => _initialized;
  bool get remoteConfigured => _remoteSink.configured;
  bool get remoteAvailable => _remoteSink.available;
  bool get remoteEnabled => _remoteConsent && remoteAvailable;
  bool get remoteActive => _remoteActive;
  bool get hasUnreviewedFatalReport => _reports.any(
    (report) =>
        report.fatal &&
        _representsProcessFailure(report.source) &&
        (_reviewedAt == null || report.occurredAt.isAfter(_reviewedAt!)),
  );
  int get unreviewedReportCount => _reports
      .where(
        (report) =>
            _reviewedAt == null || report.occurredAt.isAfter(_reviewedAt!),
      )
      .length;

  Future<void> initialize({bool installGlobalHandlers = true}) async {
    if (_initialized) return;
    try {
      await _reportStore.initialize();
    } on Object {
      _reportStore = MemoryCrashReportStore();
      await _reportStore.initialize();
    }
    try {
      _reports = _reportStore.readAll();
    } on Object {
      _reportStore = MemoryCrashReportStore();
      await _reportStore.initialize();
      _reports = _reportStore.readAll();
    }
    try {
      _remoteConsent = await _settingsStore.readRemoteConsent();
      _reviewedAt = await _settingsStore.readReviewedAt();
      _lastPreviousExitAt = await _settingsStore.readLastAndroidExitAt();
    } on Object {
      _remoteConsent = false;
      _reviewedAt = null;
      _lastPreviousExitAt = null;
    }
    try {
      _environment = await _environmentLoader();
    } on Object {
      _environment = const CrashEnvironment.fallback();
    }
    await _collectPreviousPlatformExit();
    recordBreadcrumb(CrashBreadcrumbKind.appStarted, notify: false);
    if (_remoteConsent && remoteAvailable) {
      await _startRemote();
    }
    if (installGlobalHandlers) installGlobalHandlersNow();
    _initialized = true;
    notifyListeners();
  }

  void installGlobalHandlersNow() {
    if (_handlersInstalled) return;
    FlutterError.onError = (details) {
      final stackTrace = details.stack ?? StackTrace.current;
      if (shouldIgnoreUnhandled(details.exception, stackTrace)) return;
      FlutterError.presentError(details);
      unawaited(
        captureUnhandled(
          details.exception,
          stackTrace,
          source: CrashReportSource.flutterFramework,
          fatal: false,
        ),
      );
    };
    PlatformDispatcher.instance.onError = (error, stackTrace) {
      if (shouldIgnoreUnhandled(error, stackTrace)) return true;
      unawaited(
        captureUnhandled(
          error,
          stackTrace,
          source: CrashReportSource.platformDispatcher,
          fatal: false,
        ),
      );
      return true;
    };
    _handlersInstalled = true;
  }

  Future<void> captureUnhandled(
    Object error,
    StackTrace stackTrace, {
    required CrashReportSource source,
    required bool fatal,
  }) async {
    if (shouldIgnoreUnhandled(error, stackTrace)) return;
    final report = _createReport(
      error: error,
      stackTrace: stackTrace,
      source: source,
      fatal: fatal,
    );
    await _storeReport(report);
    notifyListeners();
    if (_remoteActive) {
      try {
        await _remoteSink.capture(report);
      } on Object {
        // Remote telemetry must never replace the local report or crash again.
      }
    }
  }

  static bool shouldIgnoreUnhandled(Object error, StackTrace stackTrace) {
    if (error is http.RequestAbortedException) return true;
    if (error case PlatformException(
      code: 'error',
      message: 'No active stream to cancel',
    )) {
      return true;
    }
    return error.runtimeType.toString() == '_TypeError' &&
        error.toString() == 'Null check operator used on a null value' &&
        stackTrace.toString().contains(
          '_RenderObjectSemantics._updateSemanticsNodeGeometry',
        );
  }

  static bool _representsProcessFailure(CrashReportSource source) =>
      switch (source) {
        CrashReportSource.androidUncaught ||
        CrashReportSource.androidExitReason ||
        CrashReportSource.windowsExitReason => true,
        CrashReportSource.flutterFramework ||
        CrashReportSource.platformDispatcher ||
        CrashReportSource.zone => false,
      };

  void recordBreadcrumb(CrashBreadcrumbKind kind, {bool notify = false}) {
    if (_breadcrumbs.isNotEmpty && _breadcrumbs.last.kind == kind) return;
    _breadcrumbs.add(CrashBreadcrumb(kind: kind, occurredAt: _clock().toUtc()));
    if (_breadcrumbs.length > maximumBreadcrumbs) {
      _breadcrumbs.removeAt(0);
    }
    if (notify) notifyListeners();
  }

  void setPlaybackContext({
    required String engine,
    required String playMethod,
  }) {
    _engine = CrashSanitizer.technicalValue(engine, fallback: 'Unknown');
    _playMethod = CrashSanitizer.technicalValue(
      playMethod,
      fallback: 'Unknown',
    );
    recordBreadcrumb(CrashBreadcrumbKind.playerOpened);
  }

  void clearPlaybackContext() {
    recordBreadcrumb(CrashBreadcrumbKind.playerClosed);
    _engine = null;
    _playMethod = null;
  }

  Future<bool> setRemoteEnabled(bool enabled) async {
    if (enabled && !remoteAvailable) return false;
    _remoteConsent = enabled;
    try {
      await _settingsStore.writeRemoteConsent(enabled);
    } on Object {
      _remoteConsent = !enabled;
      notifyListeners();
      return false;
    }
    if (enabled) {
      await _startRemote();
    } else if (_remoteActive) {
      try {
        await _remoteSink.stop();
      } on Object {
        // The consent is already off; do not re-enable it after close failure.
      }
      _remoteActive = false;
      installGlobalHandlersNow();
    }
    notifyListeners();
    return enabled ? _remoteActive : true;
  }

  Future<void> markReviewed() async {
    _reviewedAt = _clock().toUtc();
    try {
      await _settingsStore.writeReviewedAt(_reviewedAt!);
    } on Object {
      // Review state is convenience metadata and does not affect reports.
    }
    notifyListeners();
  }

  void clearReports() {
    _reportStore.clear();
    _reports = const [];
    _reviewedAt = _clock().toUtc();
    unawaited(_settingsStore.writeReviewedAt(_reviewedAt!).catchError((_) {}));
    notifyListeners();
  }

  String exportPlainText() => _reports.isEmpty
      ? 'CovePlayer crash reports\nNo reports.'
      : _reports.map((report) => report.toPlainText()).join('\n\n---\n\n');

  CrashReport _createReport({
    required Object error,
    required StackTrace stackTrace,
    required CrashReportSource source,
    required bool fatal,
  }) {
    final occurredAt = _clock().toUtc();
    return CrashReport(
      id: '${occurredAt.microsecondsSinceEpoch}-${source.name}',
      occurredAt: occurredAt,
      source: source,
      fatal: fatal,
      exceptionType: CrashSanitizer.technicalValue(
        error.runtimeType.toString(),
        fallback: 'UnknownError',
      ),
      message: CrashSanitizer.redact(error.toString()),
      stackTrace: CrashSanitizer.redact(
        stackTrace.toString(),
        maximumLength: CrashSanitizer.maximumStackLength,
        emptyFallback: '',
      ),
      appVersion: _environment.appVersion,
      platform: _environment.platform,
      platformVersion: _environment.platformVersion,
      deviceModel: _environment.deviceModel,
      engine: _engine,
      playMethod: _playMethod,
      breadcrumbs: List.unmodifiable(_breadcrumbs),
    );
  }

  Future<void> _collectPreviousPlatformExit() async {
    PreviousExitInfo? exit;
    try {
      exit = await _previousExitLoader();
    } on Object {
      return;
    }
    if (exit == null ||
        (_lastPreviousExitAt != null &&
            !exit.occurredAt.isAfter(_lastPreviousExitAt!))) {
      return;
    }

    final source = exit.platform == PreviousExitPlatform.windows
        ? CrashReportSource.windowsExitReason
        : CrashReportSource.androidExitReason;
    final id =
        '${exit.occurredAt.microsecondsSinceEpoch}-${source.name}';
    final duplicateUncaught = _reports.any(
      (report) =>
          report.source == CrashReportSource.androidUncaught &&
          report.occurredAt.difference(exit!.occurredAt).abs() <
              const Duration(seconds: 30),
    );
    if (!duplicateUncaught && !_reports.any((report) => report.id == id)) {
      final report = CrashReport(
        id: id,
        occurredAt: exit.occurredAt,
        source: source,
        fatal: true,
        exceptionType: switch (exit.kind) {
          PreviousExitKind.crash => exit.platform == PreviousExitPlatform.windows
              ? 'WindowsProcessCrash'
              : 'AndroidProcessCrash',
          PreviousExitKind.nativeCrash => exit.platform ==
                  PreviousExitPlatform.windows
              ? 'WindowsNativeCrash'
              : 'AndroidNativeCrash',
          PreviousExitKind.anr => 'AndroidAnr',
        },
        message: switch (exit.kind) {
          PreviousExitKind.crash => exit.platform == PreviousExitPlatform.windows
              ? 'Windows recorded an app crash during the previous run.'
              : 'Android recorded an app crash during the previous run.',
          PreviousExitKind.nativeCrash => exit.platform ==
                  PreviousExitPlatform.windows
              ? 'Windows recorded a native crash during the previous run.'
              : 'Android recorded a native crash during the previous run.',
          PreviousExitKind.anr =>
            'Android recorded an application-not-responding exit during the previous run.',
        },
        stackTrace: '',
        appVersion: _environment.appVersion,
        platform: _environment.platform,
        platformVersion: _environment.platformVersion,
        deviceModel: _environment.deviceModel,
      );
      await _storeReport(report);
    }

    _lastPreviousExitAt = exit.occurredAt;
    try {
      await _settingsStore.writeLastAndroidExitAt(exit.occurredAt);
    } on Object {
      // The deterministic report id still prevents duplicates in this run.
    }
  }

  Future<void> _startRemote() async {
    if (_remoteActive || !_remoteConsent || !remoteAvailable) return;
    try {
      await _remoteSink.start(_environment);
      _remoteActive = true;
      // Sentry installs its own framework handlers while starting. Restore the
      // Cove boundary so every Dart error is persisted and sent only after the
      // shared scrubber has run.
      _handlersInstalled = false;
      installGlobalHandlersNow();
    } on Object {
      _remoteActive = false;
    }
  }

  Future<void> _storeReport(CrashReport report) async {
    try {
      _reportStore.write(report);
      _reports = _reportStore.readAll();
      return;
    } on Object {
      if (_reportStore is MemoryCrashReportStore) return;
    }

    try {
      final fallback = MemoryCrashReportStore();
      await fallback.initialize();
      fallback.write(report);
      _reportStore = fallback;
      _reports = fallback.readAll();
    } on Object {
      // A diagnostics failure must never replace the original app error.
    }
  }
}

class CrashEnvironment {
  const CrashEnvironment({
    required this.appVersion,
    required this.platform,
    required this.platformVersion,
    required this.deviceModel,
  });

  const CrashEnvironment.fallback()
    : appVersion = 'Unknown',
      platform = 'Unknown',
      platformVersion = 'Unknown',
      deviceModel = 'Unknown';

  final String appVersion;
  final String platform;
  final String platformVersion;
  final String deviceModel;
}

enum PreviousExitPlatform { android, windows }

enum PreviousExitKind { crash, nativeCrash, anr }

class PreviousExitInfo {
  const PreviousExitInfo({
    required this.occurredAt,
    required this.kind,
    required this.platform,
  });

  final DateTime occurredAt;
  final PreviousExitKind kind;
  final PreviousExitPlatform platform;
}

Future<PreviousExitInfo?> loadPreviousPlatformExit() async {
  if (kIsWeb ||
      (defaultTargetPlatform != TargetPlatform.android &&
          defaultTargetPlatform != TargetPlatform.windows)) {
    return null;
  }
  try {
    final value = await const MethodChannel(
      CovePlatformChannels.crashDiagnostics,
    ).invokeMapMethod<String, Object?>('previousAbnormalExit');
    final timestamp = value?['timestampMs'];
    final reason = value?['reason'];
    if (timestamp is! num || timestamp <= 0 || reason is! String) return null;
    final kind = switch (reason) {
      'crash' => PreviousExitKind.crash,
      'nativeCrash' => PreviousExitKind.nativeCrash,
      'anr' => PreviousExitKind.anr,
      _ => null,
    };
    if (kind == null) return null;
    return PreviousExitInfo(
      occurredAt: DateTime.fromMillisecondsSinceEpoch(
        timestamp.toInt(),
        isUtc: true,
      ),
      kind: kind,
      platform: defaultTargetPlatform == TargetPlatform.windows
          ? PreviousExitPlatform.windows
          : PreviousExitPlatform.android,
    );
  } on PlatformException {
    return null;
  } on MissingPluginException {
    return null;
  }
}

Future<CrashEnvironment> loadCrashEnvironment() async {
  final appVersion = CrashSanitizer.technicalValue(
    await CoveAppVersion.load(),
    fallback: 'Unknown',
    maximumLength: 64,
  );
  final plugin = DeviceInfoPlugin();
  if (kIsWeb) {
    final value = await plugin.webBrowserInfo;
    return CrashEnvironment(
      appVersion: appVersion,
      platform: 'web',
      platformVersion: 'browser',
      deviceModel: CrashSanitizer.technicalValue(
        value.browserName.name,
        fallback: 'Browser',
      ),
    );
  }
  switch (defaultTargetPlatform) {
    case TargetPlatform.android:
      final value = await plugin.androidInfo;
      return CrashEnvironment(
        appVersion: appVersion,
        platform: 'android',
        platformVersion: CrashSanitizer.technicalValue(
          '${value.version.release} (SDK ${value.version.sdkInt})',
          fallback: 'Android',
        ),
        deviceModel: CrashSanitizer.technicalValue(
          '${value.manufacturer} ${value.model}',
          fallback: 'Android device',
        ),
      );
    case TargetPlatform.windows:
      final value = await plugin.windowsInfo;
      return CrashEnvironment(
        appVersion: appVersion,
        platform: 'windows',
        platformVersion: CrashSanitizer.technicalValue(
          '${value.displayVersion} build ${value.buildNumber}',
          fallback: 'Windows',
        ),
        deviceModel: CrashSanitizer.technicalValue(
          value.productName,
          fallback: 'Windows device',
        ),
      );
    case TargetPlatform.iOS:
      final value = await plugin.iosInfo;
      return CrashEnvironment(
        appVersion: appVersion,
        platform: 'ios',
        platformVersion: CrashSanitizer.technicalValue(
          value.systemVersion,
          fallback: 'iOS',
        ),
        deviceModel: CrashSanitizer.technicalValue(
          value.utsname.machine,
          fallback: 'iOS device',
        ),
      );
    case TargetPlatform.macOS:
      final value = await plugin.macOsInfo;
      return CrashEnvironment(
        appVersion: appVersion,
        platform: 'macos',
        platformVersion: CrashSanitizer.technicalValue(
          value.osRelease,
          fallback: 'macOS',
        ),
        deviceModel: CrashSanitizer.technicalValue(
          value.model,
          fallback: 'Mac',
        ),
      );
    case TargetPlatform.linux:
      final value = await plugin.linuxInfo;
      return CrashEnvironment(
        appVersion: appVersion,
        platform: 'linux',
        platformVersion: CrashSanitizer.technicalValue(
          value.prettyName,
          fallback: 'Linux',
        ),
        deviceModel: 'Linux device',
      );
    case TargetPlatform.fuchsia:
      return CrashEnvironment(
        appVersion: appVersion,
        platform: 'fuchsia',
        platformVersion: 'Fuchsia',
        deviceModel: 'Fuchsia device',
      );
  }
}

abstract interface class CrashReportSettingsStore {
  Future<bool> readRemoteConsent();
  Future<void> writeRemoteConsent(bool value);
  Future<DateTime?> readReviewedAt();
  Future<void> writeReviewedAt(DateTime value);
  Future<DateTime?> readLastAndroidExitAt();
  Future<void> writeLastAndroidExitAt(DateTime value);
}

class SecureCrashReportSettingsStore implements CrashReportSettingsStore {
  SecureCrashReportSettingsStore({FlutterSecureStorage? storage})
    : _storage = storage ?? coveSecureStorage;

  static const _remoteConsentKey = 'crash_reporting_remote_consent';
  static const _reviewedAtKey = 'crash_reports_reviewed_at';
  static const _lastAndroidExitAtKey = 'crash_reports_last_android_exit_at';

  final FlutterSecureStorage _storage;

  @override
  Future<bool> readRemoteConsent() async =>
      await _storage.read(key: _remoteConsentKey) == 'true';

  @override
  Future<void> writeRemoteConsent(bool value) =>
      _storage.write(key: _remoteConsentKey, value: '$value');

  @override
  Future<DateTime?> readReviewedAt() async => DateTime.tryParse(
    await _storage.read(key: _reviewedAtKey) ?? '',
  )?.toUtc();

  @override
  Future<void> writeReviewedAt(DateTime value) => _storage.write(
    key: _reviewedAtKey,
    value: value.toUtc().toIso8601String(),
  );

  @override
  Future<DateTime?> readLastAndroidExitAt() async => DateTime.tryParse(
    await _storage.read(key: _lastAndroidExitAtKey) ?? '',
  )?.toUtc();

  @override
  Future<void> writeLastAndroidExitAt(DateTime value) => _storage.write(
    key: _lastAndroidExitAtKey,
    value: value.toUtc().toIso8601String(),
  );
}

class MemoryCrashReportSettingsStore implements CrashReportSettingsStore {
  MemoryCrashReportSettingsStore({this.remoteConsent = false});

  bool remoteConsent;
  DateTime? _reviewedAt;
  DateTime? _lastAndroidExitAt;

  @override
  Future<bool> readRemoteConsent() async => remoteConsent;

  @override
  Future<void> writeRemoteConsent(bool value) async {
    remoteConsent = value;
  }

  @override
  Future<DateTime?> readReviewedAt() async => _reviewedAt;

  @override
  Future<void> writeReviewedAt(DateTime value) async {
    _reviewedAt = value.toUtc();
  }

  @override
  Future<DateTime?> readLastAndroidExitAt() async => _lastAndroidExitAt;

  @override
  Future<void> writeLastAndroidExitAt(DateTime value) async {
    _lastAndroidExitAt = value.toUtc();
  }
}

abstract interface class CrashRemoteSink {
  bool get configured;
  bool get available;
  Future<void> start(CrashEnvironment environment);
  Future<void> stop();
  Future<void> capture(CrashReport report);
}

class SentryCrashRemoteSink implements CrashRemoteSink {
  static const dsn = String.fromEnvironment('COVE_SENTRY_DSN');

  var _configuredDsn = dsn;
  var _active = false;

  void configureDsn(String value) {
    if (_active) return;
    final normalized = value.trim();
    if (normalized.isNotEmpty) _configuredDsn = normalized;
  }

  @override
  bool get configured => _configuredDsn.trim().isNotEmpty;

  @override
  bool get available => kReleaseMode && configured;

  @override
  Future<void> start(CrashEnvironment environment) async {
    if (!available || _active) return;
    await SentryFlutter.init((options) {
      options
        ..dsn = _configuredDsn
        ..release = 'cove-player@${environment.appVersion}'
        ..environment = 'production'
        ..sendDefaultPii = false
        ..tracesSampleRate = 0
        ..enableAutoSessionTracking = false
        ..enableNativeCrashHandling = true
        ..enableAutoPerformanceTracing = false
        ..enableUserInteractionTracing = false
        ..enableUserInteractionBreadcrumbs = false
        ..enableAutoNativeBreadcrumbs = false
        ..enableAppLifecycleBreadcrumbs = false
        ..enableWindowMetricBreadcrumbs = false
        ..enableBrightnessChangeBreadcrumbs = false
        ..enableTextScaleChangeBreadcrumbs = false
        ..enableMemoryPressureBreadcrumbs = false
        ..enablePrintBreadcrumbs = false
        ..attachScreenshot = false
        ..maxBreadcrumbs = 0;
      options.beforeBreadcrumb = (_, _) => null;
      options.beforeSend = _scrubSentryEvent;
      options.replay
        ..sessionSampleRate = 0
        ..onErrorSampleRate = 0;
    });
    _active = true;
  }

  @override
  Future<void> stop() async {
    if (!_active) return;
    await Sentry.close();
    _active = false;
  }

  @override
  Future<void> capture(CrashReport report) async {
    if (!_active) return;
    await Sentry.captureException(
      _SanitizedCrashException(report.message),
      stackTrace: StackTrace.fromString(report.stackTrace),
      withScope: (scope) async {
        await scope.setTag('cove.source', report.source.name);
        await scope.setTag('cove.exception_type', report.exceptionType);
        await scope.setTag('cove.platform', report.platform);
        await scope.setTag('cove.fatal', '${report.fatal}');
        if (report.engine != null) {
          await scope.setTag('cove.engine', report.engine!);
        }
        if (report.playMethod != null) {
          await scope.setTag('cove.play_method', report.playMethod!);
        }
      },
    );
  }

  static SentryEvent? _scrubSentryEvent(SentryEvent event, Hint hint) {
    event
      ..user = null
      ..request = null
      ..serverName = null
      ..transaction = null
      ..culprit = null
      ..breadcrumbs = null;
    // ignore: deprecated_member_use
    event.extra = null;
    final message = event.message;
    if (message != null) {
      message
        ..formatted = CrashSanitizer.redact(message.formatted)
        ..template = null
        ..params = null;
    }
    event.tags = {
      for (final entry
          in event.tags?.entries ?? const <MapEntry<String, String>>[])
        if (entry.key.startsWith('cove.'))
          entry.key: CrashSanitizer.technicalValue(
            entry.value,
            fallback: 'Unavailable',
            maximumLength: 120,
          ),
    };
    event.exceptions = event.exceptions
        ?.map(_scrubSentryException)
        .toList(growable: false);
    // Native thread dumps can contain absolute build paths and arbitrary local
    // variables. Local Android reports retain only the bounded, scrubbed form.
    event.threads = null;
    return event;
  }

  static SentryException _scrubSentryException(SentryException exception) {
    final stackTrace = exception.stackTrace;
    exception
      ..type = CrashSanitizer.technicalValue(
        exception.type,
        fallback: 'UnknownError',
      )
      ..value = CrashSanitizer.redact(exception.value ?? 'Unavailable')
      ..module = null
      ..throwable = null
      ..stackTrace = stackTrace == null
          ? null
          : SentryStackTrace(
              lang: stackTrace.lang == null
                  ? null
                  : _safeSentryLabel(stackTrace.lang),
              snapshot: stackTrace.snapshot,
              frames: stackTrace.frames
                  .map(
                    (frame) => SentryStackFrame(
                      function: _safeSentryLabel(frame.function),
                      module: _safeSentryLabel(frame.module),
                      package: _safeSentryLabel(frame.package),
                      platform: _safeSentryLabel(frame.platform),
                      lineNo: frame.lineNo,
                      colNo: frame.colNo,
                      inApp: frame.inApp,
                      native: frame.native,
                      stackStart: frame.stackStart,
                    ),
                  )
                  .toList(growable: false),
            );
    return exception;
  }

  static String? _safeSentryLabel(String? raw) {
    final value = raw?.trim();
    if (value == null ||
        value.isEmpty ||
        value.length > 120 ||
        !RegExp(r'^[0-9A-Za-z_.<>:$-]+$').hasMatch(value)) {
      return null;
    }
    return value;
  }

  @visibleForTesting
  static SentryEvent? scrubEventForTesting(SentryEvent event) =>
      _scrubSentryEvent(event, Hint());
}

class _SanitizedCrashException implements Exception {
  const _SanitizedCrashException(this.message);

  final String message;

  @override
  String toString() => message;
}
