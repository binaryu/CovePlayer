import 'dart:convert';
import 'dart:io';

import 'package:charset/charset.dart';
import 'package:crypto/crypto.dart';
import 'package:path_provider/path_provider.dart';

import 'media_source.dart';
import 'subtitle_cue_parser.dart';
import '../../player/subtitle_playback_policy.dart';

typedef SubtitleBytesLoader = Future<List<int>> Function(Uri uri);

/// Converts textual sidecars to a bounded app-owned UTF-8 cache before the
/// player opens the media. Bitmap subtitles remain on their original URI.
class LocalSubtitleTextCache {
  LocalSubtitleTextCache({Future<Directory> Function()? cacheDirectory})
    : _cacheDirectory = cacheDirectory ?? getTemporaryDirectory;

  static const maximumSubtitleBytes =
      SubtitlePlaybackPolicy.maximumSubtitleBytes;
  static const maximumSubtitleCues = SubtitlePlaybackPolicy.maximumTimelineCues;
  static const _maximumCacheEntries = 64;
  static const _textCodecs = {'srt', 'vtt', 'ass', 'ssa'};
  static const _timelineTextCodecs = {
    ..._textCodecs,
    'subrip',
    'webvtt',
    'smi',
    'sami',
    'sub',
    'microdvd',
  };

  final Future<Directory> Function() _cacheDirectory;

  Future<List<MediaExternalSubtitle>> normalize(
    Iterable<MediaExternalSubtitle> subtitles, {
    SubtitleBytesLoader? bytesLoader,
  }) async {
    final result = <MediaExternalSubtitle>[];
    for (final subtitle in subtitles) {
      final codec = subtitle.codec?.toLowerCase();
      if (!_textCodecs.contains(codec)) {
        result.add(subtitle);
        continue;
      }
      try {
        result.add(
          await _normalizeTextSubtitle(
            subtitle,
            bytesLoader: bytesLoader ?? _readFileBytes,
          ),
        );
      } on Object {
        // A sidecar failure must not prevent the primary media from opening.
        result.add(subtitle);
      }
    }
    return List.unmodifiable(result);
  }

  /// Parses cue timing while retaining the caller's URI and subtitle metadata.
  ///
  /// Manually selected subtitles belong to the current playback session and
  /// must not be replaced by an app-owned cache path or persisted implicitly.
  Future<MediaExternalSubtitle> prepareForTimeline(
    MediaExternalSubtitle subtitle, {
    required SubtitleBytesLoader bytesLoader,
    double? videoFrameRate,
  }) async {
    final codec = subtitle.codec?.toLowerCase();
    if (!_timelineTextCodecs.contains(codec)) return subtitle;
    try {
      final bytes = await bytesLoader(subtitle.uri);
      if (bytes.isEmpty || bytes.length > maximumSubtitleBytes) {
        throw const FormatException('Subtitle size is invalid.');
      }
      final text = _decode(
        bytes,
      ).replaceAll('\r\n', '\n').replaceAll('\r', '\n');
      return MediaExternalSubtitle(
        uri: subtitle.uri,
        label: subtitle.label,
        codec: subtitle.codec,
        selectedByDefault: subtitle.selectedByDefault,
        cues: parseSubtitleCues(
          text,
          codec: codec!,
          maximumCues: maximumSubtitleCues,
          frameRate: videoFrameRate,
          subtitleLabel: subtitle.label,
        ),
      );
    } on Object {
      return subtitle;
    }
  }

  Future<MediaExternalSubtitle> _normalizeTextSubtitle(
    MediaExternalSubtitle subtitle, {
    required SubtitleBytesLoader bytesLoader,
  }) async {
    final bytes = await bytesLoader(subtitle.uri);
    if (bytes.isEmpty || bytes.length > maximumSubtitleBytes) {
      throw const FormatException('Subtitle size is invalid.');
    }
    final text = _decode(bytes).replaceAll('\r\n', '\n').replaceAll('\r', '\n');
    final utf8Bytes = utf8.encode(text);
    final directory = Directory(
      '${(await _cacheDirectory()).path}${Platform.pathSeparator}cove_subtitles',
    );
    await directory.create(recursive: true);
    final codec = subtitle.codec?.toLowerCase() ?? 'subtitle';
    final file = File(
      '${directory.path}${Platform.pathSeparator}'
      '${_contentHash(utf8Bytes)}.${_safeExtension(codec)}',
    );
    if (!await file.exists()) {
      await file.writeAsBytes(utf8Bytes, flush: true);
    } else {
      await file.setLastModified(DateTime.now());
    }
    await _trim(directory, keep: file.path);
    final cues = parseSubtitleCues(
      text,
      codec: codec,
      maximumCues: maximumSubtitleCues,
    );
    return MediaExternalSubtitle(
      uri: file.uri,
      label: subtitle.label,
      codec: subtitle.codec,
      selectedByDefault: subtitle.selectedByDefault,
      cues: cues,
    );
  }

  Future<List<int>> _readFileBytes(Uri uri) async {
    if (uri.scheme != 'file') {
      throw const FileSystemException(
        'A byte loader is required for this URI.',
      );
    }
    final file = File.fromUri(uri);
    final length = await file.length();
    if (length <= 0 || length > maximumSubtitleBytes) {
      throw const FormatException('Subtitle size is invalid.');
    }
    return file.readAsBytes();
  }

  String decodeText(List<int> bytes) {
    if (bytes.isEmpty || bytes.length > maximumSubtitleBytes) {
      throw const FormatException('Subtitle size is invalid.');
    }
    return _decode(bytes).replaceAll('\r\n', '\n').replaceAll('\r', '\n');
  }

  String _decode(List<int> bytes) {
    if (_startsWith(bytes, const [0xEF, 0xBB, 0xBF])) {
      return utf8.decode(bytes.sublist(3));
    }
    if (_startsWith(bytes, const [0x00, 0x00, 0xFE, 0xFF]) ||
        _startsWith(bytes, const [0xFF, 0xFE, 0x00, 0x00])) {
      return utf32.decode(bytes);
    }
    if (_startsWith(bytes, const [0xFF, 0xFE]) ||
        _startsWith(bytes, const [0xFE, 0xFF])) {
      return utf16.decode(bytes);
    }
    final encoding = Charset.detect(
      bytes,
      orders: [utf8, gbk, shiftJis, eucKr, windows1252],
    );
    if (encoding == null) {
      throw const FormatException('Unsupported subtitle encoding.');
    }
    return encoding.decode(bytes);
  }

  bool _startsWith(List<int> bytes, List<int> prefix) {
    if (bytes.length < prefix.length) return false;
    for (var index = 0; index < prefix.length; index++) {
      if (bytes[index] != prefix[index]) return false;
    }
    return true;
  }

  String _contentHash(List<int> bytes) {
    return '${bytes.length.toRadixString(16)}-${sha256.convert(bytes)}';
  }

  String _safeExtension(String value) =>
      RegExp(r'^[a-z0-9]{1,8}$').hasMatch(value) ? value : 'subtitle';

  Future<void> _trim(Directory directory, {required String keep}) async {
    final files = <({File file, DateTime modified})>[];
    await for (final entity in directory.list(followLinks: false)) {
      if (entity is! File) continue;
      final stat = await entity.stat();
      files.add((file: entity, modified: stat.modified));
    }
    if (files.length <= _maximumCacheEntries) return;
    files.sort((left, right) => left.modified.compareTo(right.modified));
    for (final entry in files.take(files.length - _maximumCacheEntries)) {
      if (entry.file.path == keep) continue;
      try {
        await entry.file.delete();
      } on FileSystemException {
        // Cache cleanup is best effort.
      }
    }
  }
}
