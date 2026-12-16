part of 'server_home_page.dart';

class _AndroidFeaturedMedia extends StatefulWidget {
  const _AndroidFeaturedMedia({
    super.key,
    required this.server,
    required this.item,
    required this.onTap,
    required this.onArtworkLoaded,
    required this.onArtworkProvider,
    this.surfaceColor,
  });

  final Server server;
  final MediaItem item;
  final VoidCallback onTap;
  final VoidCallback onArtworkLoaded;
  final ValueChanged<ImageProvider> onArtworkProvider;
  final Color? surfaceColor;

  @override
  State<_AndroidFeaturedMedia> createState() => _AndroidFeaturedMediaState();
}

class _AndroidFeaturedMediaState extends State<_AndroidFeaturedMedia> {
  var _imageLoaded = false;

  @override
  void didUpdateWidget(covariant _AndroidFeaturedMedia oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.server.id != widget.server.id ||
        oldWidget.item.id != widget.item.id ||
        oldWidget.item.primaryImageTag != widget.item.primaryImageTag ||
        oldWidget.item.backdropImageTag != widget.item.backdropImageTag) {
      _imageLoaded = false;
    }
  }

  void _markImageLoaded() {
    if (!mounted || _imageLoaded) return;
    setState(() => _imageLoaded = true);
  }

  @override
  Widget build(BuildContext context) {
    final pageSurfaceColor =
        widget.surfaceColor ?? Theme.of(context).colorScheme.surface;
    final imageQuality = AppDisplayLayoutScope.imageQualityOf(context);
    final hasBackdropImage =
        widget.item.backdropImageTag?.trim().isNotEmpty == true;
    final image = hasBackdropImage
        ? MediaImageRequest.backdrop(
            widget.server,
            widget.item,
            role: MediaImageRole.featuredHero,
            quality: imageQuality,
          )
        : MediaImageRequest.primary(
            widget.server,
            widget.item,
            role: MediaImageRole.featuredHero,
            quality: imageQuality,
          );
    final gradient = LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      stops: const [0, .24, .60, .78, .92, 1],
      colors: [
        Colors.black.withValues(alpha: .54),
        Colors.transparent,
        pageSurfaceColor.withValues(alpha: 0),
        pageSurfaceColor.withValues(alpha: .16),
        pageSurfaceColor.withValues(alpha: .72),
        pageSurfaceColor,
      ],
    );

    return Semantics(
      button: true,
      label: widget.item.title,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: widget.onTap,
          child: Stack(
            fit: StackFit.expand,
            children: [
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
                      if (!mounted) return;
                      _markImageLoaded();
                      widget.onArtworkLoaded();
                      widget.onArtworkProvider(provider);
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
                      if (!mounted) return;
                      _markImageLoaded();
                      widget.onArtworkLoaded();
                    });
                    return const ColoredBox(
                      color: Colors.transparent,
                      child: Center(
                        child: Icon(
                          Icons.movie_outlined,
                          size: 48,
                          color: Colors.white,
                        ),
                      ),
                    );
                  },
                ),
              ),
              if (_imageLoaded)
                AnimatedContainer(
                  duration: const Duration(milliseconds: 450),
                  curve: Curves.easeOutCubic,
                  decoration: BoxDecoration(gradient: gradient),
                  child: const SizedBox.expand(),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AndroidFeaturedCaption extends StatelessWidget {
  const _AndroidFeaturedCaption({
    required this.server,
    required this.item,
    required this.onTap,
    required this.surfaceColor,
  });

  final Server server;
  final MediaItem item;
  final VoidCallback onTap;
  final Color surfaceColor;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final foreground =
        ThemeData.estimateBrightnessForColor(surfaceColor) == Brightness.light
        ? theme.colorScheme.brightness == Brightness.light
              ? theme.colorScheme.onSurface
              : const Color(0xFF1D232D)
        : Colors.white;
    final heroMutedForeground = foreground.withValues(alpha: .78);
    final titleStyle = (theme.textTheme.titleLarge ?? const TextStyle())
        .copyWith(color: foreground, fontWeight: FontWeight.w800);
    final logo = item.logoImageTag?.trim().isNotEmpty == true
        ? MediaImageRequest.logo(
            server,
            item,
            quality: AppDisplayLayoutScope.imageQualityOf(context),
          )
        : null;
    final overview = item.overview?.trim();
    final officialRating = item.officialRating?.trim() ?? '';
    final metadata = [
      if (item.rating != null) '★ ${item.rating!.toStringAsFixed(1)}',
      if (item.year != null) '${item.year}',
      if (item.genres.isNotEmpty) item.genres.first,
    ];

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            if (logo != null)
              AppleHomeTitleArtwork(
                title: item.title,
                style: titleStyle,
                request: logo,
                backgroundColor: surfaceColor,
              )
            else
              Text(
                item.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: titleStyle,
              ),
            if (metadata.isNotEmpty || officialRating.isNotEmpty) ...[
              const SizedBox(height: 5),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (metadata.isNotEmpty)
                    Flexible(
                      flex: 4,
                      child: Text(
                        metadata.join('  •  '),
                        textAlign: TextAlign.center,
                        style: theme.textTheme.labelLarge?.copyWith(
                          color: heroMutedForeground,
                          fontWeight: FontWeight.w700,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  if (officialRating.isNotEmpty) ...[
                    if (metadata.isNotEmpty) const SizedBox(width: 10),
                    Flexible(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          border: Border.all(
                            color: heroMutedForeground.withValues(alpha: .72),
                          ),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 2,
                          ),
                          child: Text(
                            officialRating,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.labelMedium?.copyWith(
                              color: heroMutedForeground,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ],
            if (overview != null && overview.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(
                overview,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: heroMutedForeground,
                  height: 1.28,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
