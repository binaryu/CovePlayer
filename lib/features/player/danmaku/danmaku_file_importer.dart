import 'package:file_selector/file_selector.dart';

import 'danmaku_models.dart';
import 'danmaku_parser.dart';

/// A user-selected local danmaku file loaded for the active player session.
class DanmakuFileImport {
  const DanmakuFileImport({required this.name, required this.comments});

  final String name;
  final List<DanmakuComment> comments;
}

/// User-facing error for a selected file that contains no usable comments.
class DanmakuImportException implements Exception {
  const DanmakuImportException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Opens and parses user-selected Bilibili-style XML files.
///
/// The official file selector retains platform-specific document permissions.
/// Comments stay in memory and belong only to the active playback session.
class DanmakuFileImporter {
  const DanmakuFileImporter({this.parser = const DanmakuXmlParser()});

  static const typeGroup = XTypeGroup(
    label: 'Danmaku XML',
    extensions: <String>['xml'],
    mimeTypes: <String>['application/xml', 'text/xml'],
    uniformTypeIdentifiers: <String>['public.xml'],
    webWildCards: <String>['.xml', 'text/xml', 'application/xml'],
  );

  final DanmakuXmlParser parser;

  Future<DanmakuFileImport?> pick() async {
    final file = await openFile(
      acceptedTypeGroups: const <XTypeGroup>[typeGroup],
    );
    return file == null ? null : importFile(file);
  }

  Future<DanmakuFileImport> importFile(XFile file) async {
    final comments = parser.parse(decodeDanmakuBytes(await file.readAsBytes()));
    if (comments.isEmpty) {
      throw const DanmakuImportException(
        'No usable comments in this XML file.',
      );
    }
    return DanmakuFileImport(
      name: file.name.isEmpty ? 'danmaku.xml' : file.name,
      comments: comments,
    );
  }
}
