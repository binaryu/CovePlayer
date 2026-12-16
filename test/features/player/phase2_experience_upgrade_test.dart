import 'dart:convert';
import 'dart:io';

import 'package:cove_player/app/cove_design_system.dart';
import 'package:cove_player/app/cove_localizations.dart';
import 'package:cove_player/app/display_layout.dart';
import 'package:cove_player/core/domain/media_source.dart';
import 'package:cove_player/core/storage/app_preferences.dart';
import 'package:cove_player/features/player/ai_subtitle_translator.dart';
import 'package:cove_player/features/player/danmaku/danmu_api.dart';
import 'package:cove_player/features/player/danmaku/local_danmaku_probe.dart';
import 'package:cove_player/features/player/playback_target.dart';
import 'package:cove_player/features/player/player_page.dart';
import 'package:cove_player/features/player/player_setting_models.dart';
import 'package:cove_player/features/servers/server.dart';
import 'package:cove_player/player/player_engine.dart';
import 'package:fluent_ui/fluent_ui.dart' as fluent;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  setUp(() {
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
  });

  group('Phase 2A: DandanPlay serialization, keyword search, sibling XML & drawer', () {
    test('DanmuApiEndpoint serializes and restores DandanPlay appId/appSecret', () {
      final endpoint = DanmuApiEndpoint.tryParse(
        name: '弹弹Play 官方',
        baseUrl: 'https://api.dandanplay.net',
        appId: 'my-app-id',
        appSecret: 'my-secret',
      );
      expect(endpoint, isNotNull);
      expect(endpoint!.protocol, DanmuApiProtocol.dandanPlay);

      final encoded = endpoint.toJson();
      expect(encoded['appId'], 'my-app-id');
      expect(encoded['appSecret'], 'my-secret');

      final decoded = DanmuApiEndpoint.fromJson(encoded);
      expect(decoded, isNotNull);
      expect(decoded!.appId, 'my-app-id');
      expect(decoded.appSecret, 'my-secret');
      expect(decoded.protocol, DanmuApiProtocol.dandanPlay);
    });

    test('DanmuApiClient searchAnimes and bangumiEpisodes parse results', () async {
      final endpoint = DanmuApiEndpoint.tryParse(
        name: 'Danmu',
        baseUrl: 'https://danmu.example',
      )!;
      final client = DanmuApiClient(
        client: MockClient((request) async {
          if (request.url.path == '/api/v2/search/anime') {
            expect(request.url.queryParameters['keyword'], '葬送的芙莉莲');
            return http.Response(
              jsonEncode({
                'animes': [
                  {
                    'animeId': 18534,
                    'animeTitle': '葬送的芙莉莲',
                    'typeDescription': 'TV动画',
                    'episodeCount': 28,
                  },
                ],
              }),
              200,
              headers: const {'content-type': 'application/json'},
            );
          }
          if (request.url.path == '/api/v2/bangumi/18534') {
            return http.Response(
              jsonEncode({
                'bangumi': {
                  'animeTitle': '葬送的芙莉莲',
                  'episodes': [
                    {
                      'episodeId': 185340001,
                      'episodeTitle': '第1话 冒险的终点',
                      'url': 'https://bangumi.example/18534/1',
                    },
                    {
                      'episodeId': 185340002,
                      'episodeTitle': '第2话 不必是魔法也行',
                      'url': 'https://bangumi.example/18534/2',
                    },
                  ],
                },
              }),
              200,
              headers: const {'content-type': 'application/json'},
            );
          }
          return http.Response('Not found', 404);
        }),
      );
      addTearDown(client.close);

      final animes = await client.searchAnimes(
        endpoint: endpoint,
        keyword: '葬送的芙莉莲',
      );
      expect(animes.single.animeId, 18534);
      expect(animes.single.episodeCount, 28);

      final episodes = await client.bangumiEpisodes(
        endpoint: endpoint,
        animeId: animes.single.animeId,
      );
      expect(episodes, hasLength(2));
      expect(episodes[1].episodeId, 185340002);
      expect(episodes[1].animeTitle, '葬送的芙莉莲');
    });

    test('probeSiblingLocalDanmakuProvider detects and parses adjacent .xml', () async {
      final tempDir = Directory.systemTemp.createTempSync('cove_xml_probe_');
      addTearDown(() => tempDir.deleteSync(recursive: true));
      final videoFile = File('${tempDir.path}${Platform.pathSeparator}ep01.mkv');
      final xmlFile = File('${tempDir.path}${Platform.pathSeparator}ep01.xml');
      videoFile.writeAsBytesSync(const []);
      xmlFile.writeAsStringSync(
        '<i><d p="12.5,1,25,16777215,0,0,0,0">hello sibling</d></i>',
      );

      final provider = probeSiblingLocalDanmakuProvider(videoFile.uri);
      expect(provider, isNotNull);
      final comments = await provider!.load();
      expect(comments.single.text, 'hello sibling');
    });

    testWidgets(
      'Windows PlayerPage drawer renders dedicated Danmaku tab with XML import & manual search',
      (tester) async {
        debugDefaultTargetPlatformOverride = TargetPlatform.windows;
        final tempDir = Directory.systemTemp.createTempSync('cove_p2_drawer_');
        final messenger =
            TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
        messenger.setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'),
          (_) async => tempDir.path,
        );
        addTearDown(() {
          tester.view.reset();
          if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
        });

        try {
          tester.view.physicalSize = const Size(1280, 760);
          tester.view.devicePixelRatio = 1.0;
          const server = Server(
            id: 'srv-1',
            kind: ServerKind.emby,
            url: 'https://emby.example.com',
            token: 'token',
            userId: 'user-1',
            userName: 'Alice',
            deviceId: 'win-device',
          );
          final prefs = AppPreferences();
          final endpoint = DanmuApiEndpoint.tryParse(
            name: 'LogVar',
            baseUrl: 'https://danmu.example',
          )!;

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
                  home: PlayerPage(
                    server: server,
                    preferences: prefs,
                    playbackPreferences: prefs.playbackPreferences(),
                    engine: PlayerEnginePreference.mdk,
                    danmuApiEndpoints: [endpoint],
                    source: PlayerSource(
                      url: Uri.parse('http://127.0.0.1:0/test.mp4'),
                      title: 'Test',
                      offlineOnly: true,
                    ),
                    target: PlaybackTarget(
                      itemId: 'item-1',
                      mediaSourceId: 'src-1',
                      playSessionId: 'sess-1',
                      playMethod: 'DirectPlay',
                      source: Uri.parse('http://127.0.0.1:0/test.mp4'),
                      externalSubtitles: const [],
                      mediaDuration: const Duration(minutes: 24),
                      resumePosition: Duration.zero,
                    ),
                  ),
                ),
              ),
            ),
          );
          await tester.pump(const Duration(milliseconds: 250));

          await tester.tap(
            find.byKey(const ValueKey('windows-player-side-drawer-button')),
          );
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 200));

          expect(
            find.byKey(const ValueKey('windows-drawer-tab-subtitle')),
            findsOneWidget,
          );
          expect(
            find.byKey(const ValueKey('windows-drawer-tab-danmaku')),
            findsOneWidget,
          );

          await tester.tap(
            find.byKey(const ValueKey('windows-drawer-tab-danmaku')),
          );
          await tester.pump();

          expect(
            find.byKey(const ValueKey('windows-danmaku-manual-search')),
            findsOneWidget,
          );
          expect(
            find.byKey(const ValueKey('windows-danmaku-import-xml')),
            findsOneWidget,
          );

          await tester.pumpWidget(const SizedBox());
          await tester.pump(const Duration(minutes: 2));
        } finally {
          debugDefaultTargetPlatformOverride = null;
        }
      },
    );
  });

  group('Phase 2B & 2C: AI local HTTP, fence stripping, retry, preferences & scope isolation', () {
    test(
      'AiSubtitleTranslator supports local HTTP without API key, strips markdown fences, and retries 429/503',
      () async {
        var attempt = 0;
        final authHeaders = <String?>[];
        final translator = AiSubtitleTranslator(
          client: MockClient((request) async {
            attempt++;
            authHeaders.add(request.headers['Authorization']);
            if (attempt == 1) {
              return http.Response('rate limit', 429);
            }
            if (attempt == 2) {
              return http.Response('upstream error', 503);
            }
            return http.Response(
              jsonEncode({
                'choices': [
                  {
                    'message': {
                      'content':
                          '```json\n{"translations": ["你好世界"]}\n```',
                    },
                  },
                ],
                'usage': {'total_tokens': 42},
              }),
              200,
              headers: const {'content-type': 'application/json'},
            );
          }),
        );
        addTearDown(translator.dispose);

        var reportedUsage = 0;
        final localResults = await translator.translate(
          cues: const [
            MediaSubtitleCue(
              start: Duration.zero,
              end: Duration(seconds: 2),
              text: 'Hello world',
            ),
          ],
          apiBaseUrl: Uri.parse('http://127.0.0.1:11434/v1'),
          apiKey: '',
          model: 'qwen2.5:7b',
          targetLanguage: '简体中文',
          bilingual: false,
          batchSize: 10,
          onUsage: (tokens) async => reportedUsage += tokens,
        );

        expect(attempt, 3);
        expect(authHeaders, everyElement(isNull));
        expect(localResults.single.text, '你好世界');
        expect(reportedUsage, 42);

        // LAN IP also valid over HTTP, public HTTP rejected.
        expect(
          AiSubtitleTranslator.isValidApiBaseUrl(
            Uri.parse('http://192.168.1.50:8000/v1'),
          ),
          isTrue,
        );
        expect(
          AiSubtitleTranslator.isValidApiBaseUrl(
            Uri.parse('http://api.openai.com/v1'),
          ),
          isFalse,
        );
      },
    );

    test(
      'AppPreferences accepts local HTTP AI endpoint, exposes isAiSubtitleConfigured, and persists skipAiSubtitleCostWarning',
      () async {
        final prefs = AppPreferences();
        await prefs.setAiSubtitleTranslationService(
          apiBaseUrl: 'http://127.0.0.1:11434/v1',
          model: 'qwen2.5:7b',
          apiKey: '',
        );
        await prefs.setSkipAiSubtitleCostWarning(true);

        expect(prefs.isAiSubtitleConfigured, isTrue);
        expect(prefs.skipAiSubtitleCostWarning, isTrue);

        final restored = AppPreferences();
        await restored.restore();
        expect(restored.aiSubtitleApiBaseUrl, 'http://127.0.0.1:11434/v1');
        expect(restored.isAiSubtitleConfigured, isTrue);
        expect(restored.skipAiSubtitleCostWarning, isTrue);
      },
    );

    test(
      'rememberScopedPlaybackSelection isolates movie track changes from account scope while saving series scope',
      () async {
        final prefs = AppPreferences();
        await prefs.updatePlaybackSelection(
          'server-1',
          'user-1',
          PlaybackSelectionScope.account,
          const PlaybackSelectionPreference(
            audio: PlaybackTrackFingerprint(type: 'audio', language: 'eng'),
          ),
        );

        // Movie has no seriesId -> must NOT overwrite account scope.
        await prefs.rememberScopedPlaybackSelection(
          serverId: 'server-1',
          userId: 'user-1',
          itemId: 'movie-1',
          seriesId: null,
          preference: const PlaybackSelectionPreference(
            audio: PlaybackTrackFingerprint(type: 'audio', language: 'jpn'),
          ),
        );

        final movieSelection = prefs.playbackSelection(
          'server-1',
          'user-1',
          'movie-1',
        );
        final otherMovieSelection = prefs.playbackSelection(
          'server-1',
          'user-1',
          'movie-2',
        );
        expect(movieSelection.audio?.language, 'jpn');
        expect(otherMovieSelection.audio?.language, 'eng');

        // Series episode -> updates item AND series scope cleanly.
        await prefs.rememberScopedPlaybackSelection(
          serverId: 'server-1',
          userId: 'user-1',
          itemId: 'ep-1',
          seriesId: 'series-1',
          preference: const PlaybackSelectionPreference(
            primarySubtitle: PlaybackTrackFingerprint(
              type: 'subtitle',
              language: 'zho',
            ),
          ),
        );
        final nextEpSelection = prefs.playbackSelection(
          'server-1',
          'user-1',
          'ep-2',
          seriesId: 'series-1',
        );
        expect(nextEpSelection.primarySubtitle?.language, 'zho');

        final restored = AppPreferences();
        await restored.restore();
        expect(
          restored.playbackSelection('server-1', 'user-1', 'movie-1').audio?.language,
          'ja',
        );
        expect(
          restored.playbackSelection('server-1', 'user-1', 'movie-2').audio?.language,
          'en',
        );
        expect(
          restored
              .playbackSelection('server-1', 'user-1', 'ep-2', seriesId: 'series-1')
              .primarySubtitle
              ?.language,
          'zh',
        );
      },
    );
  });
}
