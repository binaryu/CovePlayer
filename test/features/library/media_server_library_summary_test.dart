import 'dart:convert';

import 'package:cove_player/features/library/media_server_repository.dart';
import 'package:cove_player/features/servers/server.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

const _emya = Server(
  id: 'emya',
  kind: ServerKind.emby,
  url: 'https://emya.example.com/emby',
  token: 'token',
  userId: 'user-1',
  userName: 'Cove',
  deviceId: 'device-1',
);

const _jellyfin = Server(
  id: 'jellyfin',
  kind: ServerKind.jellyfin,
  url: 'https://jellyfin.example.com',
  token: 'token',
  userId: 'user-1',
  userName: 'Cove',
  deviceId: 'device-1',
);

const _emyaRoot = Server(
  id: 'emya-root',
  kind: ServerKind.emby,
  url: 'https://emya.example.com',
  token: 'token',
  userId: 'user-1',
  userName: 'Cove',
  deviceId: 'device-1',
);

void main() {
  test('Emya media statistics use the single Items Counts response', () async {
    final client = _RecordingClient((request) {
      expect(request.url.path, '/emby/Items/Counts');
      expect(request.headers['X-Emby-Token'], 'token');
      expect(request.headers['Authorization'], contains('Token="token"'));
      expect(request.headers['X-Emby-Client'], 'CovePlayer');
      expect(request.headers['X-Emby-Device-Id'], 'device-1');
      expect(request.headers['X-Emby-Client-Version'], '0.1.0');
      return _jsonResponse({
        'MovieCount': 865,
        'SeriesCount': 1653,
        'EpisodeCount': 48918,
      });
    });
    final repository = MediaServerRepository(client: client);
    addTearDown(repository.dispose);

    final summary = await repository.librarySummary(_emya);

    expect(summary.isReachable, isTrue);
    expect(summary.movies, 865);
    expect(summary.series, 1653);
    expect(summary.episodes, 48918);
    expect(client.requests, hasLength(1));
  });

  test(
    'statistics keep the legacy item-count fallback when Counts is absent',
    () async {
      final client = _RecordingClient((request) {
        if (request.url.path == '/Items/Counts') return _jsonResponse({});
        final type = request.url.queryParameters['IncludeItemTypes'];
        final total = switch (type) {
          'Movie' => 8,
          'Series' => 13,
          'Episode' => 21,
          _ => throw StateError('Unexpected request: ${request.url}'),
        };
        return _jsonResponse({'TotalRecordCount': total, 'Items': []});
      });
      final repository = MediaServerRepository(client: client);
      addTearDown(repository.dispose);

      final summary = await repository.librarySummary(_jellyfin);

      expect(summary.isReachable, isTrue);
      expect(summary.movies, 8);
      expect(summary.series, 13);
      expect(summary.episodes, 21);
      expect(client.requests, hasLength(4));
    },
  );

  test(
    'Emya root statistics verify the API mount after an empty response',
    () async {
      final client = _RecordingClient((request) {
        switch (request.url.path) {
          case '/Items/Counts':
            return _jsonResponse({
              'MovieCount': 0,
              'SeriesCount': 0,
              'EpisodeCount': 0,
            });
          case '/emby/Items/Counts':
            return _jsonResponse({
              'MovieCount': 865,
              'SeriesCount': 1653,
              'EpisodeCount': 48918,
            });
          default:
            throw StateError('Unexpected request: ${request.url}');
        }
      });
      final repository = MediaServerRepository(client: client);
      addTearDown(repository.dispose);

      final summary = await repository.librarySummary(_emyaRoot);

      expect(summary.isReachable, isTrue);
      expect(summary.movies, 865);
      expect(summary.series, 1653);
      expect(summary.episodes, 48918);
      expect(client.requests.map((request) => request.url.path), [
        '/Items/Counts',
        '/emby/Items/Counts',
      ]);
    },
  );

  test(
    'Emya zero Counts response falls back to user counts below its API mount',
    () async {
      final client = _RecordingClient((request) {
        if (request.url.path == '/Items/Counts' ||
            request.url.path == '/emby/Items/Counts') {
          return _jsonResponse({
            'MovieCount': 0,
            'SeriesCount': 0,
            'EpisodeCount': 0,
          });
        }
        if (request.url.path == '/emby/Users/user-1/Items') {
          final total =
              switch (request.url.queryParameters['IncludeItemTypes']) {
                'Movie' => 865,
                'Series' => 1653,
                'Episode' => 48918,
                _ => throw StateError('Unexpected request: ${request.url}'),
              };
          return _jsonResponse({'Items': [], 'TotalRecordCount': total});
        }
        throw StateError('Unexpected request: ${request.url}');
      });
      final repository = MediaServerRepository(client: client);
      addTearDown(repository.dispose);

      final summary = await repository.librarySummary(_emyaRoot);

      expect(summary.isReachable, isTrue);
      expect(summary.movies, 865);
      expect(summary.series, 1653);
      expect(summary.episodes, 48918);
      expect(
        client.requests.map((request) => request.url.path),
        contains('/emby/Users/user-1/Items'),
      );
    },
  );
}

http.Response _jsonResponse(Map<String, dynamic> body) => http.Response(
  jsonEncode(body),
  200,
  headers: {'content-type': 'application/json'},
);

class _RecordingClient extends http.BaseClient {
  _RecordingClient(this._handler);

  final http.Response Function(http.Request request) _handler;
  final List<http.Request> requests = [];

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final copied = http.Request(request.method, request.url)
      ..headers.addAll(request.headers);
    requests.add(copied);
    final response = _handler(copied);
    return http.StreamedResponse(
      Stream.value(response.bodyBytes),
      response.statusCode,
      headers: response.headers,
    );
  }
}
