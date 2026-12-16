import 'dart:io';

import 'package:cove_player/core/storage/app_data_directory.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('AppDataDirectory', () {
    late Directory root;
    late Directory executableDirectory;
    late Directory systemDirectory;

    setUp(() async {
      root = await Directory.systemTemp.createTemp('cove-app-data-directory-');
      executableDirectory = Directory(_join(root.path, 'release'));
      systemDirectory = Directory(_join(root.path, 'system-support'));
      await executableDirectory.create();
      await systemDirectory.create();
    });

    tearDown(() async {
      if (await root.exists()) await root.delete(recursive: true);
    });

    AppDataDirectory createDirectories({
      bool isWindows = true,
      List<String> executableArguments = const [],
    }) => AppDataDirectory(
      systemApplicationSupportDirectory: () async => systemDirectory,
      isWindows: isWindows,
      executableDirectory: executableDirectory,
      executableArguments: executableArguments,
    );

    test(
      'keeps the existing system layout without an explicit portable mode',
      () async {
        final directories = createDirectories();

        final dataRoot = await directories.root();

        expect(dataRoot.kind, AppDataRootKind.system);
        expect(dataRoot.rootDirectory.path, systemDirectory.path);
        expect(dataRoot.applicationSupportDirectory.path, systemDirectory.path);
        expect(
          dataRoot.cacheDirectory.path,
          _join(systemDirectory.path, 'cache'),
        );
      },
    );

    test(
      'uses an executable-side marker for an isolated portable layout',
      () async {
        await File(
          _join(
            executableDirectory.path,
            AppDataDirectory.portableMarkerFileName,
          ),
        ).writeAsString('');
        final directories = createDirectories();

        final dataRoot = await directories.root();

        expect(dataRoot.kind, AppDataRootKind.portable);
        expect(
          dataRoot.rootDirectory.path,
          _join(executableDirectory.path, 'userdata'),
        );
        expect(
          dataRoot.applicationSupportDirectory.path,
          _join(_join(executableDirectory.path, 'userdata'), 'data'),
        );
        expect(
          dataRoot.cacheDirectory.path,
          _join(_join(executableDirectory.path, 'userdata'), 'cache'),
        );
        expect(
          dataRoot.temporaryDirectory.path,
          _join(_join(executableDirectory.path, 'userdata'), 'temp'),
        );
        expect(
          dataRoot.downloadsDirectory.path,
          _join(_join(executableDirectory.path, 'userdata'), 'downloads'),
        );
      },
    );

    test('accepts the explicit portable command line mode', () async {
      final directories = createDirectories(
        executableArguments: const [AppDataDirectory.portableArgument],
      );

      final dataRoot = await directories.root();

      expect(dataRoot.isPortable, isTrue);
      expect(
        dataRoot.rootDirectory.path,
        _join(executableDirectory.path, 'userdata'),
      );
    });

    test('ignores a portable marker outside Windows', () async {
      await File(
        _join(
          executableDirectory.path,
          AppDataDirectory.portableMarkerFileName,
        ),
      ).writeAsString('');
      final directories = createDirectories(isWindows: false);

      final dataRoot = await directories.root();

      expect(dataRoot.kind, AppDataRootKind.system);
      expect(dataRoot.applicationSupportDirectory.path, systemDirectory.path);
    });

    test('portable mode leaves legacy system files in place', () async {
      final legacyFile = File(
        _join(systemDirectory.path, 'existing-cache.json'),
      );
      await legacyFile.writeAsString('legacy');
      await File(
        _join(
          executableDirectory.path,
          AppDataDirectory.portableMarkerFileName,
        ),
      ).writeAsString('');
      final directories = createDirectories();
      final portableRoot = await directories.root();

      expect(portableRoot.kind, AppDataRootKind.portable);
      expect(await legacyFile.readAsString(), 'legacy');
      expect(
        await File(
          _join(
            portableRoot.applicationSupportDirectory.path,
            'existing-cache.json',
          ),
        ).exists(),
        isFalse,
      );
    });

    test('pins root selection after startup', () async {
      final directories = createDirectories();

      final initialRoot = await directories.root();
      await File(
        _join(
          executableDirectory.path,
          AppDataDirectory.portableMarkerFileName,
        ),
      ).writeAsString('');
      final laterRoot = await directories.root();

      expect(initialRoot.kind, AppDataRootKind.system);
      expect(laterRoot.kind, AppDataRootKind.system);
    });
  });
}

String _join(String parent, String child) =>
    '$parent${Platform.pathSeparator}$child';
