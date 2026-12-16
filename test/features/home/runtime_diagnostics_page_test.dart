import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('runtime diagnostics page exposes filtering and support actions', () {
    final page = File(
      'lib/features/home/runtime_diagnostics_page.dart',
    ).readAsStringSync();

    expect(page, contains('增强日志模式'));
    expect(page, contains('CoveSettingsChoiceTile<String>'));
    expect(page, contains('日志级别'));
    expect(page, contains('日志分类'));
    expect(page, contains('_copyLogs'));
    expect(page, contains('_exportLogs'));
    expect(page, contains('_exportSupportBundle'));
    expect(page, contains('exportDiagnosticText'));
    expect(page, contains('PlaybackSupportBundle.captureForExport()'));
    expect(page, contains('_reporter.exportPlainText()'));
    expect(page, contains('_clearLogs'));
  });
}
