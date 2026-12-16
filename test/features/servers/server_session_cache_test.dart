import 'package:cove_player/features/servers/server.dart';
import 'package:cove_player/features/servers/server_session_cache.dart';
import 'package:flutter_test/flutter_test.dart';

const _server = Server(
  id: 'server-1',
  kind: ServerKind.emby,
  url: 'https://emby.example.com',
  token: 'token',
  userId: 'user-1',
  userName: 'Alice',
  deviceId: 'device-1',
);

void main() {
  test('invalidating a session clears its verified API base', () {
    final cache = ServerSessionCache();
    cache.rememberApiBase(_server, '${_server.url}/emby');
    final revision = cache.revisionFor(_server);

    cache.invalidateSession(_server);

    expect(cache.apiBaseFor(_server), isNull);
    expect(cache.revisionFor(_server), revision + 1);
  });

  test('download policy invalidation keeps a verified API base', () {
    final cache = ServerSessionCache();
    cache.rememberApiBase(_server, '${_server.url}/emby');

    cache.invalidateDownloadPolicy(_server);

    expect(cache.apiBaseFor(_server), '${_server.url}/emby');
  });
}
