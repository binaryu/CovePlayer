import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart' as material;
import 'package:flutter/services.dart';

import '../../core/storage/app_preferences.dart';
import '../../ui/apple_theme.dart';
import '../../app/cove_cupertino_scope.dart';
import '../../app/cove_localizations.dart';
import '../../app/cove_motion.dart';
import '../library/tmdb_api.dart';
import 'apple_home_layout.dart';
import 'cupertino_home_components.dart';
import 'cupertino_public_detail.dart';
import 'home_artwork_palette.dart';
import '../servers/session_controller.dart';

class CupertinoPublicHome extends StatefulWidget {
  const CupertinoPublicHome({
    super.key,
    required this.preferences,
    required this.session,
    required this.onAdd,
    required this.onLocal,
    required this.scrollController,
    required this.sourceControl,
  });
  final AppPreferences preferences;
  final SessionController session;
  final VoidCallback onAdd;
  final VoidCallback onLocal;
  final ScrollController scrollController;
  final Widget sourceControl;
  @override
  State<CupertinoPublicHome> createState() => _CupertinoPublicHomeState();
}

class _CupertinoPublicHomeState extends State<CupertinoPublicHome> {
  late final _client = TmdbClient(
    token: widget.preferences.tmdbReadAccessToken,
    preferences: widget.preferences,
  );
  final _results =
      <TmdbDiscoveryCategory, AsyncSnapshot<List<TmdbDiscoveryItem>>>{};
  final _refreshErrors = <TmdbDiscoveryCategory, Object>{};
  static const _titles = ['本周热门', '热门电影', '热门剧集', '动画推荐', '正在热映'];
  final _revisions = <TmdbDiscoveryCategory, int>{};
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
  int _heroIndex = 0;
  String? _tmdbConfiguration;

  @override
  void initState() {
    super.initState();
    widget.preferences.addListener(_onTmdbPreferencesChanged);
    _refresh();
  }

  void _advanceHero() {
    final count = _featuredItems.length;
    if (!mounted ||
        count < 2 ||
        !TickerMode.valuesOf(context).enabled ||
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
  void dispose() {
    widget.preferences.removeListener(_onTmdbPreferencesChanged);
    _heroController.dispose();
    _client.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    if (_client.isConfigured) {
      await Future.wait(TmdbDiscoveryCategory.values.map(_load));
    }
  }

  void _onTmdbPreferencesChanged() {
    final value = widget.preferences;
    final configuration =
        '${value.tmdbReadAccessToken}|${value.tmdbApiBaseUrl}|${value.tmdbLanguage}';
    if (_tmdbConfiguration == configuration) return;
    _tmdbConfiguration = configuration;
    if (!_client.isConfigured) {
      for (final category in TmdbDiscoveryCategory.values) {
        _revisions[category] = (_revisions[category] ?? 0) + 1;
      }
      setState(() => _results.clear());
      return;
    }
    unawaited(_refresh());
  }

  Future<void> _load(TmdbDiscoveryCategory category) async {
    final revision = (_revisions[category] ?? 0) + 1;
    _revisions[category] = revision;
    final previous = _results[category]?.data;
    setState(() {
      _refreshErrors.remove(category);
      _results[category] = previous == null
          ? const AsyncSnapshot.waiting()
          : AsyncSnapshot.withData(ConnectionState.waiting, previous);
    });
    try {
      final items = await _client.discover(category);
      if (mounted && _revisions[category] == revision) {
        setState(
          () => _results[category] = AsyncSnapshot.withData(
            ConnectionState.done,
            items,
          ),
        );
      }
    } catch (error, stack) {
      if (mounted && _revisions[category] == revision) {
        setState(() {
          if (previous != null) {
            _results[category] = AsyncSnapshot.withData(
              ConnectionState.done,
              previous,
            );
            _refreshErrors[category] = error;
          } else {
            _results[category] = AsyncSnapshot.withError(
              ConnectionState.done,
              error,
              stack,
            );
          }
        });
      }
    }
  }

  List<TmdbDiscoveryItem> get _featuredItems {
    if (!widget.preferences.showFeaturedCarousel) return const [];
    for (final category in TmdbDiscoveryCategory.values) {
      final items = _results[category]?.data;
      if (items != null && items.isNotEmpty) {
        return items.take(6).toList(growable: false);
      }
    }
    return const [];
  }

  String? _artworkUrl(TmdbDiscoveryItem item, {bool landscape = true}) {
    final backdrop = landscape ? item.backdropPath : null;
    return tmdbImageUrl(
      backdrop ?? item.posterPath,
      size: backdrop != null ? 'w1280' : 'w780',
      preferences: widget.preferences,
    );
  }

  String _paletteKey(BuildContext context, String url) => homeArtworkPaletteKey(
    requestCacheKey: url,
    brightness: material.Theme.of(context).brightness,
    backgroundStyle: widget.preferences.cupertinoBackgroundStyle.name,
  );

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
      final featured = _featuredItems;
      final currentUrl = featured.isEmpty
          ? null
          : _artworkUrl(featured[_heroIndex.clamp(0, featured.length - 1)]);
      final currentKey = currentUrl == null
          ? null
          : _paletteKey(context, currentUrl);
      if (key != currentKey) return;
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
    child: Builder(
      builder: (context) {
        final featured = _featuredItems;
        final activeIndex = featured.isEmpty
            ? 0
            : _heroIndex.clamp(0, featured.length - 1);
        final url = featured.isEmpty
            ? null
            : _artworkUrl(featured[activeIndex]);
        final key = url == null ? null : _paletteKey(context, url);
        final colors = key == null ? null : _heroColors[key];
        _scheduleArtworkSync(context, key, colors);
        final base = material.Theme.of(context).colorScheme.surface;
        final background =
            widget.preferences.cupertinoBackgroundStyle ==
                CupertinoBackgroundStyle.defaultColor
            ? base
            : colors?.surface ?? base;
        final heroBackground =
            featured.isNotEmpty &&
                AppleHomeCanvas.usesPortraitPhoneLayout(context)
            ? homeImmersiveHeroColor(colors?.lower)
            : null;
        final statusBarBackground =
            heroBackground ?? colors?.upper ?? background;
        final waiting =
            _client.isConfigured &&
            widget.preferences.showFeaturedCarousel &&
            featured.isEmpty &&
            (_results.isEmpty ||
                _results.values.any(
                  (result) => result.connectionState == ConnectionState.waiting,
                ));
        final quickActions = Row(
          children: [
            Expanded(
              child: _quickAction(
                context,
                icon: CupertinoIcons.plus,
                title: '添加服务器',
                onPressed: widget.onAdd,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _quickAction(
                context,
                icon: CupertinoIcons.folder_fill,
                title: '本地文件',
                onPressed: widget.onLocal,
              ),
            ),
          ],
        );
        return AppleHomeCanvas(
          background: background,
          immersiveHeroBackground: heroBackground,
          statusBarBackground: featured.isEmpty ? null : statusBarBackground,
          hero: AnnotatedRegion<SystemUiOverlayStyle>(
            value: appleHomeOverlayStyle(statusBarBackground),
            child: featured.isNotEmpty
                ? _featured(
                    featured,
                    activeIndex,
                    heroBackground ?? background,
                    statusBarBackground,
                    immersivePhone: heroBackground != null,
                  )
                : waiting
                ? AppleHeroSkeleton(background: background)
                : SizedBox(height: AppleHomeCanvas.sourceClearance(context)),
          ),
          artworkBackground:
              widget.preferences.cupertinoBackgroundStyle ==
                  CupertinoBackgroundStyle.artwork
              ? colors?.provider
              : null,
          controller: widget.scrollController,
          onRefresh: _refresh,
          sourceControl: widget.sourceControl,
          slivers: [
            SliverPadding(
              padding: EdgeInsets.fromLTRB(
                16,
                0,
                16,
                128 + MediaQuery.paddingOf(context).bottom,
              ),
              sliver: SliverList.list(
                children: [
                  const SizedBox(height: 14),
                  if (featured.isEmpty) quickActions,
                  if (!_client.isConfigured)
                    const CoveCupertinoStatus(
                      message: '在设置中配置 TMDB，即可浏览公开推荐。',
                    ),
                  if (_client.isConfigured) ...[
                    for (final category in TmdbDiscoveryCategory.values) ...[
                      CoveCupertinoSectionTitle(_titles[category.index]),
                      _section(category),
                      if (featured.isNotEmpty &&
                          category == TmdbDiscoveryCategory.values.first) ...[
                        const SizedBox(height: 14),
                        quickActions,
                      ],
                    ],
                    const SizedBox(height: 24),
                    Text(
                      context.l10n.text(
                        '公开资料来自 TMDB。\nThis product uses the TMDB API but is not endorsed or certified by TMDB.',
                      ),
                      style: const TextStyle(
                        fontSize: 12,
                        color: CupertinoColors.secondaryLabel,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        );
      },
    ),
  );

  Widget _quickAction(
    BuildContext context, {
    required IconData icon,
    required String title,
    required VoidCallback onPressed,
  }) => CupertinoButton(
    minimumSize: const Size(48, 48),
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
    color: CupertinoColors.secondarySystemGroupedBackground.resolveFrom(
      context,
    ),
    borderRadius: BorderRadius.circular(24),
    onPressed: onPressed,
    child: Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Icon(icon, size: 18, color: CupertinoColors.secondaryLabel.resolveFrom(context)),
        const SizedBox(width: 8),
        Flexible(
          child: Text(
            context.l10n.text(title),
            maxLines: 1,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: CupertinoColors.label.resolveFrom(context),
            ),
          ),
        ),
      ],
    ),
  );

  void _openFeatured(TmdbDiscoveryItem item, BuildContext originContext) {
    final box = originContext.findRenderObject();
    final origin = box is RenderBox && box.hasSize
        ? box.localToGlobal(Offset.zero) & box.size
        : null;
    Navigator.of(context).push(
      coveCupertinoDetailRoute(
        preferences: widget.preferences,
        origin: origin,
        builder: (_) => CupertinoPublicDetail(
          item: item,
          session: widget.session,
          tmdbToken: widget.preferences.tmdbReadAccessToken,
          preferences: widget.preferences,
        ),
      ),
    );
  }

  Future<void> _extractHeroColors(
    BuildContext context,
    String key,
    ImageProvider provider,
  ) async {
    if (_heroColors.containsKey(key) || !_heroColorRequests.add(key)) return;
    final base = material.Theme.of(context).colorScheme.surface;
    final brightness = material.Theme.of(context).brightness;
    try {
      final colors = await homeArtworkColors(provider);
      if (!mounted) return;
      _heroColors[key] = (
        surface: homeArtworkSurfaceColor(base, colors.lower, brightness),
        lower: colors.lower,
        upper: colors.upper,
        provider: provider,
      );
      if (_heroColors.length > 48) _heroColors.remove(_heroColors.keys.first);
      final featured = _featuredItems;
      if (featured.isNotEmpty) {
        final url = _artworkUrl(
          featured[_heroIndex.clamp(0, featured.length - 1)],
        );
        if (url != null && _paletteKey(this.context, url) == key) {
          setState(() {});
          CoveCupertinoGeneralScope.updateArtwork(
            this.context,
            provider,
            _heroColors[key]!.surface,
          );
        }
      }
    } on Object {
      // 图片可用但无法取色时，保持当前主题底色。
    } finally {
      _heroColorRequests.remove(key);
    }
  }

  Widget _featured(
    List<TmdbDiscoveryItem> items,
    int activeIndex,
    Color background,
    Color statusBarBackground, {
    required bool immersivePhone,
  }) {
    final active = items[activeIndex];
    return Builder(
      builder: (heroContext) => AppleHeroComposition(
        artworkTitle: active.title,
        background: background,
        statusBarBackground: statusBarBackground,
        immersivePhone: immersivePhone,
        onOpen: () => _openFeatured(active, heroContext),
        title: Builder(
          builder: (context) => Text(
            active.title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: AppleHomeTypography.title(
              context,
              appleHomeHeroForegroundBackground(context, background),
            ),
          ),
        ),
        metadata: AppleHeroMetadata(
          background: background,
          rating: immersivePhone ? null : active.rating,
          year: active.date?.isNotEmpty == true
              ? active.date!.split('-').first
              : null,
          category: active.isMovie ? '电影' : '剧集',
        ),
        overview: active.overview,
        rating: immersivePhone
            ? AppleHeroRating(
                background: background,
                tmdbRating: active.rating,
              )
            : null,
        pageIndicators: items.length > 1
            ? AppleHomePageIndicators(
                count: items.length,
                activeIndex: activeIndex,
                background: background,
              )
            : null,
        artwork: PageView.builder(
          controller: _heroController,
          itemCount: items.length,
          onPageChanged: (index) {
            setState(() => _heroIndex = index);
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (!mounted) return;
              final current = _featuredItems;
              if (_heroIndex >= current.length) return;
              final currentUrl = _artworkUrl(current[_heroIndex]);
              final colors = currentUrl == null
                  ? null
                  : _heroColors[_paletteKey(context, currentUrl)];
              if (colors != null) {
                CoveCupertinoGeneralScope.updateArtwork(
                  context,
                  colors.provider,
                  colors.surface,
                );
              }
            });
          },
          itemBuilder: (context, index) {
            final item = items[index];
            final url = _artworkUrl(item);
            final fallback = ColoredBox(
              color: immersivePhone
                  ? material.Colors.transparent
                  : appleHeroPlaceholderColor(context, background),
            );
            return GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => _openFeatured(item, context),
              child: url == null
                  ? fallback
                  : appleHeroNetworkArtwork(
                      url: url,
                      posterUrl: AppleHomeCanvas.usesPhoneLayout(context)
                          ? _artworkUrl(item, landscape: false)
                          : null,
                      background: background,
                      immersivePhone: immersivePhone,
                      placeholder: fallback,
                      onImage: (context, provider) => unawaited(
                        _extractHeroColors(
                          context,
                          _paletteKey(context, url),
                          provider,
                        ),
                      ),
                    ),
            );
          },
        ),
      ),
    );
  }

  Widget _section(TmdbDiscoveryCategory category) {
    final result = _results[category];
    if (result == null ||
        (!result.hasData && result.connectionState != ConnectionState.done)) {
      return const Padding(
        padding: EdgeInsets.all(28),
        child: CupertinoActivityIndicator(),
      );
    }
    if (result.hasError) {
      return CoveCupertinoStatus(
        message: '公开资料加载失败',
        onRetry: () => _load(category),
      );
    }
    final items = result.data!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_refreshErrors.containsKey(category))
          CoveCupertinoStatus(
            message: items.isEmpty ? '刷新失败，请重试' : '刷新失败，当前显示上次加载的内容',
            onRetry: () => _load(category),
          ),
        if (items.isEmpty)
          const CoveCupertinoStatus(message: '暂无公开推荐')
        else
          CoveCupertinoContentRail(
            count: items.length,
            titleAt: (index) => items[index].title,
            metadataAt: (index) =>
                'TMDB · ${items[index].rating?.toStringAsFixed(1) ?? context.l10n.text('暂无评分')}',
            imageAt: (index) => CupertinoPublicImage(item: items[index]),
            onOpen: (index) => Navigator.of(context).push(
              CupertinoPageRoute<void>(
                builder: (_) => CupertinoPublicDetail(
                  item: items[index],
                  session: widget.session,
                  tmdbToken: widget.preferences.tmdbReadAccessToken,
                  preferences: widget.preferences,
                ),
              ),
            ),
            onOpenFrom: (index, rect) => Navigator.of(context).push(
              coveCupertinoDetailRoute(
                preferences: widget.preferences,
                origin: rect,
                builder: (_) => CupertinoPublicDetail(
                  item: items[index],
                  session: widget.session,
                  tmdbToken: widget.preferences.tmdbReadAccessToken,
                  preferences: widget.preferences,
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class CupertinoPublicImage extends StatelessWidget {
  const CupertinoPublicImage({super.key, required this.item, this.preferences});
  final TmdbDiscoveryItem item;
  final AppPreferences? preferences;
  @override
  Widget build(BuildContext context) {
    final placeholder = ColoredBox(
      color: CupertinoColors.systemGrey5.resolveFrom(context),
      child: const Center(child: Icon(CupertinoIcons.film)),
    );
    return ClipRSuperellipse(
      borderRadius: BorderRadius.circular(8),
      child: item.posterPath == null
          ? placeholder
          : CachedNetworkImage(
              imageUrl: tmdbImageUrl(
                item.posterPath,
                size: 'w342',
                preferences: preferences,
              )!,
              fit: BoxFit.cover,
              placeholder: (_, _) => placeholder,
              errorWidget: (_, _, _) => placeholder,
            ),
    );
  }
}
