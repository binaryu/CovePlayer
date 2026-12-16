import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  final source = File(
    'lib/features/home/server_home_page.dart',
  ).readAsStringSync();

  test('Android phone recommendations use an immersive Hero branch', () {
    expect(source, contains('defaultTargetPlatform == TargetPlatform.android'));
    expect(source, contains('mediaQuery.orientation == Orientation.portrait'));
    expect(source, contains('mediaQuery.size.shortestSide < 600'));
    expect(source, contains('static const _mobileViewportFraction = 1.0;'));
    expect(source, contains('static const _mobileHeroAspectRatio = .66;'));
    expect(
      source,
      contains('(width / _mobileHeroAspectRatio).clamp(540.0, 700.0)'),
    );
    expect(
      source,
      contains('static const _autoAdvanceDelay = Duration(seconds: 7);'),
    );
    expect(
      source,
      contains(
        'static const _pageTransitionDuration = Duration(milliseconds: 520);',
      ),
    );
    expect(source, contains('Curves.easeInOutCubic'));
    expect(source, contains('mobileHero || fluentWindows ? .78 : .62'));
    expect(source, contains('!_activeArtworkReady'));
    expect(source, contains('imageBuilder: (_, provider)'));
    expect(source, contains('var _artworkGeneration = 0;'));
    expect(source, contains('generation != _artworkGeneration'));
    expect(source, contains('final generation = _artworkGeneration;'));
    expect(source, contains('_handleArtworkLoaded('));
    expect(source, contains('_handleArtworkProvider('));
    expect(source, contains('required this.onArtworkLoaded'));
    expect(source, contains('animation: _pageController'));
    expect(
      source,
      contains('_extractArtworkColor(index, provider, generation)'),
    );
    expect(source, contains('widget.onArtworkColorChanged(null);'));
    expect(source, contains('SystemUiMode.edgeToEdge'));
    expect(source, contains('extendBodyBehindAppBar: immersiveHero'));
    expect(source, contains('class _AndroidFeaturedMedia'));
    expect(source, contains('item.primaryImageTag?.trim().isNotEmpty == true'));
    expect(source, contains('item.primaryImageAspectRatio'));
    expect(source, contains('MediaImageRequest.logo('));
    expect(source, contains('item.rating'));
    expect(source, contains('item.officialRating'));
    expect(source, contains('item.genres'));
    expect(source, contains('item.overview?.trim()'));
    expect(source, contains('alignment: Alignment.bottomCenter'));
    expect(source, contains('filterQuality: FilterQuality.high'));
    expect(source, contains('maxLines: 2'));
  });

  test('wide layouts keep the existing card and navigation controls', () {
    expect(source, contains('isWide && widget.items.length > 1'));
    expect(source, contains('_FeaturedMedia('));
    expect(source, contains('final windows = isWindowsDesktop;'));
    expect(source, contains('_desktopViewportFraction = .92'));
  });

  test('Android continue watching rail uses landscape episode cards', () {
    expect(source, contains('defaultTargetPlatform == TargetPlatform.android'));
    expect(
      source,
      contains(
        'landscape:\n                isWindowsDesktop ||\n                defaultTargetPlatform == TargetPlatform.android,',
      ),
    );
    expect(source, contains('showProgress: true'));
  });
}
