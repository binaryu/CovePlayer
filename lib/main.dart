import 'dart:async';

import 'package:flutter/material.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';

import 'app/app.dart';
import 'app/cove_cupertino_design.dart';
import 'app/device_capabilities.dart';
import 'core/config/cove_app_config.dart';
import 'core/diagnostics/crash_report.dart';
import 'core/diagnostics/crash_reporter.dart';
import 'core/diagnostics/runtime_diagnostic_log.dart';
import 'core/storage/cove_storage_backend.dart';
import 'core/storage/app_preferences.dart';
import 'features/player/windows_external_mpv_session.dart';

void main() {
  runZonedGuarded(
    () async {
      WidgetsFlutterBinding.ensureInitialized();
      await DeviceCapabilities.initialize();
      try {
        await LiquidGlassWidgets.initialize();
        coveCupertinoGlassShadersReady = true;
      } on Object {
        coveCupertinoGlassShadersReady = false;
      }
      installCoveStorageBackend();
      final appConfig = await CoveAppConfig.load();
      CrashReporter.instance.configureSentryDsn(appConfig.sentryDsn);
      try {
        await CrashReporter.instance.initialize();
      } on Object {
        CrashReporter.instance.installGlobalHandlersNow();
      }
      await WindowsExternalMpvSessionManager.shared.initialize();
      final preferences = AppPreferences(config: appConfig);
      try {
        await preferences.restore();
      } on Object catch (error) {
        RuntimeDiagnosticLog.instance.record(
          level: RuntimeDiagnosticLevel.warning,
          category: RuntimeDiagnosticCategory.app,
          event: 'preferences_restore_failed_before_run_app',
          fields: {'error_type': error.runtimeType.toString()},
        );
      }
      CrashReporter.instance.recordBreadcrumb(CrashBreadcrumbKind.appReady);
      RuntimeDiagnosticLog.instance.record(
        level: RuntimeDiagnosticLevel.info,
        category: RuntimeDiagnosticCategory.app,
        event: 'app_ready',
      );
      runApp(CovePlayerApp(config: appConfig, preferences: preferences));
    },
    (error, stackTrace) {
      if (CrashReporter.shouldIgnoreUnhandled(error, stackTrace)) return;
      RuntimeDiagnosticLog.instance.record(
        level: RuntimeDiagnosticLevel.error,
        category: RuntimeDiagnosticCategory.app,
        event: 'unhandled_error',
        fields: {'source': 'zone', 'error': error},
      );
      unawaited(
        CrashReporter.instance.captureUnhandled(
          error,
          stackTrace,
          source: CrashReportSource.zone,
          fatal: false,
        ),
      );
    },
  );
}
