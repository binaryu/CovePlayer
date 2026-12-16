import 'dart:convert';

import 'package:cove_player/features/library/media_item.dart';
import 'package:cove_player/features/library/media_server_repository.dart';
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

void main() {
  test(
    'series detail uses dedicated seasons and episodes without changing its queue',
    () async {
      final client = _RouteClient((request) {
        return switch (request.url.path) {
          '/Items' => _jsonResponse({
            'Items': [
              {
                'Id': 'series-1',
                'Name': 'Example show',
                'Type': 'Series',
                'IsFolder': true,
              },
            ],
          }),
          '/Shows/series-1/Seasons' => _jsonResponse({
            'Items': [
              {
                'Id': 'season-1',
                'Name': 'Season one',
                'Type': 'Season',
                'IsFolder': true,
                'IndexNumber': 1,
              },
              {
                'Id': 'season-0',
                'Name': 'Specials',
                'Type': 'Season',
                'IsFolder': true,
                'IndexNumber': 0,
              },
            ],
          }),
          '/Shows/series-1/Episodes' => _jsonResponse({
            'Items': [
              {
                'Id': 'episode-2',
                'Name': 'Second',
                'Type': 'Episode',
                'ParentIndexNumber': 1,
                'IndexNumber': 2,
              },
              {
                'Id': 'missing',
                'Name': 'Missing',
                'Type': 'Episode',
                'ParentIndexNumber': 1,
                'IndexNumber': 1,
                'IsMissing': true,
              },
              {
                'Id': 'virtual',
                'Name': 'Virtual',
                'Type': 'Episode',
                'ParentIndexNumber': 1,
                'IndexNumber': 3,
                'LocationType': 'Virtual',
              },
              {
                'Id': 'episode-1',
                'Name': 'First',
                'Type': 'Episode',
                'ParentIndexNumber': 1,
                'IndexNumber': 1,
              },
              {
                'Id': 'special-1',
                'Name': 'Special',
                'Type': 'Episode',
                'ParentIndexNumber': 0,
                'IndexNumber': 1,
              },
            ],
          }),
          _ => throw StateError('unexpected request: ${request.url}'),
        };
      });
      final repository = MediaServerRepository(client: client);
      addTearDown(repository.dispose);

      final detail = await repository.detail(_emby, 'series-1');

      expect(detail.seasons.map((item) => item.id), ['season-0', 'season-1']);
      expect(detail.children.map((item) => item.id), [
        'special-1',
        'episode-1',
        'episode-2',
      ]);
      expect(detail.children.every((item) => item.isPlayable), isTrue);

      final episodes = client.requests.singleWhere(
        (request) => request.url.path == '/Shows/series-1/Episodes',
      );
      expect(episodes.url.queryParameters['UserId'], _emby.userId);
      expect(episodes.url.queryParameters['IsMissing'], 'false');
      expect(episodes.url.queryParameters['EnableImages'], 'true');
      expect(episodes.url.queryParameters['EnableUserData'], 'true');
    },
  );

  test('a directly opened season uses its series episodes route', () async {
    final client = _RouteClient((request) {
      return switch (request.url.path) {
        '/Items' => _jsonResponse({
          'Items': [
            {
              'Id': 'season-2',
              'Name': 'Season two',
              'Type': 'Season',
              'IsFolder': true,
              'SeriesId': 'series-1',
            },
          ],
        }),
        '/Shows/series-1/Episodes' => _jsonResponse({
          'Items': [
            {
              'Id': 'special-1',
              'Name': 'Special',
              'Type': 'Episode',
              'SeasonId': 'season-0',
              'ParentIndexNumber': 0,
              'IndexNumber': 1,
            },
            {
              'Id': 'episode-1',
              'Name': 'First',
              'Type': 'Episode',
              'SeasonId': 'season-2',
              'ParentIndexNumber': 2,
              'IndexNumber': 1,
            },
          ],
        }),
        _ => throw StateError('unexpected request: ${request.url}'),
      };
    });
    final repository = MediaServerRepository(client: client);
    addTearDown(repository.dispose);

    final detail = await repository.detail(_emby, 'season-2');

    expect(detail.children.single.id, 'episode-1');
    final episodes = client.requests.singleWhere(
      (request) => request.url.path == '/Shows/series-1/Episodes',
    );
    expect(episodes.url.queryParameters['seasonid'], 'season-2');
  });

  test('a resume episode restores its same-season playback queue', () async {
    final client = _RouteClient((request) {
      expect(request.url.path, '/Shows/series-1/Episodes');
      expect(request.url.queryParameters['seasonid'], 'season-2');
      return _jsonResponse({
        'Items': [
          {
            'Id': 'episode-2',
            'Name': 'Second',
            'Type': 'Episode',
            'SeriesId': 'series-1',
            'SeasonId': 'season-2',
            'ParentIndexNumber': 2,
            'IndexNumber': 2,
          },
          {
            'Id': 'episode-1',
            'Name': 'First',
            'Type': 'Episode',
            'SeriesId': 'series-1',
            'SeasonId': 'season-2',
            'ParentIndexNumber': 2,
            'IndexNumber': 1,
          },
        ],
      });
    });
    final repository = MediaServerRepository(client: client);
    addTearDown(repository.dispose);
    const resumeEpisode = MediaItem(
      id: 'episode-2',
      name: 'Second',
      type: 'Episode',
      isFolder: false,
      seriesId: 'series-1',
      seasonId: 'season-2',
    );

    final queue = await repository.episodeQueue(_emby, resumeEpisode);

    expect(queue.map((item) => item.id), ['episode-1', 'episode-2']);
    expect(
      queue.singleWhere((item) => item.id == 'episode-2').seasonId,
      'season-2',
    );
  });

  test(
    'unsupported show endpoints fall back to the existing Emby children query',
    () async {
      final client = _RouteClient((request) {
        return switch (request.url.path) {
          '/Items' => _jsonResponse({
            'Items': [
              {
                'Id': 'series-1',
                'Name': 'Example show',
                'Type': 'Series',
                'IsFolder': true,
              },
            ],
          }),
          '/Shows/series-1/Seasons' => _jsonResponse({
            'Items': [
              {
                'Id': 'season-1',
                'Name': 'Season one',
                'Type': 'Season',
                'IsFolder': true,
                'IndexNumber': 1,
              },
            ],
          }),
          '/Shows/series-1/Episodes' => http.Response('not found', 404),
          '/Users/user-1/Items' => _jsonResponse({
            'Items': [
              {
                'Id': 'episode-1',
                'Name': 'First',
                'Type': 'Episode',
                'ParentIndexNumber': 1,
                'IndexNumber': 1,
              },
            ],
          }),
          _ => throw StateError('unexpected request: ${request.url}'),
        };
      });
      final repository = MediaServerRepository(client: client);
      addTearDown(repository.dispose);

      final detail = await repository.detail(_emby, 'series-1');

      expect(detail.seasons.single.id, 'season-1');
      expect(detail.children.single.id, 'episode-1');
      final fallback = client.requests.singleWhere(
        (request) => request.url.path == '/Users/user-1/Items',
      );
      expect(fallback.url.queryParameters['ParentId'], 'series-1');
    },
  );

  test(
    'dedicated seasons route failure falls back to the common season children query',
    () async {
      final client = _RouteClient((request) {
        return switch (request.url.path) {
          '/Items' => _jsonResponse({
            'Items': [
              {
                'Id': 'series-1',
                'Name': 'Example show',
                'Type': 'Series',
                'IsFolder': true,
              },
            ],
          }),
          '/Shows/series-1/Seasons' => http.Response('not found', 404),
          '/Shows/series-1/Episodes' => _jsonResponse({
            'Items': [
              {
                'Id': 'episode-1',
                'Name': 'First',
                'Type': 'Episode',
                'ParentIndexNumber': 1,
                'IndexNumber': 1,
              },
            ],
          }),
          '/Users/user-1/Items' => _jsonResponse({
            'Items': [
              {
                'Id': 'season-1',
                'Name': 'Season one',
                'Type': 'Season',
                'IsFolder': true,
                'IndexNumber': 1,
              },
            ],
          }),
          _ => throw StateError('unexpected request: ${request.url}'),
        };
      });
      final repository = MediaServerRepository(client: client);
      addTearDown(repository.dispose);

      final detail = await repository.detail(_emby, 'series-1');

      expect(detail.seasons.single.id, 'season-1');
      expect(detail.children.single.id, 'episode-1');
      final fallback = client.requests.singleWhere(
        (request) => request.url.path == '/Users/user-1/Items',
      );
      expect(fallback.url.queryParameters['ParentId'], 'series-1');
      expect(fallback.url.queryParameters['IncludeItemTypes'], 'Season');
      expect(fallback.url.queryParameters['Recursive'], 'false');
    },
  );

  test(
    'person work query uses the opaque ID and retains the Emby common route',
    () async {
      final client = _RouteClient((request) {
        expect(request.url.path, '/Items');
        expect(request.url.queryParameters['PersonIds'], 'person-1');
        expect(request.url.queryParameters['UserId'], _emby.userId);
        return _jsonResponse({
          'Items': [
            {
              'Id': 'movie-1',
              'Name': 'Example movie',
              'Type': 'Movie',
              'ProductionYear': 2024,
            },
          ],
        });
      });
      final repository = MediaServerRepository(client: client);
      addTearDown(repository.dispose);

      final works = await repository.personItems(_emby, 'person-1');

      expect(works.single.id, 'movie-1');
    },
  );

  test(
    'person details query selects the exact server person and parses profile fields',
    () async {
      final client = _RouteClient((request) {
        expect(request.url.path, '/Persons');
        expect(request.url.queryParameters['UserId'], _emby.userId);
        expect(request.url.queryParameters['SearchTerm'], 'Example actor');
        expect(
          request.url.queryParameters['Fields'],
          contains('ProductionLocations'),
        );
        return _jsonResponse({
          'Items': [
            {
              'Id': 'person-other',
              'Name': 'Example actor (voice)',
              'Overview': 'Wrong person',
            },
            {
              'Id': 'person-full',
              'Name': 'Example actor',
              'Overview': 'A complete server biography',
              'PremiereDate': '1990-01-02T00:00:00.0000000Z',
              'EndDate': '2025-03-04T00:00:00.0000000Z',
              'ProductionLocations': ['Guangzhou, China'],
              'ProviderIds': {'Tmdb': '456', 'Imdb': 'nm789'},
              'ImageTags': {'Primary': 'portrait-v3'},
            },
          ],
        });
      });
      final repository = MediaServerRepository(client: client);
      addTearDown(repository.dispose);

      final person = await repository.personDetails(_emby, 'Example actor');

      expect(person?.id, 'person-full');
      expect(person?.overview, 'A complete server biography');
      expect(person?.birthday, '1990-01-02T00:00:00.0000000Z');
      expect(person?.deathday, '2025-03-04T00:00:00.0000000Z');
      expect(person?.placeOfBirth, 'Guangzhou, China');
      expect(person?.tmdbId, '456');
      expect(person?.primaryImageTag, 'portrait-v3');
    },
  );

  test(
    'person merge preserves media role and fills missing profile fields',
    () {
      final mediaPerson = MediaPerson.fromJson({
        'Id': 'person-1',
        'Name': 'Example actor',
        'Type': 'Actor',
        'Role': 'Lead',
        'ProviderIds': {'Imdb': 'nm789'},
      });
      final serverPerson = MediaPerson.fromJson({
        'Id': 'person-full',
        'Name': 'Example actor',
        'Overview': 'Biography',
        'PremiereDate': '1990-01-02',
        'ProductionLocations': ['Guangzhou, China'],
        'ProviderIds': {'Tmdb': '456'},
      });

      final merged = mediaPerson.merge(serverPerson);

      expect(merged.id, 'person-1');
      expect(merged.role, 'Lead');
      expect(merged.type, 'Actor');
      expect(merged.overview, 'Biography');
      expect(merged.birthday, '1990-01-02');
      expect(merged.placeOfBirth, 'Guangzhou, China');
      expect(merged.tmdbId, '456');
      expect(merged.imdbId, 'nm789');
    },
  );

  test('person model keeps the server identity and portrait tag', () {
    final person = MediaPerson.fromJson({
      'Id': 42,
      'Name': 'Example actor',
      'Type': 'Actor',
      'Role': 'Lead',
      'PrimaryImageTag': 'portrait-v2',
    });

    expect(person.id, '42');
    expect(person.hasId, isTrue);
    expect(person.primaryImageTag, 'portrait-v2');
  });
}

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
