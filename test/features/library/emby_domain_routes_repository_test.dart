import 'dart:convert';

import 'package:cove_player/features/servers/emby_domain_routes_repository.dart';
import 'package:cove_player/features/servers/server.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

const _emby = Server(
  id: 'server-1',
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
  test(
    'reads the Emby extension from its public endpoint without URL tokens',
    () async {
      final client = _RouteClient((request) {
        expect(
          request.url.toString(),
          'https://emby.example.com/emby/System/Ext/ServerDomains',
        );
        expect(request.url.queryParameters, isEmpty);
        expect(request.headers['X-Emby-Token'], 'token');
        expect(request.headers.containsKey('api_key'), isFalse);
        return _jsonResponse({
          'ok': true,
          'data': [
            {'name': '家庭', 'url': 'https://home.example.com/emby/'},
          ],
        });
      });
      final repository = EmbyDomainRoutesRepository(client: client);
      addTearDown(repository.dispose);

      final routes = await repository.fetch(_emby);

      expect(routes, hasLength(1));
      expect(routes.single.name, '家庭');
      expect(routes.single.url, 'https://home.example.com/emby');
    },
  );

  test(
    'keeps an Emby subpath and filters unsafe or malformed candidates',
    () async {
      final subpathServer = _emby.copyWith(
        url: 'https://emby.example.com/emby',
      );
      final client = _RouteClient((request) {
        expect(request.url.path, '/emby/System/Ext/ServerDomains');
        return _jsonResponse({
          'ok': true,
          'data': [
            {'name': '有效', 'url': 'https://valid.example.com/media/'},
            {'name': '重复', 'url': 'https://valid.example.com/media'},
            {'name': '凭据', 'url': 'https://user:pass@example.com'},
            {'name': '查询', 'url': 'https://query.example.com?token=secret'},
            {'name': '片段', 'url': 'https://fragment.example.com#route'},
            {'name': '文件', 'url': 'file:///not-a-server'},
            {'name': '', 'url': 'https://missing-name.example.com'},
          ],
        });
      });
      final repository = EmbyDomainRoutesRepository(client: client);
      addTearDown(repository.dispose);

      final routes = await repository.fetch(subpathServer);

      expect(routes.map((route) => route.url), [
        'https://valid.example.com/media',
      ]);
    },
  );

  test(
    'treats unavailable extensions and Jellyfin as an empty route list',
    () async {
      final unavailableClient = _RouteClient(
        (_) => _jsonResponse({'ok': false}),
      );
      final unavailable = EmbyDomainRoutesRepository(client: unavailableClient);
      addTearDown(unavailable.dispose);

      expect(await unavailable.fetch(_emby), isEmpty);

      final neverCalled = _RouteClient((_) => throw StateError('unexpected'));
      final jellyfin = EmbyDomainRoutesRepository(client: neverCalled);
      addTearDown(jellyfin.dispose);
      expect(await jellyfin.fetch(_jellyfin), isEmpty);
    },
  );

  test(
    'only activates a candidate when both routes identify as one server',
    () async {
      final candidate = const EmbyDomainRoute(
        name: '家庭',
        url: 'https://home.example.com/emby',
      );
      final client = _RouteClient((request) {
        expect(request.url.queryParameters, isEmpty);
        expect(request.headers['X-Emby-Token'], 'token');
        return _jsonResponse({
          'Id': request.url.host == 'emby.example.com'
              ? 'server-a'
              : 'server-a',
        });
      });
      final repository = EmbyDomainRoutesRepository(client: client);
      addTearDown(repository.dispose);

      expect(await repository.canActivate(_emby, candidate), isTrue);

      final mismatchClient = _RouteClient((request) {
        return _jsonResponse({
          'Id': request.url.host == 'emby.example.com'
              ? 'server-a'
              : 'server-b',
        });
      });
      final mismatch = EmbyDomainRoutesRepository(client: mismatchClient);
      addTearDown(mismatch.dispose);
      expect(await mismatch.canActivate(_emby, candidate), isFalse);
    },
  );

  test(
    'probes an authenticated route and rejects another server identity',
    () async {
      final candidate = const EmbyDomainRoute(
        name: 'Home',
        url: 'https://home.example.com/emby',
      );
      final repository = EmbyDomainRoutesRepository(
        client: _RouteClient(
          (request) => _jsonResponse({
            'Id': request.url.host == 'home.example.com'
                ? 'server-a'
                : 'server-a',
          }),
        ),
      );
      addTearDown(repository.dispose);

      final probe = await repository.probe(_emby, candidate);

      expect(probe.isVerified, isTrue);
      expect(probe.duration, isNotNull);

      final mismatch = EmbyDomainRoutesRepository(
        client: _RouteClient(
          (request) => _jsonResponse({
            'Id': request.url.host == 'home.example.com'
                ? 'server-b'
                : 'server-a',
          }),
        ),
      );
      addTearDown(mismatch.dispose);
      expect((await mismatch.probe(_emby, candidate)).isVerified, isFalse);
    },
  );

  test(
    'probes public system info and supports an Emya root candidate',
    () async {
      final candidate = const EmbyDomainRoute(
        name: 'Emya',
        url: 'https://emya.example.com',
      );
      final requests = <Uri>[];
      final repository = EmbyDomainRoutesRepository(
        client: _RouteClient((request) {
          requests.add(request.url);
          if (request.url.path == '/System/Info/Public') {
            return http.Response('', 404);
          }
          return _jsonResponse({'Id': 'server-a'});
        }),
      );
      addTearDown(repository.dispose);

      final probe = await repository.probe(_emby, candidate);

      expect(probe.isVerified, isTrue);
      expect(
        requests,
        containsAllInOrder([
          Uri.parse('https://emby.example.com/System/Info/Public'),
          Uri.parse('https://emby.example.com/emby/System/Info/Public'),
        ]),
      );
    },
  );

  test('builds a manual route only from safe address fields', () {
    final route = EmbyDomainRoutesRepository.manualRoute(
      name: 'Home',
      address: 'home.example.com',
      port: '9443',
      path: '/emby/',
    );

    expect(route?.url, 'https://home.example.com:9443/emby');
    expect(
      EmbyDomainRoutesRepository.manualRoute(
        name: 'Unsafe',
        address: 'https://user:password@home.example.com',
      ),
      isNull,
    );
    expect(
      EmbyDomainRoutesRepository.manualRoute(
        name: 'Invalid port',
        address: 'home.example.com',
        port: '70000',
      ),
      isNull,
    );
  });

  test('server records retain route and library configuration', () {
    final record = <String, Object?>{
      'id': 'server-1',
      'kind': 'emby',
      'url': 'https://emby.example.com',
      'token': 'token',
      'userId': 'user-1',
      'userName': 'Alice',
      'deviceId': 'device-1',
      'routeOrder': const <String>[],
      'manualRoutes': const <Object?>[],
      'hiddenRouteUrls': const <String>[],
    };
    final restored = Server.decodeList(jsonEncode([record])).single;
    final switched = restored.copyWith(
      url: 'https://home.example.com',
      routeName: '家庭',
      routeOrder: const [
        'https://home.example.com',
        'https://emby.example.com',
      ],
      manualRoutes: const [
        ServerRoutePreference(
          name: '备用',
          url: 'https://backup.example.com/emby',
        ),
      ],
      verifiedRouteUrls: const ['https://backup.example.com/emby'],
      hiddenRouteUrls: const ['https://old.example.com'],
      libraryOrder: const ['series', 'movies'],
      hiddenLibraryIds: const ['movies'],
    );

    expect(restored.originUrl, 'https://emby.example.com');
    expect(switched.originUrl, 'https://emby.example.com');
    expect(
      switched.arrangeLibraries(['movies', 'series', 'music'], (id) => id),
      ['series', 'music'],
    );

    final roundTrip = Server.decodeList(Server.encodeList([switched])).single;
    expect(roundTrip.url, 'https://home.example.com');
    expect(roundTrip.originUrl, 'https://emby.example.com');
    expect(roundTrip.routeOrder, [
      'https://home.example.com',
      'https://emby.example.com',
    ]);
    expect(roundTrip.manualRoutes.single.name, '备用');
    expect(roundTrip.verifiedRouteUrls, ['https://backup.example.com/emby']);
    expect(
      roundTrip.manualRoutes.single.url,
      'https://backup.example.com/emby',
    );
    expect(roundTrip.hiddenRouteUrls, ['https://old.example.com']);
    expect(roundTrip.libraryOrder, ['series', 'movies']);
    expect(roundTrip.hiddenLibraryIds, ['movies']);
  });
}

class _RouteClient extends http.BaseClient {
  _RouteClient(this._respond);

  final http.Response Function(http.BaseRequest request) _respond;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final response = _respond(request);
    return http.StreamedResponse(
      Stream<List<int>>.value(response.bodyBytes),
      response.statusCode,
      headers: response.headers,
    );
  }
}

http.Response _jsonResponse(Object value) => http.Response(
  jsonEncode(value),
  200,
  headers: const {'content-type': 'application/json'},
);
