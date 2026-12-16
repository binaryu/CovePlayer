import 'danmaku_models.dart';

import 'package:pinyin/pinyin.dart';

/// Applies user-owned filters before comments reach the renderer.
///
/// This is deliberately independent from the API protocol: filter rules and
/// duplicate handling stay local and are never sent to a danmaku service.
abstract final class DanmakuRenderPolicy {
  static List<DanmakuComment> apply(
    Iterable<DanmakuComment> comments, {
    required int timeOffsetMilliseconds,
    required bool mergeDuplicates,
    bool convertToSimplified = false,
    Iterable<DanmakuFilterRule> filterRules = const [],
  }) {
    final textRules = filterRules
        .where(
          (rule) => rule.type == DanmakuFilterRuleType.text && rule.isValid,
        )
        .map((rule) => rule.pattern.trim().toLowerCase())
        .toSet();
    final regexRules = filterRules
        .where(
          (rule) => rule.type == DanmakuFilterRuleType.regex && rule.isValid,
        )
        .map((rule) => rule.compiledRegex)
        .whereType<RegExp>()
        .toList(growable: false);
    final blocked = textRules;
    final filtered =
        comments
            .where((comment) => !_isBlocked(comment.text, blocked, regexRules))
            .map((comment) => _withOffset(comment, timeOffsetMilliseconds))
            .map(
              (comment) => convertToSimplified
                  ? _withText(
                      comment,
                      ChineseHelper.convertToSimplifiedChinese(comment.text),
                    )
                  : comment,
            )
            .where((comment) => comment.end > Duration.zero)
            .toList()
          ..sort((left, right) => left.start.compareTo(right.start));
    if (!mergeDuplicates) return List<DanmakuComment>.unmodifiable(filtered);

    final result = <DanmakuComment>[];
    final lastByKey = <String, int>{};
    for (final comment in filtered) {
      final key = '${comment.type.name}\u0000${_normalizedText(comment.text)}';
      final index = lastByKey[key];
      if (index != null &&
          (comment.start - result[index].start).abs() <=
              const Duration(seconds: 1)) {
        final previous = result[index];
        result[index] = DanmakuComment(
          start: previous.start,
          text: previous.text,
          type: previous.type,
          duration: previous.duration,
          color: previous.color,
          fontSize: previous.fontSize,
          count: (previous.count ?? 1) + (comment.count ?? 1),
          gradient: previous.gradient,
          extra: previous.extra,
        );
      } else {
        lastByKey[key] = result.length;
        result.add(comment);
      }
    }
    return List<DanmakuComment>.unmodifiable(result);
  }

  static DanmakuComment _withOffset(DanmakuComment comment, int offsetMs) =>
      offsetMs == 0
      ? comment
      : DanmakuComment(
          start: comment.start + Duration(milliseconds: offsetMs),
          text: comment.text,
          type: comment.type,
          duration: comment.duration,
          color: comment.color,
          fontSize: comment.fontSize,
          count: comment.count,
          gradient: comment.gradient,
          extra: comment.extra,
        );

  static DanmakuComment _withText(DanmakuComment comment, String text) =>
      text == comment.text
      ? comment
      : DanmakuComment(
          start: comment.start,
          text: text,
          type: comment.type,
          duration: comment.duration,
          color: comment.color,
          fontSize: comment.fontSize,
          count: comment.count,
          gradient: comment.gradient,
          extra: comment.extra,
        );

  static bool _isBlocked(
    String text,
    Set<String> blocked,
    Iterable<RegExp> regexRules,
  ) {
    if (blocked.isEmpty && regexRules.isEmpty) return false;
    final normalized = text.toLowerCase();
    return blocked.any(normalized.contains) ||
        regexRules.any((rule) => rule.hasMatch(text));
  }

  static String _normalizedText(String value) =>
      value.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
}
