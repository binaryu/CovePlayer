import 'dart:convert';

import 'package:cove_player/app/display_layout.dart';
import 'package:cove_player/app/router.dart';
import 'package:cove_player/core/storage/app_preferences.dart';
import 'package:cove_player/features/library/media_detail_page.dart';
import 'package:cove_player/features/library/media_item.dart';
import 'package:cove_player/features/library/media_server_repository.dart';
import 'package:cove_player/features/library/playback_media_source.dart';
import 'package:cove_player/features/player/device_profile.dart';
import 'package:cove_player/features/player/playback_target.dart';
import 'package:cove_player/features/servers/server.dart';
import 'package:fluent_ui/fluent_ui.dart' as fluent;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

const _server = Server(
  id: 'server-1',
  kind: ServerKind.emby,
  url: 'https://emby.example.com',
  token: 'token',
  userId: 'user-1',
  userName: 'Alice',
  deviceId: 'device',
);

const _subpathServer = Server(
  id: 'server-2',
  kind: ServerKind.emby,
  url: 'https://emby.example.com/emby',
  token: 'token',
  userId: 'user-1',
  userName: 'Alice',
  deviceId: 'device',
);

void main() {
  test('外部播放器支持服务器子路径、CDN 和 STRM 直链', () {
    expect(
      isSafeExternalPlaybackUrl(
        _subpathServer,
        Uri.parse('https://emby.example.com/emby/Videos/1/stream'),
      ),
      isTrue,
    );
    for (final url in [
      'https://emby.example.com/Videos/1',
      'https://cdn.example.com/movie.m3u8?expires=123&sig=example',
      'http://192.168.1.10:8080/movie.mp4',
      'https://media.example.com/movie.strm',
    ]) {
      expect(isSafeExternalPlaybackUrl(_server, Uri.parse(url)), isTrue);
    }
  });

  test('外部播放器拒绝用户信息、片段、空主机和非 HTTP 媒体地址', () {
    for (final url in [
      'https://user@emby.example.com/Videos/1',
      'https://emby.example.com/movie.mp4#chapter',
      'https:///movie.mp4',
      'file:///movie.mp4',
      'ftp://media.example.com/movie.mp4',
    ]) {
      expect(isSafeExternalPlaybackUrl(_server, Uri.parse(url)), isFalse);
    }
  });

  test('播放目标保留选中媒体源的服务端总时长', () {
    final target = const PlaybackResolver().fromPlaybackInfo(
      _server,
      'movie-1',
      {
        'MediaSources': [
          {
            'Id': 'source-1',
            'RunTimeTicks': 1230000000,
            'SupportsDirectPlay': true,
            'DirectStreamUrl': '/Videos/movie-1/movie.mkv',
          },
        ],
      },
    );

    expect(target.mediaDuration, const Duration(minutes: 2, seconds: 3));
  });

  test('服务端未提供 DeliveryUrl 时保留 PGS 外挂字幕回退地址', () {
    const resolver = PlaybackResolver();
    final target = resolver.fromPlaybackInfo(_server, 'movie-1', {
      'MediaSources': [
        {
          'Id': 'source-1',
          'Path': '/Videos/movie-1/movie.mkv',
          'SupportsDirectPlay': true,
          'MediaStreams': [
            {
              'Index': 3,
              'Type': 'Subtitle',
              'IsExternal': true,
              'Codec': 'pgs',
              'DisplayTitle': 'PGS',
            },
          ],
        },
      ],
    });

    expect(
      target.externalSubtitles.single.url.toString(),
      'https://emby.example.com/Videos/movie-1/source-1/Subtitles/3/0/Stream.sup?api_key=token',
    );
  });

  test('版本描述只保留可选择的来源并且不泄露服务端路径', () {
    final sources = PlaybackMediaSource.fromJsonList([
      {
        'Id': 'source-1',
        'Path': r'D:\Media\Example.mkv',
        'Height': 1080,
        'VideoCodec': 'hevc',
        'Container': 'mkv',
        'Bitrate': 7600000,
      },
      {'Id': 'source-1', 'Name': '重复来源'},
      {'Name': '缺少标识的来源'},
    ]);

    expect(sources, hasLength(1));
    expect(sources.single.id, 'source-1');
    expect(sources.single.label, '版本 1');
    expect(sources.single.label, isNot(contains('Media')));
    expect(sources.single.description, '1080p / HEVC / MKV / 7.6 Mbps');
  });

  test('解析器跳过不可播放首项，并严格使用显式选择的版本', () {
    const resolver = PlaybackResolver();
    final info = <String, dynamic>{
      'PlaySessionId': 'fresh-session',
      'MediaSources': [
        {
          'Id': 'unplayable',
          'SupportsDirectPlay': false,
          'SupportsDirectStream': false,
          'SupportsTranscoding': false,
        },
        {
          'Id': 'version-b',
          'SupportsDirectPlay': false,
          'SupportsDirectStream': true,
          'DirectStreamUrl': '/Videos/movie-1/version-b.mkv',
          'LiveStreamId': 'live-b',
          'Size': 734003200,
          'MediaStreams': [
            {'Index': 3, 'Type': 'Audio', 'DisplayTitle': '日语'},
            {
              'Index': 4,
              'Type': 'Subtitle',
              'DisplayTitle': '中文',
              'Codec': 'srt',
              'IsExternal': true,
            },
          ],
        },
      ],
    };

    final defaultTarget = resolver.fromPlaybackInfo(_server, 'movie-1', info);
    final selectedTarget = resolver.fromPlaybackInfo(
      _server,
      'movie-1',
      info,
      mediaSourceId: 'VERSION-B',
    );

    expect(defaultTarget.mediaSourceId, 'version-b');
    expect(selectedTarget.mediaSourceId, 'version-b');
    expect(selectedTarget.playSessionId, 'fresh-session');
    expect(selectedTarget.playMethod, 'DirectStream');
    expect(selectedTarget.liveStreamId, 'live-b');
    expect(selectedTarget.contentLength, 734003200);
    expect(
      selectedTarget.source.toString(),
      'https://emby.example.com/Videos/movie-1/version-b.mkv?api_key=token',
    );
    expect(selectedTarget.audioStreams.single.label, '日语');
    expect(selectedTarget.externalSubtitles.single.label, '中文');
    expect(
      selectedTarget.externalSubtitles.single.url.toString(),
      'https://emby.example.com/Videos/movie-1/version-b/Subtitles/4/0/Stream.srt?api_key=token',
    );
    expect(
      () => resolver.fromPlaybackInfo(
        _server,
        'movie-1',
        info,
        mediaSourceId: 'missing-version',
      ),
      throwsA(isA<PlaybackException>()),
    );
  });

  test('Media3 能力下限会跳过 HEVC MKV 并选择兼容的 H264 MP4', () {
    const resolver = PlaybackResolver();
    final info = <String, dynamic>{
      'MediaSources': [
        {
          'Id': 'hevc-mkv',
          'Name': '10-bit MKV',
          'Container': 'mkv',
          'Height': 1080,
          'Bitrate': 12000000,
          'SupportsDirectPlay': true,
          'SupportsDirectStream': true,
          'DirectStreamUrl': '/Videos/movie-1/original.mkv',
          'MediaStreams': [
            {
              'Index': 0,
              'Type': 'Video',
              'Codec': 'hevc',
              'BitDepth': 10,
              'IsDefault': true,
            },
            {'Index': 1, 'Type': 'Audio', 'Codec': 'aac', 'IsDefault': true},
            {
              'Index': 2,
              'Type': 'Subtitle',
              'Codec': 'ass',
              'IsExternal': false,
              'IsDefault': true,
            },
          ],
        },
        {
          'Id': 'h264-mp4',
          'Name': 'H264 MP4',
          'Container': 'mp4',
          'Height': 1080,
          'Bitrate': 4000000,
          'SupportsDirectPlay': true,
          'SupportsDirectStream': true,
          'DirectStreamUrl': '/Videos/movie-1/original.mp4',
          'MediaStreams': [
            {
              'Index': 0,
              'Type': 'Video',
              'Codec': 'h264',
              'BitDepth': 8,
              'IsDefault': true,
            },
            {'Index': 1, 'Type': 'Audio', 'Codec': 'aac', 'IsDefault': true},
          ],
        },
      ],
    };

    final target = resolver.fromPlaybackInfo(
      _server,
      'movie-1',
      info,
      capabilities: interoperabilityFloorFor(PlaybackRuntime.androidMedia3),
      audioStreamIndex: 1,
      subtitleStreamIndex: 2,
    );

    expect(target.mediaSourceId, 'h264-mp4');
    expect(target.source.path, '/Videos/movie-1/original.mp4');
    expect(target.source.queryParameters['api_key'], 'token');
    expect(target.mediaHeaders, const {'User-Agent': 'CovePlayer/0.1'});
    expect(target.mediaHeaders.containsKey('X-Emby-Token'), isFalse);
    expect(target.mediaHeaders.containsKey('Authorization'), isFalse);
    expect(target.headers['X-Emby-Token'], 'token');
  });

  test('显式选择超出 Media3 能力下限的版本会拒绝播放', () {
    expect(
      () => const PlaybackResolver().fromPlaybackInfo(
        _server,
        'movie-1',
        {
          'MediaSources': [
            {
              'Id': 'hevc-mkv',
              'Container': 'mkv',
              'SupportsDirectPlay': true,
              'SupportsDirectStream': true,
              'DirectStreamUrl': '/Videos/movie-1/original.mkv',
              'MediaStreams': [
                {'Type': 'Video', 'Codec': 'hevc', 'BitDepth': 10},
                {'Type': 'Audio', 'Codec': 'aac', 'IsDefault': true},
              ],
            },
          ],
        },
        capabilities: interoperabilityFloorFor(PlaybackRuntime.androidMedia3),
      ),
      throwsA(isA<PlaybackException>()),
    );
  });

  test('跨域播放地址和字幕不会获得服务器凭据', () {
    const resolver = PlaybackResolver();
    final target = resolver.fromPlaybackInfo(_server, 'movie-1', {
      'MediaSources': [
        {
          'Id': 'external-source',
          'SupportsDirectPlay': false,
          'SupportsDirectStream': true,
          'DirectStreamUrl': 'https://cdn.example.net/movie-1.mkv?signature=ok',
          'MediaStreams': [
            {
              'Index': 1,
              'Type': 'Subtitle',
              'IsExternal': true,
              'DeliveryUrl': 'https://cdn.example.net/movie-1.srt?signature=ok',
              'Codec': 'srt',
            },
          ],
        },
      ],
    });

    expect(target.source.host, 'cdn.example.net');
    expect(target.source.queryParameters.containsKey('api_key'), isFalse);
    expect(target.headers, isEmpty);
    expect(target.externalSubtitles.single.url.host, 'cdn.example.net');
    expect(
      target.externalSubtitles.single.url.queryParameters.containsKey(
        'api_key',
      ),
      isFalse,
    );
  });

  test('直放来源优先使用服务端协商的 DirectStreamUrl', () {
    const resolver = PlaybackResolver();
    const emyaServer = Server(
      id: 'emya',
      kind: ServerKind.emby,
      url: 'https://emya.example.com/emby',
      token: 'token',
      userId: 'user-1',
      userName: 'Alice',
      deviceId: 'device',
    );

    final target = resolver.fromPlaybackInfo(emyaServer, 'item-1', {
      'MediaSources': [
        {
          'Id': 'source-1',
          'SupportsDirectPlay': true,
          'SupportsDirectStream': true,
          'DirectStreamUrl':
              '/videos/media-uuid/original.strm?line=null&api_key=token',
        },
      ],
    });

    expect(target.playMethod, 'DirectStream');
    expect(
      target.source.toString(),
      'https://emya.example.com/emby/videos/media-uuid/original.strm?line=null&api_key=token',
    );
    expect(target.isRemoteDirectSource, isTrue);
  });

  test('Emya 绝对播放地址沿用已解析的 /emby 基路径', () {
    const resolver = PlaybackResolver();
    const emyaServer = Server(
      id: 'emya-absolute',
      kind: ServerKind.emby,
      url: 'https://emya.example.com/emby',
      token: 'token',
      userId: 'user-1',
      userName: 'Alice',
      deviceId: 'device',
    );

    final target = resolver.fromPlaybackInfo(emyaServer, 'item-1', {
      'MediaSources': [
        {
          'Id': 'source-1',
          'SupportsDirectPlay': true,
          'DirectStreamUrl':
              'https://emya.example.com/videos/media-uuid/original.strm',
        },
      ],
    });

    expect(
      target.source.toString(),
      'https://emya.example.com/emby/videos/media-uuid/original.strm?api_key=token',
    );
  });

  test(
    'remote DirectPlay sources use the negotiated URL without server credentials',
    () {
      const resolver = PlaybackResolver();
      final info = <String, dynamic>{
        'PlaySessionId': 'strm-session',
        'MediaSources': [
          {
            'Id': 'strm-source',
            'IsRemote': true,
            'Path': 'https://stream.example.net/media/movie.mkv?signature=ok',
            'SupportsDirectPlay': true,
            'RequiredHttpHeaders': {
              'Referer': 'https://stream.example.net/',
              'Cookie': 'provider-session=remote-only',
              'Authorization': 'Bearer provider-only',
              'User-Agent': 'Provider/2.0',
              'X-Emby-Token': 'must-not-leak',
            },
            'MediaStreams': [
              {
                'Index': 1,
                'Type': 'Subtitle',
                'IsExternal': true,
                'DeliveryUrl': 'https://subtitle.example.net/movie.srt',
                'Codec': 'srt',
              },
            ],
          },
        ],
      };

      final direct = resolver.fromPlaybackInfo(_server, 'movie-1', info);
      final serverFallback = resolver.fromPlaybackInfo(
        _server,
        'movie-1',
        info,
        preferRemoteDirectSource: false,
      );

      expect(
        direct.source.toString(),
        'https://stream.example.net/media/movie.mkv?signature=ok',
      );
      expect(direct.playMethod, 'DirectPlay');
      expect(direct.isRemoteDirectSource, isTrue);
      expect(direct.headers, isEmpty);
      expect(direct.mediaHeaders, {
        'Referer': 'https://stream.example.net/',
        'Cookie': 'provider-session=remote-only',
        'Authorization': 'Bearer provider-only',
        'User-Agent': 'CovePlayer/0.1',
      });
      expect(direct.externalSubtitles.single.url.host, 'subtitle.example.net');
      expect(direct.playSessionId, 'strm-session');
      expect(serverFallback.source.host, 'emby.example.com');
      expect(serverFallback.isRemoteDirectSource, isFalse);
    },
  );

  test('STRM HTTP paths play directly when the server omits IsRemote', () {
    const resolver = PlaybackResolver();
    final target = resolver.fromPlaybackInfo(_server, 'movie-1', {
      'MediaSources': [
        {
          'Id': 'strm-source',
          'Path': 'https://stream.example.net/media/movie.mkv?signature=ok',
          'SupportsDirectPlay': true,
        },
      ],
    });

    expect(target.source.host, 'stream.example.net');
    expect(target.isRemoteDirectSource, isTrue);
  });

  test('infers ASS subtitle codec from an external delivery URL', () {
    final target = const PlaybackResolver().fromPlaybackInfo(
      _server,
      'movie-1',
      {
        'MediaSources': [
          {
            'Id': 'source-1',
            'SupportsDirectPlay': true,
            'MediaStreams': [
              {
                'Index': 2,
                'Type': 'Subtitle',
                'IsExternal': true,
                'DeliveryUrl': '/Videos/movie-1/subtitles/2.ass',
              },
            ],
          },
        ],
      },
    );

    expect(target.externalSubtitles.single.codec, 'ass');
  });

  test('server fallback negotiation disables DirectPlay', () async {
    final client = _FakeClient.responses([
      _jsonResponse({
        'MediaSources': [
          {
            'Id': 'strm-source',
            'IsRemote': true,
            'Path': 'https://stream.example.net/media/movie.mkv',
            'SupportsDirectPlay': true,
          },
        ],
      }),
      _jsonResponse([]),
      _jsonResponse([]),
    ]);
    final repository = MediaServerRepository(
      client: client,
      isWifiConnection: () async => true,
    );
    addTearDown(repository.dispose);

    final target = await repository.playbackTarget(
      _server,
      'movie-1',
      runtime: PlaybackRuntime.androidMedia3,
      enableDirectPlay: false,
    );

    final body = jsonDecode(client.requests.first.body) as Map<String, dynamic>;
    expect(body['EnableDirectPlay'], isFalse);
    expect(target.source.host, 'emby.example.com');
    expect(target.isRemoteDirectSource, isFalse);
  });

  test('explicit Cast fallback selects only a server transcode stream', () {
    final target = const PlaybackResolver().fromPlaybackInfo(
      _server,
      'movie-1',
      {
        'MediaSources': [
          {
            'Id': 'source-1',
            'SupportsDirectPlay': true,
            'SupportsTranscoding': true,
            'TranscodingUrl': '/Videos/movie-1/master.m3u8',
          },
        ],
      },
      preferTranscode: true,
    );

    expect(target.playMethod, 'Transcode');
    expect(target.source.path, '/Videos/movie-1/master.m3u8');
  });

  test(
    'Emya redirect fallback requests and selects server transcode',
    () async {
      final client = _FakeClient.responses([
        _jsonResponse({
          'MediaSources': [
            {
              'Id': 'emya-strm-source',
              'SupportsDirectPlay': true,
              'SupportsDirectStream': true,
              'SupportsTranscoding': true,
              'DirectStreamUrl': '/videos/media-uuid/original.strm',
              'TranscodingUrl': '/Videos/movie-1/master.m3u8',
            },
          ],
        }),
        _jsonResponse([]),
        _jsonResponse([]),
      ]);
      final repository = MediaServerRepository(
        client: client,
        isWifiConnection: () async => true,
      );
      addTearDown(repository.dispose);

      final target = await repository.playbackTarget(
        _subpathServer,
        'movie-1',
        runtime: PlaybackRuntime.androidMpv,
        enableDirectPlay: false,
        forceTranscode: true,
      );

      final body =
          jsonDecode(client.requests.first.body) as Map<String, dynamic>;
      expect(body['EnableDirectPlay'], isFalse);
      expect(body['EnableDirectStream'], isFalse);
      expect(target.playMethod, 'Transcode');
      expect(target.source.path, '/emby/Videos/movie-1/master.m3u8');
    },
  );

  test('服务端播放解析拒绝非 HTTP(S) 绝对地址', () {
    expect(
      () => const PlaybackResolver().fromPlaybackInfo(_server, 'movie-1', {
        'MediaSources': [
          {
            'Id': 'unsupported-source',
            'SupportsDirectPlay': false,
            'SupportsDirectStream': true,
            'DirectStreamUrl': 'file:///data/local/tmp/movie-1.mkv',
          },
        ],
      }),
      throwsA(isA<PlaybackException>()),
    );
  });

  test('播放协商将用户版本放入新请求，并使用返回的对应会话', () async {
    final client = _FakeClient.responses([
      _jsonResponse({
        'PlaySessionId': 'selected-session',
        'MediaSources': [
          {
            'Id': 'source-2',
            'SupportsDirectPlay': false,
            'SupportsDirectStream': true,
            'DirectStreamUrl': '/Videos/movie-1/version-2.mkv',
          },
          {
            'Id': 'source-1',
            'SupportsDirectPlay': false,
            'SupportsDirectStream': true,
            'DirectStreamUrl': '/Videos/movie-1/version-1.mkv',
          },
        ],
      }),
      _jsonResponse([]),
      _jsonResponse([]),
    ]);
    final repository = MediaServerRepository(
      client: client,
      isWifiConnection: () async => true,
    );
    addTearDown(repository.dispose);

    final target = await repository.playbackTarget(
      _server,
      'movie-1',
      runtime: PlaybackRuntime.androidMedia3,
      mediaSourceId: 'source-2',
      audioStreamIndex: 3,
      subtitleStreamIndex: 4,
    );

    final request = client.requests.singleWhere(
      (request) => request.url.path.endsWith('/PlaybackInfo'),
    );
    final body = jsonDecode(request.body) as Map<String, dynamic>;
    expect(body['MediaSourceId'], 'source-2');
    expect(body['AudioStreamIndex'], 3);
    expect(body['SubtitleStreamIndex'], 4);
    expect(body['PlaySessionId'], isNull);
    expect(target.mediaSourceId, 'source-2');
    expect(target.playSessionId, 'selected-session');
    expect(target.source.path, '/Videos/movie-1/version-2.mkv');
  });

  test('继续播放把起始位置提交给服务器并保留为会话位置', () async {
    final client = _FakeClient.responses([
      _jsonResponse({
        'MediaSources': [
          {
            'Id': 'source-1',
            'SupportsDirectStream': true,
            'DirectStreamUrl': '/Videos/movie-1/stream.mkv',
          },
        ],
      }),
      _jsonResponse([]),
      _jsonResponse([]),
    ]);
    final repository = MediaServerRepository(
      client: client,
      isWifiConnection: () async => true,
    );
    addTearDown(repository.dispose);
    const resumePosition = Duration(minutes: 18, seconds: 24);

    final target = await repository.playbackTarget(
      _server,
      'movie-1',
      runtime: PlaybackRuntime.androidMedia3,
      startPosition: resumePosition,
    );

    final body = jsonDecode(client.requests.first.body) as Map<String, dynamic>;
    expect(body['StartTimeTicks'], resumePosition.inMicroseconds * 10);
    expect(target.resumePosition, resumePosition);
  });

  test('播放器内码率和字幕烧录使用新的 PlaybackInfo 协商', () async {
    final client = _FakeClient.responses([
      _jsonResponse({
        'PlaySessionId': 'transcode-session',
        'MediaSources': [
          {
            'Id': 'source-1',
            'Name': '标准版',
            'SupportsDirectPlay': false,
            'SupportsTranscoding': true,
            'TranscodingUrl': '/Videos/movie-1/master.m3u8',
            'MediaStreams': [
              {'Index': 1, 'Type': 'Audio', 'Codec': 'aac'},
              {'Index': 2, 'Type': 'Subtitle', 'Codec': 'srt'},
            ],
          },
        ],
      }),
    ]);
    final repository = MediaServerRepository(
      client: client,
      isWifiConnection: () async => true,
    );
    addTearDown(repository.dispose);

    final target = await repository.playbackTarget(
      _server,
      'movie-1',
      runtime: PlaybackRuntime.androidMedia3,
      audioStreamIndex: 1,
      subtitleStreamIndex: 2,
      maxStreamingBitrateMbps: 10,
      subtitleMode: PlaybackSubtitleMode.burn,
    );

    final playbackInfoRequest = client.requests.firstWhere(
      (request) => request.url.path.endsWith('/PlaybackInfo'),
    );
    final body = jsonDecode(playbackInfoRequest.body) as Map<String, dynamic>;
    final profile = body['DeviceProfile'] as Map<String, dynamic>;
    expect(body['AudioStreamIndex'], 1);
    expect(body['SubtitleStreamIndex'], 2);
    expect(body['SubtitleMethod'], 'Encode');
    expect(body['EnableDirectPlay'], isFalse);
    expect(body['EnableDirectStream'], isFalse);
    expect(profile['MaxStreamingBitrate'], 10000000);
    expect(target.playMethod, 'Transcode');
    expect(target.mediaSources.single.id, 'source-1');
  });

  test('普通内核保留 Emya 风格的非 MP4 直放源', () async {
    final client = _FakeClient(
      _jsonResponse({
        'PlaySessionId': 'emya-session',
        'MediaSources': [
          {
            'Id': 'emya-mkv',
            'Container': 'mkv',
            'VideoCodec': 'hevc',
            'SupportsDirectPlay': true,
            'SupportsDirectStream': true,
            'DirectStreamUrl': '/Videos/movie-1/original.mkv',
            'MediaStreams': [
              {'Type': 'Video', 'Codec': 'hevc'},
              {'Type': 'Audio', 'Codec': 'eac3', 'IsDefault': true},
            ],
          },
        ],
      }),
    );
    final repository = MediaServerRepository(
      client: client,
      isWifiConnection: () async => true,
    );
    addTearDown(repository.dispose);

    final target = await repository.playbackTarget(
      _subpathServer,
      'movie-1',
      runtime: PlaybackRuntime.androidMpv,
    );

    final playbackInfoRequest = client.requests.firstWhere(
      (request) => request.url.path.endsWith('/PlaybackInfo'),
    );
    final body = jsonDecode(playbackInfoRequest.body) as Map<String, dynamic>;
    final profile = body['DeviceProfile'] as Map<String, dynamic>;
    final capabilities = interoperabilityFloorFor(PlaybackRuntime.androidMpv);
    expect(profile['DirectPlayProfiles'], capabilities.directPlayProfiles);
    expect(profile['TranscodingProfiles'], capabilities.transcodingProfiles);
    expect(profile['SubtitleProfiles'], capabilities.subtitleProfiles);
    expect(target.source.path, '/emby/Videos/movie-1/original.mkv');
    expect(target.playMethod, 'DirectStream');
  });

  test('选择版本后的所有会话上报都保留媒体来源', () async {
    final client = _FakeClient.responses([
      _jsonResponse({}),
      _jsonResponse({}),
      _jsonResponse({}),
    ]);
    final repository = MediaServerRepository(
      client: client,
      isWifiConnection: () async => true,
    );
    addTearDown(repository.dispose);
    final target = PlaybackTarget(
      itemId: 'movie-1',
      mediaSourceId: 'source-2',
      playSessionId: 'selected-session',
      playMethod: 'DirectStream',
      source: Uri.parse('https://emby.example.com/Videos/movie-1/version-2'),
      externalSubtitles: const [],
      resumePosition: Duration.zero,
    );

    await repository.reportStart(_server, target, const Duration(seconds: 1));
    await repository.reportProgress(
      _server,
      target,
      const Duration(seconds: 2),
      isPaused: false,
    );
    await repository.reportStopped(_server, target, const Duration(seconds: 3));

    for (final request in client.requests) {
      final body = jsonDecode(request.body) as Map<String, dynamic>;
      expect(body['MediaSourceId'], 'source-2');
      expect(body['PlaySessionId'], 'selected-session');
    }
  });

  testWidgets('详情先选择版本，再在开始播放时重新协商', (tester) async {
    _mockOfflineDownloads();
    final client = _RouteFakeClient((request) {
      if (request.method == 'GET' && request.url.path == '/Items') {
        return _jsonResponse(_movieDetail(sources: [_twoVersions.first]));
      }
      if (request.method == 'GET' &&
          request.url.path == '/Items/movie-1/PlaybackInfo') {
        return _jsonResponse({'MediaSources': _twoVersions});
      }
      if (request.method == 'GET' && request.url.path.endsWith('/Similar')) {
        return _jsonResponse({'Items': []});
      }
      if (request.method == 'POST' &&
          request.url.path.endsWith('/PlaybackInfo')) {
        return _jsonResponse({
          'PlaySessionId': 'selected-session',
          'MediaSources': [
            {
              'Id': 'source-2',
              'SupportsDirectPlay': false,
              'SupportsDirectStream': true,
              'DirectStreamUrl': '/Videos/movie-1/version-2.mkv',
            },
          ],
        });
      }
      return _jsonResponse([]);
    });
    final repository = MediaServerRepository(
      client: client,
      isWifiConnection: () async => true,
    );
    addTearDown(repository.dispose);
    PlayerRouteArguments? routed;

    await tester.pumpWidget(
      _detailHarness(
        repository: repository,
        onPlayerRoute: (arguments) => routed = arguments,
      ),
    );
    await tester.pumpAndSettle();

    expect(
      client.requests.first.url.queryParameters['Fields'],
      contains('MediaSources'),
    );
    expect(
      find.byKey(const ValueKey('playback-source-choice')),
      findsOneWidget,
    );
    expect(find.text('播放概览'), findsNothing);
    expect(find.text('播放时协商'), findsNothing);
    expect(find.text('可用媒体版本'), findsNothing);

    await tester.drag(find.byType(CustomScrollView), const Offset(0, -280));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('playback-source-choice')));
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(const ValueKey('playback-source-choice-source-2')),
    );
    await tester.pumpAndSettle();
    expect(
      client.requests.where(
        (request) =>
            request.method == 'GET' &&
            request.url.path.endsWith('/PlaybackInfo'),
      ),
      hasLength(1),
    );
    await tester.tap(find.text('开始播放'));
    await tester.pumpAndSettle();

    final playbackRequest = client.requests.singleWhere(
      (request) =>
          request.method == 'POST' &&
          request.url.path.endsWith('/PlaybackInfo'),
    );
    final body = jsonDecode(playbackRequest.body) as Map<String, dynamic>;
    expect(body['MediaSourceId'], 'source-2');
    expect(body.containsKey('PlaySessionId'), isFalse);
    expect(routed?.target.mediaSourceId, 'source-2');
    expect(routed?.target.playSessionId, 'selected-session');
  });

  testWidgets('详情通过下拉列表选择版本、音轨和字幕', (tester) async {
    _mockOfflineDownloads();
    final repository = MediaServerRepository(
      client: _FakeClient(_jsonResponse(_movieDetail(sources: _twoVersions))),
    );
    addTearDown(repository.dispose);

    await tester.pumpWidget(_detailHarness(repository: repository));
    await tester.pumpAndSettle();

    expect(
      find.byKey(const ValueKey('playback-source-choice')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('playback-source-choice-source-1')),
      findsNothing,
    );
    expect(find.byKey(const ValueKey('playback-audio-choice')), findsOneWidget);
    expect(
      find.byKey(const ValueKey('playback-subtitle-choice')),
      findsOneWidget,
    );
    final startPlayback = find.text('开始播放');
    expect(startPlayback, findsOneWidget);
    final playbackPosition = tester.getTopLeft(startPlayback);
    await tester.tap(find.byKey(const ValueKey('playback-source-choice')));
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(startPlayback), playbackPosition);
    expect(
      find.byKey(const ValueKey('playback-source-choice-source-1')),
      findsOneWidget,
    );
    await tester.tap(
      find.byKey(const ValueKey('playback-source-choice-source-1')),
    );
    await tester.pumpAndSettle();
    final audioChoice = find.byKey(const ValueKey('playback-audio-choice'));
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -120));
    await tester.pumpAndSettle();
    await tester.tap(audioChoice);
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('playback-audio-choice-1')),
      findsOneWidget,
    );
    final subtitleChoice = find.byKey(
      const ValueKey('playback-subtitle-choice'),
    );
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -120));
    await tester.pumpAndSettle();
    await tester.tap(subtitleChoice);
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('playback-subtitle-choice-2')),
      findsOneWidget,
    );
  });

  testWidgets('Windows 详情首屏可切换媒体源并同步轨道', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    tester.view
      ..physicalSize = const Size(1280, 720)
      ..devicePixelRatio = 1;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
    _mockOfflineDownloads();
    final repository = MediaServerRepository(
      client: _FakeClient(_jsonResponse(_movieDetail(sources: _twoVersions))),
    );
    addTearDown(repository.dispose);

    await tester.pumpWidget(_detailHarness(repository: repository));
    await tester.pumpAndSettle();

    final split = find.byKey(const ValueKey('playback-source-choice'));
    expect(split, findsOneWidget);
    expect(find.byType(fluent.SplitButton), findsOneWidget);
    expect(find.byKey(const ValueKey('windows-detail-title')), findsOneWidget);
    expect(find.byKey(const ValueKey('playback-audio-choice')), findsOneWidget);
    expect(
      find.byKey(const ValueKey('playback-subtitle-choice')),
      findsOneWidget,
    );

    final splitRect = tester.getRect(split);
    await tester.tapAt(Offset(splitRect.right - 18, splitRect.center.dy));
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(const ValueKey('playback-source-choice-source-2')),
    );
    await tester.pumpAndSettle();

    expect(find.textContaining('影院版'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('playback-audio-choice')));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('playback-audio-choice-3')),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('详情媒体信息展示服务端返回的技术参数', (tester) async {
    _mockOfflineDownloads();
    final repository = MediaServerRepository(
      client: _FakeClient(
        _jsonResponse(_movieDetail(sources: [_technicalVersion])),
      ),
    );
    addTearDown(repository.dispose);

    await tester.pumpWidget(_detailHarness(repository: repository));
    await tester.pumpAndSettle();

    expect(find.text('媒体信息'), findsOneWidget);
    expect(
      find.byWidgetPredicate(
        (widget) =>
            widget is RichText &&
            widget.text.toPlainText().contains('分辨率  3840 × 2160'),
      ),
      findsOneWidget,
    );
    expect(
      find.byWidgetPredicate(
        (widget) =>
            widget is RichText &&
            widget.text.toPlainText().contains('视频编码  HEVC'),
      ),
      findsOneWidget,
    );
    expect(
      find.byWidgetPredicate(
        (widget) =>
            widget is RichText &&
            widget.text.toPlainText().contains('动态范围  HDR10'),
      ),
      findsOneWidget,
    );
    expect(
      find.byWidgetPredicate(
        (widget) =>
            widget is RichText &&
            widget.text.toPlainText().contains('配置  Main 10'),
      ),
      findsOneWidget,
    );
    expect(
      find.byWidgetPredicate(
        (widget) =>
            widget is RichText &&
            widget.text.toPlainText().contains('像素格式  yuv420p10le'),
      ),
      findsOneWidget,
    );
  });

  testWidgets('选择版本协商失败时保留详情页且不进入旧会话', (tester) async {
    _mockOfflineDownloads();
    final client = _RouteFakeClient((request) {
      if (request.method == 'GET' && request.url.path == '/Items') {
        return _jsonResponse(_movieDetail(sources: [_twoVersions.first]));
      }
      if (request.method == 'GET' &&
          request.url.path == '/Items/movie-1/PlaybackInfo') {
        return _jsonResponse({'MediaSources': _twoVersions});
      }
      if (request.method == 'GET' && request.url.path.endsWith('/Similar')) {
        return _jsonResponse({'Items': []});
      }
      if (request.method == 'POST' &&
          request.url.path.endsWith('/PlaybackInfo')) {
        return http.Response('unavailable', 500);
      }
      return _jsonResponse([]);
    });
    final repository = MediaServerRepository(
      client: client,
      isWifiConnection: () async => true,
    );
    addTearDown(repository.dispose);
    PlayerRouteArguments? routed;

    await tester.pumpWidget(
      _detailHarness(
        repository: repository,
        onPlayerRoute: (arguments) => routed = arguments,
      ),
    );
    await tester.pumpAndSettle();
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -280));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('playback-source-choice')));
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(const ValueKey('playback-source-choice-source-2')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('开始播放'));
    await tester.pumpAndSettle();

    expect(find.text('示例影片'), findsAtLeastNWidgets(1));
    expect(find.textContaining('播放信息请求失败'), findsOneWidget);
    expect(routed, isNull);
  });
}

const _twoVersions = <Map<String, dynamic>>[
  {
    'Id': 'source-1',
    'Name': '标准版',
    'Height': 720,
    'VideoCodec': 'h264',
    'Container': 'mp4',
    'MediaStreams': [
      {
        'Index': 1,
        'Type': 'Audio',
        'DisplayTitle': 'English stereo',
        'Codec': 'aac',
      },
      {
        'Index': 2,
        'Type': 'Subtitle',
        'DisplayTitle': 'Chinese',
        'Codec': 'srt',
      },
    ],
  },
  {
    'Id': 'source-2',
    'Name': '影院版',
    'Height': 1080,
    'VideoCodec': 'hevc',
    'Container': 'mkv',
    'MediaStreams': [
      {
        'Index': 3,
        'Type': 'Audio',
        'DisplayTitle': 'Japanese stereo',
        'Codec': 'aac',
      },
      {
        'Index': 4,
        'Type': 'Subtitle',
        'DisplayTitle': 'Chinese',
        'Codec': 'srt',
      },
    ],
  },
];

const _technicalVersion = <String, dynamic>{
  'Id': 'source-technical',
  'Name': '技术版',
  'Width': 3840,
  'Height': 2160,
  'VideoCodec': 'hevc',
  'VideoProfile': 'Main 10',
  'VideoRange': 'HDR10',
  'ColorSpace': 'bt2020nc',
  'BitDepth': 10,
  'PixelFormat': 'yuv420p10le',
  'AverageFrameRate': 23.976,
  'Bitrate': 11500000,
  'Container': 'mkv',
};

Map<String, dynamic> _movieDetail({
  required List<Map<String, dynamic>> sources,
}) => {
  'Items': [
    {
      'Id': 'movie-1',
      'Name': '示例影片',
      'Type': 'Movie',
      'IsFolder': false,
      'UserData': {'IsFavorite': false, 'PlaybackPositionTicks': 0},
      'MediaSources': sources,
    },
  ],
};

Widget _detailHarness({
  required MediaServerRepository repository,
  ValueChanged<PlayerRouteArguments>? onPlayerRoute,
}) => MaterialApp(
  onGenerateRoute: (settings) {
    if (settings.name == AppRoutes.player) {
      onPlayerRoute?.call(settings.arguments! as PlayerRouteArguments);
      return MaterialPageRoute<void>(builder: (_) => const SizedBox());
    }
    return null;
  },
  home: AppDisplayLayoutScope(
    media: MediaBrowseLayout.fromPreferences(AppPreferences()),
    imageQuality: ImageQuality.standard,
    child: MediaDetailPage(
      server: _server,
      item: const MediaItem(
        id: 'movie-1',
        name: '示例影片',
        type: 'Movie',
        isFolder: false,
      ),
      preferences: AppPreferences(),
      repository: repository,
    ),
  ),
);

void _mockOfflineDownloads() {
  const downloads = MethodChannel('cove_player/offline_downloads');
  const events = MethodChannel('cove_player/offline_download_events');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  messenger.setMockMethodCallHandler(downloads, (call) async {
    if (call.method == 'status') {
      return {
        'id': 'server-1:movie-1',
        'title': '示例影片',
        'state': 'none',
        'bytesDownloaded': 0,
        'contentLength': 0,
      };
    }
    return null;
  });
  messenger.setMockMethodCallHandler(events, (_) async => null);
  addTearDown(() => messenger.setMockMethodCallHandler(downloads, null));
  addTearDown(() => messenger.setMockMethodCallHandler(events, null));
}

http.Response _jsonResponse(Object value) => http.Response(
  jsonEncode(value),
  200,
  headers: const {'content-type': 'application/json'},
);

class _FakeClient extends http.BaseClient {
  _FakeClient(http.Response response) : _responses = [response];

  _FakeClient.responses(List<http.Response> responses) : _responses = responses;

  final List<http.Response> _responses;
  final List<http.Request> requests = [];

  @override
  Future<http.StreamedResponse> send(http.BaseRequest baseRequest) async {
    final request = baseRequest as http.Request;
    requests.add(request);
    final response =
        _responses[(requests.length - 1)
            .clamp(0, _responses.length - 1)
            .toInt()];
    return http.StreamedResponse(
      Stream.value(response.bodyBytes),
      response.statusCode,
      headers: {
        ...response.headers,
        'content-type': 'application/json; charset=utf-8',
      },
    );
  }
}

class _RouteFakeClient extends http.BaseClient {
  _RouteFakeClient(this._handler);

  final http.Response Function(http.Request request) _handler;
  final List<http.Request> requests = [];

  @override
  Future<http.StreamedResponse> send(http.BaseRequest baseRequest) async {
    final request = baseRequest as http.Request;
    requests.add(request);
    final response = _handler(request);
    return http.StreamedResponse(
      Stream.value(response.bodyBytes),
      response.statusCode,
      headers: {
        ...response.headers,
        'content-type': 'application/json; charset=utf-8',
      },
    );
  }
}
