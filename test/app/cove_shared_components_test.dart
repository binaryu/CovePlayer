import 'package:cove_player/app/cove_design_system.dart';
import 'package:fluent_ui/fluent_ui.dart' as fluent;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('Shared search field accepts input and invokes cancel', (
    tester,
  ) async {
    var cancelled = false;
    final controller = TextEditingController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CoveSearchField(
            controller: controller,
            hintText: 'Search',
            onCancel: () => cancelled = true,
            showCancel: true,
          ),
        ),
      ),
    );

    await tester.enterText(find.byType(EditableText), 'Cove');
    await tester.pump();
    expect(controller.text, 'Cove');

    await tester.tap(find.text('取消'));
    expect(cancelled, isTrue);
  });

  testWidgets('content-state retry follows the Fluent control backend', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: CoveDesignSystemScope(
          style: CoveInterfaceStyle.fluent,
          child: Scaffold(
            body: CoveContentState(
              icon: Icons.cloud_off_outlined,
              message: 'Unavailable',
              onRetry: () {},
            ),
          ),
        ),
      ),
    );

    expect(find.byType(fluent.Button), findsOneWidget);
    expect(find.byType(TextButton), findsNothing);
  });
}
