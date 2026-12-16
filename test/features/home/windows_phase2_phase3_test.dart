import 'dart:convert';
import 'dart:io';

import 'package:cove_player/app/cove_design_system.dart';
import 'package:cove_player/app/cove_fluent.dart';
import 'package:cove_player/app/cove_localizations.dart';
import 'package:cove_player/app/display_layout.dart';
import 'package:cove_player/core/cache/media_snapshot_store.dart';
import 'package:cove_player/core/domain/anime4k_policy.dart';
import 'package:cove_player/core/storage/app_preferences.dart';
import 'package:cove_player/core/storage/session_store.dart';
import 'package:cove_player/features/library/media_brand_icons.dart';
import 'package:cove_player/features/library/media_detail_page.dart';
import 'package:cove_player/features/library/media_item.dart';
import 'package:cove_player/features/library/media_server_repository.dart';
import 'package:cove_player/features/servers/server.dart';
import 'package:cove_player/features/servers/server_authenticator.dart';
import 'package:cove_player/features/servers/session_controller.dart';
import 'package:crypto/crypto.dart';
import 'package:fluent_ui/fluent_ui.dart' as fluent;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

const _server = Server(
  id: 'srv-win',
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
    requests.add('${request.method} ${request.url.path}');
    final response = await _handler(request);
    return http.StreamedResponse(
      Stream<List<int>>.value(response.bodyBytes),
      response.statusCode,
      headers: response.headers,
      request: request,
    );
  }
}

Future<void> _flushAsyncAndPump(WidgetTester tester, {int rounds = 5}) async {
  for (var i = 0; i < rounds; i++) {
    await tester.pump();
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
    await tester.pump(const Duration(milliseconds: 50));
  }
}

late final Directory _sharedTestTempDir;

void _mockPlatformChannels() {
  const pathChannel = MethodChannel('plugins.flutter.io/path_provider');
  const downloads = MethodChannel('cove_player/offline_downloads');
  const events = MethodChannel('cove_player/offline_download_events');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  messenger.setMockMethodCallHandler(
    pathChannel,
    (call) async => _sharedTestTempDir.path,
  );
  messenger.setMockMethodCallHandler(downloads, (call) async {
    if (call.method == 'listDownloads') return const <Object?>[];
    if (call.method == 'status') {
      return {
        'id': 'srv-win:movie-1',
        'title': 'Inception',
        'state': 'none',
        'bytesDownloaded': 0,
        'contentLength': 0,
      };
    }
    return null;
  });
  messenger.setMockMethodCallHandler(events, (_) async => null);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() {
    _sharedTestTempDir = Directory.systemTemp.createTempSync('cove_win_test_');
    MediaSnapshotStore.configure(
      enabled: false,
      maximumAge: Duration.zero,
    );
  });
  tearDownAll(() {
    if (_sharedTestTempDir.existsSync()) {
      _sharedTestTempDir.deleteSync(recursive: true);
    }
  });

  testWidgets(
    'Windows Movie detail shows dual-column poster, SVG ratings, media info cards, and text-only links',
    (tester) async {
      _mockPlatformChannels();
      tester.view.physicalSize = const Size(1360, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      final repository = MediaServerRepository(
        client: _FakeHttpClient((request) async {
          final path = request.url.path;
          final moviePayload = {
            'Id': 'movie-1',
            'Name': 'Inception',
            'Type': 'Movie',
            'IsFolder': false,
            'ProductionYear': 2010,
            'RunTimeTicks': 88800000000,
            'Overview': 'A dream heist thriller.',
            'CommunityRating': 8.8,
            'CriticRating': 87,
            'OfficialRating': 'PG-13',
            'Genres': ['Sci-Fi', 'Action'],
            'Studios': [
              {'Name': 'Warner Bros.'},
            ],
            'ProviderIds': {
              'Tmdb': '27205',
              'Imdb': 'tt1375666',
              'Douban': '3541415',
            },
            'ExternalUrls': [
              {
                'Name': 'IMDb',
                'Url': 'https://www.imdb.com/title/tt1375666/',
              },
              {
                'Name': 'MovieDb',
                'Url': 'https://www.themoviedb.org/movie/27205',
              },
            ],
            'MediaSources': [
              {
                'Id': 'src-4k',
                'Name': '4K HDR',
                'Container': 'mkv',
                'Size': 21474836480,
                'Bitrate': 25000000,
                'MediaStreams': [
                  {
                    'Index': 0,
                    'Type': 'Video',
                    'Codec': 'hevc',
                    'Width': 3840,
                    'Height': 2160,
                    'RealFrameRate': 23.976,
                    'VideoRange': 'HDR10',
                  },
                  {
                    'Index': 1,
                    'Type': 'Audio',
                    'Codec': 'truehd',
                    'Channels': 8,
                    'DisplayTitle': 'English TrueHD 7.1',
                    'Language': 'eng',
                    'IsDefault': true,
                  },
                  {
                    'Index': 2,
                    'Type': 'Subtitle',
                    'Codec': 'ass',
                    'DisplayTitle': 'Chinese Simplified',
                    'Language': 'chi',
                    'IsDefault': true,
                  },
                ],
              },
            ],
          };
          if (path.endsWith('/Items')) {
            return http.Response(
              jsonEncode({'Items': [moviePayload]}),
              200,
              headers: {'content-type': 'application/json; charset=utf-8'},
            );
          }
          if (path.endsWith('/PlaybackInfo')) {
            return http.Response(
              jsonEncode({'MediaSources': moviePayload['MediaSources']}),
              200,
              headers: {'content-type': 'application/json; charset=utf-8'},
            );
          }
          if (path.endsWith('/Ancestors')) {
            return http.Response(
              jsonEncode([]),
              200,
              headers: {'content-type': 'application/json; charset=utf-8'},
            );
          }
          return http.Response(
            jsonEncode({'Items': []}),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }),
      );
      addTearDown(repository.dispose);

      try {
        final sessionController = SessionController(
          SessionStore(),
          ServerAuthenticator(),
        );
        addTearDown(sessionController.dispose);
        await tester.pumpWidget(
          CoveDesignSystemScope(
            style: CoveInterfaceStyle.fluent,
            child: MaterialApp(
              localizationsDelegates: const [
                CoveLocalizations.delegate,
                fluent.FluentLocalizations.delegate,
                GlobalMaterialLocalizations.delegate,
                GlobalWidgetsLocalizations.delegate,
                GlobalCupertinoLocalizations.delegate,
              ],
              supportedLocales: CoveLocalizations.supportedLocales,
              home: CoveWindowsFluentTheme(
                child: AppDisplayLayoutScope(
                  media: MediaBrowseLayout.fromPreferences(AppPreferences()),
                  imageQuality: ImageQuality.standard,
                  child: MediaDetailPage(
                    server: _server,
                    item: const MediaItem(
                      id: 'movie-1',
                      name: 'Inception',
                      type: 'Movie',
                      isFolder: false,
                    ),
                    preferences: AppPreferences(),
                    sessionController: sessionController,
                    repository: repository,
                  ),
                ),
              ),
            ),
          ),
        );
        await _flushAsyncAndPump(tester);

        expect(find.byKey(const ValueKey('windows-detail-poster')), findsOneWidget);
        expect(find.byKey(const ValueKey('windows-detail-title')), findsOneWidget);
        expect(find.byKey(const ValueKey('windows-detail-ratings')), findsOneWidget);
        expect(
          find.descendant(
            of: find.byKey(const ValueKey('windows-detail-ratings')),
            matching: find.byType(MediaBrandIcon),
          ),
          findsWidgets,
        );
        expect(
          find.byKey(const ValueKey('windows-detail-switch-route')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('windows-detail-player-engine')),
          findsOneWidget,
        );

        await tester.drag(
          find.byKey(const ValueKey('windows-detail-scroll')),
          const Offset(0, -600),
        );
        await tester.pump();
        for (var i = 0; i < 4; i++) {
          await tester.pump(const Duration(milliseconds: 50));
        }
        final linksFinder = find.byKey(const ValueKey('windows-detail-links'));
        expect(linksFinder, findsOneWidget);
        expect(
          find.descendant(
            of: linksFinder,
            matching: find.byType(MediaBrandIcon),
          ),
          findsNothing,
        );

        final mediaInfoFinder = find.byKey(
          const ValueKey('windows-detail-media-info'),
        );
        expect(mediaInfoFinder, findsOneWidget);
        expect(tester.takeException(), isNull);
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(const Duration(seconds: 11));
        debugDefaultTargetPlatformOverride = null;
      }
    },
  );

  testWidgets(
    'Windows Series detail supports text season dropdown and one-tap batch mark watched',
    (tester) async {
      _mockPlatformChannels();
      tester.view.physicalSize = const Size(1360, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      final fakeClient = _FakeHttpClient((request) async {
        final path = request.url.path;
        if (path == '/Items') {
          return http.Response(
            jsonEncode({
              'Items': [
                {
                  'Id': 'series-1',
                  'Name': 'Dark',
                  'Type': 'Series',
                  'IsFolder': true,
                  'Overview': 'Time travel mystery.',
                },
              ],
            }),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }
        if (path.endsWith('/Ancestors')) {
          return http.Response(
            jsonEncode([]),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }
        if (path.endsWith('/Shows/series-1/Seasons')) {
          return http.Response(
            jsonEncode({
              'Items': [
                {
                  'Id': 'season-1',
                  'Name': '第 1 季',
                  'Type': 'Season',
                  'IsFolder': true,
                  'IndexNumber': 1,
                },
                {
                  'Id': 'season-2',
                  'Name': '第 2 季',
                  'Type': 'Season',
                  'IsFolder': true,
                  'IndexNumber': 2,
                },
              ],
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (path.endsWith('/Shows/series-1/Episodes') ||
            path.endsWith('/Users/user-1/Items')) {
          final seasonId =
              request.url.queryParameters['ParentId'] ??
              request.url.queryParameters['SeasonId'];
          final items = seasonId == 'season-2'
              ? [
                  {
                    'Id': 'ep-21',
                    'Name': 'Beginnings and Endings',
                    'Type': 'Episode',
                    'IsFolder': false,
                    'SeasonId': 'season-2',
                    'IndexNumber': 1,
                    'ParentIndexNumber': 2,
                    'UserData': {'Played': true},
                  },
                ]
              : (path.endsWith('/Shows/series-1/Episodes') ||
                    seasonId == 'season-1')
              ? [
                  {
                    'Id': 'ep-1',
                    'Name': 'Secrets',
                    'Type': 'Episode',
                    'IsFolder': false,
                    'SeasonId': 'season-1',
                    'IndexNumber': 1,
                    'ParentIndexNumber': 1,
                    'UserData': {'Played': false},
                  },
                  {
                    'Id': 'ep-2',
                    'Name': 'Lies',
                    'Type': 'Episode',
                    'IsFolder': false,
                    'SeasonId': 'season-1',
                    'IndexNumber': 2,
                    'ParentIndexNumber': 1,
                    'UserData': {'Played': false},
                  },
                ]
              : <Map<String, Object?>>[];
          return http.Response(
            jsonEncode({'Items': items}),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (path.contains('/PlayedItems/')) {
          return http.Response('{}', 200);
        }
        return http.Response(jsonEncode({'Items': []}), 200);
      });
      final repository = MediaServerRepository(client: fakeClient);
      addTearDown(repository.dispose);

      try {
        await tester.pumpWidget(
          CoveDesignSystemScope(
            style: CoveInterfaceStyle.fluent,
            child: MaterialApp(
              localizationsDelegates: const [
                CoveLocalizations.delegate,
                fluent.FluentLocalizations.delegate,
                GlobalMaterialLocalizations.delegate,
                GlobalWidgetsLocalizations.delegate,
                GlobalCupertinoLocalizations.delegate,
              ],
              supportedLocales: CoveLocalizations.supportedLocales,
              home: CoveWindowsFluentTheme(
                child: AppDisplayLayoutScope(
                  media: MediaBrowseLayout.fromPreferences(AppPreferences()),
                  imageQuality: ImageQuality.standard,
                  child: MediaDetailPage(
                    server: _server,
                    item: const MediaItem(
                      id: 'series-1',
                      name: 'Dark',
                      type: 'Series',
                      isFolder: true,
                    ),
                    preferences: AppPreferences(),
                    repository: repository,
                  ),
                ),
              ),
            ),
          ),
        );
        final browserFinder = find.byKey(
          const ValueKey('windows-season-episode-browser'),
        );
        for (var i = 0; i < 12 && browserFinder.evaluate().isEmpty; i++) {
          await _flushAsyncAndPump(tester, rounds: 2);
          if (browserFinder.evaluate().isEmpty &&
              find.byKey(const ValueKey('windows-detail-scroll')).evaluate().isNotEmpty) {
            await tester.drag(
              find.byKey(const ValueKey('windows-detail-scroll')),
              const Offset(0, -280),
            );
            await _flushAsyncAndPump(tester, rounds: 1);
          }
        }
        final exc = tester.takeException();
        expect(
          browserFinder,
          findsOneWidget,
          reason:
              'exc=$exc Requests=${fakeClient.requests} Texts=${find.byType(Text).evaluate().map((e) => (e.widget as Text).data).toList()}',
        );

        expect(
          find.byKey(const ValueKey('windows-season-dropdown')),
          findsOneWidget,
        );
        final batchBtn = find.byKey(
          const ValueKey('windows-season-batch-played'),
        );
        expect(batchBtn, findsOneWidget);
        await tester.ensureVisible(batchBtn);
        await _flushAsyncAndPump(tester, rounds: 1);
        expect(find.text('整季标记已观看'), findsOneWidget);

        await tester.tap(batchBtn);
        await _flushAsyncAndPump(tester);

        expect(
          fakeClient.requests.where((r) => r.contains('/PlayedItems/')),
          containsAll([
            'POST /Users/user-1/PlayedItems/ep-1',
            'POST /Users/user-1/PlayedItems/ep-2',
          ]),
          reason: 'batchBtn rect=${tester.getRect(batchBtn)} requests=${fakeClient.requests}',
        );
        expect(find.text('取消整季已观看'), findsOneWidget);
        expect(tester.takeException(), isNull);
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(const Duration(seconds: 11));
        debugDefaultTargetPlatformOverride = null;
      }
    },
  );

  test('Phase 3 Anime4K v4 & adaptive-sharpen presets match packaged GLSL files', () {
    for (final mode in [
      Anime4kMode.adaptiveSharpen,
      Anime4kMode.modeA,
      Anime4kMode.modeAHq,
      Anime4kMode.modeB,
      Anime4kMode.modeBHq,
      Anime4kMode.modeCHq,
    ]) {
      final plan = Anime4kPolicy.resolve(mode);
      expect(plan.effectiveMode, mode);
      expect(plan.isFallback, isFalse);
      expect(plan.shaderAssets, isNotEmpty);
    }

    for (final asset in Anime4kShaderAsset.values) {
      final file = File(asset.assetPath);
      expect(file.existsSync(), isTrue, reason: 'Missing ${asset.assetPath}');
      if (asset != Anime4kShaderAsset.deblurOriginalX2) {
        final actualSha = sha256.convert(file.readAsBytesSync()).toString().toUpperCase();
        expect(actualSha, asset.sha256, reason: 'Hash mismatch on ${asset.fileName}');
      }
    }
  });

  test('Phase 3 Windows player flyouts, hold-speed, drag-seek, and dynamic crop contracts exist', () {
    final surfaces = File(
      'lib/features/player/player_page_control_surfaces.dart',
    ).readAsStringSync();
    final controls = File(
      'lib/features/player/player_page_controls.dart',
    ).readAsStringSync();
    final interactions = File(
      'lib/features/player/player_page_interactions.dart',
    ).readAsStringSync();
    final playerPage = File(
      'lib/features/player/player_page.dart',
    ).readAsStringSync();
    final mpvVideo = File('lib/player/mpv_video.dart').readAsStringSync();

    expect(surfaces, contains('_WindowsPlayerSpeedButton'));
    expect(surfaces, contains('_WindowsPlayerTracksButton'));
    expect(surfaces, contains('_WindowsPlayerMediaInfoButton'));
    expect(controls, contains('_WindowsPlayerSpeedButton'));
    expect(controls, contains('_WindowsPlayerTracksButton'));
    expect(controls, contains('_WindowsPlayerMediaInfoButton'));
    expect(interactions, contains('_isWindowsMouseGesture'));
    expect(interactions, contains('_rightArrowHoldTimer'));
    expect(playerPage, contains('_toggleDimSecondaryDisplays'));
    expect(playerPage, contains('_toggleDynamicBlackBarCrop'));
    expect(playerPage, contains('_syncWindowsTaskbarPlaybackState'));
    expect(mpvVideo, contains('setDynamicBlackBarCrop'));
    expect(mpvVideo, contains('@cove_cropdetect:lavfi=[cropdetect='));
    expect(mpvVideo, contains('auto-copy'));
    expect(surfaces, contains('onOpenChanged(false)'));
    expect(interactions, contains('PointerDeviceKind.trackpad'));
    final playbackActions = File(
      'lib/features/player/player_page_playback_actions.dart',
    ).readAsStringSync();
    expect(playbackActions, contains('_dynamicBlackBarCropEnabled = false;'));
  });

  test('Windows MDK plugin & controller reliability contracts exist', () {
    final fvpPlugin = File(
      'third_party/fvp/windows/fvp_plugin.cpp',
    ).readAsStringSync();
    final mdkController = File(
      'lib/player/mdk_controller_io.dart',
    ).readAsStringSync();

    expect(
      fvpPlugin,
      contains('flt_surface_desc->format = kFlutterDesktopPixelFormatBGRA8888;'),
    );
    expect(fvpPlugin, contains('GetGraphicsAdapter(&adapter)'));
    expect(fvpPlugin, contains('UnregisterTexture('));
    expect(fvpPlugin, contains('GetDeviceRemovedReason()'));
    expect(mdkController, contains('_isFatalMdkEvent'));
    expect(mdkController, contains("'avio.reconnect'"));
    expect(mdkController, isNot(contains('MDK TRACE')));
  });
}
