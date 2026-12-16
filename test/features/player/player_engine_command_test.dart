import 'dart:io';

import 'package:cove_player/player/media3_video.dart';
import 'package:cove_player/player/player_engine.dart';
import 'package:cove_player/player/placeholder_player_engine.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('engine capabilities expose only the commands used by the page', () {
    const media3 = PlayerCapabilities.media3();
    const mpv = PlayerCapabilities.mpv();

    expect(media3.supportsFrameStep, isFalse);
    expect(media3.supportsExternalAudio, isFalse);
    expect(mpv.supportsFrameStep, isTrue);
    expect(mpv.supportsExternalAudio, isTrue);
    expect(PlayerCapabilities.forEngine(PlayerEngineType.media3), media3);
    expect(PlayerCapabilities.forEngine(PlayerEngineType.mpv), mpv);
  });

  test(
    'external audio identity deduplicates URIs without losing selection',
    () {
      final first = PlayerAudioTrack(
        url: Uri.parse('file:///Movie.en.mka'),
        label: 'English',
      );
      final selectedDuplicate = PlayerAudioTrack(
        url: Uri.parse('file:///Movie.en.mka'),
        label: 'English preferred',
        selectedByDefault: true,
      );
      final second = PlayerAudioTrack(
        url: Uri.parse('file:///Movie.ja.mka'),
        label: 'Japanese',
      );

      final result = deduplicatePlayerAudioTracks([
        first,
        selectedDuplicate,
        second,
      ]);

      expect(result, hasLength(2));
      expect(result.first.label, 'English preferred');
      expect(result.first.selectedByDefault, isTrue);
      expect(result.last, same(second));

      const failureA = PlayerAudioTrackFailure(
        label: 'English',
        message: 'failed',
        sourceKey: 'sidecar-a',
      );
      const failureB = PlayerAudioTrackFailure(
        label: 'English',
        message: 'failed',
        sourceKey: 'sidecar-b',
      );
      expect(
        playerAudioTrackFailureIdentity(failureA),
        isNot(playerAudioTrackFailureIdentity(failureB)),
      );
    },
  );

  test(
    'placeholder command executor rejects unsupported optional commands',
    () async {
      final media3 = PlaceholderPlayerEngine(PlayerEngineType.media3);
      final mpv = PlaceholderPlayerEngine(PlayerEngineType.mpv);
      addTearDown(media3.dispose);
      addTearDown(mpv.dispose);

      await expectLater(
        media3.commands.execute(PlayerCommand.frameStep),
        throwsUnsupportedError,
      );
      await expectLater(
        media3.commands.execute(PlayerCommand.addExternalAudio),
        throwsUnsupportedError,
      );
      await mpv.commands.execute(PlayerCommand.frameStep);
      await mpv.commands.execute(PlayerCommand.addExternalAudio);
    },
  );

  test(
    'Media3 command executor forwards supported commands to its channel',
    () async {
      final calls = <MethodCall>[];
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(Media3Video.control, (call) async {
        calls.add(call);
        if (call.method == 'addSubtitle') return true;
        return null;
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(Media3Video.control, null),
      );

      const controller = Media3VideoController();
      await controller.execute(
        PlayerCommand.setSpeed,
        arguments: {'speed': 1.25},
      );
      await controller.execute(
        PlayerCommand.selectTrack,
        arguments: {'type': 'audio', 'id': 'audio-1'},
      );
      await controller.execute(
        PlayerCommand.addSubtitle,
        arguments: {
          'url': 'file:///subtitle.srt',
          'label': '中文',
          'selectedByDefault': true,
        },
      );

      expect(calls.map((call) => call.method), [
        'setSpeed',
        'selectTrack',
        'addSubtitle',
      ]);
      expect(calls.first.arguments, {'speed': 1.25});
      expect(calls[1].arguments, {'type': 'audio', 'id': 'audio-1'});

      await expectLater(
        controller.execute(PlayerCommand.frameStep),
        throwsUnsupportedError,
      );
      await expectLater(
        controller.execute(PlayerCommand.addExternalAudio),
        throwsUnsupportedError,
      );
    },
  );

  test('page routes precision controls through capability-aware commands', () {
    final page = File(
      'lib/features/player/player_page.dart',
    ).readAsStringSync();
    final mpv = File('lib/player/mpv_video.dart').readAsStringSync();
    final media3 = File('lib/player/media3_video.dart').readAsStringSync();

    expect(page, contains('_playerCapabilities.supportsFrameStep'));
    expect(page, contains('PlayerCommand.frameStep'));
    expect(page, contains('PlayerCommand.addExternalAudio'));
    expect(mpv, contains("backward ? 'frame-back-step' : 'frame-step'"));
    expect(mpv, contains('PlayerCommand.addExternalAudio => addAudioTrack'));
    expect(media3, contains('Media3 does not support frame stepping.'));
    expect(media3, contains('Media3 does not support external audio.'));
  });
}
