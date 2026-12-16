import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'package:cove_player/core/config/cove_app_config.dart';
import 'package:cove_player/core/storage/app_preferences.dart';
import 'package:cove_player/features/library/media_item.dart';
import 'package:cove_player/features/library/tmdb_api.dart';

class _RecordingClient extends http.BaseClient {
  _RecordingClient(this.payload);

  final Map<String, dynamic> payload;
  late http.BaseRequest request;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    this.request = request;
    return http.StreamedResponse(
      Stream<List<int>>.value(utf8.encode(jsonEncode(payload))),
      200,
      headers: const {'content-type': 'application/json'},
    );
  }
}

void main() {
  test('server provider IDs create stable TMDB links', () {
    final item = MediaItem.fromJson({
      'Id': 'movie-1',
      'Name': 'Movie',
      'Type': 'Movie',
      'ProviderIds': {'Tmdb': '123', 'Imdb': 'tt123'},
    });
    final person = MediaPerson.fromJson({
      'Id': 'person-1',
      'Name': 'Actor',
      'ProviderIds': {'TMDB': '456', 'Imdb': 'nm789'},
    });

    expect(item.tmdbId, '123');
    expect(
      TmdbUrls.forMedia(item).toString(),
      'https://www.themoviedb.org/movie/123',
    );
    expect(
      TmdbUrls.forImdb(item.imdbId).toString(),
      'https://www.imdb.com/title/tt123',
    );
    expect(person.tmdbId, '456');
    expect(
      TmdbUrls.forPerson(person).toString(),
      'https://www.themoviedb.org/person/456',
    );
    expect(
      TmdbUrls.forPersonImdb(person.imdbId).toString(),
      'https://www.imdb.com/name/nm789',
    );
  });

  test('TMDB client uses bearer auth and parses movie enhancement', () async {
    final client = _RecordingClient({
      'id': 123,
      'title': 'Movie',
      'overview': 'Overview',
      'release_date': '2020-01-02',
      'runtime': 120,
      'vote_average': 8.1,
      'genres': [
        {'name': 'Drama'},
      ],
      'external_ids': {'imdb_id': 'tt123'},
    });
    final tmdb = TmdbClient(token: 'read-token', client: client);
    addTearDown(tmdb.dispose);

    final detail = await tmdb.media(
      MediaItem.fromJson({
        'Id': 'movie-1',
        'Name': 'Movie',
        'Type': 'Movie',
        'ProviderIds': {'Tmdb': '123'},
      }),
    );

    expect(client.request.url.path, '/3/movie/123');
    expect(client.request.headers['authorization'], 'Bearer read-token');
    expect(client.request.headers['user-agent'], 'CovePlayer/0.1');
    expect(client.request.url.queryParameters['language'], 'zh-CN');
    expect(
      client.request.url.queryParameters['append_to_response'],
      contains('external_ids'),
    );
    expect(detail?.runtimeMinutes, 120);
    expect(detail?.genres, ['Drama']);
    expect(detail?.imdbId, 'tt123');
  });

  test('unconfigured client does not make a request', () async {
    final client = _RecordingClient(const {});
    final tmdb = TmdbClient(token: '', client: client);
    addTearDown(tmdb.dispose);

    final detail = await tmdb.media(
      MediaItem.fromJson({
        'Id': 'movie-1',
        'Name': 'Movie',
        'Type': 'Movie',
        'ProviderIds': {'Tmdb': '123'},
      }),
    );

    expect(detail, isNull);
  });

  test('TMDB client parses person enhancement and external IDs', () async {
    final client = _RecordingClient({
      'id': 456,
      'name': 'Actor',
      'birthday': '1993-03-18',
      'place_of_birth': 'Guangzhou, China',
      'biography': 'Biography',
      'profile_path': '/profile.jpg',
      'external_ids': {'imdb_id': 'nm456'},
      'combined_credits': {
        'cast': [
          {
            'id': 1,
            'title': 'Movie',
            'media_type': 'movie',
            'release_date': '2024-01-01',
            'poster_path': '/movie.jpg',
          },
          {
            'id': 2,
            'name': 'Series',
            'media_type': 'tv',
            'first_air_date': '2025-01-01',
          },
        ],
      },
    });
    final tmdb = TmdbClient(token: 'read-token', client: client);
    addTearDown(tmdb.dispose);

    final detail = await tmdb.person(
      MediaPerson.fromJson({
        'Id': 'person-1',
        'Name': 'Actor',
        'ProviderIds': {'Tmdb': '456'},
      }),
    );

    expect(client.request.url.path, '/3/person/456');
    expect(detail?.birthday, '1993-03-18');
    expect(detail?.placeOfBirth, 'Guangzhou, China');
    expect(detail?.imdbId, 'nm456');
    expect(detail?.credits.map((credit) => credit.mediaType), ['movie', 'tv']);
  });

  test('user TMDB token takes precedence and stays out of backups', () async {
    FlutterSecureStorage.setMockInitialValues({});
    final preferences = AppPreferences(
      config: const CoveAppConfig(tmdbReadAccessToken: 'configured-token'),
    );
    await preferences.restore();

    expect(preferences.tmdbReadAccessToken, 'configured-token');
    await preferences.setTmdbUserToken('user-override');
    expect(preferences.tmdbReadAccessToken, 'user-override');
    final backup = preferences.toBackupJson().toString();
    expect(backup, isNot(contains('configured-token')));
    expect(backup, isNot(contains('user-override')));
    await preferences.setTmdbUserToken('');
    expect(preferences.tmdbReadAccessToken, 'configured-token');
  });
}
