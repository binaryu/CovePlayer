import 'package:pinyin/pinyin.dart';

import '../library/subtitle_cue_parser.dart';
import '../../player/subtitle_playback_policy.dart';

enum SubtitleChineseConversion { simplified, traditional }

String convertChineseSubtitleTask(
  (String, String, SubtitleChineseConversion) input,
) => convertChineseSubtitleDocument(
  input.$1,
  codec: input.$2,
  direction: input.$3,
);

String convertChineseSubtitleDocument(
  String document, {
  required String codec,
  required SubtitleChineseConversion direction,
}) {
  final format = switch (codec.toLowerCase()) {
    'subrip' => 'srt',
    'webvtt' => 'vtt',
    final value => value,
  };
  if (!const {'srt', 'vtt', 'ass', 'ssa'}.contains(format)) {
    throw const FormatException('当前字幕格式不支持简繁转换');
  }
  if (document.length > 2 * 1024 * 1024) {
    throw const FormatException('字幕过长，无法安全转换');
  }
  final convert = direction == SubtitleChineseConversion.simplified
      ? ChineseHelper.convertToSimplifiedChinese
      : ChineseHelper.convertToTraditionalChinese;
  if (format == 'vtt' &&
      !document
          .replaceFirst('\ufeff', '')
          .trimLeft()
          .toUpperCase()
          .startsWith('WEBVTT')) {
    throw const FormatException('字幕结构无法安全转换');
  }
  var eventCount = 0;
  final String output;
  if (format == 'ass' || format == 'ssa') {
    var inEvents = false;
    int? textIndex;
    output = document.splitMapJoin(
      RegExp(r'\r\n|\r|\n'),
      onMatch: (match) => match[0]!,
      onNonMatch: (line) {
        final trimmed = line.trim();
        final lower = trimmed.toLowerCase();
        if (lower.startsWith('[') && lower.endsWith(']')) {
          inEvents = lower == '[events]';
          if (inEvents) textIndex = null;
          return line;
        }
        if (inEvents && lower.startsWith('format:')) {
          final fields = lower
              .substring(7)
              .split(',')
              .map((e) => e.trim())
              .toList();
          if (fields.isEmpty ||
              fields.last != 'text' ||
              fields.where((name) => name == 'text').length != 1 ||
              !fields.contains('start') ||
              !fields.contains('end')) {
            throw const FormatException('字幕结构无法安全转换');
          }
          textIndex = fields.length - 1;
          return line;
        }
        if (!lower.startsWith('dialogue:')) return line;
        final index = textIndex;
        if (!inEvents || index == null) {
          throw const FormatException('字幕结构无法安全转换');
        }
        var position = line.indexOf(':') + 1;
        for (var field = 0; field < index; field++) {
          final comma = line.indexOf(',', position);
          if (comma < 0) throw const FormatException('字幕结构无法安全转换');
          position = comma + 1;
        }
        final content = line.substring(position);
        if (RegExp(
          r'\{[^}]*\\p[1-9]\d*',
          caseSensitive: false,
        ).hasMatch(content)) {
          throw const FormatException('绘图字幕不支持简繁转换');
        }
        eventCount++;
        return line.substring(0, position) +
            _convertVisible(content, convert, ass: true);
      },
    );
  } else {
    output = document.splitMapJoin(
      RegExp(r'(?:\r\n|\r(?!\n)|\n)[ \t]*(?:\r\n|\r(?!\n)|\n)'),
      onMatch: (match) => match[0]!,
      onNonMatch: (block) {
        if (block.trim().isEmpty) return block;
        final lines = block.split(RegExp(r'\r\n|\r|\n'));
        final first = lines.first
            .trim()
            .replaceFirst('\ufeff', '')
            .toUpperCase();
        final metadata =
            format == 'vtt' &&
            (first == 'WEBVTT' ||
                first.startsWith('WEBVTT ') ||
                first == 'NOTE' ||
                first.startsWith('NOTE ') ||
                first == 'STYLE' ||
                first == 'REGION');
        if (metadata) return block;
        final timing = lines.indexWhere(
          (line) => RegExp(r'^\s*\S+\s*-->\s*\S+').hasMatch(line),
        );
        if (timing < 0) {
          throw const FormatException('字幕结构无法安全转换');
        }
        eventCount++;
        var lineNumber = 0;
        return block.splitMapJoin(
          RegExp(r'\r\n|\r|\n'),
          onMatch: (match) => match[0]!,
          onNonMatch: (line) {
            final current = lineNumber++;
            return current > timing ? _convertVisible(line, convert) : line;
          },
        );
      },
    );
  }
  final cues = parseSubtitleCues(
    document,
    codec: format,
    maximumCues: SubtitlePlaybackPolicy.maximumTimelineCues + 1,
  );
  if (eventCount == 0 ||
      eventCount > SubtitlePlaybackPolicy.maximumTimelineCues ||
      cues.length != eventCount) {
    throw const FormatException('字幕无法完整解析或字幕条数过多');
  }
  return output;
}

String _convertVisible(
  String text,
  String Function(String) convert, {
  bool ass = false,
}) {
  final result = StringBuffer();
  final entity = RegExp(r'&(?:#[0-9]+|#x[0-9a-fA-F]+|[a-zA-Z][a-zA-Z0-9]+);');
  void writeConverted(int start, int end) {
    if (end - start > 512) throw const FormatException('字幕单段过长，无法安全转换');
    result.write(convert(text.substring(start, end)));
  }

  var plainStart = 0;
  var index = 0;
  while (index < text.length) {
    final character = text[index];
    var end = index;
    String? replacement;
    if (character == '{' && (ass || text.startsWith('{\\', index))) {
      end = text.indexOf('}', index + 1);
      if (end < 0) throw const FormatException('字幕结构无法安全转换');
      end++;
    } else if (!ass && character == '<') {
      String? quote;
      end = index + 1;
      while (end < text.length) {
        final current = text[end];
        if (quote != null) {
          if (current == quote) quote = null;
        } else if (current == '"' || current == "'") {
          quote = current;
        } else if (current == '>') {
          break;
        }
        end++;
      }
      if (end >= text.length) throw const FormatException('字幕结构无法安全转换');
      end++;
    } else if (ass && character == r'\' && index + 1 < text.length) {
      end = index + 2;
    } else if (!ass && character == '&') {
      final match = entity.matchAsPrefix(text, index);
      if (match != null) {
        final token = match[0]!;
        end = index + token.length;
        if (token.startsWith('&#')) {
          final hex = token.length > 3 && token[2].toLowerCase() == 'x';
          final digits = token.substring(hex ? 3 : 2, token.length - 1);
          final code = int.tryParse(digits, radix: hex ? 16 : 10);
          if (code != null && ChineseHelper.isChineseCode(code)) {
            replacement = convert(String.fromCharCode(code))
                .runes.map((value) => '&#$value;').join();
          }
        }
      }
    }
    if (end == index) {
      index++;
      continue;
    }
    writeConverted(plainStart, index);
    result.write(replacement ?? text.substring(index, end));
    index = end;
    plainStart = index;
  }
  writeConverted(plainStart, text.length);
  return result.toString();
}
