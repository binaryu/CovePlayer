import 'dart:convert';
import 'dart:io';

import 'package:cove_player/features/library/media_server_repository.dart';
import 'package:cove_player/features/player/device_profile.dart';
import 'package:cove_player/features/player/jellyfin_trickplay.dart';
import 'package:cove_player/features/player/playback_target.dart';
import 'package:cove_player/features/servers/server.dart';
import 'package:cove_player/features/servers/server_authenticator.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

const _flavors = [
  _ContractFlavor(
    name: 'Emby',
    kind: ServerKind.emby,
    baseUrl: 'https://emby.example.com',
    productName: 'Emby Server',
  ),
  _ContractFlavor(
    name: 'Jellyfin',
    kind: ServerKind.jellyfin,
    baseUrl: 'https://jellyfin.example.com',
    productName: 'Jellyfin Server',
  ),
  _ContractFlavor(
    name: 'Emya',
    kind: ServerKind.emby,
    baseUrl: 'https://emya.example.com/emby',
    productName: 'Emby compatible',
    lowercaseLogin: true,
  ),
];

void main() {
  for (final flavor in _flavors) {
    group('${flavor.name} contract', () {
      test('login keeps the common authentication contract', () async {
        final requests = <http.Request>[];
        final client = MockClient((request) async {
          requests.add(request);
          if (request.url.path == flavor.path('/Users/AuthenticateByName')) {
            expect(request.method, 'POST');
            expect(
              request.headers['Authorization'],
              startsWith('MediaBrowser '),
            );
            expect(
              request.headers['X-Emby-Authorization'],
              request.headers['Authorization'],
            );
            final body = jsonDecode(request.body);
            if (flavor.lowercaseLogin &&
                body is Map &&
                body['Username'] != null) {
              expect(body, {'Username': 'Alice', 'Pw': 'pw'});
              return http.Response('', 422);
            }
            expect(
              body,
              flavor.lowercaseLogin
                  ? {'username': 'Alice', 'pw': 'pw'}
                  : {'Username': 'Alice', 'Pw': 'pw'},
            );
            return _jsonResponse({
              'User': {'Id': 'user-1', 'Name': 'Alice'},
              'AccessToken': 'token-1',
            });
          }
          if (request.url.path == flavor.path('/System/Info/Public')) {
            expect(request.headers['X-Emby-Token'], 'token-1');
            return _jsonResponse({
              'ServerName': flavor.name,
              'ProductName': flavor.productName,
            });
          }
          throw StateError('Unexpected authentication request: ${request.url}');
        });
        final authenticator = ServerAuthenticator(client: client);
        addTearDown(authenticator.dispose);

        final server = await authenticator.login(
          kind: flavor.kind,
          serverUrl: flavor.baseUrl,
          username: ' Alice ',
          password: 'pw',
        );

        expect(server.url, flavor.baseUrl);
        expect(server.kind, flavor.kind);
        expect(server.userId, 'user-1');
        expect(server.userName, 'Alice');
        expect(server.token, 'token-1');
        expect(server.serverName, flavor.name);
        expect(requests, hasLength(flavor.lowercaseLogin ? 3 : 2));
      });

      test(
        'browse, playback, image, trickplay, and reports share one base',
        () async {
          final requests = <http.Request>[];
          final playbackInfo = File(
            'test/fixtures/playback_info_direct_play.json',
          ).readAsStringSync();
          final trickplayJpeg = File(
            'assets/images/cove_logo.jpg',
          ).readAsBytesSync();
          final client = MockClient((request) async {
            requests.add(request);
            expect(request.headers['X-Emby-Token'], 'token');
            expect(request.headers['Authorization'], contains('Token="token"'));
            final path = request.url.path;
            if (request.method == 'GET' &&
                path == flavor.path('/Users/user-1/Views')) {
              return _itemsResponse([
                {
                  'Id': 'library-1',
                  'Name': 'Movies',
                  'Type': 'CollectionFolder',
                  'IsFolder': true,
                },
              ]);
            }
            if (request.method == 'GET' &&
                path == flavor.path('/Items/Counts')) {
              return _jsonResponse({
                'MovieCount': 1,
                'SeriesCount': 2,
                'EpisodeCount': 3,
              });
            }
            if (request.method == 'GET' &&
                path == flavor.path('/Users/user-1/Items') &&
                request.url.queryParameters['SearchTerm'] == 'Movie') {
              return _itemsResponse([_movieJson]);
            }
            if (request.method == 'GET' &&
                path == flavor.path('/Users/user-1/Items/movie-1')) {
              return _jsonResponse(_folderDetailJson);
            }
            if (request.method == 'GET' && path == flavor.path('/Items')) {
              expect(request.url.queryParameters['Ids'], 'movie-1');
              return _itemsResponse([_folderDetailJson]);
            }
            if (request.method == 'GET' &&
                path == flavor.path('/Users/user-1')) {
              return _jsonResponse({
                'Policy': {'EnableContentDownloading': true},
              });
            }
            if (request.method == 'POST' &&
                path == flavor.path('/Items/movie-1/PlaybackInfo')) {
              final body = jsonDecode(request.body) as Map<String, dynamic>;
              expect(body['DeviceProfile'], isA<Map>());
              expect(body['EnableDirectPlay'], isTrue);
              return http.Response(
                playbackInfo,
                200,
                headers: const {'content-type': 'application/json'},
              );
            }
            if (request.method == 'POST' &&
                path.startsWith(flavor.path('/Sessions/Playing'))) {
              final body = jsonDecode(request.body) as Map<String, dynamic>;
              expect(body['ItemId'], 'movie-1');
              expect(body['PlaySessionId'], 'session-direct-play');
              return http.Response('', 204);
            }
            if (request.method == 'GET' && path.contains('/Trickplay/')) {
              return http.Response.bytes(
                trickplayJpeg,
                200,
                headers: const {'content-type': 'image/jpeg'},
              );
            }
            throw StateError(
              'Unexpected media request: ${request.method} ${request.url}',
            );
          });
          final repository = MediaServerRepository(
            client: client,
            isWifiConnection: () async => true,
          );
          final trickplay = JellyfinTrickplayLoader(client: client);
          addTearDown(repository.dispose);
          addTearDown(trickplay.dispose);
          final server = flavor.server;

          final libraries = await repository.libraries(server);
          final summary = await repository.librarySummary(server);
          final search = await repository.search(server, 'Movie');
          final detail = await repository.detail(server, 'movie-1');
          final image = MediaServerRepository.primaryImageUrl(
            server,
            detail,
            maxHeight: 480,
          );
          final target = await repository.playbackTarget(
            server,
            'movie-1',
            runtime: PlaybackRuntime.androidMedia3,
          );
          await repository.reportStart(
            server,
            target,
            const Duration(seconds: 1),
          );
          await repository.reportProgress(
            server,
            target,
            const Duration(seconds: 2),
            isPaused: false,
          );
          await repository.reportStopped(
            server,
            target,
            const Duration(seconds: 3),
          );
          final preview = await trickplay.load(
            server: server,
            target: PlaybackTarget(
              itemId: 'movie-1',
              mediaSourceId: 'source-direct-play',
              playSessionId: 'session-direct-play',
              playMethod: 'DirectPlay',
              source: Uri.parse('${flavor.baseUrl}/Videos/movie-1'),
              reportServerUrl: flavor.baseUrl,
              externalSubtitles: const <ExternalSubtitle>[],
              trickplay: const TrickplayInfo(
                width: 320,
                height: 180,
                tileWidth: 1,
                tileHeight: 1,
                intervalMilliseconds: 10000,
              ),
              resumePosition: Duration.zero,
            ),
            position: Duration.zero,
          );

          expect(libraries.single.id, 'library-1');
          expect(summary.movies, 1);
          expect(summary.series, 2);
          expect(summary.episodes, 3);
          expect(search.single.id, 'movie-1');
          expect(detail.id, 'movie-1');
          expect(detail.imageBaseUrl, flavor.baseUrl);
          expect(image.path, flavor.path('/Items/movie-1/Images/Primary'));
          expect(image.queryParameters['api_key'], 'token');
          expect(target.reportServerUrl, flavor.baseUrl);
          expect(
            preview,
            flavor.kind == ServerKind.jellyfin ? isNotNull : isNull,
          );

          final paths = requests.map((request) => request.url.path).toList();
          expect(paths, contains(flavor.path('/Users/user-1/Views')));
          expect(paths, contains(flavor.path('/Items/Counts')));
          expect(paths, contains(flavor.path('/Items/movie-1/PlaybackInfo')));
          expect(paths, contains(flavor.path('/Sessions/Playing')));
          expect(paths, contains(flavor.path('/Sessions/Playing/Progress')));
          expect(paths, contains(flavor.path('/Sessions/Playing/Stopped')));
          final trickplayPath = flavor.path(
            '/Videos/movie-1/Trickplay/320/0.jpg',
          );
          expect(
            paths.contains(trickplayPath),
            flavor.kind == ServerKind.jellyfin,
          );
        },
      );

      for (final status in [401, 403, 404, 405, 500, 503]) {
        test('HTTP $status remains an explicit domain error', () async {
          final repository = MediaServerRepository(
            client: MockClient((_) async => http.Response('', status)),
          );
          addTearDown(repository.dispose);

          await expectLater(
            repository.libraries(flavor.server),
            throwsA(
              isA<MediaServerException>().having(
                (error) => error.statusCode,
                'statusCode',
                status,
              ),
            ),
          );
        });
      }
    });
  }
}

const _movieJson = {
  'Id': 'movie-1',
  'Name': 'Movie',
  'Type': 'Movie',
  'IsFolder': false,
  'ImageTags': {'Primary': 'image-tag'},
};

const _folderDetailJson = {
  'Id': 'movie-1',
  'Name': 'Movie',
  'Type': 'Folder',
  'IsFolder': true,
  'ImageTags': {'Primary': 'image-tag'},
};

http.Response _itemsResponse(List<Map<String, dynamic>> items) =>
    _jsonResponse({'Items': items, 'TotalRecordCount': items.length});

http.Response _jsonResponse(Object body) => http.Response(
  jsonEncode(body),
  200,
  headers: const {'content-type': 'application/json'},
);

class _ContractFlavor {
  const _ContractFlavor({
    required this.name,
    required this.kind,
    required this.baseUrl,
    required this.productName,
    this.lowercaseLogin = false,
  });

  final String name;
  final ServerKind kind;
  final String baseUrl;
  final String productName;
  final bool lowercaseLogin;

  String path(String suffix) {
    final prefix = Uri.parse(baseUrl).path.replaceFirst(RegExp(r'/+$'), '');
    return '$prefix$suffix';
  }

  Server get server => Server(
    id: name.toLowerCase(),
    kind: kind,
    url: baseUrl,
    token: 'token',
    userId: 'user-1',
    userName: 'Alice',
    deviceId: 'device-1',
  );
}
