import 'package:flutter/foundation.dart';

import '../core/storage/app_preferences.dart';
import 'player_engine.dart';

abstract interface class NativeVideoController
    implements PlayerCommandExecutor {
  Future<void> play();
  Future<void> pause();
  Future<void> stop();
  Future<void> seek(Duration position);
  Future<void> setRate(double rate);
  Future<void> setVolume(double volume);
  Future<void> frameStep({required bool backward});
  Future<Uint8List?> screenshot();
  Future<void> dispose();
  Future<void> setSubtitleStyle({
    required double scale,
    bool bold = false,
    double secondaryScale = 1,
    int secondaryPosition = 0,
    SubtitleAssOverride primaryAssOverride = SubtitleAssOverride.no,
    SubtitleAssOverride secondaryAssOverride = SubtitleAssOverride.strip,
    required double bottomPadding,
    double topPadding = .05,
    int backgroundColor = 0xFF000000,
    double backgroundOpacity = 0,
    required int delayMilliseconds,
    required int color,
    required double opacity,
    required double outlineSize,
    required double shadowOffset,
    String? fontPath,
    String? fontFamily,
  });
}
