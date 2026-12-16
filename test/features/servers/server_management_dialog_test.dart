import 'package:cove_player/app/cove_design_system.dart';
import 'package:cove_player/core/storage/session_store.dart';
import 'package:cove_player/features/servers/emby_domain_routes_repository.dart';
import 'package:cove_player/features/servers/server.dart';
import 'package:cove_player/features/servers/server_authenticator.dart';
import 'package:cove_player/features/servers/server_icon_catalog.dart';
import 'package:cove_player/features/servers/server_icon_page.dart';
import 'package:cove_player/features/servers/server_routes_page.dart';
import 'package:cove_player/features/servers/session_controller.dart';
import 'package:fluent_ui/fluent_ui.dart' as fluent;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

const _server = Server(
  id: 'server-1',
  kind: ServerKind.emby,
  url: 'https://primary.fixture.invalid',
  token: '',
  userId: 'user-1',
  userName: 'Cove',
  deviceId: 'device-1',
  serverName: 'Fixture Server',
);

Widget _host(Widget child) => MaterialApp(
  builder: (context, child) =>
      CoveDesignSystemScope(style: CoveInterfaceStyle.fluent, child: child!),
  localizationsDelegates: const [
    fluent.FluentLocalizations.delegate,
    GlobalMaterialLocalizations.delegate,
    GlobalWidgetsLocalizations.delegate,
  ],
  home: Scaffold(body: child),
);

void main() {
  testWidgets('Windows routes dialog exposes compact management commands', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    tester.view
      ..physicalSize = const Size(960, 600)
      ..devicePixelRatio = 1;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
      debugDefaultTargetPlatformOverride = null;
    });
    final repository = _RoutesRepository();
    final session = SessionController(SessionStore(), ServerAuthenticator());
    addTearDown(repository.dispose);
    addTearDown(session.dispose);

    try {
      await tester.pumpWidget(
        _host(
          ServerRoutesPage(
            server: _server,
            sessionController: session,
            repository: repository,
            dialog: true,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(fluent.ContentDialog), findsOneWidget);
      expect(find.text('当前线路'), findsWidgets);
      expect(find.text('测试全部'), findsOneWidget);
      expect(find.text('添加线路'), findsOneWidget);
      expect(find.text('家庭网络'), findsOneWidget);
      expect(find.text('关闭'), findsOneWidget);
      expect(tester.getRect(find.text('关闭')).bottom, lessThan(600));
      expect(tester.takeException(), isNull);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets(
    'Windows icon dialog keeps source, search, grid and actions visible',
    (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      tester.view
        ..physicalSize = const Size(960, 600)
        ..devicePixelRatio = 1;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
        debugDefaultTargetPlatformOverride = null;
      });
      final catalog = _IconCatalog();
      addTearDown(catalog.dispose);

      try {
        await tester.pumpWidget(
          _host(ServerIconPage(server: _server, catalog: catalog)),
        );
        await tester.pumpAndSettle();

        expect(find.byType(fluent.ContentDialog), findsOneWidget);
        expect(find.text('选择服务器图标'), findsOneWidget);
        expect(find.text('默认图标'), findsOneWidget);
        expect(find.text('添加图标源'), findsOneWidget);
        expect(find.text('搜索图标'), findsOneWidget);
        expect(find.text('取消'), findsOneWidget);
        expect(find.text('确认'), findsOneWidget);
        expect(tester.getRect(find.text('确认')).bottom, lessThan(600));
        expect(tester.takeException(), isNull);
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    },
  );
}

class _RoutesRepository extends EmbyDomainRoutesRepository {
  @override
  Future<List<EmbyDomainRoute>> fetch(Server server) async => const [
    EmbyDomainRoute(name: '家庭网络', url: 'https://home.fixture.invalid/emby'),
    EmbyDomainRoute(name: '备用线路', url: 'https://backup.fixture.invalid'),
  ];
}

class _IconCatalog extends ServerIconCatalog {
  @override
  Future<List<ServerIconPack>> load({bool ensureBuiltIn = true}) async => const [
    ServerIconPack(
      sourceUrl: 'https://icons.fixture.invalid/catalog.json',
      name: 'Fixture Icons',
      description: 'Deterministic local icons',
      icons: [
        ServerIconEntry(name: '影院', url: 'asset:assets/images/cove_logo.jpg'),
        ServerIconEntry(
          name: 'Emby Green',
          url: 'asset:assets/images/servers/emby.png',
        ),
        ServerIconEntry(
          name: 'Jellyfin Blue',
          url: 'asset:assets/images/servers/jellyfin.png',
        ),
      ],
    ),
  ];
}
