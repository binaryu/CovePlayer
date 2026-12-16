import 'dart:io';

import 'package:cove_player/player/mpv_video.dart';
import 'package:cove_player/player/player_engine.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final source = File('lib/player/mpv_video.dart').readAsStringSync();

  test('MPV keeps real tracks when a video surface emits default tracks', () {
    expect(source, contains('_lastAudioTracks'));
    expect(source, contains('_lastSubtitleTracks'));
    expect(source, contains('_restoreCachedSelection'));
    expect(source, contains('audioTracks.isEmpty'));
    expect(source, contains('subtitleTracks.isEmpty'));
  });

  test('MPV starts primary playback before loading external subtitles', () {
    final open = source.indexOf('await _player.open(');
    final play = source.indexOf('play: true', open);
    final subtitles = source.indexOf(
      'unawaited(_loadExternalSubtitlesAfterReady())',
    );

    expect(open, greaterThanOrEqualTo(0));
    expect(play, greaterThan(open));
    expect(subtitles, greaterThan(play));
    expect(source, contains('_primaryMediaReady.future.timeout'));
    expect(source, contains('mediaReady: _primaryMediaReady.isCompleted'));
  });

  test('MPV confirms primary open failure instead of trusting error logs', () {
    expect(source, contains('_pendingPrimaryMediaErrors'));
    expect(source, contains('_startPrimaryMediaOpenTimer()'));
    expect(source, contains('stream.error.listen(_handlePlayerError)'));
    expect(source, contains('_reportPrimaryMediaOpenFailure('));
    expect(source, contains('if (!_primaryMediaReady.isCompleted)'));
    expect(source, contains('_pendingPrimaryMediaErrors.clear();'));
    expect(source, contains('media_kit 1.1.x forwards every error-level'));
  });

  test('MPV replacement only detaches and disposes its own player', () {
    expect(source, contains('void _attach(Player player)'));
    expect(source, contains('void _detach(Player player)'));
    expect(source, contains('if (!identical(_player, player)) return;'));
    expect(source, contains('_player = null;'));
    expect(source, contains('widget.controller._detach(_player);'));
    expect(source, contains('unawaited(_player.dispose());'));
    expect(source, isNot(contains('widget.controller.dispose();')));
  });

  test('MPV attributes only identifiable sidecar errors to external audio', () {
    final webDav = PlayerAudioTrack(
      url: Uri.parse('http://127.0.0.1:4567/webdav/session-token'),
      label: 'English',
      codec: 'mka',
    );
    final local = PlayerAudioTrack(
      url: Uri.file(r'C:\Media\Movie.ja.flac'),
      label: 'Japanese',
      codec: 'flac',
    );

    expect(
      playerAudioTrackForMpvError([
        webDav,
        local,
      ], 'Failed to open http://127.0.0.1:4567/webdav/session-token'),
      same(webDav),
    );
    expect(
      playerAudioTrackForMpvError([
        webDav,
        local,
      ], r'Could not open C:\Media\Movie.ja.flac'),
      same(local),
    );
    expect(
      playerAudioTrackForMpvError([
        webDav,
        local,
      ], 'primary decoder temporarily reported an error'),
      isNull,
    );
  });

  test('MPV guards repeated external audio loads per attached player', () {
    expect(source, contains('_loadedExternalAudioUris'));
    expect(source, contains('_loadingExternalAudioUris'));
    expect(source, contains('deduplicatePlayerAudioTracks('));
    expect(source, contains('_markExternalAudioLoaded(_player, track.url)'));
    expect(source, contains('_reportedExternalAudioFailureKeys'));
    expect(source, contains('playerAudioTrackForMpvError('));
  });
}
