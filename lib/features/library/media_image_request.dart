import '../../core/storage/app_preferences.dart';
import '../servers/server.dart';
import 'media_item.dart';

enum MediaImageRole { poster, episode, detailHero, featuredHero, logo }

class MediaImageRequest {
  const MediaImageRequest({
    required this.uri,
    required this.headers,
    required this.cacheKey,
  });

  final Uri uri;
  final Map<String, String> headers;
  final String cacheKey;

  static String _baseUrl(Server server, MediaItem item) {
    final base = item.imageBaseUrl?.trim();
    return base == null || base.isEmpty ? server.url : base;
  }

  static MediaImageRequest backdrop(
    Server server,
    MediaItem item, {
    required MediaImageRole role,
    required ImageQuality quality,
  }) => backdropForId(
    server,
    itemId: item.id,
    backdropImageTag: item.backdropImageTag!,
    imageBaseUrl: item.imageBaseUrl,
    role: role,
    quality: quality,
  );

  static MediaImageRequest backdropForId(
    Server server, {
    required String itemId,
    required String backdropImageTag,
    String? imageBaseUrl,
    required MediaImageRole role,
    required ImageQuality quality,
  }) {
    final height = imageHeightFor(role, quality);
    final base = imageBaseUrl?.trim().isNotEmpty == true
        ? imageBaseUrl!.trim()
        : server.url;
    return MediaImageRequest(
      uri: Uri.parse(
        '$base/Items/$itemId/Images/Backdrop/0',
      ).replace(queryParameters: {
        'maxHeight': '$height',
        'tag': backdropImageTag,
      }),
      headers: mediaServerAuthorizationHeaders(server),
      cacheKey:
          'v2|server:${Uri.encodeComponent(server.id)}|base:${Uri.encodeComponent(base)}|item:${Uri.encodeComponent(itemId)}|type:Backdrop|tag:${Uri.encodeComponent(backdropImageTag)}|h:$height',
    );
  }

  static MediaImageRequest bestAvailable(
    Server server,
    MediaItem item, {
    required bool landscape,
    required MediaImageRole role,
    required ImageQuality quality,
  }) {
    final backdropTag = item.backdropImageTag?.trim();
    if (landscape && backdropTag?.isNotEmpty == true) {
      return backdrop(server, item, role: role, quality: quality);
    }

    final parentBackdropId = item.parentBackdropItemId?.trim();
    final parentBackdropTag = item.parentBackdropImageTag?.trim();
    if (landscape &&
        parentBackdropId?.isNotEmpty == true &&
        parentBackdropTag?.isNotEmpty == true) {
      return backdropForId(
        server,
        itemId: parentBackdropId!,
        backdropImageTag: parentBackdropTag!,
        imageBaseUrl: item.imageBaseUrl,
        role: role,
        quality: quality,
      );
    }

    final primaryTag = item.primaryImageTag?.trim();
    if (primaryTag?.isNotEmpty == true) {
      return primary(server, item, role: role, quality: quality);
    }

    final seriesId = item.seriesId?.trim();
    final seriesPrimaryTag = item.seriesPrimaryImageTag?.trim();
    if (seriesId?.isNotEmpty == true && seriesPrimaryTag?.isNotEmpty == true) {
      return primaryForId(
        server,
        itemId: seriesId!,
        primaryImageTag: seriesPrimaryTag,
        imageBaseUrl: item.imageBaseUrl,
        role: role,
        quality: quality,
      );
    }

    return primary(server, item, role: role, quality: quality);
  }

  /// Prioritized 16:9 still candidates for an Episode card:
  /// 1) Episode Primary thumb (when advertised)
  /// 2) Episode Backdrop
  /// 3) Parent / Series Backdrop (eliminates blank gray boxes when servers lack per-episode stills)
  /// 4) Series Primary or untagged Episode Primary fallback
  static List<MediaImageRequest> episodeCandidates(
    Server server,
    MediaItem item, {
    required ImageQuality quality,
    MediaItem? fallbackSeries,
  }) {
    final requests = <MediaImageRequest>[];
    void add(MediaImageRequest request) {
      if (requests.every((candidate) => candidate.cacheKey != request.cacheKey)) {
        requests.add(request);
      }
    }

    if (item.primaryImageTag?.trim().isNotEmpty == true) {
      add(primary(server, item, role: MediaImageRole.episode, quality: quality));
    }
    if (item.backdropImageTag?.trim().isNotEmpty == true) {
      add(
        backdrop(server, item, role: MediaImageRole.episode, quality: quality),
      );
    }
    if (item.parentBackdropItemId?.trim().isNotEmpty == true &&
        item.parentBackdropImageTag?.trim().isNotEmpty == true) {
      add(
        backdropForId(
          server,
          itemId: item.parentBackdropItemId!.trim(),
          backdropImageTag: item.parentBackdropImageTag!.trim(),
          imageBaseUrl: item.imageBaseUrl,
          role: MediaImageRole.episode,
          quality: quality,
        ),
      );
    }
    if (fallbackSeries != null) {
      if (fallbackSeries.backdropImageTag?.trim().isNotEmpty == true) {
        add(
          backdrop(
            server,
            fallbackSeries,
            role: MediaImageRole.episode,
            quality: quality,
          ),
        );
      }
      if (fallbackSeries.parentBackdropItemId?.trim().isNotEmpty == true &&
          fallbackSeries.parentBackdropImageTag?.trim().isNotEmpty == true) {
        add(
          backdropForId(
            server,
            itemId: fallbackSeries.parentBackdropItemId!.trim(),
            backdropImageTag: fallbackSeries.parentBackdropImageTag!.trim(),
            imageBaseUrl: fallbackSeries.imageBaseUrl,
            role: MediaImageRole.episode,
            quality: quality,
          ),
        );
      }
    }
    if (item.seriesId?.trim().isNotEmpty == true &&
        item.seriesPrimaryImageTag?.trim().isNotEmpty == true) {
      add(
        primaryForId(
          server,
          itemId: item.seriesId!.trim(),
          primaryImageTag: item.seriesPrimaryImageTag!.trim(),
          imageBaseUrl: item.imageBaseUrl,
          role: MediaImageRole.episode,
          quality: quality,
        ),
      );
    }
    if (requests.isEmpty) {
      add(primary(server, item, role: MediaImageRole.episode, quality: quality));
    }
    return requests;
  }

  static MediaImageRequest primary(
    Server server,
    MediaItem item, {
    required MediaImageRole role,
    required ImageQuality quality,
  }) => primaryForId(
    server,
    itemId: item.id,
    primaryImageTag: item.primaryImageTag,
    imageBaseUrl: item.imageBaseUrl,
    role: role,
    quality: quality,
  );

  /// Builds a title-logo request only when the server advertised a Logo tag.
  /// Logo art is distinct from posters and backdrops, so it keeps a separate
  /// cache identity and never replaces the textual title when unavailable.
  static MediaImageRequest logo(
    Server server,
    MediaItem item, {
    required ImageQuality quality,
  }) {
    final tag = item.logoImageTag!;
    final height = imageHeightFor(MediaImageRole.logo, quality);
    return MediaImageRequest(
      uri: Uri.parse(
        '${_baseUrl(server, item)}/Items/${item.id}/Images/Logo',
      ).replace(queryParameters: {'maxHeight': '$height', 'tag': tag}),
      headers: mediaServerAuthorizationHeaders(server),
      cacheKey:
          'v2|server:${Uri.encodeComponent(server.id)}|base:${Uri.encodeComponent(_baseUrl(server, item))}|item:${Uri.encodeComponent(item.id)}|type:Logo|tag:${Uri.encodeComponent(tag)}|h:$height',
    );
  }

  /// Uses the same server/item/tag cache isolation for people and media.
  /// The identifier is opaque and must remain scoped to the supplied server.
  static MediaImageRequest primaryForId(
    Server server, {
    required String itemId,
    String? primaryImageTag,
    String? imageBaseUrl,
    required MediaImageRole role,
    required ImageQuality quality,
    int? maxHeight,
  }) {
    final height = maxHeight ?? imageHeightFor(role, quality);
    if (height <= 0) {
      throw ArgumentError.value(maxHeight, 'maxHeight', 'must be positive');
    }
    final tag = primaryImageTag ?? 'none';
    final base = imageBaseUrl?.trim().isNotEmpty == true
        ? imageBaseUrl!.trim()
        : server.url;
    return MediaImageRequest(
      uri: Uri.parse('$base/Items/$itemId/Images/Primary').replace(
        queryParameters: {'maxHeight': '$height', 'tag': ?primaryImageTag},
      ),
      headers: mediaServerAuthorizationHeaders(server),
      cacheKey:
          'v2|server:${Uri.encodeComponent(server.id)}|base:${Uri.encodeComponent(base)}|item:${Uri.encodeComponent(itemId)}|type:Primary|tag:${Uri.encodeComponent(tag)}|h:$height',
    );
  }
}

int imageHeightFor(MediaImageRole role, ImageQuality quality) {
  final standard = switch (role) {
    MediaImageRole.poster => 480,
    MediaImageRole.episode => 240,
    MediaImageRole.detailHero => 900,
    MediaImageRole.featuredHero => 1080,
    MediaImageRole.logo => 320,
  };
  final multiplier = switch (quality) {
    ImageQuality.dataSaver => .65,
    ImageQuality.standard => 1.0,
    ImageQuality.high => 1.35,
  };
  return (standard * multiplier).round();
}
