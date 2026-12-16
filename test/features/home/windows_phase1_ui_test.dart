import 'dart:io';

import 'package:cove_player/app/cove_design_system.dart';
import 'package:cove_player/app/cove_fluent.dart';
import 'package:cove_player/app/display_layout.dart';
import 'package:cove_player/core/storage/app_preferences.dart';
import 'package:cove_player/features/home/media_rail.dart';
import 'package:cove_player/features/library/media_item.dart';
import 'package:cove_player/features/servers/server.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('CoveWindowsFluentTokens exposes layered surfaces and rounded radii', () {
    expect(CoveWindowsFluentTokens.sectionRadius, 10);
    expect(CoveWindowsFluentTokens.cardRadius, 10);

    for (final brightness in Brightness.values) {
      final page = CoveWindowsFluentTokens.pageBackground(brightness);
      final pane = CoveWindowsFluentTokens.paneBackground(brightness);
      final surface = CoveWindowsFluentTokens.contentSurface(brightness);
      final secondary =
          CoveWindowsFluentTokens.contentSurfaceSecondary(brightness);
      expect(page, isNot(pane));
      expect(pane, isNot(surface));
      expect(surface, isNot(secondary));
      expect(
        CoveWindowsFluentTokens.subtleBorder(brightness).a,
        lessThan(0.2),
      );
    }
  });

  testWidgets(
    'Windows landscape resume card isolates quick-play from card detail tap',
    (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      try {
        var tapCount = 0;
        var quickPlayCount = 0;

        const server = Server(
          id: 'srv-1',
          kind: ServerKind.emby,
          url: 'https://emby.example.com',
          token: 'token',
          userId: 'user-1',
          userName: 'tester',
          deviceId: 'dev-1',
        );
        const item = MediaItem(
          id: 'ep-1',
          name: 'Test Episode',
          type: 'Episode',
          isFolder: false,
          seriesName: 'Test Show',
          parentIndexNumber: 1,
          indexNumber: 3,
          runtimeTicks: 40 * 600000000,
          resumeTicks: 16 * 600000000,
        );

        await tester.pumpWidget(
          CoveDesignSystemScope(
            style: CoveInterfaceStyle.fluent,
            child: AppDisplayLayoutScope(
              media: const MediaBrowseLayout(
                posterWidth: 120,
                railHeight: 230,
                railSpacing: 12,
                gridMainAxisSpacing: 18,
                gridCrossAxisSpacing: 12,
                posterSize: PosterSize.standard,
              ),
              imageQuality: ImageQuality.standard,
              child: MaterialApp(
                theme: ThemeData.dark(useMaterial3: true),
                home: CoveWindowsFluentTheme(
                  child: Scaffold(
                    body: Center(
                      child: MediaPosterCard(
                        server: server,
                        item: item,
                        landscape: true,
                        showProgress: true,
                        width: 280,
                        onTap: () => tapCount++,
                        onQuickPlay: () => quickPlayCount++,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pump();

        expect(find.text('S1 · E3 · 剩余 24 分钟'), findsOneWidget);
        final quickPlayButton = find.byKey(
          const ValueKey('media-card-quick-play-ep-1'),
        );
        expect(quickPlayButton, findsOneWidget);

        await tester.tap(quickPlayButton);
        await tester.pump();
        expect(quickPlayCount, 1);
        expect(tapCount, 0);

        expect(find.text('Test Show · Test Episode'), findsOneWidget);
        await tester.tap(find.text('Test Show · Test Episode'));
        await tester.pump();
        expect(tapCount, 1);
        expect(quickPlayCount, 1);
        expect(tester.takeException(), isNull);
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    },
  );

  test('Phase 1 contracts keep Win32 Mica Alt, workspace chrome, and settings locate', () {
    final win32 = File('windows/runner/win32_window.cpp').readAsStringSync();
    final navWin = File('lib/app/cove_navigation_windows.dart').readAsStringSync();
    final settingsSupport = File(
      'lib/features/home/home_settings_support.dart',
    ).readAsStringSync();
    final settings = File('lib/features/home/home_settings.dart').readAsStringSync();

    expect(win32, contains('DWMWA_SYSTEMBACKDROP_TYPE'));
    expect(win32, contains('DWMSBT_TABBEDWINDOW'));
    expect(navWin, contains('_ActiveServiceTitlePill'));
    expect(navWin, contains('_CoveWindowsCinemaSidebar'));
    expect(navWin, contains('CoveWindowsFluentTokens.subtleBorder'));
    expect(settingsSupport, contains('_windowsSettingsSearchPath('));
    expect(settings, contains('_windowsDestinationKeys'));
    expect(settings, contains('_flashWindowsDestination('));
    expect(settings, contains('_wrapWindowsHighlightTarget('));
  });
}
