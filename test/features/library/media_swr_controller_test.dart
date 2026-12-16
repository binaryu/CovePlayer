import 'dart:async';

import 'package:cove_player/core/cache/media_snapshot_store.dart';
import 'package:cove_player/features/library/media_swr_controller.dart';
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

void main() {
  test('先展示快照，仅在后台内容变化时通知', () async {
    final store = _FakeSnapshotStore(
      cached: {
        'items': ['cached'],
      },
    );
    final controller = _controller(store, () async => ['cached']);
    var notifications = 0;
    controller.addListener(() => notifications++);

    await controller.load();

    expect(controller.data, ['cached']);
    expect(store.writes, isEmpty);
    expect(notifications, 1);
    controller.dispose();
  });

  test('后台内容变化时更新内存并写入快照', () async {
    final store = _FakeSnapshotStore(
      cached: {
        'items': ['cached'],
      },
    );
    final controller = _controller(store, () async => ['fresh']);

    await controller.load();

    expect(controller.data, ['fresh']);
    expect(store.writes, [
      {
        'items': ['fresh'],
      },
    ]);
    controller.dispose();
  });

  test('快照读写失败不会阻止网络数据展示', () async {
    final controller = _controller(
      _FakeSnapshotStore(readError: true, writeError: true),
      () async => ['fresh'],
    );

    await controller.load();

    expect(controller.data, ['fresh']);
    expect(controller.error, isNull);
    controller.dispose();
  });

  test('后台刷新失败时保留缓存并公开局部重试状态', () async {
    final controller = _controller(
      _FakeSnapshotStore(
        cached: {
          'items': ['cached'],
        },
      ),
      () async => throw StateError('offline'),
    );

    await controller.load();

    expect(controller.data, ['cached']);
    expect(controller.error, isNull);
    expect(controller.refreshError, isA<StateError>());
    expect(controller.isLoading, isFalse);
    expect(controller.isRefreshing, isFalse);
    controller.dispose();
  });

  test(
    'overlapping refreshes share one in-flight request and completion',
    () async {
      final result = Completer<List<String>>();
      var fetches = 0;
      final controller = _controller(_FakeSnapshotStore(), () {
        fetches++;
        return result.future;
      });

      final first = controller.refresh();
      final second = controller.refresh();

      expect(identical(first, second), isTrue);
      expect(fetches, 1);

      result.complete(['fresh']);
      await Future.wait([first, second]);

      expect(controller.data, ['fresh']);
      expect(controller.isRefreshing, isFalse);
      controller.dispose();
    },
  );

  test('a late disk snapshot cannot overwrite a completed refresh', () async {
    final cached = Completer<Map<String, dynamic>?>();
    final fresh = Completer<List<String>>();
    final store = _FakeSnapshotStore(readFuture: cached.future);
    final controller = _controller(store, () => fresh.future);

    final loading = controller.load();
    final refresh = controller.refresh();
    fresh.complete(['fresh']);
    await refresh;

    cached.complete({
      'items': ['cached'],
    });
    await loading;

    expect(controller.data, ['fresh']);
    expect(store.writes, [
      {
        'items': ['fresh'],
      },
    ]);
    controller.dispose();
  });

  test('a disposed controller ignores a late refresh result', () async {
    final result = Completer<List<String>>();
    final store = _FakeSnapshotStore();
    final controller = _controller(store, () => result.future);
    var notifications = 0;
    controller.addListener(() => notifications++);

    final refresh = controller.refresh();
    final notificationsBeforeDispose = notifications;
    controller.dispose();
    result.complete(['late']);
    await refresh;

    expect(controller.data, isNull);
    expect(store.writes, isEmpty);
    expect(notifications, notificationsBeforeDispose);
    expect(controller.isRefreshing, isFalse);
  });

  test('disposing during a snapshot read does not start a refresh', () async {
    final cached = Completer<Map<String, dynamic>?>();
    var fetches = 0;
    final controller = _controller(
      _FakeSnapshotStore(readFuture: cached.future),
      () async {
        fetches++;
        return ['fresh'];
      },
    );

    final loading = controller.load();
    controller.dispose();
    cached.complete({
      'items': ['cached'],
    });
    await loading;

    expect(fetches, 0);
    expect(controller.data, isNull);
  });

  test(
    'local updates replace visible data and invalidate the snapshot',
    () async {
      final store = _FakeSnapshotStore(
        cached: {
          'items': ['old'],
        },
      );
      final controller = _controller(store, () async => ['old']);
      await controller.load();

      await controller.update(
        (items) => items.where((item) => item != 'old').toList(),
      );

      expect(controller.data, isEmpty);
      expect(store.removes, 1);
      controller.dispose();
    },
  );

  test('dispose aborts an in-flight abortable refresh', () async {
    final started = Completer<void>();
    final aborted = Completer<void>();
    final controller = MediaSwrController<List<String>>(
      _server,
      'abortable-resource',
      () async => throw StateError('fallback fetch must not run'),
      (items) => {'items': items},
      (payload) => List<String>.from(payload['items'] as List<dynamic>),
      store: _FakeSnapshotStore(),
      abortableFetch: (abortTrigger) async {
        started.complete();
        await abortTrigger;
        aborted.complete();
        throw StateError('request aborted');
      },
    );

    final loading = controller.load();
    await started.future;
    controller.dispose();

    await loading;
    await aborted.future;
    expect(controller.data, isNull);
  });
}

MediaSwrController<List<String>> _controller(
  MediaSnapshotStore store,
  Future<List<String>> Function() fetch,
) => MediaSwrController(
  _server,
  'resource',
  fetch,
  (items) => {'items': items},
  (payload) => List<String>.from(payload['items'] as List<dynamic>),
  store: store,
);

class _FakeSnapshotStore extends MediaSnapshotStore {
  _FakeSnapshotStore({
    this.cached,
    this.readFuture,
    this.readError = false,
    this.writeError = false,
  });

  final Map<String, dynamic>? cached;
  final Future<Map<String, dynamic>?>? readFuture;
  final bool readError;
  final bool writeError;
  final List<Map<String, dynamic>> writes = [];
  var removes = 0;

  @override
  Future<Map<String, dynamic>?> read(Server server, String resourceKey) async {
    if (readError) throw Exception('read failed');
    if (readFuture != null) return readFuture!;
    return cached;
  }

  @override
  Future<void> write(
    Server server,
    String resourceKey,
    Map<String, dynamic> payload,
  ) async {
    if (writeError) throw Exception('write failed');
    writes.add(payload);
  }

  @override
  Future<void> remove(Server server, String resourceKey) async {
    removes++;
  }
}
