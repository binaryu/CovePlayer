import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/cupertino.dart';

import '../../app/cove_cupertino_design.dart';
import '../../core/storage/app_preferences.dart';
import '../../ui/apple_home_card_button.dart';
import '../../ui/typography.dart';
import '../library/media_item.dart';
import '../library/media_server_repository.dart';
import '../library/tmdb_api.dart';
import '../servers/server.dart';
import 'cupertino_home_components.dart';
import 'cupertino_home_content_controller.dart';
import 'cupertino_public_home.dart';

class CupertinoHomeComponentPreview extends StatelessWidget {
  const CupertinoHomeComponentPreview({
    super.key,
    required this.component,
    required this.snapshot,
    this.preferences,
    this.onOpen,
    this.onOpenLibrary,
    this.onOpenTmdb,
  });

  final CupertinoHomeComponentConfiguration component;
  final CupertinoHomeContentSnapshot? snapshot;
  final AppPreferences? preferences;
  final void Function(Server server, MediaItem item)? onOpen;
  final void Function(Server server, MediaItem library)? onOpenLibrary;
  final ValueChanged<TmdbDiscoveryItem>? onOpenTmdb;

  @override
  Widget build(BuildContext context) {
    if (component.hidden) return _status(context, '此组件已隐藏');
    final value = snapshot;
    if (value == null || (value.isWaiting && !value.hasData)) {
      return const SizedBox(
        height: 116,
        child: Center(child: CupertinoActivityIndicator()),
      );
    }
    if (value.error != null) {
      return _status(
        context,
        value.error is TmdbApiException &&
                (value.error as TmdbApiException).message == 'TMDB 未配置'
            ? '请先配置 TMDB 访问令牌'
            : '内容加载失败',
      );
    }
    if (!value.hasData) return _status(context, '当前条件没有内容');
    if (value.statistics != null) {
      return _statistics(context, value.statistics!);
    }

    if (value.mediaItems.isNotEmpty) {
      final items = _arrangeLibraries(value.server!, value.mediaItems);
      if (items.isEmpty) return _status(context, '未选择可见媒体库');
      return _mediaView(context, value.server!, items);
    }
    return _tmdbView(context, value.tmdbItems);
  }

  List<MediaItem> _arrangeLibraries(Server server, List<MediaItem> items) {
    if (component.dataSource.serverSource !=
        CupertinoHomeComponentSource.libraries) {
      return items;
    }
    final configuredIds = component.libraryIds;
    if (configuredIds == null) {
      return server.arrangeLibraries(items, (library) => library.id);
    }
    final byId = {for (final item in items) item.id: item};
    return [
      for (final id in configuredIds)
        if (byId[id] != null) byId[id]!,
    ];
  }

  Widget _mediaView(
    BuildContext context,
    Server server,
    List<MediaItem> items,
  ) => switch (component.view) {
    CupertinoHomeComponentView.hero => _mediaRail(
      context,
      server,
      items,
      hero: true,
    ),
    CupertinoHomeComponentView.landscape => _mediaRail(
      context,
      server,
      items,
      landscape: true,
    ),
    CupertinoHomeComponentView.poster => _mediaRail(context, server, items),
    CupertinoHomeComponentView.libraries => CoveCupertinoLibraryRail(
      server: server,
      libraries: items,
      onOpen: onOpenLibrary == null
          ? null
          : (library) => onOpenLibrary!(server, library),
      scale: _scale,
      showTitle: component.showTitle,
      showRank: component.showRank,
    ),
    CupertinoHomeComponentView.sideInfo => _sideInfo(
      context,
      items.length,
      (index) => items[index].name,
      (index) => items[index].overview,
      (index) => CoveCupertinoMediaImage(server: server, item: items[index]),
      (index) => onOpen?.call(server, items[index]),
    ),
    CupertinoHomeComponentView.topInfo => _topInfo(
      context,
      items.length,
      (index) => items[index].name,
      (index) => component.showYear ? items[index].year?.toString() : null,
      (index) => component.showRating ? items[index].rating : null,
      (index) => items[index].overview,
      (index) => CoveCupertinoMediaImage(
        server: server,
        item: items[index],
        landscape: true,
      ),
      (index) => onOpen?.call(server, items[index]),
    ),
    CupertinoHomeComponentView.stack => _stack(
      context,
      items.take(8).length,
      (index) => items[index].name,
      (index) => component.showYear ? items[index].year?.toString() : null,
      (index) => component.showRating ? items[index].rating : null,
      (index) => CoveCupertinoMediaImage(
        server: server,
        item: items[index],
        landscape: true,
      ),
      (index) => onOpen?.call(server, items[index]),
    ),
    CupertinoHomeComponentView.posterStack => _posterStack(
      context,
      items.length,
      (index) => items[index].name,
      (index) => component.showYear ? items[index].year?.toString() : null,
      (index) => component.showRating ? items[index].rating : null,
      (index) => CoveCupertinoMediaImage(server: server, item: items[index]),
      (index) => onOpen?.call(server, items[index]),
    ),
    CupertinoHomeComponentView.playlist => _playlist(
      context,
      items.length,
      (index) => items[index].name,
      (index) => items[index].overview,
      (index) => CoveCupertinoMediaImage(
        server: server,
        item: items[index],
        landscape: true,
      ),
      (index) => onOpen?.call(server, items[index]),
      (index) => _mediaRail(context, server, items.skip(1).toList()),
    ),
    CupertinoHomeComponentView.libraries ||
    CupertinoHomeComponentView.statistics => const SizedBox.shrink(),
  };

  Widget _tmdbView(
    BuildContext context,
    List<TmdbDiscoveryItem> items,
  ) => switch (component.view) {
    CupertinoHomeComponentView.hero => _tmdbRail(context, items, hero: true),
    CupertinoHomeComponentView.landscape => _tmdbRail(
      context,
      items,
      landscape: true,
    ),
    CupertinoHomeComponentView.poster ||
    CupertinoHomeComponentView.libraries => _tmdbRail(context, items),
    CupertinoHomeComponentView.sideInfo => _sideInfo(
      context,
      items.length,
      (index) => items[index].title,
      (index) => items[index].overview,
      (index) =>
          CupertinoPublicImage(item: items[index], preferences: preferences),
      (index) => onOpenTmdb?.call(items[index]),
    ),
    CupertinoHomeComponentView.topInfo => _topInfo(
      context,
      items.length,
      (index) => items[index].title,
      (index) =>
          component.showYear ? items[index].date?.split('-').first : null,
      (index) => component.showRating ? items[index].rating : null,
      (index) => items[index].overview,
      (index) => _tmdbLandscape(items[index]),
      (index) => onOpenTmdb?.call(items[index]),
    ),
    CupertinoHomeComponentView.stack => _stack(
      context,
      items.take(8).length,
      (index) => items[index].title,
      (index) =>
          component.showYear ? items[index].date?.split('-').first : null,
      (index) => component.showRating ? items[index].rating : null,
      (index) => _tmdbLandscape(items[index]),
      (index) => onOpenTmdb?.call(items[index]),
    ),
    CupertinoHomeComponentView.posterStack => _posterStack(
      context,
      items.length,
      (index) => items[index].title,
      (index) =>
          component.showYear ? items[index].date?.split('-').first : null,
      (index) => component.showRating ? items[index].rating : null,
      (index) =>
          CupertinoPublicImage(item: items[index], preferences: preferences),
      (index) => onOpenTmdb?.call(items[index]),
    ),
    CupertinoHomeComponentView.playlist => _playlist(
      context,
      items.length,
      (index) => items[index].title,
      (index) => items[index].overview,
      (index) => _tmdbLandscape(items[index]),
      (index) => onOpenTmdb?.call(items[index]),
      (index) => _tmdbRail(context, items.skip(1).toList()),
    ),
    CupertinoHomeComponentView.libraries ||
    CupertinoHomeComponentView.statistics => const SizedBox.shrink(),
  };

  Widget _topInfo(
    BuildContext context,
    int count,
    String Function(int) title,
    String? Function(int) year,
    double? Function(int) rating,
    String? Function(int) overview,
    Widget Function(int) image,
    void Function(int) onTap,
  ) => SizedBox(
    height: 292 * _scale,
    child: ListView.separated(
      scrollDirection: Axis.horizontal,
      itemCount: count,
      separatorBuilder: (_, _) => const SizedBox(width: 12),
      itemBuilder: (context, index) => SizedBox(
        width: 310 * _scale,
        child: AppleScopedCardButton(
          padding: EdgeInsets.zero,
          onPressed: () => onTap(index),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                height: 174 * _scale,
                width: double.infinity,
                child: image(index),
              ),
              const SizedBox(height: 9),
              if (component.showTitle)
                Text(
                  title(index),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: CoveTextStyle.subheadline
                      .of(context, emphasized: true)
                      .copyWith(color: CupertinoColors.label.resolveFrom(context)),
                ),
              _metadata(context, year: year(index), rating: rating(index)),
              const SizedBox(height: 5),
              Text(
                overview(index)?.trim().isNotEmpty == true
                    ? overview(index)!
                    : '暂无简介',
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: CoveCupertinoTypography.metadata(context),
              ),
            ],
          ),
        ),
      ),
    ),
  );

  Widget _posterStack(
    BuildContext context,
    int count,
    String Function(int) title,
    String? Function(int) year,
    double? Function(int) rating,
    Widget Function(int) image,
    void Function(int) onTap,
  ) => SizedBox(
    height: 256 * _scale,
    child: ListView.separated(
      scrollDirection: Axis.horizontal,
      itemCount: count,
      separatorBuilder: (_, _) => const SizedBox(width: 10),
      itemBuilder: (context, index) => SizedBox(
        width: 132 * _scale,
        child: AppleScopedCardButton(
          padding: EdgeInsets.zero,
          onPressed: () => onTap(index),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: SizedBox(width: double.infinity, child: image(index)),
              ),
              if (component.showTitle) ...[
                const SizedBox(height: 6),
                Text(
                  title(index),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: CoveTextStyle.footnote
                      .of(context, emphasized: true)
                      .copyWith(color: CupertinoColors.label.resolveFrom(context)),
                ),
              ],
              _metadata(context, year: year(index), rating: rating(index)),
            ],
          ),
        ),
      ),
    ),
  );

  Widget _playlist(
    BuildContext context,
    int count,
    String Function(int) title,
    String? Function(int) overview,
    Widget Function(int) image,
    void Function(int) onTap,
    Widget Function(int) remainingRail,
  ) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      if (count > 0)
        AppleScopedCardButton(
          padding: EdgeInsets.zero,
          onPressed: () => onTap(0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                height: 190 * _scale,
                width: double.infinity,
                child: image(0),
              ),
              if (component.showTitle) ...[
                const SizedBox(height: 8),
                Text(
                  title(0),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: CupertinoColors.label.resolveFrom(context),
                  ),
                ),
              ],
              Text(
                overview(0)?.trim().isNotEmpty == true ? overview(0)! : '暂无简介',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: CoveCupertinoTypography.metadata(context),
              ),
            ],
          ),
        ),
      if (count > 1) ...[const SizedBox(height: 8), remainingRail(count - 1)],
    ],
  );

  Widget _statistics(BuildContext context, ServerLibrarySummary summary) =>
      SizedBox(
        height: 110,
        child: Row(
          children: [
            _statistic(context, summary.movies, '电影'),
            _statistic(context, summary.series, '节目'),
            _statistic(context, summary.episodes, '集数'),
          ],
        ),
      );

  Widget _statistic(BuildContext context, int value, String label) => Expanded(
    child: Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Text(
          '$value',
          style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 5),
        Text(label, style: CoveCupertinoTypography.metadata(context)),
      ],
    ),
  );

  double get _scale => switch (component.cardSize) {
    CupertinoHomeCardSize.small => .82,
    CupertinoHomeCardSize.medium => 1,
    CupertinoHomeCardSize.large => 1.2,
  };

  Widget _mediaRail(
    BuildContext context,
    Server server,
    List<MediaItem> items, {
    bool landscape = false,
    bool hero = false,
  }) {
    final resume =
        component.dataSource.serverSource ==
        CupertinoHomeComponentSource.resume;
    return _rail(
      context,
      items.length,
      (index) => items[index].seriesName ?? items[index].name,
      (index) => component.showYear ? items[index].year?.toString() : null,
      (index) => component.showRating ? items[index].rating : null,
      (index) => resume && landscape
          ? CoveCupertinoResumeArtwork(server: server, item: items[index])
          : CoveCupertinoMediaImage(
              server: server,
              item: items[index],
              landscape: landscape || hero,
            ),
      (index) => onOpen?.call(server, items[index]),
      landscape: landscape,
      hero: hero,
      resume: resume && landscape,
      metadataAt: (index) => coveCupertinoServerRailMetadata(
        items[index],
        resume: resume,
        landscape: landscape,
        showYear: component.showYear,
        showRating: component.showRating,
      ),
    );
  }

  Widget _tmdbRail(
    BuildContext context,
    List<TmdbDiscoveryItem> items, {
    bool landscape = false,
    bool hero = false,
  }) => _rail(
    context,
    items.length,
    (index) => items[index].title,
    (index) => component.showYear ? items[index].date?.split('-').first : null,
    (index) => component.showRating ? items[index].rating : null,
    (index) => landscape || hero
        ? _tmdbLandscape(items[index])
        : CupertinoPublicImage(item: items[index], preferences: preferences),
    (index) => onOpenTmdb?.call(items[index]),
    landscape: landscape,
    hero: hero,
  );

  Widget _rail(
    BuildContext context,
    int count,
    String Function(int) title,
    String? Function(int) year,
    double? Function(int) rating,
    Widget Function(int) image,
    void Function(int) onTap, {
    required bool landscape,
    required bool hero,
    bool resume = false,
    String Function(int)? metadataAt,
  }) => CoveCupertinoContentRail(
    count: count,
    titleAt: title,
    metadataAt:
        metadataAt ??
        (index) => [
          if (year(index)?.isNotEmpty == true) year(index)!,
          if (rating(index) != null) '★ ${rating(index)!.toStringAsFixed(1)}',
        ].join(' · '),
    imageAt: image,
    onOpen: onTap,
    landscape: landscape,
    resume: resume,
    hero: hero,
    scale: _scale,
    showTitle: component.showTitle,
    showRank: component.showRank,
  );

  Widget _sideInfo(
    BuildContext context,
    int count,
    String Function(int) title,
    String? Function(int) overview,
    Widget Function(int) image,
    void Function(int) onTap,
  ) {
    final height = 154.0 * _scale;
    return SizedBox(
      height: height,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: count,
        separatorBuilder: (_, _) => const SizedBox(width: 12),
        itemBuilder: (context, index) => SizedBox(
          width: 310 * _scale,
          child: AppleScopedCardButton(
            padding: EdgeInsets.zero,
            onPressed: () => onTap(index),
            child: Row(
              children: [
                SizedBox(
                  width: height * .64,
                  height: height,
                  child: image(index),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (component.showRank)
                        Text(
                          '#${index + 1}',
                          style: TextStyle(
                            color: CupertinoColors.secondaryLabel.resolveFrom(
                              context,
                            ),
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      if (component.showTitle)
                        Text(
                          title(index),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            color: CupertinoColors.label.resolveFrom(context),
                          ),
                        ),
                      const SizedBox(height: 6),
                      Text(
                        overview(index)?.trim().isNotEmpty == true
                            ? overview(index)!
                            : '暂无简介',
                        maxLines: 4,
                        overflow: TextOverflow.ellipsis,
                        style: CoveCupertinoTypography.metadata(context),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _stack(
    BuildContext context,
    int count,
    String Function(int) title,
    String? Function(int) year,
    double? Function(int) rating,
    Widget Function(int) image,
    void Function(int) onTap,
  ) => Column(
    children: [
      for (var index = 0; index < count; index++)
        AppleScopedCardButton(
          padding: const EdgeInsets.symmetric(vertical: 6),
          onPressed: () => onTap(index),
          child: Row(
            children: [
              SizedBox(width: 112, height: 68, child: image(index)),
              const SizedBox(width: 12),
              if (component.showRank)
                SizedBox(
                  width: 34,
                  child: Text(
                    '${index + 1}',
                    style: TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w700,
                      color: CupertinoColors.label.resolveFrom(context),
                    ),
                  ),
                ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (component.showTitle)
                      Text(
                        title(index),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontWeight: FontWeight.w600,
                          color: CupertinoColors.label.resolveFrom(context),
                        ),
                      ),
                    _metadata(
                      context,
                      year: year(index),
                      rating: rating(index),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
    ],
  );

  Widget _tmdbLandscape(TmdbDiscoveryItem item) {
    final path = item.backdropPath ?? item.posterPath;
    return ClipRSuperellipse(
      borderRadius: BorderRadius.circular(8),
      child: path == null
          ? CupertinoPublicImage(item: item, preferences: preferences)
          : CachedNetworkImage(
              imageUrl: tmdbImageUrl(
                path,
                size: 'w780',
                preferences: preferences,
              )!,
              fit: BoxFit.cover,
              placeholder: (_, _) =>
                  CupertinoPublicImage(item: item, preferences: preferences),
              errorWidget: (_, _, _) =>
                  CupertinoPublicImage(item: item, preferences: preferences),
            ),
    );
  }

  Widget _metadata(BuildContext context, {String? year, double? rating}) {
    final values = [
      if (year != null && year.isNotEmpty) year,
      if (rating != null) '★ ${rating.toStringAsFixed(1)}',
    ];
    return values.isEmpty
        ? const SizedBox.shrink()
        : Text(
            values.join(' · '),
            maxLines: 1,
            style: CoveCupertinoTypography.metadata(context),
          );
  }

  Widget _status(BuildContext context, String message) => SizedBox(
    height: 116,
    child: Center(
      child: Text(message, style: CoveCupertinoTypography.status(context)),
    ),
  );
}
