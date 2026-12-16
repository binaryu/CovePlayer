import 'package:cove_player/features/library/subtitle_cue_parser.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('parses and sorts valid SRT cues while dropping invalid text', () {
    final cues = parseSubtitleCues('''2
00:00:03,000 --> 00:00:04,000
后

1
00:00:01,000 --> 00:00:02,000
<i>前</i>

3
00:00:05,000 --> 00:00:05,000
无效
''', codec: 'srt');

    expect(cues.map((cue) => cue.text), ['前', '后']);
    expect(cues.first.start, const Duration(seconds: 1));
  });

  test('parses VTT minute-only timestamps and basic ASS dialogue', () {
    final vtt = parseSubtitleCues('''WEBVTT

00:01.500 --> 00:02.000
VTT
''', codec: 'vtt');
    final ass = parseSubtitleCues('''[Events]
      Format: Layer, Start, End, Style, Name, MarginL, MarginR, MarginV, Effect, Text
      Dialogue: 0,0:00:01.00,0:00:02.50,Default,,0,0,0,,ASS\\N文本
''', codec: 'ass');

    expect(vtt.single.start, const Duration(milliseconds: 1500));
    expect(ass.single.text, 'ASS\n文本');
    expect(ass.single.end, const Duration(milliseconds: 2500));
  });

  test('parser obeys the cue limit and returns no cues for unknown codecs', () {
    final cues = parseSubtitleCues(
      '''1
00:00:00,000 --> 00:00:01,000
one

2
00:00:01,000 --> 00:00:02,000
two
''',
      codec: 'srt',
      maximumCues: 1,
    );

    expect(cues, hasLength(1));
    expect(parseSubtitleCues('anything', codec: 'pgs'), isEmpty);
  });
}
