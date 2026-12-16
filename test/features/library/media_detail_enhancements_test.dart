import 'package:cove_player/app/cove_cupertino_design.dart';
import 'package:cove_player/app/cove_design_system.dart';
import 'package:cove_player/features/library/cupertino_detail_components.dart';
import 'package:cove_player/features/library/cupertino_episode_browser.dart';
import 'package:cove_player/features/library/media_brand_icons.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';

enum _TestMenuChoice { route, engineMenu, auto, mpv, mdk, refresh }

void main() {
  group('MediaBrandIcon & official SVG assets', () {
    test('normalizes keys/hosts and maps to bundled official SVG assets', () {
      expect(normalizeMediaBrandKey('tmdb'), 'tmdb');
      expect(normalizeMediaBrandKey('MovieDb'), 'tmdb');
      expect(normalizeMediaBrandKey('IMDb'), 'imdb');
      expect(normalizeMediaBrandKey('Douban'), 'douban');
      expect(normalizeMediaBrandKey('TheTVDB'), 'tvdb');
      expect(normalizeMediaBrandKey('trakt'), 'trakt');
      expect(normalizeMediaBrandKey('Letterboxd'), 'letterboxd');
      expect(normalizeMediaBrandKey('rotten_tomatoes'), 'rottentomatoes');
      expect(
        normalizeMediaBrandKey(
          'extra:tmdb',
          uri: Uri.parse('https://www.themoviedb.org/movie/123'),
        ),
        'tmdb',
      );
      expect(
        normalizeMediaBrandKey(
          'extra:rt',
          uri: Uri.parse('https://www.rottentomatoes.com/m/inception'),
        ),
        'rottentomatoes',
      );
      expect(
        normalizeMediaBrandKey(
          'extra:bgm',
          uri: Uri.parse('https://bgm.tv/subject/333333'),
        ),
        'unknown',
      );

      for (final key in [
        'tmdb',
        'imdb',
        'trakt',
        'letterboxd',
        'rottentomatoes',
        'tvdb',
        'douban',
      ]) {
        expect(mediaBrandAssetPath(key), 'assets/images/ratings/$key.svg');
      }
      expect(mediaBrandAssetPath('unknown'), isNull);
    });

    testWidgets('renders all 7 bundled official SVG brand marks cleanly', (
      tester,
    ) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: Column(
              children: [
                Row(
                  children: [
                    MediaBrandIcon(providerKey: 'tmdb'),
                    MediaBrandIcon(providerKey: 'imdb'),
                    MediaBrandIcon(providerKey: 'douban'),
                    MediaBrandIcon(providerKey: 'tvdb'),
                    MediaBrandIcon(providerKey: 'trakt'),
                    MediaBrandIcon(providerKey: 'letterboxd'),
                    MediaBrandIcon(providerKey: 'rottentomatoes'),
                    MediaBrandIcon(providerKey: 'unknown'),
                  ],
                ),
                CupertinoDetailRatingsRow(
                  badges: [
                    CupertinoDetailRatingBadge(
                      source: CupertinoRatingSource.tmdb,
                      value: '8.2',
                    ),
                    CupertinoDetailRatingBadge(
                      source: CupertinoRatingSource.imdb,
                      value: '8.1',
                    ),
                    CupertinoDetailRatingBadge(
                      source: CupertinoRatingSource.rottenTomatoes,
                      value: '84%',
                    ),
                    CupertinoDetailRatingBadge(
                      source: CupertinoRatingSource.douban,
                      value: '8.4',
                    ),
                    CupertinoDetailRatingBadge(
                      source: CupertinoRatingSource.tvdb,
                    ),
                    CupertinoDetailRatingBadge(
                      source: CupertinoRatingSource.trakt,
                      value: '8.4',
                    ),
                    CupertinoDetailRatingBadge(
                      source: CupertinoRatingSource.letterboxd,
                      value: '4.1',
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(SvgPicture), findsNWidgets(14));
      expect(find.byIcon(CupertinoIcons.star_fill), findsOneWidget);
      expect(find.text('8.2'), findsOneWidget);
      expect(find.text('84%'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('CoveCupertinoAnchoredMenu submenu navigation', () {
    testWidgets('pushes submenu in-place, pops back, and selects child item', (
      tester,
    ) async {
      _TestMenuChoice? result;
      final items = <CoveCupertinoAnchoredMenuItem<_TestMenuChoice>>[
        const CoveCupertinoAnchoredMenuItem(
          value: _TestMenuChoice.route,
          label: '切换线路',
          icon: CupertinoIcons.arrow_branch,
        ),
        const CoveCupertinoAnchoredMenuItem(
          value: _TestMenuChoice.engineMenu,
          label: '播放引擎',
          icon: CupertinoIcons.gear,
          submenuTitle: '播放引擎',
          children: [
            CoveCupertinoAnchoredMenuItem(
              value: _TestMenuChoice.auto,
              label: '自动',
              selected: true,
              useCircleCheckmark: true,
            ),
            CoveCupertinoAnchoredMenuItem(
              value: _TestMenuChoice.mpv,
              label: 'MPV',
              useCircleCheckmark: true,
            ),
            CoveCupertinoAnchoredMenuItem(
              value: _TestMenuChoice.mdk,
              label: 'MDK',
              useCircleCheckmark: true,
            ),
          ],
        ),
        const CoveCupertinoAnchoredMenuItem(
          value: _TestMenuChoice.refresh,
          label: '刷新',
          icon: CupertinoIcons.refresh,
        ),
      ];

      await tester.pumpWidget(
        CoveDesignSystemScope(
          style: CoveInterfaceStyle.cupertino,
          child: MaterialApp(
            home: Scaffold(
              body: Align(
                alignment: Alignment.topRight,
                child: Builder(
                  builder: (anchorContext) => CupertinoButton(
                    onPressed: () async {
                      result =
                          await showCoveCupertinoAnchoredMenu<_TestMenuChoice>(
                            anchorContext,
                            anchorContext: anchorContext,
                            barrierLabel: '关闭',
                            items: items,
                          );
                    },
                    child: const Text('打开菜单'),
                  ),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('打开菜单'));
      await tester.pumpAndSettle();

      expect(find.text('切换线路'), findsOneWidget);
      expect(find.text('播放引擎'), findsOneWidget);
      expect(find.byIcon(CupertinoIcons.chevron_forward), findsOneWidget);

      await tester.tap(find.text('播放引擎'));
      await tester.pumpAndSettle();

      expect(result, isNull);
      expect(find.byIcon(CupertinoIcons.chevron_back), findsOneWidget);
      expect(find.text('MPV'), findsOneWidget);
      expect(find.text('MDK'), findsOneWidget);
      expect(find.byIcon(CupertinoIcons.check_mark_circled_solid), findsOneWidget);

      await tester.tap(find.byIcon(CupertinoIcons.chevron_back));
      await tester.pumpAndSettle();

      expect(find.text('切换线路'), findsOneWidget);
      expect(result, isNull);

      await tester.tap(find.text('播放引擎'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('MDK'));
      await tester.pumpAndSettle();

      expect(result, _TestMenuChoice.mdk);
      expect(tester.takeException(), isNull);
    });
  });

  group('CupertinoSeasonEpisodesPage batch watched toggle', () {
    testWidgets('toggles watched state and shows frosted progress banner', (
      tester,
    ) async {
      final played = [false, false, false];
      final revision = ValueNotifier<int>(0);
      addTearDown(revision.dispose);

      await tester.pumpWidget(
        CoveDesignSystemScope(
          style: CoveInterfaceStyle.cupertino,
          child: MaterialApp(
            home: CupertinoSeasonEpisodesPage(
              title: '第 1 季',
              watchedRevisionListenable: revision,
              isAllWatched: () => played.every((v) => v),
              onToggleAllWatched: (onProgress) async {
                final target = !played.every((v) => v);
                for (var i = 0; i < played.length; i++) {
                  played[i] = target;
                  onProgress(i + 1, played.length, target);
                }
                revision.value++;
                return (
                  completed: played.length,
                  total: played.length,
                  targetPlayed: target,
                  hasFailure: false,
                );
              },
              collectionBuilder: (context, _) => Column(
                children: [
                  for (var i = 0; i < played.length; i++)
                    Text('E${i + 1}:${played[i]}'),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byIcon(CupertinoIcons.check_mark_circled), findsOneWidget);
      expect(find.text('E1:false'), findsOneWidget);

      await tester.tap(find.byIcon(CupertinoIcons.check_mark_circled));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 260));

      expect(find.text('标记为已观看: 3/3'), findsOneWidget);
      expect(find.text('E1:true'), findsOneWidget);
      expect(
        find.byIcon(CupertinoIcons.check_mark_circled_solid),
        findsOneWidget,
      );

      // Advance past the 2.2s banner dismiss timer before toggling back.
      await tester.pump(const Duration(seconds: 3));
      await tester.tap(find.byIcon(CupertinoIcons.check_mark_circled_solid));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 260));

      expect(find.text('标记为未观看: 3/3'), findsOneWidget);
      expect(find.text('E1:false'), findsOneWidget);
      expect(find.byIcon(CupertinoIcons.check_mark_circled), findsOneWidget);
      await tester.pump(const Duration(seconds: 3));
      expect(tester.takeException(), isNull);
    });
  });
}
