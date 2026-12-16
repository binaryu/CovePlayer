import 'package:cove_player/core/storage/app_preferences.dart';
import 'package:cove_player/core/storage/session_store.dart';
import 'package:cove_player/features/home/home_page.dart';
import 'package:cove_player/features/servers/server_authenticator.dart';
import 'package:cove_player/features/servers/session_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Map<String, String> storageData;

  setUp(() {
    storageData = <String, String>{};
    FlutterSecureStorage.setMockInitialValues(storageData);
  });

  test('image cache capacity defaults to a finite 512 MB limit', () {
    final preferences = AppPreferences();

    expect(preferences.imageCacheLimit, ImageCacheLimit.mb512);
    expect(preferences.imageCacheLimit.maximumBytes, 512 * 1024 * 1024);
  });

  test('image cache capacity persists and restores', () async {
    final preferences = AppPreferences();

    await preferences.setImageCacheLimit(ImageCacheLimit.mb128);

    expect(storageData['image_cache_limit'], 'mb128');

    final restored = AppPreferences();
    await restored.restore();
    expect(restored.imageCacheLimit, ImageCacheLimit.mb128);
  });

  test('image cache capacity is included in backup and restore', () async {
    final preferences = AppPreferences();
    await preferences.setImageCacheLimit(ImageCacheLimit.gb1);

    final backup = preferences.toBackupJson();
    expect(backup, containsPair('imageCacheLimit', 'gb1'));

    final restored = AppPreferences();
    await restored.restoreBackupJson(backup);
    expect(restored.imageCacheLimit, ImageCacheLimit.gb1);
  });

  test(
    'invalid image cache capacity rejects a backup before mutating state',
    () async {
      final preferences = AppPreferences();
      await preferences.setImageCacheLimit(ImageCacheLimit.mb256);

      final invalidBackup =
          Map<String, dynamic>.from(preferences.toBackupJson())
            ..['themeMode'] = 'dark'
            ..['imageCacheLimit'] = 'unbounded';
      await expectLater(
        preferences.restoreBackupJson(invalidBackup),
        throwsA(isA<FormatException>()),
      );

      expect(preferences.themeMode.name, 'system');
      expect(preferences.imageCacheLimit, ImageCacheLimit.mb256);
      expect(storageData['image_cache_limit'], 'mb256');
    },
  );

  testWidgets('image cache capacity is an anchored, immediate setting', (
    tester,
  ) async {
    final preferences = AppPreferences();
    final session = SessionController(SessionStore(), ServerAuthenticator());
    addTearDown(session.dispose);
    tester.view
      ..physicalSize = const Size(360, 720)
      ..devicePixelRatio = 1;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
    await session.restore();

    await tester.pumpWidget(
      MaterialApp(
        home: HomePage(sessionController: session, preferences: preferences),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('设置'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('图片与缓存'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('图片缓存上限'));
    await tester.pumpAndSettle();
    expect(find.byType(Dialog), findsNothing);
    final oneGigabyte = find.descendant(
      of: find.byType(MenuItemButton),
      matching: find.text('1 GB'),
    );
    expect(oneGigabyte, findsOneWidget);

    await tester.tap(oneGigabyte);
    await tester.pumpAndSettle();

    expect(preferences.imageCacheLimit, ImageCacheLimit.gb1);
    expect(find.byType(MenuItemButton), findsNothing);
  });
}
