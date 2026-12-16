import 'package:cove_player/core/network/cove_user_agent.dart';
import 'package:cove_player/features/servers/server.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('replaces every case variant of a caller supplied User-Agent', () {
    expect(
      withCovePlayerUserAgent(const {
        'Authorization': 'token',
        'user-agent': 'Provider/2.0',
        'USER-AGENT': 'Hills/1.6.1',
      }),
      {'Authorization': 'token', 'User-Agent': covePlayerUserAgent},
    );
  });

  test('standard server requests expose the CovePlayer identity', () {
    const server = Server(
      id: 'server',
      kind: ServerKind.emby,
      url: 'https://emby.example.com',
      token: 'token',
      userId: 'user',
      userName: 'User',
      deviceId: 'device',
    );

    expect(
      mediaServerAuthorizationHeaders(server)['User-Agent'],
      covePlayerUserAgent,
    );
  });
}
