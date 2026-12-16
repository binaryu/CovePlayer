import 'dart:convert';
import 'dart:async';

import 'package:cove_player/core/storage/session_store.dart';
import 'package:cove_player/features/servers/server.dart';
import 'package:cove_player/features/servers/server_authenticator.dart';
import 'package:cove_player/features/servers/session_controller.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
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
  setUp(() {
    FlutterSecureStorage.setMockInitialValues({
      'servers': Server.encodeList([_rootEmya]),
      'active_server_id': _rootEmya.id,
    });
  });

  test('persists a detail-verified Emya /emby API base', () async {
    final store = SessionStore();
    final controller = SessionController(store, ServerAuthenticator());
    addTearDown(controller.dispose);
    await controller.restore();

    final resolved = await controller.resolveEmyaBasePath(
      _rootEmya,
      'https://emya.example.com/emby',
    );

    expect(resolved.url, 'https://emya.example.com/emby');
    expect(controller.activeServer?.url, resolved.url);
    expect((await store.readServers()).single.url, resolved.url);
  });

  test('does not replace a root session for an unverified path', () async {
    final store = SessionStore();
    final controller = SessionController(store, ServerAuthenticator());
    addTearDown(controller.dispose);
    await controller.restore();

    final root = await controller.resolveEmyaBasePath(
      _rootEmya,
      'https://emya.example.com/other',
    );
    expect(root.url, _rootEmya.url);
    expect((await store.readServers()).single.url, _rootEmya.url);
  });

  test(
    'restore discovers and persists the Emya /emby base for old sessions',
    () async {
      final client = _RestoreEmyaClient();
      final store = SessionStore();
      final controller = SessionController(
        store,
        ServerAuthenticator(client: client),
      );
      addTearDown(controller.dispose);

      await controller.restore();

      expect(controller.activeServer?.url, 'https://emya.example.com/emby');
      expect(
        (await store.readServers()).single.url,
        'https://emya.example.com/emby',
      );
      expect(client.paths.take(2), [
        '/System/Info/Public',
        '/emby/System/Info/Public',
      ]);
    },
  );

  test('restore keeps a working ordinary Emby root unchanged', () async {
    final client = _RestorePlainEmbyClient();
    final store = SessionStore();
    final controller = SessionController(
      store,
      ServerAuthenticator(client: client),
    );
    addTearDown(controller.dispose);

    await controller.restore();

    expect(controller.activeServer?.url, _rootEmya.url);
    expect(client.paths.first, '/System/Info/Public');
  });

  test(
    'restore detects an HTML root response without a content-type header',
    () async {
      final client = _RestoreHtmlEmyaClient();
      final store = SessionStore();
      final controller = SessionController(
        store,
        ServerAuthenticator(client: client),
      );
      addTearDown(controller.dispose);

      await controller.restore();

      expect(controller.activeServer?.url, 'https://emya.example.com/emby');
      expect(client.paths.take(2), [
        '/System/Info/Public',
        '/emby/System/Info/Public',
      ]);
    },
  );

  test(
    'restore exposes saved servers before a network refresh completes',
    () async {
      final client = _PendingRestoreClient();
      final controller = SessionController(
        SessionStore(),
        ServerAuthenticator(client: client),
      );
      addTearDown(controller.dispose);

      final restoring = controller.restore();
      await client.requestStarted.future;

      expect(controller.isLoading, isFalse);
      expect(controller.servers.map((server) => server.id), [_rootEmya.id]);
      expect(controller.activeServer?.id, _rootEmya.id);

      client.complete();
      await restoring;
    },
  );

  test(
    'restore discards an old result after the same id changes route',
    () async {
      final client = _PendingDiscoveryClient();
      final store = SessionStore();
      final controller = SessionController(
        store,
        ServerAuthenticator(client: client),
      );
      addTearDown(controller.dispose);

      final restoring = controller.restore();
      await client.requestStarted.future;
      await controller.updateServerRoute(
        _rootEmya,
        url: 'https://route.example.com',
        routeName: '备用线路',
        originUrl: _rootEmya.originUrl,
      );
      client.completeRootDiscovery();
      await restoring;

      expect(controller.activeServer?.url, 'https://route.example.com');
      expect(
        (await store.readServers()).single.url,
        'https://route.example.com',
      );
    },
  );
}

class _PendingDiscoveryClient extends http.BaseClient {
  final requestStarted = Completer<void>();
  final _response = Completer<http.StreamedResponse>();

  void completeRootDiscovery() {
    _response.complete(http.StreamedResponse(Stream.value(const <int>[]), 404));
  }

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) {
    if (!requestStarted.isCompleted) requestStarted.complete();
    if (request.url.path == '/System/Info/Public') return _response.future;
    return Future.value(
      http.StreamedResponse(
        Stream.value(utf8.encode(jsonEncode({'ProductName': 'Emya'}))),
        200,
        headers: const {'content-type': 'application/json'},
      ),
    );
  }
}

class _RestoreEmyaClient extends http.BaseClient {
  final paths = <String>[];

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final copy = request as http.Request;
    paths.add(copy.url.path);
    if (copy.url.path == '/System/Info/Public') {
      return http.StreamedResponse(Stream.value(const <int>[]), 404);
    }
    return http.StreamedResponse(
      Stream.value(utf8.encode(jsonEncode({'ProductName': 'Emya Server'}))),
      200,
      headers: const {'content-type': 'application/json'},
    );
  }
}

class _RestorePlainEmbyClient extends http.BaseClient {
  final paths = <String>[];

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final copy = request as http.Request;
    paths.add(copy.url.path);
    return http.StreamedResponse(
      Stream.value(utf8.encode(jsonEncode({'ProductName': 'Emby Server'}))),
      200,
      headers: const {'content-type': 'application/json'},
    );
  }
}

class _RestoreHtmlEmyaClient extends http.BaseClient {
  final paths = <String>[];

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final copy = request as http.Request;
    paths.add(copy.url.path);
    if (copy.url.path == '/System/Info/Public') {
      return http.StreamedResponse(
        Stream.value(utf8.encode('<html></html>')),
        200,
      );
    }
    return http.StreamedResponse(
      Stream.value(utf8.encode(jsonEncode({'ProductName': 'Emya Server'}))),
      200,
      headers: const {'content-type': 'application/json'},
    );
  }
}

class _PendingRestoreClient extends http.BaseClient {
  final requestStarted = Completer<void>();
  final _response = Completer<http.StreamedResponse>();

  void complete() {
    _response.complete(
      http.StreamedResponse(
        Stream.value(utf8.encode(jsonEncode({'ProductName': 'Emby Server'}))),
        200,
        headers: const {'content-type': 'application/json'},
      ),
    );
  }

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) {
    requestStarted.complete();
    return _response.future;
  }
}
