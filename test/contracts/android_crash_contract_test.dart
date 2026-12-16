import 'dart:io';

import 'package:cove_player/player/platform_channel_contract.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'Android crash capture has native handler, retention, and exit bridge',
    () {
      final application = File(
        'android/app/src/main/kotlin/com/coveplayer/app/CoveApplication.kt',
      ).readAsStringSync();
      final activity = File(
        'android/app/src/main/kotlin/com/coveplayer/app/MainActivity.kt',
      ).readAsStringSync();
      final manifest = File(
        'android/app/src/main/AndroidManifest.xml',
      ).readAsStringSync();
      final store = File(
        'lib/core/diagnostics/crash_report_store_io.dart',
      ).readAsStringSync();

      expect(manifest, contains('android:name=".CoveApplication"'));
      expect(
        application,
        contains('Thread.setDefaultUncaughtExceptionHandler'),
      );
      expect(application, contains('crash_reports'));
      expect(application, contains('File(filesDir, "crash_reports")'));
      expect(
        store,
        contains('AppDataDirectory.shared.applicationSupportDirectory'),
      );
      expect(application, contains('drop(8)'));
      expect(application, contains('Unhandled Android exception'));
      final channels = File(
        'android/app/src/main/kotlin/com/coveplayer/app/CovePlatformChannels.kt',
      ).readAsStringSync();
      expect(channels, contains('crashDiagnostics = "${CovePlatformChannels.crashDiagnostics}"'));
      expect(activity, contains('MethodChannel(messenger, CovePlatformChannels.crashDiagnostics)'));
      for (final method in CovePlatformChannels.crashDiagnosticsMethods) {
        expect(activity, contains('"$method" ->'));
      }
      expect(activity, contains('Intent.ACTION_CREATE_DOCUMENT'));
      expect(activity, contains('openOutputStream(uri, "wt")'));
      expect(activity, contains('startActivityForResult(documentIntent, textDocumentRequestCode)'));
      expect(activity, contains('ApplicationExitInfo.REASON_CRASH'));
      expect(activity, contains('ApplicationExitInfo.REASON_CRASH_NATIVE'));
      expect(activity, contains('ApplicationExitInfo.REASON_ANR'));
      expect(activity, contains('.filter { exitInfo ->'));
    },
  );
}
