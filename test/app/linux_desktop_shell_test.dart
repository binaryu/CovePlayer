import 'package:cove_player/app/cove_navigation.dart';
import 'package:cove_player/app/platform_interactions.dart';
import 'package:cove_player/features/home/desktop_welcome_view.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('Linux desktop shell exposes fullscreen and hides Win32 caption buttons', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    try {
      expect(isLinuxDesktop, isTrue);
      expect(isWindowsOnly, isFalse);
      expect(isDesktopShell, isTrue);

      await tester.binding.setSurfaceSize(const Size(1280, 720));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        MaterialApp(
          home: CoveWindowsNavigationView(
            selectedIndex: 0,
            onSelected: (_) {},
            destinations: const [
              CoveNavigationDestination(
                icon: Icons.home_outlined,
                selectedIcon: Icons.home,
                label: '首页',
              ),
              CoveNavigationDestination(
                icon: Icons.settings_outlined,
                selectedIcon: Icons.settings,
                label: '设置',
              ),
            ],
            footerDestination: const CoveNavigationDestination(
              icon: Icons.settings_outlined,
              selectedIcon: Icons.settings,
              label: '设置',
            ),
            onSearch: (_) {},
            child: const SizedBox.expand(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('linux-fullscreen-button')), findsOneWidget);
      expect(find.byTooltip('最小化'), findsNothing);
      expect(find.byTooltip('最大化'), findsNothing);
      expect(find.byTooltip('关闭'), findsNothing);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('DesktopWelcomeView renders all three actions and triggers callbacks', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1280, 720));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    var added = false;
    var local = false;
    var remote = false;

    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData.dark(useMaterial3: true),
        home: Scaffold(
          body: DesktopWelcomeView(
            onAddServer: () => added = true,
            onLocalMedia: () => local = true,
            onRemoteMedia: () => remote = true,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('欢迎使用 CovePlayer'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('welcome-add-server')));
    await tester.tap(find.byKey(const ValueKey('welcome-local-media')));
    await tester.tap(find.byKey(const ValueKey('welcome-remote-media')));
    expect(added, isTrue);
    expect(local, isTrue);
    expect(remote, isTrue);
  });
}
