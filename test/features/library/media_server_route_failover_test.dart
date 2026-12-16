import 'dart:async';
import 'dart:convert';

import 'package:cove_player/features/library/media_server_repository.dart';
import 'package:cove_player/features/servers/server.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

const _primary = 'https://primary.example.com';
const _backup = 'https://backup.example.com';

Server _server({bool verified = true}) => Server(
  id: 'server-1',
  kind: ServerKind.emby,
  url: _primary,
  token: 'token',
  userId: 'user-1',
  userName: 'Alice',
  deviceId: 'device-1',
  routeOrder: const [_primary, _backup],
  manualRoutes: const [ServerRoutePreference(name: 'Backup', url: _backup)],
  verifiedRouteUrls: verified ? const [_backup] : const [],
);

void main() {
  test(
    'GET transport failures fail over to a verified same-server route',
    () async {
      final client = _RouteClient((request) {
        if (request.url.host == 'primary.example.com') {
          throw http.ClientException('offline', request.url);
        }
        return _itemsResponse();
      });
      final repository = MediaServerRepository(client: client);
      addTearDown(repository.dispose);

      final libraries = await repository.libraries(_server());

      expect(libraries, isEmpty);
      expect(client.hosts, ['primary.example.com', 'backup.example.com']);
    },
  );

  test('only explicitly retryable 5xx responses switch routes', () async {
    final client = _RouteClient(
      (request) => request.url.host == 'primary.example.com'
          ? http.Response('', 503)
          : _itemsResponse(),
    );
    final repository = MediaServerRepository(client: client);
    addTearDown(repository.dispose);

    await repository.libraries(_server());

    expect(client.hosts, ['primary.example.com', 'backup.example.com']);
  });

  for (final status in [401, 403, 404]) {
    test('HTTP $status never switches to another route', () async {
      final client = _RouteClient((_) => http.Response('', status));
      final repository = MediaServerRepository(client: client);
      addTearDown(repository.dispose);

      await expectLater(
        repository.libraries(_server()),
        throwsA(
          isA<MediaServerException>().having(
            (error) => error.statusCode,
            'statusCode',
            status,
          ),
        ),
      );

      expect(client.hosts, everyElement('primary.example.com'));
    });
  }

  test('429 observes Retry-After without replaying on another route', () async {
    final client = _RouteClient(
      (_) => http.Response('', 429, headers: const {'retry-after': '60'}),
    );
    final repository = MediaServerRepository(client: client);
    addTearDown(repository.dispose);

    await expectLater(
      repository.libraries(_server()),
      throwsA(
        isA<MediaServerException>()
            .having((error) => error.statusCode, 'statusCode', 429)
            .having(
              (error) => error.retryAfter,
              'retryAfter',
              const Duration(seconds: 60),
            ),
      ),
    );
    await expectLater(
      repository.libraries(_server()),
      throwsA(isA<MediaServerException>()),
    );

    expect(client.hosts, ['primary.example.com']);
  });

  test('unverified manual routes are never automatic candidates', () async {
    final client = _RouteClient((request) {
      throw http.ClientException('offline', request.url);
    });
    final repository = MediaServerRepository(client: client);
    addTearDown(repository.dispose);

    await expectLater(
      repository.libraries(_server(verified: false)),
      throwsA(isA<MediaServerException>()),
    );

    expect(client.hosts, ['primary.example.com']);
  });

  test(
    'an unverified restored origin URL is not an automatic candidate',
    () async {
      final client = _RouteClient((request) {
        throw http.ClientException('offline', request.url);
      });
      final repository = MediaServerRepository(client: client);
      addTearDown(repository.dispose);
      final restored = _server(
        verified: false,
      ).copyWith(originUrl: 'https://unverified-origin.example.com');

      await expectLater(
        repository.libraries(restored),
        throwsA(isA<MediaServerException>()),
      );

      expect(client.hosts, ['primary.example.com']);
    },
  );

  test(
    'a failed route cools down and the verified route remains preferred',
    () async {
      final client = _RouteClient((request) {
        if (request.url.host == 'primary.example.com') {
          throw http.ClientException('offline', request.url);
        }
        return _itemsResponse();
      });
      final repository = MediaServerRepository(client: client);
      addTearDown(repository.dispose);

      await repository.libraries(_server());
      await repository.libraries(_server());

      expect(client.hosts, [
        'primary.example.com',
        'backup.example.com',
        'backup.example.com',
      ]);
    },
  );

  test(
    'changing URL or credentials aborts every old-session request',
    () async {
      final client = _SessionSwitchClient();
      final repository = MediaServerRepository(client: client);
      addTearDown(repository.dispose);
      final oldServer = _server(verified: false);
      final newServer = Server(
        id: oldServer.id,
        kind: oldServer.kind,
        url: 'https://new.example.com',
        token: 'new-token',
        userId: oldServer.userId,
        userName: oldServer.userName,
        deviceId: oldServer.deviceId,
      );

      final oldRequest = repository.libraries(oldServer);
      final oldRequestResult = expectLater(
        oldRequest,
        throwsA(isA<http.RequestAbortedException>()),
      );
      await client.oldRequestStarted.future;
      final current = await repository.libraries(newServer);

      expect(current, isEmpty);
      await oldRequestResult;
      expect(client.oldRequestAborted, isTrue);
    },
  );
}

class _RouteClient extends http.BaseClient {
  _RouteClient(this._respond);

  final http.Response Function(http.BaseRequest request) _respond;
  final List<String> hosts = [];

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    hosts.add(request.url.host);
    final response = _respond(request);
    return http.StreamedResponse(
      Stream.value(response.bodyBytes),
      response.statusCode,
      headers: response.headers,
    );
  }
}

http.Response _itemsResponse() => http.Response(
  jsonEncode({'Items': const [], 'TotalRecordCount': 0}),
  200,
  headers: const {'content-type': 'application/json'},
);

class _SessionSwitchClient extends http.BaseClient {
  final oldRequestStarted = Completer<void>();
  var oldRequestAborted = false;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    if (request.url.host == 'primary.example.com') {
      final abortTrigger = (request as http.AbortableRequest).abortTrigger;
      oldRequestStarted.complete();
      await abortTrigger;
      oldRequestAborted = true;
      throw http.RequestAbortedException(request.url);
    }
    final response = _itemsResponse();
    return http.StreamedResponse(
      Stream.value(response.bodyBytes),
      response.statusCode,
      headers: response.headers,
    );
  }
}
