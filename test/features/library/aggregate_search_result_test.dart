import 'package:cove_player/features/library/aggregate_search_page.dart';
import 'package:cove_player/features/library/media_item.dart';
import 'package:cove_player/features/servers/server.dart';
import 'package:flutter_test/flutter_test.dart';

const _serverA = Server(
  id: 'a',
  kind: ServerKind.emby,
  url: 'https://a.example.com',
  token: 'token-a',
  userId: 'user-a',
  userName: 'A',
  deviceId: 'device-a',
);

const _serverB = Server(
  id: 'b',
  kind: ServerKind.jellyfin,
  url: 'https://b.example.com',
  token: 'token-b',
  userId: 'user-b',
  userName: 'B',
  deviceId: 'device-b',
);

const _movie = MediaItem(
  id: 'movie',
  name: 'Movie',
  type: 'Movie',
  isFolder: false,
);

void main() {
  test('keeps successful results when another server is unavailable', () {
    final result = AggregateSearchResult.fromServerResults([
      const AggregateSearchServerResult.success(_serverA, [_movie]),
      const AggregateSearchServerResult.unavailable(_serverB),
    ]);

    expect(result.entries, hasLength(1));
    expect(result.entries.single.server, _serverA);
    expect(result.hasUnavailableServers, isTrue);
    expect(result.allServersUnavailable, isFalse);
  });

  test('reports a full search outage rather than an empty result set', () {
    final result = AggregateSearchResult.fromServerResults([
      const AggregateSearchServerResult.unavailable(_serverA),
      const AggregateSearchServerResult.unavailable(_serverB),
    ]);

    expect(result.entries, isEmpty);
    expect(result.hasUnavailableServers, isTrue);
    expect(result.allServersUnavailable, isTrue);
  });

  test('does not mark reachable empty servers as unavailable', () {
    final result = AggregateSearchResult.fromServerResults([
      const AggregateSearchServerResult.success(_serverA, []),
      const AggregateSearchServerResult.unavailable(_serverB),
    ]);

    expect(result.entries, isEmpty);
    expect(result.allServersUnavailable, isFalse);
  });
}
