import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';

Future<Color> artworkAverageColor(ImageProvider provider) async {
  final image = ResizeImage.resizeIfNeeded(16, 16, provider);
  final stream = image.resolve(ImageConfiguration.empty);
  final result = Completer<Color>();
  late final ImageStreamListener listener;
  listener = ImageStreamListener(
    (info, _) async {
      try {
        final bytes = await info.image.toByteData(
          format: ui.ImageByteFormat.rawRgba,
        );
        if (bytes == null) throw StateError('Artwork pixels unavailable');
        var red = 0;
        var green = 0;
        var blue = 0;
        var weight = 0;
        for (var offset = 0; offset < bytes.lengthInBytes; offset += 4) {
          final alpha = bytes.getUint8(offset + 3);
          red += bytes.getUint8(offset) * alpha;
          green += bytes.getUint8(offset + 1) * alpha;
          blue += bytes.getUint8(offset + 2) * alpha;
          weight += alpha;
        }
        if (weight == 0) throw StateError('Artwork has no visible pixels');
        if (!result.isCompleted) {
          result.complete(
            Color.fromARGB(255, red ~/ weight, green ~/ weight, blue ~/ weight),
          );
        }
      } on Object catch (error, stackTrace) {
        if (!result.isCompleted) result.completeError(error, stackTrace);
      }
    },
    onError: (error, stackTrace) {
      if (!result.isCompleted) result.completeError(error, stackTrace);
    },
  );
  stream.addListener(listener);
  try {
    return await result.future.timeout(const Duration(seconds: 5));
  } finally {
    stream.removeListener(listener);
  }
}
