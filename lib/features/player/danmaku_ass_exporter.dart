import 'dart:math' as math;

import 'danmaku/danmaku_models.dart';
import 'danmaku/danmaku_render_policy.dart';
import '../../player/subtitle_playback_policy.dart';

class DanmakuAssOptions {
  const DanmakuAssOptions({
    required this.timeOffsetMilliseconds,
    this.filterRules = const [],
    required this.mergeDuplicates,
    required this.showScroll,
    required this.showTop,
    required this.showBottom,
    required this.fontSize,
    required this.area,
    required this.opacity,
    required this.bold,
    this.strokeWidth = 1.5,
    this.shadow = 0,
    this.lineHeight = 1.6,
    this.avoidOverlap = true,
    required this.maxRows,
    this.scrollMaxRows = 0,
    this.topMaxRows = 0,
    this.bottomMaxRows = 0,
    this.convertToSimplified = false,
  });

  final int timeOffsetMilliseconds;
  final Iterable<DanmakuFilterRule> filterRules;
  final bool mergeDuplicates;
  final bool showScroll;
  final bool showTop;
  final bool showBottom;
  final double fontSize;
  final double area;
  final double opacity;
  final bool bold;
  final double strokeWidth;
  final double shadow;
  final double lineHeight;
  final bool avoidOverlap;
  final int maxRows;
  final int scrollMaxRows;
  final int topMaxRows;
  final int bottomMaxRows;
  final bool convertToSimplified;
}

abstract final class DanmakuAssExporter {
  static const _playResX = 1920;
  static const _playResY = 1080;
  static const _maximumComments = 50000;

  static String export(
    Iterable<DanmakuComment> comments, {
    required DanmakuAssOptions options,
  }) {
    final filtered =
        DanmakuRenderPolicy.apply(
          comments,
          timeOffsetMilliseconds: options.timeOffsetMilliseconds,
          filterRules: options.filterRules,
          mergeDuplicates: options.mergeDuplicates,
          convertToSimplified: options.convertToSimplified,
        ).where(
          (comment) => switch (comment.type) {
            DanmakuItemType.scroll => options.showScroll,
            DanmakuItemType.top => options.showTop,
            DanmakuItemType.bottom => options.showBottom,
            DanmakuItemType.special => false,
          },
        );

    final fontSize = options.fontSize.clamp(10, 72).toDouble();
    final lineHeight = math.max(
      18,
      (fontSize * 1.35 * options.lineHeight / 1.6).ceil(),
    );
    final usableHeight = (_playResY * options.area.clamp(.15, 1)).floor();
    final automaticRows = math.max(1, usableHeight ~/ lineHeight);
    final rowCount = options.maxRows > 0
        ? math.min(options.maxRows, automaticRows)
        : automaticRows;
    int rowsFor(int configured) =>
        configured > 0 ? math.min(configured, automaticRows) : rowCount;
    final scrollRows = rowsFor(options.scrollMaxRows);
    final topRows = rowsFor(options.topMaxRows);
    final bottomRows = rowsFor(options.bottomMaxRows);
    final opacity = options.opacity.clamp(0, 1).toDouble();
    final assAlpha = ((1 - opacity) * 255).round().clamp(0, 255);
    final weight = options.bold ? -1 : 0;

    final output = StringBuffer()
      ..writeln('[Script Info]')
      ..writeln('ScriptType: v4.00+')
      ..writeln('PlayResX: $_playResX')
      ..writeln('PlayResY: $_playResY')
      ..writeln('WrapStyle: 2')
      ..writeln('ScaledBorderAndShadow: yes')
      ..writeln()
      ..writeln('[V4+ Styles]')
      ..writeln(
        'Format: Name, Fontname, Fontsize, PrimaryColour, SecondaryColour, '
        'OutlineColour, BackColour, Bold, Italic, Underline, StrikeOut, '
        'ScaleX, ScaleY, Spacing, Angle, BorderStyle, Outline, Shadow, '
        'Alignment, MarginL, MarginR, MarginV, Encoding',
      )
      ..writeln(
        'Style: CoveDanmaku,${SubtitlePlaybackPolicy.fallbackFontFamily},${_decimal(fontSize)},'
        '&H00FFFFFF,&H00FFFFFF,&H80000000,&H80000000,$weight,0,0,0,'
        '100,100,0,0,1,${_decimal(options.strokeWidth)},${_decimal(options.shadow)},7,0,0,0,1',
      )
      ..writeln()
      ..writeln('[Events]')
      ..writeln(
        'Format: Layer, Start, End, Style, Name, MarginL, MarginR, '
        'MarginV, Effect, Text',
      );

    var scrollRow = 0;
    var topRow = 0;
    var bottomRow = 0;
    final scrollTrack =
        List<({Duration start, Duration duration, int width})?>.filled(
          scrollRows,
          null,
        );
    final topTrackEnd = List<Duration>.filled(topRows, Duration.zero);
    final bottomTrackEnd = List<Duration>.filled(bottomRows, Duration.zero);
    var count = 0;
    for (final comment in filtered) {
      if (count >= _maximumComments) break;
      final start = comment.start < Duration.zero
          ? Duration.zero
          : comment.start;
      final end = comment.end;
      if (end <= start) continue;

      final text = _escapeText(
        comment.count != null && comment.count! > 1
            ? '${comment.text} x${comment.count}'
            : comment.text,
      );
      if (text.isEmpty) continue;
      final color = _assColor(comment.color.toARGB32());
      final overrides = StringBuffer()
        ..write(r'{\c&H')
        ..write(color)
        ..write(r'&\alpha&H')
        ..write(assAlpha.toRadixString(16).padLeft(2, '0').toUpperCase())
        ..write(r'&\fs')
        ..write(_decimal(fontSize));

      switch (comment.type) {
        case DanmakuItemType.scroll:
          final width = math.max(
            48,
            math.min(8000, text.runes.length * fontSize * .95).round(),
          );
          var row = scrollRow++ % scrollRows;
          if (options.avoidOverlap) {
            final available =
                Iterable<int>.generate(
                  scrollRows,
                  (offset) => (row + offset) % scrollRows,
                ).where((index) {
                  final previous = scrollTrack[index];
                  if (previous == null) return true;
                  final elapsed = (start - previous.start).inMilliseconds;
                  final lifetime = previous.duration.inMilliseconds;
                  if (elapsed >= lifetime) return true;
                  final x =
                      _playResX -
                      elapsed / lifetime * (_playResX + previous.width);
                  final right = x + previous.width;
                  return right <= _playResX &&
                      (previous.width >= width ||
                          right * width <= _playResX * (_playResX - x));
                });
            if (available.isEmpty) continue;
            row = available.first;
          }
          scrollTrack[row] = (
            start: start,
            duration: end - start,
            width: width,
          );
          final y = 16 + row * lineHeight;
          overrides
            ..write(r'\move(')
            ..write('$_playResX,$y,-$width,$y')
            ..write(')}');
        case DanmakuItemType.top:
          var row = topRow++ % topRows;
          if (options.avoidOverlap) {
            final available = Iterable<int>.generate(
              topRows,
              (offset) => (row + offset) % topRows,
            ).where((index) => topTrackEnd[index] <= start);
            if (available.isEmpty) continue;
            row = available.first;
          }
          topTrackEnd[row] = end;
          final y = 16 + row * lineHeight;
          overrides
            ..write(r'\an8\pos(')
            ..write('${_playResX ~/ 2},$y')
            ..write(')}');
        case DanmakuItemType.bottom:
          var row = bottomRow++ % bottomRows;
          if (options.avoidOverlap) {
            final available = Iterable<int>.generate(
              bottomRows,
              (offset) => (row + offset) % bottomRows,
            ).where((index) => bottomTrackEnd[index] <= start);
            if (available.isEmpty) continue;
            row = available.first;
          }
          bottomTrackEnd[row] = end;
          final y = _playResY - 24 - row * lineHeight;
          overrides
            ..write(r'\an2\pos(')
            ..write('${_playResX ~/ 2},$y')
            ..write(')}');
        case DanmakuItemType.special:
          continue;
      }
      output.writeln(
        'Dialogue: 0,${_assTime(start)},${_assTime(end)},CoveDanmaku,,'
        '0,0,0,,${overrides.toString()}$text',
      );
      count++;
    }
    return output.toString();
  }

  static String _escapeText(String value) => value
      .replaceAll(r'\', r'\\')
      .replaceAll('{', r'\{')
      .replaceAll('}', r'\}')
      .replaceAll('\r\n', r'\N')
      .replaceAll('\r', r'\N')
      .replaceAll('\n', r'\N');

  static String _assTime(Duration value) {
    final centiseconds = value.inMilliseconds ~/ 10;
    final hours = centiseconds ~/ 360000;
    final minutes = centiseconds ~/ 6000 % 60;
    final seconds = centiseconds ~/ 100 % 60;
    final fraction = centiseconds % 100;
    return '$hours:${minutes.toString().padLeft(2, '0')}:'
        '${seconds.toString().padLeft(2, '0')}.'
        '${fraction.toString().padLeft(2, '0')}';
  }

  static String _assColor(int argb) {
    final red = (argb >> 16) & 0xff;
    final green = (argb >> 8) & 0xff;
    final blue = argb & 0xff;
    return '${blue.toRadixString(16).padLeft(2, '0')}'
            '${green.toRadixString(16).padLeft(2, '0')}'
            '${red.toRadixString(16).padLeft(2, '0')}'
        .toUpperCase();
  }

  static String _decimal(double value) => value == value.roundToDouble()
      ? value.round().toString()
      : value.toStringAsFixed(1);
}
