import 'package:cove_player/core/diagnostics/crash_report.dart';
import 'package:cove_player/core/diagnostics/crash_reporter.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sentry_flutter/sentry_flutter.dart';

void main() {
  test('redacts network secrets, hosts, paths, and opaque identifiers', () {
    final value = CrashSanitizer.redact(
      'GET https://emby.example.com/Items/0123456789abcdef0123456789abcdef?api_key=secret '
      'Authorization: Bearer bearer-secret cookie=session-secret '
      r'C:\Users\liang\Videos\private.mkv 192.168.1.10 '
      'opaque-abcdefghijklmnopqrstuvwxyz0123456789ABCDEFGHIJKLMN',
      sensitiveValues: const ['session-secret', 'bearer-secret'],
    );

    expect(value, isNot(contains('emby.example.com')));
    expect(value, isNot(contains('secret')));
    expect(value, isNot(contains('private.mkv')));
    expect(value, isNot(contains('192.168.1.10')));
    expect(value, contains('<url>'));
    expect(value, contains('<ip>'));
    expect(value, contains('<opaque>'));
  });

  test('round trips a bounded report through JSON', () {
    final report = CrashReport(
      id: '123-zone',
      occurredAt: DateTime.utc(2026, 8, 22, 1, 2, 3),
      source: CrashReportSource.zone,
      fatal: true,
      exceptionType: 'StateError',
      message: 'Unavailable',
      stackTrace: 'main',
      appVersion: '0.1.1+1',
      platform: 'android',
      platformVersion: '14 (SDK 34)',
      deviceModel: 'Google Pixel',
      engine: 'Media3',
      playMethod: 'DirectPlay',
      breadcrumbs: [
        CrashBreadcrumb(
          kind: CrashBreadcrumbKind.appStarted,
          occurredAt: DateTime.utc(2026, 8, 22, 1),
        ),
      ],
    );

    final restored = CrashReport.fromJson(report.toJson());
    expect(restored.toJson(), report.toJson());
  });

  test('rejects unknown schema and oversized fields', () {
    expect(
      () => CrashReport.fromJson({
        ...CrashReport(
          id: '123-zone',
          occurredAt: DateTime.now(),
          source: CrashReportSource.zone,
          fatal: true,
          exceptionType: 'StateError',
          message: 'message',
          stackTrace: '',
          appVersion: '0.1.1',
          platform: 'android',
          platformVersion: '14',
          deviceModel: 'device',
        ).toJson(),
        'schemaVersion': 999,
      }),
      throwsA(isA<FormatException>()),
    );
    expect(
      () => CrashReport.fromJson({
        ...CrashReport(
          id: '123-zone',
          occurredAt: DateTime.now(),
          source: CrashReportSource.zone,
          fatal: true,
          exceptionType: 'StateError',
          message: 'message',
          stackTrace: '',
          appVersion: '0.1.1',
          platform: 'android',
          platformVersion: '14',
          deviceModel: 'device',
        ).toJson(),
        'message': 'x' * (CrashSanitizer.maximumMessageLength + 1),
      }),
      throwsA(isA<FormatException>()),
    );
  });

  test('scrubs Sentry stack paths, variables, and non-Cove tags', () {
    final event = SentryEvent(
      tags: const {'cove.engine': 'Media3', 'private': 'secret'},
      exceptions: [
        SentryException(
          type: 'StateError',
          value: 'https://private.example/path?token=secret',
          stackTrace: SentryStackTrace(
            frames: [
              SentryStackFrame(
                absPath: r'C:\Users\liang\private.dart',
                fileName: 'private.dart',
                function: 'player._open',
                contextLine: 'secret media URL',
                vars: const {'token': 'secret'},
              ),
            ],
          ),
        ),
      ],
    );

    final scrubbed = SentryCrashRemoteSink.scrubEventForTesting(event)!;
    expect(scrubbed.tags, {'cove.engine': 'Media3'});
    expect(scrubbed.threads, isNull);
    final exception = scrubbed.exceptions!.single;
    expect(exception.value, isNot(contains('private.example')));
    final frame = exception.stackTrace!.frames.single;
    expect(frame.absPath, isNull);
    expect(frame.fileName, isNull);
    expect(frame.contextLine, isNull);
    expect(frame.vars, isEmpty);
    expect(frame.function, 'player._open');
  });
}
