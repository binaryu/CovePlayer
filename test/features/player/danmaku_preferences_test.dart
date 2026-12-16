import 'package:cove_player/core/storage/app_preferences.dart';
import 'package:cove_player/features/player/danmaku/danmu_api.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  test('danmaku preferences persist through backup and restore', () async {
    final preferences = AppPreferences();
    expect(preferences.danmakuEnabled, isTrue);
    expect(preferences.danmakuFontSize, 18);
    expect(preferences.danmakuArea, .82);
    expect(preferences.danmakuDuration, 8);

    await preferences.setDanmakuEnabled(false);
    await preferences.setDanmakuFontSize(22);
    await preferences.setDanmakuArea(.25);
    expect(preferences.danmakuArea, .25);
    await preferences.setDanmakuArea(.66);
    await preferences.setDanmakuDuration(10);
    await preferences.setDanmakuShowTop(false);
    await preferences.setDanmakuShowBottom(false);
    await preferences.setDanmakuShowScroll(true);
    await preferences.setDanmuApiEndpoints([
      const DanmuApiEndpoint(
        name: '家庭服务',
        baseUrl: 'https://danmu.example/87654321',
      ),
    ]);

    final backup = preferences.toBackupJson();
    expect(backup['danmakuEnabled'], isFalse);
    expect(backup['danmakuFontSize'], 22);
    expect(backup['danmakuArea'], .66);
    expect(backup['danmakuDuration'], 10);
    expect(backup['danmuApiEndpoints'], [
      {
        'name': '家庭服务',
        'baseUrl': 'https://danmu.example/87654321',
        'enabled': true,
      },
    ]);

    final restored = AppPreferences();
    await restored.restoreBackupJson(backup);
    expect(restored.danmakuEnabled, isFalse);
    expect(restored.danmakuFontSize, 22);
    expect(restored.danmakuArea, .66);
    expect(restored.danmakuDuration, 10);
    expect(restored.danmakuShowTop, isFalse);
    expect(restored.danmakuShowBottom, isFalse);
    expect(restored.danmakuShowScroll, isTrue);
    expect(restored.danmuApiEndpoints, hasLength(1));
    expect(
      restored.danmuApiEndpoints.single.baseUrl,
      'https://danmu.example/87654321',
    );
  });
}
