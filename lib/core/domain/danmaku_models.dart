import 'package:flutter/material.dart';

/// Position of a comment in a danmaku stream.
enum DanmakuItemType { scroll, top, bottom, special }

class DanmakuGradientStop {
  const DanmakuGradientStop({required this.position, required this.color});

  final double position;
  final Color color;

  @override
  bool operator ==(Object other) =>
      other is DanmakuGradientStop &&
      other.position == position &&
      other.color == color;

  @override
  int get hashCode => Object.hash(position, color);
}

class DanmakuLinearGradient {
  const DanmakuLinearGradient({required this.angle, required this.stops});

  final double angle;
  final List<DanmakuGradientStop> stops;

  @override
  bool operator ==(Object other) {
    if (other is! DanmakuLinearGradient || other.angle != angle) return false;
    if (other.stops.length != stops.length) return false;
    for (var index = 0; index < stops.length; index++) {
      if (other.stops[index] != stops[index]) return false;
    }
    return true;
  }

  @override
  int get hashCode => Object.hash(angle, Object.hashAll(stops));
}

/// A renderer-independent comment used by CovePlayer.
///
/// The model deliberately contains no server-specific fields. Providers may
/// keep their source identifier in [extra] without coupling the player to a
/// particular danmaku service.
class DanmakuComment {
  const DanmakuComment({
    required this.start,
    required this.text,
    this.type = DanmakuItemType.scroll,
    this.duration = const Duration(seconds: 8),
    this.color = Colors.white,
    this.fontSize = 18,
    this.count,
    this.gradient,
    this.extra,
  });

  final Duration start;
  final String text;
  final DanmakuItemType type;
  final Duration duration;
  final Color color;
  final double fontSize;
  final int? count;
  final DanmakuLinearGradient? gradient;
  final Object? extra;

  Duration get end => start + duration;

  @override
  bool operator ==(Object other) =>
      other is DanmakuComment &&
      other.start == start &&
      other.text == text &&
      other.type == type &&
      other.duration == duration &&
      other.color == color &&
      other.fontSize == fontSize &&
      other.count == count &&
      other.gradient == gradient;

  @override
  int get hashCode => Object.hash(
    start,
    text,
    type,
    duration,
    color,
    fontSize,
    count,
    gradient,
  );
}

enum DanmakuSource { explicit, localFile, provider }

enum DanmakuFilterRuleType { text, regex }

/// A local-only rule applied before comments reach the renderer.
class DanmakuFilterRule {
  const DanmakuFilterRule({
    required this.pattern,
    this.type = DanmakuFilterRuleType.text,
  });

  final String pattern;
  final DanmakuFilterRuleType type;

  String? get validationError {
    if (pattern.trim().isEmpty) return '规则不能为空';
    if (type != DanmakuFilterRuleType.regex) return null;
    try {
      RegExp(pattern, caseSensitive: false);
      return null;
    } on FormatException {
      return '正则表达式无效';
    }
  }

  bool get isValid => validationError == null;

  RegExp? get compiledRegex {
    if (type != DanmakuFilterRuleType.regex || !isValid) return null;
    return RegExp(pattern, caseSensitive: false);
  }

  DanmakuFilterRule copyWith({String? pattern, DanmakuFilterRuleType? type}) =>
      DanmakuFilterRule(
        pattern: pattern ?? this.pattern,
        type: type ?? this.type,
      );

  Map<String, Object?> toJson() => {'type': type.name, 'pattern': pattern};

  static DanmakuFilterRule? fromJson(Object? value) {
    if (value is! Map || value['pattern'] is! String) return null;
    final typeName = value['type'];
    DanmakuFilterRuleType? type;
    for (final entry in DanmakuFilterRuleType.values) {
      if (entry.name == typeName) {
        type = entry;
        break;
      }
    }
    if (type == null) return null;
    final rule = DanmakuFilterRule(
      pattern: value['pattern'] as String,
      type: type,
    );
    return rule.isValid && rule.pattern.length <= 80 ? rule : null;
  }
}

/// One independently manageable danmaku source in the current player session.
///
/// The track owns only parsed comments and display metadata. It never stores a
/// remote URL or a server credential, so removing a track cannot delete or
/// mutate its source data.
class DanmakuTrack {
  const DanmakuTrack({
    required this.id,
    required this.label,
    required this.source,
    required this.comments,
    this.enabled = true,
    this.removable = true,
    this.timeOffsetMilliseconds = 0,
    this.error,
  });

  final String id;
  final String label;
  final DanmakuSource source;
  final List<DanmakuComment> comments;
  final bool enabled;
  final bool removable;
  final int timeOffsetMilliseconds;
  final String? error;

  int get commentCount => comments.length;

  DanmakuTrack copyWith({
    String? label,
    List<DanmakuComment>? comments,
    bool? enabled,
    bool? removable,
    int? timeOffsetMilliseconds,
    String? error,
    bool clearError = false,
  }) => DanmakuTrack(
    id: id,
    label: label ?? this.label,
    source: source,
    comments: comments ?? this.comments,
    enabled: enabled ?? this.enabled,
    removable: removable ?? this.removable,
    timeOffsetMilliseconds:
        timeOffsetMilliseconds ?? this.timeOffsetMilliseconds,
    error: clearError ? null : error ?? this.error,
  );
}

abstract interface class DanmakuProvider {
  DanmakuSource get source;
  Future<List<DanmakuComment>> load();
}
