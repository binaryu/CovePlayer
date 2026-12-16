import 'dart:convert';
import 'dart:io';

import 'package:cove_player/core/diagnostics/crash_report.dart';
import 'package:cove_player/core/diagnostics/crash_report_store_io.dart';
import 'package:flutter_test/flutter_test.dart';

CrashReport _report(int index) => CrashReport(
  id: '$index-zone',
  occurredAt: DateTime.utc(2026, 8, 22).add(Duration(minutes: index)),
  source: CrashReportSource.zone,
  fatal: true,
  exceptionType: 'StateError',
  message: 'message $index',
  stackTrace: 'stack',
  appVersion: '0.1.1',
  platform: 'windows',
  platformVersion: 'Windows',
  deviceModel: 'PC',
);

void main() {
  late Directory root;
  late FileCrashReportStore store;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('cove-crash-reports-');
    store = FileCrashReportStore(directoryProvider: () async => root);
    await store.initialize();
  });

  tearDown(() async {
    if (root.existsSync()) await root.delete(recursive: true);
  });

  test('keeps at most eight reports and uses temporary replacement writes', () {
    for (var index = 0; index < 10; index++) {
      store.write(_report(index));
    }
    expect(store.readAll(), hasLength(8));
    expect(store.readAll().map((report) => report.id), contains('9-zone'));
    expect(
      root.listSync().whereType<File>().where(
        (file) => file.path.endsWith('.tmp'),
      ),
      isEmpty,
    );
  });

  test('ignores damaged and future-schema files without blocking reads', () {
    File(
      '${root.path}${Platform.pathSeparator}broken.json',
    ).writeAsStringSync('{not-json');
    File('${root.path}${Platform.pathSeparator}future.json').writeAsStringSync(
      jsonEncode({..._report(1).toJson(), 'schemaVersion': 999}),
    );
    store.write(_report(2));

    expect(store.readAll().map((report) => report.id), ['2-zone']);
    store.clear();
    expect(store.readAll(), isEmpty);
  });
}
