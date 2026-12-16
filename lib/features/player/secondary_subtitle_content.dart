import 'dart:typed_data';

import '../library/media_source.dart';

class SecondarySubtitleContent {
  const SecondarySubtitleContent({
    this.textCues = const [],
    this.imageFrames = const [],
  });

  final List<MediaSubtitleCue> textCues;
  final List<SecondarySubtitleImageFrame> imageFrames;
}

class SecondaryVobSubTrack {
  const SecondaryVobSubTrack({required this.index, required this.label});

  final int index;
  final String label;
}

class SecondarySubtitleImageFrame {
  const SecondarySubtitleImageFrame({required this.time, required this.images});

  final Duration time;
  final List<SecondarySubtitleImage> images;
}

class SecondarySubtitleImage {
  const SecondarySubtitleImage({
    required this.bytes,
    required this.position,
    required this.line,
    required this.width,
    required this.height,
    required this.positionAnchor,
    required this.lineAnchor,
  });

  final Uint8List bytes;
  final double position;
  final double line;
  final double width;
  final double height;
  final int positionAnchor;
  final int lineAnchor;
}
