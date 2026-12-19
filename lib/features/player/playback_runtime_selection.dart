import 'package:flutter/foundation.dart';

import '../../core/storage/app_preferences.dart';
import 'device_profile.dart';

/// Resolves the runtime used by the current Flutter build before negotiation.
///
/// Keeping this adapter at the Flutter boundary preserves the deterministic,
/// platform-independent resolver used by the protocol layer.
PlaybackRuntimeResolution resolveCurrentPlaybackRuntime(
  PlayerEnginePreference preference,
) {
  final platform = switch (defaultTargetPlatform) {
    TargetPlatform.android => PlaybackPlatform.android,
    TargetPlatform.windows => PlaybackPlatform.windows,
    TargetPlatform.linux => PlaybackPlatform.linux,
    _ => PlaybackPlatform.other,
  };
  return const PlaybackRuntimeResolver().resolve(
    platform: platform,
    isWeb: kIsWeb,
    preference: PlaybackKernelPreference.fromPersistedValue(preference.name),
  );
}
