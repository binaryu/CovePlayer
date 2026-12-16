import 'dart:convert';

import 'package:cove_player/core/config/cove_app_config.dart';
import 'package:cove_player/core/simkl/simkl_service.dart';
import 'package:cove_player/core/storage/app_preferences.dart';
import 'package:cove_player/features/library/media_item.dart';
import 'package:cove_player/features/library/media_server_repository.dart';
import 'package:cove_player/features/player/device_profile.dart';
import 'package:cove_player/features/player/external_playback_policy.dart';
import 'package:cove_player/features/player/playback_target.dart';
import 'package:cove_player/features/player/player_setting_models.dart';
import 'package:cove_player/features/player/simkl_playback_resume.dart';
import 'package:cove_player/features/servers/server.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

const _embyServer = Server(
  id: 'server-emby-1',
  kind: ServerKind.emby,
  url: 'https://primary.example.com',
  token: 'token-1',
  userId: 'user-1',
  userName: 'Cove',
  deviceId: 'device-1',
  routeOrder: ['https://primary.example.com', 'https://backup.example.com'],
  verifiedRouteUrls: ['https://backup.example.com'],
);

void main() {
  setUp(() {
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
  });

  group('Phase 1A: range probe cache, multi-route fallback, external URL & defaults', () {
    test(
      'range probe caches per server/host across episodes, disables redirect following, and accepts 302',
      () async {
        final client = _RangeProbeClient();
        final repository = MediaServerRepository(client: client);
        addTearDown(repository.dispose);

        final first = await repository.playbackTarget(
          _embyServer,
          'episode-1',
          runtime: PlaybackRuntime.androidMedia3,
        );
        final second = await repository.playbackTarget(
          _embyServer,
          'episode-2',
          runtime: PlaybackRuntime.androidMedia3,
        );

        expect(first.source.path, '/emby/Videos/episode-1/stream.mp4');
        expect(second.source.path, '/emby/Videos/episode-2/stream.mp4');
        // Only the first episode triggers the root + /emby range probe round.
        expect(client.rangeRequests, hasLength(2));
        expect(
          client.rangeRequests.every((request) => request.followRedirects == false),
          isTrue,
        );
      },
    );

    test(
      '_postWithEmbyBase fails over to verified backup route on transport failure and 503',
      () async {
        for (final primaryFailure in ['client_exception', '503']) {
          final client = _PostFailoverClient(primaryFailure: primaryFailure);
          final repository = MediaServerRepository(client: client);
          addTearDown(repository.dispose);

          final target = PlaybackTarget(
            itemId: 'movie-1',
            mediaSourceId: 'source-1',
            playSessionId: 'play-1',
            playMethod: 'DirectStream',
            source: Uri.parse('https://primary.example.com/Videos/movie-1/stream.mp4'),
            headers: const {'X-Emby-Token': 'token-1'},
            mediaHeaders: const {'X-Emby-Token': 'token-1'},
            audioStreams: const [],
            subtitleStreams: const [],
            externalSubtitles: const [],
            resumePosition: Duration.zero,
          );

          await repository.reportStart(_embyServer, target, Duration.zero);

          expect(
            client.hosts,
            equals(['primary.example.com', 'backup.example.com']),
          );
        }
      },
    );

    test(
      '_get fails over to verified backup route in detail() on transport failure',
      () async {
        final client = _GetDetailFailoverClient();
        final repository = MediaServerRepository(client: client);
        addTearDown(repository.dispose);

        final detail = await repository.detail(_embyServer, 'movie-1');

        expect(detail.id, 'movie-1');
        expect(
          client.hosts,
          containsAllInOrder(['primary.example.com', 'backup.example.com']),
        );
      },
    );

    test(
      'when all routes enter cooldown, _getWithEmbyBase still probes the primary route',
      () async {
        final fixedNow = DateTime(2026, 12, 8, 12);
        final client = _AllCooledDownRecoveryClient();
        final repository = MediaServerRepository(
          client: client,
          now: () => fixedNow,
          routeFailureCooldown: const Duration(minutes: 5),
        );
        addTearDown(repository.dispose);

        // First call fails on both routes, putting both on cooldown.
        await expectLater(
          repository.search(_embyServer, 'frieren'),
          throwsA(isA<MediaServerException>()),
        );
        expect(client.attempts, equals(2));

        // Server recovers immediately even though both routes are still inside cooldown.
        client.recovered = true;
        final items = await repository.search(_embyServer, 'frieren');
        expect(items.single.id, 'movie-1');
        expect(client.attempts, equals(3));
      },
    );

    test(
      'ExternalPlaybackPolicy permits server routes and safe external STRM URLs',
      () {
        final serverWithRoutes = _embyServer.copyWith(
          url: 'https://primary.example.com/emby',
        );

        expect(
          ExternalPlaybackPolicy.isSafeServerMediaUrl(
            serverWithRoutes,
            Uri.parse('https://primary.example.com/emby/Videos/1/stream.mp4?ApiKey=k'),
          ),
          isTrue,
        );
        expect(
          ExternalPlaybackPolicy.isSafeServerMediaUrl(
            serverWithRoutes,
            Uri.parse('https://backup.example.com/Videos/1/stream.mp4'),
          ),
          isTrue,
        );
        expect(
          ExternalPlaybackPolicy.isSafeServerMediaUrl(
            serverWithRoutes,
            Uri.parse('https://cdn.example-strm.com/media/video.mkv?sign=abc'),
          ),
          isTrue,
        );
        expect(
          ExternalPlaybackPolicy.isSafeServerMediaUrl(
            serverWithRoutes,
            Uri.parse('http://192.168.1.50:8080/live/stream.ts'),
          ),
          isTrue,
        );

        expect(
          ExternalPlaybackPolicy.isSafeServerMediaUrl(
            serverWithRoutes,
            Uri.parse('file:///tmp/secret.mp4'),
          ),
          isFalse,
        );
        expect(
          ExternalPlaybackPolicy.isSafeServerMediaUrl(
            serverWithRoutes,
            Uri.parse('https://user:pass@cdn.example.com/video.mp4'),
          ),
          isFalse,
        );
        expect(
          ExternalPlaybackPolicy.isSafeServerMediaUrl(
            serverWithRoutes,
            Uri.parse('https://cdn.example.com/video.mp4#frag'),
          ),
          isFalse,
        );
      },
    );

    test(
      'AppPreferences defaults mobile bitrate to 120 Mbps and segment skip policies to showButton',
      () {
        final snapshot = AppPreferences().playbackPreferences();
        expect(snapshot.mobileMaxBitrateMbps, 120);
        expect(snapshot.introSkipPolicy, SegmentSkipPolicy.showButton);
        expect(snapshot.outroSkipPolicy, SegmentSkipPolicy.showButton);
      },
    );
  });

  group('Phase 1B: tolerant source and track fingerprints', () {
    test(
      'PlaybackSourceFingerprint tolerates container and bitDepth variance and rewards release identity',
      () {
        const saved = PlaybackSourceFingerprint(
          label: '[ANi] Frieren - 01 [1080P][Baha][WEB-DL]',
          container: 'mkv',
          videoCodec: 'hevc',
          width: 1920,
          height: 1080,
          bitDepth: 10,
        );
        const nextEpMinorVariance = PlaybackSourceFingerprint(
          label: '[ANi] Frieren - 02 [1080P][Baha][WEB-DL]',
          container: 'mp4',
          videoCodec: 'h265',
          width: 1920,
          height: 1080,
          bitDepth: 8,
        );
        const otherReleaseGroup = PlaybackSourceFingerprint(
          label: '[OtherGroup] Frieren - 02 [1080P]',
          container: 'mp4',
          videoCodec: 'h265',
          width: 1920,
          height: 1080,
          bitDepth: 8,
        );

        final sameReleaseScore = saved.matchScore(nextEpMinorVariance);
        final otherReleaseScore = saved.matchScore(otherReleaseGroup);
        expect(sameReleaseScore, greaterThan(0));
        expect(sameReleaseScore, greaterThan(otherReleaseScore));
      },
    );

    test(
      'PlaybackTrackFingerprint distinguishes zh-Hans/zh-Hant, softly penalizes isExternal/isForced, and keeps wrong language -1',
      () {
        const savedHans = PlaybackTrackFingerprint(
          type: 'subtitle',
          label: '简体中文 ASS',
          language: 'zh-Hans',
          codec: 'ass',
          isExternal: false,
          isForced: false,
        );
        const candidateHansExternal = PlaybackTrackFingerprint(
          type: 'subtitle',
          label: '简中外挂',
          language: 'chi',
          codec: 'ass',
          isExternal: true,
          isForced: false,
        );
        const candidateHant = PlaybackTrackFingerprint(
          type: 'subtitle',
          label: '繁體中文 ASS',
          language: 'zh-Hant',
          codec: 'ass',
          isExternal: false,
          isForced: false,
        );
        const candidateEnglish = PlaybackTrackFingerprint(
          type: 'subtitle',
          label: 'English',
          language: 'eng',
          codec: 'ass',
        );

        final hansScore = savedHans.matchScore(candidateHansExternal);
        final hantScore = savedHans.matchScore(candidateHant);
        expect(hansScore, greaterThan(0));
        expect(hantScore, greaterThan(0));
        expect(hansScore, greaterThan(hantScore));
        expect(savedHans.matchScore(candidateEnglish), -1);
      },
    );
  });

  group('Phase 1C: Emby chapters Fields=Chapters & fallback', () {
    test(
      'Emby chapters queries /Items with Fields=Chapters first and preserves MarkerType',
      () async {
        final client = _EmbyChaptersClient();
        final repository = MediaServerRepository(client: client);
        addTearDown(repository.dispose);

        final chapters = await repository.chapters(_embyServer, 'episode-1');

        expect(client.paths, ['/Items']);
        expect(chapters, hasLength(2));
        expect(chapters[0].markerType, 'introstart');
        expect(chapters[1].markerType, 'creditsstart');
      },
    );

    test(
      'Emby chapters falls back to /Items/id/Chapters when /Items returns empty',
      () async {
        final client = _EmbyChaptersFallbackClient();
        final repository = MediaServerRepository(client: client);
        addTearDown(repository.dispose);

        final chapters = await repository.chapters(_embyServer, 'episode-1');

        expect(client.paths, ['/Items', '/Items/episode-1/Chapters']);
        expect(chapters.single.name, 'Fallback Opening');
      },
    );
  });

  group('Phase 1D: non-blocking Simkl resume & 30s tolerance', () {
    testWidgets(
      'resolveSimklPlayback returns without modal on error, cross-episode conflict, unknown runtime, and <= 30s diff',
      (tester) async {
        final repository = MediaServerRepository(
          client: _EmptySimklMetaClient(),
        );
        addTearDown(repository.dispose);
        const server = Server(
          id: 'server-jf-1',
          kind: ServerKind.jellyfin,
          url: 'https://jf.example.com',
          token: 'token-1',
          userId: 'user-1',
          userName: 'Cove',
          deviceId: 'device-1',
        );

        late BuildContext rootContext;
        await tester.pumpWidget(
          MaterialApp(
            home: Builder(
              builder: (context) {
                rootContext = context;
                return const SizedBox.shrink();
              },
            ),
          ),
        );

        final movie = MediaItem(
          id: 'movie-1',
          name: 'Test Movie',
          type: 'Movie',
          isFolder: false,
          providerIds: const {'Imdb': 'tt1234567'},
          runtimeTicks: const Duration(minutes: 100).inMicroseconds * 10,
          resumeTicks: const Duration(minutes: 10).inMicroseconds * 10,
        );

        // 1. <= 30s diff (20s diff over 100m = ~0.333% -> 10m20s vs 10m00s) -> silent!
        final simklWithin30s = _FakeSimklService(
          record: const SimklPlaybackRecord(progress: 10.333),
        );
        final r1 = await resolveSimklPlayback(
          context: rootContext,
          simkl: simklWithin30s,
          repository: repository,
          server: server,
          item: movie,
        );
        await tester.pump();
        expect(find.byType(Dialog), findsNothing);
        expect(r1?.position, const Duration(minutes: 10));
        expect(r1?.preserveRemoteProgress, isFalse);

        // 2. Cross-episode conflict -> silent preserveRemote!
        final simklConflict = _FakeSimklService(
          record: const SimklPlaybackRecord(
            progress: 50,
            season: 1,
            episode: 2,
            sameEpisode: false,
          ),
        );
        final r2 = await resolveSimklPlayback(
          context: rootContext,
          simkl: simklConflict,
          repository: repository,
          server: server,
          item: movie,
          serverPosition: const Duration(minutes: 3),
        );
        await tester.pump();
        expect(find.byType(Dialog), findsNothing);
        expect(r2?.preserveRemoteProgress, isTrue);
        expect(r2?.position, const Duration(minutes: 3));

        // 3. Unknown runtime (runtimeTicks == 0) -> silent preserveRemote!
        final zeroRuntimeMovie = MediaItem(
          id: 'movie-zero',
          name: 'Zero Runtime',
          type: 'Movie',
          isFolder: false,
          providerIds: const {'Imdb': 'tt1234567'},
          runtimeTicks: 0,
        );
        final r3 = await resolveSimklPlayback(
          context: rootContext,
          simkl: _FakeSimklService(
            record: const SimklPlaybackRecord(progress: 40),
          ),
          repository: repository,
          server: server,
          item: zeroRuntimeMovie,
          serverPosition: const Duration(minutes: 5),
        );
        await tester.pump();
        expect(find.byType(Dialog), findsNothing);
        expect(r3?.preserveRemoteProgress, isTrue);

        // 4. Simkl error -> silent preserveRemote!
        final simklError = _FakeSimklService(error: const SimklException('offline'));
        final r4 = await resolveSimklPlayback(
          context: rootContext,
          simkl: simklError,
          repository: repository,
          server: server,
          item: movie,
          serverPosition: const Duration(minutes: 2),
        );
        await tester.pump();
        expect(find.byType(Dialog), findsNothing);
        expect(r4?.preserveRemoteProgress, isTrue);
        expect(simklError.reportedError, isA<SimklException>());
      },
    );
  });
}

class _RangeProbeClient extends http.BaseClient {
  final List<http.BaseRequest> rangeRequests = [];

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    if (request.headers['Range'] == 'bytes=0-0') {
      rangeRequests.add(request);
      if (request.url.path.startsWith('/emby/')) {
        return http.StreamedResponse(
          Stream.value(const <int>[]),
          302,
          headers: const {'location': 'https://cdn.example.com/file.mp4'},
        );
      }
      return http.StreamedResponse(Stream.value(const <int>[]), 404);
    }
    if (request.method == 'POST' && request.url.path.endsWith('/PlaybackInfo')) {
      final parts = request.url.pathSegments;
      final itemId = parts[parts.length - 2];
      return http.StreamedResponse(
        Stream.value(
          utf8.encode(
            jsonEncode({
              'PlaySessionId': 'session-$itemId',
              'MediaSources': [
                {
                  'Id': 'source-$itemId',
                  'Container': 'mp4',
                  'Protocol': 'Http',
                  'SupportsDirectPlay': true,
                  'SupportsDirectStream': true,
                  'DirectStreamUrl': '/Videos/$itemId/stream.mp4',
                  'MediaStreams': const [],
                },
              ],
            }),
          ),
        ),
        200,
        headers: const {'content-type': 'application/json'},
      );
    }
    return http.StreamedResponse(Stream.value(const <int>[]), 404);
  }
}

class _PostFailoverClient extends http.BaseClient {
  _PostFailoverClient({required this.primaryFailure});

  final String primaryFailure;
  final List<String> hosts = [];

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    hosts.add(request.url.host);
    if (request.url.host == 'primary.example.com') {
      if (primaryFailure == 'client_exception') {
        throw http.ClientException('connection reset', request.url);
      }
      return http.StreamedResponse(Stream.value(const <int>[]), 503);
    }
    return http.StreamedResponse(Stream.value(const <int>[]), 204);
  }
}

class _GetDetailFailoverClient extends http.BaseClient {
  final List<String> hosts = [];

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    hosts.add(request.url.host);
    if (request.url.host == 'primary.example.com') {
      throw http.ClientException('primary unreachable', request.url);
    }
    if (request.url.path == '/Items') {
      return http.StreamedResponse(
        Stream.value(
          utf8.encode(
            jsonEncode({
              'Items': [
                {'Id': 'movie-1', 'Name': 'Movie 1', 'Type': 'Movie'},
              ],
            }),
          ),
        ),
        200,
        headers: const {'content-type': 'application/json'},
      );
    }
    return http.StreamedResponse(
      Stream.value(utf8.encode(jsonEncode(const <String, Object>{}))),
      200,
      headers: const {'content-type': 'application/json'},
    );
  }
}

class _AllCooledDownRecoveryClient extends http.BaseClient {
  int attempts = 0;
  bool recovered = false;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    attempts++;
    if (!recovered) {
      throw http.ClientException('offline', request.url);
    }
    return http.StreamedResponse(
      Stream.value(
        utf8.encode(
          jsonEncode({
            'Items': [
              {
                'Id': 'movie-1',
                'Name': 'Frieren',
                'Type': 'Movie',
                'IsFolder': false,
              },
            ],
          }),
        ),
      ),
      200,
      headers: const {'content-type': 'application/json'},
    );
  }
}

class _EmbyChaptersClient extends http.BaseClient {
  final List<String> paths = [];

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    paths.add(request.url.path);
    if (request.url.path == '/Items') {
      return http.StreamedResponse(
        Stream.value(
          utf8.encode(
            jsonEncode({
              'Items': [
                {
                  'Id': 'episode-1',
                  'Name': 'Episode 1',
                  'Type': 'Episode',
                  'Chapters': [
                    {
                      'Name': 'Intro',
                      'StartPositionTicks': 0,
                      'MarkerType': 'IntroStart',
                    },
                    {
                      'Name': 'Credits',
                      'StartPositionTicks': 12000000000,
                      'MarkerType': 'CreditsStart',
                    },
                  ],
                },
              ],
            }),
          ),
        ),
        200,
        headers: const {'content-type': 'application/json'},
      );
    }
    return http.StreamedResponse(Stream.value(const <int>[]), 404);
  }
}

class _EmbyChaptersFallbackClient extends http.BaseClient {
  final List<String> paths = [];

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    paths.add(request.url.path);
    if (request.url.path == '/Items') {
      return http.StreamedResponse(
        Stream.value(
          utf8.encode(
            jsonEncode({
              'Items': [
                {'Id': 'episode-1', 'Name': 'Episode 1', 'Chapters': const []},
              ],
            }),
          ),
        ),
        200,
        headers: const {'content-type': 'application/json'},
      );
    }
    if (request.url.path == '/Items/episode-1/Chapters') {
      return http.StreamedResponse(
        Stream.value(
          utf8.encode(
            jsonEncode([
              {'StartPositionTicks': 0, 'Name': 'Fallback Opening'},
            ]),
          ),
        ),
        200,
        headers: const {'content-type': 'application/json'},
      );
    }
    return http.StreamedResponse(Stream.value(const <int>[]), 404);
  }
}

class _EmptySimklMetaClient extends http.BaseClient {
  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async =>
      http.StreamedResponse(
        Stream.value(utf8.encode(jsonEncode({'Items': const []}))),
        200,
        headers: const {'content-type': 'application/json'},
      );
}

class _FakeSimklService extends SimklService {
  _FakeSimklService({this.record, this.error}) : super(const CoveAppConfig());

  final SimklPlaybackRecord? record;
  final Object? error;
  Object? reportedError;

  @override
  bool get playbackSyncEnabled => true;

  @override
  int get playbackSyncRevision => 1;

  @override
  Future<void> load() async {}

  @override
  Future<SimklPlaybackRecord?> playbackProgress(
    Map<String, Object> media, {
    required int syncRevision,
  }) async {
    if (error != null) throw error!;
    return record;
  }

  @override
  void reportSyncError(Object error) {
    reportedError = error;
  }
}
