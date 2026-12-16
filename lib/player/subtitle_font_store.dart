import 'dart:convert';
import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/services.dart';

import '../core/storage/app_data_directory.dart';

class ImportedSubtitleFont {
  const ImportedSubtitleFont({
    required this.path,
    required this.family,
    required this.fileName,
  });

  final String path;
  final String family;
  final String fileName;
}

class SubtitleFontStore {
  const SubtitleFontStore();

  static const _maximumBytes = 32 * 1024 * 1024;

  Future<ImportedSubtitleFont> import(
    XFile source, {
    String? targetName,
  }) async {
    final extension = source.name.toLowerCase().split('.').last;
    if (extension != 'ttf' && extension != 'otf') {
      throw const FormatException('仅支持 TTF 或 OTF 字体');
    }
    final bytes = await source.readAsBytes();
    if (bytes.isEmpty || bytes.length > _maximumBytes) {
      throw const FormatException('字体文件为空或超过 32 MB');
    }
    final family = _fontFamily(bytes);
    if (family == null || family.trim().isEmpty) {
      throw const FormatException('无法读取字体家族名称');
    }
    final support = await AppDataDirectory.shared.applicationSupportDirectory();
    final directory = Directory(
      '${support.path}${Platform.pathSeparator}fonts',
    );
    await directory.create(recursive: true);
    final destination = await directory.createTemp('font-');
    final name = targetName ?? 'custom';
    final target = File(
      '${destination.path}${Platform.pathSeparator}$name.$extension',
    );
    await target.create(exclusive: true);
    await target.writeAsBytes(bytes, flush: true);
    return ImportedSubtitleFont(
      path: target.path,
      family: family.trim(),
      fileName: source.name,
    );
  }

  String? _fontFamily(Uint8List bytes) {
    if (bytes.length < 12) return null;
    final data = ByteData.sublistView(bytes);
    final tableCount = data.getUint16(4);
    int? nameOffset;
    int? nameLength;
    for (var index = 0; index < tableCount; index++) {
      final record = 12 + index * 16;
      if (record + 16 > bytes.length) return null;
      final tag = ascii.decode(bytes.sublist(record, record + 4));
      if (tag == 'name') {
        nameOffset = data.getUint32(record + 8);
        nameLength = data.getUint32(record + 12);
        break;
      }
    }
    if (nameOffset == null ||
        nameLength == null ||
        nameOffset + nameLength > bytes.length ||
        nameLength < 6) {
      return null;
    }
    final count = data.getUint16(nameOffset + 2);
    final strings = nameOffset + data.getUint16(nameOffset + 4);
    String? family;
    for (var index = 0; index < count; index++) {
      final record = nameOffset + 6 + index * 12;
      if (record + 12 > nameOffset + nameLength) break;
      final platform = data.getUint16(record);
      final language = data.getUint16(record + 4);
      final nameId = data.getUint16(record + 6);
      if (nameId != 1 && nameId != 16) continue;
      final length = data.getUint16(record + 8);
      final offset = strings + data.getUint16(record + 10);
      if (offset < 0 || offset + length > bytes.length) continue;
      final value = platform == 0 || platform == 3
          ? _decodeUtf16Be(bytes, offset, length)
          : latin1.decode(bytes.sublist(offset, offset + length));
      if (value.trim().isEmpty) continue;
      if (nameId == 16 && (language == 0 || language == 0x409)) return value;
      family ??= value;
    }
    return family;
  }

  String _decodeUtf16Be(Uint8List bytes, int offset, int length) {
    final units = <int>[];
    for (var index = offset; index + 1 < offset + length; index += 2) {
      units.add(bytes[index] << 8 | bytes[index + 1]);
    }
    return String.fromCharCodes(units);
  }
}

abstract final class AppFontRuntime {
  static String get family => _family;
  static String _family = 'Cove Custom App';
  static int _nextFamily = 0;
  static int _loadGeneration = 0;
  static String? _loadedPath;

  static Future<void> load(String path) async {
    final generation = ++_loadGeneration;
    if (path.isEmpty || _loadedPath == path) return;
    final bytes = await File(path).readAsBytes();
    final nextFamily = 'Cove Custom App ${++_nextFamily}';
    final loader = FontLoader(nextFamily)
      ..addFont(Future.value(ByteData.sublistView(bytes)));
    await loader.load();
    if (generation != _loadGeneration) return;
    _loadedPath = path;
    _family = nextFamily;
  }

  static void restore(String path, String family) {
    _loadGeneration++;
    _loadedPath = path.isEmpty ? null : path;
    _family = family;
  }
}

abstract final class SubtitleFontRuntime {
  static String get family => _family;
  static String _family = 'Cove Custom Subtitle';
  static int _nextFamily = 0;
  static String? _loadedPath;
  static String? _requestedPath;
  static final _loading = <String, Future<String?>>{};

  static Future<bool> load(String? path) async {
    _requestedPath = path;
    if (path == null || path.isEmpty) return false;
    if (_loadedPath == path) return true;
    final task = _loading.putIfAbsent(path, () async {
      final file = File(path);
      if (!await file.exists()) return null;
      final bytes = await file.readAsBytes();
      final family = 'Cove Custom Subtitle ${++_nextFamily}';
      final loader = FontLoader(family)
        ..addFont(Future.value(ByteData.sublistView(bytes)));
      await loader.load();
      return family;
    });
    String? family;
    try {
      family = await task;
    } finally {
      if (identical(_loading[path], task)) _loading.remove(path);
    }
    if (_requestedPath != path || family == null) return false;
    _loadedPath = path;
    _family = family;
    return true;
  }
}
