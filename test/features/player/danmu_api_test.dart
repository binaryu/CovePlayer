import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:cove_player/features/player/danmaku/danmu_api.dart';
import 'package:cove_player/features/player/danmaku/danmaku_models.dart';
import 'package:cove_player/features/library/media_item.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  group('DanmuApiEndpoint', () {
    test('normalizes a self-hosted token path', () {
      final endpoint = DanmuApiEndpoint.tryParse(
        name: '家庭服务',
        baseUrl: 'https://danmu.example/87654321/',
      );

      expect(endpoint, isNotNull);
      expect(endpoint!.baseUrl, 'https://danmu.example/87654321');
    });

    test('accepts URLs copied as full LogVar or FongMi API paths', () {
      final logVar = DanmuApiEndpoint.tryParse(
        name: '',
        baseUrl: 'https://danmu.example/87654321/api/v2/match',
      );
      final fongmi = DanmuApiEndpoint.tryParse(
        name: '',
        baseUrl: 'https://danmu.example/api/v2/fongmi/danmaku',
      );

      expect(logVar?.baseUrl, 'https://danmu.example/87654321');
      expect(logVar?.protocol, DanmuApiProtocol.logVarV2);
      expect(fongmi?.protocol, DanmuApiProtocol.fongmi);
    });

    test('normalizes a full comment URL and preserves an auth query token', () {
      final endpoint = DanmuApiEndpoint.tryParse(
        name: '',
        baseUrl:
            'https://danmu.example/87654321/api/v2/comment/12345?token=secret',
      );

      expect(endpoint?.baseUrl, 'https://danmu.example/87654321?token=secret');
      expect(endpoint?.protocol, DanmuApiProtocol.logVarV2);
    });

    test(
      'rejects credentials, dynamic query strings, and non-http schemes',
      () {
        expect(
          DanmuApiEndpoint.tryParse(
            name: '',
            baseUrl: 'https://user:pass@danmu.example',
          ),
          isNull,
        );
        expect(
          DanmuApiEndpoint.tryParse(
            name: '',
            baseUrl: 'https://danmu.example/?name=demo&episode=S01E01',
          ),
          isNull,
        );
        expect(
          DanmuApiEndpoint.tryParse(name: '', baseUrl: 'ftp://danmu.example'),
          isNull,
        );
      },
    );
  });

  test('loads XML comments after a danmu_api match', () async {
    final requests = <http.Request>[];
    final client = MockClient((request) async {
      requests.add(request);
      if (request.url.path == '/87654321/api/v2/match') {
        expect(request.method, 'POST');
        expect(request.url.queryParameters, {'token': 'secret'});
        expect(jsonDecode(request.body), {
          'fileName': '示例动画 S01E02',
          'fileHash': '',
          'fileSize': 0,
          'videoDuration': 0,
        });
        return _jsonResponse({
          'success': true,
          'isMatched': true,
          'matches': [
            {'episodeId': 12345},
          ],
        });
      }
      if (request.url.path == '/87654321/api/v2/comment/12345') {
        expect(request.url.queryParameters, {
          'token': 'secret',
          'withRelated': 'true',
          'format': 'danmux',
        });
        return _jsonResponse({
          'comments': [
            {'p': '1,1,16777215,0', 'm': '弹幕'},
          ],
        });
      }
      return http.Response('not found', 404);
    });
    final endpoint = DanmuApiEndpoint.tryParse(
      name: '家庭服务',
      baseUrl: 'https://danmu.example/87654321?token=secret',
    )!;

    final comments = await DanmuApiClient(client: client).loadComments(
      endpoint: endpoint,
      request: const DanmuApiRequest(title: '示例动画', season: 1, episode: 2),
    );

    expect(requests, hasLength(3));
    expect(comments.single.text, '弹幕');
  });

  test('official dandanplay requests use signed application headers', () async {
    final client = MockClient((request) async {
      expect(request.headers['x-appid'], 'app-id');
      final timestamp = request.headers['x-timestamp']!;
      final expected = base64Encode(
        sha256
            .convert(
              utf8.encode('app-id$timestamp${request.url.path}app-secret'),
            )
            .bytes,
      );
      expect(request.headers['x-signature'], expected);
      expect(request.headers['user-agent'], 'CovePlayer/0.1');

      if (request.url.path.endsWith('/match')) {
        return _jsonResponse({
          'success': true,
          'matches': [
            {'episodeId': 12345, 'animeTitle': '示例动画'},
          ],
        });
      }
      return _jsonResponse({
        'success': true,
        'comments': [
          {'p': '1,1,16777215,0', 'm': '官方弹幕'},
        ],
      });
    });
    final endpoint = DanmuApiEndpoint.tryParse(
      name: '弹弹Play',
      baseUrl: 'https://api.dandanplay.net',
      appId: 'app-id',
      appSecret: 'app-secret',
    )!;

    final comments = await DanmuApiClient(client: client).loadComments(
      endpoint: endpoint,
      request: const DanmuApiRequest(title: '示例动画', episode: 1),
    );

    expect(endpoint.protocol, DanmuApiProtocol.dandanPlay);
    expect(comments.single.text, '官方弹幕');
  });

  test(
    'danmu_api requests never receive media server credentials or URLs',
    () async {
      final requests = <http.Request>[];
      final client = MockClient((request) async {
        requests.add(request);
        expect(request.url.host, 'danmu.example');
        expect(request.url.queryParameters['token'], 'danmu-secret');
        expect(
          request.headers.keys.map((name) => name.toLowerCase()),
          isNot(contains('authorization')),
        );
        expect(
          request.headers.keys.map((name) => name.toLowerCase()),
          everyElement(isNot(startsWith('x-emby-'))),
        );
        final wire = '${request.url}\n${request.body}';
        expect(wire, isNot(contains('media.example')));
        expect(wire, isNot(contains('server-secret')));

        if (request.url.path.endsWith('/match')) {
          expect(jsonDecode(request.body), {
            'fileName': 'Demo.S01E01.mkv',
            'fileHash': '',
            'fileSize': 0,
            'videoDuration': 60,
          });
          return _jsonResponse({
            'matches': [
              {'episodeId': 12345},
            ],
          });
        }
        if (request.url.path.endsWith('/search/episodes')) {
          return _jsonResponse({'animes': []});
        }
        return _jsonResponse({
          'comments': [
            {'p': '1,1,16777215,0', 'm': 'isolated'},
          ],
        });
      });
      final endpoint = DanmuApiEndpoint.tryParse(
        name: '家庭服务',
        baseUrl: 'https://danmu.example/87654321?token=danmu-secret',
      )!;
      final mediaRequest = DanmuApiRequest.fromMediaItem(
        const MediaItem(
          id: 'episode-1',
          name: 'Episode 1',
          type: 'Episode',
          isFolder: false,
          seriesName: 'Demo',
          parentIndexNumber: 1,
          indexNumber: 1,
          runtimeTicks: 600000000,
          path:
              'https://media.example/Videos/episode-1/Demo.S01E01.mkv?api_key=server-secret',
        ),
      );

      final comments = await DanmuApiClient(
        client: client,
      ).loadComments(endpoint: endpoint, request: mediaRequest);

      expect(requests, hasLength(4));
      expect(comments.single.text, 'isolated');
    },
  );

  test('uses Emby ticks and the server file name for matching metadata', () {
    final request = DanmuApiRequest.fromMediaItem(
      const MediaItem(
        id: 'episode-1',
        name: '第 1 集',
        type: 'Episode',
        isFolder: false,
        seriesName: 'Demo',
        parentIndexNumber: 1,
        indexNumber: 1,
        runtimeTicks: 600000000,
        path: r'D:\Media\Demo.S01E01.mkv',
      ),
    );

    expect(request.fileName, 'Demo.S01E01.mkv');
    expect(request.durationSeconds, 60);
  });

  test(
    'falls back to title and episode search when file matching misses',
    () async {
      final requests = <http.Request>[];
      final client = MockClient((request) async {
        requests.add(request);
        if (request.url.path == '/api/v2/match') {
          return _jsonResponse({
            'success': true,
            'isMatched': false,
            'matches': [],
          });
        }
        if (request.url.path == '/api/v2/search/episodes') {
          expect(request.url.queryParameters, {
            'anime': '示例动画',
            'episode': '2',
          });
          return _jsonResponse({
            'success': true,
            'animes': [
              {
                'animeTitle': '示例动画',
                'episodes': [
                  {'episodeId': 12345, 'episodeTitle': '第 2 集'},
                ],
              },
            ],
          });
        }
        if (request.url.path == '/api/v2/comment/12345') {
          return _jsonResponse({
            'comments': [
              {'p': '2.5,5,65280,0', 'm': '顶部弹幕'},
            ],
          });
        }
        return http.Response('not found', 404);
      });
      final endpoint = DanmuApiEndpoint.tryParse(
        name: '家庭服务',
        baseUrl: 'https://danmu.example',
      )!;

      final comments = await DanmuApiClient(client: client).loadComments(
        endpoint: endpoint,
        request: const DanmuApiRequest(title: '示例动画', season: 1, episode: 2),
      );

      expect(requests, hasLength(3));
      expect(comments.single.text, '顶部弹幕');
      expect(comments.single.type, DanmakuItemType.top);
    },
  );

  test(
    'loads XML comments through the FongMi title and episode contract',
    () async {
      final requests = <http.Request>[];
      final client = MockClient((request) async {
        requests.add(request);
        if (request.url.path == '/api/v2/fongmi/danmaku') {
          expect(request.url.queryParameters, {
            'api_key': 'secret',
            'name': 'Demo Series',
            'episode': 'S01E02',
          });
          return _jsonResponse([
            {'name': 'episode', 'url': '/api/v2/comment/12345?format=xml'},
          ]);
        }
        if (request.url.path == '/api/v2/comment/12345') {
          expect(request.url.queryParameters, {
            'api_key': 'secret',
            'format': 'xml',
          });
          return http.Response.bytes(
            utf8.encode('<i><d p="1,1,25,16777215,0,0,0,0">FongMi</d></i>'),
            200,
            headers: const {'content-type': 'application/xml'},
          );
        }
        return http.Response('not found', 404);
      });

      final endpoint = DanmuApiEndpoint.tryParse(
        name: 'FongMi',
        baseUrl: 'https://danmu.example/api/v2/fongmi/danmaku?api_key=secret',
      )!;
      final comments = await DanmuApiClient(client: client).loadComments(
        endpoint: endpoint,
        request: const DanmuApiRequest(
          title: 'Demo Series',
          season: 1,
          episode: 2,
        ),
      );

      expect(requests, hasLength(2));
      expect(comments.single.text, 'FongMi');
    },
  );

  test('reports an unmatched title without requesting comments', () async {
    var calls = 0;
    final client = MockClient((request) async {
      calls += 1;
      return _jsonResponse({
        'success': true,
        'isMatched': false,
        'matches': [],
      });
    });
    final endpoint = DanmuApiEndpoint.tryParse(
      name: '',
      baseUrl: 'http://192.168.1.2:9321',
    )!;

    await expectLater(
      DanmuApiClient(client: client).loadComments(
        endpoint: endpoint,
        request: const DanmuApiRequest(title: '无匹配媒体'),
      ),
      throwsA(isA<DanmuApiException>()),
    );
    expect(calls, 2);
  });

  test('accepts standard match responses without a success field', () async {
    final client = MockClient((request) async {
      if (request.url.path.endsWith('/match')) {
        return _jsonResponse({
          'isMatched': true,
          'matches': [
            {'episodeId': 12345, 'episodeTitle': 'Episode 1'},
          ],
        });
      }
      if (request.url.path.endsWith('/comment/12345')) {
        return _jsonResponse({
          'comments': [
            {'p': '1,1,16777215,0', 'm': 'standard'},
          ],
        });
      }
      return _jsonResponse({'animes': []});
    });
    final endpoint = DanmuApiEndpoint.tryParse(
      name: '',
      baseUrl: 'https://danmu.example',
    )!;

    final comments = await DanmuApiClient(client: client).loadComments(
      endpoint: endpoint,
      request: const DanmuApiRequest(title: 'Demo', episode: 1),
    );

    expect(comments.single.text, 'standard');
  });

  test('surfaces transport failures as a danmaku API error', () async {
    final client = MockClient(
      (_) async => throw http.ClientException('connection failed'),
    );
    final endpoint = DanmuApiEndpoint.tryParse(
      name: '',
      baseUrl: 'http://192.168.1.2:9321/87654321',
    )!;

    await expectLater(
      DanmuApiClient(client: client).loadComments(
        endpoint: endpoint,
        request: const DanmuApiRequest(title: '示例动画', season: 1, episode: 2),
      ),
      throwsA(
        isA<DanmuApiException>().having(
          (error) => error.message,
          'message',
          contains('无法连接'),
        ),
      ),
    );
  });

  test(
    'accepts a reachable API probe even when its synthetic result is HTML',
    () async {
      final client = MockClient(
        (_) async =>
            http.Response('<!doctype html><title>danmu_api</title>', 200),
      );
      final endpoint = DanmuApiEndpoint.tryParse(
        name: '',
        baseUrl: 'https://danmu.example/87654321',
      )!;

      await DanmuApiClient(client: client).test(endpoint);
    },
  );

  test('rejects malformed XML with a user-readable API error', () async {
    final client = MockClient((request) async {
      if (request.url.path.endsWith('/match')) {
        return _jsonResponse({
          'success': true,
          'isMatched': true,
          'matches': [
            {'episodeId': 12345},
          ],
        });
      }
      if (request.url.path.endsWith('/search/episodes')) {
        return _jsonResponse({'success': true, 'animes': []});
      }
      return http.Response.bytes(const [0xFF], 200);
    });
    final endpoint = DanmuApiEndpoint.tryParse(
      name: '',
      baseUrl: 'https://danmu.example',
    )!;

    await expectLater(
      DanmuApiClient(client: client).loadComments(
        endpoint: endpoint,
        request: const DanmuApiRequest(title: '示例动画', season: 1, episode: 2),
      ),
      throwsA(
        isA<DanmuApiException>().having(
          (error) => error.message,
          'message',
          contains('有效的弹幕响应'),
        ),
      ),
    );
  });

  test('Android permits user-configured HTTP danmaku endpoints', () {
    final manifest = File(
      'android/app/src/main/AndroidManifest.xml',
    ).readAsStringSync();

    expect(manifest, contains('android:usesCleartextTraffic="true"'));
  });
}

http.Response _jsonResponse(Object body) => http.Response(
  jsonEncode(body),
  200,
  headers: const {'content-type': 'application/json'},
);
