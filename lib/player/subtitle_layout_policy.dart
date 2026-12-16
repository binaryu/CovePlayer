/// Shared layout and normalization rules for MPV and overlay subtitles.
abstract final class SubtitleLayoutPolicy {
  /// Default MPV `sub-font-size` baseline before `sub-scale` multiplier.
  static const int baseFontSize = 55;

  /// Clamps a user-configured subtitle scale factor to a safe rendering range.
  static double clampScale(double scale) => scale.clamp(0.5, 2.5).toDouble();

  /// Converts primary bottom padding `[0.0..1.0]` into MPV `sub-pos` `[0..100]`.
  static double primarySubPos(double bottomPadding) =>
      (100.0 - bottomPadding * 100.0).clamp(0.0, 100.0).toDouble();

  /// Resolves a collision-safe vertical position `[0..150]` for the secondary subtitle.
  ///
  /// When [requestedSecondaryPos] falls inside the vertical exclusion zone around
  /// the primary subtitle at [primaryBottomPadding], it is pushed away by a
  /// scale-aware gap so primary and secondary lines do not render on top of
  /// each other.
  static double resolveSecondaryPosition({
    required int requestedSecondaryPos,
    required double primaryBottomPadding,
    double primaryScale = 1.0,
    double secondaryScale = 1.0,
  }) {
    final primaryPos = primarySubPos(primaryBottomPadding);
    final requested = requestedSecondaryPos.clamp(0, 150).toDouble();
    final minGap =
        (10.0 +
                ((clampScale(primaryScale) + clampScale(secondaryScale) - 2.0)
                        .clamp(0.0, 2.0) *
                    4.0))
            .clamp(10.0, 18.0);
    if ((requested - primaryPos).abs() >= minGap) {
      return requested;
    }
    if (requested <= primaryPos || primaryPos + minGap > 100.0) {
      return (primaryPos - minGap).clamp(0.0, 100.0).toDouble();
    }
    return (primaryPos + minGap).clamp(0.0, 100.0).toDouble();
  }

  /// Returns whether [codec] represents an image/bitmap subtitle stream that
  /// cannot be rendered as Flutter text.
  static bool isBitmapSubtitleCodec(String? codec) {
    final normalized = codec?.trim().toLowerCase() ?? '';
    if (normalized.isEmpty) return false;
    const bitmapTokens = [
      'pgs',
      'vobsub',
      'dvd_subtitle',
      'dvdsub',
      'dvb_subtitle',
      'dvbsub',
      'xsub',
      'hdmv',
    ];
    return bitmapTokens.any(normalized.contains);
  }

  static final RegExp _assOverridePattern = RegExp(r'\{\\[^}]*\}');
  static final RegExp _assNewlinePattern = RegExp(r'\\[Nn]');

  /// Cleans raw subtitle text (including residual ASS inline tags and `\N`
  /// line breaks) for plain Flutter overlay rendering.
  static String normalizeOverlaySubtitleText(String raw) {
    if (raw.isEmpty) return '';
    final normalized = raw
        .replaceAll('\r\n', '\n')
        .replaceAll('\r', '\n')
        .replaceAll(_assNewlinePattern, '\n')
        .replaceAll(_assOverridePattern, '');
    final lines = normalized.split('\n').map((line) => line.trim()).toList();
    var start = 0;
    while (start < lines.length && lines[start].isEmpty) {
      start++;
    }
    var end = lines.length;
    while (end > start && lines[end - 1].isEmpty) {
      end--;
    }
    if (start >= end) return '';
    return lines.sublist(start, end).join('\n');
  }
}
