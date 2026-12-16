import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:fluent_ui/fluent_ui.dart' as fluent;
import 'package:flutter/material.dart';

import '../../app/cove_fluent.dart';
import '../../app/cove_localizations.dart';
import '../../app/display_layout.dart';
import '../../app/platform_interactions.dart';
import '../../core/cache/cove_image_cache_manager.dart';
import '../library/media_image_request.dart';
import '../library/media_item.dart';
import '../servers/server.dart';

/// Shows a delayed desktop hover preview card (`HomeCardPreviewShellView` style)
/// anchored above or beside a media card on Windows. Safely tears down on
/// pointer exit, scroll, tap, or disposal.
class WindowsMediaHoverPreviewTrigger extends StatefulWidget {
  const WindowsMediaHoverPreviewTrigger({
    super.key,
    required this.server,
    required this.item,
    required this.showProgress,
    required this.onOpenDetail,
    required this.child,
    this.onQuickPlay,
    this.enabled = true,
  });

  final Server server;
  final MediaItem item;
  final bool showProgress;
  final VoidCallback onOpenDetail;
  final VoidCallback? onQuickPlay;
  final Widget child;
  final bool enabled;

  @override
  State<WindowsMediaHoverPreviewTrigger> createState() =>
      _WindowsMediaHoverPreviewTriggerState();
}

class _WindowsMediaHoverPreviewTriggerState
    extends State<WindowsMediaHoverPreviewTrigger> {
  static const _showDelay = Duration(milliseconds: 520);
  static const _hideGraceDelay = Duration(milliseconds: 130);

  Timer? _showTimer;
  Timer? _hideTimer;
  OverlayEntry? _entry;
  var _cardHovered = false;
  var _popoverHovered = false;
  ScrollPosition? _scrollPosition;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _detachScrollListener();
    final position = Scrollable.maybeOf(context)?.position;
    if (position != null) {
      _scrollPosition = position;
      position.isScrollingNotifier.addListener(_onAncestorScroll);
    }
  }

  @override
  void didUpdateWidget(covariant WindowsMediaHoverPreviewTrigger oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.enabled || oldWidget.item.id != widget.item.id) {
      _dismissImmediately();
    }
  }

  @override
  void dispose() {
    _detachScrollListener();
    _dismissImmediately();
    super.dispose();
  }

  void _detachScrollListener() {
    _scrollPosition?.isScrollingNotifier.removeListener(_onAncestorScroll);
    _scrollPosition = null;
  }

  void _onAncestorScroll() {
    if (_scrollPosition?.isScrollingNotifier.value == true) {
      _dismissImmediately();
    }
  }

  void _onCardEnter() {
    if (!widget.enabled || !isWindowsDesktop || !mounted) return;
    _cardHovered = true;
    _hideTimer?.cancel();
    if (_entry != null) return;
    _showTimer?.cancel();
    _showTimer = Timer(_showDelay, _showOverlay);
  }

  void _onCardExit() {
    _cardHovered = false;
    _showTimer?.cancel();
    _scheduleHide();
  }

  void _onPopoverEnter() {
    _popoverHovered = true;
    _hideTimer?.cancel();
  }

  void _onPopoverExit() {
    _popoverHovered = false;
    _scheduleHide();
  }

  void _scheduleHide() {
    if (_entry == null) return;
    _hideTimer?.cancel();
    _hideTimer = Timer(_hideGraceDelay, () {
      if (!_cardHovered && !_popoverHovered) {
        _removeOverlay();
      }
    });
  }

  void _dismissImmediately() {
    _showTimer?.cancel();
    _hideTimer?.cancel();
    _cardHovered = false;
    _popoverHovered = false;
    _removeOverlay();
  }

  void _removeOverlay() {
    _entry?.remove();
    _entry = null;
  }

  void _showOverlay() {
    if (!mounted || !_cardHovered || _entry != null) return;
    final overlay = Overlay.maybeOf(context, rootOverlay: true);
    final renderBox = context.findRenderObject() as RenderBox?;
    if (overlay == null || renderBox == null || !renderBox.attached) return;

    final cardOffset = renderBox.localToGlobal(Offset.zero);
    final cardSize = renderBox.size;
    final screenSize = MediaQuery.sizeOf(context);
    const previewWidth = 312.0;
    const previewEstimatedHeight = 314.0;
    const margin = 14.0;

    // Prefer placing the preview cleanly above/overlapping slightly, or below
    // if near the top edge. Keep strictly clamped inside window bounds.
    final centerX = cardOffset.dx + cardSize.width / 2;
    final left = (centerX - previewWidth / 2)
        .clamp(margin, (screenSize.width - previewWidth - margin).clamp(margin, double.infinity))
        .toDouble();

    final roomAbove = cardOffset.dy - margin;
    final double top;
    if (roomAbove >= previewEstimatedHeight * 0.72) {
      top = (cardOffset.dy - previewEstimatedHeight * 0.58)
          .clamp(margin, screenSize.height - previewEstimatedHeight - margin)
          .toDouble();
    } else {
      top = (cardOffset.dy + 8)
          .clamp(margin, screenSize.height - previewEstimatedHeight - margin)
          .toDouble();
    }

    _entry = OverlayEntry(
      builder: (overlayContext) => Stack(
        children: [
          Positioned(
            left: left,
            top: top,
            width: previewWidth,
            child: MouseRegion(
              onEnter: (_) => _onPopoverEnter(),
              onExit: (_) => _onPopoverExit(),
              child: _WindowsMediaHoverPreviewCard(
                server: widget.server,
                item: widget.item,
                showProgress: widget.showProgress,
                onOpenDetail: () {
                  _dismissImmediately();
                  widget.onOpenDetail();
                },
                onQuickPlay: widget.onQuickPlay == null
                    ? null
                    : () {
                        _dismissImmediately();
                        widget.onQuickPlay!();
                      },
              ),
            ),
          ),
        ],
      ),
    );
    overlay.insert(_entry!);
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.enabled || !isWindowsDesktop) return widget.child;
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (_) => _dismissImmediately(),
      child: MouseRegion(
        onEnter: (_) => _onCardEnter(),
        onExit: (_) => _onCardExit(),
        child: widget.child,
      ),
    );
  }
}

class _WindowsMediaHoverPreviewCard extends StatelessWidget {
  const _WindowsMediaHoverPreviewCard({
    required this.server,
    required this.item,
    required this.showProgress,
    required this.onOpenDetail,
    this.onQuickPlay,
  });

  final Server server;
  final MediaItem item;
  final bool showProgress;
  final VoidCallback onOpenDetail;
  final VoidCallback? onQuickPlay;

  @override
  Widget build(BuildContext context) {
    final brightness = Theme.of(context).brightness;
    final fluentTheme = fluent.FluentTheme.of(context);
    final accent = fluentTheme.accentColor.defaultBrushFor(brightness);
    final l10n = CoveLocalizations.maybeOf(context);
    final duration = item.runtimeTicks ?? 0;
    final progress = duration > 0
        ? ((item.resumeTicks ?? 0) / duration).clamp(0.0, 1.0)
        : 0.0;
    final image = MediaImageRequest.bestAvailable(
      server,
      item,
      landscape: true,
      role: MediaImageRole.episode,
      quality: AppDisplayLayoutScope.imageQualityOf(context),
    );
    final overview = item.overview?.trim();
    final canPlay = onQuickPlay != null && item.isPlayable;

    return CoveWindowsFluentTheme(
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0.94, end: 1.0),
        duration: const Duration(milliseconds: 160),
        curve: Curves.easeOutCubic,
        builder: (context, scale, child) => Transform.scale(
          scale: scale,
          child: Opacity(opacity: scale.clamp(0.0, 1.0), child: child),
        ),
        child: Material(
          color: Colors.transparent,
          child: CoveWindowsGlassSurface(
            borderRadius: BorderRadius.circular(
              CoveWindowsFluentTokens.popoverRadius,
            ),
            color: CoveWindowsFluentTokens.contentSurface(brightness)
                .withValues(alpha: 0.94),
            borderColor: CoveWindowsFluentTokens.glassBorder(brightness),
            blur: 20,
            shadows: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.48),
                blurRadius: 28,
                offset: const Offset(0, 12),
              ),
            ],
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                AspectRatio(
                  aspectRatio: 16 / 9,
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
                          color: CoveWindowsFluentTokens.contentSurfaceSecondary(
                            brightness,
                          ),
                        ),
                        errorWidget: (_, _, _) => ColoredBox(
                          color: CoveWindowsFluentTokens.contentSurfaceSecondary(
                            brightness,
                          ),
                          child: const Center(
                            child: Icon(Icons.movie_outlined, size: 30),
                          ),
                        ),
                      ),
                      const DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            stops: [0.45, 1.0],
                            colors: [Color(0x00000000), Color(0xC8090B10)],
                          ),
                        ),
                      ),
                      if (item.rating != null)
                        PositionedDirectional(
                          top: 8,
                          end: 8,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.68),
                              borderRadius: BorderRadius.circular(6),
                              border: Border.all(
                                color: Colors.white.withValues(alpha: 0.14),
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(
                                  Icons.star_rounded,
                                  size: 13,
                                  color: Color(0xFFFFC145),
                                ),
                                const SizedBox(width: 3),
                                Text(
                                  item.rating!.toStringAsFixed(1),
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    fontFeatures: [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      if (showProgress && progress > 0)
                        Align(
                          alignment: Alignment.bottomCenter,
                          child: LinearProgressIndicator(
                            value: progress,
                            minHeight: 3,
                            backgroundColor: Colors.white24,
                            color: accent,
                          ),
                        ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        item.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: fluentTheme.typography.bodyStrong?.copyWith(
                          fontSize: 14.5,
                        ),
                      ),
                      const SizedBox(height: 5),
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        children: [
                          if (item.year != null) _MetaChip('${item.year}'),
                          if (item.genres.isNotEmpty)
                            for (final g in item.genres.take(2)) _MetaChip(g),
                          if (item.parentIndexNumber != null &&
                              item.indexNumber != null)
                            _MetaChip(
                              'S${item.parentIndexNumber} E${item.indexNumber}',
                            ),
                        ],
                      ),
                      if (overview != null && overview.isNotEmpty) ...[
                        const SizedBox(height: 7),
                        Text(
                          overview,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: fluentTheme.typography.caption?.copyWith(
                            color: fluentTheme.resources.textFillColorSecondary,
                            height: 1.4,
                          ),
                        ),
                      ],
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          if (canPlay) ...[
                            Expanded(
                              child: fluent.FilledButton(
                                onPressed: onQuickPlay,
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    const Icon(
                                      Icons.play_arrow_rounded,
                                      size: 16,
                                    ),
                                    const SizedBox(width: 4),
                                    Text(
                                      l10n?.text(
                                            showProgress ? '继续播放' : '立即播放',
                                          ) ??
                                          '播放',
                                      style: const TextStyle(fontSize: 12.5),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                          ],
                          Expanded(
                            child: fluent.Button(
                              onPressed: onOpenDetail,
                              child: Text(
                                l10n?.text('查看详情') ?? '详情',
                                style: const TextStyle(fontSize: 12.5),
                              ),
                            ),
                          ),
                        ],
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
}

class _MetaChip extends StatelessWidget {
  const _MetaChip(this.label);

  final String label;

  @override
  Widget build(BuildContext context) {
    final brightness = Theme.of(context).brightness;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: CoveWindowsFluentTokens.contentSurfaceSecondary(brightness),
        borderRadius: BorderRadius.circular(5),
        border: Border.all(
          color: CoveWindowsFluentTokens.subtleBorder(brightness),
        ),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11,
          color: fluent.FluentTheme.of(
            context,
          ).resources.textFillColorSecondary,
        ),
      ),
    );
  }
}
