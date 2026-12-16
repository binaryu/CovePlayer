import 'package:cove_player/features/player/danmaku/danmaku_models.dart';
import 'package:cove_player/features/library/media_source.dart';
import 'package:cove_player/features/player/player_timeline.dart';
import 'package:cove_player/features/player/playback_target.dart';
import 'package:cove_player/player/player_engine.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('chapter ranges are sorted, deduplicated, clipped, and bounded', () {
    final result = normalizePlayerChapters(const [
      MediaChapter(name: 'late', position: Duration(seconds: 7)),
      MediaChapter(name: 'negative', position: Duration(seconds: -2)),
      MediaChapter(name: 'duplicate', position: Duration(seconds: 7)),
      MediaChapter(name: 'outside', position: Duration(seconds: 20)),
    ], duration: const Duration(seconds: 10));

    expect(result.map((chapter) => chapter.name), ['negative', 'late']);
    expect(result.first.start, Duration.zero);
    expect(result.first.end, const Duration(seconds: 7));
    expect(result.last.end, const Duration(seconds: 10));
  });

  test('chapter starts remain visible without a reliable media duration', () {
    final result = normalizePlayerChapters(const [
      MediaChapter(name: 'second', position: Duration(seconds: 30)),
      MediaChapter(name: 'first', position: Duration(seconds: -2)),
      MediaChapter(name: 'duplicate', position: Duration(seconds: 30)),
    ], duration: Duration.zero);

    expect(result.map((chapter) => chapter.name), ['first', 'second']);
    expect(result.map((chapter) => chapter.start), [
      Duration.zero,
      const Duration(seconds: 30),
    ]);
    expect(result.every((chapter) => chapter.end == null), isTrue);
    expect(
      activePlayerTimelineChapter(result, const Duration(seconds: 10)),
      isNull,
    );
  });

  test('timeline entries merge subtitles and danmaku in stable time order', () {
    final entries = buildPlayerTimelineEntries(
      subtitles: [
        PlayerSubtitle(
          url: Uri.parse('file:///subtitle.srt'),
          label: '中文',
          cues: const [
            MediaSubtitleCue(
              start: Duration(seconds: 3),
              end: Duration(seconds: 4),
              text: '后',
            ),
            MediaSubtitleCue(
              start: Duration(seconds: 1),
              end: Duration(seconds: 2),
              text: '前',
            ),
            MediaSubtitleCue(
              start: Duration(seconds: 5),
              end: Duration(seconds: 5),
              text: '无效',
            ),
          ],
        ),
      ],
      danmaku: const [
        DanmakuComment(
          start: Duration(seconds: 2),
          text: '弹幕',
          duration: Duration(seconds: 1),
        ),
      ],
    );

    expect(entries.map((entry) => entry.text), ['前', '弹幕', '后']);
    expect(entries[1].kind, PlayerTimelineEntryKind.danmaku);
  });

  test('timeline entries clip intervals to a known media duration', () {
    final entries = buildPlayerTimelineEntries(
      subtitles: [
        PlayerSubtitle(
          url: Uri.parse('file:///subtitle.srt'),
          label: '中文',
          cues: const [
            MediaSubtitleCue(
              start: Duration(seconds: 8),
              end: Duration(seconds: 14),
              text: '跨越结尾',
            ),
            MediaSubtitleCue(
              start: Duration(seconds: 10),
              end: Duration(seconds: 11),
              text: '超出范围',
            ),
          ],
        ),
      ],
      danmaku: const [
        DanmakuComment(
          start: Duration(seconds: 9),
          text: '跨越结尾的弹幕',
          duration: Duration(seconds: 4),
        ),
      ],
      duration: const Duration(seconds: 10),
    );

    expect(entries, hasLength(2));
    expect(entries[0].end, const Duration(seconds: 10));
    expect(entries[1].start, const Duration(seconds: 9));
    expect(entries[1].end, const Duration(seconds: 10));
  });

  test(
    'timeline search handles Chinese text and enforces the result limit',
    () {
      final entries = [
        for (var index = 0; index < 4; index++)
          PlayerTimelineEntry(
            kind: PlayerTimelineEntryKind.subtitle,
            label: '中文',
            text: '测试 $index',
            start: Duration(seconds: index),
            end: Duration(seconds: index + 1),
          ),
      ];

      expect(
        searchPlayerTimeline(entries, query: '测试', limit: 2),
        hasLength(2),
      );
      expect(searchPlayerTimeline(entries, query: '不存在'), isEmpty);
      expect(
        activePlayerTimelineEntry(entries, const Duration(seconds: 1))?.text,
        '测试 1',
      );
    },
  );

  test('exact playback speed accepts only the documented range', () {
    expect(parsePlayerSpeed('0.5'), .5);
    expect(parsePlayerSpeed('1.375'), 1.375);
    expect(parsePlayerSpeed('2'), 2.0);
    expect(parsePlayerSpeed(''), isNull);
    expect(parsePlayerSpeed('0.25'), .25);
    expect(parsePlayerSpeed('8'), 8.0);
    expect(parsePlayerSpeed('0.24'), isNull);
    expect(parsePlayerSpeed('8.01'), isNull);
    expect(parsePlayerSpeed('NaN'), isNull);
  });
}
