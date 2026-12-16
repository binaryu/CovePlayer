import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/cupertino.dart' show CupertinoActivityIndicator;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app/cove_cupertino_design.dart';
import '../../app/cove_localizations.dart';
import '../../app/device_capabilities.dart';
import '../../core/cache/cove_image_cache_manager.dart';
import '../../ui/typography.dart';
import '../library/media_brand_icons.dart';
import 'home_artwork_palette.dart';

Color appleHeroPlaceholderColor(BuildContext context, Color background) =>
    CoveCupertinoLayout.usesAndroidStyle(context) &&
        !AppleHomeCanvas.usesPhoneLayout(context)
    ? const Color(0xFF282A2E)
    : background;

SystemUiOverlayStyle appleHomeOverlayStyle(Color background) =>
    (background.computeLuminance() > .35
            ? SystemUiOverlayStyle.dark
            : SystemUiOverlayStyle.light)
        .copyWith(statusBarColor: Colors.transparent);

/// Branch-local visual hierarchy for Apple home scenes and custom rails.
abstract final class AppleHomeTypography {
  static Color ink(Color background) => background.computeLuminance() > .45
      ? const Color(0xFF202124)
      : const Color(0xFFF3F3F1);

  static TextStyle section(BuildContext context) => CoveTextStyle.callout
      .of(context, emphasized: true)
      .copyWith(color: Theme.of(context).colorScheme.onSurface);

  static TextStyle title(BuildContext context, Color background) =>
      (AppleHomeCanvas.usesPhoneLayout(context)
              ? CoveTextStyle.pageTitle
              : CoveTextStyle.title2)
          .of(context, emphasized: true)
          .copyWith(color: ink(background));

  static TextStyle metadata(BuildContext context, Color background) =>
      CoveTextStyle.footnote
          .of(context, emphasized: true)
          .copyWith(color: ink(background).withValues(alpha: .82));

  static TextStyle synopsis(BuildContext context, Color background) =>
      CoveTextStyle.footnote
          .of(context)
          .copyWith(height: 1.45, color: ink(background).withValues(alpha: .82));

  static double cardLabelHeight(BuildContext context) {
    final scaler = MediaQuery.textScalerOf(context);
    double lineHeight(CoveTextStyle style) =>
        scaler.scale(style.size) * style.leading / style.size;
    return lineHeight(CoveTextStyle.subheadline) +
        lineHeight(CoveTextStyle.caption1) + 2;
  }
}

class AppleHomeStatus extends StatelessWidget {
  const AppleHomeStatus({super.key, required this.message, this.onRetry});

  final String message;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 18),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          context.l10n.text(message),
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.bodySmall!.copyWith(
            color: Theme.of(context).colorScheme.onSurface
                .withValues(alpha: .78),
          ),
        ),
        if (onRetry != null)
          TextButton.icon(
            onPressed: onRetry,
            icon: const Icon(Icons.refresh_rounded, size: 18),
            label: Text(context.l10n.text('重试')),
          ),
      ],
    ),
  );
}

class AppleHomeCarouselController extends PageController {
  AppleHomeCarouselController({required this.onAdvance});

  final VoidCallback onAdvance;
  static const _pageInterval = Duration(seconds: 10);
  Timer? _timer;

  @override
  void attach(ScrollPosition position) {
    super.attach(position);
    position.isScrollingNotifier.addListener(_restartTimer);
    _restartTimer();
  }

  @override
  void detach(ScrollPosition position) {
    position.isScrollingNotifier.removeListener(_restartTimer);
    super.detach(position);
    _restartTimer();
  }

  void _restartTimer() {
    _timer?.cancel();
    if (positions.length == 1 && !position.isScrollingNotifier.value) {
      _timer = Timer.periodic(_pageInterval, (_) => onAdvance());
    }
  }

  @override
  void dispose() {
    for (final position in positions) {
      position.isScrollingNotifier.removeListener(_restartTimer);
    }
    _timer?.cancel();
    super.dispose();
  }
}

class AppleHomeDockBackdropNotification extends Notification {
  const AppleHomeDockBackdropNotification(this.onMedia);

  final bool onMedia;
}

class AppleHomeSourceBackdrop extends InheritedWidget {
  const AppleHomeSourceBackdrop({
    super.key,
    required this.onMedia,
    required super.child,
  });

  final bool onMedia;

  static bool of(BuildContext context) =>
      context
          .dependOnInheritedWidgetOfExactType<AppleHomeSourceBackdrop>()
          ?.onMedia ??
      false;

  @override
  bool updateShouldNotify(AppleHomeSourceBackdrop oldWidget) =>
      onMedia != oldWidget.onMedia;
}

class AppleHomeCanvas extends StatefulWidget {
  const AppleHomeCanvas({
    super.key,
    required this.background,
    required this.hero,
    required this.slivers,
    required this.controller,
    this.immersiveHeroBackground,
    this.onRefresh,
    this.artworkBackground,
    this.statusBarBackground,
    required this.sourceControl,
  });

  final Color background;
  final Widget hero;
  final List<Widget> slivers;
  final ScrollController controller;
  final Color? immersiveHeroBackground;
  final Future<void> Function()? onRefresh;
  final ImageProvider? artworkBackground;
  final Color? statusBarBackground;
  final Widget sourceControl;

  static const double sectionTopPadding = 20;

  static bool usesPhoneLayout(BuildContext context) =>
      CoveCupertinoLayout.usesAndroidPhoneLayout(context);

  static bool usesPortraitPhoneLayout(BuildContext context) =>
      usesPhoneLayout(context) &&
      MediaQuery.orientationOf(context) == Orientation.portrait;

  static double sourceClearance(BuildContext context) =>
      MediaQuery.paddingOf(context).top + (usesPhoneLayout(context) ? 58 : 76);

  @override
  State<AppleHomeCanvas> createState() => _AppleHomeCanvasState();
}

class _AppleHomeCanvasState extends State<AppleHomeCanvas> {
  final _heroKey = GlobalKey();
  final _heroHeight = ValueNotifier<double>(0);
  bool? _publishedDockOnMedia;

  @override
  void dispose() {
    _heroHeight.dispose();
    super.dispose();
  }

  void _measureHero() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _heroHeight.value = _heroKey.currentContext?.size?.height ?? 0;
    });
  }

  double get _scrollOffset {
    final position = widget.controller.positions.firstOrNull;
    return position != null && position.hasPixels ? position.pixels : 0;
  }

  @override
  Widget build(BuildContext context) {
    final heroColor = widget.immersiveHeroBackground;
    final background = widget.background;
    final useArtwork =
        widget.artworkBackground != null &&
        !DeviceCapabilities.prefersReducedEffects &&
        !MediaQuery.highContrastOf(context);
    if (_heroKey.currentContext == null) _measureHero();
    Widget scroll = CustomScrollView(
      controller: widget.controller,
      primary: false,
      physics: const BouncingScrollPhysics(
        parent: AlwaysScrollableScrollPhysics(),
      ),
      slivers: [
        SliverToBoxAdapter(
          child: NotificationListener<SizeChangedLayoutNotification>(
            onNotification: (_) {
              _measureHero();
              return false;
            },
            child: SizeChangedLayoutNotifier(key: _heroKey, child: widget.hero),
          ),
        ),
        if (widget.slivers.isNotEmpty)
          DecoratedSliver(
            decoration: heroColor != null || useArtwork
                ? const BoxDecoration()
                : BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        background,
                        Theme.of(context).colorScheme.surface,
                      ],
                    ),
                  ),
            sliver: _AppleHomeBodyTheme(
              heroColor: heroColor,
              sliver: SliverMainAxisGroup(slivers: widget.slivers),
            ),
          ),
      ],
    );
    if (widget.onRefresh != null) {
      scroll = RefreshIndicator(
        onRefresh: widget.onRefresh!,
        edgeOffset: AppleHomeCanvas.sourceClearance(context),
        child: scroll,
      );
    }

    final artwork = useArtwork
        ? _artwork(context, immersive: heroColor != null)
        : null;
    return AnimatedBuilder(
      animation: heroColor == null
          ? kAlwaysDismissedAnimation
          : Listenable.merge([widget.controller, _heroHeight]),
      child: scroll,
      builder: (context, child) {
        if (heroColor == null) {
          return _AppleHomeForeground(
            pageBackground: null,
            child: _canvas(context, child!, artwork: artwork),
          );
        }
        final safeTop = MediaQuery.paddingOf(context).top;
        final heroHeight = _heroHeight.value;
        // 轮播上半部还占据视口时留住海报色，到下沿离开状态栏时完成过渡。
        final fadeStart = heroHeight * .22;
        final fadeDistance = math.max(1.0, heroHeight - safeTop - fadeStart);
        final progress = heroHeight == 0
            ? 0.0
            : ((_scrollOffset - fadeStart) / fadeDistance).clamp(0.0, 1.0);
        final mix = progress * progress * (3 - 2 * progress);
        final foreground = mix >= .5 ? background : null;
        return _AppleHomeForeground(
          pageBackground: foreground,
          child: _canvas(
            context,
            child!,
            artwork: artwork,
            transition: (
              canvas: MediaQuery.highContrastOf(context)
                  ? foreground ?? heroColor
                  : Color.lerp(heroColor, background, mix)!,
              foreground: foreground ?? heroColor,
              progress: mix,
            ),
          ),
        );
      },
    );
  }

  Widget _canvas(
    BuildContext context,
    Widget scroll, {
    required Widget? artwork,
    ({Color canvas, Color foreground, double progress})? transition,
  }) {
    final phone = AppleHomeCanvas.usesPhoneLayout(context);
    final background = widget.background;
    final statusBarHeight = MediaQuery.paddingOf(context).top;
    final statusFadeHeight = statusBarHeight + 16;
    final dockOnMedia = transition != null && transition.progress < .5 &&
        transition.foreground.computeLuminance() <= .45;
    if (phone && dockOnMedia != _publishedDockOnMedia) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted ||
            !CoveCupertinoGeneralScope.canPublishArtwork(context) ||
            dockOnMedia == _publishedDockOnMedia) {
          return;
        }
        _publishedDockOnMedia = dockOnMedia;
        AppleHomeDockBackdropNotification(dockOnMedia).dispatch(context);
      });
    }
    return ColoredBox(
      color: transition?.canvas ?? background,
      child: Stack(
        fit: StackFit.expand,
        children: [
          ?artwork,
          if (artwork != null && transition != null)
            ColoredBox(
              color: transition.canvas.withValues(
                alpha: .88 + .12 * transition.progress,
              ),
            ),
          scroll,
          if (phone)
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              height: statusFadeHeight,
              child: IgnorePointer(
                child: transition != null
                    ? _statusBar(
                        transition.foreground,
                        transition.canvas.withValues(
                          alpha: (_scrollOffset / 110).clamp(0.0, 1.0),
                        ),
                        statusBarHeight / statusFadeHeight,
                      )
                    : AnimatedBuilder(
                        animation: widget.controller,
                        builder: (context, _) {
                          final opacity = (_scrollOffset / 110).clamp(0.0, 1.0);
                          final barColor = Color.lerp(
                            widget.statusBarBackground ?? background,
                            Theme.of(context).colorScheme.surface,
                            opacity,
                          )!;
                          return _statusBar(
                            barColor,
                            barColor.withValues(alpha: opacity),
                            statusBarHeight / statusFadeHeight,
                          );
                        },
                      ),
              ),
            )
          else
            Positioned(
              left: 0,
              right: 0,
              top: 0,
              height: statusBarHeight + 14,
              child: IgnorePointer(
                child: AnimatedBuilder(
                  animation: widget.controller,
                  builder: (context, _) {
                    final opacity = ((_scrollOffset - 120.0) / 120.0).clamp(
                      0.0,
                      1.0,
                    );
                    if (opacity <= 0.01) return const SizedBox.shrink();
                    final fadeColor = Theme.of(context).colorScheme.surface
                        .withValues(alpha: 0.88 * opacity);
                    return DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [fadeColor, fadeColor.withValues(alpha: 0)],
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
          if (phone)
            PositionedDirectional(
              top: MediaQuery.paddingOf(context).top + 6,
              start: CoveCupertinoTokens.pageHorizontalInset,
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: MediaQuery.sizeOf(context).width * .72,
                ),
                child: AnimatedBuilder(
                  animation: widget.controller,
                  child: widget.sourceControl,
                  builder: (context, child) {
                    final artworkBehindSource = transition != null
                        ? transition.progress < .5
                        : widget.statusBarBackground != null &&
                              _scrollOffset < 55;
                    return AppleHomeSourceBackdrop(
                      onMedia: artworkBehindSource,
                      child: child!,
                    );
                  },
                ),
              ),
            )
          else if (CoveCupertinoLayout.usesAndroidStyle(context))
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: AnnotatedRegion<SystemUiOverlayStyle>(
                value: appleHomeOverlayStyle(background),
                child: ColoredBox(
                  color: background,
                  child: SafeArea(
                    bottom: false,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 6),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Flexible(
                            child: Text(
                              context.l10n.text('媒体'),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: CoveTextStyle.largeTitle
                                  .of(context, emphasized: true)
                                  .copyWith(
                                    color: AppleHomeTypography.ink(background),
                                  ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Flexible(flex: 2, child: widget.sourceControl),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            )
          else
            Positioned(
              left: 16,
              top: MediaQuery.paddingOf(context).top,
              child: widget.sourceControl,
            ),
        ],
      ),
    );
  }

  Widget _artwork(
    BuildContext context, {
    required bool immersive,
  }) => Positioned(
    left: 0,
    right: 0,
    top: 0,
    height: MediaQuery.sizeOf(context).height * 2,
    child: AnimatedBuilder(
      animation: widget.controller,
      builder: (context, child) =>
          Transform.translate(offset: Offset(0, -_scrollOffset), child: child),
      child: ShaderMask(
        blendMode: BlendMode.dstIn,
        shaderCallback: (bounds) => const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          stops: [0, .65, 1],
          colors: [Colors.white, Colors.white, Colors.transparent],
        ).createShader(bounds),
        child: Stack(
          fit: StackFit.expand,
          children: [
            ImageFiltered(
              imageFilter: ui.ImageFilter.blur(sigmaX: 32, sigmaY: 32),
              child: Image(image: widget.artworkBackground!, fit: BoxFit.cover),
            ),
            if (!immersive)
              ColoredBox(color: widget.background.withValues(alpha: .8)),
          ],
        ),
      ),
    ),
  );

  Widget _statusBar(Color foreground, Color fill, double fadeStart) =>
      AnnotatedRegion<SystemUiOverlayStyle>(
        value: appleHomeOverlayStyle(foreground),
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              stops: [0, fadeStart, 1],
              colors: [fill, fill, fill.withValues(alpha: 0)],
            ),
          ),
        ),
      );
}

class _AppleHomeForeground extends InheritedWidget {
  const _AppleHomeForeground({
    required this.pageBackground,
    required super.child,
  });

  final Color? pageBackground;

  static Color? of(BuildContext context) => context
      .dependOnInheritedWidgetOfExactType<_AppleHomeForeground>()
      ?.pageBackground;

  @override
  bool updateShouldNotify(_AppleHomeForeground oldWidget) =>
      pageBackground != oldWidget.pageBackground;
}

Color appleHomeHeroForegroundBackground(BuildContext context, Color fallback) =>
    _AppleHomeForeground.of(context) ?? fallback;

class _AppleHomeBodyTheme extends StatelessWidget {
  const _AppleHomeBodyTheme({required this.heroColor, required this.sliver});

  final Color? heroColor;
  final Widget sliver;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = heroColor;
    final usesArtworkColors =
        color != null && color.computeLuminance() <= .45 &&
        _AppleHomeForeground.of(context) == null;
    const ink = Color(0xFFF3F3F1);
    return Theme(
      data: usesArtworkColors
          ? theme.copyWith(
              colorScheme: ColorScheme.dark(
                primary: ink,
                surface: color,
                surfaceContainerHigh: Color.lerp(color, ink, .12),
                onSurface: ink,
                onSurfaceVariant: const Color(0xFFCCC9D0),
              ),
              textTheme: theme.textTheme.apply(
                bodyColor: ink,
                displayColor: ink,
              ),
            )
          : theme,
      child: sliver,
    );
  }
}

/// The art remains behind the naturally sized information instead of ending
/// at a fixed aspect box before the title. Width budgets the clear-art lead;
/// text scaling and missing fields determine the remaining content height.
class AppleHeroComposition extends StatelessWidget {
  const AppleHeroComposition({
    super.key,
    required this.artwork,
    required this.title,
    this.artworkTitle,
    required this.metadata,
    required this.background,
    this.statusBarBackground,
    this.overview,
    this.overviewContent,
    this.rating,
    this.pageIndicators,
    this.onOpen,
    this.immersivePhone = false,
  });

  final Widget artwork;
  final Widget title;
  final String? artworkTitle;
  final Widget metadata;
  final Color background;
  final Color? statusBarBackground;
  final String? overview;
  final Widget? overviewContent;
  final AppleHeroRating? rating;
  final Widget? pageIndicators;
  final VoidCallback? onOpen;
  final bool immersivePhone;

  @override
  Widget build(BuildContext context) {
    final phone = AppleHomeCanvas.usesPhoneLayout(context);
    return CoveCupertinoLayout.usesAndroidStyle(context) && !phone
        ? _featuredCard(context)
        : _immersiveLayout(context, phone: phone);
  }

  Widget _featuredCard(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      const inset = CoveCupertinoTokens.pageHorizontalInset;
      final name = artworkTitle;
      final viewport = MediaQuery.sizeOf(context);
      final cardHeight = math.min(
        (constraints.maxWidth - 2 * inset) * .73,
        viewport.height * .46,
      );
      return Padding(
        padding: EdgeInsets.fromLTRB(
          inset,
          MediaQuery.paddingOf(context).top + 68,
          inset,
          14,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ClipRSuperellipse(
              borderRadius: BorderRadius.circular(
                CoveCupertinoTokens.groupRadius,
              ),
              child: Stack(
                children: [
                  Positioned.fill(child: artwork),
                  IgnorePointer(
                    child: ConstrainedBox(
                      constraints: BoxConstraints(minHeight: cardHeight),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        mainAxisSize: MainAxisSize.min,
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          if (name != null)
                            DecoratedBox(
                              decoration: const BoxDecoration(
                                gradient: LinearGradient(
                                  begin: Alignment.topCenter,
                                  end: Alignment.bottomCenter,
                                  colors: [
                                    Colors.transparent,
                                    Color(0xD9000000),
                                  ],
                                ),
                              ),
                              child: Padding(
                                padding: const EdgeInsets.fromLTRB(
                                  inset,
                                  34,
                                  inset,
                                  inset,
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      name,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: CoveTextStyle.largeTitle
                                          .of(context, emphasized: true)
                                          .copyWith(color: Colors.white),
                                    ),
                                    const SizedBox(height: 4),
                                    metadata,
                                  ],
                                ),
                              ),
                            )
                          else
                            Padding(
                              padding: const EdgeInsets.all(inset),
                              child: Column(children: [title, metadata]),
                            ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
            if (pageIndicators != null) ...[
              const SizedBox(height: 10),
              pageIndicators!,
            ],
          ],
        ),
      );
    },
  );

  Widget _immersiveLayout(
    BuildContext context, {
    required bool phone,
  }) => LayoutBuilder(
    builder: (context, constraints) {
      final viewport = MediaQuery.sizeOf(context);
      final compact =
          viewport.height < 700 ||
          MediaQuery.textScalerOf(context).scale(12) > 15;
      final artLead = immersivePhone
          ? math.max(
              AppleHomeCanvas.sourceClearance(context),
              math.min(constraints.maxWidth, viewport.height * .44),
            )
          : phone
          ? math.max(
              AppleHomeCanvas.sourceClearance(context),
              math.min(constraints.maxWidth * .92, viewport.height * .41),
            )
          : math.min(constraints.maxWidth, viewport.height * .6);
      final minHeight = immersivePhone ? viewport.height * .635 : 0.0;
      return Stack(
        children: [
          Positioned.fill(child: artwork),
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            height: MediaQuery.paddingOf(context).top + 20,
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      (statusBarBackground ?? background).computeLuminance() >
                              .35
                          ? const Color(0x73FFFFFF)
                          : const Color(0x73000000),
                      Colors.transparent,
                    ],
                  ),
                ),
              ),
            ),
          ),
          ConstrainedBox(
            constraints: BoxConstraints(minHeight: minHeight),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.end,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(height: artLead),
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: onOpen,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        ConstrainedBox(
                          constraints: BoxConstraints(
                            minHeight: phone ? 0 : 62,
                          ),
                          child: Align(
                            alignment: Alignment.center,
                            child: title,
                          ),
                        ),
                        const SizedBox(height: 8),
                        if (immersivePhone)
                          Column(
                            children: [
                              metadata,
                              if (rating != null) ...[
                                const SizedBox(height: 6),
                                rating!,
                              ],
                            ],
                          )
                        else
                          metadata,
                        if (overviewContent != null ||
                            overview?.trim().isNotEmpty == true) ...[
                          const SizedBox(height: 8),
                          overviewContent ??
                              Text(
                                overview!.trim(),
                                maxLines: phone && compact && !immersivePhone
                                    ? 1
                                    : 2,
                                overflow: TextOverflow.ellipsis,
                                textAlign: TextAlign.center,
                                style: AppleHomeTypography.synopsis(
                                  context,
                                  appleHomeHeroForegroundBackground(
                                    context,
                                    background,
                                  ),
                                ),
                              ),
                        ],
                        if (pageIndicators != null) ...[
                          SizedBox(height: immersivePhone ? 12 : 8),
                          Center(child: pageIndicators),
                        ],
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      );
    },
  );
}

Widget appleHeroNetworkArtwork({
  required String url,
  String? cacheKey,
  Map<String, String>? headers,
  String? posterUrl,
  String? posterCacheKey,
  required Color background,
  required Widget placeholder,
  required void Function(BuildContext, ImageProvider) onImage,
  void Function(HomeArtworkPhase, String, String)? onPhase,
  Duration fadeInDuration = const Duration(milliseconds: 500),
  Duration fadeOutDuration = const Duration(milliseconds: 1000),
  bool immersivePhone = false,
}) {
  final differentImages =
      posterUrl != null && (posterCacheKey ?? posterUrl) != (cacheKey ?? url);

  Widget image(
    String imageUrl,
    String? imageCacheKey, {
    required bool isPoster,
    required bool allowFallback,
  }) {
    final identity = imageCacheKey ?? imageUrl;
    return CachedNetworkImage(
      key: ValueKey(identity),
      imageUrl: imageUrl,
      httpHeaders: headers,
      cacheKey: imageCacheKey,
      cacheManager: CoveImageCacheManager.instance,
      fit: BoxFit.cover,
      fadeInDuration: fadeInDuration,
      fadeOutDuration: fadeOutDuration,
      imageBuilder: (context, provider) {
        onPhase?.call(HomeArtworkPhase.rendered, identity, imageUrl);
        onImage(context, provider);
        final artwork = AppleHeroArtwork(
          background: background,
          immersivePhone: immersivePhone,
          child: Image(
            image: provider,
            fit: BoxFit.cover,
            alignment: isPoster ? Alignment.topCenter : Alignment.center,
          ),
        );
        return artwork;
      },
      placeholder: (_, _) {
        onPhase?.call(HomeArtworkPhase.waiting, identity, imageUrl);
        if (immersivePhone) {
          return Center(
            child: CupertinoActivityIndicator(
              color: AppleHomeTypography.ink(background).withValues(alpha: .55),
            ),
          );
        }
        return placeholder;
      },
      errorWidget: (_, _, _) {
        onPhase?.call(HomeArtworkPhase.imageError, identity, imageUrl);
        if (allowFallback && differentImages) {
          return isPoster
              ? image(url, cacheKey, isPoster: false, allowFallback: false)
              : image(
                  posterUrl,
                  posterCacheKey,
                  isPoster: true,
                  allowFallback: false,
                );
        }
        return placeholder;
      },
    );
  }

  if (immersivePhone && posterUrl != null) {
    return image(
      posterUrl,
      posterCacheKey,
      isPoster: true,
      allowFallback: true,
    );
  }
  return image(url, cacheKey, isPoster: false, allowFallback: true);
}

/// 仅已解码的图片叠淡出层；加载/失败占位直接使用页面基色，避免空场上
/// 仍绘制用于图片的渐变带。布局预算由外层组合持有，不随图片状态跳动。
class AppleHeroArtwork extends StatelessWidget {
  const AppleHeroArtwork({
    super.key,
    required this.background,
    required this.child,
    this.immersivePhone = false,
  });

  final Color background;
  final Widget child;
  final bool immersivePhone;

  @override
  Widget build(BuildContext context) {
    final phone = AppleHomeCanvas.usesPhoneLayout(context);
    if (CoveCupertinoLayout.usesAndroidStyle(context) && !phone) return child;
    return ShaderMask(
      blendMode: BlendMode.dstIn,
      shaderCallback: (bounds) => LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        stops: immersivePhone
            ? const [0, .44, .61, .74, .87, 1]
            : phone
            ? const [0, .43, .57, .70, .82, 1]
            : const [0, .52, .68, .80, .92, 1],
        colors: [
          Colors.white,
          Colors.white,
          Colors.white.withValues(alpha: immersivePhone ? .50 : .88),
          Colors.white.withValues(alpha: immersivePhone ? .14 : .32),
          Colors.white.withValues(alpha: immersivePhone ? .03 : .04),
          Colors.transparent,
        ],
      ).createShader(bounds),
      child: child,
    );
  }
}

/// Loading reserves the same clear-art lead and maximum two-line information
/// roles as the loaded Hero. Bars are decorative, never invented media data.
class AppleHeroSkeleton extends StatelessWidget {
  const AppleHeroSkeleton({
    super.key,
    required this.background,
    this.message = '正在整理推荐内容',
  });

  final Color background;
  final String message;

  @override
  Widget build(BuildContext context) {
    final scaler = MediaQuery.textScalerOf(context);
    final titleTextHeight = scaler.scale(22) * (28 / 22) * 2;
    final titleHeight = titleTextHeight > 62 ? titleTextHeight : 62.0;
    final metadataHeight = scaler.scale(11) * (16 / 11);
    final synopsisHeight = scaler.scale(12) * (18 / 12) * 2;
    final tint = AppleHomeTypography.ink(background).withValues(alpha: .07);
    Widget bar(double width, double height) => SizedBox(
      width: width,
      height: height,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: tint,
          borderRadius: BorderRadius.circular(5),
        ),
      ),
    );
    return Semantics(
      liveRegion: true,
      label: message,
      child: ExcludeSemantics(
        child: AppleHeroComposition(
          background: background,
          artwork: ColoredBox(
            color: background,
            child: Align(
              alignment: Alignment.topCenter,
              child: Padding(
                padding: EdgeInsets.only(
                  top: MediaQuery.paddingOf(context).top + 92,
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    CupertinoActivityIndicator(
                      radius: 9,
                      color: AppleHomeTypography.ink(background)
                          .withValues(alpha: .72),
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        message,
                        style: AppleHomeTypography.synopsis(
                          context,
                          background,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          immersivePhone: AppleHomeCanvas.usesPortraitPhoneLayout(context),
          title: SizedBox(
            height: titleHeight,
            child: Center(
              child: bar(
                MediaQuery.sizeOf(context).width * .55,
                scaler.scale(22),
              ),
            ),
          ),
          metadata: bar(152, metadataHeight),
          overviewContent: SizedBox(
            height: synopsisHeight,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                bar(double.infinity, scaler.scale(11)),
                bar(MediaQuery.sizeOf(context).width * .72, scaler.scale(11)),
              ],
            ),
          ),
          pageIndicators: bar(70, 6),
        ),
      ),
    );
  }
}

class AppleHomeRailSkeleton extends StatelessWidget {
  const AppleHomeRailSkeleton({
    super.key,
    this.landscape = true,
    this.library = false,
  });

  final bool landscape;
  final bool library;

  @override
  Widget build(BuildContext context) {
    final width = library
        ? 196.0
        : landscape
        ? 184.0
        : 116.0;
    final imageHeight = library
        ? 108.0
        : landscape
        ? 184 * 9 / 16
        : 174.0;
    final textHeight = MediaQuery.textScalerOf(context).scale(16);
    final height = imageHeight + 8 + textHeight * 2 + 12;
    final tint = Theme.of(context).colorScheme.onSurface.withValues(alpha: .06);
    return Semantics(
      label: '内容加载中',
      child: ExcludeSemantics(
        child: SizedBox(
          height: height,
          child: ListView.separated(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            scrollDirection: Axis.horizontal,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: 3,
            separatorBuilder: (_, _) => const SizedBox(width: 10),
            itemBuilder: (_, _) => SizedBox(
              width: width,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    height: imageHeight,
                    decoration: BoxDecoration(
                      color: tint,
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Container(width: width * .75, height: 12, color: tint),
                  const SizedBox(height: 5),
                  Container(width: width * .4, height: 10, color: tint),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Shared metadata retains semantic fields instead of flattening gold rating
/// stars and classification badges into a single unstyled text string.
class AppleHeroMetadata extends StatelessWidget {
  const AppleHeroMetadata({
    super.key,
    required this.background,
    this.rating,
    this.year,
    this.category,
    this.classification,
  });

  final Color background;
  final double? rating;
  final String? year;
  final String? category;
  final String? classification;

  @override
  Widget build(BuildContext context) {
    final onArtwork =
        CoveCupertinoLayout.usesAndroidStyle(context) &&
        !AppleHomeCanvas.usesPhoneLayout(context);
    final foreground = appleHomeHeroForegroundBackground(context, background);
    final ink = onArtwork ? Colors.white : AppleHomeTypography.ink(foreground);
    final style = onArtwork
        ? CoveTextStyle.footnote
              .of(context)
              .copyWith(color: ink.withValues(alpha: .9))
        : AppleHomeTypography.metadata(context, foreground);
    final score = rating;
    final hasRating = score != null && score > 0;
    final parts = <Widget>[
      if (hasRating)
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.star_rounded,
              size: 13,
              color: onArtwork ? ink : const Color(0xFFFFCC1B),
            ),
            const SizedBox(width: 3),
            Text(score.toStringAsFixed(1), style: style),
          ],
        ),
      if (year?.trim().isNotEmpty == true) Text(year!.trim(), style: style),
      if (category?.trim().isNotEmpty == true)
        Text(category!.trim(), style: style),
      if (classification?.trim().isNotEmpty == true)
        Container(
          constraints: const BoxConstraints(minHeight: 16),
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
          decoration: BoxDecoration(
            border: Border.all(color: ink.withValues(alpha: .62)),
            borderRadius: BorderRadius.circular(4),
          ),
          child: Text(
            classification!.trim(),
            style: style.copyWith(fontSize: 10, height: 1.2),
          ),
        ),
    ];
    if (parts.isEmpty) return const SizedBox.shrink();
    return Semantics(
      label: [
        if (hasRating) '评分 ${score.toStringAsFixed(1)}',
        ?year,
        ?category,
        ?classification,
      ].join('，'),
      child: ExcludeSemantics(
        child: Wrap(
          alignment: onArtwork ? WrapAlignment.start : WrapAlignment.center,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 7,
          runSpacing: 4,
          children: [
            for (var index = 0; index < parts.length; index++) ...[
              if (index > 0) Text('·', style: style),
              parts[index],
            ],
          ],
        ),
      ),
    );
  }
}

class AppleHeroRating extends StatelessWidget {
  const AppleHeroRating({
    super.key,
    required this.background,
    this.communityRating,
    this.criticRating,
    this.tmdbRating,
    this.hasImdbId = false,
  });

  final Color background;
  final double? communityRating;
  final double? criticRating;
  final double? tmdbRating;
  final bool hasImdbId;

  @override
  Widget build(BuildContext context) {
    final String source;
    final String value;
    final String? brand;
    if (tmdbRating case final score? when score > 0) {
      source = 'TMDB';
      value = score.toStringAsFixed(1);
      brand = 'tmdb';
    } else if (communityRating case final score? when score > 0) {
      source = context.l10n.text('社区评分');
      value = score.toStringAsFixed(1);
      brand = hasImdbId ? 'imdb' : null;
    } else if (criticRating case final score? when score > 0) {
      source = context.l10n.text('媒体评分');
      value = '${score.round()}%';
      brand = 'rottentomatoes';
    } else {
      return const SizedBox.shrink();
    }

    final foreground = appleHomeHeroForegroundBackground(context, background);
    final style = AppleHomeTypography.metadata(
      context,
      foreground,
    ).copyWith(fontFeatures: const [ui.FontFeature.tabularFigures()]);
    return Semantics(
      label: '$source $value',
      excludeSemantics: true,
      child: Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 4,
        children: [
          if (brand != null)
            MediaBrandIcon(providerKey: brand, size: 15)
          else
            Icon(Icons.star_rounded, size: 15, color: style.color),
          Text(
            value,
            style: style.copyWith(color: AppleHomeTypography.ink(foreground)),
          ),
        ],
      ),
    );
  }
}

class AppleHomePageIndicators extends StatelessWidget {
  const AppleHomePageIndicators({
    super.key,
    required this.count,
    required this.activeIndex,
    required this.background,
  });

  final int count;
  final int activeIndex;
  final Color background;

  @override
  Widget build(BuildContext context) => Semantics(
    label: '${activeIndex + 1} / $count',
    child: ExcludeSemantics(
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          for (var index = 0; index < count; index++) ...[
            if (index > 0) const SizedBox(width: 5),
            AnimatedContainer(
              duration: MediaQuery.disableAnimationsOf(context)
                  ? Duration.zero
                  : const Duration(milliseconds: 180),
              width: index == activeIndex ? 20 : 6,
              height: 6,
              decoration: BoxDecoration(
                color: AppleHomeTypography.ink(
                  appleHomeHeroForegroundBackground(context, background),
                ).withValues(alpha: index == activeIndex ? .82 : .40),
                borderRadius: BorderRadius.circular(5),
              ),
            ),
          ],
        ],
      ),
    ),
  );
}
