import 'package:cove_player/app/app_version.dart';
import 'package:cove_player/app/cove_localizations.dart';
import 'package:cove_player/features/home/about_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../contracts/player_library_source.dart';

void main() {
  const english = CoveLocalizations(Locale('en'));

  test('home and library browsing copy has natural English translations', () {
    expect(english.text('搜索电影、剧集或单集'), 'Search movies, series, or episodes');
    expect(english.text('筛选媒体库'), 'Filter library');
    expect(english.text('备份与恢复'), 'Backup and restore');
    expect(english.format('剩余 {minutes} 分钟', {'minutes': 12}), '12 min left');
    expect(
      english.format('已导入 {success} 个，{failures} 个未能连接', {
        'success': 3,
        'failures': 1,
      }),
      'Imported 3; 1 could not connect',
    );
  });

  test('server cards render resolved offline health as a status dot', () {
    final source = readDartLibrary('lib/features/home/home_page.dart');
    final start = source.indexOf('Widget _serverStatus(');
    final end = source.indexOf('Widget _menu()', start);
    final status = source.substring(start, end);

    expect(status, contains('isResolved ? Icons.circle : Icons.more_horiz'));
    expect(status, contains('final isOffline ='));
    expect(status, contains('color: isOffline\n          ? scheme.error'));
    expect(status, contains('size: isResolved ? 12 : 20'));
    expect(status, isNot(contains('Icons.error_outline')));
  });

  test('home library can refresh the visible server summaries', () {
    final source = readDartLibrary('lib/features/home/home_page.dart');

    expect(source, contains('Future<void> _refreshServerSummaries()'));
    expect(source, contains('RefreshIndicator.adaptive('));
    expect(
      source,
      contains('triggerMode: RefreshIndicatorTriggerMode.anywhere'),
    );
    expect(source, contains('card.refreshSummary()'));
    expect(source, contains('void didUpdateWidget('));
    expect(source, contains('_hasChangedConnection'));
  });

  test('server home forwards searches to the active server tab', () {
    final source = readDartLibrary('lib/features/home/server_home_page.dart');
    expect(source, contains('onSearch: _openSearch'));
    expect(source, contains('_searchQuery = query'));
    expect(source, contains('initialQuery: _searchQuery'));
    expect(source, contains("search-\${_server.id}"));
  });

  testWidgets('about page renders English app information', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('en'),
        supportedLocales: CoveLocalizations.supportedLocales,
        localizationsDelegates: const [
          CoveLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        home: const AboutPage(),
      ),
    );

    expect(find.text('About'), findsOneWidget);
    expect(find.text('Version information'), findsOneWidget);
    expect(find.text(CoveAppVersion.fallback), findsOneWidget);
    expect(find.text('Open-source acknowledgements'), findsOneWidget);
    expect(find.text('Open-source licenses'), findsNothing);
  });
}
