import 'dart:async';
import 'dart:math' as math;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app/artwork_average_color.dart';
import '../../app/cove_localizations.dart';
import '../../app/display_layout.dart';
import '../../core/cache/cove_image_cache_manager.dart';
import '../../core/storage/app_preferences.dart';
import '../../ui/color.dart';
import '../../ui/shape.dart';
import '../../ui/typography.dart';
import '../library/media_image_request.dart';
import '../library/cupertino_media_menu.dart';
import '../library/media_item.dart';
import '../library/media_server_repository.dart';
import '../servers/server.dart';
import 'apple_home_layout.dart';
import 'apple_home_source_control.dart';
import 'cupertino_home_page_management.dart' show CupertinoServerPageIcon;
import 'cupertino_library_controller.dart';
import 'home_artwork_palette.dart';

({MediaImageRequest backdrop, MediaImageRequest? poster}) appleServerHeroImages(
  BuildContext context,
  Server server,
  MediaItem item,
) {
  final quality = AppDisplayLayoutScope.imageQualityOf(context);
  final hasPoster =
      item.primaryImageTag?.trim().isNotEmpty == true ||
      (item.seriesId?.trim().isNotEmpty == true &&
          item.seriesPrimaryImageTag?.trim().isNotEmpty == true);
  final hasBackdrop =
      item.backdropImageTag?.trim().isNotEmpty == true ||
      (item.parentBackdropItemId?.trim().isNotEmpty == true &&
          item.parentBackdropImageTag?.trim().isNotEmpty == true);
  return (
    backdrop: MediaImageRequest.bestAvailable(
      server,
      item,
      landscape: true,
      role: MediaImageRole.featuredHero,
      quality: quality,
    ),
    poster:
        AppleHomeCanvas.usesPhoneLayout(context) &&
            (!AppleHomeCanvas.usesPortraitPhoneLayout(context) ||
                hasPoster ||
                !hasBackdrop)
        ? MediaImageRequest.bestAvailable(
            server,
            item,
            landscape: false,
            role: MediaImageRole.featuredHero,
            quality: quality,
          )
        : null,
  );
}

/// Material/Widgets rendering of the existing server-home snapshots.
/// This widget only formats supplied state and delegates every action to the
/// existing session, page manager, and route callbacks.
class AppleHomeScene extends StatelessWidget {
  const AppleHomeScene({
    super.key,
    required this.server,
    required this.sources,
    required this.featured,
    required this.showFeaturedCarousel,
    required this.resume,
    required this.latest,
    required this.libraries,
    required this.libraryPages,
    required this.refreshFailures,
    required this.libraryRefreshFailures,
    required this.showStatistics,
    required this.statistics,
    required this.statisticsLoading,
    required this.statisticsFailed,
    required this.featuredState,
    required this.resumeState,
    required this.latestState,
    required this.librariesState,
    required this.scrollController,
    required this.heroController,
    required this.activeHeroIndex,
    required this.backgroundColor,
    this.immersiveHeroBackground,
    required this.artworkBackground,
    required this.statusBarBackground,
    required this.onOpen,
    required this.onOpenLibrary,
    required this.onHeroImageProvider,
    required this.onHeroPageChanged,
    required this.onSelectSource,
    required this.onManageHome,
    this.phoneSourceControl,
    required this.onRefresh,
    required this.onRetrySection,
    required this.onRetryLibrary,
    required this.onRetryStatistics,
  });

  final Server server;
  final List<Server> sources;
  final List<MediaItem> featured;
  final bool showFeaturedCarousel;
  final List<MediaItem> resume;
  final List<MediaItem> latest;
  final List<MediaItem> libraries;
  final Map<String, AsyncSnapshot<MediaItemPage>> libraryPages;
  final Set<CupertinoMediaSection> refreshFailures;
  final Set<String> libraryRefreshFailures;
  final bool showStatistics;
  final List<(String, int)> statistics;
  final bool statisticsLoading;
  final bool statisticsFailed;
  final AsyncSnapshot<List<MediaItem>> featuredState;
  final AsyncSnapshot<List<MediaItem>> resumeState;
  final AsyncSnapshot<List<MediaItem>> latestState;
  final AsyncSnapshot<List<MediaItem>> librariesState;
  final ScrollController scrollController;
  final PageController heroController;
  final int activeHeroIndex;
  final Color backgroundColor;
  final Color? immersiveHeroBackground;
  final ImageProvider? artworkBackground;
  final Color statusBarBackground;
  final ValueChanged<MediaItem> onOpen;
  final ValueChanged<MediaItem> onOpenLibrary;
  final void Function(
    MediaItem item,
    MediaImageRequest request,
    ImageProvider provider,
  )
  onHeroImageProvider;
  final ValueChanged<int> onHeroPageChanged;
  final ValueChanged<Server> onSelectSource;
  final VoidCallback onManageHome;
  final Widget? phoneSourceControl;
  final Future<void> Function() onRefresh;
  final ValueChanged<CupertinoMediaSection> onRetrySection;
  final ValueChanged<MediaItem> onRetryLibrary;
  final VoidCallback onRetryStatistics;

  @override
  Widget build(BuildContext context) {
    final canvas = AppleHomeCanvas(
      background: backgroundColor,
      immersiveHeroBackground: immersiveHeroBackground,
      hero: !showFeaturedCarousel
          ? SizedBox(height: AppleHomeCanvas.sourceClearance(context))
          : featured.isNotEmpty
          ? _hero(context)
          : _heroState(context),
      statusBarBackground: showFeaturedCarousel && featured.isNotEmpty
          ? statusBarBackground
          : null,
      artworkBackground: artworkBackground,
      controller: scrollController,
      onRefresh: onRefresh,
      sourceControl:
          phoneSourceControl ??
          _SourceMenu(
            activeServer: server,
            sources: sources,
            onSelect: onSelectSource,
            onManageHome: onManageHome,
          ),
      slivers: [
        ..._leadingSlivers(),
        SliverToBoxAdapter(child: Builder(builder: _librarySection)),
        for (final library in libraries)
          SliverToBoxAdapter(
            child: Builder(
              builder: (context) => _libraryRail(context, library),
            ),
          ),
        SliverToBoxAdapter(
          child: Builder(
            builder: (context) => _section(
              context,
              title: '最近添加',
              section: CupertinoMediaSection.latest,
              state: latestState,
              items: latest,
              emptyMessage: '暂无最近添加的影片',
              landscape: false,
              action: onOpen,
            ),
          ),
        ),
        if (showStatistics)
          SliverToBoxAdapter(child: Builder(builder: _statistics)),
        const SliverToBoxAdapter(child: SizedBox(height: 128)),
      ],
    );
    if (AppleHomeCanvas.usesPhoneLayout(context)) return canvas;
    return AnimatedBuilder(
      animation: scrollController,
      builder: (context, child) {
        final position = scrollController.positions.firstOrNull;
        final offset = position != null && position.hasPixels
            ? position.pixels
            : 0.0;
        final scrolledPastHero =
            !showFeaturedCarousel || featured.isEmpty || offset > 180.0;
        final effectiveStatusBg = scrolledPastHero
            ? Theme.of(context).colorScheme.surface
            : statusBarBackground;
        return AnnotatedRegion<SystemUiOverlayStyle>(
          value: appleHomeOverlayStyle(effectiveStatusBg),
          child: child!,
        );
      },
      child: canvas,
    );
  }

  List<Widget> _leadingSlivers() {
    final heroRefreshFailure =
        showFeaturedCarousel &&
        refreshFailures.contains(CupertinoMediaSection.featured);
    Widget resumeSection(BuildContext context, double topPadding) => _section(
      context,
      title: '继续观看',
      section: CupertinoMediaSection.resume,
      state: resumeState,
      items: resume,
      landscape: true,
      action: onOpen,
      topPadding: topPadding,
    );
    return [
      if (heroRefreshFailure)
        SliverToBoxAdapter(
          child: Builder(
            builder: (context) => _refreshFailure(
              context,
              () => onRetrySection(CupertinoMediaSection.featured),
            ),
          ),
        ),
      if (resume.isNotEmpty ||
          resumeState.hasError ||
          refreshFailures.contains(CupertinoMediaSection.resume))
        SliverToBoxAdapter(
          child: Builder(
            builder: (context) => resumeSection(
              context,
              immersiveHeroBackground == null
                  ? 4
                  : AppleHomeCanvas.sectionTopPadding,
            ),
          ),
        ),
    ];
  }

  void _recordHeroArtwork(
    HomeArtworkPhase phase,
    MediaItem item,
    String requestIdentity,
    Uri requestUri,
  ) {
    if (featured.isEmpty ||
        featured[activeHeroIndex.clamp(0, featured.length - 1)].id != item.id) {
      return;
    }
    AppleHomeArtworkDiagnostics.record(
      phase: phase,
      role: 'featuredHero',
      requestIdentity: requestIdentity,
      requestUri: requestUri,
      hasBackdropTag: item.backdropImageTag?.trim().isNotEmpty == true,
      hasPrimaryTag: item.primaryImageTag?.trim().isNotEmpty == true,
      hasLogoTag: item.logoImageTag?.trim().isNotEmpty == true,
    );
  }

  Widget _heroArtworkFallback(BuildContext context, Color background) =>
      ColoredBox(
        color: immersiveHeroBackground == null
            ? appleHeroPlaceholderColor(context, background)
            : Colors.transparent,
        child: Center(
          child: Icon(
            Icons.movie_creation_outlined,
            size: 32,
            color: AppleHomeTypography.ink(background).withValues(alpha: .42),
          ),
        ),
      );

  Widget _hero(BuildContext context) {
    final quality = AppDisplayLayoutScope.imageQualityOf(context);
    final activeIndex = activeHeroIndex.clamp(0, featured.length - 1);
    final active = featured[activeIndex];
    final immersivePhone = immersiveHeroBackground != null;
    final background = immersiveHeroBackground ?? backgroundColor;
    return AppleHeroComposition(
      artworkTitle: active.name,
      background: background,
      statusBarBackground: statusBarBackground,
      immersivePhone: immersivePhone,
      onOpen: () => onOpen(active),
      title: Builder(
        builder: (context) => _titleArtwork(
          context,
          active,
          quality,
          appleHomeHeroForegroundBackground(context, background),
        ),
      ),
      metadata: _metadata(
        context,
        active,
        background,
        showRating: !immersivePhone,
      ),
      overview: active.overview,
      rating: immersivePhone
          ? AppleHeroRating(
              background: background,
              communityRating: active.rating,
              criticRating: active.criticRating,
              hasImdbId: active.imdbId != null,
            )
          : null,
      pageIndicators: featured.length > 1
          ? AppleHomePageIndicators(
              count: featured.length,
              activeIndex: activeIndex,
              background: background,
            )
          : null,
      artwork: PageView.builder(
        controller: heroController,
        allowImplicitScrolling: immersivePhone,
        itemCount: featured.length,
        onPageChanged: onHeroPageChanged,
        itemBuilder: (context, index) {
          final item = featured[index];
          final (:backdrop, :poster) = appleServerHeroImages(
            context,
            server,
            item,
          );
          final primary = immersivePhone ? poster ?? backdrop : backdrop;
          return Semantics(
            button: true,
            label: '打开 ${item.name}',
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => onOpen(item),
              child: appleHeroNetworkArtwork(
                url: backdrop.uri.toString(),
                headers: backdrop.headers,
                cacheKey: backdrop.cacheKey,
                posterUrl: poster?.uri.toString(),
                posterCacheKey: poster?.cacheKey,
                background: background,
                placeholder: _heroArtworkFallback(context, background),
                fadeInDuration: const Duration(milliseconds: 180),
                fadeOutDuration: Duration.zero,
                immersivePhone: immersivePhone,
                onImage: (_, provider) =>
                    onHeroImageProvider(item, primary, provider),
                onPhase: (phase, identity, url) =>
                    _recordHeroArtwork(phase, item, identity, Uri.parse(url)),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _titleArtwork(
    BuildContext context,
    MediaItem item,
    ImageQuality quality,
    Color background,
  ) {
    final style = AppleHomeTypography.title(context, background);
    if (item.logoImageTag?.trim().isNotEmpty != true) {
      AppleHomeArtworkDiagnostics.logoTagAbsent();
      return ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 640),
        child: _homeTextTitle(item.name, style),
      );
    }
    final request = MediaImageRequest.logo(server, item, quality: quality);
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 560),
      child: AppleHomeTitleArtwork(
        title: item.name,
        style: style,
        request: request,
        backgroundColor: background,
      ),
    );
  }

  Widget _metadata(
    BuildContext context,
    MediaItem item,
    Color background, {
    required bool showRating,
  }) {
    final genre =
        item.genres.firstOrNull ??
        switch (item.type) {
          'Movie' => context.l10n.text('电影'),
          'Series' => context.l10n.text('剧集'),
          _ => null,
        };
    return AppleHeroMetadata(
      background: background,
      rating: showRating ? item.rating : null,
      year: item.year == null ? null : '${item.year}',
      category: genre,
      classification: item.officialRating,
    );
  }

  String _loadFailure(Object? error, String fallback) {
    if (error is MediaServerException && error.statusCode != null) {
      return error.message;
    }
    return fallback;
  }

  Widget _heroState(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final busy =
        !featuredState.hasData &&
        !featuredState.hasError &&
        featuredState.connectionState != ConnectionState.done;
    final text = featuredState.hasError
        ? _loadFailure(featuredState.error, '推荐内容加载失败')
        : featuredState.hasData
        ? '暂无推荐内容'
        : '正在整理推荐内容';
    if (busy) {
      return AppleHeroSkeleton(background: backgroundColor, message: text);
    }
    if (AppleHomeCanvas.usesPhoneLayout(context) && !featuredState.hasError) {
      return SizedBox(height: AppleHomeCanvas.sourceClearance(context));
    }
    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        AppleHomeCanvas.sourceClearance(context) + 2,
        20,
        26,
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Flexible(
            child: Text(
              text,
              textAlign: TextAlign.center,
              style: CoveTextStyle.subheadline
                  .of(context)
                  .copyWith(color: scheme.onSurfaceVariant),
            ),
          ),
          if (featuredState.hasError)
            TextButton.icon(
              onPressed: () => onRetrySection(CupertinoMediaSection.featured),
              icon: const Icon(Icons.refresh_rounded, size: 18),
              label: Text(context.l10n.text('重试')),
            ),
        ],
      ),
    );
  }

  Widget _section(
    BuildContext context, {
    required String title,
    required CupertinoMediaSection section,
    required AsyncSnapshot<List<MediaItem>> state,
    required List<MediaItem> items,
    required bool landscape,
    required ValueChanged<MediaItem> action,
    String? emptyMessage,
    double topPadding = 14,
  }) {
    final content = _sectionContent(
      context,
      section: section,
      state: state,
      items: items,
      emptyMessage: emptyMessage,
      loadingPlaceholder: AppleHomeRailSkeleton(landscape: landscape),
    );
    return Padding(
      padding: EdgeInsets.only(top: topPadding),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Text(
              context.l10n.text(title),
              style: AppleHomeTypography.section(context),
            ),
          ),
          const SizedBox(height: 10),
          if (refreshFailures.contains(section))
            _refreshFailure(context, () => onRetrySection(section)),
          items.isNotEmpty
              ? _HomeRail(
                  items: items,
                  server: server,
                  landscape: landscape,
                  onOpen: action,
                  resume: section == CupertinoMediaSection.resume,
                  onChanged: () => onRetrySection(section),
                  emptyOrLoading: content,
                )
              : content,
        ],
      ),
    );
  }

  Widget _statistics(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final Widget content;
    if (statistics.isNotEmpty) {
      content = Row(
        children: [
          for (final entry in statistics)
            Expanded(
              child: Column(
                children: [
                  Text(
                    context.l10n.text(entry.$1),
                    style: CoveTextStyle.caption1
                        .of(context)
                        .copyWith(color: scheme.onSurfaceVariant),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${entry.$2}',
                    style: CoveTextStyle.title3
                        .of(context, emphasized: true)
                        .copyWith(
                          color: scheme.onSurface,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                  ),
                ],
              ),
            ),
        ],
      );
    } else if (statisticsLoading || !statisticsFailed) {
      content = const Center(
        child: SizedBox.square(
          dimension: 18,
          child: CircularProgressIndicator.adaptive(strokeWidth: 2),
        ),
      );
    } else {
      content = Row(
        children: [
          Expanded(
            child: Text(
              '暂时无法读取媒体库统计',
              style: CoveTextStyle.footnote
                  .of(context)
                  .copyWith(color: scheme.onSurfaceVariant),
            ),
          ),
          TextButton.icon(
            onPressed: onRetryStatistics,
            icon: const Icon(Icons.refresh_rounded, size: 18),
            label: Text(context.l10n.text('重试')),
          ),
        ],
      );
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 18),
      child: content,
    );
  }

  Widget _librarySection(BuildContext context) {
    final state = librariesState;
    final message = _sectionContent(
      context,
      section: CupertinoMediaSection.libraries,
      state: state,
      items: libraries,
      emptyMessage: '当前服务器没有可浏览的媒体库',
      loadingPlaceholder: const AppleHomeRailSkeleton(library: true),
    );
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Text(
              context.l10n.text('我的媒体'),
              style: AppleHomeTypography.section(context),
            ),
          ),
          const SizedBox(height: 10),
          if (refreshFailures.contains(CupertinoMediaSection.libraries))
            _refreshFailure(
              context,
              () => onRetrySection(CupertinoMediaSection.libraries),
            ),
          if (libraries.isEmpty)
            message
          else
            SizedBox(
              height:
                  108 + 8 + AppleHomeTypography.cardLabelHeight(context) + 12,
              child: ListView.separated(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                scrollDirection: Axis.horizontal,
                itemCount: libraries.length,
                separatorBuilder: (_, _) => const SizedBox(width: 12),
                itemBuilder: (context, index) {
                  final library = libraries[index];
                  return _LibraryCard(
                    server: server,
                    library: library,
                    total: libraryPages[library.id]?.data?.total,
                    onTap: () => onOpenLibrary(library),
                  );
                },
              ),
            ),
        ],
      ),
    );
  }

  Widget _libraryRail(BuildContext context, MediaItem library) {
    final state = libraryPages[library.id];
    final page = state?.data;
    final items = page?.items ?? const <MediaItem>[];
    final Widget content;
    if (state == null ||
        (!state.hasData &&
            !state.hasError &&
            state.connectionState != ConnectionState.done)) {
      content = const AppleHomeRailSkeleton(landscape: false);
    } else if (state.hasError && items.isEmpty) {
      content = Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20),
        child: Row(
          children: [
            Expanded(
              child: Text(
                _loadFailure(state.error, context.l10n.text('此区块加载失败，请检查服务器连接')),
                style: CoveTextStyle.footnote
                    .of(context)
                    .copyWith(color: Theme.of(context).colorScheme.error),
              ),
            ),
            TextButton.icon(
              onPressed: () => onRetryLibrary(library),
              icon: const Icon(Icons.refresh_rounded, size: 18),
              label: Text(context.l10n.text('重试')),
            ),
          ],
        ),
      );
    } else if (items.isEmpty) {
      content = Padding(
        padding: const EdgeInsets.fromLTRB(20, 2, 20, 12),
        child: Text(
          context.l10n.text('当前媒体库暂无内容'),
          style: CoveTextStyle.footnote
              .of(context)
              .copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
        ),
      );
    } else {
      content = _HomeRail(
        items: items,
        server: server,
        landscape: false,
        onOpen: onOpen,
        onChanged: () => onRetryLibrary(library),
        emptyOrLoading: const SizedBox.shrink(),
      );
    }
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(left: 20, right: 12),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    library.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppleHomeTypography.section(context),
                  ),
                ),
                if (page != null)
                  Text(
                    '${page.total}',
                    style: CoveTextStyle.caption1
                        .of(context)
                        .copyWith(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                  ),
                IconButton(
                  tooltip: context.l10n.text('打开媒体库'),
                  onPressed: () => onOpenLibrary(library),
                  icon: const Icon(Icons.chevron_right_rounded),
                ),
              ],
            ),
          ),
          if (libraryRefreshFailures.contains(library.id))
            _refreshFailure(context, () => onRetryLibrary(library)),
          content,
        ],
      ),
    );
  }

  Widget _refreshFailure(BuildContext context, VoidCallback onRetry) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 20),
    child: Row(
      children: [
        Expanded(
          child: Text(
            context.l10n.text('刷新失败，请重试'),
            style: CoveTextStyle.footnote
                .of(context)
                .copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
          ),
        ),
        TextButton.icon(
          onPressed: onRetry,
          icon: const Icon(Icons.refresh_rounded, size: 18),
          label: Text(context.l10n.text('重试')),
        ),
      ],
    ),
  );

  Widget _sectionContent(
    BuildContext context, {
    required CupertinoMediaSection section,
    required AsyncSnapshot<List<MediaItem>> state,
    required List<MediaItem> items,
    required String? emptyMessage,
    required Widget loadingPlaceholder,
  }) {
    final scheme = Theme.of(context).colorScheme;
    if (state.hasError && items.isEmpty) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(20, 2, 20, 12),
        child: Row(
          children: [
            Expanded(
              child: Text(
                _loadFailure(state.error, context.l10n.text('此区块加载失败，请检查服务器连接')),
                style: CoveTextStyle.footnote
                    .of(context)
                    .copyWith(color: scheme.error),
              ),
            ),
            TextButton.icon(
              onPressed: () => onRetrySection(section),
              icon: const Icon(Icons.refresh_rounded, size: 18),
              label: Text(context.l10n.text('重试')),
            ),
          ],
        ),
      );
    }
    if (!state.hasData &&
        items.isEmpty &&
        state.connectionState != ConnectionState.done) {
      return loadingPlaceholder;
    }
    if (items.isEmpty && emptyMessage != null) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(20, 2, 20, 12),
        child: Text(
          context.l10n.text(emptyMessage),
          style: CoveTextStyle.footnote
              .of(context)
              .copyWith(color: scheme.onSurfaceVariant),
        ),
      );
    }
    return const SizedBox.shrink();
  }
}

/// Keeps a provided title logo only when its sampled pixels contrast with the
/// actual Hero surface; otherwise keeps the same title slot and uses text.
Widget _homeTextTitle(String name, TextStyle style) => LayoutBuilder(
  builder: (context, constraints) {
    final painter = TextPainter(
      text: TextSpan(
        text: name,
        style: DefaultTextStyle.of(context).style.merge(style),
      ),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: 2,
    )..layout();
    final width = painter.width;
    var maxWidth = constraints.maxWidth;
    if (width > maxWidth && width < maxWidth * 1.3) {
      painter.layout(maxWidth: width * .66);
      if (!painter.didExceedMaxLines) maxWidth = width * .66;
    }
    painter.dispose();
    return ConstrainedBox(
      constraints: BoxConstraints(maxWidth: maxWidth),
      child: Text(
        name,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        textAlign: TextAlign.center,
        style: style,
      ),
    );
  },
);

class AppleHomeTitleArtwork extends StatefulWidget {
  const AppleHomeTitleArtwork({
    super.key,
    required this.title,
    required this.style,
    required this.request,
    required this.backgroundColor,
    this.minimumHeight = 62,
  });

  final String title;
  final TextStyle style;
  final MediaImageRequest request;
  final Color backgroundColor;
  final double minimumHeight;

  @override
  State<AppleHomeTitleArtwork> createState() => AppleHomeTitleArtworkState();
}

class AppleHomeTitleArtworkState extends State<AppleHomeTitleArtwork> {
  String? _checkedKey;
  String? _pendingKey;
  bool? _logoReadable;

  String get _identity =>
      '${widget.request.cacheKey}|${widget.backgroundColor.toARGB32()}';

  @override
  void didUpdateWidget(AppleHomeTitleArtwork oldWidget) {
    super.didUpdateWidget(oldWidget);
    final oldIdentity =
        '${oldWidget.request.cacheKey}|${oldWidget.backgroundColor.toARGB32()}';
    if (oldIdentity != _identity) {
      _checkedKey = null;
      _pendingKey = null;
      _logoReadable = null;
    }
  }

  void _checkContrast(String key, ImageProvider provider) {
    if (_checkedKey == key || _pendingKey == key) return;
    _pendingKey = key;
    unawaited(() async {
      var readable = false;
      try {
        final logoColor = await artworkAverageColor(provider);
        readable = _contrastRatio(logoColor, widget.backgroundColor) >= 3;
      } on Object {
        // If logo pixels cannot be inspected, the text title is the safe path.
      }
      if (!mounted || key != _identity) return;
      if (!readable) _recordLogoPhase(HomeArtworkPhase.textFallback);
      setState(() {
        _checkedKey = key;
        _pendingKey = null;
        _logoReadable = readable;
      });
    }());
  }

  void _recordLogoPhase(HomeArtworkPhase phase) =>
      AppleHomeArtworkDiagnostics.record(
        phase: phase,
        role: 'logo',
        requestIdentity: _identity,
        requestUri: widget.request.uri,
        hasBackdropTag: false,
        hasPrimaryTag: false,
        hasLogoTag: true,
      );

  double _titleSlotHeight(BuildContext context) => math.max(
    widget.minimumHeight,
    MediaQuery.textScalerOf(context).scale(22) * (28 / 22) * 2,
  );

  Widget _textFallback(double height) => SizedBox(
    height: height,
    child: Align(
      alignment: Alignment.center,
      child: _homeTextTitle(widget.title, widget.style),
    ),
  );

  Widget _titleImage(double height) => CachedNetworkImage(
    imageUrl: widget.request.uri.toString(),
    httpHeaders: widget.request.headers,
    cacheKey: widget.request.cacheKey,
    cacheManager: CoveImageCacheManager.instance,
    fit: BoxFit.contain,
    height: height,
    imageBuilder: (context, provider) {
      final key = _identity;
      _recordLogoPhase(
        _checkedKey == key && _logoReadable != true
            ? HomeArtworkPhase.textFallback
            : HomeArtworkPhase.rendered,
      );
      _checkContrast(key, provider);
      if (_checkedKey != key || _logoReadable != true) {
        return _textFallback(height);
      }
      return SizedBox.expand(
        child: Image(
          image: provider,
          fit: BoxFit.contain,
          alignment: Alignment.center,
        ),
      );
    },
    placeholder: (context, url) {
      _recordLogoPhase(HomeArtworkPhase.waiting);
      return _textFallback(height);
    },
    errorWidget: (context, url, error) {
      _recordLogoPhase(HomeArtworkPhase.imageError);
      return _textFallback(height);
    },
  );

  @override
  Widget build(BuildContext context) {
    final minHeight = _titleSlotHeight(context);
    if (!AppleHomeCanvas.usesPhoneLayout(context)) {
      return _titleImage(minHeight);
    }
    return LayoutBuilder(
      builder: (context, constraints) {
        final defaultStyle = DefaultTextStyle.of(context);
        final painter = TextPainter(
          text: TextSpan(
            text: widget.title,
            style: defaultStyle.style.merge(widget.style),
          ),
          textDirection: Directionality.of(context),
          textScaler: MediaQuery.textScalerOf(context),
          textHeightBehavior: defaultStyle.textHeightBehavior,
          maxLines: 2,
          ellipsis: '…',
        )..layout(maxWidth: constraints.maxWidth);
        final height = math.max(minHeight, painter.height.ceilToDouble());
        painter.dispose();
        return _titleImage(height);
      },
    );
  }
}

double _contrastRatio(Color first, Color second) {
  final firstLuminance = first.computeLuminance();
  final secondLuminance = second.computeLuminance();
  final brighter = math.max(firstLuminance, secondLuminance);
  final darker = math.min(firstLuminance, secondLuminance);
  return (brighter + .05) / (darker + .05);
}

/// Material loading state for session restore; it does not invent media data.
class AppleHomeLoadingScene extends StatelessWidget {
  const AppleHomeLoadingScene({super.key});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ColoredBox(
      color: scheme.surface,
      child: Stack(
        fit: StackFit.expand,
        children: [
          CustomScrollView(
            primary: false,
            physics: const BouncingScrollPhysics(),
            slivers: [
              SliverToBoxAdapter(
                child: AppleHeroSkeleton(
                  background: scheme.surface,
                  message: '正在恢复媒体来源',
                ),
              ),
              for (final (index, title) in const ['我的媒体', '最近添加'].indexed) ...[
                SliverToBoxAdapter(
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(
                      20,
                      index == 0 ? 4 : 14,
                      20,
                      10,
                    ),
                    child: Text(
                      context.l10n.text(title),
                      style: AppleHomeTypography.section(context),
                    ),
                  ),
                ),
                SliverToBoxAdapter(
                  child: AppleHomeRailSkeleton(
                    library: index == 0,
                    landscape: index == 0,
                  ),
                ),
              ],
              const SliverToBoxAdapter(child: SizedBox(height: 128)),
            ],
          ),
          Positioned(
            left: 16,
            top: MediaQuery.paddingOf(context).top,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: scheme.surface.withValues(alpha: .88),
                borderRadius: CoveRadius.full,
                border: Border.all(color: scheme.coveHairline),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 13,
                  vertical: 9,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const SizedBox.square(
                      dimension: 14,
                      child: CircularProgressIndicator.adaptive(strokeWidth: 2),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      context.l10n.text('正在恢复媒体来源'),
                      style: CoveTextStyle.caption1.of(
                        context,
                        emphasized: true,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class AppleHomeUnselectedSourceScene extends StatelessWidget {
  const AppleHomeUnselectedSourceScene({
    super.key,
    required this.onOpenSources,
  });

  final VoidCallback onOpenSources;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ColoredBox(
      color: scheme.surface,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.dns_outlined,
                size: 38,
                color: scheme.onSurfaceVariant,
              ),
              const SizedBox(height: 14),
              Text(
                context.l10n.text('私密服务器的内容可在媒体来源中浏览'),
                textAlign: TextAlign.center,
                style: CoveTextStyle.body.of(context),
              ),
              const SizedBox(height: 14),
              FilledButton.icon(
                onPressed: onOpenSources,
                icon: const Icon(Icons.dns_rounded),
                label: Text(context.l10n.text('媒体来源')),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _HomeRail extends StatelessWidget {
  const _HomeRail({
    required this.onChanged,
    this.resume = false,
    required this.items,
    required this.server,
    required this.landscape,
    required this.onOpen,
    required this.emptyOrLoading,
  });

  final List<MediaItem> items;
  final Server server;
  final bool landscape;
  final ValueChanged<MediaItem> onOpen;
  final Widget emptyOrLoading;
  final VoidCallback onChanged;
  final bool resume;

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) return emptyOrLoading;
    final imageHeight = landscape ? 184 * 9 / 16 : 174.0;
    final height =
        imageHeight + 8 + AppleHomeTypography.cardLabelHeight(context) + 12;
    return SizedBox(
      height: height,
      child: ListView.separated(
        padding: const EdgeInsets.symmetric(horizontal: 20),
        scrollDirection: Axis.horizontal,
        itemCount: items.length,
        separatorBuilder: (_, _) => const SizedBox(width: 10),
        itemBuilder: (context, index) => CupertinoMediaMenu(
          server: server,
          item: items[index],
          resume: resume,
          onChanged: onChanged,
          onOpen: () => onOpen(items[index]),
          child: _MediaCard(
            server: server,
            item: items[index],
            landscape: landscape,
            onTap: () => onOpen(items[index]),
          ),
        ),
      ),
    );
  }
}

class _MediaCard extends StatelessWidget {
  const _MediaCard({
    required this.server,
    required this.item,
    required this.landscape,
    required this.onTap,
  });

  final Server server;
  final MediaItem item;
  final bool landscape;
  final VoidCallback onTap;

  bool get _isEpisode => item.type == 'Episode';
  bool get _hasSeries => item.seriesName?.trim().isNotEmpty == true;
  String get _mainTitle =>
      _isEpisode && _hasSeries ? item.seriesName!.trim() : item.name;
  String? get _auxiliaryTitle {
    if (_isEpisode) {
      final number = [
        if (item.parentIndexNumber != null) 'S${item.parentIndexNumber}',
        if (item.indexNumber != null) 'E${item.indexNumber}',
      ].join(':');
      final parts = [if (number.isNotEmpty) number, if (_hasSeries) item.name];
      if (parts.isNotEmpty) return parts.join(' · ');
    }
    return item.year == null ? null : '${item.year}';
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final quality = AppDisplayLayoutScope.imageQualityOf(context);
    final request =
        landscape &&
            _isEpisode &&
            item.primaryImageTag?.trim().isNotEmpty == true
        ? MediaImageRequest.primary(
            server,
            item,
            role: MediaImageRole.episode,
            quality: quality,
          )
        : MediaImageRequest.bestAvailable(
            server,
            item,
            landscape: landscape,
            role: landscape ? MediaImageRole.episode : MediaImageRole.poster,
            quality: quality,
          );
    final duration = item.runtimeTicks ?? 0;
    final position = item.resumeTicks ?? 0;
    final progress = landscape && duration > 0 && position > 0
        ? (position / duration).clamp(0.0, 1.0)
        : null;
    final width = landscape ? 184.0 : 116.0;
    final imageAspect = landscape ? 16 / 9 : 2 / 3;
    return SizedBox(
      width: width,
      child: Semantics(
        button: true,
        label: '打开 ${item.title}',
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AspectRatio(
                aspectRatio: imageAspect,
                child: ClipRSuperellipse(
                  borderRadius: landscape
                      ? BorderRadius.circular(12)
                      : CoveRadius.md,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      ColoredBox(
                        color: scheme.surfaceContainerHigh,
                        child: CachedNetworkImage(
                          imageUrl: request.uri.toString(),
                          httpHeaders: request.headers,
                          cacheKey: request.cacheKey,
                          cacheManager: CoveImageCacheManager.instance,
                          fit: BoxFit.cover,
                          fadeInDuration: const Duration(milliseconds: 150),
                          placeholder: (_, _) =>
                              ColoredBox(color: scheme.surfaceContainerHigh),
                          errorWidget: (_, _, _) => Center(
                            child: Icon(
                              Icons.movie_outlined,
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                      ),
                      if (progress != null)
                        Positioned(
                          left: 8,
                          right: 8,
                          bottom: 7,
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(2),
                            child: LinearProgressIndicator(
                              value: progress,
                              minHeight: 3,
                              color: Colors.white,
                              backgroundColor: const Color(0x66000000),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                _mainTitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: CoveTextStyle.footnote.of(context, emphasized: true),
              ),
              if (_auxiliaryTitle != null)
                Text(
                  _auxiliaryTitle!,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: CoveTextStyle.caption1
                      .of(context)
                      .copyWith(color: scheme.onSurfaceVariant),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _LibraryCard extends StatelessWidget {
  const _LibraryCard({
    required this.server,
    required this.library,
    required this.total,
    required this.onTap,
  });

  final Server server;
  final MediaItem library;
  final int? total;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final quality = AppDisplayLayoutScope.imageQualityOf(context);
    final request = MediaImageRequest.bestAvailable(
      server,
      library,
      landscape: true,
      role: MediaImageRole.episode,
      quality: quality,
    );
    return SizedBox(
      width: 196,
      child: Semantics(
        button: true,
        label: '打开媒体库 ${library.name}',
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                height: 108,
                width: 196,
                child: ClipRSuperellipse(
                  borderRadius: CoveRadius.lg,
                  child: CachedNetworkImage(
                    imageUrl: request.uri.toString(),
                    httpHeaders: request.headers,
                    cacheKey: request.cacheKey,
                    cacheManager: CoveImageCacheManager.instance,
                    fit: BoxFit.cover,
                    placeholder: (_, _) =>
                        ColoredBox(color: scheme.surfaceContainerHigh),
                    errorWidget: (_, _, _) =>
                        ColoredBox(color: scheme.surfaceContainerHigh),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                library.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: CoveTextStyle.footnote.of(context, emphasized: true),
              ),
              Text(
                total == null ? context.l10n.text('浏览媒体') : '$total 个项目',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: CoveTextStyle.caption1
                    .of(context)
                    .copyWith(color: scheme.onSurfaceVariant),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SourceMenu extends StatelessWidget {
  const _SourceMenu({
    required this.activeServer,
    required this.sources,
    required this.onSelect,
    required this.onManageHome,
  });

  final Server activeServer;
  final List<Server> sources;
  final ValueChanged<Server> onSelect;
  final VoidCallback onManageHome;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return MenuAnchor(
      alignmentOffset: const Offset(0, 8),
      style: MenuStyle(
        backgroundColor: WidgetStatePropertyAll(scheme.surfaceContainerHigh),
        surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
        elevation: const WidgetStatePropertyAll(8),
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(borderRadius: CoveRadius.xl),
        ),
        padding: const WidgetStatePropertyAll(
          EdgeInsets.symmetric(vertical: 6),
        ),
      ),
      menuChildren: [
        for (final source in sources)
          MenuItemButton(
            leadingIcon: CupertinoServerPageIcon(server: source, size: 24),
            trailingIcon: source.id == activeServer.id
                ? const Icon(Icons.check_rounded, size: 18)
                : null,
            onPressed: () => onSelect(source),
            child: Text(source.displayName),
          ),
        const Divider(height: 8),
        MenuItemButton(
          leadingIcon: const Icon(Icons.tune_rounded, size: 20),
          onPressed: onManageHome,
          child: Text(context.l10n.text('管理首页')),
        ),
      ],
      builder: (context, controller, child) => AppleHomeSourceControl(
        label: activeServer.displayName,
        leading: CupertinoServerPageIcon(server: activeServer, size: 28),
        onPressed: controller.isOpen ? controller.close : controller.open,
      ),
    );
  }
}
