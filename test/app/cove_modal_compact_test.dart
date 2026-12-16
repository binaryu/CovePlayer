import 'package:fluent_ui/fluent_ui.dart' as fluent;
import 'package:cove_player/app/cove_design_system.dart';
import 'package:cove_player/app/cove_modal.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('Material compact choice dialog uses an unblurred dialog surface', (
    tester,
  ) async {
    String? selected;
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => CoveDesignSystemScope(
          style: CoveInterfaceStyle.material3,
          child: child!,
        ),
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: FilledButton(
                onPressed: () async {
                  selected = await showCoveChoiceDialog<String>(
                    context,
                    title: 'Theme',
                    subtitle: 'Applied immediately',
                    value: 'system',
                    choices: const [
                      CoveChoiceOption(value: 'system', label: 'System'),
                      CoveChoiceOption(value: 'dark', label: 'Dark'),
                    ],
                  );
                },
                child: const Text('Open theme'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open theme'));
    await tester.pumpAndSettle();

    expect(find.byType(Dialog), findsOneWidget);
    expect(find.byType(BackdropFilter), findsNothing);
    expect(find.byType(CoveModalHeader), findsNothing);

    final dialog = tester.widget<Dialog>(find.byType(Dialog));
    expect(
      dialog.insetPadding,
      const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
    );

    await tester.tap(find.text('Dark'));
    await tester.pumpAndSettle();

    expect(selected, 'dark');
  });

  testWidgets('Material compact confirmation dialog uses the same unblurred surface', (
    tester,
  ) async {
    bool? confirmed;
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => CoveDesignSystemScope(
          style: CoveInterfaceStyle.material3,
          child: child!,
        ),
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: FilledButton(
                onPressed: () async {
                  confirmed = await showCoveConfirmationDialog(
                    context,
                    title: 'Clear cache',
                    message: 'This removes local artwork and metadata.',
                    confirmLabel: 'Clear',
                  );
                },
                child: const Text('Open confirmation'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open confirmation'));
    await tester.pumpAndSettle();

    expect(find.byType(Dialog), findsOneWidget);
    expect(find.byType(BackdropFilter), findsNothing);
    expect(find.byIcon(Icons.info_outline), findsOneWidget);

    await tester.tap(find.text('Clear'));
    await tester.pumpAndSettle();

    expect(confirmed, isTrue);
  });

  testWidgets('Fluent choice dialogs use native radio controls', (
    tester,
  ) async {
    String? selected;
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => CoveDesignSystemScope(
          style: CoveInterfaceStyle.fluent,
          child: child!,
        ),
        localizationsDelegates: const [fluent.FluentLocalizations.delegate],
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: FilledButton(
                onPressed: () async {
                  selected = await showCoveChoiceDialog<String>(
                    context,
                    title: 'Theme',
                    value: 'system',
                    choices: const [
                      CoveChoiceOption(value: 'system', label: 'System'),
                      CoveChoiceOption(value: 'dark', label: 'Dark'),
                    ],
                  );
                },
                child: const Text('Open Fluent theme'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open Fluent theme'));
    await tester.pumpAndSettle();

    expect(find.byType(fluent.RadioButton<String>), findsNWidgets(2));
    expect(find.byType(Radio<String>), findsNothing);

    await tester.tap(find.text('Dark'));
    await tester.pumpAndSettle();
    expect(selected, 'dark');
  });
}
