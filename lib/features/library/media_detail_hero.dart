part of 'media_detail_page.dart';

class _DetailHeroPlaceholder extends StatelessWidget {
  const _DetailHeroPlaceholder({required this.loading});

  final bool loading;

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: Theme.of(context).colorScheme.surface,
    child: Center(
      child: loading
          ? const SizedBox.square(
              dimension: 28,
              child: CircularProgressIndicator(strokeWidth: 2.5),
            )
          : Icon(
              Icons.movie_outlined,
              size: 52,
              color: Theme.of(context).colorScheme.outline,
            ),
    ),
  );
}

class _DetailLoadingBody extends StatelessWidget {
  const _DetailLoadingBody();

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.surfaceContainerHighest;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(width: 220, height: 28, color: color),
        const SizedBox(height: 14),
        Container(width: 150, height: 16, color: color),
        const SizedBox(height: 24),
        Container(width: double.infinity, height: 48, color: color),
        const SizedBox(height: 28),
        Container(width: 96, height: 22, color: color),
        const SizedBox(height: 12),
        Container(width: double.infinity, height: 72, color: color),
      ],
    );
  }
}

class _DetailHero extends StatefulWidget {
  const _DetailHero({
    required this.server,
    required this.detail,
    this.showLogo = true,
    this.logoDetail,
    // Keep the legacy hero option intact for the non-Cupertino presentation.
    // ignore: unused_element_parameter
    this.preferPortraitArtwork = false,
    this.backgroundColor,
    this.artworkTint,
    this.onImageReady,
  });
  final Server server;
  final MediaDetail detail;
  final bool showLogo;
  final MediaItem? logoDetail;
  final bool preferPortraitArtwork;
  final Color? backgroundColor;
  final Color? artworkTint;
  final ValueChanged<ImageProvider>? onImageReady;

  @override
  State<_DetailHero> createState() => _DetailHeroState();
}

class _DetailHeroState extends State<_DetailHero> {
  var _imageLoaded = false;
  var _imageFailed = false;

  @override
  void didUpdateWidget(covariant _DetailHero oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.server.id != widget.server.id ||
        oldWidget.detail.id != widget.detail.id ||
        oldWidget.detail.primaryImageTag != widget.detail.primaryImageTag ||
        oldWidget.detail.backdropImageTag != widget.detail.backdropImageTag ||
        oldWidget.preferPortraitArtwork != widget.preferPortraitArtwork ||
        oldWidget.detail.imageBaseUrl != widget.detail.imageBaseUrl) {
      _imageLoaded = false;
      _imageFailed = false;
    }
  }

  void _markImageLoaded() {
    if (!mounted || (_imageLoaded && !_imageFailed)) return;
    setState(() {
      _imageLoaded = true;
      _imageFailed = false;
    });
  }

  void _markImageFailed() {
    if (!mounted || (_imageLoaded && _imageFailed)) return;
    setState(() {
      _imageLoaded = true;
      _imageFailed = true;
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final heroSurfaceColor =
        widget.backgroundColor ?? theme.colorScheme.surface;
    final transitionColor = widget.artworkTint ?? heroSurfaceColor;
    final imageServer = widget.detail.imageBaseUrl == null
        ? widget.server
        : widget.server.copyWith(url: widget.detail.imageBaseUrl);
    final logoDetail = widget.logoDetail ?? widget.detail;
    final logo =
        widget.showLogo && logoDetail.logoImageTag?.trim().isNotEmpty == true
        ? MediaImageRequest.logo(
            widget.server,
            logoDetail,
            quality: AppDisplayLayoutScope.imageQualityOf(context),
          )
        : null;
    final image = MediaImageRequest.bestAvailable(
      imageServer,
      widget.detail,
      landscape: !widget.preferPortraitArtwork,
      role: MediaImageRole.detailHero,
      quality: AppDisplayLayoutScope.imageQualityOf(context),
    );
    final gradient = _imageLoaded
        ? LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            stops: const [0, .18, .40, .66, .84, 1],
            colors: [
              Colors.black.withValues(alpha: .28),
              Colors.transparent,
              Colors.transparent,
              transitionColor.withValues(alpha: .22),
              transitionColor.withValues(alpha: .82),
              heroSurfaceColor,
            ],
          )
        : const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            stops: [0, .18, .40, .66, .84, 1],
            colors: [
              Colors.transparent,
              Colors.transparent,
              Colors.transparent,
              Colors.transparent,
              Colors.transparent,
              Colors.transparent,
            ],
          );
    return Stack(
      fit: StackFit.expand,
      children: [
        ColoredBox(color: heroSurfaceColor),
        AnimatedOpacity(
          opacity: _imageLoaded ? 1 : 0,
          duration: const Duration(milliseconds: 420),
          curve: Curves.easeOutCubic,
          child: CachedNetworkImage(
            imageUrl: image.uri.toString(),
            httpHeaders: image.headers,
            cacheKey: image.cacheKey,
            cacheManager: CoveImageCacheManager.instance,
            fit: BoxFit.cover,
            imageBuilder: (_, provider) {
              WidgetsBinding.instance.addPostFrameCallback((_) {
                _markImageLoaded();
                widget.onImageReady?.call(provider);
              });
              return Image(
                image: provider,
                fit: BoxFit.cover,
                alignment: Alignment.center,
                filterQuality: FilterQuality.high,
              );
            },
            fadeInDuration: Duration.zero,
            placeholder: (_, _) => const SizedBox.expand(),
            errorWidget: (_, _, _) {
              WidgetsBinding.instance.addPostFrameCallback((_) {
                _markImageFailed();
              });
              return ColoredBox(
                color: Colors.transparent,
                child: Center(
                  child: Icon(
                    Icons.movie_outlined,
                    size: 52,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              );
            },
          ),
        ),
        AnimatedContainer(
          duration: const Duration(milliseconds: 450),
          curve: Curves.easeOutCubic,
          decoration: BoxDecoration(gradient: gradient),
          child: const SizedBox.expand(),
        ),
        if (logo != null)
          PositionedDirectional(
            start: 24,
            bottom: 30,
            child: Semantics(
              image: true,
              label: logoDetail.name,
              child: SizedBox(
                width:
                    MediaQuery.sizeOf(context).width
                        .clamp(180.0, 360.0)
                        .toDouble() *
                    .72,
                height: 86,
                child: CachedNetworkImage(
                  key: ValueKey(logo.cacheKey),
                  imageUrl: logo.uri.toString(),
                  httpHeaders: logo.headers,
                  cacheKey: logo.cacheKey,
                  cacheManager: CoveImageCacheManager.instance,
                  fit: BoxFit.contain,
                  alignment: Alignment.bottomLeft,
                  placeholder: (_, _) => const SizedBox.shrink(),
                  errorWidget: (_, _, _) => const SizedBox.shrink(),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

// A detail owns its artwork state. In particular, a pushed detail must not
// replace the artwork used by the page underneath it when the route is popped.
class _CupertinoDetailArtworkScope extends StatefulWidget {
  const _CupertinoDetailArtworkScope({
    required this.preferences,
    required this.image,
    required this.color,
    required this.child,
  });

  final AppPreferences preferences;
  final ImageProvider? image;
  final Color? color;
  final Widget child;

  @override
  State<_CupertinoDetailArtworkScope> createState() =>
      _CupertinoDetailArtworkScopeState();
}

class _CupertinoDetailArtworkScopeState
    extends State<_CupertinoDetailArtworkScope> {
  late final ValueNotifier<CoveCupertinoArtwork> _artwork;

  @override
  void initState() {
    super.initState();
    _artwork = ValueNotifier(CoveCupertinoArtwork(widget.image, widget.color));
  }

  @override
  void didUpdateWidget(_CupertinoDetailArtworkScope oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.image != widget.image || oldWidget.color != widget.color) {
      _artwork.value = CoveCupertinoArtwork(widget.image, widget.color);
    }
  }

  @override
  void dispose() {
    _artwork.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => CoveCupertinoGeneralScope(
    preferences: widget.preferences,
    notifier: _artwork,
    child: widget.child,
  );
}

List<MediaImageRequest> _cupertinoDetailHeroRequests(
  Server server,
  MediaItem item,
  ImageQuality quality,
) {
  final requests = <MediaImageRequest>[];
  void add(MediaImageRequest request) {
    if (requests.every((candidate) => candidate.cacheKey != request.cacheKey)) {
      requests.add(request);
    }
  }

  if (item.backdropImageTag?.trim().isNotEmpty == true) {
    add(
      MediaImageRequest.backdrop(
        server,
        item,
        role: MediaImageRole.detailHero,
        quality: quality,
      ),
    );
  }
  if (item.parentBackdropItemId?.trim().isNotEmpty == true &&
      item.parentBackdropImageTag?.trim().isNotEmpty == true) {
    add(
      MediaImageRequest.backdropForId(
        server,
        itemId: item.parentBackdropItemId!.trim(),
        backdropImageTag: item.parentBackdropImageTag!.trim(),
        imageBaseUrl: item.imageBaseUrl,
        role: MediaImageRole.detailHero,
        quality: quality,
      ),
    );
  }
  if (item.primaryImageTag?.trim().isNotEmpty == true) {
    add(
      MediaImageRequest.primary(
        server,
        item,
        role: MediaImageRole.detailHero,
        quality: quality,
      ),
    );
  }
  if (item.seriesId?.trim().isNotEmpty == true &&
      item.seriesPrimaryImageTag?.trim().isNotEmpty == true) {
    add(
      MediaImageRequest.primaryForId(
        server,
        itemId: item.seriesId!.trim(),
        primaryImageTag: item.seriesPrimaryImageTag!.trim(),
        imageBaseUrl: item.imageBaseUrl,
        role: MediaImageRole.detailHero,
        quality: quality,
      ),
    );
  }
  // Some servers can return a Primary image even without advertising a tag.
  // It is still an authenticated, server-owned request, not a fabricated image.
  if (requests.isEmpty) {
    add(
      MediaImageRequest.primary(
        server,
        item,
        role: MediaImageRole.detailHero,
        quality: quality,
      ),
    );
  }
  return requests;
}

class _CupertinoDetailHero extends StatefulWidget {
  const _CupertinoDetailHero({
    super.key,
    required this.requests,
    required this.onImageReady,
    required this.onImagesUnavailable,
  });

  final List<MediaImageRequest> requests;
  final ValueChanged<ImageProvider> onImageReady;
  final VoidCallback onImagesUnavailable;

  @override
  State<_CupertinoDetailHero> createState() => _CupertinoDetailHeroState();
}

class _CupertinoDetailHeroState extends State<_CupertinoDetailHero> {
  var _requestIndex = 0;
  var _allFailed = false;
  ImageProvider? _loadedImage;

  void _imageReady(int index, ImageProvider image) {
    if (!mounted ||
        _allFailed ||
        index != _requestIndex ||
        _loadedImage == image) {
      return;
    }
    setState(() => _loadedImage = image);
    widget.onImageReady(image);
  }

  void _imageFailed(int index) {
    if (!mounted || _allFailed || index != _requestIndex) return;
    setState(() {
      _loadedImage = null;
      if (_requestIndex + 1 < widget.requests.length) {
        _requestIndex++;
      } else {
        _allFailed = true;
      }
    });
    widget.onImagesUnavailable();
  }

  @override
  Widget build(BuildContext context) {
    if (_allFailed || widget.requests.isEmpty) {
      return Align(
        alignment: const Alignment(0, -.35),
        child: Icon(
          cupertino.CupertinoIcons.film,
          size: 40,
          color: cupertino.CupertinoColors.tertiaryLabel.resolveFrom(context),
        ),
      );
    }
    final index = _requestIndex;
    final request = widget.requests[index];
    return AnimatedOpacity(
      opacity: _loadedImage == null ? 0 : 1,
      duration: CoveMotion.duration(
        context,
        standard: const Duration(milliseconds: 320),
        reduced: const Duration(milliseconds: 80),
      ),
      curve: Curves.easeOut,
      // Fade to transparency, not to a guessed solid color. The pixels under
      // the fade are the very same backdrop used by the rest of this page.
      child: ShaderMask(
        blendMode: BlendMode.dstIn,
        shaderCallback: (bounds) => const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          stops: [0, .48, .82, 1],
          colors: [
            Colors.white,
            Colors.white,
            Color(0x3DFFFFFF),
            Colors.transparent,
          ],
        ).createShader(bounds),
        child: CachedNetworkImage(
          key: ValueKey(request.cacheKey),
          imageUrl: request.uri.toString(),
          httpHeaders: request.headers,
          cacheKey: request.cacheKey,
          cacheManager: CoveImageCacheManager.instance,
          fit: BoxFit.cover,
          fadeInDuration: Duration.zero,
          imageBuilder: (_, provider) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              _imageReady(index, provider);
            });
            return Image(
              image: provider,
              fit: BoxFit.cover,
              alignment: Alignment.topCenter,
              filterQuality: FilterQuality.high,
              excludeFromSemantics: true,
            );
          },
          placeholder: (_, _) => const SizedBox.expand(),
          errorWidget: (_, _, _) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              _imageFailed(index);
            });
            return const SizedBox.expand();
          },
        ),
      ),
    );
  }
}

class _DetailHeroActions extends StatelessWidget {
  const _DetailHeroActions({
    required this.isFavorite,
    required this.isUpdatingFavorite,
    required this.onToggleFavorite,
    required this.isPlayed,
    required this.isUpdatingPlayed,
    required this.onSetPlayed,
    required this.offlineDownload,
    required this.isUpdatingOfflineDownload,
    required this.onOfflineDownload,
    required this.isBatchDownload,
    required this.isPreparingDownloadPlan,
    required this.hasResume,
    required this.isResumeHidden,
    required this.isUpdatingResume,
    required this.onPlayFromBeginning,
    required this.onHideFromResume,
  });

  final bool isFavorite;
  final bool isUpdatingFavorite;
  final Future<void> Function() onToggleFavorite;
  final bool isPlayed;
  final bool isUpdatingPlayed;
  final Future<void> Function(bool played)? onSetPlayed;
  final OfflineDownload? offlineDownload;
  final bool isUpdatingOfflineDownload;
  final Future<void> Function()? onOfflineDownload;
  final bool isBatchDownload;
  final bool isPreparingDownloadPlan;
  final bool hasResume;
  final bool isResumeHidden;
  final bool isUpdatingResume;
  final VoidCallback? onPlayFromBeginning;
  final Future<void> Function()? onHideFromResume;

  @override
  Widget build(BuildContext context) {
    final canHideFromResume =
        hasResume && !isResumeHidden && onHideFromResume != null;
    final hasMoreActions = onOfflineDownload != null || canHideFromResume;
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        if (onSetPlayed != null)
          _HeroActionButton(
            key: const ValueKey('hero-mark-played-action'),
            tooltip: context.l10n.text(isPlayed ? '标为未看' : '标为已看'),
            label: context.l10n.text(isPlayed ? '已看' : '未看'),
            selected: isPlayed,
            onPressed: isUpdatingPlayed
                ? null
                : () => unawaited(onSetPlayed!(!isPlayed)),
            icon: isUpdatingPlayed
                ? const SizedBox.square(
                    dimension: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Icon(
                    isPlayed
                        ? Icons.check_circle_rounded
                        : Icons.check_circle_outline_rounded,
                  ),
          ),
        _HeroActionButton(
          key: const ValueKey('hero-favorite-action'),
          tooltip: context.l10n.text(isFavorite ? '取消收藏' : '收藏'),
          label: context.l10n.text(isFavorite ? '已收藏' : '收藏'),
          selected: isFavorite,
          onPressed: isUpdatingFavorite
              ? null
              : () => unawaited(onToggleFavorite()),
          icon: isUpdatingFavorite
              ? const SizedBox.square(
                  dimension: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : Icon(isFavorite ? Icons.favorite : Icons.favorite_border),
        ),
        if (hasMoreActions)
          _HeroMoreActionsButton(
            offlineDownload: offlineDownload,
            isUpdatingOfflineDownload: isUpdatingOfflineDownload,
            onOfflineDownload: onOfflineDownload,
            isBatchDownload: isBatchDownload,
            isPreparingDownloadPlan: isPreparingDownloadPlan,
            hasResume: hasResume,
            isUpdatingResume: isUpdatingResume,
            onHideFromResume: canHideFromResume ? onHideFromResume : null,
          ),
      ],
    );
  }
}

class _HeroMoreActionsButton extends StatelessWidget {
  const _HeroMoreActionsButton({
    required this.offlineDownload,
    required this.isUpdatingOfflineDownload,
    required this.onOfflineDownload,
    required this.isBatchDownload,
    required this.isPreparingDownloadPlan,
    required this.hasResume,
    required this.isUpdatingResume,
    required this.onHideFromResume,
  });

  final OfflineDownload? offlineDownload;
  final bool isUpdatingOfflineDownload;
  final Future<void> Function()? onOfflineDownload;
  final bool isBatchDownload;
  final bool isPreparingDownloadPlan;
  final bool hasResume;
  final bool isUpdatingResume;
  final Future<void> Function()? onHideFromResume;

  @override
  Widget build(BuildContext context) {
    final text = context.l10n;
    return CoveMenuButton(
      actions: [
        if (onOfflineDownload != null)
          CoveMenuAction(
            key: const ValueKey('hero-download-action'),
            onPressed: isUpdatingOfflineDownload || isPreparingDownloadPlan
                ? null
                : () => unawaited(onOfflineDownload!()),
            icon: _offlineActionIcon(offlineDownload),
            label: _offlineActionLabel(
              text,
              offlineDownload,
              isBatchDownload: isBatchDownload,
            ),
          ),
        if (hasResume && onHideFromResume != null)
          CoveMenuAction(
            key: const ValueKey('hero-hide-from-resume-action'),
            onPressed: isUpdatingResume
                ? null
                : () => unawaited(onHideFromResume!()),
            icon: Icons.remove_circle_outline,
            label: text.text('从继续观看中移除'),
          ),
      ],
      builder: (context, onPressed, isOpen) => _HeroActionButton(
        key: const ValueKey('hero-more-actions'),
        tooltip: text.text('更多操作'),
        onPressed: onPressed,
        icon: const Icon(Icons.more_horiz_rounded),
      ),
    );
  }
}

class _HeroActionButton extends StatelessWidget {
  const _HeroActionButton({
    super.key,
    required this.tooltip,
    required this.onPressed,
    required this.icon,
    this.label,
    this.selected = false,
  });

  final String tooltip;
  final VoidCallback? onPressed;
  final Widget icon;
  final String? label;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    if (CoveDesignSystemScope.of(context) == CoveInterfaceStyle.fluent &&
        label != null) {
      return fluent.Tooltip(
        message: tooltip,
        child: SizedBox(
          height: 40,
          child: fluent.ToggleButton(
            checked: selected,
            semanticLabel: tooltip,
            onChanged: onPressed == null ? null : (_) => onPressed!(),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconTheme.merge(
                  data: const IconThemeData(size: 20),
                  child: icon,
                ),
                const SizedBox(width: 7),
                Text(label!),
              ],
            ),
          ),
        ),
      );
    }
    return CoveIconButton(tooltip: tooltip, onPressed: onPressed, icon: icon);
  }
}

String _offlineActionLabel(
  CoveLocalizations text,
  OfflineDownload? download, {
  required bool isBatchDownload,
}) {
  if (isBatchDownload) return text.text('下载本季');
  return text.text(switch (download?.state) {
    OfflineDownloadState.completed => '删除离线媒体',
    OfflineDownloadState.downloading ||
    OfflineDownloadState.waitingForWifi ||
    OfflineDownloadState.queued => '取消下载',
    OfflineDownloadState.paused => '恢复下载',
    OfflineDownloadState.failed => '重试下载',
    _ => '下载到设备',
  });
}

IconData _offlineActionIcon(OfflineDownload? download) =>
    switch (download?.state) {
      OfflineDownloadState.completed => Icons.offline_pin_outlined,
      OfflineDownloadState.downloading ||
      OfflineDownloadState.waitingForWifi ||
      OfflineDownloadState.queued => Icons.downloading_outlined,
      OfflineDownloadState.paused => Icons.play_arrow_outlined,
      OfflineDownloadState.failed => Icons.refresh_outlined,
      _ => Icons.download_outlined,
    };

class _MetadataLine extends StatelessWidget {
  const _MetadataLine({required this.detail});
  final MediaDetail detail;

  @override
  Widget build(BuildContext context) {
    final duration = _mediaDurationLabel(detail);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final values = <Widget>[
      if (detail.rating != null)
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.star_rounded, size: 17, color: scheme.primary),
            const SizedBox(width: 3),
            Text(detail.rating!.toStringAsFixed(1)),
          ],
        ),
      if (detail.officialRating?.trim().isNotEmpty == true)
        Text(detail.officialRating!.trim()),
      if (detail.year != null) Text('${detail.year}'),
      if (duration != null) Text(duration),
      if (detail.genres.isNotEmpty) Text(detail.genres.take(4).join(' · ')),
    ];
    return DefaultTextStyle.merge(
      style: theme.textTheme.bodyMedium,
      child: Wrap(spacing: 8, runSpacing: 4, children: values),
    );
  }
}
