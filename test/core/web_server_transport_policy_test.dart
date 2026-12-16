import 'package:cove_player/features/servers/server_authenticator.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

void main() {
  test('browser login identifies CORS-like transport failures', () {
    final message = serverAuthenticationTransportMessage(
      http.ClientException('XMLHttpRequest error: Failed to fetch'),
      web: true,
    );

    expect(message, contains('CORS'));
    expect(message, contains('HTTPS'));
  });

  test('native login retains the existing network guidance', () {
    expect(
      serverAuthenticationTransportMessage(
        http.ClientException('connection refused'),
        web: false,
      ),
      '无法连接服务器，请检查网络后重试。',
    );
  });
}
