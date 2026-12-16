import 'dart:convert';
import 'dart:io';

import 'package:cove_player/app/cove_design_system.dart';
import 'package:cove_player/app/cove_fluent.dart';
import 'package:cove_player/app/cove_localizations.dart';
import 'package:cove_player/app/display_layout.dart';
import 'package:cove_player/core/cache/media_snapshot_store.dart';
import 'package:cove_player/core/storage/app_preferences.dart';
import 'package:cove_player/features/home/library_section.dart';
import 'package:cove_player/features/home/media_rail.dart';
import 'package:cove_player/features/home/windows_media_hover_preview.dart';
import 'package:cove_player/features/library/media_detail_page.dart';
import 'package:cove_player/features/library/media_item.dart';
import 'package:cove_player/features/library/media_server_repository.dart';
import 'package:cove_player/features/servers/server.dart';
import 'package:fluent_ui/fluent_ui.dart' as fluent;
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

const _testServer = Server(
  id: 'srv-p1',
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

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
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

  test('lib/ uses unified Material rounded icons without FluentIcons/WindowsIcons', () {
    final legacyMatches = <String>[];
    for (final entity in Directory('lib').listSync(recursive: true)) {
      if (entity is! File || !entity.path.endsWith('.dart')) continue;
      final content = entity.readAsStringSync();
      if (content.contains('FluentIcons.') || content.contains('WindowsIcons.')) {
        legacyMatches.add(entity.path);
      }
    }
    expect(legacyMatches, isEmpty);
  });

  testWidgets(
    'Windows portrait MediaPosterCard hides rating badge at rest and reveals it on hover',
    (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      final tempDir = Directory.systemTemp.createTempSync('cove_p1_card_');
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
            const MethodChannel('plugins.flutter.io/path_provider'),
            (_) async => tempDir.path,
          );
      addTearDown(() {
        if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
      });
      try {
        const movie = MediaItem(
          id: 'm1',
          name: 'Dune',
          type: 'Movie',
          isFolder: false,
          year: 2021,
          rating: 8.5,
        );
        await tester.pumpWidget(
          CoveDesignSystemScope(
            style: CoveInterfaceStyle.fluent,
            child: AppDisplayLayoutScope(
              media: const MediaBrowseLayout(
                posterWidth: 132,
                railHeight: 240,
                railSpacing: 12,
                gridMainAxisSpacing: 18,
                gridCrossAxisSpacing: 12,
                posterSize: PosterSize.standard,
              ),
              imageQuality: ImageQuality.standard,
              child: MaterialApp(
                theme: ThemeData.dark(useMaterial3: true),
                home: CoveWindowsFluentTheme(
                  child: Scaffold(
                    body: Center(
                      child: MediaPosterCard(
                        key: const ValueKey('p1-portrait-card'),
                        server: _testServer,
                        item: movie,
                        showProgress: false,
                        onTap: () {},
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 200));

        expect(find.text('Dune'), findsOneWidget);
        expect(find.text('2021'), findsOneWidget);

        final opacityAtRest = tester.widget<AnimatedOpacity>(
          find.ancestor(
            of: find.text('8.5'),
            matching: find.byType(AnimatedOpacity),
          ),
        );
        expect(opacityAtRest.opacity, 0.0);

        final gesture = await tester.createGesture(
          kind: PointerDeviceKind.mouse,
        );
        await gesture.addPointer(location: Offset.zero);
        addTearDown(gesture.removePointer);
        await tester.pump();
        await gesture.moveTo(
          tester.getCenter(
            find.descendant(
              of: find.byKey(const ValueKey('p1-portrait-card')),
              matching: find.byType(InkWell),
            ),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 220));

        final opacityOnHover = tester.widget<AnimatedOpacity>(
          find.ancestor(
            of: find.text('8.5'),
            matching: find.byType(AnimatedOpacity),
          ),
        );
        expect(opacityOnHover.opacity, 1.0);
        // Hovering longer than 520ms must not spawn any floating preview card.
        await tester.pump(const Duration(milliseconds: 700));
        expect(find.byType(WindowsMediaHoverPreviewTrigger), findsNothing);
        expect(find.text('Dune'), findsOneWidget);
        await gesture.moveTo(Offset.zero);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 220));
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(seconds: 15));
        expect(tester.takeException(), isNull);
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    },
  );

  testWidgets(
    'Windows MediaDetailPage Hero displays technical spec badges and prominent Play CTA',
    (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      MediaSnapshotStore.configure(enabled: false, maximumAge: Duration.zero);
      final tempDir = Directory.systemTemp.createTempSync('cove_p1_detail_');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(
        const MethodChannel('plugins.flutter.io/path_provider'),
        (_) async => tempDir.path,
      );
      messenger.setMockMethodCallHandler(
        const MethodChannel('plugins.it_nomads.com/flutter_secure_storage'),
        (_) async => null,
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
            jsonEncode({
              'Id': 'm-4k',
              'Name': 'Arrival',
              'Type': 'Movie',
              'IsFolder': false,
              'ProductionYear': 2016,
              'RunTimeTicks': 116 * 600000000,
              'CommunityRating': 8.2,
              'OfficialRating': 'PG-13',
              'Genres': ['科幻', '剧情'],
              'MediaSources': [
                {
                  'Id': 'src-1',
                  'Name': '4K Remux',
                  'Container': 'mkv',
                  'SupportsDirectPlay': true,
                  'MediaStreams': [
                    {
                      'Type': 'Video',
                      'Index': 0,
                      'Width': 3840,
                      'Height': 2160,
                      'Codec': 'hevc',
                      'VideoRangeType': 'HDR10',
                    },
                    {
                      'Type': 'Subtitle',
                      'Index': 1,
                      'DisplayTitle': '简体中文',
                      'IsDefault': true,
                    },
                  ],
                },
              ],
            }),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        });
        final repo = MediaServerRepository(client: client);
        addTearDown(repo.dispose);
        final prefs = AppPreferences();

        await tester.pumpWidget(
          CoveDesignSystemScope(
            style: CoveInterfaceStyle.fluent,
            child: AppDisplayLayoutScope(
              media: MediaBrowseLayout.fromPreferences(prefs),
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
                home: MediaDetailPage(
                  server: _testServer,
                  item: const MediaItem(
                    id: 'm-4k',
                    name: 'Arrival',
                    type: 'Movie',
                    isFolder: false,
                  ),
                  preferences: prefs,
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

        expect(
          find.byKey(const ValueKey('windows-detail-title')),
          findsOneWidget,
        );
        final techBadges = find.byKey(
          const ValueKey('windows-detail-tech-badges'),
        );
        expect(techBadges, findsOneWidget);
        expect(
          find.descendant(of: techBadges, matching: find.text('4K')),
          findsOneWidget,
        );
        expect(
          find.descendant(of: techBadges, matching: find.text('HDR10')),
          findsOneWidget,
        );
        expect(
          find.descendant(of: techBadges, matching: find.text('HEVC')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('playback-source-choice')),
          findsOneWidget,
        );
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(seconds: 15));
        expect(tester.takeException(), isNull);
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    },
  );

  testWidgets(
    'Windows My Media section wraps libraries into multiple rows instead of clipping',
    (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      MediaSnapshotStore.configure(enabled: false, maximumAge: Duration.zero);
      final tempDir = Directory.systemTemp.createTempSync('cove_p1_libs_');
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
        tester.view.physicalSize = const Size(1020, 760);
        tester.view.devicePixelRatio = 1.0;

        final client = _FakeHttpClient((request) async {
          return http.Response(
            jsonEncode({
              'Items': [
                for (var i = 1; i <= 6; i++)
                  {
                    'Id': 'lib-$i',
                    'Name': '媒体库 $i',
                    'Type': 'CollectionFolder',
                    'CollectionType': 'tvshows',
                    'IsFolder': true,
                  },
              ],
            }),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        });
        final repo = MediaServerRepository(client: client);
        addTearDown(repo.dispose);
        final prefs = AppPreferences();

        await tester.pumpWidget(
          CoveDesignSystemScope(
            style: CoveInterfaceStyle.fluent,
            child: AppDisplayLayoutScope(
              media: MediaBrowseLayout.fromPreferences(prefs),
              imageQuality: ImageQuality.standard,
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
                home: CoveWindowsFluentTheme(
                  child: Scaffold(
                    body: SingleChildScrollView(
                      child: LibrarySections(
                        server: _testServer,
                        repository: repo,
                        overviewOnly: true,
                      ),
                    ),
                  ),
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
          find.byKey(const ValueKey('windows-library-overview-grid')),
          findsOneWidget,
        );
        final firstRect = tester.getRect(
          find.byKey(const ValueKey('windows-library-cover-lib-1')),
        );
        final sixthRect = tester.getRect(
          find.byKey(const ValueKey('windows-library-cover-lib-6')),
        );
        expect(sixthRect.top, greaterThan(firstRect.bottom));
        expect(sixthRect.right, lessThanOrEqualTo(1020.0));

        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(seconds: 15));
        expect(tester.takeException(), isNull);
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    },
  );
}
