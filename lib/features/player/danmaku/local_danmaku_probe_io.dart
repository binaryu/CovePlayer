import 'package:file/local.dart';

import 'danmaku_parser.dart';

const LocalFileSystem _localFileSystem = LocalFileSystem();

/// Probes the filesystem next to [mediaUri] for a sibling `.xml` danmaku file.
LocalDanmakuProvider? probeSiblingLocalDanmakuProvider(Uri mediaUri) {
  if (mediaUri.scheme != 'file') return null;
  try {
    final mediaPath = mediaUri.toFilePath();
    if (mediaPath.trim().isEmpty) return null;
    final xmlPath = mediaPath.replaceFirst(RegExp(r'\.[^.\\/]+$'), '.xml');
    if (xmlPath == mediaPath) return null;
    final xmlFile = _localFileSystem.file(xmlPath);
    if (!xmlFile.existsSync()) return null;
    return LocalDanmakuProvider(xmlFile);
  } on Object {
    return null;
  }
}
