import 'package:cove_player/player/mpv_network_policy.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('MPV opening failures are concise and do not expose the media URL', () {
    expect(
      MpvNetworkPolicy.openFailureMessage(
        'Failed to open https://example.com/Videos/1?api_key=secret',
      ),
      '无法打开播放地址，请刷新后重试',
    );
  });

  test('MPV always identifies as CovePlayer', () {
    expect(MpvNetworkPolicy.userAgentFor(const {}), 'CovePlayer/0.1');
    expect(
      MpvNetworkPolicy.userAgentFor(const {'User-Agent': '  '}),
      'CovePlayer/0.1',
    );
    expect(
      MpvNetworkPolicy.userAgentFor(const {'User-Agent': 'Provider/2.0'}),
      'CovePlayer/0.1',
    );
  });

  test('MPV opening failures distinguish actionable server responses', () {
    expect(
      MpvNetworkPolicy.openFailureMessage('HTTP error 401 Unauthorized'),
      '播放授权已失效，请重新登录后重试',
    );
    expect(
      MpvNetworkPolicy.openFailureMessage('HTTP error 404 Not Found'),
      '播放地址不存在，请刷新媒体信息后重试',
    );
    expect(
      MpvNetworkPolicy.openFailureMessage('tcp: ffurl_read returned -110'),
      '连接服务器超时，请检查网络后重试',
    );
  });

  test('MPV opening failures use the shared playback categories', () {
    final cases = <String, String>{
      'HTTP error 401 Unauthorized': 'authentication',
      'HTTP error 403 Forbidden': 'forbidden',
      'HTTP error 410 Gone': 'stream_expired',
      'HTTP error 429 Too Many Requests': 'server_busy',
      'HTTP error 503 Service Unavailable': 'server_unavailable',
      'tcp: ffurl_read returned 0xffffff92': 'network',
      'unrecognized format': 'decoder',
      'Failed to open https://example.com/video?api_key=secret': 'unknown',
    };

    for (final entry in cases.entries) {
      final failure = MpvNetworkPolicy.classifyOpenFailure(entry.key);
      expect(failure.category, entry.value, reason: entry.key);
      expect(failure.stage, isNotEmpty, reason: entry.key);
      expect(failure.message, isNot(contains('https://')));
      expect(failure.message, isNot(contains('api_key')));
    }
  });

  test('MPV distinguishes subtitle and server transcode failures', () {
    final subtitle = MpvNetworkPolicy.classifyOpenFailure(
      'libass: subtitle parse failed',
    );
    expect(subtitle.category, 'subtitle');
    expect(subtitle.stage, 'subtitle');

    final transcode = MpvNetworkPolicy.classifyOpenFailure(
      'HTTP error 503 Service Unavailable',
      playMethod: 'Transcode',
    );
    expect(transcode.category, 'transcode');
    expect(transcode.stage, 'server-transcode');
  });

  test('MPV recognizes external subtitle URL failures before HTTP mapping', () {
    final subtitle = MpvNetworkPolicy.classifyOpenFailure(
      'Failed to open https://example.com/subtitles/1.srt?api_key=secret',
    );
    expect(subtitle.category, 'subtitle');
    expect(subtitle.stage, 'subtitle');
  });

  test('MPV treats an early EOF as an interrupted stream', () {
    final direct = MpvNetworkPolicy.prematureStreamEnd(
      playMethod: 'DirectStream',
    );
    expect(direct.category, 'stream_ended');
    expect(direct.stage, 'stream-read');

    final transcode = MpvNetworkPolicy.prematureStreamEnd(
      playMethod: 'Transcode',
    );
    expect(transcode.stage, 'server-transcode');
  });

  test('MPV recognizes decoder fallback logs before a readiness timeout', () {
    for (final message in [
      'Could not open codec. MPV network media open timed out',
      'Decoder init failed. MPV network media open timed out',
      'Failed to recognize file format. MPV network media open timed out',
    ]) {
      expect(
        MpvNetworkPolicy.classifyOpenFailure(message).category,
        'decoder',
        reason: message,
      );
    }
  });

  test('MPV only renegotiates recoverable failures before media is ready', () {
    for (final error in [
      'Failed to open source',
      'Connection timed out',
      'HTTP error 503 Service Unavailable',
    ]) {
      expect(
        MpvNetworkPolicy.shouldRenegotiateBeforeReady(
          MpvNetworkPolicy.classifyOpenFailure(error),
        ),
        isTrue,
        reason: error,
      );
    }
    expect(
      MpvNetworkPolicy.shouldRenegotiateBeforeReady(
        MpvNetworkPolicy.classifyOpenFailure('Could not open codec'),
      ),
      isFalse,
    );
  });
}
