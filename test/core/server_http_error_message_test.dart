import 'package:cove_player/core/network/server_http_error_message.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('maps common Emby failures to concise user-facing messages', () {
    expect(serverHttpErrorMessage(401), '登录已失效，请重新登录');
    expect(serverHttpErrorMessage(404), '资源不存在，请检查地址或刷新缓存');
    expect(serverHttpErrorMessage(503), '网关或上游服务暂时不可用，请稍后重试');
  });

  test('maps Cloudflare failures without exposing a raw status code', () {
    expect(serverHttpErrorMessage(522), '源站连接或响应超时，请稍后重试');
    expect(serverHttpErrorMessage(418), '服务器请求失败，请稍后重试');
  });
}
