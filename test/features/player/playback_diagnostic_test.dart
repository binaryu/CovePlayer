import 'package:cove_player/features/player/playback_diagnostic.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('playback diagnostics redact stream URLs and credentials', () {
    final diagnostic = PlaybackDiagnostic.capture(
      engine: 'MPV',
      playMethod: 'DirectStream',
      category: 'network',
      failureStage: 'source-open',
      occurredAt: DateTime.utc(2026, 8, 4, 12),
      message:
          'tcp failed for https://media.example.com/Videos/1?api_key=secret&token=again; X-Emby-Token: header-secret',
    );

    expect(diagnostic.message, contains('tcp failed for <redacted>'));
    expect(diagnostic.message, contains('X-Emby-Token=<redacted>'));
    expect(diagnostic.toPlainText(), isNot(contains('media.example.com')));
    expect(diagnostic.toPlainText(), isNot(contains('secret')));
    expect(diagnostic.toPlainText(), contains('Engine: MPV'));
    expect(diagnostic.toPlainText(), contains('Category: network'));
    expect(diagnostic.toPlainText(), contains('Failure stage: source-open'));
  });

  test('blank diagnostic messages use a safe fallback', () {
    final diagnostic = PlaybackDiagnostic.capture(
      engine: 'Media3',
      playMethod: 'DirectPlay',
      message: '  ',
    );

    expect(diagnostic.message, 'Unknown playback error');
  });

  test('diagnostics redact bearer and basic credentials outside a URL', () {
    final diagnostic = PlaybackDiagnostic.capture(
      engine: 'MPV',
      playMethod: 'DirectStream',
      category: 'Authorization: Basic c2VjcmV0',
      message:
          'Authorization: Basic c2VjcmV0; Bearer session-secret; "token": "json-secret"',
    );

    expect(diagnostic.message, contains('Authorization=<redacted>'));
    expect(diagnostic.message, contains('Bearer <redacted>'));
    expect(diagnostic.message, contains('token=<redacted>'));
    expect(diagnostic.toPlainText(), isNot(contains('c2VjcmV0')));
    expect(diagnostic.toPlainText(), isNot(contains('session-secret')));
    expect(diagnostic.toPlainText(), isNot(contains('json-secret')));
  });

  test('diagnostics redact current-session titles and server values', () {
    final diagnostic = PlaybackDiagnostic.capture(
      engine: 'Media3',
      playMethod: 'DirectPlay',
      category: 'decoder',
      message:
          'Could not open Private Film on https://emby.example.com because token=session-secret',
      sensitiveValues: const [
        'Private Film',
        'https://emby.example.com',
        'session-secret',
      ],
    );

    expect(diagnostic.message, isNot(contains('Private Film')));
    expect(diagnostic.message, isNot(contains('emby.example.com')));
    expect(diagnostic.message, isNot(contains('session-secret')));
  });

  test('diagnostics redact URI authorities and cookie credentials', () {
    const authority = '2001:db8::42';
    const provider = 'media.cove.example';
    final diagnostic = PlaybackDiagnostic.capture(
      engine: 'MPV',
      playMethod: 'DirectStream',
      message:
          'Could not open [$authority]:8554 or $provider; rtsp://user:pass@[$authority]:8554/video; content://$provider/private/1; Cookie: SID=cookie-secret; theme=dark',
      sensitiveValues: const [
        'rtsp://user:pass@[2001:db8::42]:8554/video',
        'content://media.cove.example/private/1',
      ],
    );

    expect(diagnostic.message, isNot(contains(authority)));
    expect(diagnostic.message, isNot(contains(provider)));
    expect(diagnostic.message, isNot(contains('cookie-secret')));
    expect(diagnostic.message, contains('Cookie=<redacted>'));
  });

  test('diagnostics redact cookie values written with an equals sign', () {
    final diagnostic = PlaybackDiagnostic.capture(
      engine: 'Media3',
      playMethod: 'DirectPlay',
      message: 'Cookie=SID=cookie-equals-secret; theme=dark',
    );

    expect(diagnostic.message, contains('Cookie=<redacted>'));
    expect(diagnostic.toPlainText(), isNot(contains('cookie-equals-secret')));
  });

  test('diagnostic messages have a bounded retained length', () {
    final diagnostic = PlaybackDiagnostic.capture(
      engine: 'Media3',
      playMethod: 'DirectPlay',
      message: 'x' * (PlaybackDiagnostic.maximumMessageLength + 64),
    );

    expect(diagnostic.message.length, PlaybackDiagnostic.maximumMessageLength);
    expect(diagnostic.message, endsWith('...'));
  });
}
