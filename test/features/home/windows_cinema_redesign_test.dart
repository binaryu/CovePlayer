import 'dart:convert';
import 'dart:io';

import 'package:cove_player/app/cove_design_system.dart';
import 'package:cove_player/app/cove_fluent.dart';
import 'package:cove_player/app/cove_localizations.dart';
import 'package:cove_player/app/cove_navigation.dart';
import 'package:cove_player/app/display_layout.dart';
import 'package:cove_player/core/cache/media_snapshot_store.dart';
import 'package:cove_player/core/storage/app_preferences.dart';
import 'package:cove_player/core/storage/session_store.dart';
import 'package:cove_player/features/home/home_page.dart';
import 'package:cove_player/features/home/server_home_page.dart';
import 'package:cove_player/features/library/library_page.dart';
import 'package:cove_player/features/library/media_item.dart';
import 'package:cove_player/features/library/media_server_repository.dart';
import 'package:cove_player/features/servers/server.dart';
import 'package:cove_player/features/servers/server_authenticator.dart';
import 'package:cove_player/features/servers/session_controller.dart';
import 'package:fluent_ui/fluent_ui.dart' as fluent;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

const _testServer = Server(
  id: 'srv-cinema',
  kind: ServerKind.emby,
  url: 'https://emby.example.com',
  token: 'token',
  userId: 'user-1',
  userName: 'Alice',
  deviceId: 'win-device',
);

class _FakeHttpClient extends http.BaseClient {
  _FakeHttpClient(this._handler);

  final Future<http.Response> Function(http.BaseRequest request) _handler;
  final List<String> requests = [];

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    requests.add('${request.method} ${request.url.path}?${request.url.query}');
    final response = await _handler(request);
    return http.StreamedResponse(
      Stream<List<int>>.value(response.bodyBytes),
      response.statusCode,
      headers: response.headers,
      request: request,
    );
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;

  setUpAll(() {
    tempDir = Directory.systemTemp.createTempSync('cove_cinema_test_');
    MediaSnapshotStore.configure(enabled: false, maximumAge: Duration.zero);
    const pathChannel = MethodChannel('plugins.flutter.io/path_provider');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(pathChannel, (call) async => tempDir.path);
  });

  tearDownAll(() {
    if (tempDir.existsSync()) {
      tempDir.deleteSync(recursive: true);
    }
  });

  testWidgets(
    'Custom cinema shell supports sidebar toggle, Active Server pill flyout, back button, and search',
    (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      tester.view.physicalSize = const Size(1360, 860);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      try {
        final canPop = ValueNotifier<bool>(true);
      addTearDown(canPop.dispose);
      var backPressed = false;
      var category = CoveWindowsMediaCategory.online;
      var selectedServerId = 'srv-a';
      String? searchedQuery;

      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: const [
            CoveLocalizations.delegate,
            fluent.FluentLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          supportedLocales: CoveLocalizations.supportedLocales,
          home: StatefulBuilder(
            builder: (context, setState) => CoveWindowsNavigationView(
              selectedIndex: 0,
              onSelected: (_) {},
              destinations: const [
                CoveNavigationDestination(
                  icon: Icons.dashboard_outlined,
                  selectedIcon: Icons.dashboard,
                  label: '聚合视界',
                ),
                CoveNavigationDestination(
                  icon: Icons.settings_outlined,
                  selectedIcon: Icons.settings,
                  label: '设置',
                ),
              ],
              footerDestination: const CoveNavigationDestination(
                icon: Icons.settings_outlined,
                selectedIcon: Icons.settings,
                label: '设置',
              ),
              canNavigateBack: canPop,
              onNavigateBack: () => backPressed = true,
              mediaCategory: category,
              onMediaCategoryChanged: (next) =>
                  setState(() => category = next),
              servers: [
                CoveWindowsServerDestination(
                  id: 'srv-a',
                  label: 'Cinema Alpha',
                  subtitle: '在线',
                  reachable: true,
                  selected: selectedServerId == 'srv-a',
                  onSelected: () =>
                      setState(() => selectedServerId = 'srv-a'),
                ),
                CoveWindowsServerDestination(
                  id: 'srv-b',
                  label: 'Vault Beta',
                  subtitle: '离线',
                  reachable: false,
                  selected: selectedServerId == 'srv-b',
                  onSelected: () =>
                      setState(() => selectedServerId = 'srv-b'),
                ),
              ],
              onSearch: (q) => searchedQuery = q,
              child: const Center(child: Text('Stage Body')),
            ),
          ),
        ),
      );
      await tester.pump();

      // Expanded sidebar is 216px wide by default above 1100px.
      expect(
        tester.getSize(find.byKey(const ValueKey('windows-cinema-sidebar'))).width,
        CoveWindowsFluentTokens.paneOpenWidth,
      );

      // Collapse sidebar -> animates to 64px compact rail.
      await tester.tap(
        find.byKey(const ValueKey('windows-navigation-pane-toggle')),
      );
      await tester.pumpAndSettle();
      expect(
        tester.getSize(find.byKey(const ValueKey('windows-cinema-sidebar'))).width,
        CoveWindowsFluentTokens.paneCompactWidth,
      );

      // Dynamic back button is visible and invokes callback.
      final backBtn = find.byKey(const ValueKey('windows-title-bar-back'));
      expect(backBtn, findsOneWidget);
      await tester.tap(backBtn);
      await tester.pump();
      expect(backPressed, isTrue);

      // Top-bar Active Server switcher pill opens flyout & switches servers.
      final serverPill = find.byKey(
        const ValueKey('windows-active-server-pill'),
      );
      expect(serverPill, findsOneWidget);
      expect(find.text('Cinema Alpha'), findsWidgets);
      await tester.tap(serverPill);
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('windows-media-category-online')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('windows-media-category-files')),
        findsOneWidget,
      );
      await tester.tap(find.text('Vault Beta').last);
      await tester.pumpAndSettle();
      expect(selectedServerId, 'srv-b');

      // Title-bar frosted search preserves submitted query.
      await tester.enterText(
        find.byKey(const ValueKey('windows-title-bar-search-field')),
        'Interstellar',
      );
      await tester.tap(
        find.byKey(const ValueKey('windows-title-bar-search-submit')),
      );
      await tester.pump(const Duration(milliseconds: 200));
      expect(searchedQuery, 'Interstellar');
      expect(tester.takeException(), isNull);
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    },
  );

  testWidgets(
    'Two-column Windows Settings workspace displays Favorites cards, Keycap shortcuts, and category navigation',
    (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      tester.view.physicalSize = const Size(1280, 840);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      try {
        final preferences = AppPreferences();
      final session = SessionController(SessionStore(), ServerAuthenticator());
      addTearDown(session.dispose);

      await tester.pumpWidget(
        CoveDesignSystemScope(
          style: CoveInterfaceStyle.fluent,
          child: MaterialApp(
            theme: ThemeData.dark(useMaterial3: true),
            localizationsDelegates: const [
              CoveLocalizations.delegate,
              fluent.FluentLocalizations.delegate,
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            supportedLocales: CoveLocalizations.supportedLocales,
            home: WindowsSettingsRoutePage(
              preferences: preferences,
              sessionController: session,
            ),
          ),
        ),
      );
      await tester.pump();

      expect(
        find.byKey(const ValueKey('windows-settings-category-strip')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('windows-settings-category-favorites')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('windows-favorite-theme')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('windows-favorite-engine')),
        findsOneWidget,
      );
      expect(find.text('ExoPlayer'), findsNothing);

      // Cycle player engine from Favorites home card.
      final initialEngine = preferences.playerEngine;
      await tester.tap(
        find.descendant(
          of: find.byKey(const ValueKey('windows-favorite-engine')),
          matching: find.byType(fluent.Button),
        ),
      );
      await tester.pump();
      expect(preferences.playerEngine, isNot(initialEngine));

      // Switch to Interaction & Shortcuts category -> renders physical keycaps.
      await tester.tap(
        find.byKey(const ValueKey('windows-settings-category-interaction')),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('windows-settings-shortcuts-keycaps')),
        findsOneWidget,
      );
      expect(find.text('Ctrl'), findsOneWidget);
      expect(find.text('K'), findsOneWidget);

      // Switch to About & Diagnostics -> renders troubleshoot icon cleanly.
      await tester.tap(
        find.byKey(const ValueKey('windows-settings-category-about')),
      );
      await tester.pumpAndSettle();
        expect(
          find.descendant(
            of: find.byKey(const ValueKey('windows-settings-content')),
            matching: find.byIcon(Icons.troubleshoot_outlined),
          ),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    },
  );

  testWidgets(
    'Windows Library page renders sticky frosted filter bar and dispatches type filters',
    (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      tester.view.physicalSize = const Size(1280, 840);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      try {
        final client = _FakeHttpClient((request) async {
        return http.Response(
          jsonEncode({
            'TotalRecordCount': 2,
            'Items': [
              {
                'Id': 'm-1',
                'Name': 'Blade Runner 2049',
                'Type': 'Movie',
                'IsFolder': false,
                'ProductionYear': 2017,
              },
              {
                'Id': 's-1',
                'Name': 'Severance',
                'Type': 'Series',
                'IsFolder': true,
                'ProductionYear': 2022,
              },
            ],
          }),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      });
      final repository = MediaServerRepository(client: client);
      addTearDown(repository.dispose);

      await tester.pumpWidget(
        CoveDesignSystemScope(
          style: CoveInterfaceStyle.fluent,
          child: AppDisplayLayoutScope(
            media: MediaBrowseLayout.fromPreferences(AppPreferences()),
            imageQuality: ImageQuality.standard,
            child: MaterialApp(
              theme: ThemeData.dark(useMaterial3: true),
              localizationsDelegates: const [
                CoveLocalizations.delegate,
                fluent.FluentLocalizations.delegate,
                GlobalMaterialLocalizations.delegate,
                GlobalWidgetsLocalizations.delegate,
                GlobalCupertinoLocalizations.delegate,
              ],
              supportedLocales: CoveLocalizations.supportedLocales,
              home: LibraryPage(
                server: _testServer,
                library: const MediaItem(
                  id: 'lib-1',
                  name: '精选影视',
                  type: 'CollectionFolder',
                  isFolder: true,
                ),
                repository: repository,
              ),
            ),
          ),
        ),
      );
      for (var i = 0; i < 6; i++) {
        await tester.pump();
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump(const Duration(milliseconds: 50));
      }

      expect(
        find.byKey(const ValueKey('windows-library-sticky-bar')),
        findsOneWidget,
      );
      expect(find.text('精选影视'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('windows-library-type-movies')),
        findsOneWidget,
      );
      await tester.tap(
        find.byKey(const ValueKey('windows-library-type-movies')),
      );
      for (var i = 0; i < 6; i++) {
        await tester.pump();
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump(const Duration(milliseconds: 50));
      }

        expect(
          client.requests.any((req) => req.contains('IncludeItemTypes=Movie')),
          isTrue,
        );
        expect(tester.takeException(), isNull);
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    },
  );

  test('Cinema redesign contracts exist across Home, Library, Detail, and Player', () {
    final homeFeatured = File(
      'lib/features/home/server_home_featured.dart',
    ).readAsStringSync();
    final hoverPreview = File(
      'lib/features/home/windows_media_hover_preview.dart',
    ).readAsStringSync();
    final librarySection = File(
      'lib/features/home/library_section.dart',
    ).readAsStringSync();
    final detailWindows = File(
      'lib/features/library/media_detail_windows_widgets.dart',
    ).readAsStringSync();
    final playerSurfaces = File(
      'lib/features/player/player_page_control_surfaces.dart',
    ).readAsStringSync();

    expect(homeFeatured, contains('windows-spotlight-hero'));
    expect(homeFeatured, contains('windows-spotlight-dots'));
    expect(homeFeatured, isNot(contains('windows-spotlight-play')));
    expect(homeFeatured, isNot(contains('windows-spotlight-detail')));
    expect(homeFeatured, isNot(contains('windows-spotlight-islands')));
    expect(hoverPreview, contains('WindowsMediaHoverPreviewTrigger'));
    expect(librarySection, contains('_WindowsLibraryCoverCard'));
    expect(detailWindows, contains('_WindowsImmersiveEpisodeGrid'));
    expect(detailWindows, contains('windows-season-density-toggle'));
    expect(playerSurfaces, contains('CoveWindowsGlassSurface'));
  });

  testWidgets(
    'Windows spotlight carousel renders full-width without play/detail buttons and taps to open item',
    (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      tester.view.physicalSize = const Size(1280, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      try {
        MediaItem? tapped;
        final items = const [
          MediaItem(
            id: 'hero-1',
            name: '一见钟情',
            type: 'Movie',
            isFolder: false,
            year: 2000,
            rating: 5.4,
            overview: '被丈夫遗弃的Ellen与网络公司创办人在旧金山一见钟情，开始了一段爱恨交织的故事。',
          ),
          MediaItem(
            id: 'hero-2',
            name: '沙丘',
            type: 'Movie',
            isFolder: false,
            year: 2021,
            rating: 8.3,
          ),
        ];

        await tester.pumpWidget(
          CoveDesignSystemScope(
            style: CoveInterfaceStyle.fluent,
            child: AppDisplayLayoutScope(
              media: MediaBrowseLayout.fromPreferences(AppPreferences()),
              imageQuality: ImageQuality.standard,
              child: fluent.FluentTheme(
                data: fluent.FluentThemeData.light(),
                child: MaterialApp(
                  theme: ThemeData.light(useMaterial3: true),
                  localizationsDelegates: const [
                    CoveLocalizations.delegate,
                    fluent.FluentLocalizations.delegate,
                    GlobalMaterialLocalizations.delegate,
                    GlobalWidgetsLocalizations.delegate,
                    GlobalCupertinoLocalizations.delegate,
                  ],
                  supportedLocales: CoveLocalizations.supportedLocales,
                  home: Scaffold(
                    body: WindowsFeaturedCarouselPreview(
                      server: _testServer,
                      items: items,
                      onTap: (item) => tapped = item,
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 120));

        expect(
          find.byKey(const ValueKey('windows-spotlight-hero')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('windows-spotlight-dots')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('windows-spotlight-rating-hero-1')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('windows-spotlight-play')),
          findsNothing,
        );
        expect(
          find.byKey(const ValueKey('windows-spotlight-detail')),
          findsNothing,
        );
        expect(
          find.byKey(const ValueKey('windows-spotlight-islands')),
          findsNothing,
        );
        expect(find.text('立即播放'), findsNothing);
        expect(find.text('查看详情'), findsNothing);

        await tester.tap(
          find.byKey(const ValueKey('windows-spotlight-slide-hero-1')),
        );
        await tester.pump();
        expect(tapped?.id, 'hero-1');
        expect(tester.takeException(), isNull);
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    },
  );
}
