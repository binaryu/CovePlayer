import 'dart:convert';
import 'dart:io';

import 'package:cove_player/features/player/playback_target.dart';
import 'package:cove_player/features/servers/server.dart';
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
  const resolver = PlaybackResolver();

  test('PlaybackInfo fixtures cover every negotiated play method', () async {
    final directPlay = resolver.fromPlaybackInfo(
      _server,
      'item-direct',
      await _fixture('playback_info_direct_play.json'),
    );
    final directStream = resolver.fromPlaybackInfo(
      _server,
      'item-stream',
      await _fixture('playback_info_direct_stream.json'),
    );
    final transcode = resolver.fromPlaybackInfo(
      _server,
      'item-transcode',
      await _fixture('playback_info_transcode.json'),
    );

    expect(directPlay.playMethod, 'DirectPlay');
    expect(directPlay.source.path, '/Videos/item-direct/stream.mp4');
    expect(directStream.playMethod, 'DirectStream');
    expect(transcode.playMethod, 'Transcode');
  });

  test(
    'multiple-version fixture supports explicit stable source selection',
    () async {
      final fixture = await _fixture('playback_info_multiple_versions.json');

      final automatic = resolver.fromPlaybackInfo(
        _server,
        'item-multiple',
        fixture,
      );
      final selected = resolver.fromPlaybackInfo(
        _server,
        'item-multiple',
        fixture,
        mediaSourceId: 'source-4k',
      );

      expect(automatic.mediaSourceId, 'source-1080p');
      expect(automatic.playMethod, 'DirectPlay');
      expect(selected.mediaSourceId, 'source-4k');
      expect(selected.playMethod, 'DirectStream');
      expect(selected.playSessionId, 'session-multiple-versions');
    },
  );

  test(
    'no-usable-source fixture ends negotiation with a bounded error',
    () async {
      final fixture = await _fixture('playback_info_no_usable_source.json');

      expect(
        () => resolver.fromPlaybackInfo(_server, 'item-unavailable', fixture),
        throwsA(
          isA<PlaybackException>().having(
            (error) => error.message,
            'message',
            '当前媒体格式不受支持，服务器也没有提供转码流',
          ),
        ),
      );
    },
  );

  test(
    'non-zero byte range fixture is a valid resumable HTTP exchange',
    () async {
      final fixture = await _fixture('http_range_non_zero.json');
      final request = fixture['request']! as Map<String, dynamic>;
      final response = fixture['response']! as Map<String, dynamic>;
      final headers = response['headers']! as Map<String, dynamic>;
      final requested = _range(request['range']! as String);
      final returned = _contentRange(headers['Content-Range']! as String);

      expect(request['method'], 'GET');
      expect(requested.start, greaterThan(0));
      expect(response['status'], 206);
      expect(headers['Accept-Ranges'], 'bytes');
      expect(returned.start, requested.start);
      expect(returned.end, requested.end);
      expect(
        int.parse(headers['Content-Length']! as String),
        returned.end - returned.start + 1,
      );

      final activity = File(
        'android/app/src/main/kotlin/com/coveplayer/app/MainActivity.kt',
      ).readAsStringSync();
      expect(activity, contains('return delegate.open(dataSpec)'));
      expect(activity, isNot(contains('dataSpec.position == 0')));
    },
  );

  test(
    'track fixture preserves audio and external subtitle contracts',
    () async {
      final target = resolver.fromPlaybackInfo(
        _server,
        'item-tracks',
        await _fixture('playback_info_tracks.json'),
      );

      expect(target.audioStreams.map((stream) => stream.index), [1, 2]);
      expect(target.audioStreams.first.isDefault, isTrue);
      expect(target.audioStreams.last.language, 'jpn');
      expect(target.subtitleStreams.single.index, 3);
      expect(target.subtitleStreams.single.isExternal, isTrue);
      expect(target.externalSubtitles.single.streamIndex, 3);
      expect(target.externalSubtitles.single.codec, 'srt');
      expect(
        target.externalSubtitles.single.url.path,
        '/Videos/item-tracks/source-tracks/Subtitles/3/0/Stream.srt',
      );
      expect(
        target.externalSubtitles.single.url.queryParameters['api_key'],
        'token',
      );
    },
  );
}

Future<Map<String, dynamic>> _fixture(String name) async =>
    jsonDecode(await File('test/fixtures/$name').readAsString())
        as Map<String, dynamic>;

({int start, int end}) _range(String value) {
  final match = RegExp(r'^bytes=(\d+)-(\d+)$').firstMatch(value);
  if (match == null) throw FormatException('Invalid Range fixture: $value');
  return (start: int.parse(match.group(1)!), end: int.parse(match.group(2)!));
}

({int start, int end, int total}) _contentRange(String value) {
  final match = RegExp(r'^bytes (\d+)-(\d+)/(\d+)$').firstMatch(value);
  if (match == null) {
    throw FormatException('Invalid Content-Range fixture: $value');
  }
  return (
    start: int.parse(match.group(1)!),
    end: int.parse(match.group(2)!),
    total: int.parse(match.group(3)!),
  );
}
