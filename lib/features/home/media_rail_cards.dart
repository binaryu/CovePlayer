part of 'media_rail.dart';

class MediaPosterCard extends StatefulWidget {
  const MediaPosterCard({
    super.key,
    required this.server,
    required this.item,
    required this.showProgress,
    required this.onTap,
    this.onQuickPlay,
    this.quickPlayTooltip,
    this.onLongPress,
    this.onSecondaryTap,
    this.showFocus = false,
    this.landscape = false,
    this.showMediaType = true,
    this.showTechnicalTags = false,
    this.showRemainingTime = true,
    this.centerText = false,
    this.width,
    this.autofocus = false,
    this.onFocusChange,
  });

  final Server server;
  final MediaItem item;
  final bool showProgress;
  final VoidCallback onTap;
  final VoidCallback? onQuickPlay;
  final String? quickPlayTooltip;
  final VoidCallback? onLongPress;
  final VoidCallback? onSecondaryTap;
  final bool showFocus;
  final bool landscape;
  final bool showMediaType;
  final bool showTechnicalTags;
  final bool showRemainingTime;
  final bool centerText;
  final double? width;
  final bool autofocus;
  final ValueChanged<bool>? onFocusChange;

  @override
  State<MediaPosterCard> createState() => _MediaPosterCardState();
}

class _MediaPosterCardState extends State<MediaPosterCard> {
  var _keyboardFocused = false;
  var _hovered = false;

  @override
  Widget build(BuildContext context) {
    final duration = widget.item.runtimeTicks ?? 0;
    final progress = duration > 0
        ? (widget.item.resumeTicks ?? 0) / duration
        : 0.0;
    final theme = Theme.of(context);
    final fluentWindows =
        isWindowsDesktop &&
        CoveDesignSystemScope.of(context) == CoveInterfaceStyle.fluent;
    final showRatingBadge =
        !widget.landscape &&
        AppDisplayLayoutScope.showPosterRatingsOf(context) &&
        widget.item.rating != null;
    final unplayedEpisodeCount = widget.item.unplayedItemCount;
    final showUnplayedEpisodeBadge =
        !widget.landscape &&
        AppDisplayLayoutScope.showSeriesEpisodeCountsOf(context) &&
        widget.item.isSeries &&
        unplayedEpisodeCount != null &&
        unplayedEpisodeCount > 0;
    final showPlayedEpisodeBadge =
        !widget.landscape &&
        AppDisplayLayoutScope.showSeriesEpisodeCountsOf(context) &&
        widget.item.isSeries &&
        widget.item.isPlayed &&
        !showUnplayedEpisodeBadge;
    final tvLayout = DeviceLayout.isTv(context);
    final pointerLayout = kIsWeb || supportsDesktopPointerInteractions;
    final interactionStates = widget.showFocus || tvLayout || pointerLayout;
    final highlighted = interactionStates && (_keyboardFocused || _hovered);
    final borderRadius = CoveDesign.posterBorderRadius;
    final subtitle = _mediaCardSubtitle(
      widget.item,
      showProgress: widget.showProgress,
      showMediaType: widget.showMediaType,
      showTechnicalTags: widget.showTechnicalTags,
      showRemainingTime: widget.showRemainingTime,
      compactEpisodeCode:
          widget.showProgress &&
          !kIsWeb &&
          defaultTargetPlatform == TargetPlatform.android &&
          !tvLayout &&
          CoveDesignSystemScope.of(context) == CoveInterfaceStyle.material3,
      l10n: context.l10n,
    );
    final layout = AppDisplayLayoutScope.of(context);
    final quality = AppDisplayLayoutScope.imageQualityOf(context);
    final candidates = fluentWindows && widget.landscape && widget.item.type == 'Episode'
        ? MediaImageRequest.episodeCandidates(widget.server, widget.item, quality: quality)
        : const <MediaImageRequest>[];
    final image = candidates.firstOrNull ?? MediaImageRequest.bestAvailable(
      widget.server,
      widget.item,
      landscape: widget.landscape,
      role: widget.landscape ? MediaImageRole.episode : MediaImageRole.poster,
      quality: quality,
    );
    Widget fallback(int index) {
      if (index >= candidates.length) {
        return ColoredBox(
          color: fluentWindows
              ? CoveWindowsFluentTokens.contentSurface(theme.brightness)
              : theme.colorScheme.surfaceContainerHighest,
          child: Center(
            child: Icon(
              Icons.movie_outlined,
              size: 24,
              color: fluentWindows
                  ? (theme.brightness == Brightness.dark ? Colors.white30 : Colors.black38)
                  : null,
            ),
          ),
        );
      }
      final next = candidates[index];
      return CachedNetworkImage(
        imageUrl: next.uri.toString(),
        httpHeaders: next.headers,
        cacheKey: next.cacheKey,
        cacheManager: CoveImageCacheManager.instance,
        fit: BoxFit.cover,
        errorWidget: (_, _, _) => fallback(index + 1),
      );
    }
    final hoverActive = fluentWindows && _hovered;
    final focusActive = fluentWindows && _keyboardFocused;
    final hasDesktopActionCard =
        fluentWindows && widget.landscape && widget.onQuickPlay != null;
    final showQuickPlayButton =
        hasDesktopActionCard && (hoverActive || focusActive);
    final effectiveBorderRadius = fluentWindows
        ? BorderRadius.circular(10)
        : borderRadius;
    final brightness = theme.brightness;
    final isDark = brightness == Brightness.dark;
    final artworkFrameDecoration = fluentWindows
        ? BoxDecoration(
            borderRadius: effectiveBorderRadius,
            border: Border.all(
              color: focusActive
                  ? CoveWindowsFluentTokens.selectedIndicatorColor(brightness)
                  : hoverActive
                  ? (isDark
                        ? Colors.white.withValues(alpha: 0.26)
                        : Colors.black.withValues(alpha: 0.18))
                  : (isDark
                        ? Colors.white.withValues(alpha: 0.08)
                        : Colors.black.withValues(alpha: 0.07)),
              width: focusActive ? 1.5 : 1,
            ),
            boxShadow: hoverActive
                ? [
                    BoxShadow(
                      color: Colors.black.withValues(
                        alpha: isDark ? 0.36 : 0.12,
                      ),
                      blurRadius: 18,
                      offset: const Offset(0, 8),
                    ),
                  ]
                : null,
          )
        : null;
    final card = SizedBox(
      width:
          widget.width ??
          (widget.landscape ? layout.posterWidth * 1.55 : layout.posterWidth),
      child: Align(
        alignment: Alignment.topCenter,
        child: AnimatedScale(
          scale: hoverActive ? 1.02 : 1,
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOutCubic,
          alignment: Alignment.center,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            curve: Curves.easeOut,
            decoration: BoxDecoration(
              borderRadius: effectiveBorderRadius,
              border: !fluentWindows && highlighted
                  ? Border.all(
                      color: _keyboardFocused
                          ? theme.colorScheme.primary
                          : theme.colorScheme.outlineVariant,
                      width: _keyboardFocused ? 1.5 : 1,
                    )
                  : null,
              boxShadow: !fluentWindows && _keyboardFocused && widget.showFocus
                  ? [
                      BoxShadow(
                        color: theme.colorScheme.primary.withValues(alpha: .22),
                        blurRadius: 10,
                      ),
                    ]
                  : null,
            ),
            child: FocusableActionDetector(
              enabled: interactionStates,
              autofocus: widget.autofocus,
              shortcuts: coveActivationShortcuts,
              actions: <Type, Action<Intent>>{
                ActivateIntent: CallbackAction<ActivateIntent>(
                  onInvoke: (_) {
                    widget.onTap();
                    return null;
                  },
                ),
              },
              onShowFocusHighlight: (focused) {
                if (_keyboardFocused != focused && mounted) {
                  setState(() => _keyboardFocused = focused);
                }
                widget.onFocusChange?.call(focused);
              },
              mouseCursor: SystemMouseCursors.click,
              child: InkWell(
                borderRadius: effectiveBorderRadius,
                canRequestFocus: false,
                focusColor: Colors.transparent,
                hoverColor: fluentWindows ? Colors.transparent : null,
                splashColor: fluentWindows ? Colors.transparent : null,
                highlightColor: fluentWindows ? Colors.transparent : null,
                onHover: pointerLayout
                    ? (hovered) {
                        if (_hovered != hovered) {
                          setState(() => _hovered = hovered);
                        }
                      }
                    : null,
                onTap: widget.onTap,
                onLongPress: widget.onLongPress,
                onSecondaryTap: widget.onSecondaryTap,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: widget.centerText && !fluentWindows
                      ? CrossAxisAlignment.center
                      : CrossAxisAlignment.start,
                  children: [
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 180),
                      curve: Curves.easeOutCubic,
                      decoration: artworkFrameDecoration,
                      child: AspectRatio(
                        aspectRatio: widget.landscape ? 16 / 9 : 2 / 3,
                        child: ClipRSuperellipse(
                          borderRadius: fluentWindows
                              ? BorderRadius.circular(9)
                              : effectiveBorderRadius,
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              CachedNetworkImage(
                                imageUrl: image.uri.toString(),
                                httpHeaders: image.headers,
                                cacheKey: image.cacheKey,
                                cacheManager: CoveImageCacheManager.instance,
                                fit: BoxFit.cover,
                                fadeInDuration: const Duration(
                                  milliseconds: 220,
                                ),
                                fadeInCurve: Curves.easeOut,
                                placeholder: (_, _) => ColoredBox(
                                  color: fluentWindows
                                      ? CoveWindowsFluentTokens
                                            .contentSurfaceSecondary(brightness)
                                      : theme
                                            .colorScheme
                                            .surfaceContainerHighest,
                                ),
                                errorWidget: (_, _, _) => fallback(1),
                              ),
                              if (hasDesktopActionCard)
                                const DecoratedBox(
                                  decoration: BoxDecoration(
                                    gradient: LinearGradient(
                                      begin: Alignment.topCenter,
                                      end: Alignment.bottomCenter,
                                      stops: [0.24, 1],
                                      colors: [
                                        Color(0x00000000),
                                        Color(0xE0000000),
                                      ],
                                    ),
                                  ),
                                ),
                              if (hasDesktopActionCard)
                                PositionedDirectional(
                                  start: 12,
                                  end: showQuickPlayButton ? 46 : 12,
                                  bottom: 11,
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(widget.item.title, maxLines: 1, overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w600)),
                                      if (subtitle.isNotEmpty)
                                        Text(subtitle, maxLines: 1, overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(color: Colors.white70, fontSize: 12)),
                                    ],
                                  ),
                                ),
                              if (fluentWindows && showRatingBadge)
                                PositionedDirectional(
                                  top: 7,
                                  start: 7,
                                  child: IgnorePointer(
                                    child: AnimatedOpacity(
                                      opacity: (hoverActive || focusActive)
                                          ? 1.0
                                          : 0.0,
                                      duration: const Duration(
                                        milliseconds: 160,
                                      ),
                                      curve: Curves.easeOut,
                                      child: _PosterRatingBadge(
                                        rating: widget.item.rating!,
                                      ),
                                    ),
                                  ),
                                ),
                              if (showUnplayedEpisodeBadge)
                                PositionedDirectional(
                                  top: 7,
                                  end: 7,
                                  child: _PosterUnplayedBadge(
                                    value: unplayedEpisodeCount,
                                  ),
                                ),
                              if (showPlayedEpisodeBadge)
                                const PositionedDirectional(
                                  top: 7,
                                  end: 7,
                                  child: _PosterPlayedBadge(),
                                ),
                              if (widget.showProgress && progress > 0)
                                Align(
                                  alignment: Alignment.bottomCenter,
                                  child: LinearProgressIndicator(
                                    value: progress.clamp(0, 1).toDouble(),
                                    minHeight: 3,
                                    backgroundColor: hasDesktopActionCard
                                        ? Colors.white24
                                        : null,
                                  ),
                                ),
                              if (hasDesktopActionCard)
                                PositionedDirectional(
                                  end: 8,
                                  bottom: widget.showProgress && progress > 0
                                      ? 10
                                      : 8,
                                  child: IgnorePointer(
                                    ignoring: !showQuickPlayButton,
                                    child: AnimatedOpacity(
                                      opacity: showQuickPlayButton
                                          ? (hoverActive || focusActive
                                                ? 1.0
                                                : 0.80)
                                          : 0.0,
                                      duration: const Duration(
                                        milliseconds: 160,
                                      ),
                                      child: AnimatedScale(
                                        scale: (hoverActive || focusActive)
                                            ? 1.06
                                            : 1.0,
                                        duration: const Duration(
                                          milliseconds: 160,
                                        ),
                                        curve: Curves.easeOutCubic,
                                        child: Tooltip(
                                          message:
                                              widget.quickPlayTooltip ??
                                              context.l10n.text('继续播放'),
                                          child: Material(
                                            key: ValueKey(
                                              'media-card-quick-play-${widget.item.id}',
                                            ),
                                            color:
                                                (hoverActive || focusActive)
                                                ? const Color(0xF5FFFFFF)
                                                : (isDark
                                                      ? const Color(0xCC1E1E1E)
                                                      : const Color(
                                                          0xEBFFFFFF,
                                                        )),
                                            shape: const CircleBorder(),
                                            elevation:
                                                (hoverActive || focusActive)
                                                ? 4
                                                : 2,
                                            child: InkWell(
                                              customBorder:
                                                  const CircleBorder(),
                                              onTap: widget.onQuickPlay,
                                              child: SizedBox.square(
                                                dimension: 32,
                                                child: Icon(
                                                  Icons.play_arrow_rounded,
                                                  size: 19,
                                                  color:
                                                      (hoverActive ||
                                                          focusActive)
                                                      ? const Color(0xFF141414)
                                                      : (isDark
                                                            ? Colors.white
                                                            : const Color(
                                                                0xFF1F1F1F,
                                                              )),
                                                ),
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              if (!fluentWindows && showRatingBadge)
                                PositionedDirectional(
                                  end: 6,
                                  bottom: widget.showProgress && progress > 0
                                      ? 10
                                      : 8,
                                  child: _PosterRatingBadge(
                                    rating: widget.item.rating!,
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    if (fluentWindows && !widget.landscape)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(2, 8, 2, 2),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              widget.item.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodyMedium?.copyWith(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            if (widget.item.year != null ||
                                subtitle.isNotEmpty) ...[
                              const SizedBox(height: 2),
                              Text(
                                widget.item.year?.toString() ?? subtitle,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 11.5,
                                  height: 1.2,
                                  color: theme.colorScheme.onSurfaceVariant,
                                  fontFeatures: const [
                                    FontFeature.tabularFigures(),
                                  ],
                                ),
                              ),
                            ],
                          ],
                        ),
                      )
                    else if (!hasDesktopActionCard) ...[
                      const SizedBox(height: 8),
                      Text(
                        widget.item.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        textAlign: widget.centerText ? TextAlign.center : null,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      if (subtitle.isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Text(
                          subtitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: widget.centerText
                              ? TextAlign.center
                              : null,
                          style: theme.textTheme.bodySmall,
                        ),
                      ],
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
    return card;
  }
}

class _PosterUnplayedBadge extends StatelessWidget {
  const _PosterUnplayedBadge({required this.value});

  final int value;

  @override
  Widget build(BuildContext context) {
    final textStyle = Theme.of(context).textTheme.labelSmall?.copyWith(
      color: Colors.white,
      fontSize: 11,
      height: 1,
      fontWeight: FontWeight.w700,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    final label = value > 99 ? '99+' : '$value';
    final isFluentWindows =
        isWindowsDesktop &&
        CoveDesignSystemScope.of(context) == CoveInterfaceStyle.fluent;
    return Container(
      constraints: const BoxConstraints(minWidth: 22, minHeight: 22),
      alignment: Alignment.center,
      padding: const EdgeInsets.symmetric(horizontal: 6),
      decoration: BoxDecoration(
        color: isFluentWindows
            ? const Color(0xFF3F3F46)
            : const Color(0xFF2F88FF),
        borderRadius: BorderRadius.circular(isFluentWindows ? 999 : 10),
        boxShadow: isFluentWindows
            ? null
            : [
                BoxShadow(
                  color: Colors.black.withValues(alpha: .45),
                  blurRadius: 4,
                  offset: const Offset(0, 1),
                ),
              ],
      ),
      child: Text(label, maxLines: 1, softWrap: false, style: textStyle),
    );
  }
}

class _PosterPlayedBadge extends StatelessWidget {
  const _PosterPlayedBadge();

  @override
  Widget build(BuildContext context) => Container(
    width: 20,
    height: 20,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      color: const Color(0xFF37B24D),
      shape: BoxShape.circle,
      boxShadow: [
        BoxShadow(
          color: Colors.black.withValues(alpha: .45),
          blurRadius: 4,
          offset: const Offset(0, 1),
        ),
      ],
    ),
    child: const Icon(Icons.check_rounded, size: 12, color: Colors.white),
  );
}

class _PosterRatingBadge extends StatelessWidget {
  const _PosterRatingBadge({required this.rating});

  final double rating;

  @override
  Widget build(BuildContext context) {
    final isFluentWindows =
        isWindowsDesktop &&
        CoveDesignSystemScope.of(context) == CoveInterfaceStyle.fluent;
    final brightness = Theme.of(context).brightness;
    final isDark = brightness == Brightness.dark;
    if (isFluentWindows) {
      final fg = isDark ? Colors.white : const Color(0xFF262626);
      return Container(
        constraints: const BoxConstraints(minHeight: 20),
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        decoration: BoxDecoration(
          color: isDark ? const Color(0xC2141414) : const Color(0xF0FFFFFF),
          borderRadius: BorderRadius.circular(5),
          border: Border.all(
            color: isDark
                ? Colors.white.withValues(alpha: 0.14)
                : Colors.black.withValues(alpha: 0.10),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.star_rounded, size: 12, color: Color(0xFFF5B742)),
            const SizedBox(width: 2.5),
            Text(
              rating.toStringAsFixed(1),
              maxLines: 1,
              softWrap: false,
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: fg,
                fontSize: 11,
                height: 1,
                fontWeight: FontWeight.w700,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
      );
    }

    final textStyle = Theme.of(context).textTheme.labelSmall?.copyWith(
      color: Colors.white,
      fontSize: 11,
      height: 1,
      fontWeight: FontWeight.w700,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    return Container(
      constraints: const BoxConstraints(minWidth: 28, minHeight: 20),
      alignment: Alignment.center,
      padding: const EdgeInsets.symmetric(horizontal: 5),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: .68),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: Colors.white.withValues(alpha: .14)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: .22),
            blurRadius: 3,
            offset: const Offset(0, 1),
          ),
        ],
      ),
      child: Text(
        rating.toStringAsFixed(1),
        maxLines: 1,
        softWrap: false,
        style: textStyle,
      ),
    );
  }
}

/// Returns the stable grid ratio used by [MediaPosterCard] at a concrete
/// column width. The metadata allowance follows the rendered typography so a
/// two-line title and subtitle fit at every supported text scale.
double mediaPosterCardAspectRatioForWidth(
  BuildContext context,
  double width, {
  bool landscape = false,
}) {
  final imageHeight = landscape ? width * 9 / 16 : width * 1.5;
  final isFluentWindows =
      isWindowsDesktop &&
      CoveDesignSystemScope.of(context) == CoveInterfaceStyle.fluent;
  final totalHeight =
      imageHeight +
      (isFluentWindows && !landscape
          ? 64.0
          : mediaPosterCardTextHeight(context));
  return width / totalHeight;
}

String _mediaCardSubtitle(
  MediaItem item, {
  required bool showProgress,
  bool showMediaType = true,
  bool showTechnicalTags = false,
  bool showRemainingTime = true,
  bool compactEpisodeCode = false,
  required CoveLocalizations l10n,
}) {
  final episodeLabel =
      item.parentIndexNumber != null && item.indexNumber != null
      ? 'S${item.parentIndexNumber}${compactEpisodeCode ? '' : ' · '}E${item.indexNumber}'
      : null;
  if (showRemainingTime &&
      showProgress &&
      item.runtimeTicks != null &&
      item.resumeTicks != null) {
    final remaining = item.runtimeTicks! - item.resumeTicks!;
    final minutes = (remaining / 600000000).ceil();
    if (minutes > 0) {
      final remainingText = l10n.format('剩余 {minutes} 分钟', {'minutes': minutes});
      return episodeLabel != null
          ? '$episodeLabel · $remainingText'
          : remainingText;
    }
  }
  if (episodeLabel != null) {
    return episodeLabel;
  }
  final values = <String>[
    if (item.year != null) item.year.toString(),
    if (showMediaType && item.type == 'Movie') l10n.text('电影'),
    if (showMediaType && item.type == 'Series') l10n.text('剧集'),
    if (showTechnicalTags) ...item.technicalTags,
  ];
  return values.join(' · ');
}

/// A dense media row used when a page needs comparison-friendly scanning.
/// Keep the image and row height stable so loading and long titles do not
/// move neighboring content.

double mediaPosterCardTextHeight(BuildContext context) {
  final scale = MediaQuery.textScalerOf(context).scale(1);
  return (78 * scale).clamp(78.0, 112.0).toDouble();
}
