import 'dart:async';

import 'package:cove_player/core/cache/media_snapshot_store.dart';
import 'package:cove_player/features/home/server_library_summary_controller.dart';
import 'package:cove_player/features/library/media_server_repository.dart';
import 'package:cove_player/features/servers/server.dart';
import 'package:flutter_test/flutter_test.dart';

const _server = Server(
  id: 'server-1',
  kind: ServerKind.emby,
  url: 'https://emby.example.com',
  token: 'token',
  userId: 'user-1',
  userName: 'Alice',
  deviceId: 'device',
);

const _otherUser = Server(
  id: 'server-1',
  kind: ServerKind.emby,
  url: 'https://emby.example.com',
  token: 'token',
  userId: 'user-2',
  userName: 'Bob',
  deviceId: 'device',
);

void main() {
  test('先显示服务器快照，再用变化后的摘要替换', () async {
    final refreshStarted = Completer<void>();
    final fresh = Completer<ServerLibrarySummary>();
    final store = _ScopedSnapshotStore(
      cached: {_scope(_server): _summaryPayload(movies: 3, series: 4)},
    );
    final controller = ServerLibrarySummaryController(_server, () {
      refreshStarted.complete();
      return fresh.future;
    }, store: store);

    final loading = controller.load();
    await refreshStarted.future;

    expect(controller.data?.movies, 3);
    expect(controller.data?.series, 4);
    expect(controller.isRefreshing, isTrue);
    expect(store.reads, [_scope(_server)]);

    fresh.complete(
      const ServerLibrarySummary(isReachable: true, movies: 5, series: 6),
    );
    await loading;

    expect(controller.data?.movies, 5);
    expect(controller.data?.series, 6);
    expect(store.writes, [_scope(_server)]);
    expect(
      store.cached[_scope(_server)],
      _summaryPayload(movies: 5, series: 6),
    );
    controller.dispose();
  });

  test('相同的后台摘要不会重复写入或通知', () async {
    final store = _ScopedSnapshotStore(
      cached: {_scope(_server): _summaryPayload(movies: 3, series: 4)},
    );
    final controller = ServerLibrarySummaryController(
      _server,
      () async =>
          const ServerLibrarySummary(isReachable: true, movies: 3, series: 4),
      store: store,
    );
    var notifications = 0;
    controller.addListener(() => notifications++);

    await controller.load();

    expect(controller.data?.movies, 3);
    expect(store.writes, isEmpty);
    expect(notifications, 1);
    controller.dispose();
  });

  test('不可达刷新不会覆盖已有的可达摘要', () async {
    final store = _ScopedSnapshotStore(
      cached: {_scope(_server): _summaryPayload(movies: 3, series: 4)},
    );
    final controller = ServerLibrarySummaryController(
      _server,
      () async => const ServerLibrarySummary(isReachable: false),
      store: store,
    );

    await controller.load();

    expect(controller.data?.isReachable, isTrue);
    expect(controller.data?.movies, 3);
    expect(controller.data?.series, 4);
    expect(controller.error, isNull);
    expect(store.writes, isEmpty);
    controller.dispose();
  });

  test('没有快照时保留正常加载状态，随后显示新摘要', () async {
    final refreshStarted = Completer<void>();
    final fresh = Completer<ServerLibrarySummary>();
    final controller = ServerLibrarySummaryController(_server, () {
      refreshStarted.complete();
      return fresh.future;
    }, store: _ScopedSnapshotStore());

    final loading = controller.load();
    await refreshStarted.future;

    expect(controller.data, isNull);
    expect(controller.isLoading, isTrue);
    expect(controller.isRefreshing, isTrue);

    fresh.complete(
      const ServerLibrarySummary(isReachable: true, movies: 5, series: 6),
    );
    await loading;

    expect(controller.data?.movies, 5);
    expect(controller.error, isNull);
    controller.dispose();
  });

  test('快照读写按服务器、用户和资源键隔离', () async {
    final store = _ScopedSnapshotStore(
      cached: {_scope(_server): _summaryPayload(movies: 3, series: 4)},
    );
    final controller = ServerLibrarySummaryController(
      _otherUser,
      () async =>
          const ServerLibrarySummary(isReachable: true, movies: 7, series: 8),
      store: store,
    );

    await controller.load();

    expect(controller.data?.movies, 7);
    expect(controller.data?.series, 8);
    expect(store.reads, [_scope(_otherUser)]);
    expect(store.writes, [_scope(_otherUser)]);
    expect(
      store.cached[_scope(_server)],
      _summaryPayload(movies: 3, series: 4),
    );
    controller.dispose();
  });
}

Map<String, dynamic> _summaryPayload({
  required int movies,
  required int series,
}) => {'isReachable': true, 'movies': movies, 'series': series};

String _scope(Server server) =>
    '${server.id}/${server.userId}/${ServerLibrarySummaryController.resourceKey}';

class _ScopedSnapshotStore extends MediaSnapshotStore {
  _ScopedSnapshotStore({Map<String, Map<String, dynamic>>? cached})
    : cached = {...?cached};

  final Map<String, Map<String, dynamic>> cached;
  final List<String> reads = [];
  final List<String> writes = [];

  @override
  Future<Map<String, dynamic>?> read(Server server, String resourceKey) async {
    final key = _scopeFor(server, resourceKey);
    reads.add(key);
    return cached[key];
  }

  @override
  Future<void> write(
    Server server,
    String resourceKey,
    Map<String, dynamic> payload,
  ) async {
    final key = _scopeFor(server, resourceKey);
    writes.add(key);
    cached[key] = payload;
  }

  String _scopeFor(Server server, String resourceKey) =>
      '${server.id}/${server.userId}/$resourceKey';
}
