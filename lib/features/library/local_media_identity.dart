import 'dart:io';

import 'package:crypto/crypto.dart';

/// Produces a bounded content identity without reading an entire large video.
/// The file size plus the first and last samples is stable across moves while
/// remaining cheap enough for an incremental directory index.
abstract final class LocalMediaIdentity {
  static const sampleBytes = 64 * 1024;

  static Future<String?> forFile(File file) async {
    try {
      final length = (await file.length()).toInt();
      if (length <= 0) return null;
      final first = await _read(file, 0, sampleBytes);
      final lastStart = length > sampleBytes ? length - sampleBytes : 0;
      final last = lastStart == 0
          ? const <int>[]
          : await _read(file, lastStart, sampleBytes);
      return fromSamples(length: length, first: first, last: last);
    } on FileSystemException {
      return null;
    }
  }

  static String fromSamples({
    required int length,
    required List<int> first,
    required List<int> last,
  }) {
    final digest = sha256.convert([
      ...length.toString().codeUnits,
      0,
      ...first,
      0,
      ...last,
    ]);
    return 'v1:$length:$digest';
  }

  static Future<List<int>> _read(File file, int start, int maximum) async {
    final bytes = <int>[];
    await for (final chunk in file.openRead(start, start + maximum)) {
      bytes.addAll(chunk);
      if (bytes.length >= maximum) break;
    }
    return bytes.length > maximum
        ? bytes.sublist(0, maximum)
        : List.unmodifiable(bytes);
  }
}
