import 'dart:convert';
import 'dart:typed_data';

import 'package:file/file.dart';
import 'package:flutter/material.dart';

import 'danmaku_models.dart';

/// Parses the compact XML format used by Bilibili and many local danmaku
/// files. This parser is intentionally provider-agnostic and does not make a
/// network request.
class DanmakuXmlParser {
  const DanmakuXmlParser();

  List<DanmakuComment> parse(String xml) {
    final comments = <DanmakuComment>[];
    final element = RegExp(
      r'<d\b([^>]*)>([\s\S]*?)</d\s*>',
      caseSensitive: false,
    );
    for (final match in element.allMatches(xml)) {
      final attributes = _attributes(match.group(1) ?? '');
      final rawParams = attributes['p'];
      final rawText = match.group(2) ?? '';
      if (rawParams == null) continue;
      final comment = parseComment(rawParams, _decodeXml(rawText));
      if (comment != null) comments.add(comment);
    }
    comments.sort((a, b) => a.start.compareTo(b.start));
    return List.unmodifiable(comments);
  }

  DanmakuComment? parseComment(String parameters, String content) {
    final fields = parameters.split(',');
    final startSeconds = double.tryParse(fields.first.trim());
    if (startSeconds == null || !startSeconds.isFinite || startSeconds < 0) {
      return null;
    }
    final text = content.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (text.isEmpty) return null;
    final size = _numberAt(fields, 2);
    return DanmakuComment(
      start: Duration(microseconds: (startSeconds * 1000000).round()),
      text: text,
      type: _type(_intAt(fields, 1)),
      color: _color(_intAt(fields, 3)),
      fontSize: size == null || !size.isFinite || size <= 0 ? 18 : size,
    );
  }

  Map<String, String> _attributes(String source) {
    final result = <String, String>{};
    final pattern = RegExp(r'''([\w:-]+)\s*=\s*(["'])(.*?)\2''');
    for (final match in pattern.allMatches(source)) {
      result[match.group(1)!.toLowerCase()] = match.group(3)!;
    }
    return result;
  }

  DanmakuItemType _type(int? value) => switch (value) {
    4 => DanmakuItemType.bottom,
    5 => DanmakuItemType.top,
    7 => DanmakuItemType.special,
    _ => DanmakuItemType.scroll,
  };

  int? _intAt(List<String> fields, int index) =>
      index < fields.length ? int.tryParse(fields[index].trim()) : null;

  double? _numberAt(List<String> fields, int index) =>
      index < fields.length ? double.tryParse(fields[index].trim()) : null;

  Color _color(int? value) {
    if (value == null || value < 0 || value > 0xFFFFFF) return Colors.white;
    return Color(0xFF000000 | value);
  }

  String _decodeXml(String value) {
    var decoded = value
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>')
        .replaceAll('&quot;', '"')
        .replaceAll('&#39;', "'")
        .replaceAll('&apos;', "'")
        .replaceAll('&amp;', '&');
    decoded = decoded.replaceAllMapped(
      RegExp(r'&#x([0-9a-f]+);', caseSensitive: false),
      (match) => _codePoint(match.group(1), 16),
    );
    decoded = decoded.replaceAllMapped(
      RegExp(r'&#(\d+);'),
      (match) => _codePoint(match.group(1), 10),
    );
    return decoded;
  }

  String _codePoint(String? value, int radix) {
    final codePoint = value == null ? null : int.tryParse(value, radix: radix);
    if (codePoint == null || codePoint < 0 || codePoint > 0x10FFFF) return '';
    return String.fromCharCode(codePoint);
  }
}

/// Local-file provider used by an explicit file-import flow.
class LocalDanmakuProvider implements DanmakuProvider {
  const LocalDanmakuProvider(
    this.file, {
    this.parser = const DanmakuXmlParser(),
  });

  final File file;
  final DanmakuXmlParser parser;

  @override
  DanmakuSource get source => DanmakuSource.localFile;

  @override
  Future<List<DanmakuComment>> load() async {
    return parser.parse(decodeDanmakuBytes(await file.readAsBytes()));
  }
}

/// Decodes the text encodings commonly used by exported XML danmaku files.
///
/// UTF-16 must declare its byte order with a BOM. Unknown or malformed input
/// is rejected instead of being silently replaced with invalid characters.
String decodeDanmakuBytes(List<int> bytes) {
  if (bytes.length >= 2 && bytes[0] == 0xFF && bytes[1] == 0xFE) {
    return _decodeUtf16(bytes.sublist(2), Endian.little);
  }
  if (bytes.length >= 2 && bytes[0] == 0xFE && bytes[1] == 0xFF) {
    return _decodeUtf16(bytes.sublist(2), Endian.big);
  }
  return utf8.decode(bytes, allowMalformed: false);
}

String _decodeUtf16(List<int> bytes, Endian endian) {
  if (bytes.length.isOdd) {
    throw const FormatException(
      'UTF-16 danmaku payload has an odd byte count.',
    );
  }
  final units = <int>[];
  for (var index = 0; index < bytes.length; index += 2) {
    final first = bytes[index];
    final second = bytes[index + 1];
    units.add(
      endian == Endian.little ? first | (second << 8) : second | (first << 8),
    );
  }
  return String.fromCharCodes(units);
}
