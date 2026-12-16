import 'dart:io';

import 'package:cove_player/features/player/playback_diagnostic.dart';
import 'package:cove_player/features/player/playback_inspector.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('support bundle has a fixed non-sensitive runtime shape', () {
    final diagnostics = PlaybackSessionDiagnostics(
      clock: () => DateTime.utc(2026, 8, 5, 12),
    );
    diagnostics.begin();
    diagnostics.recordEvent(PlaybackSessionEventKind.ready);
    diagnostics.recordDiagnostic(
      PlaybackDiagnostic.capture(
        engine: 'Media3',
        playMethod: 'DirectPlay',
        category: 'network',
        failureStage: 'source-open',
        message:
            'Private Film failed at https://emby.example.com/Videos/1?api_key=secret; Authorization: Bearer header-secret',
        sensitiveValues: const [
          'Private Film',
          'https://emby.example.com',
          'secret',
          'header-secret',
        ],
      ),
    );

    final text = diagnostics
        .buildBundle(
          const PlaybackInspectorSnapshot(
            engine: 'Media3',
            playMethod: 'DirectPlay',
            position: Duration(seconds: 12),
            duration: Duration(minutes: 42),
            bufferedPosition: Duration(seconds: 20),
            isPlaying: true,
            isBuffering: false,
            canSeek: true,
            videoCodec: 'avc1.640028 / video/avc',
            audioCodec: 'mp4a.40.2 / audio/mp4a-latm',
            videoWidth: 1920,
            videoHeight: 1080,
            videoBitrate: 10000000,
            videoHdrFormat: 'HDR10',
            networkRoute: 'server-direct',
            videoFrameRate: 23.976,
            videoDecoder: 'c2.android.avc.decoder',
            audioDecoder: 'c2.android.aac.decoder',
            droppedFrames: 2,
            audioSampleRate: 48000,
            audioChannels: 2,
          ),
          appVersion: '0.1.0+7',
        )
        .toPlainText();

    expect(text, contains('App version: 0.1.0+7'));
    expect(text, contains('Video codec: avc1.640028 / video/avc'));
    expect(text, contains('Resolution: 1920x1080'));
    expect(text, contains('Video bitrate: 10 Mbps'));
    expect(text, contains('HDR format: hdr10'));
    expect(text, contains('Network route: server-direct'));
    expect(text, contains('Dropped frames: 2'));
    expect(text, contains('Session events:'));
    expect(text, contains('category=network stage=source-open'));
    expect(text, isNot(contains('Private Film')));
    expect(text, isNot(contains('emby.example.com')));
    expect(text, isNot(contains('secret')));
    expect(text, isNot(contains('header-secret')));
    expect(text, isNot(contains('ItemId')));
  });

  test(
    'local diagnostics retain only the configured bounded event history',
    () {
      final diagnostics = PlaybackSessionDiagnostics(capacity: 2);

      diagnostics.recordEvent(PlaybackSessionEventKind.started);
      diagnostics.recordEvent(PlaybackSessionEventKind.ready);
      diagnostics.recordEvent(PlaybackSessionEventKind.buffering);

      expect(diagnostics.events, hasLength(2));
      expect(diagnostics.events.map((event) => event.kind), [
        PlaybackSessionEventKind.ready,
        PlaybackSessionEventKind.buffering,
      ]);
    },
  );

  test('missing runtime fields are marked unavailable instead of invented', () {
    final bundle = PlaybackSessionDiagnostics()
        .buildBundle(
          PlaybackInspectorSnapshot.initial(
            engine: 'MPV',
            playMethod: 'DirectStream',
          ),
        )
        .toPlainText();

    expect(bundle, contains('Video codec: Unavailable'));
    expect(bundle, contains('Resolution: Unavailable'));
    expect(bundle, contains('Dropped frames: Unavailable'));
  });

  test(
    'technical values accept only known codecs, MIME types, and decoders',
    () {
      expect(sanitizePlaybackTechnicalValue('video/avc'), 'video/avc');
      expect(
        sanitizePlaybackTechnicalValue('avc1.640028 / video/avc'),
        'avc1.640028 / video/avc',
      );
      expect(
        sanitizePlaybackTechnicalValue('OMX.qcom.video.decoder.avc'),
        'omx.qcom.video.decoder.avc',
      );
    },
  );

  test('technical values reject URLs and arbitrary display text', () {
    expect(
      sanitizePlaybackTechnicalValue('https://media.example.com/Private Film'),
      isNull,
    );
    expect(sanitizePlaybackTechnicalValue('Private Film'), isNull);
  });

  test(
    'support bundle accepts safe app versions without widening technical values',
    () {
      final bundle = PlaybackSessionDiagnostics()
          .buildBundle(
            PlaybackInspectorSnapshot.initial(
              engine: 'Media3',
              playMethod: 'DirectPlay',
            ),
            appVersion: '0.1.0+7',
          )
          .toPlainText();

      expect(bundle, contains('App version: 0.1.0+7'));
      expect(
        PlaybackSessionDiagnostics()
            .buildBundle(
              PlaybackInspectorSnapshot.initial(
                engine: 'Media3',
                playMethod: 'DirectPlay',
              ),
              appVersion: 'Private Film https://example.com',
            )
            .toPlainText(),
        contains('App version: Unavailable'),
      );
    },
  );

  test('technical values reject title and token shaped identifiers', () {
    const unsafeValues = <String>[
      'PrivateFilm/Season1',
      'Private.Film.S01E03',
      'session-token-abc123',
      'video/PrivateFilm',
      'c2.qti.PrivateFilm.decoder',
    ];

    for (final value in unsafeValues) {
      expect(sanitizePlaybackTechnicalValue(value), isNull, reason: value);
    }

    const bundleSnapshot = PlaybackInspectorSnapshot(
      engine: 'Media3',
      playMethod: 'DirectPlay',
      position: Duration.zero,
      duration: Duration.zero,
      bufferedPosition: Duration.zero,
      isPlaying: false,
      isBuffering: false,
      canSeek: false,
      videoCodec: 'PrivateFilm/Season1',
      audioCodec: 'session-token-abc123',
      videoDecoder: 'Private.Film.S01E03',
      audioDecoder: 'c2.qti.PrivateFilm.decoder',
    );
    final bundle = PlaybackSessionDiagnostics()
        .buildBundle(bundleSnapshot)
        .toPlainText();

    for (final value in unsafeValues) {
      expect(bundle, isNot(contains(value)), reason: value);
    }
    expect(bundle, contains('Video codec: Unavailable'));
    expect(bundle, contains('Audio decoder: Unavailable'));
  });

  test('MPV inspector values come from runtime tracks and parameters', () {
    final mpvVideo = File('lib/player/mpv_video.dart').readAsStringSync();

    expect(mpvVideo, contains('_player.stream.buffer.listen'));
    expect(mpvVideo, contains('_player.stream.audioParams.listen'));
    expect(mpvVideo, contains('_player.stream.videoParams.listen'));
    expect(mpvVideo, contains('videoCodec: video.codec'));
    expect(mpvVideo, contains('audioCodec: audio.codec'));
    expect(mpvVideo, contains('videoWidth: videoParams.w ?? video.w'));
    expect(mpvVideo, contains('audioSampleRate: audioParams.sampleRate'));
    expect(mpvVideo, isNot(contains('droppedFrames:')));
  });

  test('MPV subtitle delay applies on startup and preference changes', () {
    final mpvVideo = File('lib/player/mpv_video.dart').readAsStringSync();
    final mpvOptions = File(
      'lib/player/mpv_native_options_io.dart',
    ).readAsStringSync();

    expect(mpvVideo, contains('oldWidget.subtitleDelayMilliseconds'));
    expect(mpvVideo, contains('subtitleStyleChanged || subtitleDelayChanged'));
    expect(mpvOptions, contains("'sub-delay'"));
    expect(mpvOptions, contains('milliseconds / 1000'));
    expect(mpvOptions, contains("'sub-color'"));
    expect(mpvOptions, contains("'sub-border-size'"));
    expect(mpvOptions, contains("'sub-shadow-offset'"));
    expect(mpvVideo, contains('oldWidget.subtitleOpacity'));
    expect(mpvVideo, contains('oldWidget.subtitleOutlineSize'));
    expect(mpvVideo, contains('oldWidget.subtitleShadowOffset'));
  });

  test('Media3 subtitle presentation is sent through the native boundary', () {
    final media3Video = File('lib/player/media3_video.dart').readAsStringSync();
    final playerPage = File(
      'lib/features/player/player_page.dart',
    ).readAsStringSync();
    final activity = File(
      'android/app/src/main/kotlin/com/coveplayer/app/MainActivity.kt',
    ).readAsStringSync();

    for (final field in [
      'subtitleColor',
      'subtitleOpacity',
      'subtitleOutlineSize',
      'subtitleShadowOffset',
    ]) {
      expect(media3Video, contains("'$field':"));
      expect(playerPage, contains('preferences.$field'));
      expect(activity, contains('parameters["$field"]'));
    }
    expect(activity, contains('CaptionStyleCompat.EDGE_TYPE_OUTLINE'));
    expect(activity, contains('CaptionStyleCompat.EDGE_TYPE_DROP_SHADOW'));
  });
}
