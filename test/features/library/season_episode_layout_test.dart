import 'dart:convert';

import 'package:cove_player/app/display_layout.dart';
import 'package:cove_player/app/router.dart';
import 'package:cove_player/core/storage/app_preferences.dart';
import 'package:cove_player/features/library/media_detail_page.dart';
import 'package:cove_player/features/library/media_item.dart';
import 'package:cove_player/features/library/media_server_repository.dart';
import 'package:cove_player/features/servers/server.dart';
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

void main() {
  testWidgets(
    'season episode browser is content-only and keeps its queue in grid mode',
    (tester) async {
      _mockOfflineDownloads();
      final repository = MediaServerRepository(
        client: _FakeClient(_seasonRequests),
      );
      addTearDown(repository.dispose);
      ServerMediaItemArguments? opened;

      await tester.pumpWidget(
        _detailHarness(
          repository: repository,
          onDetailRoute: (arguments) {
            opened = arguments;
          },
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Repeated credits'), findsNothing);
      expect(find.text('Season overview'), findsNothing);
      expect(find.text('剧集'), findsNothing);
      expect(find.text('2 集'), findsNothing);
      expect(
        find.byKey(const ValueKey('season-episode-episode-1')),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('season-episode-grid')), findsNothing);

      final layoutToggle = find.byKey(
        const ValueKey('season-episode-layout-toggle'),
      );
      expect(layoutToggle, findsOneWidget);
      final logicalHeight =
          tester.view.physicalSize.height / tester.view.devicePixelRatio;
      expect(
        tester.getBottomRight(layoutToggle).dy,
        lessThanOrEqualTo(logicalHeight - 12),
      );
      await tester.tap(layoutToggle);
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('season-episode-grid')), findsOneWidget);
      final grid = tester.widget<GridView>(
        find.byKey(const ValueKey('season-episode-grid')),
      );
      expect(
        (grid.gridDelegate as SliverGridDelegateWithFixedCrossAxisCount)
            .crossAxisCount,
        6,
      );
      final gridEpisode = find.byKey(
        const ValueKey('season-episode-grid-episode-2'),
      );
      await tester.ensureVisible(gridEpisode);
      await tester.pumpAndSettle();
      await tester.tap(gridEpisode);
      await tester.pumpAndSettle();

      expect(opened?.item.id, 'episode-2');
      expect(opened?.playbackQueue.map((item) => item.id), [
        'episode-1',
        'episode-2',
      ]);
    },
  );

  testWidgets('resume episode loads more episodes and supports quick jump', (
    tester,
  ) async {
    _mockOfflineDownloads();
    final repository = MediaServerRepository(
      client: _FakeClient(_episodeRequests),
    );
    addTearDown(repository.dispose);
    ServerMediaItemArguments? opened;

    await tester.pumpWidget(
      MaterialApp(
        onGenerateRoute: (settings) {
          if (settings.name == AppRoutes.detail) {
            opened = settings.arguments! as ServerMediaItemArguments;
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
              id: 'episode-1',
              name: 'First',
              type: 'Episode',
              isFolder: false,
            ),
            preferences: AppPreferences(),
            repository: repository,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('episode-context-strip')), findsOneWidget);
    final previous = find.byKey(const ValueKey('episode-previous'));
    final jump = find.byKey(const ValueKey('episode-quick-jump'));
    final next = find.byKey(const ValueKey('episode-next'));
    expect(jump, findsOneWidget);
    expect(tester.getCenter(previous).dx, lessThan(tester.getCenter(jump).dx));
    expect(tester.getCenter(jump).dx, lessThan(tester.getCenter(next).dx));
    expect(
      tester
          .widget<Material>(
            find.byKey(const ValueKey('episode-context-surface-episode-1')),
          )
          .color,
      Colors.transparent,
    );
    final mediaSummary = find.byKey(const ValueKey('episode-media-summary'));
    final playbackActions = find.byKey(const ValueKey('media-detail-actions'));
    final overview = find.byKey(const ValueKey('media-detail-overview'));
    expect(
      tester.getTopLeft(mediaSummary).dy,
      lessThan(tester.getTopLeft(playbackActions).dy),
    );
    expect(
      tester.getTopLeft(playbackActions).dy,
      lessThan(tester.getTopLeft(overview).dy),
    );
    expect(
      tester.getTopLeft(overview).dy,
      lessThan(tester.getTopLeft(jump).dy),
    );
    await tester.scrollUntilVisible(
      jump,
      240,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(jump);
    await tester.pumpAndSettle();
    expect(find.text('跳转到'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '2');
    await tester.tap(find.text('跳转'));
    await tester.pumpAndSettle();

    expect(opened?.item.id, 'episode-2');
    expect(opened?.playbackQueue.map((item) => item.id), [
      'episode-1',
      'episode-2',
    ]);
  });
}

Widget _detailHarness({
  required MediaServerRepository repository,
  required ValueChanged<ServerMediaItemArguments> onDetailRoute,
}) => MaterialApp(
  onGenerateRoute: (settings) {
    if (settings.name == AppRoutes.detail) {
      onDetailRoute(settings.arguments! as ServerMediaItemArguments);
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
        id: 'season-1',
        name: 'Season one',
        type: 'Season',
        isFolder: true,
      ),
      preferences: AppPreferences(),
      repository: repository,
    ),
  ),
);

http.Response _seasonRequests(http.Request request) =>
    switch (request.url.path) {
      '/Items' => _jsonResponse({
        'Items': [
          {
            'Id': 'season-1',
            'Name': 'Season one',
            'Type': 'Season',
            'IsFolder': true,
            'SeriesId': 'series-1',
            'Overview': 'Season overview',
            'People': [
              {'Id': 'person-1', 'Name': 'Repeated credits', 'Type': 'Actor'},
            ],
          },
        ],
      }),
      '/Shows/series-1/Episodes' => _jsonResponse({
        'Items': [
          {
            'Id': 'episode-1',
            'Name': 'First',
            'Type': 'Episode',
            'IsFolder': false,
            'ParentIndexNumber': 1,
            'IndexNumber': 1,
          },
          {
            'Id': 'episode-2',
            'Name': 'Second',
            'Type': 'Episode',
            'IsFolder': false,
            'ParentIndexNumber': 1,
            'IndexNumber': 2,
          },
        ],
      }),
      _ => throw StateError('Unexpected request: ${request.url}'),
    };

http.Response _episodeRequests(http.Request request) =>
    switch (request.url.path) {
      '/Items' => _jsonResponse({
        'Items': [
          {
            'Id': 'episode-1',
            'Name': 'First',
            'Type': 'Episode',
            'IsFolder': false,
            'Overview': 'Episode overview',
            'SeriesId': 'series-1',
            'SeasonId': 'season-1',
            'SeriesName': 'Example show',
            'ParentIndexNumber': 1,
            'IndexNumber': 1,
            'MediaSources': [
              {
                'Id': 'source-1',
                'Name': '1080p',
                'Container': 'mkv',
                'MediaStreams': [
                  {'Type': 'Audio', 'Codec': 'aac', 'Language': 'jpn'},
                  {'Type': 'Subtitle', 'Codec': 'srt', 'Language': 'chi'},
                ],
              },
            ],
          },
        ],
      }),
      '/Items/episode-1/PlaybackInfo' => _jsonResponse({
        'MediaSources': [
          {
            'Id': 'source-1',
            'Name': '1080p',
            'Container': 'mkv',
            'MediaStreams': [
              {'Type': 'Audio', 'Codec': 'aac', 'Language': 'jpn'},
              {'Type': 'Subtitle', 'Codec': 'srt', 'Language': 'chi'},
            ],
          },
        ],
      }),
      '/Shows/series-1/Episodes' => _jsonResponse({
        'Items': [
          {
            'Id': 'episode-1',
            'Name': 'First',
            'Type': 'Episode',
            'IsFolder': false,
            'SeriesId': 'series-1',
            'SeasonId': 'season-1',
            'ParentIndexNumber': 1,
            'IndexNumber': 1,
          },
          {
            'Id': 'episode-2',
            'Name': 'Second',
            'Type': 'Episode',
            'IsFolder': false,
            'SeriesId': 'series-1',
            'SeasonId': 'season-1',
            'ParentIndexNumber': 1,
            'IndexNumber': 2,
          },
        ],
      }),
      _ => throw StateError('Unexpected request: ${request.url}'),
    };

void _mockOfflineDownloads() {
  const downloads = MethodChannel('cove_player/offline_downloads');
  const events = MethodChannel('cove_player/offline_download_events');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  messenger.setMockMethodCallHandler(downloads, (call) async {
    if (call.method == 'status') {
      return {
        'id': 'server-1:season-1',
        'title': 'Season one',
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

class _FakeClient extends http.BaseClient {
  _FakeClient(this.handler);

  final http.Response Function(http.Request request) handler;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest baseRequest) async {
    final request = baseRequest as http.Request;
    final response = handler(request);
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

http.Response _jsonResponse(Object value) => http.Response(
  jsonEncode(value),
  200,
  headers: const {'content-type': 'application/json'},
);
