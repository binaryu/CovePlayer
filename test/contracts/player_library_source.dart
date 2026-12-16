import 'dart:io';

String readPlayerLibrary() => readDartLibrary('lib/features/player/player_page.dart');

String readDartLibrary(String path) {
  final entry = File(path);
  final source = entry.readAsStringSync();
  final parts = RegExp(r"^part '([^']+)';", multiLine: true);
  return [
    source,
    for (final match in parts.allMatches(source))
      File.fromUri(entry.uri.resolve(match[1]!)).readAsStringSync(),
  ].join('\n').replaceAll('\r\n', '\n');
}
