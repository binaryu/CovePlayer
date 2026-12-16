import 'dart:io';

import 'package:cove_player/app/cove_design_system.dart';
import 'package:cove_player/app/display_layout.dart';
import 'package:cove_player/core/storage/app_preferences.dart';
import 'package:cove_player/features/home/media_rail.dart';
import 'package:cove_player/features/library/media_item.dart';
import 'package:cove_player/features/servers/server.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Windows media menu keeps only play, watched state, and favorite', () {
    final library = File(
      'lib/features/library/library_page.dart',
    ).readAsStringSync();
    final menu = library.substring(
      library.indexOf('Widget _withContextMenu'),
      library.indexOf('String _querySummary'),
    );

    final play = menu.indexOf("context.l10n.text('播放')");
    final played = menu.indexOf("item.isPlayed ? '标记为未看' : '标记为已看'");
    final favorite = menu.indexOf("item.isFavorite ? '取消收藏' : '收藏'");
    expect(play, greaterThanOrEqualTo(0));
    expect(played, greaterThan(play));
    expect(favorite, greaterThan(played));
    expect(menu, isNot(contains('查看详情')));
    expect(menu, contains('autoplay: true'));
    expect(library, contains('childAspectRatio: fluentWindows ? 2 / 3 : .42'));

    final router = File('lib/app/router.dart').readAsStringSync();
    final detail = File(
      'lib/features/library/media_detail_page.dart',
    ).readAsStringSync();
    expect(router, contains('autoplay: arguments.autoplay'));
    expect(detail, contains('unawaited(_play(detail, fromBeginning: false))'));
  });

  testWidgets('Windows poster overlays title, year, rating, and progress', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    tester.view
      ..physicalSize = const Size(800, 600)
      ..devicePixelRatio = 1;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
      debugDefaultTargetPlatformOverride = null;
    });
    const server = Server(
      id: 'server-1',
      kind: ServerKind.emby,
      url: 'https://media.fixture.invalid',
      token: '',
      userId: 'user-1',
      userName: 'Cove',
      deviceId: 'device-1',
    );
    const item = MediaItem(
      id: 'movie-1',
      name: '一段足够长但不会改变卡片尺寸的电影标题',
      type: 'Movie',
      isFolder: false,
      year: 2024,
      rating: 8.7,
      runtimeTicks: 6000000000,
      resumeTicks: 1800000000,
      isPlayed: true,
    );

    try {
      await tester.pumpWidget(
        MaterialApp(
          builder: (context, child) => CoveDesignSystemScope(
            style: CoveInterfaceStyle.fluent,
            child: child!,
          ),
          home: AppDisplayLayoutScope(
            media: MediaBrowseLayout.fromPreferences(AppPreferences()),
            imageQuality: ImageQuality.standard,
            child: Scaffold(
              body: Center(
                child: MediaPosterCard(
                  server: server,
                  item: item,
                  showProgress: true,
                  showFocus: true,
                  onTap: () {},
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      final poster = find.byType(AspectRatio);
      final title = find.text(item.title);
      expect(poster, findsOneWidget);
      expect(title, findsOneWidget);
      expect(find.text('2024'), findsOneWidget);
      expect(find.text('8.7'), findsOneWidget);
      expect(find.byIcon(Icons.star_rounded), findsOneWidget);
      expect(find.byIcon(Icons.check_rounded), findsOneWidget);
      expect(find.byType(LinearProgressIndicator), findsOneWidget);
      expect(
        tester.getRect(title).bottom,
        lessThanOrEqualTo(tester.getRect(poster).bottom),
      );
      expect(find.text('2024 · 电影'), findsNothing);
      expect(tester.takeException(), isNull);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });
}
