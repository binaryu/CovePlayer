import 'package:cove_player/player/subtitle_layout_policy.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('SubtitleLayoutPolicy', () {
    test('primarySubPos maps bottom padding and clamps to valid MPV range', () {
      expect(SubtitleLayoutPolicy.primarySubPos(0.08), closeTo(92.0, 0.001));
      expect(SubtitleLayoutPolicy.primarySubPos(0.0), closeTo(100.0, 0.001));
      expect(SubtitleLayoutPolicy.primarySubPos(1.0), closeTo(0.0, 0.001));
      expect(SubtitleLayoutPolicy.primarySubPos(-0.2), closeTo(100.0, 0.001));
      expect(SubtitleLayoutPolicy.primarySubPos(1.5), closeTo(0.0, 0.001));
    });

    test('resolveSecondaryPosition keeps top placement when separated', () {
      final pos = SubtitleLayoutPolicy.resolveSecondaryPosition(
        requestedSecondaryPos: 0,
        primaryBottomPadding: 0.08,
      );
      expect(pos, 0.0);
    });

    test('resolveSecondaryPosition pushes bottom collisions above primary', () {
      for (final requested in [88, 92, 100]) {
        final pos = SubtitleLayoutPolicy.resolveSecondaryPosition(
          requestedSecondaryPos: requested,
          primaryBottomPadding: 0.08,
        );
        expect(pos, lessThanOrEqualTo(82.0));
      }
    });

    test('resolveSecondaryPosition increases gap when scales are larger', () {
      final normalPos = SubtitleLayoutPolicy.resolveSecondaryPosition(
        requestedSecondaryPos: 90,
        primaryBottomPadding: 0.08,
        primaryScale: 1.0,
        secondaryScale: 1.0,
      );
      final largePos = SubtitleLayoutPolicy.resolveSecondaryPosition(
        requestedSecondaryPos: 90,
        primaryBottomPadding: 0.08,
        primaryScale: 1.6,
        secondaryScale: 1.4,
      );
      expect(largePos, lessThan(normalPos));
    });

    test('resolveSecondaryPosition pushes below when primary is high', () {
      final pos = SubtitleLayoutPolicy.resolveSecondaryPosition(
        requestedSecondaryPos: 25,
        primaryBottomPadding: 0.80,
      );
      expect(pos, greaterThanOrEqualTo(30.0));
    });

    test('isBitmapSubtitleCodec distinguishes bitmap vs text formats', () {
      expect(SubtitleLayoutPolicy.isBitmapSubtitleCodec('hdmv_pgs_subtitle'), isTrue);
      expect(SubtitleLayoutPolicy.isBitmapSubtitleCodec('pgs'), isTrue);
      expect(SubtitleLayoutPolicy.isBitmapSubtitleCodec('dvd_subtitle'), isTrue);
      expect(SubtitleLayoutPolicy.isBitmapSubtitleCodec('vobsub'), isTrue);
      expect(SubtitleLayoutPolicy.isBitmapSubtitleCodec('dvb_subtitle'), isTrue);

      expect(SubtitleLayoutPolicy.isBitmapSubtitleCodec('ass'), isFalse);
      expect(SubtitleLayoutPolicy.isBitmapSubtitleCodec('ssa'), isFalse);
      expect(SubtitleLayoutPolicy.isBitmapSubtitleCodec('subrip'), isFalse);
      expect(SubtitleLayoutPolicy.isBitmapSubtitleCodec('webvtt'), isFalse);
      expect(SubtitleLayoutPolicy.isBitmapSubtitleCodec(null), isFalse);
      expect(SubtitleLayoutPolicy.isBitmapSubtitleCodec(''), isFalse);
    });

    test('normalizeOverlaySubtitleText strips ASS tags and normalizes breaks', () {
      expect(
        SubtitleLayoutPolicy.normalizeOverlaySubtitleText(
          r'{\an2\pos(960,1000)}First line\N{\b1}Second line{\b0}  ',
        ),
        'First line\nSecond line',
      );
      expect(
        SubtitleLayoutPolicy.normalizeOverlaySubtitleText(
          '{\\fad(200,200)}   ',
        ),
        '',
      );
    });
  });
}
