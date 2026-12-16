import 'dart:convert';

import 'package:cove_player/app/display_layout.dart';
import 'package:cove_player/app/router.dart';
import 'package:cove_player/core/storage/app_preferences.dart';
import 'package:cove_player/features/library/media_detail_page.dart';
import 'package:cove_player/features/library/media_item.dart';
import 'package:cove_player/features/library/media_server_repository.dart';
import 'package:cove_player/features/servers/server.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/services.dart';
import 'package:flutter/material.dart';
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
  test('发现播放列表和合集使用两次只读项目查询', () async {
    final client = _FakeClient((request) {
      expect(request.method, 'GET');
      expect(request.url.path, '/Users/user-1/Items');
      expect(request.url.queryParameters['Recursive'], 'true');
      return switch (request.url.queryParameters['IncludeItemTypes']) {
        'Playlist' => _jsonResponse({
          'Items': [
            {'Id': 'playlist-1', 'Name': '通勤播放列表', 'Type': 'Playlist'},
          ],
          'TotalRecordCount': 1,
        }),
        'BoxSet' => _jsonResponse({
          'Items': [
            {'Id': 'box-1', 'Name': '科幻合集', 'Type': 'BoxSet', 'IsFolder': true},
          ],
          'TotalRecordCount': 1,
        }),
        _ => throw StateError('unexpected collection type'),
      };
    });
    final repository = MediaServerRepository(client: client);
    addTearDown(repository.dispose);

    final items = await repository.collections(_server);

    expect(items.map((item) => item.id), ['playlist-1', 'box-1']);
    expect(items.first.isPlaylist, isTrue);
    expect(items.last.isBoxSet, isTrue);
  });

  test('播放列表详情使用专用接口并保留服务端顺序', () async {
    final client = _FakeClient(
      (request) {
        expect(request.method, 'GET');
        expect(request.url.path, '/Playlists/playlist-1/Items');
        expect(request.url.queryParameters['UserId'], 'user-1');
        expect(request.url.queryParameters.containsKey('SortBy'), isFalse);
        return _jsonResponse({
          'Items': [
            {'Id': 'episode-2', 'Name': '第二项', 'Type': 'Episode'},
            {'Id': 'movie-1', 'Name': '第一项', 'Type': 'Movie'},
            {
              'Id': 'folder-1',
              'Name': '不可播放项',
              'Type': 'Folder',
              'IsFolder': true,
            },
          ],
        });
      },
      firstResponse: _jsonResponse({
        'Items': [
          {
            'Id': 'playlist-1',
            'Name': '通勤播放列表',
            'Type': 'Playlist',
            'IsFolder': true,
          },
        ],
      }),
    );
    final repository = MediaServerRepository(client: client);
    addTearDown(repository.dispose);

    final detail = await repository.detail(_server, 'playlist-1');

    expect(detail.isPlaylist, isTrue);
    expect(detail.children.map((item) => item.id), [
      'episode-2',
      'movie-1',
      'folder-1',
    ]);
    expect(detail.playableChildren.map((item) => item.id), [
      'episode-2',
      'movie-1',
    ]);
    expect(detail.playableItem?.id, 'episode-2');
  });

  test('合集详情只读取直接子项且不能直接播放', () async {
    final client = _FakeClient(
      (request) {
        expect(request.method, 'GET');
        expect(request.url.path, '/Users/user-1/Items');
        expect(request.url.queryParameters['ParentId'], 'box-1');
        expect(request.url.queryParameters['Recursive'], 'false');
        return _jsonResponse({
          'Items': [
            {'Id': 'movie-2', 'Name': '合集影片', 'Type': 'Movie'},
          ],
        });
      },
      firstResponse: _jsonResponse({
        'Items': [
          {'Id': 'box-1', 'Name': '科幻合集', 'Type': 'BoxSet', 'IsFolder': true},
        ],
      }),
    );
    final repository = MediaServerRepository(client: client);
    addTearDown(repository.dispose);

    final detail = await repository.detail(_server, 'box-1');

    expect(detail.isBoxSet, isTrue);
    expect(detail.playableItem, isNull);
    expect(detail.playableChildren.single.id, 'movie-2');
  });

  testWidgets('播放列表只将可播放项按服务端顺序加入队列', (tester) async {
    _mockOfflineDownloads();
    final repository = MediaServerRepository(
      client: _FakeClient(_playlistRequests),
      isWifiConnection: () async => true,
    );
    addTearDown(repository.dispose);
    PlayerRouteArguments? routed;

    await tester.pumpWidget(
      _detailHarness(
        item: const MediaItem(
          id: 'playlist-1',
          name: '通勤播放列表',
          type: 'Playlist',
          isFolder: true,
        ),
        repository: repository,
        onPlayerRoute: (arguments) => routed = arguments,
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('播放列表内容'), findsOneWidget);
    final playlistItem = find.byKey(const ValueKey('collection-item-movie-1'));
    await tester.ensureVisible(playlistItem);
    await tester.pumpAndSettle();
    await tester.tap(playlistItem);
    await tester.pumpAndSettle();

    expect(routed?.queue.map((item) => item.id), ['episode-2', 'movie-1']);
    expect(routed?.queueIndex, 1);
  });

  testWidgets('合集隐藏播放和下载入口，子项仍可进入详情', (tester) async {
    _mockOfflineDownloads();
    final repository = MediaServerRepository(
      client: _FakeClient(_boxSetRequests),
    );
    addTearDown(repository.dispose);
    ServerMediaItemArguments? opened;

    await tester.pumpWidget(
      _detailHarness(
        item: const MediaItem(
          id: 'box-1',
          name: '科幻合集',
          type: 'BoxSet',
          isFolder: true,
        ),
        repository: repository,
        onDetailRoute: (arguments) => opened = arguments,
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('合集内容'), findsOneWidget);
    expect(find.text('开始播放'), findsNothing);
    expect(find.byTooltip('下载到设备'), findsNothing);
    final collectionItem = find.byKey(
      const ValueKey('collection-item-movie-2'),
    );
    await tester.ensureVisible(collectionItem);
    await tester.pumpAndSettle();
    await tester.tap(collectionItem);
    await tester.pumpAndSettle();
    expect(opened?.item.id, 'movie-2');
  });
}

Widget _detailHarness({
  required MediaItem item,
  required MediaServerRepository repository,
  ValueChanged<PlayerRouteArguments>? onPlayerRoute,
  ValueChanged<ServerMediaItemArguments>? onDetailRoute,
}) => MaterialApp(
  onGenerateRoute: (settings) {
    if (settings.name == AppRoutes.player) {
      onPlayerRoute?.call(settings.arguments! as PlayerRouteArguments);
      return MaterialPageRoute<void>(builder: (_) => const SizedBox());
    }
    if (settings.name == AppRoutes.detail) {
      onDetailRoute?.call(settings.arguments! as ServerMediaItemArguments);
      return MaterialPageRoute<void>(builder: (_) => const SizedBox());
    }
    return null;
  },
  home: AppDisplayLayoutScope(
    media: MediaBrowseLayout.fromPreferences(AppPreferences()),
    imageQuality: ImageQuality.standard,
    child: MediaDetailPage(
      server: _server,
      item: item,
      preferences: AppPreferences(),
      repository: repository,
    ),
  ),
);

http.Response _playlistRequests(http.Request request) {
  return switch (request.url.path) {
    '/Items' => _jsonResponse({
      'Items': [
        {
          'Id': 'playlist-1',
          'Name': '通勤播放列表',
          'Type': 'Playlist',
          'IsFolder': true,
        },
      ],
    }),
    '/Playlists/playlist-1/Items' => _jsonResponse({
      'Items': [
        {'Id': 'episode-2', 'Name': '第二项', 'Type': 'Episode'},
        {'Id': 'movie-1', 'Name': '第一项', 'Type': 'Movie'},
        {'Id': 'folder-1', 'Name': '不可播放项', 'Type': 'Folder', 'IsFolder': true},
      ],
    }),
    '/Items/movie-1/PlaybackInfo' => _jsonResponse({
      'PlaySessionId': 'playlist-session',
      'MediaSources': [
        {
          'Id': 'source-1',
          'SupportsDirectPlay': false,
          'SupportsDirectStream': true,
          'DirectStreamUrl': '/Videos/movie-1/stream.mkv',
        },
      ],
    }),
    '/Items/movie-1/MediaSegments' => _jsonResponse([]),
    '/Items/movie-1/Chapters' => _jsonResponse([]),
    _ => throw StateError('unexpected request: ${request.url}'),
  };
}

http.Response _boxSetRequests(http.Request request) {
  return switch (request.url.path) {
    '/Items' => _jsonResponse({
      'Items': [
        {'Id': 'box-1', 'Name': '科幻合集', 'Type': 'BoxSet', 'IsFolder': true},
      ],
    }),
    '/Users/user-1/Items' => _jsonResponse({
      'Items': [
        {'Id': 'movie-2', 'Name': '合集影片', 'Type': 'Movie'},
      ],
    }),
    _ => throw StateError('unexpected request: ${request.url}'),
  };
}

void _mockOfflineDownloads() {
  const downloads = MethodChannel('cove_player/offline_downloads');
  const events = MethodChannel('cove_player/offline_download_events');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  messenger.setMockMethodCallHandler(downloads, (call) async {
    if (call.method == 'status') {
      return {
        'id': 'server-1:playlist-1',
        'title': 'test',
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
  _FakeClient(this.handler, {this.firstResponse});

  final http.Response Function(http.Request request) handler;
  final http.Response? firstResponse;
  var _requestCount = 0;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest baseRequest) async {
    final request = baseRequest as http.Request;
    final initialResponse = firstResponse;
    final response = _requestCount++ == 0 && initialResponse != null
        ? initialResponse
        : handler(request);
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
