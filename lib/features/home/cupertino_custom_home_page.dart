import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter/material.dart' as material;
import 'package:flutter/services.dart';

import '../../app/cove_cupertino_design.dart';
import '../../app/cove_motion.dart';
import '../../app/display_layout.dart';
import '../../ui/apple_theme.dart';
import '../library/media_image_request.dart';
import 'apple_home_layout.dart';
import 'apple_home_scene.dart'
    show AppleHomeTitleArtwork, appleServerHeroImages;
import 'home_artwork_palette.dart';
import '../../core/storage/app_preferences.dart';
import '../library/media_item.dart';
import '../library/tmdb_api.dart';
import '../servers/server.dart';
import '../servers/session_controller.dart';
import 'carousel_exclusion.dart';
import 'cupertino_home_component_preview.dart';
import 'cupertino_home_content_controller.dart';
import 'cupertino_home_page_management.dart';
import 'cupertino_public_detail.dart';
import 'cupertino_search_page.dart';

class CupertinoCustomHomePage extends StatefulWidget {
  const CupertinoCustomHomePage({
    super.key,
    required this.page,
    required this.session,
    required this.tmdbToken,
    required this.preferences,
    required this.sourceControl,
    required this.onOpen,
    required this.onOpenLibrary,
    this.sourcePage = false,
    this.sourceFooter,
    this.defaultServerId,
    required this.scrollController,
  });

  final CupertinoHomePageConfiguration page;
  final SessionController session;
  final String tmdbToken;
  final AppPreferences preferences;
  final String? defaultServerId;
  final bool sourcePage;
  final Widget? sourceFooter;
  final ScrollController scrollController;
  final Widget sourceControl;
  final void Function(Server server, MediaItem item) onOpen;
  final void Function(Server server, MediaItem library) onOpenLibrary;

  @override
  State<CupertinoCustomHomePage> createState() =>
      _CupertinoCustomHomePageState();
}

class _CupertinoCustomHomePageState extends State<CupertinoCustomHomePage> {
  late final _content = CupertinoHomeContentController(
    session: widget.session,
    tmdbToken: widget.tmdbToken,
    preferences: widget.preferences,
    page: widget.page,
    defaultServerId: widget.defaultServerId,
  );
  late final _heroController = AppleHomeCarouselController(
    onAdvance: _advanceHero,
  );
  final _heroColors =
      <
        String,
        ({Color surface, Color lower, Color? upper, ImageProvider provider})
      >{};
  final _heroColorRequests = <String>{};
  Object? _lastPublishedArtwork;
  bool _openingTmdb = false;
  var _heroIndex = 0;
  late String _lastCarouselExclusionRules =
      widget.preferences.carouselExclusionRules;

  @override
  void initState() {
    super.initState();
    widget.preferences.addListener(_onCarouselRulesChanged);
  }

  void _advanceHero() {
    final snapshot =
        _content.snapshots[CupertinoHomeContentController.carouselKey];
    final count = snapshot == null
        ? 0
        : snapshot.mediaItems.isNotEmpty
        ? filterCarouselItems(
            snapshot.mediaItems,
            widget.preferences.carouselExclusionRules,
          ).take(6).length
        : snapshot.tmdbItems.take(6).length;
    if (!mounted ||
        !widget.page.carouselEnabled ||
        !widget.preferences.showFeaturedCarousel ||
        count < 2 ||
        !CoveMotion.shouldAnimate(context) ||
        CoveMotionScope.preferenceOf(context) ==
            AppMotionPreference.reduced ||
        !_heroController.hasClients) {
      return;
    }
    _heroController.animateToPage(
      (_heroIndex + 1) % count,
      duration: const Duration(milliseconds: 520),
      curve: Curves.easeInOutCubic,
    );
  }

  @override
  void didUpdateWidget(CupertinoCustomHomePage oldWidget) {
    super.didUpdateWidget(oldWidget);
    _content.update(page: widget.page, defaultServerId: widget.defaultServerId);
    if (oldWidget.page != widget.page ||
        oldWidget.defaultServerId != widget.defaultServerId) {
      _heroIndex = 0;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _heroController.hasClients) {
          _heroController.jumpToPage(0);
        }
      });
    }
  }

  @override
  void dispose() {
    widget.preferences.removeListener(_onCarouselRulesChanged);
    _heroController.dispose();
    _content.dispose();
    super.dispose();
  }

  void _onCarouselRulesChanged() {
    final rules = widget.preferences.carouselExclusionRules;
    if (_lastCarouselExclusionRules == rules) return;
    _lastCarouselExclusionRules = rules;
    _heroIndex = 0;
    if (_heroController.hasClients) _heroController.jumpToPage(0);
  }

  void _scheduleArtworkSync(
    BuildContext context,
    String? key,
    ({Color surface, Color lower, Color? upper, ImageProvider provider})?
    colors,
  ) {
    final signature = (key, colors?.provider, colors?.surface);
    if (_lastPublishedArtwork == signature) return;
    _lastPublishedArtwork = signature;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !context.mounted) return;
      final showCarousel =
          widget.page.carouselEnabled &&
          widget.preferences.showFeaturedCarousel;
      if ((showCarousel ? _currentHeroKey(context) : null) != key) return;
      if (!CoveCupertinoGeneralScope.canPublishArtwork(context)) {
        _lastPublishedArtwork = null;
        return;
      }
      if (colors == null) {
        CoveCupertinoGeneralScope.clearArtwork(context);
      } else {
        CoveCupertinoGeneralScope.updateArtwork(
          context,
          colors.provider,
          colors.surface,
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) => AppleMaterialTheme(
    child: AnimatedBuilder(
      animation: Listenable.merge([_content, widget.preferences]),
      builder: (context, _) {
        final background = _sceneBackground(context);
        final showCarousel =
            widget.page.carouselEnabled &&
            widget.preferences.showFeaturedCarousel;
        final carouselRefreshError = showCarousel
            ? _content
                  .snapshots[CupertinoHomeContentController.carouselKey]
                  ?.refreshError
            : null;
        final key = showCarousel ? _currentHeroKey(context) : null;
        final colors = key == null ? null : _heroColors[key];
        _scheduleArtworkSync(context, key, colors);
        final heroBackground =
            key != null && AppleHomeCanvas.usesPortraitPhoneLayout(context)
            ? homeImmersiveHeroColor(colors?.lower)
            : null;
        final statusBarBackground =
            heroBackground ?? colors?.upper ?? background;
        final visible = widget.page.components
            .where((component) => !component.hidden)
            .toList(growable: false);
        final hero = showCarousel
            ? AnnotatedRegion<SystemUiOverlayStyle>(
                value: appleHomeOverlayStyle(statusBarBackground),
                child: _hero(
                  context,
                  heroBackground ?? background,
                  statusBarBackground,
                  immersivePhone: heroBackground != null,
                ),
              )
            : SizedBox(height: AppleHomeCanvas.sourceClearance(context));
        final refreshFailure = carouselRefreshError != null
            ? SliverToBoxAdapter(
                child: AppleHomeStatus(
                  message: _loadFailureMessage(
                    carouselRefreshError,
                    fallback: '轮播刷新失败，请重试',
                  ),
                  onRetry: () => _content.load(
                    CupertinoHomeContentController.carouselKey,
                    widget.page.carouselSource,
                  ),
                ),
              )
            : null;
        return AppleHomeCanvas(
          background: background,
          immersiveHeroBackground: heroBackground,
          hero: hero,
          statusBarBackground: key == null ? null : statusBarBackground,
          artworkBackground:
              widget.page.carouselEnabled &&
                  widget.preferences.showFeaturedCarousel &&
                  widget.preferences.cupertinoBackgroundStyle ==
                      CupertinoBackgroundStyle.artwork
              ? colors?.provider
              : null,
          controller: widget.scrollController,
          onRefresh: () => _content.refresh(force: true),
          sourceControl: widget.sourceControl,
          slivers: [
            ?refreshFailure,
            SliverPadding(
              padding: EdgeInsets.fromLTRB(
                16,
                0,
                16,
                128 + MediaQuery.paddingOf(context).bottom,
              ),
              sliver: SliverList.list(
                children: _pageContent(
                  visible,
                  firstTopPadding: heroBackground == null
                      ? 4
                      : AppleHomeCanvas.sectionTopPadding,
                ),
              ),
            ),
          ],
        );
      },
    ),
  );

  List<Widget> _pageContent(
    List<CupertinoHomeComponentConfiguration> visible, {
    required double firstTopPadding,
  }) {
    final sections = visible.where((component) {
      final source = component.dataSource;
      if (source.provider != CupertinoHomeDataProvider.server ||
          source.serverSource != CupertinoHomeComponentSource.resume) {
        return true;
      }
      final snapshot = _content.snapshots[component.id];
      return snapshot?.mediaItems.isNotEmpty == true || snapshot?.error != null;
    });
    return [
      if (visible.isEmpty)
        const Padding(
          padding: EdgeInsets.only(top: 96),
          child: AppleHomeStatus(message: '这个页面还没有可见组件'),
        ),
      for (final (index, component) in sections.indexed)
        Builder(
          builder: (context) => _component(
            context,
            component,
            topPadding: index == 0 ? firstTopPadding : 16,
          ),
        ),
      if (widget.sourcePage && widget.sourceFooter != null) ...[
        const SizedBox(height: 48),
        widget.sourceFooter!,
      ],
    ];
  }

  List<MediaItem> _orderedHeroMedia(List<MediaItem> items) {
    final eligible = filterCarouselItems(
      items,
      widget.preferences.carouselExclusionRules,
    );
    return [
      ...eligible.where((item) => item.backdropImageTag != null),
      ...eligible.where((item) => item.backdropImageTag == null),
    ].take(6).toList(growable: false);
  }

  String _paletteKey(BuildContext context, String imageIdentity) =>
      homeArtworkPaletteKey(
        requestCacheKey: imageIdentity,
        brightness: material.Theme.of(context).brightness,
        backgroundStyle: widget.preferences.cupertinoBackgroundStyle.name,
      );

  String? _tmdbArtworkUrl(TmdbDiscoveryItem item, {bool landscape = true}) {
    final backdrop = landscape ? item.backdropPath : null;
    return tmdbImageUrl(
      backdrop ?? item.posterPath,
      size: backdrop != null ? 'w1280' : 'w780',
      preferences: widget.preferences,
    );
  }

  String? _currentHeroKey(BuildContext context) {
    final snapshot =
        _content.snapshots[CupertinoHomeContentController.carouselKey];
    if (snapshot == null || snapshot.error != null) return null;
    final media = _orderedHeroMedia(snapshot.mediaItems);
    if (media.isNotEmpty && snapshot.server != null) {
      final item = media[_heroIndex.clamp(0, media.length - 1)];
      final (:backdrop, :poster) = appleServerHeroImages(
        context,
        snapshot.server!,
        item,
      );
      final primary = AppleHomeCanvas.usesPortraitPhoneLayout(context)
          ? poster ?? backdrop
          : backdrop;
      return _paletteKey(context, primary.cacheKey);
    }
    final tmdb = snapshot.tmdbItems.take(6).toList(growable: false);
    if (tmdb.isEmpty) return null;
    final item = tmdb[_heroIndex.clamp(0, tmdb.length - 1)];
    final url = _tmdbHeroPoster(context, item) ?? _tmdbArtworkUrl(item);
    return url == null ? null : _paletteKey(context, url);
  }

  String? _tmdbHeroPoster(BuildContext context, TmdbDiscoveryItem item) =>
      AppleHomeCanvas.usesPortraitPhoneLayout(context) &&
          item.posterPath != null
      ? _tmdbArtworkUrl(item, landscape: false)
      : null;

  Color _sceneBackground(BuildContext context) {
    final base = material.Theme.of(context).colorScheme.surface;
    if (!widget.page.carouselEnabled ||
        !widget.preferences.showFeaturedCarousel ||
        widget.preferences.cupertinoBackgroundStyle ==
            CupertinoBackgroundStyle.defaultColor) {
      return base;
    }
    return _heroColors[_currentHeroKey(context)]?.surface ?? base;
  }

  Widget _hero(
    BuildContext context,
    Color background,
    Color statusBarBackground, {
    required bool immersivePhone,
  }) {
    final snapshot =
        _content.snapshots[CupertinoHomeContentController.carouselKey];
    if (snapshot == null || (snapshot.isWaiting && !snapshot.hasData)) {
      return AppleHeroSkeleton(background: background, message: '正在整理轮播内容');
    }
    if (snapshot.error != null || !snapshot.hasData) {
      return _heroPlaceholder(
        context,
        AppleHomeStatus(
          message: snapshot.error == null
              ? '暂无轮播内容'
              : _loadFailureMessage(snapshot.error!, fallback: '轮播内容加载失败'),
          onRetry: snapshot.error != null
              ? () => _content.load(
                  CupertinoHomeContentController.carouselKey,
                  widget.page.carouselSource,
                )
              : null,
        ),
      );
    }
    final media = _orderedHeroMedia(snapshot.mediaItems);
    final tmdb = snapshot.tmdbItems.take(6).toList(growable: false);
    final count = media.isNotEmpty ? media.length : tmdb.length;
    if (count == 0) {
      return _heroPlaceholder(
        context,
        const AppleHomeStatus(message: '暂无轮播内容'),
      );
    }
    final activeIndex = _heroIndex.clamp(0, count - 1);
    final activeMedia = media.isNotEmpty ? media[activeIndex] : null;
    final activeTmdb = activeMedia == null ? tmdb[activeIndex] : null;
    if (activeMedia == null) AppleHomeArtworkDiagnostics.clearRole('logo');
    return AppleHeroComposition(
      artworkTitle: activeMedia?.name ?? activeTmdb!.title,
      background: background,
      statusBarBackground: statusBarBackground,
      immersivePhone: immersivePhone,
      onOpen: () {
        if (activeMedia != null) {
          widget.onOpen(snapshot.server!, activeMedia);
        } else {
          _openTmdb(activeTmdb!);
        }
      },
      title: Builder(
        builder: (context) {
          final foreground = appleHomeHeroForegroundBackground(
            context,
            background,
          );
          return activeMedia != null
              ? _mediaTitle(context, snapshot.server!, activeMedia, foreground)
              : Text(
                  activeTmdb!.title,
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: AppleHomeTypography.title(context, foreground),
                );
        },
      ),
      metadata: activeMedia != null
          ? _mediaMetadata(
              activeMedia,
              background,
              showRating: !immersivePhone,
            )
          : _tmdbHeroMetadata(
              activeTmdb!,
              background,
              showRating: !immersivePhone,
            ),
      overview: activeMedia?.overview ?? activeTmdb?.overview,
      rating: immersivePhone
          ? AppleHeroRating(
              background: background,
              communityRating: activeMedia?.rating,
              criticRating: activeMedia?.criticRating,
              tmdbRating: activeTmdb?.rating,
              hasImdbId: activeMedia?.imdbId != null,
            )
          : null,
      pageIndicators: count > 1
          ? AppleHomePageIndicators(
              count: count,
              activeIndex: activeIndex,
              background: background,
            )
          : null,
      artwork: PageView.builder(
        controller: _heroController,
        itemCount: count,
        onPageChanged: (index) {
          setState(() => _heroIndex = index);
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!mounted ||
                !context.mounted ||
                !widget.page.carouselEnabled ||
                !widget.preferences.showFeaturedCarousel) {
              return;
            }
            final colors = _heroColors[_currentHeroKey(context)];
            if (colors != null) {
              CoveCupertinoGeneralScope.updateArtwork(
                context,
                colors.provider,
                colors.surface,
              );
            }
          });
        },
        itemBuilder: (context, index) => media.isNotEmpty
            ? _mediaHero(
                context,
                snapshot.server!,
                media[index],
                background,
                immersivePhone: immersivePhone,
              )
            : _tmdbHero(
                context,
                tmdb[index],
                background,
                immersivePhone: immersivePhone,
              ),
      ),
    );
  }

  void _recordArtworkPhase(
    BuildContext context,
    HomeArtworkPhase phase,
    String imageIdentity,
    Uri uri, {
    MediaItem? item,
    required String featuredIdentity,
  }) {
    if (_currentHeroKey(context) != _paletteKey(context, featuredIdentity)) {
      return;
    }
    AppleHomeArtworkDiagnostics.record(
      phase: phase,
      role: 'featuredHero',
      requestIdentity: _paletteKey(context, imageIdentity),
      requestUri: uri,
      hasBackdropTag: item?.backdropImageTag?.trim().isNotEmpty == true,
      hasPrimaryTag: item?.primaryImageTag?.trim().isNotEmpty == true,
      hasLogoTag: item?.logoImageTag?.trim().isNotEmpty == true,
    );
  }

  Widget _mediaHero(
    BuildContext context,
    Server server,
    MediaItem item,
    Color background, {
    required bool immersivePhone,
  }) {
    final (:backdrop, :poster) = appleServerHeroImages(context, server, item);
    final primary = immersivePhone ? poster ?? backdrop : backdrop;
    return GestureDetector(
      onTap: () => widget.onOpen(server, item),
      child: appleHeroNetworkArtwork(
        url: backdrop.uri.toString(),
        headers: backdrop.headers,
        cacheKey: backdrop.cacheKey,
        posterUrl: poster?.uri.toString(),
        posterCacheKey: poster?.cacheKey,
        background: background,
        immersivePhone: immersivePhone,
        placeholder: _artworkFallback(
          context,
          background,
          immersivePhone: immersivePhone,
        ),
        onImage: (_, provider) => unawaited(
          _extractHeroSurfaceColor(
            context,
            _paletteKey(context, primary.cacheKey),
            provider,
          ),
        ),
        onPhase: (phase, identity, url) => _recordArtworkPhase(
          context,
          phase,
          identity,
          Uri.parse(url),
          item: item,
          featuredIdentity: primary.cacheKey,
        ),
      ),
    );
  }

  Widget _mediaTitle(
    BuildContext context,
    Server server,
    MediaItem item,
    Color background,
  ) {
    final style = AppleHomeTypography.title(context, background);
    if (item.logoImageTag?.trim().isNotEmpty != true) {
      AppleHomeArtworkDiagnostics.logoTagAbsent();
      return Text(
        item.name,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        textAlign: TextAlign.center,
        style: style,
      );
    }
    return AppleHomeTitleArtwork(
      title: item.name,
      style: style,
      request: MediaImageRequest.logo(
        server,
        item,
        quality: AppDisplayLayoutScope.imageQualityOf(context),
      ),
      backgroundColor: background,
    );
  }

  Widget _mediaMetadata(
    MediaItem item,
    Color background, {
    required bool showRating,
  }) => AppleHeroMetadata(
    background: background,
    rating: showRating ? item.rating : null,
    year: item.year == null ? null : '${item.year}',
    category: item.genres.firstOrNull,
    classification: item.officialRating,
  );

  Widget _artworkFallback(
    BuildContext context,
    Color background, {
    required bool immersivePhone,
  }) => ColoredBox(
    color: immersivePhone
        ? material.Colors.transparent
        : appleHeroPlaceholderColor(context, background),
    child: Center(
      child: Icon(
        material.Icons.movie_creation_outlined,
        size: 48,
        color: AppleHomeTypography.ink(
          appleHomeHeroForegroundBackground(
            context,
            appleHeroPlaceholderColor(context, background),
          ),
        ).withValues(alpha: .35),
      ),
    ),
  );

  Future<void> _extractHeroSurfaceColor(
    BuildContext context,
    String key,
    ImageProvider provider,
  ) async {
    if (_heroColors.containsKey(key) || !_heroColorRequests.add(key)) {
      return;
    }
    try {
      final base = material.Theme.of(context).colorScheme.surface;
      final brightness = material.Theme.of(context).brightness;
      final colors = await homeArtworkColors(provider);
      if (!mounted) return;
      final color = homeArtworkSurfaceColor(base, colors.lower, brightness);
      _heroColors[key] = (
        surface: color,
        lower: colors.lower,
        upper: colors.upper,
        provider: provider,
      );
      if (_heroColors.length > 48) {
        _heroColors.remove(_heroColors.keys.first);
      }
      if (widget.page.carouselEnabled &&
          widget.preferences.showFeaturedCarousel &&
          _currentHeroKey(this.context) == key) {
        setState(() {});
        CoveCupertinoGeneralScope.updateArtwork(this.context, provider, color);
      }
    } on Object {
      // 图片仍可正常显示；取色失败时保留主题背景。
    } finally {
      _heroColorRequests.remove(key);
    }
  }

  Widget _tmdbHero(
    BuildContext context,
    TmdbDiscoveryItem item,
    Color background, {
    required bool immersivePhone,
  }) => Builder(
    builder: (cardContext) {
      final url = _tmdbArtworkUrl(item);
      if (url == null) {
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => _openTmdb(item),
          child: _artworkFallback(
            context,
            background,
            immersivePhone: immersivePhone,
          ),
        );
      }
      final poster = _tmdbHeroPoster(context, item);
      final featuredIdentity = poster ?? url;
      return GestureDetector(
        onTap: () {
          final box = cardContext.findRenderObject() as RenderBox;
          _openTmdb(item, box.localToGlobal(Offset.zero) & box.size);
        },
        child: appleHeroNetworkArtwork(
          url: url,
          posterUrl: poster,
          background: background,
          immersivePhone: immersivePhone,
          placeholder: _artworkFallback(
            context,
            background,
            immersivePhone: immersivePhone,
          ),
          onImage: (_, provider) => unawaited(
            _extractHeroSurfaceColor(
              context,
              _paletteKey(context, featuredIdentity),
              provider,
            ),
          ),
          onPhase: (phase, identity, imageUrl) => _recordArtworkPhase(
            context,
            phase,
            identity,
            Uri.parse(imageUrl),
            featuredIdentity: featuredIdentity,
          ),
        ),
      );
    },
  );

  Widget _tmdbHeroMetadata(
    TmdbDiscoveryItem item,
    Color background, {
    required bool showRating,
  }) => AppleHeroMetadata(
    background: background,
    rating: showRating ? item.rating : null,
    year: item.date?.isNotEmpty == true ? item.date!.split('-').first : null,
    category: item.isMovie ? '电影' : '剧集',
  );

  Widget _heroPlaceholder(BuildContext context, Widget child) => Padding(
    padding: EdgeInsets.fromLTRB(
      20,
      AppleHomeCanvas.sourceClearance(context) + 2,
      20,
      8,
    ),
    child: child,
  );

  Widget _component(
    BuildContext context,
    CupertinoHomeComponentConfiguration component, {
    required double topPadding,
  }) {
    final snapshot = _content.snapshots[component.id];
    final sourceLibrary = _sourceLibraryFor(component);
    final title = component.title?.trim().isNotEmpty == true
        ? component.title!
        : widget.sourcePage &&
              component.dataSource.provider ==
                  CupertinoHomeDataProvider.server &&
              component.dataSource.serverSource ==
                  CupertinoHomeComponentSource.libraries
        ? '我的媒体'
        : cupertinoHomeDataSourceLabel(component.dataSource);
    final trailing = snapshot?.isWaiting == true && snapshot?.hasData == true
        ? const SizedBox.square(
            dimension: 36,
            child: Center(
              child: material.CircularProgressIndicator.adaptive(
                strokeWidth: 2,
              ),
            ),
          )
        : null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: EdgeInsets.only(top: topPadding, bottom: 10),
          child: Row(
            children: [
              Expanded(
                child: Text(title, style: AppleHomeTypography.section(context)),
              ),
              if (snapshot != null && snapshot.source.provider == CupertinoHomeDataProvider.script &&
                  snapshot.source.parameters.containsKey('__covePaging')) ...[
                for (final delta in [-1, 1])
                  material.IconButton(
                    tooltip: delta == 1 ? '下一页' : '上一页',
                    icon: Icon(delta == 1 ? material.Icons.chevron_right : material.Icons.chevron_left),
                    onPressed: snapshot.isWaiting || snapshot.source.page + delta < 1 ||
                        snapshot.source.page + delta > 500 || delta == 1 && !snapshot.hasData
                        ? null : () => _content.load(component.id, snapshot.source.copyWith(page: snapshot.source.page + delta), force: false),
                  ),
              ],
              if (sourceLibrary?.library.recursiveItemCount case final count?)
                Text(
                  '$count 项',
                  style: AppleHomeTypography.metadata(
                    context,
                    material.Theme.of(context).colorScheme.surface,
                  ),
                ),
              ?trailing,
              if (sourceLibrary != null)
                material.IconButton(
                  tooltip: '打开媒体库',
                  onPressed: () => widget.onOpenLibrary(
                    sourceLibrary.server,
                    sourceLibrary.library,
                  ),
                  icon: const Icon(material.Icons.chevron_right_rounded),
                ),
            ],
          ),
        ),
        if (snapshot == null || (snapshot.isWaiting && !snapshot.hasData))
          _componentLoadingPlaceholder(context, component)
        else if (snapshot.error != null)
          AppleHomeStatus(
            message: _loadFailureMessage(
              snapshot.error!,
              fallback: switch (snapshot.source.provider) {
                CupertinoHomeDataProvider.tmdb => 'TMDB 内容暂时无法加载',
                CupertinoHomeDataProvider.script => '$title 组件加载失败，请检查组件和网络',
                _ => '媒体服务器暂时无法访问',
              },
            ),
            onRetry: () => _content.load(component.id, snapshot.source),
          )
        else if (!snapshot.hasData)
          const AppleHomeStatus(message: '当前条件没有内容')
        else ...[
          if (snapshot.refreshError != null)
            AppleHomeStatus(
              message: _loadFailureMessage(
                snapshot.refreshError!,
                fallback: '刷新失败，当前显示上次内容',
              ),
              onRetry: () => _content.load(component.id, snapshot.source),
            ),
          _componentContent(context, component, snapshot),
        ],
      ],
    );
  }

  ({Server server, MediaItem library})? _sourceLibraryFor(
    CupertinoHomeComponentConfiguration component,
  ) {
    final source = component.dataSource;
    if (!widget.sourcePage ||
        source.provider != CupertinoHomeDataProvider.server ||
        source.filterId == null) {
      return null;
    }
    for (final entry in widget.page.components) {
      final candidate = entry.dataSource;
      if (candidate.provider != CupertinoHomeDataProvider.server ||
          candidate.serverSource != CupertinoHomeComponentSource.libraries ||
          candidate.serverId != source.serverId) {
        continue;
      }
      final snapshot = _content.snapshots[entry.id];
      final server = snapshot?.server;
      if (server == null) continue;
      for (final library in snapshot!.mediaItems) {
        if (library.id == source.filterId) {
          return (server: server, library: library);
        }
      }
    }
    return null;
  }

  Widget _componentContent(
    BuildContext context,
    CupertinoHomeComponentConfiguration component,
    CupertinoHomeContentSnapshot snapshot,
  ) => CupertinoHomeComponentPreview(
    component: component,
    snapshot: snapshot,
    preferences: widget.preferences,
    onOpen: widget.onOpen,
    onOpenLibrary: widget.onOpenLibrary,
    onOpenTmdb: _openTmdb,
  );

  String _loadFailureMessage(Object error, {required String fallback}) =>
      switch (error) {
        FormatException(:final message) => message,
        TmdbApiException(statusCode: 401 || 403) => 'TMDB 鉴权失败，请检查 API 凭据',
        TmdbApiException(failure: TmdbFailure.configuration) =>
          'TMDB 未配置，请在设置中填写 API 凭据',
        TmdbApiException(failure: TmdbFailure.connection) =>
          '无法连接 TMDB，请检查网络或代理',
        TmdbApiException(failure: TmdbFailure.timeout) =>
          'TMDB 请求超时，请检查网络后重试',
        _ => fallback,
      };

  Widget _componentLoadingPlaceholder(
    BuildContext context,
    CupertinoHomeComponentConfiguration component,
  ) {
    final height = switch (component.view) {
      CupertinoHomeComponentView.poster => 156.0,
      CupertinoHomeComponentView.hero => 168.0,
      CupertinoHomeComponentView.sideInfo => 154.0,
      CupertinoHomeComponentView.topInfo => 292.0,
      CupertinoHomeComponentView.stack => 126.0,
      CupertinoHomeComponentView.posterStack => 256.0,
      CupertinoHomeComponentView.playlist => 300.0,
      CupertinoHomeComponentView.landscape => 104.0,
      CupertinoHomeComponentView.libraries =>
        (component.showTitle ? 174.0 : 124.0) *
            switch (component.cardSize) {
              CupertinoHomeCardSize.small => .82,
              CupertinoHomeCardSize.medium => 1,
              CupertinoHomeCardSize.large => 1.2,
            },
      CupertinoHomeComponentView.statistics => 110.0,
    };
    final itemCount = component.view == CupertinoHomeComponentView.sideInfo
        ? 1
        : 3;
    return SizedBox(
      height: height,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Row(
            children: [
              for (var index = 0; index < itemCount; index++) ...[
                if (index > 0) const SizedBox(width: 10),
                Expanded(
                  child: Container(
                    height: height,
                    decoration: BoxDecoration(
                      color: material.Theme.of(context)
                          .colorScheme
                          .surfaceContainerHigh,
                      borderRadius: BorderRadius.circular(
                        CoveCupertinoTokens.posterRadius,
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
          const material.CircularProgressIndicator.adaptive(strokeWidth: 2),
        ],
      ),
    );
  }

  Future<void> _openTmdb(TmdbDiscoveryItem item, [Rect? origin]) async {
    if (_openingTmdb) return;
    _openingTmdb = true;
    try {
      if (item.widgetProviderIds != null || item.id <= 0) {
        final match = await Navigator.of(context).push(material.MaterialPageRoute<(Server, MediaItem)>(builder: (_) => CupertinoSearchPage(
          preferences: widget.preferences, session: widget.session, initialQuery: item.title, initialWidgetItem: item,
        )));
        if (mounted && match != null) widget.onOpen(match.$1, match.$2);
        return;
      }
      await Navigator.of(context).push(
        coveCupertinoDetailRoute(
          preferences: widget.preferences,
          origin: origin,
          builder: (_) => CupertinoPublicDetail(
            item: item,
            session: widget.session,
            tmdbToken: widget.tmdbToken,
            preferences: widget.preferences,
          ),
        ),
      );
    } finally {
      _openingTmdb = false;
    }
  }
}
