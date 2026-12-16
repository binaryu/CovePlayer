import 'package:fluent_ui/fluent_ui.dart' as fluent;
import 'package:flutter/cupertino.dart';
import 'package:cove_player/app/cove_cupertino_design.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:cove_player/app/cove_design_system.dart';
import 'package:cove_player/app/cove_navigation.dart';
import 'package:cove_player/app/cove_settings.dart';
import 'package:cove_player/core/storage/app_preferences.dart';

Widget _host({required CoveInterfaceStyle style, required Widget child}) =>
    MaterialApp(
      localizationsDelegates: const [fluent.FluentLocalizations.delegate],
      home: CoveDesignSystemScope(
        style: style,
        child: Scaffold(body: child),
      ),
    );

void main() {
  testWidgets('Material backend exposes Material controls', (tester) async {
    await tester.pumpWidget(
      _host(
        style: CoveInterfaceStyle.material3,
        child: Column(
          children: [
            CoveButton(onPressed: () {}, child: const Text('保存')),
            const CoveTextField(placeholder: '地址'),
            const CoveSwitch(value: false, onChanged: null),
          ],
        ),
      ),
    );

    expect(find.byType(FilledButton), findsOneWidget);
    expect(find.byType(TextField), findsOneWidget);
    expect(find.byType(Switch), findsOneWidget);
  });

  testWidgets('Windows backend exposes Fluent controls', (tester) async {
    await tester.pumpWidget(
      _host(
        style: CoveInterfaceStyle.fluent,
        child: Column(
          children: [
            CoveButton(onPressed: () {}, child: const Text('保存')),
            const CoveTextField(placeholder: '地址'),
            CoveChoiceFormField(
              value: 'https',
              items: const [
                CoveChoiceItem(value: 'https', label: 'HTTPS'),
                CoveChoiceItem(value: 'http', label: 'HTTP'),
              ],
              onChanged: (_) {},
            ),
            const CoveSwitch(value: false, onChanged: null),
          ],
        ),
      ),
    );

    expect(find.byType(fluent.FilledButton), findsOneWidget);
    expect(find.byType(fluent.TextBox), findsOneWidget);
    expect(find.byType(fluent.ComboBox<String>), findsOneWidget);
    expect(find.byType(fluent.ToggleSwitch), findsOneWidget);
  });

  testWidgets('Cupertino backend exposes Cupertino controls', (tester) async {

    await tester.pumpWidget(
      _host(
        style: CoveInterfaceStyle.cupertino,
        child: Column(
          children: [
            CoveButton(onPressed: () {}, child: const Text('保存')),
            const CoveTextField(placeholder: '地址'),
            const CoveSwitch(value: false, onChanged: null),
          ],
        ),
      ),
    );

    expect(find.byType(CupertinoButton), findsOneWidget);
    expect(find.byType(CupertinoTextField), findsOneWidget);
    expect(find.byType(CupertinoSwitch), findsOneWidget);
  }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));

  testWidgets('Cupertino settings use native page and controls', (
    tester,
  ) async {

    await tester.pumpWidget(
      _host(
        style: CoveInterfaceStyle.cupertino,
        child: CoveSettingsPage(
          title: '设置',
          children: [
            CoveSettingsSection(
              title: '界面',
              children: [
                CoveSettingsChoiceTile(
                  icon: Icons.palette_outlined,
                  title: '颜色',
                  value: '系统',
                  choices: const [
                    CoveSettingsChoice(value: '系统', label: '系统'),
                    CoveSettingsChoice(value: '深色', label: '深色'),
                  ],
                  onSelected: (_) {},
                ),
                const CoveSettingsSwitchTile(
                  icon: Icons.wb_sunny_outlined,
                  title: '自动',
                  value: true,
                  onChanged: null,
                ),
              ],
            ),
          ],
        ),
      ),
    );

    expect(find.byType(CoveCupertinoBackdrop), findsOneWidget);
    expect(find.byType(CupertinoSwitch), findsOneWidget);
    await tester.tap(find.text('颜色'));
    await tester.pumpAndSettle();
    expect(find.text('深色'), findsOneWidget);
  }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));

  testWidgets('Cupertino navigation uses a tab bar', (tester) async {
    await tester.pumpWidget(
      _host(
        style: CoveInterfaceStyle.cupertino,
        child: CoveNavigationBar(
          selectedIndex: 0,
          onSelected: (_) {},
          style: AppBottomNavigationStyle.standard,
        ),
      ),
    );

    expect(find.byType(CupertinoTabBar), findsOneWidget);
  });

  testWidgets('segmented controls follow the active backend', (tester) async {

    var selected = 'all';
    const items = [
      CoveSegmentedItem(value: 'all', label: '全部'),
      CoveSegmentedItem(value: 'movie', label: '电影'),
    ];

    await tester.pumpWidget(
      _host(
        style: CoveInterfaceStyle.material3,
        child: CoveSegmentedControl(
          value: selected,
          items: items,
          onChanged: (value) => selected = value,
        ),
      ),
    );
    expect(find.byType(SegmentedButton<String>), findsOneWidget);

    await tester.pumpWidget(
      _host(
        style: CoveInterfaceStyle.fluent,
        child: CoveSegmentedControl(
          value: selected,
          items: items,
          onChanged: (value) => selected = value,
        ),
      ),
    );
    expect(find.byType(fluent.ToggleButton), findsNWidgets(2));
    await tester.tap(find.text('电影'));
    await tester.pumpAndSettle();
    expect(selected, 'movie');

    await tester.pumpWidget(
      _host(
        style: CoveInterfaceStyle.cupertino,
        child: CoveSegmentedControl(
          value: selected,
          items: items,
          onChanged: (value) => selected = value,
        ),
      ),
    );
    await tester.tap(find.text('全部'));
    await tester.pumpAndSettle();
    expect(selected, 'all');
  }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));

  testWidgets('selection chips follow the active backend', (tester) async {
    await tester.pumpWidget(
      _host(
        style: CoveInterfaceStyle.material3,
        child: const CoveSelectionChip(
          label: '未观看',
          selected: false,
          onPressed: null,
        ),
      ),
    );
    expect(find.byType(ChoiceChip), findsOneWidget);

    await tester.pumpWidget(
      _host(
        style: CoveInterfaceStyle.fluent,
        child: const CoveSelectionChip(
          label: '未观看',
          selected: false,
          onPressed: null,
        ),
      ),
    );
    expect(find.byType(fluent.ToggleButton), findsOneWidget);

    await tester.pumpWidget(
      _host(
        style: CoveInterfaceStyle.cupertino,
        child: const CoveSelectionChip(
          label: '未观看',
          selected: false,
          onPressed: null,
        ),
      ),
    );
    expect(find.byType(CupertinoButton), findsOneWidget);
  });

  testWidgets('action chips follow the active backend', (tester) async {
    await tester.pumpWidget(
      _host(
        style: CoveInterfaceStyle.material3,
        child: const CoveActionChip(label: '最近搜索', onPressed: null),
      ),
    );
    expect(find.byType(ActionChip), findsOneWidget);

    await tester.pumpWidget(
      _host(
        style: CoveInterfaceStyle.fluent,
        child: const CoveActionChip(label: '最近搜索', onPressed: null),
      ),
    );
    expect(find.byType(fluent.Button), findsOneWidget);

    await tester.pumpWidget(
      _host(
        style: CoveInterfaceStyle.cupertino,
        child: const CoveActionChip(label: '最近搜索', onPressed: null),
      ),
    );
    expect(find.byType(CupertinoButton), findsOneWidget);
  });

  testWidgets('platform page scaffold follows the active backend', (
    tester,
  ) async {
    await tester.pumpWidget(
      _host(
        style: CoveInterfaceStyle.fluent,
        child: const CovePageScaffold(title: '服务器', body: Text('内容')),
      ),
    );
    expect(find.byType(fluent.ScaffoldPage), findsOneWidget);

    await tester.pumpWidget(
      _host(
        style: CoveInterfaceStyle.cupertino,
        child: const CovePageScaffold(title: '服务器', body: Text('内容')),
      ),
    );
    expect(find.byType(CupertinoPageScaffold), findsOneWidget);
  });

  testWidgets('shared search field follows desktop and iOS backends', (
    tester,
  ) async {
    await tester.pumpWidget(
      _host(
        style: CoveInterfaceStyle.fluent,
        child: const CoveSearchField(hintText: '搜索'),
      ),
    );
    expect(find.byType(fluent.TextBox), findsOneWidget);

    await tester.pumpWidget(
      _host(
        style: CoveInterfaceStyle.cupertino,
        child: const CoveSearchField(hintText: '搜索'),
      ),
    );
    expect(find.byType(CupertinoTextField), findsOneWidget);
  });

  testWidgets('semantic menu button opens and invokes Material actions', (
    tester,
  ) async {
    var selected = false;
    await tester.pumpWidget(
      _host(
        style: CoveInterfaceStyle.material3,
        child: CoveMenuButton(
          actions: [
            CoveMenuAction(label: '切换线路', onPressed: () => selected = true),
          ],
          builder: (context, onPressed, isOpen) =>
              CoveButton(onPressed: onPressed, child: const Text('更多')),
        ),
      ),
    );

    await tester.tap(find.text('更多'));
    await tester.pumpAndSettle();
    expect(find.text('切换线路'), findsOneWidget);
    await tester.tap(find.text('切换线路'));
    await tester.pumpAndSettle();
    expect(selected, isTrue);
  });

  testWidgets('semantic menu button uses a Fluent flyout on Windows', (
    tester,
  ) async {
    var selected = false;
    await tester.pumpWidget(
      _host(
        style: CoveInterfaceStyle.fluent,
        child: CoveMenuButton(
          actions: [
            CoveMenuAction(label: '切换线路', onPressed: () => selected = true),
          ],
          builder: (context, onPressed, isOpen) =>
              CoveButton(onPressed: onPressed, child: const Text('更多')),
        ),
      ),
    );

    await tester.tap(find.text('更多'));
    await tester.pumpAndSettle();
    expect(find.text('切换线路'), findsOneWidget);
    await tester.tap(find.text('切换线路'));
    await tester.pumpAndSettle();
    expect(selected, isTrue);
  });
}
