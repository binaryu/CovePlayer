import 'package:cove_player/core/storage/session_store.dart';
import 'package:cove_player/features/servers/server.dart';
import 'package:cove_player/features/servers/server_authenticator.dart';
import 'package:cove_player/features/servers/servers_page.dart';
import 'package:cove_player/features/servers/session_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../contracts/player_library_source.dart';

void main() {
  setUp(() {
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
  });

  testWidgets('服务器列表滚动到底后末项完整可见', (tester) async {
    tester.view
      ..physicalSize = const Size(360, 640)
      ..devicePixelRatio = 1;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
    final authenticator = ServerAuthenticator();
    final session = SessionController(SessionStore(), authenticator);
    addTearDown(session.dispose);
    addTearDown(authenticator.dispose);
    await session.restoreServers([
      for (var index = 0; index < 20; index++)
        Server(
          id: 'server-$index',
          kind: ServerKind.emby,
          url: 'https://server-$index.example.com',
          token: 'token-$index',
          userId: 'user-$index',
          userName: 'User $index',
          deviceId: 'device-$index',
          serverName: 'Server $index',
        ),
    ]);

    await tester.pumpWidget(
      MaterialApp(home: ServersPage(sessionController: session)),
    );
    await tester.pump();

    final lastServer = find.text('https://server-19.example.com');
    await tester.dragUntilVisible(
      lastServer,
      find.byType(ListView),
      const Offset(0, -300),
    );
    await tester.pumpAndSettle();

    final lastTile = find.ancestor(
      of: lastServer,
      matching: find.byType(ListTile),
    );
    expect(lastTile, findsOneWidget);
    final lastRect = tester.getRect(lastTile);
    final viewport = tester.getRect(find.byType(ListView));
    expect(lastRect.bottom, lessThanOrEqualTo(viewport.bottom));
    expect(lastRect.top, greaterThanOrEqualTo(viewport.top));
    expect(tester.takeException(), isNull);
  });

  test('媒体库服务器网格同时为 FAB 和根悬浮导航保留底部空间', () {
    final source = readDartLibrary('lib/features/home/home_page.dart');
    final mediaLibraries = _classBody(source, '_MediaLibrariesState');

    expect(
      mediaLibraries,
      matches(
        RegExp(
          r'EdgeInsets\.fromLTRB\(\s*20,\s*4,\s*20,\s*96\s*\+\s*CoveFloatingNavigationInsets\.bottomOf\(context\)\s*,?\s*\)',
        ),
      ),
    );
    expect(mediaLibraries, contains('FloatingActionButton('));
    expect(
      mediaLibraries,
      contains('bottom: 24 + CoveFloatingNavigationInsets.bottomOf(context)'),
    );
  });

  test('根页面在用户滚动时管理悬浮导航可见性', () {
    for (final path in [
      'lib/features/home/home_page.dart',
      'lib/features/home/server_home_page.dart',
    ]) {
      final source = readDartLibrary(path);
      expect(source, contains('bool _handleNavigationScroll('));
      expect(source, contains('notification is! UserScrollNotification'));
      expect(source, contains('ScrollDirection.reverse => false'));
      expect(source, contains('!widget.preferences.autoHideBottomNavigation'));
      if (path.endsWith('server_home_page.dart')) {
        expect(source, contains('showFeaturedCarousel'));
        expect(source, contains('if (widget.showFeaturedCarousel)'));
      }
      expect(source, contains('visible:'));
      expect(source, contains('void _selectTab(int value)'));
    }
  });

  test('推荐海报只进入详情且不附加播放按钮', () {
    final source = readDartLibrary('lib/features/home/server_home_page.dart');
    final featured = _classBody(source, '_FeaturedMedia');
    final carousel = _classBody(source, '_FeaturedCarousel');

    expect(featured, contains('onTap: onTap'));
    expect(featured, isNot(contains('onPlay')));
    expect(featured, isNot(contains("context.l10n.text('播放')")));
    expect(carousel, isNot(contains('onPlay')));
    expect(source, isNot(contains('_isStartingPlayback')));
  });
}

String _classBody(String source, String name) {
  final declaration = RegExp('class\\s+${RegExp.escape(name)}\\b');
  final match = declaration.firstMatch(source);
  if (match == null) throw StateError('Could not find class $name.');
  final start = source.indexOf('{', match.end);
  var depth = 0;
  for (var index = start; index < source.length; index++) {
    switch (source[index]) {
      case '{':
        depth++;
      case '}':
        depth--;
        if (depth == 0) return source.substring(start, index + 1);
    }
  }
  throw StateError('Could not find the closing brace for $name.');
}
