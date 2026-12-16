import 'dart:convert';

import 'package:cove_player/core/storage/app_preferences.dart';
import 'package:cove_player/features/player/player_setting_models.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  test('restores legacy single-media memories as non-anchor matches', () async {
    FlutterSecureStorage.setMockInitialValues({
      'danmaku_match_memories': jsonEncode([
        {
          'serverId': 'server-a',
          'mediaId': 'episode-1',
          'endpointUrl': 'https://danmu.example',
          'episodeId': 1001,
        },
      ]),
    });
    final preferences = AppPreferences();

    await preferences.restore();

    final memory = preferences.danmakuMatchMemory('server-a', 'episode-1');
    expect(memory?.episodeId, 1001);
    expect(memory?.source, DanmakuMatchSource.automatic);
    expect(memory?.isTrustedSeriesAnchor, isFalse);
  });

  test(
    'persists explicit series anchors through backup and startup storage',
    () async {
      final preferences = AppPreferences();
      const memory = DanmakuMatchMemory(
        endpointUrl: 'https://danmu.example',
        episodeId: 1002,
        seriesId: 'series-a',
        seasonNumber: 1,
        episodeNumber: 2,
        candidateLabel: '第 2 集',
        candidateDescription: 'Demo Series',
        candidateAnimeTitle: 'Demo Series',
        candidateEpisodeNumber: 2,
        source: DanmakuMatchSource.userConfirmed,
      );

      await preferences.setDanmakuMatchMemory('server-a', 'episode-2', memory);
      final backup = preferences.toBackupJson();
      final encoded = (backup['danmakuMatchMemories'] as List).single as Map;
      expect(encoded['matchSource'], 'userConfirmed');
      expect(encoded['seriesId'], 'series-a');
      expect(encoded['candidateEpisodeNumber'], 2);

      final backupRestored = AppPreferences();
      await backupRestored.restoreBackupJson(backup);
      final restored = backupRestored.danmakuMatchMemory(
        'server-a',
        'episode-2',
      );
      expect(restored?.isTrustedSeriesAnchor, isTrue);
      expect(restored?.candidateLabel, '第 2 集');
      expect(
        backupRestored.danmakuMatchMemoriesForServer('server-a'),
        hasLength(1),
      );

      final startupRestored = AppPreferences();
      await startupRestored.restore();
      expect(
        startupRestored
            .danmakuMatchMemory('server-a', 'episode-2')
            ?.isTrustedSeriesAnchor,
        isTrue,
      );
    },
  );
}
