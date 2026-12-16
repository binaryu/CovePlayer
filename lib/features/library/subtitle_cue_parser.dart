import 'package:html/dom.dart' as html;
import 'package:html/parser.dart' as html_parser;

import '../../player/subtitle_playback_policy.dart';
import 'media_source.dart';

const defaultMaximumSubtitleCues = SubtitlePlaybackPolicy.maximumTimelineCues;

/// Parses supported text subtitle formats for timelines and player overlays.
///
/// The parser is deliberately independent from file and platform APIs. A
/// malformed cue is ignored, while a format with no valid cues returns an
/// empty list so the original subtitle URI can still be used for playback.
List<MediaSubtitleCue> parseSubtitleCues(
  String text, {
  required String codec,
  int maximumCues = defaultMaximumSubtitleCues,
  double? frameRate,
  String? subtitleLabel,
}) {
  if (text.trim().isEmpty || maximumCues <= 0) return const [];
  final normalizedCodec = codec.toLowerCase().replaceFirst(RegExp(r'^\.'), '');
  final cues = switch (normalizedCodec) {
    'srt' || 'subrip' => _parseSrt(text, maximumCues),
    'vtt' || 'webvtt' => _parseVtt(text, maximumCues),
    'ass' || 'ssa' => _parseAss(text, maximumCues),
    'smi' ||
    'sami' => _parseSami(text, maximumCues, subtitleLabel: subtitleLabel),
    'sub' ||
    'microdvd' => _parseMicroDvd(text, maximumCues, frameRate: frameRate),
    _ => <MediaSubtitleCue>[],
  };
  final indexed = [
    for (var index = 0; index < cues.length; index++)
      (index: index, cue: cues[index]),
  ];
  indexed.sort((left, right) {
    final start = left.cue.start.compareTo(right.cue.start);
    return start == 0 ? left.index.compareTo(right.index) : start;
  });
  return List.unmodifiable(indexed.map((entry) => entry.cue));
}

List<MediaSubtitleCue> _parseSrt(String text, int maximumCues) {
  final cues = <MediaSubtitleCue>[];
  final blocks = _normalizedLines(text).split(RegExp(r'\n[ \t]*\n'));
  for (final block in blocks) {
    if (cues.length >= maximumCues) break;
    final lines = block.split('\n');
    final timingIndex = lines.indexWhere((line) => line.contains('-->'));
    if (timingIndex < 0) continue;
    final timing = _timingMatch(lines[timingIndex]);
    if (timing == null) continue;
    _appendCue(
      cues,
      _cue(
        timing.group(1),
        timing.group(2),
        lines.sublist(timingIndex + 1).join('\n'),
        vtt: false,
      ),
    );
  }
  return cues;
}

List<MediaSubtitleCue> _parseSami(
  String text,
  int maximumCues, {
  required String? subtitleLabel,
}) {
  final document = html_parser.parse(text, generateSpans: false);
  final events = <({Duration time, Map<String, String> captions})>[];
  final classes = <String>{};
  for (final sync in document.getElementsByTagName('sync')) {
    final milliseconds = int.tryParse(sync.attributes['start'] ?? '');
    if (milliseconds == null || milliseconds < 0) continue;
    final paragraphs = <String, List<String>>{};
    for (final paragraph in sync.getElementsByTagName('p')) {
      if (!identical(_nearestSamiSync(paragraph), sync)) continue;
      final className = (paragraph.attributes['class'] ?? '')
          .trim()
          .toLowerCase();
      final caption = _samiText(paragraph).replaceAll('\u00a0', ' ').trim();
      classes.add(className);
      paragraphs.putIfAbsent(className, () => []).add(caption);
    }
    if (paragraphs.isEmpty) continue;
    events.add((
      time: Duration(milliseconds: milliseconds),
      captions: {
        for (final entry in paragraphs.entries)
          entry.key: entry.value.join('\n').trim(),
      },
    ));
  }
  if (events.isEmpty || classes.isEmpty) return const [];

  final metadata = _samiClassMetadata(document);
  final className = _selectSamiClass(classes, metadata, subtitleLabel);
  final orderedEvents =
      [
        for (var index = 0; index < events.length; index++)
          (index: index, event: events[index]),
      ]..sort((left, right) {
        final time = left.event.time.compareTo(right.event.time);
        return time == 0 ? left.index.compareTo(right.index) : time;
      });

  final cues = <MediaSubtitleCue>[];
  String? activeText;
  Duration? activeStart;
  for (final entry in orderedEvents) {
    final caption = entry.event.captions[className];
    if (caption == null) continue;
    final nextText = _cleanCueText(caption);
    if (activeText != null && activeStart != null) {
      final cue = MediaSubtitleCue(
        start: activeStart,
        end: entry.event.time,
        text: activeText,
      );
      if (cue.isValid) cues.add(cue);
    }
    if (cues.length >= maximumCues) break;
    activeText = nextText.isEmpty ? null : nextText;
    activeStart = activeText == null ? null : entry.event.time;
  }
  return cues;
}

List<MediaSubtitleCue> _parseMicroDvd(
  String text,
  int maximumCues, {
  required double? frameRate,
}) {
  final pattern = RegExp(r'^\s*\{(\d+)\}\{(\d+)\}(.*)$');
  final entries = <({int start, int end, String text})>[];
  double? declaredFrameRate;
  for (final line in _normalizedLines(text).split('\n')) {
    final match = pattern.firstMatch(line);
    if (match == null) continue;
    final start = int.tryParse(match.group(1)!);
    final end = int.tryParse(match.group(2)!);
    final caption = match.group(3)!.trim();
    if (start == null || end == null) continue;
    if (start == 1 && end == 1) {
      final parsedRate = double.tryParse(caption.replaceAll(',', '.'));
      if (parsedRate != null && parsedRate.isFinite && parsedRate > 0) {
        declaredFrameRate = parsedRate;
        continue;
      }
    }
    entries.add((start: start, end: end, text: caption));
  }

  final effectiveFrameRate = declaredFrameRate ?? frameRate;
  if (effectiveFrameRate == null ||
      !effectiveFrameRate.isFinite ||
      effectiveFrameRate <= 0) {
    return const [];
  }

  final cues = <MediaSubtitleCue>[];
  for (final entry in entries) {
    if (cues.length >= maximumCues ||
        entry.start < 0 ||
        entry.end <= entry.start) {
      continue;
    }
    final cue = MediaSubtitleCue(
      start: Duration(
        microseconds:
            (entry.start * Duration.microsecondsPerSecond / effectiveFrameRate)
                .round(),
      ),
      end: Duration(
        microseconds:
            (entry.end * Duration.microsecondsPerSecond / effectiveFrameRate)
                .round(),
      ),
      text: _cleanCueText(entry.text.replaceAll('|', '\n')),
    );
    if (cue.isValid) cues.add(cue);
  }
  return cues;
}

html.Element? _nearestSamiSync(html.Element paragraph) {
  html.Node? parent = paragraph.parentNode;
  while (parent != null) {
    if (parent is html.Element && parent.localName == 'sync') return parent;
    parent = parent.parentNode;
  }
  return null;
}

String _samiText(html.Node node) {
  if (node is html.Text) return node.data;
  if (node is html.Element && node.localName == 'br') return '\n';
  return node.nodes.map(_samiText).join();
}

Map<String, List<String>> _samiClassMetadata(html.Document document) {
  final metadata = <String, List<String>>{};
  final rulePattern = RegExp(r'([^{}]+)\{([^{}]*)\}');
  final classPattern = RegExp(r'\.([\w-]+)');
  final declarationPattern = RegExp(
    r'(?:^|;)\s*(name|lang)\s*:\s*([^;]+)',
    caseSensitive: false,
  );
  for (final style in document.getElementsByTagName('style')) {
    for (final rule in rulePattern.allMatches(style.text)) {
      final entries = <(String, String)>[
        for (final declaration in declarationPattern.allMatches(rule.group(2)!))
          (
            declaration.group(1)!.toLowerCase(),
            declaration
                .group(2)!
                .trim()
                .replaceAll(RegExp(r'''^["']|["']$'''), ''),
          ),
      ];
      for (final selector in classPattern.allMatches(rule.group(1)!)) {
        final className = selector.group(1)!.toLowerCase();
        final values = metadata.putIfAbsent(className, () => []);
        for (final (key, value) in entries) {
          if (value.isNotEmpty && !values.contains(value)) values.add(value);
          if (key == 'lang') {
            final language = value.split('-').first;
            if (language.length >= 2 && !values.contains(language)) {
              values.add(language);
            }
          }
        }
      }
    }
  }
  return metadata;
}

String _selectSamiClass(
  Set<String> classes,
  Map<String, List<String>> metadata,
  String? subtitleLabel,
) {
  final hint = _normalizeSamiHint(subtitleLabel ?? '');
  if (hint.isNotEmpty) {
    var selected = classes.first;
    var selectedScore = 0;
    for (final className in classes) {
      for (final value in [className, ...?metadata[className]]) {
        final candidate = _normalizeSamiHint(value);
        if (candidate.isEmpty) continue;
        final score = candidate == hint
            ? 3
            : candidate.length >= 3 && hint.contains(candidate)
            ? 2
            : hint.length >= 3 && candidate.contains(hint)
            ? 1
            : 0;
        if (score > selectedScore) {
          selected = className;
          selectedScore = score;
        }
      }
    }
    if (selectedScore > 0) return selected;
  }
  return classes.first;
}

String _normalizeSamiHint(String value) =>
    value.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '');

List<MediaSubtitleCue> _parseVtt(String text, int maximumCues) {
  final cues = <MediaSubtitleCue>[];
  final blocks = _normalizedLines(text).split(RegExp(r'\n[ \t]*\n'));
  for (final block in blocks) {
    if (cues.length >= maximumCues) break;
    final lines = block.split('\n');
    if (lines.isEmpty || _isVttMetadata(lines.first)) continue;
    final timingIndex = lines.indexWhere((line) => line.contains('-->'));
    if (timingIndex < 0) continue;
    final timing = _timingMatch(lines[timingIndex]);
    if (timing == null) continue;
    _appendCue(
      cues,
      _cue(
        timing.group(1),
        timing.group(2),
        lines.sublist(timingIndex + 1).join('\n'),
        vtt: true,
      ),
    );
  }
  return cues;
}

List<MediaSubtitleCue> _parseAss(String text, int maximumCues) {
  final cues = <MediaSubtitleCue>[];
  var startIndex = 1;
  var endIndex = 2;
  var textIndex = 9;
  for (final line in _normalizedLines(text).split('\n')) {
    if (cues.length >= maximumCues) break;
    final trimmed = line.trim();
    if (trimmed.isEmpty || trimmed.startsWith(';')) continue;
    final lower = trimmed.toLowerCase();
    if (lower.startsWith('format:')) {
      final fields = trimmed.substring(trimmed.indexOf(':') + 1).split(',');
      final names = [for (final field in fields) field.trim().toLowerCase()];
      final parsedStart = names.indexOf('start');
      final parsedEnd = names.indexOf('end');
      final parsedText = names.indexOf('text');
      if (parsedStart >= 0 && parsedEnd >= 0 && parsedText >= 0) {
        startIndex = parsedStart;
        endIndex = parsedEnd;
        textIndex = parsedText;
      }
      continue;
    }
    if (!lower.startsWith('dialogue:')) continue;
    final payload = trimmed.substring(trimmed.indexOf(':') + 1).trim();
    final fields = payload.split(',');
    final largestIndex = [
      startIndex,
      endIndex,
      textIndex,
    ].reduce((left, right) => left > right ? left : right);
    if (fields.length <= largestIndex) continue;
    final cueText = fields.sublist(textIndex).join(',');
    _appendCue(
      cues,
      _cue(
        fields[startIndex],
        fields[endIndex],
        cueText,
        vtt: false,
        ass: true,
      ),
    );
  }
  return cues;
}

RegExpMatch? _timingMatch(String line) {
  return RegExp(r'^\s*(\S+)\s*-->\s*(\S+)(?:\s+.*)?$').firstMatch(line);
}

MediaSubtitleCue? _cue(
  String? startValue,
  String? endValue,
  String text, {
  required bool vtt,
  bool ass = false,
}) {
  if (startValue == null || endValue == null) return null;
  final start = ass
      ? _parseAssTimestamp(startValue)
      : _parseTimestamp(startValue, allowMinuteOnly: vtt);
  final end = ass
      ? _parseAssTimestamp(endValue)
      : _parseTimestamp(endValue, allowMinuteOnly: vtt);
  if (start == null || end == null) return null;
  final cue = MediaSubtitleCue(
    start: start,
    end: end,
    text: _cleanCueText(text, ass: ass),
  );
  return cue.isValid ? cue : null;
}

void _appendCue(List<MediaSubtitleCue> cues, MediaSubtitleCue? cue) {
  if (cue != null) cues.add(cue);
}

Duration? _parseTimestamp(String value, {required bool allowMinuteOnly}) {
  final normalized = value.trim();
  final withHours = RegExp(
    r'^(\d+):(\d{2}):(\d{2})[,.](\d{1,3})$',
  ).firstMatch(normalized);
  if (withHours != null) {
    return _durationFromParts(
      hours: int.tryParse(withHours.group(1)!),
      minutes: int.tryParse(withHours.group(2)!),
      seconds: int.tryParse(withHours.group(3)!),
      milliseconds: int.tryParse(withHours.group(4)!.padRight(3, '0')),
      requireMinuteLimit: true,
    );
  }
  if (!allowMinuteOnly) return null;
  final withoutHours = RegExp(
    r'^(\d{2,}):(\d{2})[.](\d{1,3})$',
  ).firstMatch(normalized);
  if (withoutHours == null) return null;
  return _durationFromParts(
    hours: 0,
    minutes: int.tryParse(withoutHours.group(1)!),
    seconds: int.tryParse(withoutHours.group(2)!),
    milliseconds: int.tryParse(withoutHours.group(3)!.padRight(3, '0')),
    requireMinuteLimit: false,
  );
}

Duration? _parseAssTimestamp(String value) {
  final match = RegExp(
    r'^(\d+):(\d{1,2}):(\d{2})[.:](\d{1,2})$',
  ).firstMatch(value.trim());
  if (match == null) return null;
  final fraction = int.tryParse(match.group(4)!);
  final centiseconds = fraction == null
      ? null
      : int.tryParse(match.group(4)!.padRight(2, '0'));
  return _durationFromParts(
    hours: int.tryParse(match.group(1)!),
    minutes: int.tryParse(match.group(2)!),
    seconds: int.tryParse(match.group(3)!),
    milliseconds: centiseconds == null ? null : centiseconds * 10,
    requireMinuteLimit: true,
  );
}

Duration? _durationFromParts({
  required int? hours,
  required int? minutes,
  required int? seconds,
  required int? milliseconds,
  required bool requireMinuteLimit,
}) {
  if (hours == null ||
      minutes == null ||
      seconds == null ||
      milliseconds == null ||
      hours < 0 ||
      minutes < 0 ||
      seconds < 0 ||
      milliseconds < 0 ||
      (requireMinuteLimit && minutes >= 60) ||
      seconds >= 60 ||
      milliseconds >= 1000) {
    return null;
  }
  try {
    return Duration(
      hours: hours,
      minutes: minutes,
      seconds: seconds,
      milliseconds: milliseconds,
    );
  } on Object {
    return null;
  }
}

String _normalizedLines(String text) => text
    .replaceAll('\r\n', '\n')
    .replaceAll('\r', '\n')
    .replaceFirst('\ufeff', '');

bool _isVttMetadata(String line) {
  final value = line.trim().toUpperCase();
  return value == 'WEBVTT' ||
      value.startsWith('WEBVTT ') ||
      value == 'NOTE' ||
      value.startsWith('NOTE ') ||
      value == 'STYLE' ||
      value.startsWith('STYLE ') ||
      value == 'REGION' ||
      value.startsWith('REGION ');
}

String _cleanCueText(String value, {bool ass = false}) {
  var text = value
      .replaceAll(r'\N', '\n')
      .replaceAll(r'\n', '\n')
      .replaceAll(RegExp(ass ? r'\{[^{}]*\}' : r'\{\\[^{}]*\}'), '');
  if (!ass) {
    text = text
        .replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), '\n')
        .replaceAll(RegExp(r'<[^<>]*>'), '')
        .replaceAll('&amp;', '&')
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>')
        .replaceAll('&nbsp;', ' ')
        .replaceAllMapped(RegExp(r'&#(x[0-9a-fA-F]+|[0-9]+);'), (match) {
          final token = match.group(1)!;
          final hex = token.startsWith('x');
          final value = int.tryParse(hex ? token.substring(1) : token, radix: hex ? 16 : 10);
          if (value == null || value <= 0 || value > 0x10ffff ||
              (value >= 0xd800 && value <= 0xdfff)) {
            return match[0]!;
          }
          return String.fromCharCode(value);
        });
  }
  final lines = [for (final line in text.split('\n')) line.trimRight()];
  while (lines.isNotEmpty && lines.first.trim().isEmpty) {
    lines.removeAt(0);
  }
  while (lines.isNotEmpty && lines.last.trim().isEmpty) {
    lines.removeLast();
  }
  return lines.join('\n').trim();
}
