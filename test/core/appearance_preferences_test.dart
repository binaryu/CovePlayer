import 'package:fluent_ui/fluent_ui.dart' as fluent;
import 'package:cove_player/app/cove_design_system.dart';
import 'package:cove_player/app/cove_navigation.dart';
import 'package:cove_player/app/cove_localizations.dart';
import 'package:cove_player/app/cove_modal.dart';
import 'package:cove_player/app/cove_settings.dart';
import 'package:cove_player/app/device_layout.dart';
import 'package:cove_player/app/theme.dart';
import 'package:cove_player/core/storage/app_preferences.dart';
import 'package:cove_player/core/storage/session_store.dart';
import 'package:cove_player/features/home/appearance_settings_page.dart';
import 'package:cove_player/features/home/display_preferences_page.dart';
import 'package:cove_player/features/home/home_page.dart';
import 'package:cove_player/features/player/player_setting_models.dart';
import 'package:cove_player/features/servers/server_authenticator.dart';
import 'package:cove_player/features/servers/session_controller.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Map<String, String> storageData;

  setUp(() {
    storageData = <String, String>{};
    FlutterSecureStorage.setMockInitialValues(storageData);
  });

  test('accent colors persist through backup and restore', () async {
    const accent = Color(0xFFC65D43);
    final preferences = AppPreferences();

    expect(preferences.accentColor, isNull);
    expect(
      preferences.accentColors.map((color) => color.toARGB32()),
      AppPreferences.defaultAccentColors,
    );
    expect(AppPreferences.defaultAccentColors.first, 0xFFF44336);
    expect(preferences.navigationMode, AppNavigationMode.automatic);
    expect(
      preferences.bottomNavigationStyle,
      AppBottomNavigationStyle.floating,
    );

    await preferences.addAccentColor(accent);
    await preferences.setNavigationMode(AppNavigationMode.sideRail);
    await preferences.setBottomNavigationStyle(
      AppBottomNavigationStyle.standard,
    );
    await preferences.setMotionPreference(AppMotionPreference.reduced);
    await preferences.setPageTransition(AppPageTransition.circularReveal);
    final backup = preferences.toBackupJson();

    expect(backup, containsPair('accentColor', accent.toARGB32()));
    expect(backup['accentColors'], contains(accent.toARGB32()));
    expect(backup.containsKey('accentTheme'), isFalse);
    expect(backup, containsPair('navigationMode', 'sideRail'));
    expect(backup, containsPair('bottomNavigationStyle', 'standard'));
    expect(backup, containsPair('motionPreference', 'reduced'));
    expect(backup, containsPair('pageTransition', 'circularReveal'));
    expect(storageData['page_transition'], 'circularReveal');

    final restored = AppPreferences();
    await restored.restoreBackupJson(backup);
    expect(restored.accentColor, accent);
    expect(restored.accentColors, contains(accent));
    expect(restored.navigationMode, AppNavigationMode.sideRail);
    expect(restored.bottomNavigationStyle, AppBottomNavigationStyle.standard);
    expect(restored.motionPreference, AppMotionPreference.reduced);
    expect(restored.pageTransition, AppPageTransition.circularReveal);
  });

  test(
    'Material dynamic color persists and can be disabled explicitly',
    () async {
      final preferences = AppPreferences();

      expect(preferences.materialDynamicColorEnabled, isTrue);
      await preferences.setMaterialDynamicColorEnabled(false);

      expect(preferences.materialDynamicColorEnabled, isFalse);
      expect(storageData['material_dynamic_color_enabled'], 'false');
      expect(
        preferences.toBackupJson(),
        containsPair('materialDynamicColorEnabled', isFalse),
      );

      final restored = AppPreferences();
      await restored.restoreBackupJson(preferences.toBackupJson());
      expect(restored.materialDynamicColorEnabled, isFalse);
    },
  );

  test('update check preference persists locally and through backup', () async {
    final preferences = AppPreferences();

    expect(preferences.checkForUpdatesOnStartup, isFalse);
    await preferences.setCheckForUpdatesOnStartup(true);

    expect(storageData['check_for_updates_on_startup'], 'true');
    expect(preferences.checkForUpdatesOnStartup, isTrue);

    final restored = AppPreferences();
    await restored.restoreBackupJson(preferences.toBackupJson());
    expect(restored.checkForUpdatesOnStartup, isTrue);
  });

  test(
    'bottom Dock auto-hide persists locally, on startup, and in backup',
    () async {
      final preferences = AppPreferences();

      expect(preferences.autoHideBottomNavigation, isTrue);
      await preferences.setAutoHideBottomNavigation(false);

      expect(storageData['auto_hide_bottom_navigation'], 'false');
      expect(
        preferences.toBackupJson(),
        containsPair('autoHideBottomNavigation', isFalse),
      );

      final restored = AppPreferences();
      await restored.restoreBackupJson(preferences.toBackupJson());
      expect(restored.autoHideBottomNavigation, isFalse);

      final startupRestored = AppPreferences();
      await startupRestored.restore();
      expect(startupRestored.autoHideBottomNavigation, isFalse);
    },
  );

  test(
    'home carousel visibility persists locally, on startup, and in backup',
    () async {
      final preferences = AppPreferences();

      expect(preferences.showFeaturedCarousel, isTrue);
      await preferences.setShowFeaturedCarousel(false);

      expect(storageData['show_featured_carousel'], 'false');
      expect(
        preferences.toBackupJson(),
        containsPair('showFeaturedCarousel', isFalse),
      );

      final restored = AppPreferences();
      await restored.restoreBackupJson(preferences.toBackupJson());
      expect(restored.showFeaturedCarousel, isFalse);

      final startupRestored = AppPreferences();
      await startupRestored.restore();
      expect(startupRestored.showFeaturedCarousel, isFalse);

      final legacyBackup = Map<String, dynamic>.from(preferences.toBackupJson())
        ..remove('showFeaturedCarousel');
      final legacyRestored = AppPreferences();
      await legacyRestored.restoreBackupJson(legacyBackup);
      expect(legacyRestored.showFeaturedCarousel, isTrue);
    },
  );

  test(
    'last server home startup preference persists locally, on startup, and in backup',
    () async {
      final preferences = AppPreferences();

      expect(preferences.autoOpenLastLibraryOnStartup, isFalse);
      await preferences.setAutoOpenLastLibraryOnStartup(true);

      expect(storageData['auto_open_last_library_on_startup'], 'true');
      expect(
        preferences.toBackupJson(),
        containsPair('autoOpenLastLibraryOnStartup', isTrue),
      );

      final restored = AppPreferences();
      await restored.restoreBackupJson(preferences.toBackupJson());
      expect(restored.autoOpenLastLibraryOnStartup, isTrue);

      final startupRestored = AppPreferences();
      await startupRestored.restore();
      expect(startupRestored.autoOpenLastLibraryOnStartup, isTrue);

      final legacyBackup = Map<String, dynamic>.from(preferences.toBackupJson())
        ..remove('autoOpenLastLibraryOnStartup');
      final legacyRestored = AppPreferences();
      await legacyRestored.restoreBackupJson(legacyBackup);
      expect(legacyRestored.autoOpenLastLibraryOnStartup, isFalse);
    },
  );

  test(
    'interface locale persists and validates through backup restore',
    () async {
      final preferences = AppPreferences();

      await preferences.setAppLocalePreference(AppLocalePreference.english);
      expect(preferences.appLocale, const Locale('en'));
      expect(storageData['app_locale'], 'english');

      final backup = preferences.toBackupJson();
      expect(backup, containsPair('appLocale', 'english'));

      final restored = AppPreferences();
      await restored.restoreBackupJson(backup);
      expect(restored.appLocalePreference, AppLocalePreference.english);
      expect(restored.appLocale, const Locale('en'));

      final invalidLocaleBackup = Map<String, dynamic>.from(
        restored.toBackupJson(),
      )..['appLocale'] = 'unsupported';
      await expectLater(
        restored.restoreBackupJson(invalidLocaleBackup),
        throwsA(isA<FormatException>()),
      );
      expect(restored.appLocalePreference, AppLocalePreference.english);
    },
  );

  test(
    'offline download policy and reserved storage persist through backup',
    () async {
      final preferences = AppPreferences();

      await preferences.setOfflineDownloadNetworkPolicy(
        OfflineDownloadNetworkPolicy.anyNetwork,
      );
      await preferences.setOfflineDownloadStorageReserve(
        OfflineDownloadStorageReserve.gb1,
      );

      expect(storageData['offline_download_network_policy'], 'anyNetwork');
      expect(storageData['offline_download_storage_reserve'], 'gb1');
      final backup = preferences.toBackupJson();
      expect(backup['offlineDownloadNetworkPolicy'], 'anyNetwork');
      expect(backup['offlineDownloadStorageReserve'], 'gb1');

      final restored = AppPreferences();
      await restored.restoreBackupJson(backup);
      expect(
        restored.offlineDownloadNetworkPolicy,
        OfflineDownloadNetworkPolicy.anyNetwork,
      );
      expect(
        restored.offlineDownloadStorageReserve,
        OfflineDownloadStorageReserve.gb1,
      );
    },
  );

  test(
    'preferred playback version persists through backup and startup restore',
    () async {
      final preferences = AppPreferences();
      await preferences.setPlaybackVersionPreference(
        PlaybackVersionPreference.highestQuality,
      );

      expect(storageData['playback_version_preference'], 'highestQuality');
      expect(
        preferences.toBackupJson()['playbackVersionPreference'],
        'highestQuality',
      );

      final restored = AppPreferences();
      await restored.restoreBackupJson(preferences.toBackupJson());
      expect(
        restored.playbackVersionPreference,
        PlaybackVersionPreference.highestQuality,
      );

      final startupRestored = AppPreferences();
      await startupRestored.restore();
      expect(
        startupRestored.playbackVersionPreference,
        PlaybackVersionPreference.highestQuality,
      );
    },
  );

  test(
    'danmaku row limit persists through backup and startup restore',
    () async {
      final preferences = AppPreferences();
      await preferences.setDanmakuMaxRows(6);

      expect(storageData['danmaku_max_rows'], '6');
      expect(preferences.toBackupJson()['danmakuMaxRows'], 6);

      final restored = AppPreferences();
      await restored.restoreBackupJson(preferences.toBackupJson());
      expect(restored.danmakuMaxRows, 6);

      final startupRestored = AppPreferences();
      await startupRestored.restore();
      expect(startupRestored.danmakuMaxRows, 6);
    },
  );

  test(
    'MPV subtitle delay persists through backup and startup restore',
    () async {
      final preferences = AppPreferences();
      expect(preferences.subtitleDelayMilliseconds, 0);

      await preferences.setSubtitleDelayMilliseconds(2500);

      expect(storageData['subtitle_delay_milliseconds'], '2500');
      expect(preferences.toBackupJson()['subtitleDelayMilliseconds'], 2500);

      final restored = AppPreferences();
      await restored.restoreBackupJson(preferences.toBackupJson());
      expect(restored.subtitleDelayMilliseconds, 2500);

      final startupRestored = AppPreferences();
      await startupRestored.restore();
      expect(startupRestored.subtitleDelayMilliseconds, 2500);

      await preferences.setSubtitleDelayMilliseconds(750);
      expect(preferences.subtitleDelayMilliseconds, 750);
    },
  );

  test(
    'subtitle presentation preferences persist through backup and startup restore',
    () async {
      final preferences = AppPreferences();

      await preferences.setSubtitleScale(1.4);
      await preferences.setSubtitleBottomPadding(.21);
      await preferences.setSubtitleColor(0xFFFFFF00);
      await preferences.setSubtitleOpacity(.65);
      await preferences.setSubtitleOutlineSize(4.5);
      await preferences.setSubtitleShadowOffset(2.25);

      expect(storageData['subtitle_color'], '4294967040');
      expect(preferences.toBackupJson()['subtitleColor'], 0xFFFFFF00);
      expect(preferences.toBackupJson()['subtitleOpacity'], .65);
      expect(preferences.toBackupJson()['subtitleOutlineSize'], 4.5);
      expect(preferences.toBackupJson()['subtitleShadowOffset'], 2.25);

      final restored = AppPreferences();
      await restored.restoreBackupJson(preferences.toBackupJson());
      expect(restored.subtitleScale, 1.4);
      expect(restored.subtitleBottomPadding, .21);
      expect(restored.subtitleColor, 0xFFFFFF00);
      expect(restored.subtitleOpacity, .65);
      expect(restored.subtitleOutlineSize, 4.5);
      expect(restored.subtitleShadowOffset, 2.25);

      final startupRestored = AppPreferences();
      await startupRestored.restore();
      expect(startupRestored.subtitleColor, 0xFFFFFF00);
      expect(startupRestored.subtitleOpacity, .65);
      expect(startupRestored.subtitleOutlineSize, 4.5);
      expect(startupRestored.subtitleShadowOffset, 2.25);
    },
  );

  test(
    'Cupertino appearance preferences persist and round-trip through backup',
    () async {
      final preferences = AppPreferences();

      expect(preferences.paletteStyle, AppPaletteStyle.tonalSpot);
      expect(preferences.colorSpec, AppColorSpec.spec2021);
      expect(preferences.cupertinoGlassStyle, CupertinoGlassStyle.liquid);

      await preferences.setPaletteStyle(AppPaletteStyle.expressive);
      await preferences.setColorSpec(AppColorSpec.spec2025);
      await preferences.setCupertinoGlassStyle(CupertinoGlassStyle.frosted);

      expect(storageData['miuix_palette_style'], 'expressive');
      expect(storageData['color_spec'], 'spec2025');
      expect(storageData['cupertino_glass_style'], 'frosted');

      final backup = preferences.toBackupJson();
      expect(backup['miuixPaletteStyle'], 'expressive');
      expect(backup['colorSpec'], 'spec2025');
      expect(backup['cupertinoGlassStyle'], 'frosted');

      final restored = AppPreferences();
      await restored.restoreBackupJson(backup);
      expect(restored.paletteStyle, AppPaletteStyle.expressive);
      expect(restored.colorSpec, AppColorSpec.spec2025);
      expect(restored.cupertinoGlassStyle, CupertinoGlassStyle.frosted);

      final startupRestored = AppPreferences();
      await startupRestored.restore();
      expect(startupRestored.paletteStyle, AppPaletteStyle.expressive);
      expect(startupRestored.colorSpec, AppColorSpec.spec2025);
      expect(startupRestored.cupertinoGlassStyle, CupertinoGlassStyle.frosted);
    },
  );

  test('invalid appearance backup values do not partially restore', () async {
    final preferences = AppPreferences();
    await preferences.setPaletteStyle(AppPaletteStyle.vibrant);
    await preferences.setColorSpec(AppColorSpec.spec2025);
    await preferences.setCupertinoGlassStyle(CupertinoGlassStyle.frosted);

    final invalidAppearanceBackup =
        Map<String, dynamic>.from(preferences.toBackupJson())
          ..['cupertinoGlassStyle'] = 'liquid'
          ..['miuixPaletteStyle'] = 'unsupported'
          ..['colorSpec'] = 'future';
    await expectLater(
      preferences.restoreBackupJson(invalidAppearanceBackup),
      throwsA(isA<FormatException>()),
    );

    expect(preferences.paletteStyle, AppPaletteStyle.vibrant);
    expect(preferences.colorSpec, AppColorSpec.spec2025);
    expect(preferences.cupertinoGlassStyle, CupertinoGlassStyle.frosted);
    expect(storageData['miuix_palette_style'], 'vibrant');
    expect(storageData['color_spec'], 'spec2025');
    expect(storageData['cupertino_glass_style'], 'frosted');
  });

  test(
    'interface locale follows supported system languages and falls back',
    () {
      expect(
        CoveLocalizations.resolve(const Locale('en', 'GB')),
        const Locale('en'),
      );
      expect(
        CoveLocalizations.resolve(const Locale('ja', 'JP')),
        const Locale('zh'),
      );
    },
  );

  test('startup restore does not overwrite a newer accent selection', () async {
    storageData['accent_color'] = '4278190335';
    final preferences = AppPreferences();
    final restoring = preferences.restore();

    await preferences.setAccentColor(const Color(0xFFC65D43));
    await restoring;

    expect(preferences.accentColor, const Color(0xFFC65D43));
  });

  test('backup restore runs after an in-flight startup restore', () async {
    storageData['theme_mode'] = 'light';
    final preferences = AppPreferences();

    final startupRestore = preferences.restore();
    final backup = Map<String, dynamic>.from(preferences.toBackupJson())
      ..['themeMode'] = 'dark';
    final backupRestore = preferences.restoreBackupJson(backup);
    await Future.wait([startupRestore, backupRestore]);

    expect(preferences.themeMode, ThemeMode.dark);
    expect(storageData['theme_mode'], 'dark');
  });

  test('invalid accent palettes do not cause partial backup restore', () async {
    const accent = Color(0xFF0F766E);
    final preferences = AppPreferences();
    await preferences.addAccentColor(accent);
    await preferences.setNavigationMode(AppNavigationMode.bottomBar);
    await preferences.setBottomNavigationStyle(
      AppBottomNavigationStyle.standard,
    );

    final invalidAccentBackup =
        Map<String, dynamic>.from(preferences.toBackupJson())
          ..['accentColor'] = const Color(0xFFC65D43).toARGB32()
          ..['accentColors'] = const [0xFFC65D43, 0xFFC65D43]
          ..['navigationMode'] = 'sideRail';
    await expectLater(
      preferences.restoreBackupJson(invalidAccentBackup),
      throwsA(isA<FormatException>()),
    );

    expect(preferences.accentColor, accent);
    expect(preferences.navigationMode, AppNavigationMode.bottomBar);
    expect(
      preferences.bottomNavigationStyle,
      AppBottomNavigationStyle.standard,
    );
    expect(storageData['accent_color'], accent.toARGB32().toString());
    expect(storageData['navigation_mode'], 'bottomBar');
  });

  test(
    'custom accent overrides dynamic scheme while null uses dynamic colors',
    () {
      const accent = Color(0xFFC65D43);
      final dynamicScheme = ColorScheme.fromSeed(
        seedColor: const Color(0xFFB3261E),
        brightness: Brightness.light,
      );
      final dynamicTheme = AppTheme.light(
        AppVisualStyle.material3,
        dynamicScheme,
        null,
      );
      final customTheme = AppTheme.light(
        AppVisualStyle.material3,
        dynamicScheme,
        accent,
      );
      final customScheme = ColorScheme.fromSeed(
        seedColor: accent,
        brightness: Brightness.light,
        surface: const Color(0xFFF7F8FC),
      );

      expect(dynamicTheme.colorScheme.primary, dynamicScheme.primary);
      expect(customTheme.colorScheme.primary, customScheme.primary);
      expect(customTheme.colorScheme.primary, isNot(dynamicScheme.primary));
    },
  );

  test('obsolete visual style keys are rejected', () async {
    for (final style in ['miuix', 'material3']) {
      final preferences = AppPreferences();
      await expectLater(
        preferences.restoreBackupJson({
          ...preferences.toBackupJson(),
          'visualStyle': style,
        }),
        throwsFormatException,
      );
      expect(preferences.visualStyle, AppVisualStyle.cupertino);
      expect(preferences.toBackupJson(), isNot(contains('visualStyle')));
    }
  });

  testWidgets('display choices use anchored menus and update immediately', (
    tester,
  ) async {
    final preferences = AppPreferences();
    tester.view.physicalSize = const Size(600, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: DisplayPreferencesPage(preferences: preferences),
      ),
    );

    Future<void> choose(String row, String option) async {
      await tester.tap(find.text(row));
      await tester.pumpAndSettle();
      expect(find.byType(Dialog), findsNothing);
      expect(find.byType(MenuItemButton), findsWidgets);
      await tester.tap(
        find.descendant(
          of: find.byType(MenuItemButton),
          matching: find.text(option),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(MenuItemButton), findsNothing);
    }

    await choose('字体大小', '特大');
    await choose('海报大小', '大');
    await choose('列表密度', '紧凑');
    await choose('导航布局', '侧栏');
    await choose('底栏样式', '标准');
    await tester.tap(find.text('自动隐藏底栏'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('首页轮播图'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('启动时自动打开上次的服务器首页'));
    await tester.pumpAndSettle();
    await choose('动效强度', '减弱');

    expect(preferences.fontScale, AppFontScale.extraLarge);
    expect(preferences.posterSize, PosterSize.large);
    expect(preferences.listDensity, ListDensity.compact);
    expect(preferences.navigationMode, AppNavigationMode.sideRail);
    expect(
      preferences.bottomNavigationStyle,
      AppBottomNavigationStyle.standard,
    );
    expect(preferences.autoHideBottomNavigation, isFalse);
    expect(preferences.autoOpenLastLibraryOnStartup, isTrue);
    expect(preferences.showFeaturedCarousel, isFalse);
    expect(preferences.motionPreference, AppMotionPreference.reduced);
    expect(find.byType(CoveSettingsChoiceTile<AppFontScale>), findsOneWidget);
  });

  testWidgets(
    'page transition picker uses an adaptive sheet and persists the selection',
    (tester) async {
      final preferences = AppPreferences();
      tester.view.physicalSize = const Size(600, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: DisplayPreferencesPage(preferences: preferences),
        ),
      );

      await tester.tap(find.text('页面切换'));
      await tester.pumpAndSettle();

      expect(find.byType(CoveModalHeader), findsOneWidget);
      expect(find.byType(Dialog), findsNothing);
      expect(find.text('Cupertino'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('圆形揭示'),
        160,
        scrollable: find.byType(Scrollable).last,
      );
      expect(find.text('圆形揭示'), findsOneWidget);

      await tester.tap(find.text('圆形揭示'));
      await tester.pumpAndSettle();

      expect(preferences.pageTransition, AppPageTransition.circularReveal);
      expect(storageData['page_transition'], 'circularReveal');
    },
  );

  testWidgets('appearance color swatches select without named presets', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final preferences = AppPreferences();
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: AppearanceSettingsPage(preferences: preferences),
      ),
    );

    final redSwatch = find.byTooltip('使用 #F44336，长按可移除');
    await tester.scrollUntilVisible(
      redSwatch,
      240,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.tap(redSwatch);
    await tester.pumpAndSettle();

    expect(preferences.accentColor, const Color(0xFFF44336));
    expect(find.text('Cove 蓝'), findsNothing);
    expect(find.text('湖蓝绿'), findsNothing);
  });

  testWidgets('mobile appearance has no legacy theme selector', (
    tester,
  ) async {
    final preferences = AppPreferences();
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: AppearanceSettingsPage(preferences: preferences),
      ),
    );
    expect(find.text('界面风格'), findsNothing);
    expect(find.text('MIUIX'), findsNothing);
    expect(find.text('Material 3'), findsNothing);
    expect(preferences.visualStyle, AppVisualStyle.cupertino);
  });

  testWidgets('Windows settings keeps search and horizontal categories fixed', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    final preferences = AppPreferences();
    final session = SessionController(SessionStore(), ServerAuthenticator());
    addTearDown(session.dispose);
    tester.view
      ..physicalSize = const Size(1200, 800)
      ..devicePixelRatio = 1;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: const [
          CoveLocalizations.delegate,
          fluent.FluentLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        home: HomePage(sessionController: session, preferences: preferences),
      ),
    );
    await tester.pump();

    await tester.tap(find.byIcon(Icons.settings_outlined).first);
    await tester.pump(const Duration(milliseconds: 150));

    expect(find.byType(fluent.NavigationView), findsOneWidget);
    expect(
      find.byKey(const ValueKey('windows-settings-search')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('windows-settings-category-strip')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('windows-settings-category-appearance')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('windows-settings-category-player')),
      findsOneWidget,
    );
    expect(find.byType(fluent.HoverButton), findsWidgets);
    expect(find.byType(fluent.Card), findsWidgets);
    expect(find.byType(fluent.DropDownButton), findsNothing);
    expect(find.byType(NavigationRail), findsNothing);
    expect(find.text('ExoPlayer'), findsNothing);
    expect(find.text('移动网络最大码率'), findsNothing);
    expect(find.text('下载网络'), findsNothing);
    expect(find.text('下载保留空间'), findsNothing);
    expect(find.text('离线下载'), findsNothing);
    expect(find.text('导航布局'), findsNothing);
    expect(find.text('底栏样式'), findsNothing);
    expect(find.text('默认方向'), findsNothing);
    expect(find.text('亮度手势'), findsNothing);
    expect(find.text('Windows 界面风格'), findsNothing);

    final aboutCategory = find.byKey(
      const ValueKey('windows-settings-category-about'),
    );
    await tester.drag(
      find.byKey(const ValueKey('windows-settings-content')),
      const Offset(0, -10000),
    );
    await tester.pumpAndSettle();
    expect(tester.widget<fluent.ToggleButton>(aboutCategory).checked, isTrue);

    final appearanceCategory = find.byKey(
      const ValueKey('windows-settings-category-appearance'),
    );
    await tester.tap(appearanceCategory);
    await tester.pumpAndSettle();
    expect(
      tester.widget<fluent.ToggleButton>(appearanceCategory).checked,
      isTrue,
    );

    await tester.tap(aboutCategory);
    await tester.pumpAndSettle();
    expect(tester.widget<fluent.ToggleButton>(aboutCategory).checked, isTrue);
    final diagnosticsIcon = find.descendant(
      of: find.byKey(const ValueKey('windows-settings-content')),
      matching: find.byIcon(Icons.bug_report_outlined),
    );
    expect(diagnosticsIcon, findsOneWidget);
    final aboutRect = tester.getRect(diagnosticsIcon);
    expect(aboutRect.top, greaterThanOrEqualTo(140));
    expect(aboutRect.bottom, lessThanOrEqualTo(800));

    await tester.tap(find.byKey(const ValueKey('windows-settings-search')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.descendant(
        of: find.byType(CoveDialog),
        matching: find.byType(fluent.TextBox),
      ),
      'ExoPlayer',
    );
    await tester.pump();
    expect(
      find.byKey(const ValueKey('settings-search-player-exoplayer')),
      findsNothing,
    );
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('appearance language picker uses the active interface locale', (
    tester,
  ) async {
    final preferences = AppPreferences();
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('en'),
        supportedLocales: CoveLocalizations.supportedLocales,
        localizationsDelegates: const [
          CoveLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        theme: AppTheme.light(),
        home: AppearanceSettingsPage(preferences: preferences),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Interface language'), findsOneWidget);
    expect(find.text('Theme mode'), findsOneWidget);

    await tester.tap(find.text('Interface language'));
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byType(MenuItemButton),
        matching: find.text('English'),
      ),
    );
    await tester.pumpAndSettle();

    expect(preferences.appLocalePreference, AppLocalePreference.english);
  });

  testWidgets(
    'wide root navigation switches immediately after preference change',
    (tester) async {
      final preferences = AppPreferences();
      final session = SessionController(SessionStore(), ServerAuthenticator());
      addTearDown(session.dispose);
      tester.view.physicalSize = const Size(1200, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        MaterialApp(
          home: HomePage(sessionController: session, preferences: preferences),
        ),
      );
      await tester.pump();
      expect(find.byType(NavigationRail), findsOneWidget);

      await preferences.setNavigationMode(AppNavigationMode.bottomBar);
      await tester.pump();

      expect(find.byType(NavigationRail), findsNothing);
      expect(find.byType(CoveFloatingNavigationBar), findsOneWidget);
      expect(find.byType(CoveNavigationBar), findsOneWidget);
      expect(
        tester
            .widget<Scaffold>(find.byType(Scaffold).first)
            .bottomNavigationBar,
        isA<CoveNavigationBar>(),
      );
      expect(
        tester.widget<Scaffold>(find.byType(Scaffold).first).extendBody,
        isTrue,
      );
    },
  );

  testWidgets(
    'compact root settings enter atomic settings without redundant overview text',
    (tester) async {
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

      expect(
        tester.widget<CoveTabStage>(find.byType(CoveTabStage)).selectedIndex,
        2,
      );
      expect(tester.getSize(find.byType(CoveTabStage)).height, greaterThan(0));
      expect(find.text('外观、媒体、播放与数据'), findsNothing);
      expect(find.text('应用主题'), findsOneWidget);
      expect(find.text('数据与隐私'), findsWidgets);

      final dataTile = find.byWidgetPredicate(
        (widget) => widget is CoveSettingsTile && widget.title == '数据与隐私',
      );
      await Scrollable.ensureVisible(
        dataTile.evaluate().single,
        alignment: .25,
      );
      await tester.pumpAndSettle();
      expect(
        tester.getRect(dataTile).bottom,
        lessThanOrEqualTo(
          tester.getRect(find.byType(CoveFloatingNavigationBar)).top,
        ),
      );
      await tester.tap(dataTile);
      await tester.pumpAndSettle();

      final downloadNetwork = find.text('下载网络');
      final storageReserve = find.text('下载保留空间');
      expect(downloadNetwork, findsOneWidget);
      expect(storageReserve, findsOneWidget);
      for (final setting in [downloadNetwork, storageReserve]) {
        final rect = tester.getRect(setting);
        expect(rect.left, greaterThanOrEqualTo(0));
        expect(rect.right, lessThanOrEqualTo(360));
        expect(rect.top, greaterThanOrEqualTo(0));
        expect(rect.bottom, lessThanOrEqualTo(720));
      }
      expect(tester.takeException(), isNull);

      await tester.pageBack();
      await tester.pumpAndSettle();
      final libraryTile = find.byWidgetPredicate(
        (widget) => widget is CoveSettingsTile && widget.title == '图片与缓存',
      );
      await Scrollable.ensureVisible(
        libraryTile.evaluate().single,
        alignment: .25,
      );
      await tester.pumpAndSettle();
      expect(
        tester.getRect(libraryTile).bottom,
        lessThanOrEqualTo(
          tester.getRect(find.byType(CoveFloatingNavigationBar)).top,
        ),
      );
      await tester.tap(libraryTile);
      await tester.pumpAndSettle();

      expect(find.text('图片缓存上限'), findsOneWidget);
      expect(find.text('控制媒体图片的质量与本地占用。'), findsNothing);
      expect(find.text('选项'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'compact root settings keep the final tile above the floating capsule at max scroll',
    (tester) async {
      final preferences = AppPreferences();
      final session = SessionController(SessionStore(), ServerAuthenticator());
      addTearDown(session.dispose);
      tester.view
        ..physicalSize = const Size(390, 844)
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

      final aboutTile = find.byWidgetPredicate(
        (widget) =>
            widget is CoveSettingsTile && widget.title == '关于 CovePlayer',
      );
      final scrollable = Scrollable.of(aboutTile.evaluate().single);
      scrollable.position.jumpTo(scrollable.position.maxScrollExtent);
      await tester.pumpAndSettle();

      final tileBottom = tester.getRect(aboutTile).bottom;
      final capsuleTop = tester
          .getRect(find.byType(CoveFloatingNavigationBar))
          .top;
      expect(tileBottom, lessThanOrEqualTo(capsuleTop - 20));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'settings search indexes atomic entries and opens their destination',
    (tester) async {
      final preferences = AppPreferences();
      final session = SessionController(SessionStore(), ServerAuthenticator());
      addTearDown(session.dispose);
      tester.view
        ..physicalSize = const Size(1200, 800)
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

      await tester.tap(
        find.descendant(
          of: find.byType(NavigationRail),
          matching: find.text('设置'),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('搜索设置'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'buffer');
      await tester.pump();

      expect(
        find.byKey(const ValueKey('settings-search-buffer-preset')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('settings-search-theme-mode')),
        findsNothing,
      );

      await tester.tap(
        find.byKey(const ValueKey('settings-search-buffer-preset')),
      );
      await tester.pumpAndSettle();

      expect(find.byType(Dialog), findsNothing);
      expect(find.text('网络与缓冲'), findsWidgets);
      expect(find.text('缓冲预设'), findsOneWidget);

      await tester.tap(find.byTooltip('搜索设置'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'anime4k');
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('settings-search-anime4k')));
      await tester.pumpAndSettle();

      expect(find.text('MPV'), findsWidgets);
      expect(find.text('Anime4K 画质'), findsOneWidget);

      await tester.tap(find.byTooltip('搜索设置'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '播放内核');
      await tester.pump();
      await tester.tap(
        find.byKey(const ValueKey('settings-search-player-engine')),
      );
      await tester.pumpAndSettle();

      expect(find.text('播放器'), findsWidgets);
      expect(find.text('播放器内核'), findsOneWidget);

      await tester.tap(find.byTooltip('搜索设置'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '默认画面缩放');
      await tester.pump();
      await tester.tap(
        find.byKey(const ValueKey('settings-search-resize-mode')),
      );
      await tester.pumpAndSettle();

      expect(find.text('画面与方向'), findsWidgets);
      expect(find.text('默认画面缩放'), findsOneWidget);

      await tester.tap(find.byTooltip('搜索设置'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '双击快进/快退');
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('settings-search-seek-step')));
      await tester.pumpAndSettle();

      expect(find.text('交互'), findsWidgets);
      expect(find.text('双击快进/快退'), findsOneWidget);
      expect(find.text('拖动定位'), findsOneWidget);
    },
  );

  testWidgets(
    'navigation modes resolve across wide, compact, and directional layouts',
    (tester) async {
      Future<bool> resolve(
        Size size,
        AppNavigationMode mode, {
        NavigationMode navigationMode = NavigationMode.traditional,
      }) async {
        late bool result;
        await tester.pumpWidget(
          MaterialApp(
            home: MediaQuery(
              data: MediaQueryData(size: size, navigationMode: navigationMode),
              child: Builder(
                builder: (context) {
                  result = DeviceLayout.useSidebar(context, mode);
                  return const SizedBox();
                },
              ),
            ),
          ),
        );
        return result;
      }

      expect(
        await resolve(const Size(960, 800), AppNavigationMode.automatic),
        isTrue,
      );
      expect(
        await resolve(const Size(960, 800), AppNavigationMode.bottomBar),
        isFalse,
      );
      expect(
        await resolve(const Size(960, 800), AppNavigationMode.sideRail),
        isTrue,
      );
      expect(
        await resolve(const Size(600, 800), AppNavigationMode.sideRail),
        isFalse,
      );
      expect(
        await resolve(
          const Size(1280, 720),
          AppNavigationMode.bottomBar,
          navigationMode: NavigationMode.directional,
        ),
        isTrue,
      );
    },
  );
}
