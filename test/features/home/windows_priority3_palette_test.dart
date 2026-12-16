import 'dart:convert';
import 'dart:io';

import 'package:cove_player/app/cove_design_system.dart';
import 'package:cove_player/app/cove_localizations.dart';
import 'package:cove_player/app/cove_navigation.dart';
import 'package:cove_player/app/cove_windows_command_palette.dart';
import 'package:cove_player/app/display_layout.dart';
import 'package:cove_player/core/cache/media_snapshot_store.dart';
import 'package:cove_player/core/storage/app_preferences.dart';
import 'package:cove_player/features/library/library_page.dart';
import 'package:cove_player/features/library/media_item.dart';
import 'package:cove_player/features/library/media_server_repository.dart';
import 'package:cove_player/features/servers/server.dart';
import 'package:fluent_ui/fluent_ui.dart' as fluent;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

const _testServer = Server(
  id: 'srv-p3',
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

  testWidgets(
    'Ctrl+K opens Windows command palette, filters commands, and submits search',
    (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      tester.view.physicalSize = const Size(1280, 820);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      try {
        var commandRan = false;
        String? searchedQuery;

        await tester.pumpWidget(
          MaterialApp(
            theme: ThemeData.dark(useMaterial3: true),
            localizationsDelegates: const [
              CoveLocalizations.delegate,
              fluent.FluentLocalizations.delegate,
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            supportedLocales: CoveLocalizations.supportedLocales,
            home: CoveWindowsNavigationView(
              selectedIndex: 0,
              onSelected: (_) {},
              destinations: const [
                CoveNavigationDestination(
                  icon: Icons.dashboard_outlined,
                  selectedIcon: Icons.dashboard,
                  label: '聚合视界',
                ),
              ],
              commandActions: [
                CoveWindowsCommandAction(
                  id: 'toggle-theme',
                  label: '切换为浅色主题',
                  icon: Icons.light_mode_outlined,
                  onSelected: () => commandRan = true,
                ),
              ],
              onSearch: (q) => searchedQuery = q,
              child: const Center(child: Text('Stage')),
            ),
          ),
        );
        await tester.pump();

        expect(
          find.byKey(const ValueKey('windows-title-bar-command-trigger')),
          findsOneWidget,
        );

        await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
        await tester.sendKeyDownEvent(LogicalKeyboardKey.keyK);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.keyK);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
        await tester.pumpAndSettle();

        expect(
          find.byKey(const ValueKey('windows-command-palette')),
          findsOneWidget,
        );

        await tester.enterText(
          find.byKey(const ValueKey('windows-command-palette-input')),
          '浅色',
        );
        await tester.pump();
        await tester.tap(
          find.byKey(const ValueKey('windows-command-toggle-theme')),
        );
        await tester.pumpAndSettle();
        expect(commandRan, isTrue);

        // Re-open via title-bar Ctrl K badge and search media.
        await tester.tap(
          find.byKey(const ValueKey('windows-title-bar-command-trigger')),
        );
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(const ValueKey('windows-command-palette-input')),
          'Dune',
        );
        await tester.pump();
        await tester.tap(
          find.byKey(const ValueKey('windows-command-search-media-query')),
        );
        await tester.pumpAndSettle();
        expect(searchedQuery, 'Dune');
        expect(tester.takeException(), isNull);
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    },
  );

  testWidgets(
    'Windows Library filter bar exposes 1-click unwatched pill and quick reset',
    (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      MediaSnapshotStore.configure(enabled: false, maximumAge: Duration.zero);
      final tempDir = Directory.systemTemp.createTempSync('cove_p3_lib_');
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
            const MethodChannel('plugins.flutter.io/path_provider'),
            (_) async => tempDir.path,
          );
      addTearDown(() {
        tester.view.reset();
        if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
      });

      try {
        tester.view.physicalSize = const Size(1280, 820);
        tester.view.devicePixelRatio = 1.0;
        final client = _FakeHttpClient((request) async {
          return http.Response(
            jsonEncode({'TotalRecordCount': 0, 'Items': []}),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        });
        final repo = MediaServerRepository(client: client);
        addTearDown(repo.dispose);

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
                  repository: repo,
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

        final unwatched = find.byKey(
          const ValueKey('windows-library-quick-unplayed'),
        );
        expect(unwatched, findsOneWidget);
        await tester.tap(unwatched);
        for (var i = 0; i < 6; i++) {
          await tester.pump();
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 20)),
          );
          await tester.pump(const Duration(milliseconds: 50));
        }
        expect(
          client.requests.any((req) => req.contains('Filters=IsUnplayed')),
          isTrue,
        );
        expect(
          find.byKey(const ValueKey('windows-library-quick-reset')),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    },
  );
}
