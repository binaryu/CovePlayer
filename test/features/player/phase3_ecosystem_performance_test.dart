import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:cove_player/app/cove_design_system.dart';
import 'package:cove_player/app/cove_localizations.dart';
import 'package:cove_player/app/display_layout.dart';
import 'package:cove_player/core/config/cove_app_config.dart';
import 'package:cove_player/core/storage/app_preferences.dart';
import 'package:cove_player/core/trakt/trakt_service.dart';
import 'package:cove_player/features/library/alist_media_source.dart';
import 'package:cove_player/features/library/cloud115_api.dart';
import 'package:cove_player/features/library/cloud115_media_source.dart';
import 'package:cove_player/features/library/directory_listing_cache.dart';
import 'package:cove_player/features/library/local_subtitle_text_cache.dart';
import 'package:cove_player/features/library/media_item.dart';
import 'package:cove_player/features/library/media_server_repository.dart';
import 'package:cove_player/features/library/media_source.dart';
import 'package:cove_player/features/library/remote_media_connection.dart';
import 'package:cove_player/features/library/search_page.dart';
import 'package:cove_player/features/library/webdav_media_source.dart';
import 'package:cove_player/features/library/webdav_range_proxy.dart';
import 'package:cove_player/features/player/danmaku/http_danmaku_provider.dart';
import 'package:cove_player/features/player/emby_bif_thumbnails.dart';
import 'package:cove_player/features/player/playback_target.dart';
import 'package:cove_player/features/player/trakt_playback_reporter.dart';
import 'package:cove_player/features/servers/server.dart';
import 'package:cove_player/features/servers/server_session_cache.dart';
import 'package:fluent_ui/fluent_ui.dart' as fluent;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

Uint8List _buildTestBif(List<({int timestampUnits, List<int> frameBytes})> entries, {int multiplierMs = 10000}) {
  const headerSize = 64;
  final tableSize = (entries.length + 1) * 8;
  var totalBytes = headerSize + tableSize;
  for (final entry in entries) {
    totalBytes += entry.frameBytes.length;
  }
  final buffer = Uint8List(totalBytes);
  final data = ByteData.sublistView(buffer);
  const magic = [0x89, 0x42, 0x49, 0x46, 0x0d, 0x0a, 0x1a, 0x0a];
  for (var i = 0; i < magic.length; i++) {
    buffer[i] = magic[i];
  }
  data.setUint32(8, 0, Endian.little);
  data.setUint32(12, entries.length, Endian.little);
  data.setUint32(16, multiplierMs, Endian.little);

  var offset = headerSize + tableSize;
  for (var i = 0; i < entries.length; i++) {
    final pos = headerSize + i * 8;
    data.setUint32(pos, entries[i].timestampUnits, Endian.little);
    data.setUint32(pos + 4, offset, Endian.little);
    buffer.setRange(offset, offset + entries[i].frameBytes.length, entries[i].frameBytes);
    offset += entries[i].frameBytes.length;
  }
  final sentinelPos = headerSize + entries.length * 8;
  data.setUint32(sentinelPos, 0xffffffff, Endian.little);
  data.setUint32(sentinelPos + 4, offset, Endian.little);
  return buffer;
}

class _FakeCloud115Api implements Cloud115Api {
  _FakeCloud115Api({required this.connection, required this.store});

  @override
  final RemoteMediaConnection connection;
  @override
  final RemoteMediaConnectionStore store;

  final List<(String path, Map<String, String> query)> getCalls = [];
  final List<String> downloadCalls = [];
  late Future<Map<String, dynamic>> Function(String path, Map<String, String> query) onGet;
  late Future<Map<String, dynamic>> Function(String pickCode) onDownload;

  @override
  Future<Map<String, dynamic>> get(String path, Map<String, String> query) {
    getCalls.add((path, query));
    return onGet(path, query);
  }

  @override
  Future<Map<String, dynamic>> download(String pickCode) {
    downloadCalls.add(pickCode);
    return onDownload(pickCode);
  }

  @override
  void dispose() {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;

  setUp(() {
    tempDir = Directory.systemTemp.createTempSync('cove_p3_');
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (_) async => tempDir.path,
    );
  });

  tearDown(() {
    if (tempDir.existsSync()) {
      tempDir.deleteSync(recursive: true);
    }
  });

  group('Phase 3A: Cloud & Network Media Sources', () {
    test('AlistMediaSource propagates custom headers and resolves sibling subtitles/audio/danmaku', () async {
      final getPaths = <String>[];
      final client = MockClient((request) async {
        final decoded = jsonDecode(request.body) as Map<String, dynamic>;
        final apiPath = request.url.path;
        if (apiPath == '/api/fs/list') {
          return http.Response(
            jsonEncode({
              'code': 200,
              'message': 'ok',
              'data': {
                'total': 5,
                'content': [
                  {'name': 'Movie.mkv', 'is_dir': false},
                  {'name': 'Movie.zh-CN.srt', 'is_dir': false},
                  {'name': 'Movie.ja.mka', 'is_dir': false},
                  {'name': 'Movie.xml', 'is_dir': false},
                  {'name': 'Movie 2.srt', 'is_dir': false},
                ],
              },
            }),
            200,
          );
        }
        if (apiPath == '/api/fs/get') {
          final filePath = decoded['path'] as String;
          getPaths.add(filePath);
          return http.Response(
            jsonEncode({
              'code': 200,
              'message': 'ok',
              'data': {
                'name': filePath.split('/').last,
                'is_dir': false,
                'raw_url': 'https://cdn.example.com$filePath',
                if (filePath.endsWith('.mkv'))
                  'header': {
                    'Referer': ['https://alist.example.com/'],
                    'User-Agent': 'CustomAlistUA/2.0',
                  },
              },
            }),
            200,
          );
        }
        return http.Response('not found', 404);
      });

      final source = AlistMediaSource(
        connection: RemoteMediaConnection(
          id: 'alist-1',
          protocol: RemoteMediaProtocol.alist,
          name: 'AList',
          endpoint: 'https://alist.example.com',
          rootPath: '/Movies',
        ),
        client: client,
      );
      addTearDown(source.dispose);

      final playback = await source.resolvePlayback(
        MediaResourceRef(sourceId: source.descriptor.id, resourceId: '/Movies/Movie.mkv'),
      );

      expect(playback.uri.toString(), 'https://cdn.example.com/Movies/Movie.mkv');
      expect(playback.headers['Referer'], 'https://alist.example.com/');
      expect(playback.headers['User-Agent'], 'CustomAlistUA/2.0');
      expect(playback.externalSubtitles.map((s) => s.label), ['zh-CN']);
      expect(playback.externalAudioTracks.map((a) => a.label), ['ja']);
      expect(playback.danmakuUri?.toString(), 'https://cdn.example.com/Movies/Movie.xml');
      expect(getPaths, isNot(contains('/Movies/Movie 2.srt')));
    });

    test('Cloud115MediaSource deduplicates overlapping pages and resolves sibling sidecars', () async {
      final connection = RemoteMediaConnection(
        id: '115-1',
        protocol: RemoteMediaProtocol.cloud115,
        name: '115',
        endpoint: 'https://proapi.115.com',
        rootPath: '/0',
      );
      final fakeApi = _FakeCloud115Api(
        connection: connection,
        store: RemoteMediaConnectionStore(),
      );
      fakeApi.onGet = (path, query) async {
        if (path == '/open/ufile/files') {
          final offset = int.parse(query['offset'] ?? '0');
          if (offset == 0) {
            return {
              'count': 5,
              'data': [
                {'fid': '101', 'pid': '10', 'fn': 'Show.E01.mp4', 'fc': '1', 'pc': 'pc101', 'play_long': 1200},
                {'fid': '102', 'pid': '10', 'fn': 'Show.E01.srt', 'fc': '1', 'pc': 'pc102', 'play_long': 0},
              ],
            };
          }
          // Duplicate fid=101 on next page plus remaining entries
          return {
            'count': 5,
            'data': [
              {'fid': '101', 'pid': '10', 'fn': 'Show.E01.mp4', 'fc': '1', 'pc': 'pc101', 'play_long': 1200},
              {'fid': '103', 'pid': '10', 'fn': 'Show.E01.flac', 'fc': '1', 'pc': 'pc103', 'play_long': 0},
              {'fid': '104', 'pid': '10', 'fn': 'Show.E01.xml', 'fc': '1', 'pc': 'pc104', 'play_long': 0},
              {'fid': '105', 'pid': '10', 'fn': 'Show.E02.mp4', 'fc': '1', 'pc': 'pc105', 'play_long': 1200},
            ],
          };
        }
        return {};
      };
      fakeApi.onDownload = (pickCode) async {
        final fid = switch (pickCode) {
          'pc101' => '101',
          'pc102' => '102',
          'pc103' => '103',
          'pc104' => '104',
          _ => '105',
        };
        return {
          'data': {
            fid: {
              'url': {'url': 'https://cdn115.example.com/$pickCode'},
            },
          },
        };
      };

      final source = Cloud115MediaSource(
        connection: connection,
        store: RemoteMediaConnectionStore(),
        api: fakeApi,
      );
      addTearDown(source.dispose);

      final page = await source.browse(
        MediaBrowseRequest(
          parent: MediaResourceRef(sourceId: source.descriptor.id, resourceId: '10'),
        ),
      );
      expect(page.items.map((item) => item.ref.resourceId).toList(), ['101', '103', '105']);

      final playback = await source.resolvePlayback(
        MediaResourceRef(sourceId: source.descriptor.id, resourceId: '101'),
      );
      expect(playback.uri.toString(), 'https://cdn115.example.com/pc101');
      expect(playback.externalSubtitles.single.uri.toString(), 'https://cdn115.example.com/pc102');
      expect(playback.externalAudioTracks.single.uri.toString(), 'https://cdn115.example.com/pc103');
      expect(playback.danmakuUri?.toString(), 'https://cdn115.example.com/pc104');
    });

    test('HttpDanmakuProvider fetches and parses XML comments', () async {
      final provider = HttpDanmakuProvider(
        Uri.parse('https://cdn.example.com/Show.xml'),
        client: MockClient((request) async {
          expect(request.headers['User-Agent'], contains('CovePlayer'));
          return http.Response.bytes(
            utf8.encode('<i><d p="12.5,1,25,16777215,0,0,0,0">Cloud Danmaku</d></i>'),
            200,
          );
        }),
      );
      final comments = await provider.load();
      expect(comments, hasLength(1));
      expect(comments.single.text, 'Cloud Danmaku');
      expect(comments.single.start, const Duration(milliseconds: 12500));
    });

    test('DirectoryListingCache deduplicates concurrent calls and WebDavMediaSource reuses cached PROPFIND for imageFor', () async {
      var listCalls = 0;
      var clock = DateTime(2026, 1, 1, 12, 0, 0);
      final cache = DirectoryListingCache<String, int>(
        ttl: const Duration(seconds: 30),
        clock: () => clock,
      );
      final completer = Completer<List<int>>();
      final first = cache.getOrLoad('/dir', () {
        listCalls++;
        return completer.future;
      });
      final second = cache.getOrLoad('/dir', () async {
        listCalls++;
        return [999];
      });
      completer.complete([1, 2, 3]);
      expect(await Future.wait([first, second]), [
        [1, 2, 3],
        [1, 2, 3],
      ]);
      expect(listCalls, 1);

      clock = clock.add(const Duration(seconds: 31));
      expect(await cache.getOrLoad('/dir', () async {
        listCalls++;
        return [4];
      }), [4]);
      expect(listCalls, 2);

      var propfindCount = 0;
      final client = MockClient((request) async {
        if (request.method == 'PROPFIND') {
          propfindCount++;
          return http.Response(
            '''<?xml version="1.0"?><d:multistatus xmlns:d="DAV:">
<d:response><d:href>/media/</d:href><d:propstat><d:prop>
<d:displayname>media</d:displayname><d:resourcetype><d:collection/></d:resourcetype>
</d:prop></d:propstat></d:response>
<d:response><d:href>/media/Film.mkv</d:href><d:propstat><d:prop>
<d:displayname>Film.mkv</d:displayname><d:resourcetype/><d:getcontentlength>10</d:getcontentlength>
</d:prop></d:propstat></d:response>
<d:response><d:href>/media/poster.jpg</d:href><d:propstat><d:prop>
<d:displayname>poster.jpg</d:displayname><d:resourcetype/><d:getcontentlength>5</d:getcontentlength>
</d:prop></d:propstat></d:response>
</d:multistatus>''',
            207,
          );
        }
        return http.Response('ok', 200);
      });
      final proxy = WebDavRangeProxy(
        stat: (_) async => const WebDavProxyFile(name: 'x', size: 1, isDirectory: false),
        openRead: (_, {start, endExclusive}) async => const Stream<List<int>>.empty(),
      );
      final webdav = WebDavMediaSource(
        connection: RemoteMediaConnection(
          id: 'wd-1',
          protocol: RemoteMediaProtocol.webDav,
          name: 'WD',
          endpoint: 'https://dav.example.com/media',
        ),
        transport: HttpWebDavTransport(
          root: Uri.parse('https://dav.example.com/media/'),
          username: '',
          password: '',
          client: client,
        ),
        proxy: proxy,
        subtitleTextCache: LocalSubtitleTextCache(cacheDirectory: () async => tempDir),
      );
      addTearDown(() async {
        webdav.dispose();
        await proxy.dispose();
      });

      final page = await webdav.browse(const MediaBrowseRequest());
      final poster = await webdav.imageFor(page.items.single.ref, kind: MediaImageKind.primary);
      expect(poster?.uri.toString(), 'https://dav.example.com/media/poster.jpg');
      expect(propfindCount, 1);
    });
  });

  group('Phase 3B: Jellyfin Trickplay nested format & Emby .bif previews', () {
    test('TrickplayInfo.fromJson parses flat and nested mediaSourceId maps', () {
      final flat = TrickplayInfo.fromJson({
        '320': {'Height': 180, 'TileWidth': 10, 'TileHeight': 10, 'Interval': 10000},
      });
      expect(flat?.width, 320);

      final nested = TrickplayInfo.fromJson({
        'source-b': {
          '640': {'Height': 360, 'TileWidth': 5, 'TileHeight': 5, 'Interval': 5000},
        },
        'source-a': {
          '320': {'Height': 180, 'TileWidth': 10, 'TileHeight': 10, 'Interval': 10000},
        },
      }, mediaSourceId: 'source-a');
      expect(nested?.width, 320);
      expect(nested?.tileWidth, 10);
    });

    test('EmbyBifIndex & EmbyBifThumbnailLoader parse .bif, preserve subpath, and negative cache misses', () async {
      final bifBytes = _buildTestBif([
        (timestampUnits: 0, frameBytes: [0xFF, 0xD8, 0x01]),
        (timestampUnits: 1, frameBytes: [0xFF, 0xD8, 0x02]),
        (timestampUnits: 2, frameBytes: [0xFF, 0xD8, 0x03]),
      ]);
      final index = EmbyBifIndex.parse(bifBytes);
      expect(index, isNotNull);
      expect(index!.frameCount, 3);
      expect(index.frameAt(const Duration(seconds: 15)), [0xFF, 0xD8, 0x02]);

      final requests = <Uri>[];
      final loader = EmbyBifThumbnailLoader(
        client: MockClient((request) async {
          requests.add(request.url);
          if (request.url.path == '/emby/Videos/item-1/index.bif') {
            return http.Response('missing', 404);
          }
          if (request.url.path == '/emby/Items/item-1/ThumbnailSet') {
            return http.Response(jsonEncode({'BifUrl': '/Videos/item-1/custom.bif'}), 200);
          }
          if (request.url.path == '/emby/Videos/item-1/custom.bif') {
            return http.Response.bytes(bifBytes, 200);
          }
          return http.Response('missing', 404);
        }),
      );
      addTearDown(loader.dispose);

      const embyServer = Server(
        id: 'emby-1',
        kind: ServerKind.emby,
        url: 'https://emby.example.com/emby/',
        token: 'tok',
        userId: 'u1',
        userName: 'U',
        deviceId: 'd1',
      );
      final target1 = PlaybackTarget(
        itemId: 'item-1',
        mediaSourceId: 'ms-1',
        playSessionId: 'ps-1',
        playMethod: 'DirectPlay',
        source: Uri.parse('https://emby.example.com/emby/Videos/item-1/stream'),
        externalSubtitles: const [],
        resumePosition: Duration.zero,
      );

      final frame = await loader.load(
        server: embyServer,
        target: target1,
        position: const Duration(seconds: 21),
      );
      expect(frame, [0xFF, 0xD8, 0x03]);
      expect(requests.last.path, '/emby/Videos/item-1/custom.bif');

      final missingTarget = target1.copyWith(itemId: 'item-missing');
      final beforeCount = requests.length;
      expect(
        await loader.load(server: embyServer, target: missingTarget, position: Duration.zero),
        isNull,
      );
      final afterFirstMiss = requests.length;
      expect(afterFirstMiss, greaterThan(beforeCount));
      // Second lookup hits negative cache without extra network requests.
      expect(
        await loader.load(server: embyServer, target: missingTarget, position: Duration.zero),
        isNull,
      );
      expect(requests.length, afterFirstMiss);
    });

    test('MediaServerRepository.playbackMetadata queries Chapters,Trickplay for Jellyfin', () async {
      Uri? itemsUri;
      final repo = MediaServerRepository(
        sessionCache: ServerSessionCache(),
        client: MockClient((request) async {
          if (request.url.path == '/Items') {
            itemsUri = request.url;
            return http.Response(
              jsonEncode({
                'Items': [
                  {
                    'Id': 'item-jf',
                    'Chapters': [
                      {'Name': 'Intro', 'StartPositionTicks': 10000000},
                    ],
                    'Trickplay': {
                      'ms-1': {
                        '320': {'Height': 180, 'TileWidth': 10, 'TileHeight': 10, 'Interval': 10000},
                      },
                    },
                  },
                ],
              }),
              200,
            );
          }
          if (request.url.path.startsWith('/MediaSegments')) {
            return http.Response('[]', 200);
          }
          return http.Response('not found', 404);
        }),
      );
      addTearDown(repo.dispose);

      const jellyfin = Server(
        id: 'jf-1',
        kind: ServerKind.jellyfin,
        url: 'https://jf.example.com',
        token: 'tok',
        userId: 'u1',
        userName: 'U',
        deviceId: 'd1',
      );
      final meta = await repo.playbackMetadata(jellyfin, 'item-jf');
      expect(itemsUri?.queryParameters['Fields'], 'Chapters,Trickplay');
      expect(meta.chapters, hasLength(1));
      final trickplay = TrickplayInfo.fromJson(meta.trickplayJson, mediaSourceId: 'ms-1');
      expect(trickplay?.width, 320);
    });
  });

  group('Phase 3C: Desktop Multi-Server Search, Mobile All, & Trakt', () {
    test('CupertinoSearchPage includes Episode under All media type', () {
      final source = File('lib/features/home/cupertino_search_page.dart').readAsStringSync();
      expect(source, contains("CoveCupertinoSearchMediaType.all => 'Movie,Series,Episode'"));
    });

    testWidgets('SearchPage multi-server toggle searches all servers and merges results', (tester) async {
      const serverA = Server(
        id: 'srv-a',
        kind: ServerKind.emby,
        url: 'https://a.example.com',
        token: 'ta',
        userId: 'ua',
        userName: 'A',
        deviceId: 'da',
        serverName: 'Server A',
      );
      const serverB = Server(
        id: 'srv-b',
        kind: ServerKind.jellyfin,
        url: 'https://b.example.com',
        token: 'tb',
        userId: 'ub',
        userName: 'B',
        deviceId: 'db',
        serverName: 'Server B',
      );
      final queriedHosts = <String>[];
      final repo = MediaServerRepository(
        sessionCache: ServerSessionCache(),
        client: MockClient((request) async {
          queriedHosts.add(request.url.host);
          if (request.url.host == 'a.example.com') {
            return http.Response(
              jsonEncode({
                'Items': [
                  {'Id': 'a-1', 'Name': 'Matrix A', 'Type': 'Movie', 'IsFolder': false},
                ],
              }),
              200,
            );
          }
          if (request.url.host == 'b.example.com') {
            return http.Response(
              jsonEncode({
                'Items': [
                  {'Id': 'b-1', 'Name': 'Matrix B', 'Type': 'Movie', 'IsFolder': false},
                ],
              }),
              200,
            );
          }
          return http.Response('err', 500);
        }),
      );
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
              supportedLocales: const [Locale('zh', 'CN')],
              home: Material(
                type: MaterialType.transparency,
                child: SearchPage(
                  server: serverA,
                  servers: const [serverA, serverB],
                  initialQuery: 'Matrix',
                  repository: repo,
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Matrix A'), findsOneWidget);
      expect(find.text('Matrix B'), findsNothing);

      expect(find.byKey(const ValueKey('desktop-search-scope-current')), findsOneWidget);
      await tester.tap(find.textContaining('全部服务器'));
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('desktop-search-scope-all')), findsOneWidget);
      expect(find.text('Matrix A'), findsOneWidget);
      expect(find.text('Matrix B'), findsOneWidget);
      expect(queriedHosts, containsAll(['a.example.com', 'b.example.com']));
    });

    test('TraktPlaybackReporter supports imdbId/tvdbId fallback and awaits /scrobble/stop on exit', () async {
      FlutterSecureStorage.setMockInitialValues({
        'trakt_account': jsonEncode({
          'access_token': 'tok-1',
          'refresh_token': 'ref-1',
          'expires_at': DateTime.now().add(const Duration(hours: 2)).toIso8601String(),
        }),
        'trakt_playback_sync_enabled': 'true',
      });

      final requests = <({String path, Map<String, dynamic> body})>[];
      final trakt = TraktService(
        const CoveAppConfig(traktClientId: 'cid', traktClientSecret: 'csec'),
        client: MockClient((request) async {
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          requests.add((path: request.url.path, body: body));
          final action = request.url.pathSegments.last;
          return http.Response(jsonEncode({'action': action}), 201);
        }),
      );
      await trakt.load();

      final reporter = TraktPlaybackReporter(
        trakt: trakt,
        resolveShowIds: (_) async => (tmdbId: null, imdbId: 'tt9999999', tvdbId: 54321),
      );

      const episode = MediaItem(
        id: 'ep-1',
        name: 'Pilot',
        type: 'Episode',
        isFolder: false,
        seriesId: 'series-1',
        parentIndexNumber: 1,
        indexNumber: 2,
      );

      reporter.update(
        item: episode,
        playing: true,
        buffering: false,
        position: const Duration(minutes: 5),
        duration: const Duration(minutes: 25),
      );
      await reporter.flushStop(
        item: episode,
        position: const Duration(minutes: 20),
        duration: const Duration(minutes: 25),
      );

      expect(requests, hasLength(2));
      expect(requests.first.path, '/scrobble/start');
      expect(requests.first.body['show']['ids'], {'imdb': 'tt9999999', 'tvdb': 54321});
      expect(requests.first.body['episode'], {'season': 1, 'number': 2});
      expect(requests.last.path, '/scrobble/stop');
      expect(requests.last.body['progress'], closeTo(80.0, 0.1));
    });
  });
}
