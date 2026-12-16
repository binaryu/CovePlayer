import 'package:cove_player/core/diagnostics/runtime_diagnostic_log.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('successful network details require enhanced logging', () {
    final log = RuntimeDiagnosticLog();

    log.recordNetwork(
      method: 'GET',
      operation: 'load_items',
      statusCode: 200,
      duration: const Duration(milliseconds: 42),
    );
    expect(log.events, isEmpty);

    log.enableEnhancedLogging(duration: const Duration(minutes: 15));
    log.recordNetwork(
      method: 'GET',
      operation: 'load_items',
      statusCode: 200,
      duration: const Duration(milliseconds: 42),
    );

    expect(log.events, hasLength(1));
    expect(log.events.single.event, 'request_succeeded');
    expect(log.events.single.fields, {
      'method': 'GET',
      'operation': 'load_items',
      'status': '200',
      'elapsed_ms': '42',
    });
    log.dispose();
  });

  test('failed network events are retained and scrubbed', () {
    final log = RuntimeDiagnosticLog();

    log.recordNetwork(
      method: 'GET',
      operation: 'load_items',
      statusCode: 500,
      error: 'https://emby.example.com/Items/1?api_key=secret',
    );

    expect(log.events, hasLength(1));
    expect(log.events.single.level, RuntimeDiagnosticLevel.warning);
    expect(
      log.events.single.toPlainText(),
      isNot(contains('emby.example.com')),
    );
    expect(log.events.single.toPlainText(), isNot(contains('secret')));
    log.dispose();
  });

  test('enhanced logging expires according to the supplied clock', () {
    var now = DateTime.utc(2026, 8, 22, 12);
    final log = RuntimeDiagnosticLog(clock: () => now);

    log.enableEnhancedLogging(duration: const Duration(minutes: 15));
    expect(log.enhancedLogging, isTrue);
    now = now.add(const Duration(minutes: 16));
    expect(log.enhancedLogging, isFalse);
    log.record(
      level: RuntimeDiagnosticLevel.info,
      category: RuntimeDiagnosticCategory.app,
      event: 'after_expiry',
      verbose: true,
    );
    expect(log.events, isEmpty);
    log.dispose();
  });

  test('capacity removal keeps warnings and errors over info events', () {
    final log = RuntimeDiagnosticLog();

    for (var index = 0; index < RuntimeDiagnosticLog.maximumEvents; index++) {
      log.record(
        level: RuntimeDiagnosticLevel.info,
        category: RuntimeDiagnosticCategory.app,
        event: 'info_event',
        fields: {'index': index},
      );
    }
    log.record(
      level: RuntimeDiagnosticLevel.warning,
      category: RuntimeDiagnosticCategory.network,
      event: 'request_failed',
    );

    expect(log.events, hasLength(RuntimeDiagnosticLog.maximumEvents));
    expect(
      log.events.any((event) => event.level == RuntimeDiagnosticLevel.warning),
      isTrue,
    );
    expect(log.events.first.fields['index'], '1');
    log.dispose();
  });
}
