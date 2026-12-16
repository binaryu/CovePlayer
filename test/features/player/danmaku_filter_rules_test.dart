import 'package:cove_player/core/storage/app_preferences.dart';
import 'package:cove_player/core/storage/webdav_backup_service.dart';
import 'package:cove_player/features/player/danmaku/danmaku_models.dart';
import 'package:cove_player/features/player/danmaku/danmaku_render_policy.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  test(
    'text and regex rules filter comments while invalid regex is isolated',
    () {
      const comments = [
        DanmakuComment(start: Duration.zero, text: '普通内容'),
        DanmakuComment(start: Duration(seconds: 1), text: '联系方式 123'),
        DanmakuComment(start: Duration(seconds: 2), text: '广告内容'),
      ];
      final filtered = DanmakuRenderPolicy.apply(
        comments,
        timeOffsetMilliseconds: 0,
        mergeDuplicates: false,
        filterRules: const [
          DanmakuFilterRule(pattern: '广告'),
          DanmakuFilterRule(
            type: DanmakuFilterRuleType.regex,
            pattern: r'联系方式\s+\d+',
          ),
          DanmakuFilterRule(type: DanmakuFilterRuleType.regex, pattern: '('),
        ],
      );

      expect(filtered.map((comment) => comment.text), ['普通内容']);
    },
  );

  test(
    'filter rules persist and obsolete backup schemas are rejected',
    () async {
      final preferences = AppPreferences();
      await preferences.setDanmakuFilterRules(const [
        DanmakuFilterRule(pattern: '广告'),
        DanmakuFilterRule(type: DanmakuFilterRuleType.regex, pattern: r'联系\w+'),
      ]);
      await preferences.setDanmakuTimeOffsetMilliseconds(1200);

      final restored = AppPreferences();
      await restored.restoreBackupJson(preferences.toBackupJson());
      expect(restored.danmakuFilterRules, hasLength(2));
      expect(restored.danmakuFilterRules[1].type, DanmakuFilterRuleType.regex);
      expect(restored.danmakuTimeOffsetMilliseconds, 1200);

      final service = WebDavBackupService();
      addTearDown(service.dispose);
      for (final version in [5, 6]) {
        expect(
          () => service.preflightRestore({
            'schemaVersion': version,
            'createdAt': DateTime.utc(2026).toIso8601String(),
            'preferences': preferences.toBackupJson(),
            'includesLoginSessions': false,
          }, preferences: preferences),
          throwsA(isA<WebDavBackupException>()),
        );
      }
    },
  );

  test('offset setter and backup validation keep the bounded range', () async {
    final preferences = AppPreferences();
    await preferences.setDanmakuTimeOffsetMilliseconds(10001);
    expect(preferences.danmakuTimeOffsetMilliseconds, 0);
    await preferences.setDanmakuTimeOffsetMilliseconds(-10000);
    expect(preferences.danmakuTimeOffsetMilliseconds, -10000);

    final invalid = Map<String, dynamic>.from(preferences.toBackupJson())
      ..['danmakuTimeOffsetMilliseconds'] = 10001;
    expect(
      () => preferences.validateBackupJson(invalid),
      throwsFormatException,
    );
  });
}
