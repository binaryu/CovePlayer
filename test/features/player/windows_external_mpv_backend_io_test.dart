import 'dart:convert';
import 'dart:io';

import 'package:cove_player/core/storage/app_data_directory.dart';
import 'package:cove_player/features/player/windows_external_mpv_backend_io.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'removes exited manifests and preserves a live external process',
    () async {
      if (!Platform.isWindows) return;
      final support = await Directory.systemTemp.createTemp(
        'cove-external-mpv-test-',
      );
      addTearDown(() async {
        if (await support.exists()) await support.delete(recursive: true);
      });
      final root = Directory(
        '${support.path}${Platform.pathSeparator}temp'
        '${Platform.pathSeparator}external-mpv',
      );
      final dead = Directory('${root.path}${Platform.pathSeparator}dead');
      final live = Directory('${root.path}${Platform.pathSeparator}live');
      await dead.create(recursive: true);
      await live.create(recursive: true);
      await File(
        '${dead.path}${Platform.pathSeparator}session.json',
      ).writeAsString(jsonEncode({'pid': 2147483647}));
      await File(
        '${live.path}${Platform.pathSeparator}session.json',
      ).writeAsString(jsonEncode({'pid': pid}));

      final backend = WindowsExternalMpvIoBackend(
        appDataDirectory: AppDataDirectory(
          systemApplicationSupportDirectory: () async => support,
          isWindows: true,
          portableMode: false,
        ),
      );
      await backend.cleanupStaleSessions();

      expect(await dead.exists(), isFalse);
      expect(await live.exists(), isTrue);
    },
  );
}
