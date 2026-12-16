import 'dart:io';

import 'package:cove_player/main_windows_fixture.dart';
import 'package:fluent_ui/fluent_ui.dart' as fluent;
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../fixtures/windows_ui_fixture.dart';

void main() {
  test('Windows fixture uses unroutable hosts and contains no credentials', () {
    expect(windowsUiFixtureServers, isNotEmpty);
    for (final server in windowsUiFixtureServers) {
      expect(server.token, isEmpty);
      expect(server.hostName, endsWith('.fixture.invalid'));
      expect(server.url, isNot(contains('api_key')));
    }
  });

  test('Windows fixture covers the planned state and viewport matrix', () {
    expect(
      windowsUiFixtureStates,
      containsAll(<WindowsUiFixtureState>[
        WindowsUiFixtureState.online,
        WindowsUiFixtureState.offline,
        WindowsUiFixtureState.emptyFavorites,
        WindowsUiFixtureState.imageFailure,
      ]),
    );
    expect(
      windowsUiFixtureViewports.map(
        (viewport) => '${viewport.width}x${viewport.height}',
      ),
      containsAll(<String>['960x600', '1090x617', '1280x720', '1600x900']),
    );
    expect(windowsUiFixtureScaleFactors, containsAll(<double>[1, 1.25, 1.5]));
    expect(windowsUiFixtureMedia.any((item) => item.name.length > 32), isTrue);
  });

  testWidgets('Fluent home keeps the hero and first rail in the first view', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    tester.view.devicePixelRatio = 1;

    try {
      for (final size in const [Size(960, 600), Size(1280, 720)]) {
        tester.view.physicalSize = size;
        await tester.pumpWidget(const WindowsUiFixtureApp());
        await tester.pumpAndSettle();

        expect(find.text('示例电影 · 4K HDR'), findsOneWidget);
        expect(find.text('继续观看'), findsOneWidget);
        expect(find.text('媒体库'), findsOneWidget);
        expect(tester.getTopLeft(find.text('继续观看')).dy, lessThan(size.height));
        expect(tester.getTopLeft(find.text('媒体库')).dy, lessThan(size.height));
        expect(find.byType(fluent.InfoBar), findsNothing);
        expect(tester.takeException(), isNull);
      }
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('Fluent online collection pages avoid full-width status bars', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1280, 720);

    try {
      for (final (page, content) in const [
        ('favorites', '收藏媒体'),
        ('aggregate', '跨服务器继续观看'),
      ]) {
        await tester.pumpWidget(
          WindowsUiFixtureApp(key: ValueKey(page), page: page),
        );
        await tester.pumpAndSettle();

        expect(find.text(content), findsOneWidget);
        expect(find.byType(fluent.InfoBar), findsNothing);
        expect(tester.takeException(), isNull);
      }
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('Fluent navigation separates aggregate and server favorites', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1280, 720);

    try {
      await tester.pumpWidget(const WindowsUiFixtureApp());
      await tester.pumpAndSettle();

      expect(
        tester
            .widget<fluent.NavigationView>(find.byType(fluent.NavigationView))
            .pane!
            .displayMode,
        fluent.PaneDisplayMode.expanded,
      );
      expect(find.text('示例主媒体库 分区'), findsOneWidget);
      expect(find.text('聚合视界'), findsOneWidget);
      final serverFavorites = find.byKey(
        const ValueKey('windows-server-section-favorites'),
      );
      expect(serverFavorites, findsOneWidget);

      await tester.tap(serverFavorites);
      await tester.pumpAndSettle();
      expect(tester.widget<IndexedStack>(find.byType(IndexedStack)).index, 1);
      expect(find.text('示例主媒体库 · 我的收藏'), findsOneWidget);
      expect(find.text('收藏媒体'), findsOneWidget);
      expect(tester.takeException(), isNull);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('Fluent fixture covers a single-server media library', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1280, 720);

    try {
      await tester.pumpWidget(const WindowsUiFixtureApp(page: 'library'));
      await tester.pumpAndSettle();

      expect(find.text('电影媒体库'), findsOneWidget);
      expect(find.textContaining('128 项'), findsOneWidget);
      expect(find.text('刷新媒体库'), findsNothing);
      expect(find.byType(fluent.InfoBar), findsNothing);
      expect(tester.takeException(), isNull);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('Fluent fixture search surfaces accept actual text input', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1280, 720);

    try {
      await tester.pumpWidget(
        const WindowsUiFixtureApp(
          key: ValueKey('fixture-search-page'),
          page: 'search',
        ),
      );
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('fixture-search-field')),
        '海岸',
      );
      await tester.pump();

      expect(find.text('“海岸”的本地示例结果'), findsOneWidget);

      await tester.pumpWidget(
        const WindowsUiFixtureApp(
          key: ValueKey('fixture-settings-search-page'),
          page: 'settingsSearch',
        ),
      );
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('fixture-settings-search-field')),
        '字幕',
      );
      await tester.pump();

      expect(find.text('字幕样式'), findsOneWidget);
      expect(find.text('主题模式'), findsNothing);
      expect(tester.takeException(), isNull);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('Fluent detail fixture exposes a compact command bar', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1280, 720);

    try {
      await tester.pumpWidget(const WindowsUiFixtureApp(page: 'detail'));
      await tester.pumpAndSettle();

      expect(find.byTooltip('收藏'), findsOneWidget);
      expect(find.byTooltip('标记已看'), findsOneWidget);
      expect(find.byTooltip('更多操作'), findsOneWidget);
      expect(find.byType(fluent.SplitButton), findsOneWidget);
      expect(
        find.byKey(const ValueKey('fixture-detail-source-split')),
        findsOneWidget,
      );
      expect(find.text('工作室 · Cove Fixture Studio · 示例主媒体库'), findsOneWidget);
      expect(find.byType(fluent.InfoBar), findsNothing);

      await tester.drag(
        find.byKey(const ValueKey('fixture-detail-scroll')),
        const Offset(0, -1200),
      );
      await tester.pumpAndSettle();
      expect(find.text('剧情简介'), findsOneWidget);
      expect(find.text('艺术图'), findsOneWidget);
      expect(find.text('更多类似'), findsOneWidget);
      expect(tester.takeException(), isNull);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('Fluent settings keeps search and categories above the content', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    tester.view
      ..devicePixelRatio = 1
      ..physicalSize = const Size(960, 600);

    try {
      await tester.pumpWidget(const WindowsUiFixtureApp(page: 'settings'));
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('fixture-settings-fixed-search')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('fixture-settings-category-strip')),
        findsOneWidget,
      );
      expect(find.text('界面语言'), findsOneWidget);
      expect(find.byType(fluent.Card), findsWidgets);

      final aboutCategory = find.byKey(
        const ValueKey('fixture-settings-category-about'),
      );
      await tester.drag(
        find.byKey(const ValueKey('fixture-settings-content')),
        const Offset(0, -3000),
      );
      await tester.pumpAndSettle();
      expect(tester.widget<fluent.ToggleButton>(aboutCategory).checked, isTrue);

      final appearanceCategory = find.byKey(
        const ValueKey('fixture-settings-category-appearance'),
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
      final diagnosticsRect = tester.getRect(find.text('崩溃诊断'));
      expect(diagnosticsRect.top, greaterThanOrEqualTo(140));
      expect(diagnosticsRect.bottom, lessThanOrEqualTo(600));

      await tester.tap(
        find.byKey(const ValueKey('fixture-settings-fixed-search')),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('fixture-settings-search-field')),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('Fluent fixture exposes desktop server management dialogs', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    tester.view
      ..devicePixelRatio = 1
      ..physicalSize = const Size(960, 600);

    try {
      for (final (page, title, commands) in const [
        ('serverEdit', '编辑服务器', ['测试连接', '保存']),
        ('serverRoutes', '服务器线路', ['测试全部', '添加线路']),
        ('serverIcons', '选择服务器图标', ['添加图标源', '确认']),
      ]) {
        await tester.pumpWidget(
          WindowsUiFixtureApp(key: ValueKey(page), page: page),
        );
        await tester.pumpAndSettle();

        expect(find.byType(fluent.ContentDialog), findsOneWidget);
        expect(find.text(title), findsOneWidget);
        for (final command in commands) {
          expect(find.text(command), findsOneWidget);
          expect(tester.getRect(find.text(command)).bottom, lessThan(600));
        }
        expect(tester.takeException(), isNull);
      }
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  test('Windows shell fixture scripts validate their startup entry', () {
    final fixture = File('lib/main_windows_fixture.dart').readAsStringSync();
    final capture = File('tool/capture_windows_fixture.ps1').readAsStringSync();
    final interactions = File(
      'tool/verify_windows_fixture_interactions.ps1',
    ).readAsStringSync();
    final matrix = File('tool/verify_windows_ui_matrix.ps1').readAsStringSync();
    expect(fixture, contains('COVE_WINDOWS_FIXTURE_PROBE_PATH'));
    expect(fixture, contains('COVE_WINDOWS_FIXTURE_CAPTURE_REQUEST_PATH'));
    expect(fixture, contains('RenderRepaintBoundary'));
    for (final command in const [
      '编辑服务器',
      '更换图标',
      '服务器配置',
      '媒体库信息',
      '管理服务器线路',
      '重新登录',
      '复制服务器地址',
      '修改备注',
      '设为私密',
      '修改密码',
      '上移',
      '下移',
      '删除服务器',
    ]) {
      expect(fixture, contains("label: '$command'"));
    }
    expect(fixture, contains('CoveInterfaceStyle.fluent'));
    expect(fixture, isNot(contains('COVE_FIXTURE_STYLE')));
    expect(fixture, isNot(contains('WindowsUiStyle')));
    expect(fixture, contains('CovePlayer Windows UI Fixture'));
    expect(capture, contains('ExecutablePath'));
    expect(capture, contains('COVE_WINDOWS_FIXTURE_PROBE_PATH'));
    expect(capture, isNot(contains('COVE_FIXTURE_STYLE')));
    expect(capture, isNot(contains('ValidateSet("fluent", "immersive")')));
    expect(capture, contains('startup probe'));
    expect(capture, contains('ExpectedDpi'));
    expect(capture, contains('ExpectedMonitorCount'));
    expect(capture, contains(r'[int]$ScrollTicks = 0'));
    expect(capture, contains('[CoveFixtureCapture]::WheelWindow'));
    expect(capture, contains('SendMessage(target, MouseWheel'));
    expect(capture, contains('OriginX'));
    expect(capture, contains('OriginY'));
    expect(capture, contains('EnableSoftwareRendering'));
    expect(capture, contains('HasVisiblePixels'));
    expect(capture, contains('Request-FlutterFrameCapture'));
    expect(capture, contains('FLUTTER_ENGINE_SWITCHES'));
    expect(capture, contains('did not produce a Flutter frame capture'));
    expect(interactions, contains('COVE_WINDOWS_FIXTURE_PROBE_PATH'));
    expect(interactions, isNot(contains('COVE_FIXTURE_STYLE')));
    expect(interactions, contains('ExecutablePath'));
    expect(interactions, contains('startup probe'));
    expect(interactions, contains('ExpectedDpi'));
    expect(interactions, contains('ExpectedMonitorCount'));
    expect(interactions, contains('OriginX'));
    expect(interactions, contains('OriginY'));
    expect(interactions, contains('EnableSoftwareRendering'));
    expect(interactions, contains('HasVisiblePixels'));
    expect(interactions, contains('Request-FlutterFrameCapture'));
    expect(interactions, contains('FLUTTER_ENGINE_SWITCHES'));
    expect(interactions, contains('Invoke-TitleBarMaximizeButton'));
    expect(interactions, contains('TypeText'));
    expect(interactions, contains('SearchInputScreenshot'));
    expect(interactions, contains('SearchSubmittedScreenshot'));
    expect(interactions, contains('Get-FileHash'));
    expect(interactions, contains('did not produce a Flutter frame capture'));
    expect(interactions, contains('ContextMenu'));
    expect(interactions, contains('ShiftKey'));
    expect(interactions, contains('KeyboardContextMenuScreenshot'));
    expect(interactions, contains('ShiftF10ContextMenuScreenshot'));
    expect(matrix, contains('AllViewports'));
    expect(matrix, isNot(contains('"fluent", "immersive"')));
    expect(matrix, contains('Page = "library"'));
    expect(matrix, contains('Page = "search"'));
    expect(matrix, contains('Page = "settingsSearch"'));
    expect(matrix, contains('ExpectedDpi'));
    expect(matrix, contains('ExpectedMonitorCount'));
    expect(matrix, contains('PlayerTheme'));
    expect(matrix, contains('OriginX'));
    expect(matrix, contains('OriginY'));
    expect(matrix, contains('matrix_summary.json'));
    expect(matrix, contains('CompletionOnly'));
    expect(matrix, contains('FocusOnly'));
  });

  test(
    'Windows multi-monitor restore script requires real monitor evidence',
    () {
      final restore = File(
        'tool/verify_windows_window_restore.ps1',
      ).readAsStringSync();
      expect(restore, contains('EnumDisplayMonitors'));
      expect(restore, contains('Expected at least'));
      expect(restore, contains('TargetMonitorIndex'));
      expect(restore, contains('COVE_WINDOWS_FIXTURE_PROBE_PATH'));
      expect(restore, contains('RestoredOnTargetMonitor'));
      expect(restore, contains('ReturnedToOriginalMonitor'));
      expect(restore, contains('PostMessage'));
    },
  );
}
