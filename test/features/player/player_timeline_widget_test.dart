import 'package:fluent_ui/fluent_ui.dart' as fluent;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:cove_player/app/cove_design_system.dart';
import 'package:cove_player/app/cove_localizations.dart';
import 'package:cove_player/features/player/player_page.dart';
import 'package:cove_player/features/player/player_timeline.dart';
import 'package:cove_player/features/player/playback_target.dart';

Widget _host({required CoveInterfaceStyle style, required Widget child}) =>
    MaterialApp(
      supportedLocales: CoveLocalizations.supportedLocales,
      localizationsDelegates: const [
        CoveLocalizations.delegate,
        fluent.FluentLocalizations.delegate,
      ],
      builder: (context, child) =>
          CoveDesignSystemScope(style: style, child: child!),
      home: Scaffold(body: child),
    );

List<PlayerTimelineEntry> _entries({int count = 2}) => [
  for (var index = 0; index < count; index++)
    PlayerTimelineEntry(
      kind: index.isEven
          ? PlayerTimelineEntryKind.subtitle
          : PlayerTimelineEntryKind.danmaku,
      label: index.isEven ? '中文' : '弹幕',
      text: index == 0 ? '第一句字幕' : '弹幕内容 $index',
      start: Duration(seconds: index + 1),
      end: Duration(seconds: index + 2),
    ),
];

const _chapters = [
  PlayerTimelineChapter(
    name: '开场',
    start: Duration.zero,
    end: Duration(seconds: 10),
  ),
];

void main() {
  testWidgets('Material timeline searches, highlights, and seeks entries', (
    tester,
  ) async {
    Duration? selected;
    await tester.pumpWidget(
      _host(
        style: CoveInterfaceStyle.material3,
        child: PlayerTimelinePanel(
          entries: _entries(),
          chapters: _chapters,
          currentPosition: () => const Duration(seconds: 1, milliseconds: 100),
          clock: (value) => '${value.inSeconds}s',
          onSelectPosition: (value) => selected = value,
        ),
      ),
    );

    expect(find.text('第一句字幕'), findsOneWidget);
    expect(find.text('弹幕内容 1'), findsOneWidget);
    final activeTile = find.ancestor(
      of: find.text('第一句字幕'),
      matching: find.byType(ListTile),
    );
    expect(tester.widget<ListTile>(activeTile).selected, isTrue);

    await tester.tap(find.text('第一句字幕'));
    expect(selected, const Duration(seconds: 1));

    await tester.enterText(find.byType(TextField), '弹幕');
    await tester.pump();
    expect(find.text('第一句字幕'), findsNothing);
    expect(find.text('弹幕内容 1'), findsOneWidget);

    await tester.enterText(find.byType(TextField), '不存在');
    await tester.pump();
    expect(find.text('没有匹配的时间轴条目'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'Fluent timeline keeps the same bounded search and seek behavior',
    (tester) async {
      Duration? selected;
      await tester.pumpWidget(
        _host(
          style: CoveInterfaceStyle.fluent,
          child: PlayerTimelinePanel(
            entries: _entries(),
            chapters: _chapters,
            currentPosition: () => Duration.zero,
            clock: (value) => '${value.inSeconds}s',
            onSelectPosition: (value) => selected = value,
          ),
        ),
      );

      expect(find.byType(fluent.TextBox), findsOneWidget);
      expect(find.text('开场'), findsOneWidget);

      await tester.tap(find.text('弹幕内容 1'));
      expect(selected, const Duration(seconds: 2));

      await tester.enterText(find.byType(EditableText), '字幕');
      await tester.pump();
      expect(find.text('第一句字幕'), findsOneWidget);
      expect(find.text('弹幕内容 1'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'large timeline input remains lazily rendered inside fixed viewports',
    (tester) async {
      final entries = _entries(count: 5000);
      await tester.pumpWidget(
        _host(
          style: CoveInterfaceStyle.material3,
          child: PlayerTimelinePanel(
            entries: entries,
            chapters: const [],
            currentPosition: () => Duration.zero,
            clock: (value) => '${value.inSeconds}s',
            onSelectPosition: (_) {},
          ),
        ),
      );

      expect(find.text('弹幕内容 1'), findsOneWidget);
      expect(find.text('弹幕内容 4999'), findsNothing);
      expect(find.byType(ListView), findsNWidgets(2));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('timeline entries activate from keyboard focus', (tester) async {
    Duration? selected;
    await tester.pumpWidget(
      _host(
        style: CoveInterfaceStyle.material3,
        child: PlayerTimelinePanel(
          entries: _entries(),
          chapters: const [],
          currentPosition: () => Duration.zero,
          clock: (value) => '${value.inSeconds}s',
          onSelectPosition: (value) => selected = value,
        ),
      ),
    );

    expect(find.byType(FocusableActionDetector), findsNWidgets(2));
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    expect(selected, const Duration(seconds: 1));

    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    expect(selected, const Duration(seconds: 1));
    expect(tester.takeException(), isNull);
  });

  testWidgets('remote focus traverses chapters and keeps activation intact', (
    tester,
  ) async {
    Duration? selected;
    const chapters = [
      PlayerTimelineChapter(
        name: '开场',
        start: Duration.zero,
        end: Duration(seconds: 10),
      ),
      PlayerTimelineChapter(
        name: '正片',
        start: Duration(seconds: 10),
        end: Duration(seconds: 30),
      ),
    ];
    await tester.pumpWidget(
      _host(
        style: CoveInterfaceStyle.material3,
        child: PlayerTimelinePanel(
          entries: _entries(),
          chapters: chapters,
          currentPosition: () => Duration.zero,
          clock: (value) => '${value.inSeconds}s',
          onSelectPosition: (value) => selected = value,
        ),
      ),
    );
    await tester.pump();

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump(const Duration(milliseconds: 150));
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);

    expect(selected, const Duration(seconds: 10));
    expect(tester.takeException(), isNull);
  });

  testWidgets('unknown duration keeps chapter starts visible without a range', (
    tester,
  ) async {
    final chapters = normalizePlayerChapters(const [
      MediaChapter(name: '正片', position: Duration(seconds: 30)),
    ], duration: Duration.zero);
    await tester.pumpWidget(
      _host(
        style: CoveInterfaceStyle.material3,
        child: PlayerTimelinePanel(
          entries: const [],
          chapters: chapters,
          currentPosition: () => Duration.zero,
          clock: (value) => '${value.inSeconds}s',
          onSelectPosition: (_) {},
        ),
      ),
    );

    expect(find.text('正片'), findsOneWidget);
    expect(find.text('30s'), findsOneWidget);
    expect(find.text('30s - 30s'), findsNothing);
  });

  testWidgets('timeline updates its input and cancels owned resources', (
    tester,
  ) async {
    const panelKey = ValueKey('timeline-lifecycle');
    Widget panel(List<PlayerTimelineEntry> entries) => _host(
      style: CoveInterfaceStyle.material3,
      child: PlayerTimelinePanel(
        key: panelKey,
        entries: entries,
        chapters: const [],
        currentPosition: () => Duration.zero,
        clock: (value) => '${value.inSeconds}s',
        onSelectPosition: (_) {},
      ),
    );

    await tester.pumpWidget(panel(_entries(count: 1)));
    expect(find.text('第一句字幕'), findsOneWidget);

    final replacement = [
      const PlayerTimelineEntry(
        kind: PlayerTimelineEntryKind.subtitle,
        label: '中文',
        text: '新播放代次字幕',
        start: Duration(seconds: 4),
        end: Duration(seconds: 5),
      ),
    ];
    await tester.pumpWidget(panel(replacement));
    expect(find.text('第一句字幕'), findsNothing);
    expect(find.text('新播放代次字幕'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 300));
    expect(tester.takeException(), isNull);
  });
}
