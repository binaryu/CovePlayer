import 'dart:convert';
import 'dart:typed_data';

import 'package:file_selector/file_selector.dart';
import 'package:cove_player/features/player/danmaku/danmaku_models.dart';
import 'package:cove_player/features/player/danmaku/danmaku_file_importer.dart';
import 'package:cove_player/features/player/danmaku/danmaku_parser.dart';
import 'package:cove_player/features/player/danmaku/danmaku_render_policy.dart';
import 'package:cove_player/features/player/danmaku/danmaku_session.dart';
import 'package:cove_player/features/player/danmaku/cove_danmaku_overlay.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'dart:io';

void main() {
  test(
    'overlay synchronizes live renderer options after preference changes',
    () {
      final source = File(
        'lib/features/player/danmaku/cove_danmaku_overlay.dart',
      ).readAsStringSync();

      expect(source, contains('_controller?.updateOption(_option);'));
      for (final option in ['area', 'maxRows', 'duration', 'bold']) {
        expect(source, contains('oldWidget.$option != widget.$option'));
      }
      expect(source, contains('fontWeight: widget.bold ? 6 : 4'));
    },
  );

  test(
    'overlay height limits all danmaku types to the requested row count',
    () {
      expect(
        danmakuOverlayHeight(
          availableHeight: 400,
          area: .82,
          fontSize: 18,
          maxRows: 0,
        ),
        328,
      );
      expect(
        danmakuOverlayHeight(
          availableHeight: 400,
          area: .82,
          fontSize: 18,
          maxRows: 4,
        ),
        121.2,
      );
      expect(
        danmakuOverlayHeight(
          availableHeight: 100,
          area: .25,
          fontSize: 26,
          maxRows: 12,
        ),
        25,
      );
    },
  );

  test(
    'in-player advanced panel exposes every active content render control',
    () {
      final source = File(
        'lib/features/player/player_page_control_danmaku.dart',
      ).readAsStringSync();

      expect(source, contains("label: text.text('粗体')"));
      expect(source, contains('preferences.setDanmakuBold'));
      expect(source, contains('preferences.setDanmakuMergeDuplicates'));
      expect(source, contains('preferences.setDanmakuTimeOffsetMilliseconds'));
      expect(source, contains('_editDanmakuBlockedWords(sheetContext)'));
    },
  );

  group('DanmakuXmlParser', () {
    const parser = DanmakuXmlParser();

    test('parses time, position, size, color, and XML entities', () {
      final comments = parser.parse('''
        <i>
          <d p="5.234,1,25,16711680,0,0,0,0">A &amp; B</d>
          <d p="7,4,18,65280,0,0,0,0">bottom</d>
          <d p="9,5,20,255,0,0,0,0">top</d>
        </i>
      ''');

      expect(comments, hasLength(3));
      expect(comments.first.start, const Duration(milliseconds: 5234));
      expect(comments.first.text, 'A & B');
      expect(comments.first.type, DanmakuItemType.scroll);
      expect(comments.first.fontSize, 25);
      expect(comments.first.color, const Color(0xFFFF0000));
      expect(comments[1].type, DanmakuItemType.bottom);
      expect(comments[2].type, DanmakuItemType.top);
    });

    test('drops malformed, empty, and negative comments', () {
      final comments = parser.parse('''
        <d p="-1,1,25,0">negative</d>
        <d p="not-a-time,1,25,0">invalid</d>
        <d p="2,1,25,0">   </d>
        <d p="3,1,25,not-a-color">valid</d>
      ''');

      expect(comments, hasLength(1));
      expect(comments.single.text, 'valid');
      expect(comments.single.color, Colors.white);
    });

    test('decodes UTF-16 XML when the byte order is declared', () {
      final bytes = <int>[0xFF, 0xFE];
      for (final unit in '<d p="1,1,18,16777215">UTF16</d>'.codeUnits) {
        bytes.addAll([unit & 0xFF, unit >> 8]);
      }

      expect(decodeDanmakuBytes(bytes), contains('UTF16'));
      expect(parser.parse(decodeDanmakuBytes(bytes)).single.text, 'UTF16');
    });
  });

  group('DanmakuFileImporter', () {
    const importer = DanmakuFileImporter();

    test('loads a selected XML file through XFile bytes', () async {
      final file = XFile.fromData(
        Uint8List.fromList(utf8.encode('<d p="3,5,20,255">selected file</d>')),
        name: 'episode.xml',
        mimeType: 'application/xml',
      );

      final imported = await importer.importFile(file);
      expect(imported.name, 'danmaku.xml');
      expect(imported.comments.single.type, DanmakuItemType.top);
      expect(imported.comments.single.text, 'selected file');
    });

    test('rejects a selected XML file without usable comments', () async {
      final file = XFile.fromData(
        Uint8List.fromList(utf8.encode('<i></i>')),
        name: 'empty.xml',
        mimeType: 'application/xml',
      );

      expect(importer.importFile(file), throwsA(isA<DanmakuImportException>()));
    });
  });

  group('DanmakuSession', () {
    final comments = <DanmakuComment>[
      const DanmakuComment(start: Duration(seconds: 1), text: 'one'),
      const DanmakuComment(start: Duration(seconds: 3), text: 'three'),
      const DanmakuComment(start: Duration(seconds: 5), text: 'five'),
    ];

    test('feeds each comment exactly once while playback advances', () {
      final session = DanmakuSession(comments);
      session.reset(Duration.zero);

      expect(session.takeUntil(const Duration(seconds: 3)).map((c) => c.text), [
        'one',
        'three',
      ]);
      expect(session.takeUntil(const Duration(seconds: 4)), isEmpty);
      expect(session.takeUntil(const Duration(seconds: 5)).single.text, 'five');
    });

    test(
      'seek resets the cursor to the target instead of replaying old data',
      () {
        final session = DanmakuSession(comments);
        session.reset(const Duration(seconds: 4));

        expect(session.cursor, 2);
        expect(
          session.takeUntil(const Duration(seconds: 5)).single.text,
          'five',
        );
      },
    );
  });

  group('DanmakuRenderPolicy', () {
    test('filters blocked words and applies time offset without bad times', () {
      final comments = DanmakuRenderPolicy.apply(
        const [
          DanmakuComment(start: Duration(seconds: 1), text: 'Keep'),
          DanmakuComment(start: Duration(seconds: 2), text: 'Spoiler alert'),
          DanmakuComment(
            start: Duration(seconds: 1),
            text: 'Expires after offset',
            duration: Duration(milliseconds: 250),
          ),
        ],
        timeOffsetMilliseconds: -1500,
        filterRules: const [DanmakuFilterRule(pattern: 'SPOILER')],
        mergeDuplicates: false,
      );

      expect(comments.map((comment) => comment.text), ['Keep']);
      expect(comments.single.start, const Duration(milliseconds: -500));
    });

    test(
      'merges nearby duplicates, preserves source counts, and isolates type',
      () {
        final comments = DanmakuRenderPolicy.apply(
          const [
            DanmakuComment(
              start: Duration(seconds: 1),
              text: ' hello  world ',
              count: 3,
            ),
            DanmakuComment(
              start: Duration(milliseconds: 1900),
              text: 'hello world',
              count: 2,
            ),
            DanmakuComment(
              start: Duration(milliseconds: 1950),
              text: 'hello world',
              type: DanmakuItemType.top,
              count: 4,
            ),
          ],
          timeOffsetMilliseconds: 0,
          mergeDuplicates: true,
        );

        expect(comments, hasLength(2));
        expect(comments.first.type, DanmakuItemType.scroll);
        expect(comments.first.count, 5);
        expect(comments.last.type, DanmakuItemType.top);
        expect(comments.last.count, 4);
      },
    );
  });

  testWidgets('overlay remains pointer-transparent', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: SizedBox(
          width: 320,
          height: 180,
          child: CoveDanmakuOverlay(
            comments: [DanmakuComment(start: Duration.zero, text: 'hello')],
            position: Duration.zero,
            playing: false,
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 20));
    expect(find.byType(IgnorePointer), findsWidgets);
  });
}
