import 'dart:io' as io;

import 'package:file/file.dart' as file_system;
import 'package:file/local.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';

import '../storage/app_data_directory.dart';

Config createCoveImageCacheConfig({
  required String cacheKey,
  required Duration stalePeriod,
  required int maxNrOfCacheObjects,
}) {
  final portableRoot = AppDataDirectory.shared.portableRoot;
  if (portableRoot == null) {
    return Config(
      cacheKey,
      stalePeriod: stalePeriod,
      maxNrOfCacheObjects: maxNrOfCacheObjects,
    );
  }

  final directory = portableRoot.cacheDirectory;
  // The repository writes its JSON file directly, so its parent must exist
  // before CacheManager opens it. Do not fall back to system storage here:
  // a marked portable launch must not silently split its cache across roots.
  directory.createSync(recursive: true);
  return Config(
    cacheKey,
    stalePeriod: stalePeriod,
    maxNrOfCacheObjects: maxNrOfCacheObjects,
    repo: JsonCacheInfoRepository.withFile(
      io.File('${directory.path}${io.Platform.pathSeparator}$cacheKey.json'),
    ),
    fileSystem: _PortableImageCacheFileSystem(directory),
  );
}

class _PortableImageCacheFileSystem implements FileSystem {
  _PortableImageCacheFileSystem(this._directory);

  final io.Directory _directory;
  final file_system.FileSystem _fileSystem = const LocalFileSystem();

  @override
  Future<file_system.File> createFile(String name) async {
    final directory = _fileSystem.directory(_directory.path);
    if (!await directory.exists()) await directory.create(recursive: true);
    return directory.childFile(name);
  }
}
