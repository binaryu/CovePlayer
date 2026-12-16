import 'dart:convert';

import 'package:cove_player/features/library/media_item.dart';
import 'package:cove_player/features/library/media_server_repository.dart';
import 'package:cove_player/features/servers/server.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

const _emby = Server(
  id: 'emby-1',
  kind: ServerKind.emby,
  url: 'https://emby.example.com',
  token: 'token',
  userId: 'user-1',
  userName: 'Alice',
  deviceId: 'device-1',
);

const _jellyfin = Server(
  id: 'jellyfin-1',
  kind: ServerKind.jellyfin,
  url: 'https://jellyfin.example.com',
  token: 'token',
  userId: 'user-1',
  userName: 'Alice',
  deviceId: 'device-1',
);

void main() {
  test('媒体用户数据与快照保留已看状态', () {
    final item = MediaItem.fromJson({
      'Id': 'item-1',
      'Name': '影片',
      'Type': 'Movie',
      'IsFolder': false,
      'UserData': {'Played': true},
    });

    expect(item.isPlayed, isTrue);
    expect(MediaItem.fromSnapshotJson(item.toSnapshotJson()).isPlayed, isTrue);
  });

  test('标为已看使用兼容的 PlayedItems POST', () async {
    final client = _FakeClient();
    final repository = MediaServerRepository(client: client);
    addTearDown(repository.dispose);

    await repository.setPlayed(_emby, 'item-1', true);

    final request = client.requests.single;
    expect(request.method, 'POST');
    expect(request.url.path, '/Users/user-1/PlayedItems/item-1');
  });

  test('标为未看区分 Emby 和 Jellyfin 的兼容路由', () async {
    final client = _FakeClient();
    final repository = MediaServerRepository(client: client);
    addTearDown(repository.dispose);

    await repository.setPlayed(_emby, 'item-1', false);
    await repository.setPlayed(_jellyfin, 'item-2', false);

    expect(client.requests[0].method, 'POST');
    expect(
      client.requests[0].url.path,
      '/Users/user-1/PlayedItems/item-1/Delete',
    );
    expect(client.requests[1].method, 'DELETE');
    expect(client.requests[1].url.path, '/UserPlayedItems/item-2');
  });

  test('Jellyfin continue watching uses the dedicated resume endpoint', () async {
    final client = _FakeClient();
    final repository = MediaServerRepository(client: client);
    addTearDown(repository.dispose);

    await repository.resumeItems(_jellyfin);

    final request = client.requests.single;
    expect(request.method, 'GET');
    expect(request.url.path, '/UserItems/Resume');
    expect(request.url.queryParameters, {
      'userId': 'user-1',
      'ExcludeActiveSessions': 'true',
      'IncludeItemTypes': 'Movie,Series,Episode',
      'Fields':
          'Overview,PrimaryImageAspectRatio,ProductionYear,CommunityRating,RecursiveItemCount,UserData,ImageTags,BackdropImageTags,SeriesPrimaryImageTag,RunTimeTicks,SeriesName,SeriesId,SeasonId,IndexNumber,ParentIndexNumber,Path,ProviderIds',
      'EnableImages': 'true',
      'EnableImageTypes': 'Primary,Backdrop',
      'ImageTypeLimit': '1',
      'Limit': '20',
    });
    expect(request.url.queryParameters.containsKey('IsResumable'), isFalse);
    expect(request.url.queryParameters.containsKey('SortBy'), isFalse);
  });

  test('媒体库分面和筛选参数使用服务端字段', () async {
    final client = _FakeClient(
      body: {
        'Genres': ['Drama', 'Comedy'],
        'Studios': ['Studio A'],
        'Years': [2024, '2023', 0],
      },
    );
    final repository = MediaServerRepository(client: client);
    addTearDown(repository.dispose);

    final facets = await repository.libraryFacets(_emby, 'library-1');
    expect(facets.genres, ['Drama', 'Comedy']);
    expect(facets.studios, ['Studio A']);
    expect(facets.years, [2024, 2023]);

    await repository.items(
      _emby,
      'library-1',
      genres: ['Drama', 'Comedy'],
      studios: ['Studio A'],
      year: 2024,
    );
    final request = client.requests.last;
    expect(request.url.queryParameters['Genres'], 'Drama|Comedy');
    expect(request.url.queryParameters['Studios'], 'Studio A');
    expect(request.url.queryParameters['Years'], '2024');
  });

  test('Emby continue watching uses the dedicated resume endpoint', () async {
    final client = _FakeClient();
    final repository = MediaServerRepository(client: client);
    addTearDown(repository.dispose);

    await repository.resumeItems(_emby);

    final request = client.requests.single;
    expect(request.method, 'GET');
    expect(request.url.path, '/Users/user-1/Items/Resume');
    expect(request.url.queryParameters, {
      'ExcludeActiveSessions': 'true',
      'IncludeItemTypes': 'Movie,Series,Episode',
      'Fields':
          'Overview,PrimaryImageAspectRatio,ProductionYear,CommunityRating,RecursiveItemCount,UserData,ImageTags,BackdropImageTags,SeriesPrimaryImageTag,RunTimeTicks,SeriesName,SeriesId,SeasonId,IndexNumber,ParentIndexNumber,Path,ProviderIds',
      'EnableImages': 'true',
      'EnableImageTypes': 'Primary,Backdrop',
      'ImageTypeLimit': '1',
      'Limit': '20',
    });
  });

  test('收藏按类型和排序参数请求服务器', () async {
    final client = _FakeClient();
    final repository = MediaServerRepository(client: client);
    addTearDown(repository.dispose);

    await repository.favorites(
      _emby,
      includeItemTypes: 'Series',
      sortBy: 'DateCreated',
      descending: true,
    );

    final query = client.requests.single.url.queryParameters;
    expect(query['Filters'], 'IsFavorite');
    expect(query['IncludeItemTypes'], 'Series');
    expect(query['SortBy'], 'DateCreated');
    expect(query['SortOrder'], 'Descending');
  });

  test(
    'resume feed respects server progress and excludes finished items and folders',
    () async {
      final client = _FakeClient(
        body: {
          'Items': [
            {
              'Id': 'resume-movie',
              'Name': 'Resume movie',
              'Type': 'Movie',
              'IsFolder': false,
              'RunTimeTicks': 7200000000,
              'UserData': {
                'PlaybackPositionTicks': 1800000000,
                'Played': false,
              },
            },
            {
              'Id': 'unplayed',
              'Name': 'Unplayed',
              'Type': 'Movie',
              'IsFolder': false,
              'RunTimeTicks': 7200000000,
              'UserData': {'PlaybackPositionTicks': 0, 'Played': false},
            },
            {
              'Id': 'finished',
              'Name': 'Finished',
              'Type': 'Movie',
              'IsFolder': false,
              'RunTimeTicks': 7200000000,
              'UserData': {'PlaybackPositionTicks': 7000000000, 'Played': true},
            },
            {
              'Id': 'series-container',
              'Name': 'Series',
              'Type': 'Series',
              'IsFolder': true,
              'UserData': {
                'PlaybackPositionTicks': 1800000000,
                'Played': false,
              },
            },
            {
              'Id': 'near-end',
              'Name': 'Near end',
              'Type': 'Movie',
              'IsFolder': false,
              'RunTimeTicks': 7200000000,
              'UserData': {
                'PlaybackPositionTicks': 7000000000,
                'Played': false,
              },
            },
          ],
        },
      );
      final repository = MediaServerRepository(client: client);
      addTearDown(repository.dispose);

      final items = await repository.resumeItems(_emby);

      expect(items.map((item) => item.id), ['resume-movie', 'unplayed', 'near-end']);
    },
  );

  test('从继续观看移除仅发送 HideFromResume 命令', () async {
    final client = _FakeClient();
    final repository = MediaServerRepository(client: client);
    addTearDown(repository.dispose);

    await repository.hideFromResume(_jellyfin, 'episode-1');

    final request = client.requests.single;
    expect(request.method, 'POST');
    expect(request.url.path, '/UserItems/episode-1/UserData');
    expect(request.url.queryParameters, {'userId': 'user-1'});
    expect(request.headers['content-type'], 'application/json');
    expect(jsonDecode(request.body), {'PlaybackPositionTicks': 0});
  });

  test('Emby retains the HideFromResume command', () async {
    final client = _FakeClient();
    final repository = MediaServerRepository(client: client);
    addTearDown(repository.dispose);

    await repository.hideFromResume(_emby, 'episode-1');

    final request = client.requests.single;
    expect(request.method, 'POST');
    expect(request.url.path, '/Users/user-1/Items/episode-1/HideFromResume');
    expect(request.url.queryParameters, {'Hide': 'true'});
    expect(request.body, isEmpty);
  });

  test('播放状态写入失败时向调用者返回领域错误', () async {
    final client = _FakeClient(statusCode: 500);
    final repository = MediaServerRepository(client: client);
    addTearDown(repository.dispose);

    expect(
      () => repository.setPlayed(_emby, 'item-1', true),
      throwsA(isA<MediaServerException>()),
    );
  });
}

class _FakeClient extends http.BaseClient {
  _FakeClient({this.statusCode = 200, this.body = const {}});

  final int statusCode;
  final Map<String, dynamic> body;
  final List<http.Request> requests = [];

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    requests.add(request as http.Request);
    return http.StreamedResponse(
      Stream.value(utf8.encode(jsonEncode(body))),
      statusCode,
      headers: const {'content-type': 'application/json; charset=utf-8'},
    );
  }
}
