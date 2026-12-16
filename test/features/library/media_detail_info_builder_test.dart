import 'dart:convert';

import 'package:cove_player/app/cove_design_system.dart';
import 'package:cove_player/app/display_layout.dart';
import 'package:cove_player/core/storage/app_preferences.dart';
import 'package:cove_player/features/library/media_detail_info_builder.dart';
import 'package:cove_player/features/library/media_detail_page.dart';
import 'package:cove_player/features/library/media_item.dart';
import 'package:cove_player/features/library/media_server_repository.dart';
import 'package:cove_player/features/library/playback_media_source.dart';
import 'package:cove_player/features/servers/server.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

void main() {
  group('buildMediaDetailLinks', () {
    test('builds SenPlayer-order links for TV show without duplicating ExternalUrls', () {
      final series = MediaDetail(
        id: 'series-1',
        name: '模范出租车',
        type: 'Series',
        isFolder: true,
        providerIds: const {
          'Tmdb': '114410',
          'Imdb': 'tt13759970',
          'Tvdb': '393409',
        },
        externalUrls: const [
          MediaExternalUrl(
            name: 'IMDb',
            url: 'https://www.imdb.com/title/tt13759970',
          ),
          MediaExternalUrl(
            name: 'MovieDb',
            url: 'https://www.themoviedb.org/tv/114410',
          ),
          MediaExternalUrl(
            name: 'TheTVDB',
            url: 'https://thetvdb.com/dereferrer/series/393409',
          ),
          MediaExternalUrl(
            name: 'Trakt',
            url: 'https://trakt.tv/shows/taxi-driver-2021',
          ),
          MediaExternalUrl(
            name: 'Bangumi',
            url: 'https://bgm.tv/subject/333333',
          ),
        ],
      );

      final links = buildMediaDetailLinks(series);
      expect(
        links.map((item) => item.label).toList(),
        ['豆瓣', 'IMDb', 'MovieDb', 'TheTVDB', 'Trakt', 'Bangumi'],
      );
      expect(
        links.first.uri.toString(),
        'https://m.douban.com/search/?query=%E6%A8%A1%E8%8C%83%E5%87%BA%E7%A7%9F%E8%BD%A6',
      );
      expect(
        links.firstWhere((item) => item.providerKey == 'trakt').uri.toString(),
        'https://trakt.tv/shows/taxi-driver-2021',
      );
    });

    test('synthesizes Trakt search link and includes Letterboxd for movies', () {
      const movie = MediaDetail(
        id: 'movie-1',
        name: 'Interstellar',
        type: 'Movie',
        isFolder: false,
        providerIds: {
          'Tmdb': '157336',
          'Imdb': 'tt0816692',
        },
      );

      final links = buildMediaDetailLinks(movie);
      expect(
        links.map((item) => item.label).toList(),
        ['豆瓣', 'IMDb', 'MovieDb', 'Trakt', 'Letterboxd'],
      );
      expect(
        links.firstWhere((item) => item.providerKey == 'trakt').uri.toString(),
        'https://trakt.tv/search/imdb/tt0816692',
      );
      expect(
        links
            .firstWhere((item) => item.providerKey == 'letterboxd')
            .uri
            .toString(),
        'https://letterboxd.com/tmdb/157336',
      );
    });
  });

  group('buildMediaDetailInfo', () {
    test('builds video, audio, subtitle cards and 3-line footer matching Emby payload', () {
      final createdLocal = DateTime(2025, 11, 23, 5, 25, 20);
      final episodeJson = <String, dynamic>{
        'Id': 'ep-1',
        'Name': '第 1 集',
        'Type': 'Episode',
        'IsFolder': false,
        'DateCreated': createdLocal.toIso8601String(),
        'Path': '/media/Korean/模范出租车/Season 1/模范出租车 - S01E01.mp4',
        'Studios': const [
          {'Name': 'SBS'},
        ],
        'MediaSources': [
          {
            'Id': 'src-1',
            'Name': '模范出租车 - S01E01',
            'Path': '/media/Korean/模范出租车/Season 1/模范出租车 - S01E01.mp4',
            'Container': 'mp4',
            'Size': (1.50 * 1024 * 1024 * 1024).round(),
            'Bitrate': 3208000,
            'MediaStreams': [
              {
                'Type': 'Video',
                'DisplayTitle': '1080p H264',
                'Codec': 'h264',
                'Width': 1920,
                'Height': 1080,
                'AverageFrameRate': 23.976025,
                'BitRate': 3002000,
                'VideoRange': 'SDR',
                'Profile': 'High',
                'Level': 40.0,
                'AspectRatio': '16:9',
                'IsInterlaced': false,
                'BitDepth': 8,
                'PixelFormat': 'yuv420p',
              },
              {
                'Type': 'Audio',
                'DisplayTitle': 'Korean EAC3 stereo',
                'DisplayLanguage': 'Korean',
                'Language': 'kor',
                'ChannelLayout': 'stereo',
                'Channels': 2,
                'Codec': 'eac3',
                'BitRate': 125000,
                'SampleRate': 48000,
                'IsExternal': false,
                'IsDefault': true,
              },
              {
                'Type': 'Subtitle',
                'DisplayTitle': '简体中文 ASS',
                'DisplayLanguage': 'Chinese Simplified',
                'Language': 'chi',
                'Codec': 'ass',
                'IsExternal': true,
                'IsDefault': false,
                'IsForced': false,
              },
            ],
          },
        ],
      };

      final stageSeries = MediaDetail(
        id: 'series-1',
        name: '模范出租车',
        type: 'Series',
        isFolder: true,
        studios: const ['SBS'],
      );
      final episode = MediaDetail.fromJson(episodeJson, const []);
      final info = buildMediaDetailInfo(
        episode,
        episode.mediaVersions.single,
        stageDetail: stageSeries,
        serverName: 'nyamedia',
      );

      expect(info.cards.length, 3);

      final video = info.cards[0];
      expect(video.kind, MediaDetailInfoCardKind.video);
      expect(video.title, '视频');
      expect(video.fields, [
        ('标题', '1080p H264'),
        ('编码', 'h264'),
        ('分辨率', '1920x1080'),
        ('帧率', '23.976025'),
        ('比特率', '3002kbps'),
        ('动态范围', 'SDR'),
        ('配置', 'High'),
        ('等级', '40.0'),
        ('长宽比', '16:9'),
        ('交错', '否'),
        ('位深', '8'),
        ('像素格式', 'yuv420p'),
      ]);

      final audio = info.cards[1];
      expect(audio.kind, MediaDetailInfoCardKind.audio);
      expect(audio.title, '音频');
      expect(audio.fields, [
        ('标题', 'Korean EAC3 stereo'),
        ('语言', 'Korean'),
        ('布局', 'stereo'),
        ('声道', '2'),
        ('编码', 'eac3'),
        ('比特率', '125kbps'),
        ('采样率', '48000Hz'),
        ('外部', '否'),
        ('默认', '是'),
      ]);

      final subtitle = info.cards[2];
      expect(subtitle.kind, MediaDetailInfoCardKind.subtitle);
      expect(subtitle.title, '字幕');
      expect(subtitle.fields, [
        ('标题', '简体中文 ASS'),
        ('语言', 'Chinese Simplified'),
        ('编码', 'ass'),
        ('外部', '是'),
        ('默认', '否'),
        ('强制', '否'),
      ]);

      expect(info.footerLines, [
        'SBS',
        '模范出租车 - S01E01.mp4',
        'nyamedia 2025-11-23 05:25:20 MP4 · 1.50 GB · 3.208 Mbps',
      ]);
      expect(info.footerLines[1], isNot(contains('/media/')));
    });
  });

  testWidgets(
    'Cupertino detail page renders links row and media info cards cleanly',
    (tester) async {
      const downloads = MethodChannel('cove_player/offline_downloads');
      const events = MethodChannel('cove_player/offline_download_events');
      const castEvents = MethodChannel('cove_player/cast_events');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(downloads, (call) async {
        if (call.method == 'status') {
          return {
            'id': 'server-1:movie-1',
            'title': '模范出租车',
            'state': 'none',
            'bytesDownloaded': 0,
            'contentLength': 0,
          };
        }
        return null;
      });
      messenger.setMockMethodCallHandler(events, (_) async => null);
      messenger.setMockMethodCallHandler(castEvents, (_) async => null);
      addTearDown(() => messenger.setMockMethodCallHandler(downloads, null));
      addTearDown(() => messenger.setMockMethodCallHandler(events, null));
      addTearDown(() => messenger.setMockMethodCallHandler(castEvents, null));

      final createdLocal = DateTime(2025, 11, 23, 5, 25, 20);
      final repository = MediaServerRepository(
        client: _FakeDetailClient({
          'Items': [
            {
              'Id': 'movie-1',
              'Name': '模范出租车',
              'Type': 'Movie',
              'IsFolder': false,
              'DateCreated': createdLocal.toIso8601String(),
              'Path': '/media/Korean/模范出租车 - S01E01.mp4',
              'Studios': const [
                {'Name': 'SBS'},
              ],
              'ProviderIds': const {
                'Tmdb': '114410',
                'Imdb': 'tt13759970',
                'Tvdb': '393409',
              },
              'ExternalUrls': const [
                {
                  'Name': 'IMDb',
                  'Url': 'https://www.imdb.com/title/tt13759970',
                },
                {
                  'Name': 'MovieDb',
                  'Url': 'https://www.themoviedb.org/movie/114410',
                },
                {
                  'Name': 'TheTVDB',
                  'Url': 'https://thetvdb.com/dereferrer/movie/393409',
                },
              ],
              'UserData': {'IsFavorite': false, 'PlaybackPositionTicks': 0},
              'MediaSources': [
                {
                  'Id': 'src-1',
                  'Name': '主文件',
                  'Path': '/media/Korean/模范出租车 - S01E01.mp4',
                  'Container': 'mp4',
                  'Size': (1.50 * 1024 * 1024 * 1024).round(),
                  'Bitrate': 3208000,
                  'MediaStreams': [
                    {
                      'Type': 'Video',
                      'DisplayTitle': '1080p H264',
                      'Codec': 'h264',
                      'Width': 1920,
                      'Height': 1080,
                      'AverageFrameRate': 23.976025,
                      'BitRate': 3002000,
                      'VideoRange': 'SDR',
                      'Profile': 'High',
                      'Level': 40.0,
                      'AspectRatio': '16:9',
                      'IsInterlaced': false,
                      'BitDepth': 8,
                      'PixelFormat': 'yuv420p',
                    },
                    {
                      'Type': 'Audio',
                      'DisplayTitle': 'Korean EAC3 stereo',
                      'DisplayLanguage': 'Korean',
                      'ChannelLayout': 'stereo',
                      'Channels': 2,
                      'Codec': 'eac3',
                      'BitRate': 125000,
                      'SampleRate': 48000,
                      'IsExternal': false,
                      'IsDefault': true,
                    },
                  ],
                },
              ],
            },
          ],
        }),
      );
      addTearDown(repository.dispose);

      const server = Server(
        id: 'server-1',
        kind: ServerKind.emby,
        url: 'https://emby.example.com',
        token: 'token',
        userId: 'user-1',
        userName: 'Alice',
        deviceId: 'device',
        serverName: 'nyamedia',
      );

      await tester.pumpWidget(
        MaterialApp(
          home: CoveDesignSystemScope(
            style: CoveInterfaceStyle.cupertino,
            child: AppDisplayLayoutScope(
              media: MediaBrowseLayout.fromPreferences(AppPreferences()),
              imageQuality: ImageQuality.standard,
              child: MediaDetailPage(
                server: server,
                item: const MediaItem(
                  id: 'movie-1',
                  name: '模范出租车',
                  type: 'Movie',
                  isFolder: false,
                ),
                preferences: AppPreferences(),
                repository: repository,
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.scrollUntilVisible(
        find.text('媒体信息'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pump(const Duration(milliseconds: 200));

      expect(find.text('链接', skipOffstage: false), findsOneWidget);
      expect(find.text('豆瓣', skipOffstage: false), findsOneWidget);
      expect(find.text('IMDb', skipOffstage: false), findsAtLeastNWidgets(1));
      expect(find.text('MovieDb', skipOffstage: false), findsOneWidget);
      expect(find.text('TheTVDB', skipOffstage: false), findsAtLeastNWidgets(1));
      expect(find.text('Trakt', skipOffstage: false), findsAtLeastNWidgets(1));
      expect(find.text('Letterboxd', skipOffstage: false), findsOneWidget);
      expect(find.text('媒体信息', skipOffstage: false), findsOneWidget);
      expect(find.text('视频', skipOffstage: false), findsOneWidget);
      expect(find.text('音频', skipOffstage: false), findsOneWidget);
      expect(find.text('yuv420p', skipOffstage: false), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  group('findBestPlaybackSourceIndex & comparePlaybackMediaSourceQuality', () {
    PlaybackMediaSource makeSource({
      required String id,
      int? bitrate,
      int? width,
      int? height,
      double? fps,
      int? sizeBytes,
    }) => PlaybackMediaSource(
      id: id,
      label: id,
      bitrate: bitrate,
      width: width,
      height: height,
      videoFrameRate: fps,
      sizeBytes: sizeBytes,
    );

    test('marks higher-bitrate other server source rather than index 0', () {
      final nya = makeSource(
        id: 'nya',
        bitrate: 976000,
        width: 1920,
        height: 1080,
        fps: 25,
        sizeBytes: 325400000,
      );
      final feiyue = makeSource(
        id: 'feiyue',
        bitrate: 15100000,
        width: 3840,
        height: 2160,
        fps: 60,
        sizeBytes: 4900000000,
      );
      final hohai = makeSource(
        id: 'hohai',
        bitrate: 14800000,
        width: 3840,
        height: 2160,
        fps: 60,
        sizeBytes: 4800000000,
      );
      expect(findBestPlaybackSourceIndex([nya, feiyue, hohai]), 1);
    });

    test('breaks bitrate ties by resolution, fps, then file size', () {
      final fhd24 = makeSource(
        id: 'a',
        bitrate: 8000000,
        width: 1920,
        height: 1080,
        fps: 24,
        sizeBytes: 2000000000,
      );
      final uhd24Small = makeSource(
        id: 'b',
        bitrate: 8000000,
        width: 3840,
        height: 2160,
        fps: 24,
        sizeBytes: 2000000000,
      );
      final uhd60Small = makeSource(
        id: 'c',
        bitrate: 8000000,
        width: 3840,
        height: 2160,
        fps: 60,
        sizeBytes: 2000000000,
      );
      final uhd60Larger = makeSource(
        id: 'd',
        bitrate: 8000000,
        width: 3840,
        height: 2160,
        fps: 60,
        sizeBytes: 3000000000,
      );
      final list = [fhd24, uhd24Small, uhd60Small, uhd60Larger];
      expect(findBestPlaybackSourceIndex(list), 3);

      final sorted = [...list]..sort(comparePlaybackMediaSourceQuality);
      expect(sorted.map((s) => s.id).toList(), ['d', 'c', 'b', 'a']);
    });

    test('returns null for single source and falls back cleanly when bitrates missing', () {
      final only = makeSource(id: 'only', bitrate: 15000000);
      expect(findBestPlaybackSourceIndex([only]), isNull);
      expect(findBestPlaybackSourceIndex([only, null]), isNull);

      final smallNoBitrate = makeSource(
        id: 's',
        width: 1920,
        height: 1080,
        sizeBytes: 1000000000,
      );
      final largeNoBitrate = makeSource(
        id: 'l',
        width: 3840,
        height: 2160,
        sizeBytes: 4000000000,
      );
      expect(
        findBestPlaybackSourceIndex([smallNoBitrate, largeNoBitrate]),
        1,
      );

      final emptyA = makeSource(id: 'ea');
      final emptyB = makeSource(id: 'eb');
      expect(findBestPlaybackSourceIndex([emptyA, emptyB]), isNull);
    });
  });
}

class _FakeDetailClient extends http.BaseClient {
  _FakeDetailClient(this.detailPayload);

  final Map<String, dynamic> detailPayload;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest baseRequest) async {
    final request = baseRequest as http.Request;
    final body = request.url.path.endsWith('/Similar')
        ? jsonEncode({'Items': const []})
        : jsonEncode(detailPayload);
    return http.StreamedResponse(
      Stream.value(utf8.encode(body)),
      200,
      headers: const {'content-type': 'application/json; charset=utf-8'},
    );
  }
}
