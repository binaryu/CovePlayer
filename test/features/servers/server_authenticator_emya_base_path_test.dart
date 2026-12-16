import 'dart:convert';

import 'package:cove_player/features/servers/server.dart';
import 'package:cove_player/features/servers/server_authenticator.dart';
import 'package:cove_player/features/servers/server_session_cache.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

const _rootEmya = Server(
  id: 'emya',
  kind: ServerKind.emby,
  url: 'https://emya.example.com',
  token: 'token',
  userId: 'user-1',
  userName: 'Cove',
  deviceId: 'device-1',
  serverName: 'Emya',
);

void main() {
  test(
    'login retries an HTML root response without a content-type header',
    () async {
      final client = _HtmlLoginEmyaClient();
      final authenticator = ServerAuthenticator(client: client);
      addTearDown(authenticator.dispose);

      final server = await authenticator.login(
        kind: ServerKind.emby,
        serverUrl: _rootEmya.url,
        username: 'Cove',
        password: 'password',
      );

      expect(server.url, 'https://emya.example.com/emby');
      expect(client.paths, [
        '/Users/AuthenticateByName',
        '/emby/Users/AuthenticateByName',
        '/emby/System/Info/Public',
      ]);
    },
  );

  test('login retries a redirect response below /emby', () async {
    final client = _RedirectLoginEmyaClient();
    final authenticator = ServerAuthenticator(client: client);
    addTearDown(authenticator.dispose);

    final server = await authenticator.login(
      kind: ServerKind.emby,
      serverUrl: _rootEmya.url,
      username: 'Cove',
      password: 'password',
    );

    expect(server.url, 'https://emya.example.com/emby');
    expect(client.paths, [
      '/Users/AuthenticateByName',
      '/emby/Users/AuthenticateByName',
      '/emby/System/Info/Public',
    ]);
  });

  test('refresh persists the verified Emya API base', () async {
    final client = _EmyaMaintenanceClient();
    final authenticator = ServerAuthenticator(client: client);
    addTearDown(authenticator.dispose);

    final refreshed = await authenticator.refresh(_rootEmya);

    expect(refreshed.url, 'https://emya.example.com/emby');
    expect(refreshed.userName, 'Cove refreshed');
    expect(refreshed.serverName, 'Emya');
    expect(client.paths, [
      '/Users/user-1',
      '/emby/Users/user-1',
      '/emby/System/Info/Public',
    ]);
  });

  test(
    'password change retries an old Emya root session below /emby',
    () async {
      final client = _EmyaMaintenanceClient();
      final authenticator = ServerAuthenticator(client: client);
      addTearDown(authenticator.dispose);

      await authenticator.changePassword(
        _rootEmya,
        currentPassword: 'old-password',
        newPassword: 'new-password',
      );

      expect(client.paths, [
        '/Users/user-1/Password',
        '/emby/Users/user-1/Password',
      ]);
    },
  );

  test(
    'server name lookup retries an old Emya root session below /emby',
    () async {
      final client = _EmyaMaintenanceClient();
      final authenticator = ServerAuthenticator(client: client);
      addTearDown(authenticator.dispose);

      expect(await authenticator.serverName(_rootEmya), 'Emya refreshed');
      expect(client.paths, ['/System/Info/Public', '/emby/System/Info/Public']);
    },
  );

  test('login timeout aborts the underlying authentication request', () async {
    final client = _AbortWaitingAuthenticationClient();
    final authenticator = ServerAuthenticator(
      client: client,
      requestTimeout: const Duration(milliseconds: 10),
    );
    addTearDown(authenticator.dispose);

    await expectLater(
      authenticator.login(
        kind: ServerKind.emby,
        serverUrl: _rootEmya.url,
        username: 'Cove',
        password: 'password',
      ),
      throwsA(
        isA<ServerAuthenticationException>().having(
          (error) => error.message,
          'message',
          '服务器响应超时，请检查网络后重试。',
        ),
      ),
    );
    expect(client.aborted, isTrue);
  });

  test('authenticator disposal does not close an injected client', () {
    final client = _CloseTrackingAuthenticationClient();
    final authenticator = ServerAuthenticator(client: client);

    authenticator.dispose();

    expect(client.closed, isFalse);
    client.close();
  });

  test(
    'a stale cached /emby base returns the successful root server',
    () async {
      final cache = ServerSessionCache();
      cache.rememberApiBase(_rootEmya, '${_rootEmya.url}/emby');
      final client = _CachedBaseMovedToRootClient();
      final authenticator = ServerAuthenticator(
        client: client,
        sessionCache: cache,
      );
      addTearDown(authenticator.dispose);

      final refreshed = await authenticator.refresh(_rootEmya);

      expect(refreshed.url, _rootEmya.url);
      expect(refreshed.userName, 'Cove root');
      expect(client.paths.take(2), ['/emby/Users/user-1', '/Users/user-1']);
    },
  );
}

class _CachedBaseMovedToRootClient extends http.BaseClient {
  final paths = <String>[];

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    paths.add(request.url.path);
    if (request.url.path.startsWith('/emby/')) {
      return http.StreamedResponse(Stream.value(const <int>[]), 404);
    }
    final body = request.url.path == '/Users/user-1'
        ? jsonEncode({'Name': 'Cove root'})
        : jsonEncode({'ServerName': 'Root Emby'});
    return http.StreamedResponse(
      Stream.value(utf8.encode(body)),
      200,
      headers: const {'content-type': 'application/json'},
    );
  }
}

class _AbortWaitingAuthenticationClient extends http.BaseClient {
  var aborted = false;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final abortTrigger = (request as http.AbortableRequest).abortTrigger;
    await abortTrigger;
    aborted = true;
    throw http.RequestAbortedException(request.url);
  }
}

class _CloseTrackingAuthenticationClient extends http.BaseClient {
  var closed = false;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) {
    throw UnimplementedError();
  }

  @override
  void close() => closed = true;
}

class _EmyaMaintenanceClient extends http.BaseClient {
  final paths = <String>[];

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final copy = request as http.Request;
    final path = copy.url.path;
    paths.add(path);
    if (!path.startsWith('/emby/')) {
      return http.StreamedResponse(Stream.value(const <int>[]), 404);
    }
    final body = switch (path) {
      '/emby/Users/user-1' => jsonEncode({'Name': 'Cove refreshed'}),
      '/emby/System/Info/Public' => jsonEncode({
        'ServerName': 'Emya refreshed',
      }),
      _ => '',
    };
    return http.StreamedResponse(
      Stream.value(utf8.encode(body)),
      path.endsWith('/Password') ? 204 : 200,
      headers: const {'content-type': 'application/json'},
    );
  }
}

class _HtmlLoginEmyaClient extends http.BaseClient {
  final paths = <String>[];

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final copy = request as http.Request;
    final path = copy.url.path;
    paths.add(path);
    if (path == '/Users/AuthenticateByName') {
      return http.StreamedResponse(
        Stream.value(utf8.encode('<html></html>')),
        200,
      );
    }
    final body = path == '/emby/Users/AuthenticateByName'
        ? jsonEncode({
            'AccessToken': 'token',
            'User': {'Id': 'user-1', 'Name': 'Cove'},
          })
        : jsonEncode({'ProductName': 'Emya Server'});
    return http.StreamedResponse(
      Stream.value(utf8.encode(body)),
      200,
      headers: const {'content-type': 'application/json'},
    );
  }
}

class _RedirectLoginEmyaClient extends http.BaseClient {
  final paths = <String>[];

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final copy = request as http.Request;
    final path = copy.url.path;
    paths.add(path);
    if (path == '/Users/AuthenticateByName') {
      return http.StreamedResponse(
        Stream.value(const <int>[]),
        307,
        headers: const {'location': '/emby/Users/AuthenticateByName'},
      );
    }
    final body = path == '/emby/Users/AuthenticateByName'
        ? jsonEncode({
            'AccessToken': 'token',
            'User': {'Id': 'user-1', 'Name': 'Cove'},
          })
        : jsonEncode({'ProductName': 'Emya Server'});
    return http.StreamedResponse(
      Stream.value(utf8.encode(body)),
      200,
      headers: const {'content-type': 'application/json'},
    );
  }
}
