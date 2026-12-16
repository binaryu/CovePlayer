part of 'media_rail.dart';

class MediaListTile extends StatefulWidget {
  const MediaListTile({
    super.key,
    required this.server,
    required this.item,
    required this.onTap,
    this.onLongPress,
    this.onSecondaryTap,
    this.showProgress = false,
    this.showTechnicalTags = false,
    this.trailing,
  });

  final Server server;
  final MediaItem item;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;
  final VoidCallback? onSecondaryTap;
  final bool showProgress;
  final bool showTechnicalTags;
  final Widget? trailing;

  @override
  State<MediaListTile> createState() => _MediaListTileState();
}

class _MediaListTileState extends State<MediaListTile> {
  var _keyboardFocused = false;
  var _hovered = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final layout = AppDisplayLayoutScope.of(context);
    final image = MediaImageRequest.bestAvailable(
      widget.server,
      widget.item,
      landscape: false,
      role: MediaImageRole.poster,
      quality: AppDisplayLayoutScope.imageQualityOf(context),
    );
    final duration = widget.item.runtimeTicks ?? 0;
    final progress = duration > 0
        ? ((widget.item.resumeTicks ?? 0) / duration).clamp(0, 1).toDouble()
        : 0.0;
    final subtitle = _mediaCardSubtitle(
      widget.item,
      showProgress: widget.showProgress,
      showTechnicalTags: widget.showTechnicalTags,
      l10n: context.l10n,
    );
    final borderRadius = CoveDesign.contentSurfaceBorderRadius;
    final pointerStates = kIsWeb || supportsDesktopPointerInteractions;
    final focusStates = pointerStates || DeviceLayout.isTv(context);
    final fluentWindows =
        isWindowsDesktop &&
        CoveDesignSystemScope.of(context) == CoveInterfaceStyle.fluent;
    final highlighted = _keyboardFocused || _hovered;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 140),
      curve: Curves.easeOut,
      decoration: BoxDecoration(
        color: fluentWindows && _keyboardFocused
            ? theme.colorScheme.primary.withValues(alpha: .08)
            : null,
        borderRadius: borderRadius,
        border: fluentWindows
            ? null
            : highlighted
            ? Border.all(
                color: _keyboardFocused
                    ? theme.colorScheme.primary
                    : theme.colorScheme.outlineVariant,
                width: _keyboardFocused ? 1.5 : 1,
              )
            : null,
      ),
      foregroundDecoration: fluentWindows && _keyboardFocused
          ? BoxDecoration(
              color: theme.colorScheme.primary.withValues(alpha: .08),
              borderRadius: borderRadius,
            )
          : null,
      child: FocusableActionDetector(
        enabled: focusStates,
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
        },
        mouseCursor: SystemMouseCursors.click,
        child: CoveCard(
          padding: EdgeInsets.zero,
          child: InkWell(
            borderRadius: borderRadius,
            canRequestFocus: false,
            focusColor: Colors.transparent,
            hoverColor: Colors.transparent,
            overlayColor: WidgetStateProperty.resolveWith(
              (states) => states.contains(WidgetState.pressed)
                  ? theme.colorScheme.onSurface.withValues(alpha: .10)
                  : states.contains(WidgetState.hovered)
                  ? theme.colorScheme.onSurface.withValues(alpha: .045)
                  : null,
            ),
            onHover: pointerStates
                ? (hovered) {
                    if (_hovered != hovered) setState(() => _hovered = hovered);
                  }
                : null,
            onTap: widget.onTap,
            onLongPress: widget.onLongPress,
            onSecondaryTap: widget.onSecondaryTap,
            child: SizedBox(
              height: 112,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SizedBox(
                    width: layout.posterWidth * 2 / 3,
                    child: ClipRSuperellipse(
                      borderRadius: const BorderRadius.horizontal(
                        left: Radius.circular(CoveDesign.contentSurfaceRadius),
                      ),
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          CachedNetworkImage(
                            imageUrl: image.uri.toString(),
                            httpHeaders: image.headers,
                            cacheKey: image.cacheKey,
                            cacheManager: CoveImageCacheManager.instance,
                            fit: BoxFit.cover,
                            placeholder: (_, _) => ColoredBox(
                              color: theme.colorScheme.surfaceContainerHighest,
                            ),
                            errorWidget: (_, _, _) => ColoredBox(
                              color: theme.colorScheme.surfaceContainerHighest,
                              child: const Center(
                                child: Icon(Icons.movie_outlined),
                              ),
                            ),
                          ),
                          if (widget.showProgress && progress > 0)
                            Align(
                              alignment: Alignment.bottomCenter,
                              child: LinearProgressIndicator(
                                value: progress,
                                minHeight: 3,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 12,
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            widget.item.title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.titleSmall,
                          ),
                          if (subtitle.isNotEmpty) ...[
                            const SizedBox(height: 4),
                            Text(
                              subtitle,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodySmall,
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                  if (widget.item.isFavorite)
                    Padding(
                      padding: const EdgeInsets.only(right: 4),
                      child: Icon(
                        Icons.favorite_rounded,
                        size: 17,
                        color: theme.colorScheme.error,
                      ),
                    ),
                  if (widget.item.isPlayed)
                    Padding(
                      padding: const EdgeInsets.only(right: 4),
                      child: Icon(
                        Icons.check_circle_rounded,
                        size: 17,
                        color: theme.colorScheme.primary,
                      ),
                    ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    child:
                        widget.trailing ??
                        const Icon(Icons.chevron_right_rounded),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
