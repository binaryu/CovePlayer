import 'package:cove_player/features/player/web_playback_policy.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('browser drops standard server headers when api_key is in the URL', () {
    final decision = WebPlaybackPolicy.decide(
      source: Uri.parse('https://emby.example/Videos/1/stream?api_key=token'),
      headers: const {
        'Authorization': 'MediaBrowser Client="CovePlayer"',
        'X-Emby-Token': 'token',
      },
      web: true,
    );

    expect(decision.isAllowed, isTrue);
    expect(decision.headers, isEmpty);
  });

  test(
    'browser rejects provider headers instead of passing them to media_kit',
    () {
      final decision = WebPlaybackPolicy.decide(
        source: Uri.parse('https://provider.example/video'),
        headers: const {'X-Provider-Signature': 'signed'},
        web: true,
      );

      expect(decision.isAllowed, isFalse);
      expect(decision.message, contains('CORS'));
    },
  );

  test('browser rejects desktop local paths', () {
    final decision = WebPlaybackPolicy.decide(
      source: Uri.parse('file:///Movies/movie.mkv'),
      headers: const {},
      web: true,
    );

    expect(decision.isAllowed, isFalse);
    expect(decision.message, contains('file://'));
  });

  test('browser drops the app-managed User-Agent header', () {
    final decision = WebPlaybackPolicy.decide(
      source: Uri.parse('https://emby.example/Videos/1/stream'),
      headers: const {'User-Agent': 'CovePlayer/0.1'},
      web: true,
    );

    expect(decision.isAllowed, isTrue);
    expect(decision.headers, isEmpty);
  });

  test('native runtimes preserve request headers', () {
    final decision = WebPlaybackPolicy.decide(
      source: Uri.parse('http://server/video'),
      headers: const {'X-Provider-Signature': 'signed'},
      web: false,
    );

    expect(decision.headers, {'X-Provider-Signature': 'signed'});
  });

  test('browser maps unsupported media errors to an explicit format hint', () {
    expect(
      WebPlaybackPolicy.errorMessage(
        'NotSupportedError: MEDIA_ERR_SRC_NOT_SUPPORTED',
        web: true,
      ),
      contains('媒体格式'),
    );
  });

  test('browser maps fetch failures to the CORS and HTTPS boundary', () {
    final message = WebPlaybackPolicy.errorMessage(
      'ClientException: Failed to fetch',
      web: true,
    );

    expect(message, contains('CORS'));
    expect(message, contains('HTTPS'));
  });

  test('native playback errors retain their original detail', () {
    expect(
      WebPlaybackPolicy.errorMessage('decoder failed', web: false),
      'decoder failed',
    );
  });
}
