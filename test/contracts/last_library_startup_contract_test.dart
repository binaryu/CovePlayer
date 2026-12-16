import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  final home = File('lib/features/home/home_page.dart').readAsStringSync();
  final sections = File(
    'lib/features/home/library_section.dart',
  ).readAsStringSync();
  final localizations = File(
    'lib/app/cove_localizations.dart',
  ).readAsStringSync();

  test('startup opens the most recently opened server home', () {
    expect(home, contains('autoOpenLastLibraryOnStartup'));
    expect(home, contains('_lastOpenedServer()'));
    expect(home, contains('lastOpenedAt'));
    expect(home, contains('_openServer(server)'));
    expect(home, isNot(contains('LastLibraryStore.shared.readLibraryId')));
    expect(home, isNot(contains('AppRoutes.library')));
    expect(home, contains("title: '启动时自动打开上次的服务器首页'"));
    expect(localizations, contains("'启动时自动打开上次的服务器首页':"));
  });

  test('library entry points do not change the startup server target', () {
    expect(sections, contains('void _openLibraryRoute'));
    expect(sections, contains('AppRoutes.library'));
    expect(sections, isNot(contains('LastLibraryStore.shared.writeLibraryId')));
  });
}
