import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../core/storage/app_data_directory.dart';
import '../core/domain/anime4k_policy.dart';

Future<File> materializeAnime4kShader(Anime4kShaderAsset asset) async {
  final support = await AppDataDirectory.shared.applicationSupportDirectory();
  final directory = Directory('${support.path}${Platform.pathSeparator}anime4k');
  await directory.create(recursive: true);
  final file = File('${directory.path}${Platform.pathSeparator}${asset.fileName}');
  final bundleData = await rootBundle.load(asset.assetPath);
  final content = bundleData.buffer.asUint8List(
    bundleData.offsetInBytes,
    bundleData.lengthInBytes,
  );
  if (!await file.exists() || !listEquals(await file.readAsBytes(), content)) {
    final temporary = File(
      '${file.path}.${DateTime.now().microsecondsSinceEpoch}.tmp',
    );
    try {
      await temporary.writeAsBytes(content, flush: true);
      await temporary.rename(file.path);
    } on Object {
      if (await temporary.exists()) await temporary.delete();
      rethrow;
    }
  }
  return file;
}
