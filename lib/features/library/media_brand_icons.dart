import 'package:flutter/cupertino.dart';
import 'package:flutter_svg/flutter_svg.dart';

/// Maps a provider key or external URI to a canonical brand key when supported.
String normalizeMediaBrandKey(String providerKey, {Uri? uri}) {
  final normalized = providerKey.trim().toLowerCase();
  switch (normalized) {
    case 'tmdb':
    case 'moviedb':
    case 'themoviedb':
      return 'tmdb';
    case 'imdb':
      return 'imdb';
    case 'douban':
      return 'douban';
    case 'tvdb':
    case 'thetvdb':
      return 'tvdb';
    case 'trakt':
      return 'trakt';
    case 'letterboxd':
      return 'letterboxd';
    case 'rottentomatoes':
    case 'rotten_tomatoes':
    case 'rt':
      return 'rottentomatoes';
  }
  final host = uri?.host.trim().toLowerCase() ?? '';
  if (host.contains('themoviedb.org')) return 'tmdb';
  if (host.contains('imdb.com')) return 'imdb';
  if (host.contains('douban.com')) return 'douban';
  if (host.contains('thetvdb.com')) return 'tvdb';
  if (host.contains('trakt.tv')) return 'trakt';
  if (host.contains('letterboxd.com')) return 'letterboxd';
  if (host.contains('rottentomatoes.com')) return 'rottentomatoes';
  return 'unknown';
}

/// Returns the bundled official vector SVG asset path for [brandKey], or `null`
/// when no bundled asset exists.
String? mediaBrandAssetPath(String brandKey) => switch (brandKey) {
  'tmdb' => 'assets/images/ratings/tmdb.svg',
  'imdb' => 'assets/images/ratings/imdb.svg',
  'trakt' => 'assets/images/ratings/trakt.svg',
  'letterboxd' => 'assets/images/ratings/letterboxd.svg',
  'rottentomatoes' => 'assets/images/ratings/rottentomatoes.svg',
  'tvdb' => 'assets/images/ratings/tvdb.svg',
  'douban' => 'assets/images/ratings/douban.svg',
  _ => null,
};

/// Official brand logo loaded from bundled vector SVG assets.
class MediaBrandIcon extends StatelessWidget {
  const MediaBrandIcon({
    super.key,
    required this.providerKey,
    this.uri,
    this.size = 16,
  });

  final String providerKey;
  final Uri? uri;
  final double size;

  @override
  Widget build(BuildContext context) {
    final brand = normalizeMediaBrandKey(providerKey, uri: uri);
    final assetPath = mediaBrandAssetPath(brand);
    if (assetPath == null) {
      return SizedBox.square(
        dimension: size,
        child: Center(
          child: Icon(
            CupertinoIcons.star_fill,
            size: size * 0.85,
            color: CupertinoColors.secondaryLabel.resolveFrom(context),
          ),
        ),
      );
    }
    final width = switch (brand) {
      'imdb' => size * (512 / 260),
      'tmdb' => size * (512 / 372),
      _ => size,
    };
    return SvgPicture.asset(
      assetPath,
      width: width,
      height: size,
      fit: BoxFit.contain,
    );
  }
}
