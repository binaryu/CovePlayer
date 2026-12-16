import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:cove_player/app/cove_localizations.dart';
import 'package:cove_player/app/display_layout.dart';
import 'package:cove_player/core/storage/app_preferences.dart';
import 'package:cove_player/features/library/library_page.dart';
import 'package:cove_player/features/library/media_item.dart';
import 'package:cove_player/features/library/media_server_repository.dart';
import 'package:cove_player/features/servers/server.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

const _server = Server(
  id: 'server-1',
  kind: ServerKind.emby,
  url: 'https://emby.example.com',
  token: 'token',
  userId: 'user-1',
  userName: 'Alice',
  deviceId: 'device-1',
);

const _secondServer = Server(
  id: 'server-2',
  kind: ServerKind.emby,
  url: 'https://second.example.com',
  token: 'token-2',
  userId: 'user-2',
  userName: 'Bob',
  deviceId: 'device-2',
);

void main() {
  test('library supports pull-to-refresh from any scroll position', () {
    final libraryPage = File(
      'lib/features/library/library_page.dart',
    ).readAsStringSync();

    expect(libraryPage, contains('RefreshIndicator.adaptive('));
    expect(
      libraryPage,
      contains('triggerMode: RefreshIndicatorTriggerMode.anywhere'),
    );
    expect(
      libraryPage,
      contains(
        'physics: fluentWindows\n'
        '                ? const ClampingScrollPhysics()\n'
        '                : const AlwaysScrollableScrollPhysics()',
      ),
    );
  });

  testWidgets('a sort change supersedes an in-flight next page', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final nextPage = Completer<http.Response>();
    final client = _LibraryClient((request) {
      final query = request.url.queryParameters;
      final startIndex = query['StartIndex'];
      final sort = query['SortBy'];
      if (startIndex == '0' && sort == 'SortName') {
        return Future.value(_itemsResponse(_items('Initial', 60), total: 120));
      }
      if (startIndex == '60' && sort == 'SortName') return nextPage.future;
      if (startIndex == '0' && sort == 'DateCreated') {
        return Future.value(
          _itemsResponse(const [
            {
              'Id': 'fresh-item',
              'Name': 'Fresh after sort',
              'Type': 'Movie',
              'IsFolder': false,
            },
          ], total: 1),
        );
      }
      throw StateError('Unexpected request: ${request.url}');
    });
    final repository = MediaServerRepository(client: client);
    addTearDown(repository.dispose);

    await tester.pumpWidget(_libraryHarness(repository));
    await tester.pumpAndSettle();

    await tester.fling(
      find.byType(CustomScrollView),
      const Offset(0, -10000),
      6000,
    );
    await tester.pump(const Duration(seconds: 2));

    expect(client.requests, hasLength(2));
    expect(client.requests[1].url.queryParameters['StartIndex'], '60');

    await tester.tap(find.byTooltip('Sort'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('Recently added'));
    await tester.pumpAndSettle();

    expect(client.requests, hasLength(3));
    expect(client.requests[2].url.queryParameters['StartIndex'], '0');
    expect(client.requests[2].url.queryParameters['SortBy'], 'DateCreated');
    expect(client.abortedRequests, contains(client.requests[1]));

    nextPage.complete(_itemsResponse(_items('Stale', 60), total: 120));
    await tester.pumpAndSettle();

    expect(find.text('Fresh after sort'), findsOneWidget);
    expect(find.text('Stale 0'), findsNothing);
  });

  testWidgets('a type change reloads the matching server facets', (
    tester,
  ) async {
    final client = _LibraryClient((request) {
      final query = request.url.queryParameters;
      if (request.url.path == '/Items/Filters') {
        return Future.value(
          _jsonResponse({
            'Genres': query['IncludeItemTypes'] == 'Movie'
                ? ['Movie only']
                : ['All media'],
          }),
        );
      }
      if (request.url.path == '/Users/user-1/Items') {
        return Future.value(_itemsResponse(const [], total: 0));
      }
      throw StateError('Unexpected request: ${request.url}');
    });
    final repository = MediaServerRepository(client: client);
    addTearDown(repository.dispose);

    await tester.pumpWidget(_libraryHarness(repository));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Filter'));
    await tester.pumpAndSettle();
    expect(find.text('All media'), findsOneWidget);

    await tester.tap(find.text('Movies'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Apply filters'));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Filter'));
    await tester.pumpAndSettle();

    expect(find.text('Movie only'), findsOneWidget);
    expect(find.text('All media'), findsNothing);
    expect(
      client.requests
          .where((request) => request.url.path == '/Items/Filters')
          .map((request) => request.url.queryParameters['IncludeItemTypes']),
      ['Movie,Series', 'Movie'],
    );
  });

  testWidgets('disposing the library aborts its active request', (
    tester,
  ) async {
    final pending = Completer<http.Response>();
    final client = _LibraryClient((_) => pending.future);
    final repository = MediaServerRepository(client: client);
    addTearDown(repository.dispose);

    await tester.pumpWidget(_libraryHarness(repository));
    await tester.pump();
    expect(client.requests, hasLength(1));

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();

    expect(client.abortedRequests, contains(client.requests.single));
    pending.complete(_itemsResponse(const [], total: 0));
  });

  testWidgets('updating the library server isolates the new session', (
    tester,
  ) async {
    final firstRequest = Completer<http.Response>();
    final client = _LibraryClient((request) {
      if (request.url.host == 'emby.example.com') return firstRequest.future;
      if (request.url.host == 'second.example.com') {
        return Future.value(
          _itemsResponse(const [
            {
              'Id': 'second-item',
              'Name': 'Second server item',
              'Type': 'Movie',
              'IsFolder': false,
            },
          ], total: 1),
        );
      }
      throw StateError('Unexpected request: ${request.url}');
    });
    final repository = MediaServerRepository(client: client);
    addTearDown(repository.dispose);

    await tester.pumpWidget(_libraryHarness(repository));
    await tester.pump();
    await tester.pumpWidget(_libraryHarness(repository, server: _secondServer));
    await tester.pumpAndSettle();

    expect(find.text('Second server item'), findsOneWidget);
    expect(client.requests, hasLength(2));
    expect(client.abortedRequests, contains(client.requests.first));
    firstRequest.complete(_itemsResponse(const [], total: 0));
  });
}

Widget _libraryHarness(
  MediaServerRepository repository, {
  Server server = _server,
}) => MaterialApp(
  locale: const Locale('en'),
  localizationsDelegates: const [CoveLocalizations.delegate],
  supportedLocales: CoveLocalizations.supportedLocales,
  home: AppDisplayLayoutScope(
    media: MediaBrowseLayout.fromPreferences(AppPreferences()),
    imageQuality: ImageQuality.standard,
    child: LibraryPage(
      server: server,
      library: const MediaItem(
        id: 'library-1',
        name: 'Library',
        type: 'CollectionFolder',
        isFolder: true,
      ),
      repository: repository,
    ),
  ),
);

List<Map<String, dynamic>> _items(String prefix, int count) => [
  for (var index = 0; index < count; index++)
    {
      'Id': '${prefix.toLowerCase()}-$index',
      'Name': '$prefix $index',
      'Type': 'Movie',
      'IsFolder': false,
    },
];

http.Response _itemsResponse(
  List<Map<String, dynamic>> items, {
  required int total,
}) => http.Response(
  jsonEncode({'Items': items, 'TotalRecordCount': total}),
  200,
  headers: const {'content-type': 'application/json'},
);

http.Response _jsonResponse(Object body) => http.Response(
  jsonEncode(body),
  200,
  headers: const {'content-type': 'application/json'},
);

class _LibraryClient extends http.BaseClient {
  _LibraryClient(this.handler);

  final Future<http.Response> Function(http.Request request) handler;
  final List<http.Request> requests = [];
  final List<http.Request> abortedRequests = [];

  @override
  Future<http.StreamedResponse> send(http.BaseRequest baseRequest) async {
    final request = baseRequest as http.Request;
    requests.add(request);
    final responseFuture = handler(request);
    final abortTrigger = baseRequest is http.AbortableRequest
        ? baseRequest.abortTrigger
        : null;
    var active = true;
    late final http.Response response;
    try {
      response = abortTrigger == null
          ? await responseFuture
          : await Future.any([
              responseFuture,
              abortTrigger.then<http.Response>((_) {
                if (!active) return http.Response('', 499);
                abortedRequests.add(request);
                throw http.RequestAbortedException(request.url);
              }),
            ]);
    } finally {
      active = false;
    }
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
