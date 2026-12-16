import 'dart:async';
import 'dart:convert';

import 'package:cove_player/features/library/media_item.dart';
import 'package:cove_player/features/library/media_server_repository.dart';
import 'package:cove_player/features/player/player_setting_models.dart';
import 'package:cove_player/features/servers/server.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

const _emby = Server(
  id: 'emby-1',
  kind: ServerKind.emby,
  url: 'https://emby.example.com',
  token: 'token',
  userId: 'user-1',
  userName: 'Alice',
  deviceId: 'device-1',
);

const _jellyfin = Server(
  id: 'jellyfin-1',
  kind: ServerKind.jellyfin,
  url: 'https://jellyfin.example.com',
  token: 'token',
  userId: 'user-1',
  userName: 'Alice',
  deviceId: 'device-1',
);

void main() {
  test('富详情保留人物、工作室和可选元数据', () {
    final detail = MediaDetail.fromJson(_movie(), const []);

    expect(detail.originalTitle, 'Original title');
    expect(detail.tagline, 'A story worth remembering');
    expect(detail.officialRating, 'PG-13');
    expect(detail.criticRating, 91);
    expect(detail.studios, ['Cove Studios']);
    expect(detail.productionLocations, ['China', 'Japan']);
    expect(detail.people.map((person) => person.name), [
      'A Director',
      'An Actor',
    ]);
    expect(detail.people.last.displayName, 'An Actor · Lead');
  });

  test('剧集详情优先定位最近播放的未完成剧集', () {
    final detail = MediaDetail(
      id: 'series-1',
      name: 'Example series',
      type: 'Series',
      isFolder: true,
      children: [
        MediaItem(
          id: 'episode-1',
          name: 'Episode 1',
          type: 'Episode',
          isFolder: false,
          seasonId: 'season-1',
          runtimeTicks: 10000000000,
          resumeTicks: 1000000000,
          lastPlayedAt: DateTime.utc(2026, 8, 1),
        ),
        MediaItem(
          id: 'episode-2',
          name: 'Episode 2',
          type: 'Episode',
          isFolder: false,
          seasonId: 'season-2',
          runtimeTicks: 10000000000,
          resumeTicks: 2000000000,
          lastPlayedAt: DateTime.utc(2026, 8, 2),
        ),
        MediaItem(
          id: 'episode-3',
          name: 'Episode 3',
          type: 'Episode',
          isFolder: false,
          seasonId: 'season-3',
          lastPlayedAt: DateTime.utc(2026, 8, 3),
        ),
      ],
    );

    expect(detail.lastWatchedEpisode?.id, 'episode-2');
  });

  test('详情通过共同 Items 查询获得富字段', () async {
    final client = _RouteClient((request) {
      if (request.url.path == '/Users/user-1') {
        return _jsonResponse({
          'Policy': {'EnableContentDownloading': true},
        });
      }
      if (request.url.path == '/Items') {
        expect(request.url.queryParameters['UserId'], _emby.userId);
        expect(request.url.queryParameters['Ids'], 'movie-1');
        expect(request.url.queryParameters['EnableUserData'], 'true');
        expect(request.url.queryParameters['EnableImages'], 'true');
        expect(
          request.url.queryParameters['Fields'],
          allOf(
            contains('People'),
            contains('Taglines'),
            isNot(contains('Chapters')),
          ),
        );
        return _jsonResponse({
          'Items': [_movie()],
          'TotalRecordCount': 1,
        });
      }
      expect(request.url.path, '/Items/movie-1/PlaybackInfo');
      return _jsonResponse({'MediaSources': []});
    });
    final repository = MediaServerRepository(client: client);
    addTearDown(repository.dispose);

    final detail = await repository.detail(_emby, 'movie-1');

    expect(detail.people.first.type, 'Director');
    expect(detail.studios, ['Cove Studios']);
    expect(client.requests.map((request) => request.url.path), [
      '/Items',
      '/Users/user-1',
      '/Items/movie-1/PlaybackInfo',
    ]);
  });

  test('同一详情的并发请求复用同一网络加载', () async {
    final response = Completer<http.Response>();
    final client = _DeferredRouteClient((request) {
      if (request.url.path == '/Items') return response.future;
      if (request.url.path == '/Users/user-1') {
        return Future.value(
          _jsonResponse({
            'Policy': {'EnableContentDownloading': true},
          }),
        );
      }
      return Future.value(_jsonResponse({'MediaSources': []}));
    });
    final repository = MediaServerRepository(client: client);
    addTearDown(repository.dispose);

    final first = repository.detail(_emby, 'movie-1');
    final second = repository.detail(_emby, 'movie-1');

    expect(identical(first, second), isTrue);
    await Future<void>.delayed(Duration.zero);
    expect(client.requests.map((request) => request.url.path), ['/Items']);

    response.complete(
      _jsonResponse({
        'Items': [_movie()],
      }),
    );
    final details = await Future.wait([first, second]);
    expect(details.first.name, 'Example movie');
    expect(client.requests.map((request) => request.url.path), [
      '/Items',
      '/Users/user-1',
      '/Items/movie-1/PlaybackInfo',
    ]);
  });

  test('详情请求按版本偏好隔离，失败后可重新加载', () async {
    var itemRequests = 0;
    final client = _RouteClient((request) {
      if (request.url.path == '/Items') {
        itemRequests++;
        if (itemRequests == 1) return http.Response('unavailable', 503);
        return _jsonResponse({
          'Items': [_movie()],
        });
      }
      return _jsonResponse({'MediaSources': []});
    });
    final repository = MediaServerRepository(client: client);
    addTearDown(repository.dispose);

    await expectLater(
      repository.detail(_emby, 'movie-1'),
      throwsA(isA<Object>()),
    );
    final automatic = repository.detail(_emby, 'movie-1');
    final qualityFirst = repository.detail(
      _emby,
      'movie-1',
      versionPreference: PlaybackVersionPreference.highestQuality,
    );

    expect(identical(automatic, qualityFirst), isFalse);
    await Future.wait([automatic, qualityFirst]);
    expect(itemRequests, 3);
  });

  test('旧 Emby 只在共同详情路由不支持时回退', () async {
    final client = _RouteClient((request) {
      return switch (request.url.path) {
        '/Items' => http.Response('not found', 404),
        '/Users/user-1/Items/movie-1' => _jsonResponse(_movie()),
        '/Users/user-1' => _jsonResponse({
          'Policy': {'EnableContentDownloading': true},
        }),
        '/Items/movie-1/PlaybackInfo' => _jsonResponse({'MediaSources': []}),
        _ => throw StateError('unexpected request: ${request.url}'),
      };
    });
    final repository = MediaServerRepository(client: client);
    addTearDown(repository.dispose);

    final detail = await repository.detail(_emby, 'movie-1');

    expect(detail.name, 'Example movie');
    expect(client.requests.map((request) => request.url.path), [
      '/Items',
      '/Users/user-1/Items/movie-1',
      '/Users/user-1',
      '/Items/movie-1/PlaybackInfo',
    ]);
  });

  test('媒体版本预取失败时仍展示已加载的详情', () async {
    final client = _RouteClient((request) {
      return switch (request.url.path) {
        '/Items' => _jsonResponse({
          'Items': [_movie()],
        }),
        '/Users/user-1' => _jsonResponse({
          'Policy': {'EnableContentDownloading': true},
        }),
        '/Items/movie-1/PlaybackInfo' => http.Response('not supported', 405),
        '/emby/Items/movie-1/PlaybackInfo' => http.Response(
          'not supported',
          405,
        ),
        _ => throw StateError('unexpected request: ${request.url}'),
      };
    });
    final repository = MediaServerRepository(client: client);
    addTearDown(repository.dispose);

    final detail = await repository.detail(_emby, 'movie-1');

    expect(detail.name, 'Example movie');
    expect(client.requests.map((request) => request.url.path), [
      '/Items',
      '/Users/user-1',
      '/Items/movie-1/PlaybackInfo',
      '/emby/Items/movie-1/PlaybackInfo',
    ]);
  });

  test('相关推荐失败时不影响详情能力', () async {
    final client = _RouteClient((request) {
      expect(request.url.path, '/Items/movie-1/Similar');
      return http.Response('unavailable', 404);
    });
    final repository = MediaServerRepository(client: client);
    addTearDown(repository.dispose);

    final items = await repository.similarItems(_emby, 'movie-1');

    expect(items, isEmpty);
  });

  test('详情面包屑使用服务端祖先项，失败时由调用方安全隐藏', () async {
    final client = _RouteClient((request) {
      expect(request.url.path, '/Items/movie-1/Ancestors');
      expect(request.url.queryParameters['UserId'], _emby.userId);
      return _jsonResponse([
        {
          'Id': 'library-1',
          'Name': 'Movies',
          'Type': 'CollectionFolder',
          'IsFolder': true,
        },
      ]);
    });
    final repository = MediaServerRepository(client: client);
    addTearDown(repository.dispose);

    final ancestors = await repository.ancestors(_emby, 'movie-1');

    expect(ancestors.single.id, 'library-1');
    expect(ancestors.single.name, 'Movies');
  });

  test('本地预告与花絮只保留服务器可播放项目', () async {
    final client = _RouteClient((request) {
      final collection = request.url.path.endsWith('LocalTrailers')
          ? 'LocalTrailers'
          : 'SpecialFeatures';
      return _jsonResponse([
        {
          'Id': '$collection-1',
          'Name': collection,
          'Type': 'Video',
          'IsFolder': false,
        },
        {
          'Id': '$collection-folder',
          'Name': 'Folder',
          'Type': 'Folder',
          'IsFolder': true,
        },
      ]);
    });
    final repository = MediaServerRepository(client: client);
    addTearDown(repository.dispose);

    final extras = await repository.localExtras(_emby, 'movie-1');

    expect(extras.map((item) => item.id), [
      'LocalTrailers-1',
      'SpecialFeatures-1',
    ]);
  });

  test('Jellyfin 使用媒体段和章节的正确查询路径', () async {
    final client = _RouteClient((request) {
      return switch (request.url.path) {
        '/MediaSegments/movie-1' => _jsonResponse({
          'Items': [
            {'Type': 'Intro', 'StartTicks': 0, 'EndTicks': 600000000},
          ],
        }),
        '/Items' => _jsonResponse({
          'Items': [
            {
              'Id': 'movie-1',
              'Chapters': [
                {'Name': 'Opening', 'StartPositionTicks': 1200000000},
              ],
            },
          ],
        }),
        _ => throw StateError('unexpected request: ${request.url}'),
      };
    });
    final repository = MediaServerRepository(client: client);
    addTearDown(repository.dispose);

    final segments = await repository.mediaSegments(_jellyfin, 'movie-1');
    final chapters = await repository.chapters(_jellyfin, 'movie-1');

    expect(segments.single.type, 'Intro');
    expect(segments.single.end, const Duration(minutes: 1));
    expect(chapters.single.name, 'Opening');
    expect(chapters.single.position, const Duration(minutes: 2));
    expect(client.requests[1].url.queryParameters, {
      'UserId': _jellyfin.userId,
      'Ids': 'movie-1',
      'Fields': 'Chapters',
      'Limit': '1',
    });
  });
}

Map<String, dynamic> _movie() => {
  'Id': 'movie-1',
  'Name': 'Example movie',
  'OriginalTitle': 'Original title',
  'Type': 'Movie',
  'IsFolder': false,
  'Taglines': ['A story worth remembering'],
  'OfficialRating': 'PG-13',
  'CriticRating': 91,
  'ProductionLocations': ['China', 'Japan'],
  'Studios': [
    {'Name': 'Cove Studios', 'Id': 'studio-1'},
  ],
  'People': [
    {'Name': 'A Director', 'Type': 'Director'},
    {'Name': 'An Actor', 'Type': 'Actor', 'Role': 'Lead'},
  ],
};

http.Response _jsonResponse(Object value) => http.Response(
  jsonEncode(value),
  200,
  headers: const {'content-type': 'application/json'},
);

class _RouteClient extends http.BaseClient {
  _RouteClient(this.handler);

  final http.Response Function(http.Request request) handler;
  final List<http.Request> requests = [];

  @override
  Future<http.StreamedResponse> send(http.BaseRequest baseRequest) async {
    final request = baseRequest as http.Request;
    requests.add(request);
    final response = handler(request);
    return http.StreamedResponse(
      Stream.value(response.bodyBytes),
      response.statusCode,
      headers: {
        ...response.headers,
        'content-type': 'application/json; charset=utf-8',
      },
    );
  }
}

class _DeferredRouteClient extends http.BaseClient {
  _DeferredRouteClient(this.handler);

  final Future<http.Response> Function(http.Request request) handler;
  final List<http.Request> requests = [];

  @override
  Future<http.StreamedResponse> send(http.BaseRequest baseRequest) async {
    final request = baseRequest as http.Request;
    requests.add(request);
    final response = await handler(request);
    return http.StreamedResponse(
      Stream.value(response.bodyBytes),
      response.statusCode,
      headers: {
        ...response.headers,
        'content-type': 'application/json; charset=utf-8',
      },
    );
  }
}
