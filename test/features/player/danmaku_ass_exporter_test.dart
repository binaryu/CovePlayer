import 'package:cove_player/features/player/danmaku/danmaku_models.dart';
import 'package:cove_player/features/player/danmaku_ass_exporter.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const options = DanmakuAssOptions(
    timeOffsetMilliseconds: 500,
    filterRules: [DanmakuFilterRule(pattern: 'blocked')],
    mergeDuplicates: true,
    showScroll: true,
    showTop: true,
    showBottom: true,
    fontSize: 24,
    area: .5,
    opacity: .75,
    bold: true,
    maxRows: 3,
  );

  test(
    'exports supported comments with filtering, offset and ASS escaping',
    () {
      final ass = DanmakuAssExporter.export(const [
        DanmakuComment(
          start: Duration(seconds: 1),
          text: 'a\\b{c}\nd',
          color: Color(0xFFFF0000),
        ),
        DanmakuComment(
          start: Duration(seconds: 2),
          text: 'top',
          type: DanmakuItemType.top,
        ),
        DanmakuComment(
          start: Duration(seconds: 3),
          text: 'bottom',
          type: DanmakuItemType.bottom,
        ),
        DanmakuComment(start: Duration(seconds: 4), text: 'blocked content'),
        DanmakuComment(
          start: Duration(seconds: 5),
          text: 'special',
          type: DanmakuItemType.special,
        ),
      ], options: options);

      expect(ass, contains(r'\move('));
      expect(ass, contains(r'\an8\pos('));
      expect(ass, contains(r'\an2\pos('));
      expect(ass, contains(r'a\\b\{c\}\Nd'));
      expect(ass, contains('0:00:01.50'));
      expect(ass, contains(r'\c&H0000FF&'));
      expect(ass, isNot(contains('blocked content')));
      expect(ass, isNot(contains('special')));
    },
  );
}
