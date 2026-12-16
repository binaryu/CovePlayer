import 'dart:async';

import 'package:cove_player/core/storage/session_store.dart';
import 'package:cove_player/features/servers/server.dart';
import 'package:cove_player/features/servers/server_authenticator.dart';
import 'package:cove_player/features/servers/session_controller.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

const _server = Server(
  id: 'server-1',
  kind: ServerKind.emby,
  url: 'https://emby.example.com',
  token: 'token',
  userId: 'user-1',
  userName: 'Alice',
  deviceId: 'device-1',
);

const _secondServer = Server(
  id: 'server-2',
  kind: ServerKind.jellyfin,
  url: 'https://jellyfin.example.com',
  token: 'token-2',
  userId: 'user-2',
  userName: 'Bob',
  deviceId: 'device-2',
);

void main() {
  test('startup health checks replace cached server status', () async {
    final authenticator = _Authenticator()..shouldFail = true;
    final store = _Store()..servers = [_server];
    final controller = SessionController(store, authenticator);
    addTearDown(controller.dispose);

    await controller.restore();
    await Future<void>.delayed(Duration.zero);

    expect(controller.serverReachability(_server), isFalse);
  });

  test('server reordering persists the new media library order', () async {
    final store = _Store();
    final controller = SessionController(store, _Authenticator());
    addTearDown(controller.dispose);

    await controller.restoreServers([_server, _secondServer]);
    await controller.reorderServers(
      sourceId: _server.id,
      targetId: _secondServer.id,
    );

    expect(controller.servers.map((server) => server.id), [
      _secondServer.id,
      _server.id,
    ]);
    expect(store.servers.map((server) => server.id), [
      _secondServer.id,
      _server.id,
    ]);
  });

  test(
    'a failed reauthentication marks the server unreachable until success',
    () async {
      final authenticator = _Authenticator();
      final controller = SessionController(_Store(), authenticator);
      addTearDown(controller.dispose);
      await controller.restoreServers([_server]);

      expect(controller.isServerReachable(_server), isTrue);

      authenticator.shouldFail = true;
      await expectLater(
        controller.refresh(_server),
        throwsA(isA<ServerAuthenticationException>()),
      );
      expect(controller.isServerReachable(_server), isFalse);

      authenticator.shouldFail = false;
      await controller.refresh(_server);
      expect(controller.isServerReachable(_server), isTrue);
    },
  );

  test(
    'a disposed controller discards a pending startup health check',
    () async {
      final authenticator = _PendingAuthenticator();
      final controller = SessionController(
        _Store()..servers = [_server],
        authenticator,
      );

      await controller.restore();
      await authenticator.started.future;
      controller.dispose();
      authenticator.complete();
      await Future<void>.delayed(Duration.zero);
    },
  );

  test('changing a route aborts a pending startup health check', () async {
    final authenticator = _PendingAuthenticator();
    final controller = SessionController(
      _Store()..servers = [_server],
      authenticator,
    );
    addTearDown(controller.dispose);

    await controller.restore();
    await authenticator.started.future;
    await controller.updateServerRoute(
      _server,
      url: 'https://backup.example.com',
      routeName: '备用线路',
    );

    await authenticator.aborted.future;
    expect(controller.activeServer?.url, 'https://backup.example.com');
    expect(
      controller.activeServer?.verifiedRouteUrls,
      unorderedEquals([_server.url, 'https://backup.example.com']),
    );
  });
}

class _Store extends SessionStore {
  List<Server> servers = const [];

  @override
  Future<StoredServerSession> readSession() async =>
      StoredServerSession(servers: servers, activeServerId: null);

  @override
  Future<void> writeServers(List<Server> value) async {
    servers = value;
  }

  @override
  Future<String?> readActiveServerId() async => null;

  @override
  Future<void> writeActiveServerId(String id) async {}
}

class _Authenticator extends ServerAuthenticator {
  var shouldFail = false;

  @override
  Future<Server> refresh(Server server, {Future<void>? abortTrigger}) async {
    if (shouldFail) {
      throw const ServerAuthenticationException('刷新失败：HTTP 404');
    }
    return server;
  }

  @override
  Future<String?> discoverEmyaBasePath(
    Server server, {
    Future<void>? abortTrigger,
  }) async => null;

  @override
  Future<String?> serverName(
    Server server, {
    Future<void>? abortTrigger,
  }) async => null;
}

class _PendingAuthenticator extends _Authenticator {
  final started = Completer<void>();
  final aborted = Completer<void>();
  final _result = Completer<Server>();

  void complete() => _result.complete(_server);

  @override
  Future<Server> refresh(Server server, {Future<void>? abortTrigger}) {
    started.complete();
    if (abortTrigger == null) return _result.future;
    return Future.any([
      _result.future,
      abortTrigger.then((_) {
        if (!aborted.isCompleted) aborted.complete();
        throw http.RequestAbortedException(
          Uri.parse('https://emby.example.com'),
        );
      }),
    ]);
  }
}
