import 'package:cove_player/core/storage/app_preferences.dart';
import 'package:cove_player/features/player/player_setting_models.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  setUp(() {
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
  });

  test('per-media pinch zoom persists through backup and restore', () async {
    final preferences = AppPreferences();
    await preferences.setMediaDisplayPreference(
      'server-1',
      'media-1',
      const MediaDisplayPreference(videoZoom: 1.75),
    );

    final backup = preferences.toBackupJson();
    expect(backup['mediaDisplayPreferences'], [
      containsPair('videoZoom', 1.75),
    ]);

    final restored = AppPreferences();
    await restored.restoreBackupJson(backup);
    expect(
      restored.mediaDisplayPreference('server-1', 'media-1').videoZoom,
      1.75,
    );
  });

  test('backup rejects a non-finite or out-of-range pinch zoom', () async {
    final preferences = AppPreferences();
    final backup = Map<String, dynamic>.from(preferences.toBackupJson())
      ..['mediaDisplayPreferences'] = [
        {
          'serverId': 'server-1',
          'mediaId': 'media-1',
          'resizeMode': 'fit',
          'brightness': null,
          'videoZoom': 3.1,
        },
      ];

    await expectLater(
      preferences.restoreBackupJson(backup),
      throwsA(isA<FormatException>()),
    );
  });
}
