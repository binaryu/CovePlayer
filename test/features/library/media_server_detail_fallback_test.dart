import 'dart:convert';

import 'package:cove_player/features/library/media_server_repository.dart';
import 'package:cove_player/features/player/device_profile.dart';
import 'package:cove_player/features/player/playback_target.dart';
import 'package:cove_player/features/servers/server.dart';
import 'package:cove_player/features/servers/server_session_cache.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

const _server = Server(
  id: 'emya',
  kind: ServerKind.emby,
  url: 'https://emya.example.com/emby',
  token: 'token',
  userId: 'user-1',
  userName: 'Cove',
  deviceId: 'device-1',
);

const _plainEmbyServer = Server(
  id: 'emby',
  kind: ServerKind.emby,
  url: 'https://emby.example.com',
  token: 'token',
  userId: 'user-1',
  userName: 'Cove',
  deviceId: 'device-1',
);

void main() {
  test('emya detail starts with its stable user-scoped route', () async {
    final client = _DetailFallbackClient();
    final repository = MediaServerRepository(client: client);
    addTearDown(repository.dispose);

    final detail = await repository.detail(_server, 'movie-1');

    expect(detail.id, 'movie-1');
    final paths = client.requests.map((request) => request.url.path).toList();
    expect(paths.first, '/emby/Users/user-1/Items/movie-1');
    expect(paths, contains('/emby/Items/movie-1/PlaybackInfo'));
  });

  test(
    'Emby detail falls back to the user-scoped route after a route failure',
    () async {
      final client = _UserScopedFallbackClient();
      final repository = MediaServerRepository(client: client);
      addTearDown(repository.dispose);

      final detail = await repository.detail(_plainEmbyServer, 'movie-1');

      expect(detail.id, 'movie-1');
      expect(detail.imageBaseUrl, 'https://emby.example.com');
      expect(
        client.requests.map((request) => request.url.path),
        containsAllInOrder(['/Items', '/Users/user-1/Items/movie-1']),
      );
    },
  );

  test(
    'Emya root sessions retry detail below the compatible /emby base',
    () async {
      final client = _RootEmyaFallbackClient();
      final repository = MediaServerRepository(client: client);
      addTearDown(repository.dispose);

      final detail = await repository.detail(
        _server.copyWith(url: 'https://emya.example.com'),
        'movie-1',
      );

      expect(detail.id, 'movie-1');
      expect(detail.imageBaseUrl, 'https://emya.example.com/emby');
      expect(
        client.requests.map((request) => request.url.path),
        containsAllInOrder([
          '/Items',
          '/Users/user-1/Items/movie-1',
          '/emby/Users/user-1/Items/movie-1',
        ]),
      );
    },
  );

  test(
    'Emya root sessions reuse the compatible base for search and favorites',
    () async {
      final client = _RootEmyaFallbackClient();
      final repository = MediaServerRepository(client: client);
      addTearDown(repository.dispose);
      final rootServer = _server.copyWith(url: 'https://emya.example.com');

      final search = await repository.search(rootServer, 'movie');
      await repository.setFavorite(rootServer, 'movie-1', true);

      expect(search.single.id, 'movie-1');
      expect(search.single.imageBaseUrl, 'https://emya.example.com/emby');
      expect(
        client.requests.map((request) => request.url.path),
        containsAllInOrder([
          '/Users/user-1/Items',
          '/emby/Users/user-1/Items',
          '/emby/Users/user-1/FavoriteItems/movie-1',
        ]),
      );
      expect(client.requests.last.method, 'POST');
    },
  );

  test('verified Emya base is reused by a later page repository', () async {
    final cache = ServerSessionCache();
    final rootServer = _server.copyWith(url: 'https://emya.example.com');
    final firstClient = _RootEmyaFallbackClient();
    final firstRepository = MediaServerRepository(
      client: firstClient,
      sessionCache: cache,
    );
    addTearDown(firstRepository.dispose);
    await firstRepository.search(rootServer, 'movie');

    final secondClient = _CachedEmyaSearchClient();
    final secondRepository = MediaServerRepository(
      client: secondClient,
      sessionCache: cache,
    );
    addTearDown(secondRepository.dispose);
    final result = await secondRepository.search(rootServer, 'movie');

    expect(result.single.id, 'movie-1');
    expect(secondClient.requests.map((request) => request.url.path), [
      '/emby/Users/user-1/Items',
    ]);
  });

  test(
    'Emya root sessions retry search and favorites after an HTML shell response',
    () async {
      final client = _RootEmyaHtmlGeneralFallbackClient();
      final repository = MediaServerRepository(client: client);
      addTearDown(repository.dispose);
      final rootServer = _server.copyWith(url: 'https://emya.example.com');

      final search = await repository.search(rootServer, 'movie');
      await repository.setFavorite(rootServer, 'movie-1', true);

      expect(search.single.id, 'movie-1');
      expect(search.single.imageBaseUrl, 'https://emya.example.com/emby');
      expect(
        client.requests.map((request) => request.url.path),
        containsAllInOrder([
          '/Users/user-1/Items',
          '/emby/Users/user-1/Items',
          '/emby/Users/user-1/FavoriteItems/movie-1',
        ]),
      );
    },
  );

  test(
    'Emya root sessions detect an HTML shell even without a content type',
    () async {
      final client = _RootEmyaHtmlWithoutTypeFallbackClient();
      final repository = MediaServerRepository(client: client);
      addTearDown(repository.dispose);
      final rootServer = _server.copyWith(url: 'https://emya.example.com');

      final search = await repository.search(rootServer, 'movie');

      expect(search.single.id, 'movie-1');
      expect(client.requests.map((request) => request.url.path), [
        '/Users/user-1/Items',
        '/emby/Users/user-1/Items',
      ]);
    },
  );

  test(
    'Emya root sessions also retry library facets, items, and watched state',
    () async {
      final client = _RootEmyaGeneralFallbackClient();
      final repository = MediaServerRepository(client: client);
      addTearDown(repository.dispose);
      final rootServer = _server.copyWith(url: 'https://emya.example.com');

      final facets = await repository.libraryFacets(rootServer, 'library-1');
      await repository.items(rootServer, 'library-1', year: 2024);
      await repository.setPlayed(rootServer, 'movie-1', true);
      await repository.hideFromResume(rootServer, 'movie-1');

      expect(facets.years, [2024]);
      expect(
        client.requests
            .where((request) => request.url.path.startsWith('/emby/'))
            .map((request) => request.url.path),
        containsAllInOrder([
          '/emby/Items/Filters',
          '/emby/Users/user-1/Items',
          '/emby/Users/user-1/PlayedItems/movie-1',
          '/emby/Users/user-1/Items/movie-1/HideFromResume',
        ]),
      );
    },
  );

  test('Emya root sessions use the compatible base for person works', () async {
    final client = _RootEmyaPersonFallbackClient();
    final repository = MediaServerRepository(client: client);
    addTearDown(repository.dispose);
    final rootServer = _server.copyWith(url: 'https://emya.example.com');

    final works = await repository.personItems(rootServer, 'person-1');

    expect(works.single.id, 'movie-1');
    expect(client.requests.map((request) => request.url.path), [
      '/Items',
      '/emby/Items',
    ]);
    expect(client.requests.last.url.queryParameters['PersonIds'], 'person-1');
  });

  test('Emya root series details keep using the compatible base', () async {
    final client = _RootEmyaSeriesFallbackClient();
    final repository = MediaServerRepository(client: client);
    addTearDown(repository.dispose);

    final detail = await repository.detail(
      _server.copyWith(url: 'https://emya.example.com'),
      'series-1',
    );

    expect(detail.id, 'series-1');
    expect(detail.imageBaseUrl, 'https://emya.example.com/emby');
    expect(
      client.requests.where((request) => request.url.path.contains('/Shows/')),
      everyElement(
        predicate<http.Request>(
          (request) => request.url.path.startsWith('/emby/'),
        ),
      ),
    );
  });

  test(
    'Emya root detail retries after an automatically followed HTML page',
    () async {
      final client = _RootEmyaHtmlFallbackClient();
      final repository = MediaServerRepository(client: client);
      addTearDown(repository.dispose);

      final detail = await repository.detail(
        _server.copyWith(url: 'https://emya.example.com'),
        'movie-1',
      );

      expect(detail.id, 'movie-1');
      expect(
        client.requests.map((request) => request.url.path),
        containsAllInOrder([
          '/Items',
          '/Users/user-1/Items/movie-1',
          '/emby/Users/user-1/Items/movie-1',
        ]),
      );
    },
  );

  test(
    'Emya root playback retries below /emby and keeps that stream base',
    () async {
      final client = _RootEmyaPlaybackFallbackClient();
      final repository = MediaServerRepository(client: client);
      addTearDown(repository.dispose);

      final target = await repository.playbackTarget(
        _server.copyWith(url: 'https://emya.example.com'),
        'movie-1',
        runtime: PlaybackRuntime.androidMedia3,
      );

      expect(target.source.path, '/emby/Videos/movie-1/stream.mp4');
      expect(target.reportServerUrl, 'https://emya.example.com/emby');
      await repository.playbackMetadata(
        _server.copyWith(url: 'https://emya.example.com/emby'),
        'movie-1',
      );
      expect(
        client.requests.map((request) => request.url.path),
        containsAllInOrder([
          '/Items/movie-1/PlaybackInfo',
          '/emby/Items/movie-1/PlaybackInfo',
          '/emby/Items/movie-1/MediaSegments',
          '/emby/Items/movie-1/Chapters',
        ]),
      );
    },
  );

  test(
    'Emya root playback retries below /emby after an HTML shell response',
    () async {
      final client = _RootEmyaHtmlPlaybackFallbackClient();
      final repository = MediaServerRepository(client: client);
      addTearDown(repository.dispose);

      final target = await repository.playbackTarget(
        _server.copyWith(url: 'https://emya.example.com'),
        'movie-1',
        runtime: PlaybackRuntime.androidMedia3,
      );

      expect(target.source.path, '/emby/Videos/movie-1/stream.mp4');
      expect(target.reportServerUrl, 'https://emya.example.com/emby');
      await repository.playbackMetadata(
        _server.copyWith(url: 'https://emya.example.com/emby'),
        'movie-1',
      );
      expect(
        client.requests.map((request) => request.url.path),
        containsAllInOrder([
          '/Items/movie-1/PlaybackInfo',
          '/emby/Items/movie-1/PlaybackInfo',
          '/emby/Items/movie-1/MediaSegments',
          '/emby/Items/movie-1/Chapters',
        ]),
      );
    },
  );

  test('old root playback targets retry session reports below /emby', () async {
    final client = _RootEmyaReportFallbackClient();
    final repository = MediaServerRepository(client: client);
    addTearDown(repository.dispose);

    final target = PlaybackTarget(
      itemId: 'movie-1',
      mediaSourceId: 'source-1',
      playSessionId: 'session-1',
      playMethod: 'DirectPlay',
      source: Uri.parse('https://emya.example.com/Videos/movie-1'),
      externalSubtitles: const [],
      resumePosition: Duration.zero,
    );
    await repository.reportStart(
      _server.copyWith(url: 'https://emya.example.com'),
      target,
      Duration.zero,
    );

    expect(client.requests.map((request) => request.url.path), [
      '/Sessions/Playing',
      '/emby/Sessions/Playing',
    ]);
  });

  test(
    'Emya root sessions retry nested detail and playback enrichment routes',
    () async {
      final client = _RootEmyaNestedRouteClient();
      final repository = MediaServerRepository(client: client);
      addTearDown(repository.dispose);
      final rootServer = _server.copyWith(url: 'https://emya.example.com');

      final similar = await repository.similarItems(rootServer, 'movie-1');
      final chapters = await repository.chapters(rootServer, 'movie-1');
      final segments = await repository.mediaSegments(rootServer, 'movie-1');
      final series = await repository.detail(rootServer, 'series-1');
      final playlist = await repository.detail(rootServer, 'playlist-1');
      final boxSet = await repository.detail(rootServer, 'box-1');

      expect(similar.single.id, 'similar-1');
      expect(chapters.single.name, 'Opening');
      expect(segments.single.type, 'Intro');
      expect(series.seasons.single.id, 'season-1');
      expect(series.children.single.id, 'episode-1');
      expect(playlist.children.single.id, 'playlist-item-1');
      expect(boxSet.children.single.id, 'box-item-1');

      expect(
        client.requests
            .where((request) => request.url.path.startsWith('/emby/'))
            .map((request) => request.url.path),
        containsAll([
          '/emby/Items/movie-1/Similar',
          '/emby/Items/movie-1/Chapters',
          '/emby/Items/movie-1/MediaSegments',
          '/emby/Shows/series-1/Seasons',
          '/emby/Shows/series-1/Episodes',
          '/emby/Playlists/playlist-1/Items',
          '/emby/Users/user-1/Items',
        ]),
      );
    },
  );
}

class _DetailFallbackClient extends http.BaseClient {
  final List<http.Request> requests = [];

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final copy = request as http.Request;
    requests.add(copy);
    final item = {
      'Id': 'movie-1',
      'Name': 'Movie',
      'Type': 'Movie',
      'IsFolder': false,
      'UserData': const {'Played': false},
    };
    final body = jsonEncode(
      copy.url.path.endsWith('/Items')
          ? {
              'Items': [item],
            }
          : item,
    );
    return http.StreamedResponse(
      Stream.value(utf8.encode(body)),
      200,
      headers: const {'content-type': 'application/json; charset=utf-8'},
    );
  }
}

class _RootEmyaFallbackClient extends _DetailFallbackClient {
  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final copy = request as http.Request;
    if (copy.url.path == '/Items' ||
        copy.url.path == '/Users/user-1/Items/movie-1' ||
        copy.url.path == '/Users/user-1/Items') {
      requests.add(copy);
      return http.StreamedResponse(Stream.value(const <int>[]), 404);
    }
    if (copy.url.path == '/emby/Users/user-1/Items') {
      requests.add(copy);
      final item = {
        'Id': 'movie-1',
        'Name': 'Movie',
        'Type': 'Movie',
        'IsFolder': false,
        'UserData': const {'Played': false},
      };
      return http.StreamedResponse(
        Stream.value(
          utf8.encode(
            jsonEncode({
              'Items': [item],
            }),
          ),
        ),
        200,
        headers: const {'content-type': 'application/json'},
      );
    }
    if (copy.url.path == '/Users/user-1/FavoriteItems/movie-1') {
      requests.add(copy);
      return http.StreamedResponse(Stream.value(const <int>[]), 404);
    }
    if (copy.url.path == '/emby/Users/user-1/FavoriteItems/movie-1') {
      requests.add(copy);
      return http.StreamedResponse(Stream.value(const <int>[]), 200);
    }
    return super.send(copy);
  }
}

class _CachedEmyaSearchClient extends http.BaseClient {
  final List<http.Request> requests = [];

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final copy = request as http.Request;
    requests.add(copy);
    if (copy.url.path != '/emby/Users/user-1/Items') {
      return http.StreamedResponse(Stream.value(const <int>[]), 500);
    }
    return http.StreamedResponse(
      Stream.value(
        utf8.encode(
          jsonEncode({
            'Items': [
              {
                'Id': 'movie-1',
                'Name': 'Movie',
                'Type': 'Movie',
                'IsFolder': false,
              },
            ],
          }),
        ),
      ),
      200,
      headers: const {'content-type': 'application/json'},
    );
  }
}

class _UserScopedFallbackClient extends _DetailFallbackClient {
  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final copy = request as http.Request;
    if (copy.url.path == '/Items') {
      requests.add(copy);
      return http.StreamedResponse(Stream.value(const <int>[]), 404);
    }
    return super.send(copy);
  }
}

class _RootEmyaHtmlFallbackClient extends _DetailFallbackClient {
  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final copy = request as http.Request;
    if (copy.url.path == '/Items') {
      requests.add(copy);
      return http.StreamedResponse(Stream.value(const <int>[]), 404);
    }
    if (copy.url.path == '/Users/user-1/Items/movie-1') {
      requests.add(copy);
      return http.StreamedResponse(
        Stream.value(utf8.encode('<html>redirected page</html>')),
        200,
        headers: const {'content-type': 'text/html'},
      );
    }
    return super.send(copy);
  }
}

class _RootEmyaSeriesFallbackClient extends _RootEmyaFallbackClient {
  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final copy = request as http.Request;
    if (copy.url.path == '/Items' ||
        copy.url.path == '/Users/user-1/Items/series-1') {
      requests.add(copy);
      return http.StreamedResponse(Stream.value(const <int>[]), 404);
    }
    if (copy.url.path == '/emby/Users/user-1/Items/series-1') {
      requests.add(copy);
      return http.StreamedResponse(
        Stream.value(
          utf8.encode(
            jsonEncode({
              'Id': 'series-1',
              'Name': 'Series',
              'Type': 'Series',
              'IsFolder': true,
              'UserData': const {'Played': false},
            }),
          ),
        ),
        200,
        headers: const {'content-type': 'application/json'},
      );
    }
    if (copy.url.path.startsWith('/Users/') &&
        copy.url.path.contains('/Items')) {
      requests.add(copy);
      return http.StreamedResponse(Stream.value(const <int>[]), 404);
    }
    if (copy.url.path.startsWith('/emby/Users/') &&
        copy.url.path.contains('/Items')) {
      requests.add(copy);
      return http.StreamedResponse(
        Stream.value(utf8.encode(jsonEncode({'Items': const []}))),
        200,
        headers: const {'content-type': 'application/json'},
      );
    }
    return super.send(copy);
  }
}

class _RootEmyaPlaybackFallbackClient extends _DetailFallbackClient {
  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final copy = request as http.Request;
    if (copy.url.path == '/Items/movie-1/PlaybackInfo') {
      requests.add(copy);
      return http.StreamedResponse(Stream.value(const <int>[]), 404);
    }
    if (copy.url.path == '/emby/Items/movie-1/PlaybackInfo') {
      requests.add(copy);
      return http.StreamedResponse(
        Stream.value(
          utf8.encode(
            jsonEncode({
              'MediaSources': [
                {
                  'Id': 'source-1',
                  'DirectStreamUrl': '/Videos/movie-1/stream.mp4',
                  'SupportsDirectPlay': true,
                },
              ],
            }),
          ),
        ),
        200,
        headers: const {'content-type': 'application/json'},
      );
    }
    if (copy.url.path == '/emby/Items/movie-1/MediaSegments' ||
        copy.url.path == '/emby/Items/movie-1/Chapters') {
      requests.add(copy);
      return http.StreamedResponse(
        Stream.value(utf8.encode('[]')),
        200,
        headers: const {'content-type': 'application/json'},
      );
    }
    return super.send(copy);
  }
}

class _RootEmyaHtmlPlaybackFallbackClient
    extends _RootEmyaPlaybackFallbackClient {
  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final copy = request as http.Request;
    if (copy.url.path == '/Items/movie-1/PlaybackInfo') {
      requests.add(copy);
      return http.StreamedResponse(
        Stream.value(utf8.encode('<html>Emya</html>')),
        200,
      );
    }
    return super.send(copy);
  }
}

class _RootEmyaReportFallbackClient extends http.BaseClient {
  final List<http.Request> requests = [];

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final copy = request as http.Request;
    requests.add(copy);
    final status = copy.url.path.startsWith('/emby/') ? 200 : 404;
    return http.StreamedResponse(Stream.value(const <int>[]), status);
  }
}

class _RootEmyaNestedRouteClient extends http.BaseClient {
  final List<http.Request> requests = [];

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final copy = request as http.Request;
    requests.add(copy);
    if (!copy.url.path.startsWith('/emby/')) {
      return http.StreamedResponse(Stream.value(const <int>[]), 404);
    }
    final body = switch (copy.url.path) {
      '/emby/Items/movie-1/Similar' => {
        'Items': [
          {'Id': 'similar-1', 'Name': 'Similar', 'Type': 'Movie'},
        ],
      },
      '/emby/Items/movie-1/Chapters' => [
        {'StartPositionTicks': 0, 'Name': 'Opening'},
      ],
      '/emby/Items/movie-1/MediaSegments' => [
        {
          'StartTicks': 0,
          'EndTicks': 10000000,
          'Type': 'Intro',
          'IsEnabled': true,
        },
      ],
      '/emby/Users/user-1/Items/series-1' => {
        'Id': 'series-1',
        'Name': 'Series',
        'Type': 'Series',
        'IsFolder': true,
      },
      '/emby/Shows/series-1/Seasons' => {
        'Items': [
          {
            'Id': 'season-1',
            'Name': 'Season 1',
            'Type': 'Season',
            'IsFolder': true,
            'IndexNumber': 1,
          },
        ],
      },
      '/emby/Shows/series-1/Episodes' => {
        'Items': [
          {
            'Id': 'episode-1',
            'Name': 'Episode 1',
            'Type': 'Episode',
            'IsFolder': false,
            'SeriesId': 'series-1',
            'SeasonId': 'season-1',
            'IndexNumber': 1,
          },
        ],
      },
      '/emby/Users/user-1/Items/playlist-1' => {
        'Id': 'playlist-1',
        'Name': 'Playlist',
        'Type': 'Playlist',
        'IsFolder': true,
      },
      '/emby/Playlists/playlist-1/Items' => {
        'Items': [
          {'Id': 'playlist-item-1', 'Name': 'Playlist item', 'Type': 'Movie'},
        ],
      },
      '/emby/Users/user-1/Items/box-1' => {
        'Id': 'box-1',
        'Name': 'Box set',
        'Type': 'BoxSet',
        'IsFolder': true,
      },
      '/emby/Users/user-1/Items' =>
        copy.url.queryParameters['ParentId'] == 'box-1'
            ? {
                'Items': [
                  {
                    'Id': 'box-item-1',
                    'Name': 'Box item',
                    'Type': 'Movie',
                    'IsFolder': false,
                  },
                ],
              }
            : {'Items': const []},
      '/emby/Users/user-1/Items/episode-1' => {
        'Id': 'episode-1',
        'Name': 'Episode 1',
        'Type': 'Episode',
        'IsFolder': false,
      },
      _ => const <String, Object>{},
    };
    return http.StreamedResponse(
      Stream.value(utf8.encode(jsonEncode(body))),
      200,
      headers: const {'content-type': 'application/json'},
    );
  }
}

class _RootEmyaGeneralFallbackClient extends http.BaseClient {
  final List<http.Request> requests = [];

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final copy = request as http.Request;
    requests.add(copy);
    if (!copy.url.path.startsWith('/emby/')) {
      return http.StreamedResponse(Stream.value(const <int>[]), 404);
    }
    final body = switch (copy.url.path) {
      '/emby/Items/Filters' => {
        'Genres': ['Drama'],
        'Years': [2024],
      },
      '/emby/Users/user-1/Items' => {'Items': const []},
      _ => const <String, Object>{},
    };
    return http.StreamedResponse(
      Stream.value(utf8.encode(jsonEncode(body))),
      200,
      headers: const {'content-type': 'application/json'},
    );
  }
}

class _RootEmyaHtmlGeneralFallbackClient extends http.BaseClient {
  final List<http.Request> requests = [];

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final copy = request as http.Request;
    requests.add(copy);
    if (!copy.url.path.startsWith('/emby/')) {
      return http.StreamedResponse(
        Stream.value(utf8.encode('<html>application shell</html>')),
        200,
        headers: const {'content-type': 'text/html; charset=utf-8'},
      );
    }
    final body = copy.url.path == '/emby/Users/user-1/Items'
        ? {
            'Items': [
              {
                'Id': 'movie-1',
                'Name': 'Movie',
                'Type': 'Movie',
                'IsFolder': false,
              },
            ],
          }
        : const <String, Object>{};
    return http.StreamedResponse(
      Stream.value(utf8.encode(jsonEncode(body))),
      200,
      headers: const {'content-type': 'application/json'},
    );
  }
}

class _RootEmyaHtmlWithoutTypeFallbackClient
    extends _RootEmyaHtmlGeneralFallbackClient {
  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final copy = request as http.Request;
    if (copy.url.path == '/Users/user-1/Items') {
      requests.add(copy);
      return http.StreamedResponse(
        Stream.value(utf8.encode('<html>application shell</html>')),
        200,
      );
    }
    return super.send(copy);
  }
}

class _RootEmyaPersonFallbackClient extends http.BaseClient {
  final List<http.Request> requests = [];

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final copy = request as http.Request;
    requests.add(copy);
    if (copy.url.path == '/Items') {
      return http.StreamedResponse(Stream.value(const <int>[]), 404);
    }
    return http.StreamedResponse(
      Stream.value(
        utf8.encode(
          jsonEncode({
            'Items': [
              {
                'Id': 'movie-1',
                'Name': 'Movie',
                'Type': 'Movie',
                'IsFolder': false,
              },
            ],
          }),
        ),
      ),
      200,
      headers: const {'content-type': 'application/json'},
    );
  }
}
