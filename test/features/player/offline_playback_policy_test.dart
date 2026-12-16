import 'package:cove_player/core/storage/app_preferences.dart';
import 'package:cove_player/features/player/offline_playback_policy.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'offline cache fallback is restricted to the Android default source',
    () {
      expect(
        OfflinePlaybackFallback.canUse(
          platform: TargetPlatform.android,
          mediaSourceId: null,
        ),
        isTrue,
      );
      expect(
        OfflinePlaybackFallback.canUse(
          platform: TargetPlatform.android,
          mediaSourceId: 'version-2',
        ),
        isFalse,
      );
      expect(
        OfflinePlaybackFallback.canUse(
          platform: TargetPlatform.windows,
          mediaSourceId: null,
        ),
        isFalse,
      );
    },
  );

  test('offline cache fallback always selects the Media3-capable engine', () {
    expect(OfflinePlaybackFallback.engine, PlayerEnginePreference.exoPlayer);
  });
}
