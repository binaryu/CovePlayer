import 'package:cove_player/core/storage/app_preferences.dart';
import 'package:cove_player/features/player/player_setting_models.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  setUp(() {
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
  });

  test('selection preferences resolve item over series over account', () async {
    final preferences = AppPreferences();
    await preferences.updatePlaybackSelection(
      'server-1',
      'user-1',
      PlaybackSelectionScope.account,
      const PlaybackSelectionPreference(
        source: PlaybackSourceFingerprint(
          container: 'mp4',
          videoCodec: 'h264',
          height: 1080,
        ),
        audio: PlaybackTrackFingerprint(
          type: 'audio',
          language: 'jpn',
          codec: 'aac',
        ),
      ),
    );
    await preferences.updatePlaybackSelection(
      'server-1',
      'user-1',
      PlaybackSelectionScope.series,
      const PlaybackSelectionPreference(
        primarySubtitle: PlaybackTrackFingerprint(
          type: 'subtitle',
          language: 'zho',
          codec: 'srt',
        ),
      ),
      scopeId: 'series-1',
    );
    await preferences.updatePlaybackSelection(
      'server-1',
      'user-1',
      PlaybackSelectionScope.item,
      const PlaybackSelectionPreference(subtitlesDisabled: true),
      scopeId: 'episode-1',
    );

    final resolved = preferences.playbackSelection(
      'server-1',
      'user-1',
      'episode-1',
      seriesId: 'series-1',
    );

    expect(resolved.source?.height, 1080);
    expect(resolved.audio?.language, 'jpn');
    expect(resolved.primarySubtitle, isNull);
    expect(resolved.subtitlesDisabled, isTrue);

    final nextEpisode = preferences.playbackSelection(
      'server-1',
      'user-1',
      'episode-2',
      seriesId: 'series-1',
    );
    expect(nextEpisode.primarySubtitle?.language, 'zho');
  });

  test(
    'selection preferences are isolated by server account and restore',
    () async {
      final preferences = AppPreferences();
      await preferences.updatePlaybackSelection(
        'server-1',
        'user-1',
        PlaybackSelectionScope.account,
        const PlaybackSelectionPreference(
          audio: PlaybackTrackFingerprint(
            type: 'audio',
            label: 'Japanese',
            language: 'jpn',
          ),
        ),
      );

      expect(
        preferences.playbackSelection('server-1', 'user-2', 'episode-1').audio,
        isNull,
      );

      final restored = AppPreferences();
      await restored.restore();
      final selection = restored.playbackSelection(
        'server-1',
        'user-1',
        'episode-1',
      );
      expect(selection.audio?.label, 'japanese');

      final backup = preferences.toBackupJson();
      final fromBackup = AppPreferences();
      await fromBackup.restoreBackupJson(backup);
      expect(
        fromBackup
            .playbackSelection('server-1', 'user-1', 'episode-1')
            .audio
            ?.language,
        'ja',
      );
    },
  );

  test(
    'secondary subtitle preferences keep account isolation and scope priority',
    () async {
      final preferences = AppPreferences();
      await preferences.updatePlaybackSelection(
        'server-1',
        'user-1',
        PlaybackSelectionScope.account,
        const PlaybackSelectionPreference(
          secondarySubtitle: PlaybackTrackFingerprint(
            type: 'subtitle',
            language: 'eng',
            codec: 'srt',
          ),
        ),
      );
      await preferences.updatePlaybackSelection(
        'server-1',
        'user-1',
        PlaybackSelectionScope.series,
        const PlaybackSelectionPreference(
          secondarySubtitle: PlaybackTrackFingerprint(
            type: 'subtitle',
            language: 'zho',
            codec: 'ass',
            isExternal: true,
          ),
        ),
        scopeId: 'series-1',
      );
      await preferences.updatePlaybackSelection(
        'server-1',
        'user-1',
        PlaybackSelectionScope.item,
        const PlaybackSelectionPreference(secondarySubtitleDisabled: true),
        scopeId: 'episode-1',
      );

      final disabled = preferences.playbackSelection(
        'server-1',
        'user-1',
        'episode-1',
        seriesId: 'series-1',
      );
      expect(disabled.secondarySubtitle, isNull);
      expect(disabled.secondarySubtitleDisabled, isTrue);

      final nextEpisode = preferences.playbackSelection(
        'server-1',
        'user-1',
        'episode-2',
        seriesId: 'series-1',
      );
      expect(nextEpisode.secondarySubtitle?.language, 'zho');
      expect(nextEpisode.secondarySubtitle?.codec, 'ass');
      expect(nextEpisode.secondarySubtitle?.isExternal, isTrue);
      expect(
        preferences
            .playbackSelection('server-1', 'user-2', 'episode-2')
            .secondarySubtitle,
        isNull,
      );

      final restored = AppPreferences();
      await restored.restore();
      final restoredSelection = restored.playbackSelection(
        'server-1',
        'user-1',
        'episode-2',
        seriesId: 'series-1',
      );
      expect(restoredSelection.secondarySubtitle?.language, 'zh');
      expect(restoredSelection.secondarySubtitle?.codec, 'ass');
      expect(restoredSelection.secondarySubtitle?.isExternal, isTrue);
    },
  );

  test(
    'selection preference backup rejects unstable identifiers and tracks',
    () async {
      final preferences = AppPreferences();
      final backup = Map<String, dynamic>.from(preferences.toBackupJson())
        ..['playbackSelectionPreferences'] = [
          {
            'serverId': 'server-1',
            'userId': 'user-1',
            'scope': 'series',
            'scopeId': 'series-1',
            'selection': {
              'audio': {'type': 'subtitle', 'language': 'zho'},
            },
          },
        ];

      await expectLater(
        preferences.restoreBackupJson(backup),
        throwsA(isA<FormatException>()),
      );
    },
  );

  test(
    'explicit server defaults and subtitle off override broader scopes',
    () async {
      final preferences = AppPreferences();
      await preferences.updatePlaybackSelection(
        'server-1',
        'user-1',
        PlaybackSelectionScope.account,
        const PlaybackSelectionPreference(
          source: PlaybackSourceFingerprint(height: 1080),
          audio: PlaybackTrackFingerprint(type: 'audio', language: 'jpn'),
          primarySubtitle: PlaybackTrackFingerprint(
            type: 'subtitle',
            language: 'zho',
          ),
        ),
      );
      await preferences.updatePlaybackSelection(
        'server-1',
        'user-1',
        PlaybackSelectionScope.item,
        const PlaybackSelectionPreference(
          sourceDefault: true,
          audioDefault: true,
          subtitlesDisabled: true,
        ),
        scopeId: 'episode-1',
      );

      final selection = preferences.playbackSelection(
        'server-1',
        'user-1',
        'episode-1',
      );
      expect(selection.source, isNull);
      expect(selection.sourceDefault, isTrue);
      expect(selection.audio, isNull);
      expect(selection.audioDefault, isTrue);
      expect(selection.primarySubtitle, isNull);
      expect(selection.subtitlesDisabled, isTrue);

      final restored = AppPreferences();
      await restored.restore();
      final restoredSelection = restored.playbackSelection(
        'server-1',
        'user-1',
        'episode-1',
      );
      expect(restoredSelection.sourceDefault, isTrue);
      expect(restoredSelection.audioDefault, isTrue);
      expect(restoredSelection.subtitlesDisabled, isTrue);
    },
  );

  test('track fingerprints match language aliases across changed indexes', () {
    const saved = PlaybackTrackFingerprint(
      type: 'audio',
      label: 'Japanese 5.1',
      language: 'jpn',
      codec: 'aac',
      channelLayout: '5.1',
      isExternal: false,
    );
    const nextEpisode = PlaybackTrackFingerprint(
      type: 'audio',
      label: 'Japanese',
      language: 'ja-JP',
      codec: 'opus',
      channelLayout: '5.1',
      isExternal: false,
    );
    const wrongLanguage = PlaybackTrackFingerprint(
      type: 'audio',
      language: 'eng',
      codec: 'aac',
      isExternal: false,
    );

    expect(saved.matchScore(nextEpisode), greaterThan(0));
    expect(saved.matchScore(wrongLanguage), -1);
  });

  test(
    'concurrent selection writes preserve every slot after restore',
    () async {
      final preferences = AppPreferences();
      await Future.wait([
        preferences.updatePlaybackSelection(
          'server-1',
          'user-1',
          PlaybackSelectionScope.series,
          const PlaybackSelectionPreference(
            audio: PlaybackTrackFingerprint(type: 'audio', language: 'jpn'),
          ),
          scopeId: 'series-1',
        ),
        preferences.updatePlaybackSelection(
          'server-1',
          'user-1',
          PlaybackSelectionScope.series,
          const PlaybackSelectionPreference(
            primarySubtitle: PlaybackTrackFingerprint(
              type: 'subtitle',
              language: 'zho',
            ),
          ),
          scopeId: 'series-1',
        ),
      ]);

      final restored = AppPreferences();
      await restored.restore();
      final selection = restored.playbackSelection(
        'server-1',
        'user-1',
        'episode-2',
        seriesId: 'series-1',
      );
      expect(selection.audio?.language, 'ja');
      expect(selection.primarySubtitle?.language, 'zh');
    },
  );
}
