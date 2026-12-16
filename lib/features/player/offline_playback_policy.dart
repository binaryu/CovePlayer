import 'package:flutter/foundation.dart';

import '../../core/storage/app_preferences.dart';

/// Defines the narrow fallback path for a completed Android offline download.
///
/// Android's SimpleCache belongs to Media3. MPV cannot consume that cache, so
/// an offline fallback must use Media3 even when MPV is the user's normal
/// online playback preference.
abstract final class OfflinePlaybackFallback {
  static bool canUse({
    required TargetPlatform platform,
    String? mediaSourceId,
  }) =>
      platform == TargetPlatform.android &&
      (mediaSourceId == null || mediaSourceId.trim().isEmpty);

  static const engine = PlayerEnginePreference.exoPlayer;
}
