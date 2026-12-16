import 'package:fluent_ui/fluent_ui.dart' as fluent;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:cove_player/app/cove_navigation.dart';
import 'package:cove_player/app/cove_fluent.dart';

void main() {
  testWidgets('Windows shell keeps a logical 960x600 viewport at high DPI', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    addTearDown(() {
      debugDefaultTargetPlatformOverride = null;
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    const destinations = [
      CoveNavigationDestination(
        icon: Icons.home_outlined,
        selectedIcon: Icons.home,
        label: 'Home',
      ),
      CoveNavigationDestination(
        icon: Icons.settings_outlined,
        selectedIcon: Icons.settings,
        label: 'Settings',
      ),
    ];

    for (final dpi in [1.25, 1.5]) {
      tester.view.devicePixelRatio = dpi;
      tester.view.physicalSize = Size(960 * dpi, 600 * dpi);

      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: const [
            fluent.FluentLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
          ],
          home: CoveWindowsFluentTheme(
            child: CoveWindowsNavigationView(
              selectedIndex: 0,
              onSelected: (_) {},
              destinations: destinations,
              servers: [
                CoveWindowsServerDestination(
                  id: 'high-dpi-server',
                  label: 'A long server name that must remain inside the pane',
                  subtitle: 'Online',
                  tooltip: 'high-dpi-server.fixture.invalid',
                  reachable: true,
                  onSelected: () {},
                ),
              ],
              child: const ColoredBox(color: Colors.black),
            ),
          ),
        ),
      );
      await tester.pump();

      expect(tester.takeException(), isNull);
      final sidebarFinder = find.byKey(
        const ValueKey('windows-cinema-sidebar'),
      );
      expect(sidebarFinder, findsOneWidget);
      final navigationElement = tester.element(sidebarFinder);
      expect(
        fluent.FluentTheme.of(navigationElement).typography.body?.fontFamily,
        coveWindowsFontFamily,
      );
      expect(
        Theme.of(navigationElement).textTheme.bodyMedium?.fontFamily,
        coveWindowsFontFamily,
      );
      expect(find.byTooltip('high-dpi-server.fixture.invalid'), findsOneWidget);
    }

    debugDefaultTargetPlatformOverride = null;
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });
}
