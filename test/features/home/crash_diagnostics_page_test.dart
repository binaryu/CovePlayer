import 'package:flutter_test/flutter_test.dart';

import '../../contracts/player_library_source.dart';

void main() {
  test('diagnostics page exposes local report actions and settings entry', () {
    final page = readDartLibrary('lib/features/home/crash_diagnostics_page.dart');
    final home = readDartLibrary('lib/features/home/home_page.dart');

    expect(page, contains('匿名崩溃报告'));
    expect(page, contains('复制全部报告'));
    expect(page, contains('导出报告'));
    expect(page, contains('exportDiagnosticText'));
    expect(page, contains('清除全部报告'));
    expect(page, contains('markReviewed'));
    expect(home, contains('_SettingsDestination.diagnostics'));
    expect(home, contains('CrashDiagnosticsPage'));
  });

  test('diagnostics screens avoid duplicate explanatory blocks', () {
    final page = readDartLibrary('lib/features/home/crash_diagnostics_page.dart');
    final runtime = readDartLibrary('lib/features/home/runtime_diagnostics_page.dart');

    expect(page, contains("title: context.l10n.text('诊断中心')"));
    expect(page, contains("title: context.l10n.text('匿名上报')"));
    expect(page, isNot(contains('报告已脱敏并仅保存在当前设备')));
    expect(page, isNot(contains('报告不包含服务器地址')));
    expect(page, isNot(contains("title: context.l10n.text('报告操作')")));
    expect(runtime, isNot(contains('日志仅保留在当前运行内')));
    expect(runtime, isNot(contains('日志不包含服务器地址')));
    expect(runtime, isNot(contains("title: context.l10n.text('隐私')")));
  });
}
