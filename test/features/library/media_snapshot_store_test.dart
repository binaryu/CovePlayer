import 'dart:io';

import 'package:cove_player/core/cache/media_snapshot_store.dart';
import 'package:cove_player/features/servers/server.dart';
import 'package:flutter_test/flutter_test.dart';

const _server = Server(
  id: 'server-1',
  kind: ServerKind.jellyfin,
  url: 'https://jellyfin.example.com',
  token: 'token',
  userId: 'user-1',
  userName: 'Alice',
  deviceId: 'device',
);

void main() {
  late Directory root;
  late MediaSnapshotStore store;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('cove-media-snapshots-');
    store = MediaSnapshotStore(applicationSupportDirectory: () async => root);
  });

  tearDown(() async {
    if (await root.exists()) {
      await root.delete(recursive: true);
    }
  });

  test('replaces an existing snapshot without leaving partial files', () async {
    await store.write(_server, 'home/resume', {
      'items': ['older'],
    });
    await store.write(_server, 'home/resume', {
      'items': ['fresh'],
    });

    expect(await store.read(_server, 'home/resume'), {
      'items': ['fresh'],
    });

    final files = await root
        .list(recursive: true)
        .where((entity) => entity is File)
        .cast<File>()
        .toList();
    expect(files, hasLength(1));
    expect(files.single.path, endsWith('.json'));
  });

  test(
    'ignores an interrupted temporary write beside a valid snapshot',
    () async {
      await store.write(_server, 'home/resume', {
        'items': ['saved'],
      });
      final snapshot = await root
          .list(recursive: true)
          .where((entity) => entity is File && entity.path.endsWith('.json'))
          .cast<File>()
          .single;
      await File('${snapshot.path}.interrupted.tmp').writeAsString('{');

      expect(await store.read(_server, 'home/resume'), {
        'items': ['saved'],
      });
    },
  );

  test(
    'recovers the old complete snapshot after an interrupted replacement',
    () async {
      await store.write(_server, 'home/resume', {
        'items': ['saved'],
      });
      final snapshot = await root
          .list(recursive: true)
          .where((entity) => entity is File && entity.path.endsWith('.json'))
          .cast<File>()
          .single;
      await snapshot.rename('${snapshot.path}.interrupted.bak');

      expect(await store.read(_server, 'home/resume'), {
        'items': ['saved'],
      });
      expect(await snapshot.exists(), isTrue);
    },
  );
}
