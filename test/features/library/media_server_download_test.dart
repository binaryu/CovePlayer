import 'dart:convert';

import 'package:cove_player/features/library/media_server_repository.dart';
import 'package:cove_player/features/servers/server.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

const _server = Server(
  id: 'emby',
  kind: ServerKind.emby,
  url: 'https://emby.example.com',
  token: 'token',
  userId: 'user-1',
  userName: 'Cove',
  deviceId: 'device-1',
);

void main() {
  test(
    'download target uses the official endpoint and request headers',
    () async {
      final client = _PolicyClient(enableContentDownloading: true);
      final repository = MediaServerRepository(client: client);
      addTearDown(repository.dispose);

      final target = await repository.downloadTarget(_server, 'movie-1');
      await repository.downloadTarget(_server, 'movie-2');

      expect(
        target.source,
        Uri.parse('https://emby.example.com/Items/movie-1/Download'),
      );
      expect(target.source.queryParameters, isEmpty);
      expect(target.headers['X-Emby-Token'], 'token');
      expect(target.headers['Authorization'], contains('Token="token"'));
      expect(client.requests.map((request) => request.url.path), [
        '/Users/user-1',
      ]);
    },
  );

  test(
    'disabled server policy prevents a download target from being built',
    () async {
      final client = _PolicyClient(enableContentDownloading: false);
      final repository = MediaServerRepository(client: client);
      addTearDown(repository.dispose);

      await expectLater(
        repository.downloadTarget(_server, 'movie-1'),
        throwsA(
          isA<MediaServerException>().having(
            (error) => error.statusCode,
            'statusCode',
            403,
          ),
        ),
      );
      expect(client.requests.map((request) => request.url.path), [
        '/Users/user-1',
      ]);
    },
  );

  test(
    'item-level download permission prevents even the policy lookup',
    () async {
      final client = _PolicyClient(enableContentDownloading: true);
      final repository = MediaServerRepository(client: client);
      addTearDown(repository.dispose);

      await expectLater(
        repository.downloadTarget(_server, 'movie-1', itemCanDownload: false),
        throwsA(
          isA<MediaServerException>().having(
            (error) => error.statusCode,
            'statusCode',
            403,
          ),
        ),
      );
      expect(client.requests, isEmpty);
    },
  );

  test('download policy cache expires and can be invalidated', () async {
    final client = _PolicyClient(enableContentDownloading: true);
    var now = DateTime.utc(2026, 8, 22, 12);
    final repository = MediaServerRepository(client: client, now: () => now);
    addTearDown(repository.dispose);

    expect(await repository.downloadCapability(_server), isTrue);
    expect(await repository.downloadCapability(_server), isTrue);
    expect(client.requests, hasLength(1));

    now = now.add(const Duration(minutes: 5, seconds: 1));
    expect(await repository.downloadCapability(_server), isTrue);
    expect(client.requests, hasLength(2));

    repository.invalidateDownloadCapability(_server);
    expect(await repository.downloadCapability(_server), isTrue);
    expect(client.requests, hasLength(3));
  });

  test(
    'wrong root item response falls back to the requested item below /emby',
    () async {
      final client = _WrongRootDetailClient();
      final repository = MediaServerRepository(client: client);
      addTearDown(repository.dispose);

      final detail = await repository.detail(_server, 'movie-1');

      expect(detail.id, 'movie-1');
      expect(detail.imageBaseUrl, 'https://emby.example.com/emby');
      expect(detail.canDownload, isFalse);
      expect(
        client.requests.map((request) => request.url.path),
        containsAllInOrder([
          '/Items',
          '/emby/Users/user-1/Items/movie-1',
          '/emby/Users/user-1',
          '/emby/Items/movie-1/PlaybackInfo',
        ]),
      );
      expect(
        client.requests.any(
          (request) => request.url.path.endsWith('/Download'),
        ),
        isFalse,
      );
    },
  );
}

class _PolicyClient extends http.BaseClient {
  _PolicyClient({required this.enableContentDownloading});

  final bool enableContentDownloading;
  final requests = <http.Request>[];

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final copy = request as http.Request;
    requests.add(copy);
    expect(copy.url.path, '/Users/user-1');
    return _jsonResponse({
      'Policy': {'EnableContentDownloading': enableContentDownloading},
    });
  }
}

class _WrongRootDetailClient extends http.BaseClient {
  final requests = <http.Request>[];

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final copy = request as http.Request;
    requests.add(copy);
    final path = copy.url.path;
    if (path == '/Items') {
      return _jsonResponse({
        'Items': [
          {'Id': 'wrong-id', 'Name': 'Wrong', 'Type': 'Movie'},
        ],
      });
    }
    if (path == '/emby/Users/user-1/Items/movie-1') {
      return _jsonResponse({
        'Id': 'movie-1',
        'Name': 'Movie',
        'Type': 'Movie',
        'CanDownload': true,
      });
    }
    if (path == '/emby/Users/user-1') {
      return _jsonResponse({
        'Id': 'user-1',
        'Policy': {'EnableContentDownloading': false},
      });
    }
    if (path == '/emby/Items/movie-1/PlaybackInfo') {
      return _jsonResponse(const <String, dynamic>{});
    }
    throw StateError('Unexpected request: $path');
  }
}

http.StreamedResponse _jsonResponse(Object value) {
  final body = utf8.encode(jsonEncode(value));
  return http.StreamedResponse(
    Stream.value(body),
    200,
    headers: const {'content-type': 'application/json'},
  );
}
