import 'dart:convert';

import 'package:cove_player/features/servers/server_icon_catalog.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

void main() {
  test(
    'icon pack parser accepts escaped HTTPS URLs and skips invalid icons',
    () {
      final pack = ServerIconPack.parse('https://example.com/icons.json', '''
      {
        "name": "Example pack",
        "description": "Third-party icons",
        "icons": [
          {"name": "emby", "url": "https:\\/\\/example.com\\/emby.png"},
          {"name": "insecure", "url": "http://example.com/icon.png"},
          {"name": "missing url"}
        ]
      }
      ''');

      expect(pack.name, 'Example pack');
      expect(pack.icons, hasLength(1));
      expect(pack.icons.single.url, 'https://example.com/emby.png');
    },
  );

  test('icon pack parser accepts a UTF-8 BOM', () {
    final pack = ServerIconPack.parse(
      'https://example.com/icons.json',
      '\ufeff{"name":"BOM pack","icons":[{"name":"one","url":"https://example.com/one.png"}]}',
    );

    expect(pack.name, 'BOM pack');
    expect(pack.icons.single.name, 'one');
  });

  test(
    'imported icon packs use a saved snapshot when their source is offline',
    () async {
      final storage = _MemoryCatalogStore();
      final prefetched = <String>[];
      final online = _FakeClient([
        http.Response(
          jsonEncode({
            'name': 'Offline pack',
            'description': 'Cached after import',
            'icons': [
              {'name': 'one', 'url': 'https://example.com/one.png'},
              {'name': 'two', 'url': 'https://example.com/two.png'},
            ],
          }),
          200,
          headers: {'content-type': 'application/json'},
        ),
      ]);
      final catalog = ServerIconCatalog(
        client: online,
        storage: storage,
        prefetchIcon: (url) async {
          prefetched.add(url);
        },
      );

      await catalog.add('https://example.com/icons.json');
      catalog.dispose();

      final offline = _FakeClient(const []);
      final restored = ServerIconCatalog(
        client: offline,
        storage: storage,
        prefetchIcon: (_) async {},
      );
      final packs = await restored.load();

      expect(packs, hasLength(1));
      expect(packs.single.name, 'Offline pack');
      expect(packs.single.icons, hasLength(2));
      expect(prefetched, [
        'https://example.com/one.png',
        'https://example.com/two.png',
      ]);
      expect(offline.requests, hasLength(1));
      expect(
        offline.requests.single.url.toString(),
        ServerIconCatalog.builtInSourceUrl,
      );
      restored.dispose();
    },
  );

  test('refresh replaces an imported icon pack snapshot', () async {
    final storage = _MemoryCatalogStore();
    final catalog = ServerIconCatalog(
      client: _FakeClient([
        _packResponse('Original', 'https://example.com/original.png'),
        _packResponse('Updated', 'https://example.com/updated.png'),
      ]),
      storage: storage,
      prefetchIcon: (_) async {},
    );
    addTearDown(catalog.dispose);

    await catalog.add('https://example.com/icons.json');
    final refreshed = await catalog.refresh('https://example.com/icons.json');

    expect(refreshed.name, 'Updated');
    expect(
      (await catalog.load()).single.icons.single.url,
      'https://example.com/updated.png',
    );
  });

  test('loads the authorized Lige Emby pack as a built-in catalog', () async {
    final catalog = ServerIconCatalog(
      client: _FakeClient([
        _packResponse('离歌Emby专用', 'https://example.com/lige.png'),
      ]),
      storage: _MemoryCatalogStore(),
      prefetchIcon: (_) async {},
    );
    addTearDown(catalog.dispose);

    final packs = await catalog.load();

    expect(packs.single.sourceUrl, ServerIconCatalog.builtInSourceUrl);
    expect(ServerIconCatalog.isBuiltIn(packs.single), isTrue);
  });

  test(
    'icon packs keep entries beyond the image prefetch limit searchable',
    () {
      final icons = [
        for (var index = 0; index < 200; index++)
          {'name': 'Icon $index', 'url': 'https://example.com/$index.png'},
        {'name': 'NyaMedia', 'url': 'https://example.com/nya.png'},
      ];

      final pack = ServerIconPack.parse(
        'https://example.com/icons.json',
        jsonEncode({'name': 'Large pack', 'icons': icons}),
      );

      expect(pack.icons, hasLength(201));
      expect(pack.icons.last.name.toLowerCase(), contains('nya'));
    },
  );
}

http.Response _packResponse(String name, String iconUrl) => http.Response(
  jsonEncode({
    'name': name,
    'icons': [
      {'name': name, 'url': iconUrl},
    ],
  }),
  200,
  headers: const {'content-type': 'application/json'},
);

class _MemoryCatalogStore implements ServerIconCatalogStore {
  final _values = <String, String>{};

  @override
  Future<void> delete(String key) async {
    _values.remove(key);
  }

  @override
  Future<String?> read(String key) async => _values[key];

  @override
  Future<void> write(String key, String value) async {
    _values[key] = value;
  }
}

class _FakeClient extends http.BaseClient {
  _FakeClient(this._responses);

  final List<http.Response> _responses;
  final requests = <http.Request>[];

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    requests.add(request as http.Request);
    if (_responses.isEmpty) {
      throw StateError('Unexpected network request: ${request.url}');
    }
    final response = _responses.removeAt(0);
    return http.StreamedResponse(
      Stream.value(response.bodyBytes),
      response.statusCode,
      headers: response.headers,
    );
  }
}
