import 'package:cove_player/app/cove_design_system.dart';
import 'package:cove_player/app/cove_navigation.dart';
import 'package:cove_player/core/storage/app_preferences.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('floating navigation uses continuous pill geometry', (
    tester,
  ) async {
    tester.view
      ..physicalSize = const Size(360, 720)
      ..devicePixelRatio = 1;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => CoveDesignSystemScope(
          style: CoveInterfaceStyle.material3,
          child: child!,
        ),
        home: Scaffold(
          bottomNavigationBar: CoveNavigationBar(
            selectedIndex: 0,
            onSelected: (_) {},
            style: AppBottomNavigationStyle.floating,
          ),
        ),
      ),
    );

    final bar = find.byType(CoveFloatingNavigationBar);
    final shell = find.descendant(of: bar, matching: find.byType(Material));
    final indicators = find.descendant(
      of: bar,
      matching: find.byType(AnimatedContainer),
    );

    expect(shell, findsOneWidget);
    expect(indicators, findsNWidgets(3));
    expect(
      tester.widget<Material>(shell).shape,
      isA<RoundedSuperellipseBorder>(),
    );
    expect(tester.getSize(shell).width, 272);
    expect(tester.getSize(shell).height, 64);

    final selectedIndicator = indicators.at(0);
    final decoration =
        tester.widget<AnimatedContainer>(selectedIndicator).decoration!
            as ShapeDecoration;
    expect(tester.getSize(selectedIndicator), const Size(84, 56));
    expect(decoration.shape, isA<RoundedSuperellipseBorder>());
  });
}
