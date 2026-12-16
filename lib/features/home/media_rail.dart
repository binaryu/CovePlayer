import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../app/cove_localizations.dart';
import '../../app/cove_design.dart';
import '../../app/cove_design_system.dart';
import '../../app/cove_fluent.dart';
import '../../app/cove_tv_focus.dart';
import '../../app/device_layout.dart';
import '../../app/display_layout.dart';
import '../../app/platform_interactions.dart';
import '../../core/cache/cove_image_cache_manager.dart';
import '../library/media_image_request.dart';
import '../library/media_item.dart';
import '../library/media_swr_controller.dart';
import '../servers/server.dart';

part 'media_rail_cards.dart';
part 'media_rail_list_tile.dart';
part 'media_rail_skeleton.dart';

class MediaRail extends StatefulWidget {
  const MediaRail({
    super.key,
    required this.title,
    required this.server,
    required this.items,
    required this.onOpen,
    this.onQuickPlay,
    this.onLongPress,
    this.onViewAll,
    this.onRefresh,
    this.showProgress = false,
    this.showMediaType = true,
    this.showTechnicalTags = false,
    this.showRemainingTime = true,
    this.centerText = false,
    this.showHeader = true,
    this.horizontalPadding = 20,
    this.landscape = false,
    this.landscapeCardWidthScale = 1.55,
  });

  final String title;
  final Server server;
  final List<MediaItem> items;
  final ValueChanged<MediaItem> onOpen;
  final ValueChanged<MediaItem>? onQuickPlay;
  final ValueChanged<MediaItem>? onLongPress;
  final VoidCallback? onViewAll;
  final VoidCallback? onRefresh;
  final bool showProgress;
  final bool showMediaType;
  final bool showTechnicalTags;
  final bool showRemainingTime;
  final bool centerText;
  final bool showHeader;
  final double horizontalPadding;
  final bool landscape;
  final double landscapeCardWidthScale;

  @override
  State<MediaRail> createState() => _MediaRailState();
}

class _MediaRailState extends State<MediaRail> {
  final _scrollController = ScrollController();
  var _isHovered = false;
  var _lastFocusedIndex = 0;
  var _canGoBack = false;
  var _canGoForward = false;

  void _updatePaging(ScrollMetrics metrics) {
    final back = metrics.extentBefore > .5;
    final forward = metrics.extentAfter > .5;
    if (back == _canGoBack && forward == _canGoForward) return;
    setState(() {
      _canGoBack = back;
      _canGoForward = forward;
    });
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _page(double direction) async {
    if (!_scrollController.hasClients) return;
    final position = _scrollController.position;
    final target =
        (position.pixels + position.viewportDimension * .82 * direction)
            .clamp(position.minScrollExtent, position.maxScrollExtent)
            .toDouble();
    await _scrollController.animateTo(
      target,
      duration: const Duration(milliseconds: 240),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  Widget build(BuildContext context) {
    if (widget.items.isEmpty) return const SizedBox.shrink();
    final layout = AppDisplayLayoutScope.of(context);
    final fluentWindows =
        isWindowsDesktop &&
        CoveDesignSystemScope.of(context) == CoveInterfaceStyle.fluent;
    final usePaging = DeviceLayout.isWideLayout(context);
    final landscapeScale =
        !usePaging &&
            CoveDesignSystemScope.of(context) == CoveInterfaceStyle.material3 &&
            widget.landscapeCardWidthScale > 1.32
        ? 1.32
        : widget.landscapeCardWidthScale;
    final cardWidth = widget.landscape
        ? layout.posterWidth * landscapeScale
        : layout.posterWidth;
    final imageHeight = widget.landscape ? cardWidth * 9 / 16 : cardWidth * 1.5;
    final railHeight = fluentWindows && widget.landscape && widget.onQuickPlay != null
        && widget.items.every((item) => item.isPlayable) ? imageHeight.ceilToDouble() + 2
        : imageHeight +
        (fluentWindows && !widget.landscape
            ? 64.0
            : mediaPosterCardTextHeight(context));
    final rail = SizedBox(
      height: railHeight,
      child: ListView.separated(
        controller: _scrollController,
        padding: EdgeInsets.symmetric(horizontal: widget.horizontalPadding),
        scrollDirection: Axis.horizontal,
        clipBehavior: Clip.none,
        itemCount: widget.items.length,
        separatorBuilder: (_, _) => SizedBox(width: layout.railSpacing),
        itemBuilder: (context, index) {
          final item = widget.items[index];
          final card = Builder(
            builder: (cardContext) => MediaPosterCard(
              server: widget.server,
              item: item,
              showProgress: widget.showProgress,
              showMediaType: widget.showMediaType,
              showTechnicalTags: widget.showTechnicalTags,
              showRemainingTime: widget.showRemainingTime,
              centerText: widget.centerText,
              landscape: widget.landscape,
              width: cardWidth,
              showFocus: usePaging,
              autofocus:
                  DeviceLayout.isTv(context) && index == _lastFocusedIndex,
              onFocusChange: (focused) {
                if (!focused || !DeviceLayout.isTv(context)) return;
                _lastFocusedIndex = index;
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (!mounted) return;
                  Scrollable.ensureVisible(
                    cardContext,
                    alignment: index == widget.items.length - 1 ? 1 : .08,
                    duration: const Duration(milliseconds: 180),
                    curve: Curves.easeOut,
                  );
                });
              },
              onTap: () => widget.onOpen(item),
              onQuickPlay: widget.onQuickPlay != null && item.isPlayable
                  ? () => widget.onQuickPlay!(item)
                  : null,
              quickPlayTooltip: context.l10n.text(
                widget.showProgress ? '继续播放' : '立即播放',
              ),
              onLongPress:
                  widget.onLongPress == null ||
                      supportsDesktopPointerInteractions
                  ? null
                  : () => widget.onLongPress!(item),
            ),
          );
          if (!isWindowsDesktop) return card;
          return CoveWindowsContextFlyout(
            items: [
              if (widget.onQuickPlay != null && item.isPlayable)
                CoveWindowsMenuItem(
                  label: context.l10n.text(
                    widget.showProgress ? '继续播放' : '立即播放',
                  ),
                  icon: Icons.play_arrow_rounded,
                  onPressed: () => widget.onQuickPlay!(item),
                ),
              CoveWindowsMenuItem(
                label: context.l10n.text('查看详情'),
                icon: Icons.info_outline_rounded,
                onPressed: () => widget.onOpen(item),
              ),
              if (widget.onLongPress != null)
                CoveWindowsMenuItem(
                  label: context.l10n.text('从继续观看中移除'),
                  separatorBefore: true,
                  destructive: true,
                  icon: Icons.remove_circle_outline_rounded,
                  onPressed: () => widget.onLongPress!(item),
                ),
            ],
            child: card,
          );
        },
      ),
    );
    return MouseRegion(
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() => _isHovered = false),
      child: FocusTraversalGroup(
        policy: ReadingOrderTraversalPolicy(),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            if (widget.showHeader)
              Padding(
                padding: EdgeInsets.fromLTRB(
                  widget.horizontalPadding,
                  fluentWindows ? 22 : 18,
                  widget.horizontalPadding == 0 ? 0 : widget.horizontalPadding,
                  fluentWindows ? 12 : 8,
                ),
                child: Row(
                  children: [
                    if (fluentWindows && widget.onViewAll != null)
                      MouseRegion(
                        cursor: SystemMouseCursors.click,
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: widget.onViewAll,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Flexible(
                                child: Text(
                                  widget.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: Theme.of(context)
                                      .textTheme
                                      .titleMedium
                                      ?.copyWith(
                                        fontSize: 19,
                                        fontWeight: FontWeight.w600,
                                        letterSpacing: -0.2,
                                      ),
                                ),
                              ),
                              const SizedBox(width: 4),
                              Icon(
                                Icons.chevron_right_rounded,
                                size: 20,
                                color: Theme.of(
                                  context,
                                ).colorScheme.onSurfaceVariant,
                              ),
                            ],
                          ),
                        ),
                      )
                    else
                      Flexible(
                        child: Text(
                          widget.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: fluentWindows
                              ? Theme.of(context).textTheme.titleMedium?.copyWith(
                                  fontSize: 19,
                                  fontWeight: FontWeight.w600,
                                  letterSpacing: -0.2,
                                )
                              : Theme.of(context).textTheme.titleLarge,
                        ),
                      ),
                    if (fluentWindows && widget.onRefresh != null) ...[
                      const SizedBox(width: 6),
                      _WindowsRailMiniIconButton(
                        onPressed: widget.onRefresh!,
                        icon: Icons.refresh_rounded,
                        tooltip: context.l10n.text('刷新'),
                      ),
                    ],
                    const Spacer(),
                    if (!fluentWindows && widget.onRefresh != null)
                      CoveIconButton(
                        onPressed: widget.onRefresh,
                        icon: const Icon(Icons.refresh_rounded),
                        tooltip: context.l10n.text('刷新'),
                      ),
                    if (!fluentWindows && widget.onViewAll != null)
                      CoveButton(
                        tone: CoveButtonTone.text,
                        onPressed: widget.onViewAll,
                        child: Text(context.l10n.text('查看全部')),
                      ),
                    if (usePaging && (!fluentWindows || _canGoBack || _canGoForward))
                      fluentWindows
                          ? Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                _WindowsRailCirclePageButton(
                                  onPressed: _canGoBack ? () => _page(-1) : null,
                                  icon: Icons.arrow_left_rounded,
                                  tooltip: context.l10n.text('向左翻页'),
                                ),
                                const SizedBox(width: 8),
                                _WindowsRailCirclePageButton(
                                  onPressed: _canGoForward ? () => _page(1) : null,
                                  icon: Icons.arrow_right_rounded,
                                  tooltip: context.l10n.text('向右翻页'),
                                ),
                              ],
                            )
                          : AnimatedOpacity(
                              opacity: _isHovered ? 1 : .38,
                              duration: const Duration(milliseconds: 160),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  CoveIconButton(
                                    onPressed: () => _page(-1),
                                    icon: const Icon(Icons.chevron_left_rounded),
                                    tooltip: context.l10n.text('向左翻页'),
                                  ),
                                  CoveIconButton(
                                    onPressed: () => _page(1),
                                    icon: const Icon(
                                      Icons.chevron_right_rounded,
                                    ),
                                    tooltip: context.l10n.text('向右翻页'),
                                  ),
                                ],
                              ),
                            ),
                  ],
                ),
              ),
            if (fluentWindows)
              NotificationListener<ScrollMetricsNotification>(
                onNotification: (event) {
                  if (event.depth == 0) _updatePaging(event.metrics);
                  return false;
                },
                child: NotificationListener<ScrollNotification>(
                  onNotification: (event) {
                    if (event.depth == 0) _updatePaging(event.metrics);
                    return false;
                  },
                  child: rail,
                ),
              )
            else
              rail,
          ],
        ),
      ),
    );
  }
}

class MediaRailSection extends StatelessWidget {
  const MediaRailSection({
    super.key,
    required this.title,
    required this.server,
    this.controller,
    this.future,
    this.onRetry,
    required this.onOpen,
    this.onQuickPlay,
    this.onLongPress,
    this.onViewAll,
    this.showProgress = false,
    this.showMediaType = true,
    this.showRemainingTime = true,
    this.centerText = false,
    this.hideWhenEmpty = false,
    this.compactFailure = false,
    this.horizontalPadding = 20,
    this.landscape = false,
    this.showHeader = true,
    this.landscapeCardWidthScale = 1.55,
  });

  final String title;
  final Server server;
  final MediaSwrController<List<MediaItem>>? controller;
  final Future<List<MediaItem>>? future;
  final VoidCallback? onRetry;
  final ValueChanged<MediaItem> onOpen;
  final ValueChanged<MediaItem>? onQuickPlay;
  final ValueChanged<MediaItem>? onLongPress;
  final VoidCallback? onViewAll;
  final bool showProgress;
  final bool showMediaType;
  final bool showRemainingTime;
  final bool centerText;
  final bool hideWhenEmpty;
  final bool compactFailure;
  final double horizontalPadding;
  final bool landscape;
  final bool showHeader;
  final double landscapeCardWidthScale;

  @override
  Widget build(BuildContext context) {
    final swr = controller;
    if (swr != null) {
      return AnimatedBuilder(
        animation: swr,
        builder: (context, _) {
          final items = swr.data;
          if (items == null && swr.isLoading) {
            return _MediaRailSkeleton(
              landscape: landscape,
              horizontalPadding: horizontalPadding,
              showHeader: showHeader,
              landscapeCardWidthScale: landscapeCardWidthScale,
            );
          }
          if (items == null && swr.error != null) {
            return _failure(context, swr.refresh);
          }
          return _rail(
            context,
            items ?? const [],
            onRefresh: swr.refreshError == null ? null : swr.refresh,
          );
        },
      );
    }
    return FutureBuilder<List<MediaItem>>(
      future: future,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return _MediaRailSkeleton(
            landscape: landscape,
            horizontalPadding: horizontalPadding,
            showHeader: showHeader,
            landscapeCardWidthScale: landscapeCardWidthScale,
          );
        }
        if (snapshot.hasError) return _failure(context, onRetry!);
        return _rail(context, snapshot.data ?? const []);
      },
    );
  }

  Widget _failure(BuildContext context, VoidCallback retry) =>
      compactFailure
      ? Padding(
          padding: EdgeInsets.symmetric(horizontal: horizontalPadding),
          child: Row(
            children: [
              const Icon(Icons.cloud_off_outlined, size: 20),
              const SizedBox(width: 12),
              Expanded(child: Text(context.l10n.text('暂时无法加载'))),
              TextButton(
                onPressed: retry,
                child: Text(context.l10n.text('重试')),
              ),
            ],
          ),
        )
      : MediaContentState(
        title: title,
        icon: Icons.cloud_off_outlined,
        message: context.l10n.text('暂时无法加载'),
        onRetry: retry,
      );

  Widget _rail(
    BuildContext context,
    List<MediaItem> items, {
    VoidCallback? onRefresh,
  }) {
    if (items.isEmpty) {
      if (hideWhenEmpty) return const SizedBox.shrink();
      return MediaContentState(
        title: title,
        icon: Icons.inbox_outlined,
        message: context.l10n.text('暂无内容'),
      );
    }
    return MediaRail(
      title: title,
      server: server,
      items: items,
      onOpen: onOpen,
      onQuickPlay: onQuickPlay,
      onLongPress: onLongPress,
      onViewAll: onViewAll,
      onRefresh: onRefresh,
      showProgress: showProgress,
      showMediaType: showMediaType,
      showRemainingTime: showRemainingTime,
      centerText: centerText,
      showHeader: showHeader,
      horizontalPadding: horizontalPadding,
      landscape: landscape,
      landscapeCardWidthScale: landscapeCardWidthScale,
    );
  }
}

class MediaContentState extends StatelessWidget {
  const MediaContentState({
    super.key,
    required this.icon,
    required this.message,
    this.title,
    this.onRetry,
    this.loading = false,
  });

  final String? title;
  final IconData icon;
  final String message;
  final VoidCallback? onRetry;
  final bool loading;

  @override
  Widget build(BuildContext context) => CoveContentState(
    title: title,
    icon: icon,
    message: message,
    onRetry: onRetry,
    loading: loading,
  );
}

class _WindowsRailMiniIconButton extends StatelessWidget {
  const _WindowsRailMiniIconButton({
    required this.onPressed,
    required this.icon,
    required this.tooltip,
  });

  final VoidCallback onPressed;
  final IconData icon;
  final String tooltip;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: tooltip,
    child: InkWell(
      borderRadius: BorderRadius.circular(6),
      onTap: onPressed,
      child: SizedBox.square(
        dimension: 28,
        child: Icon(
          icon,
          size: 16,
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
      ),
    ),
  );
}

class _WindowsRailCirclePageButton extends StatefulWidget {
  const _WindowsRailCirclePageButton({
    required this.onPressed,
    required this.icon,
    required this.tooltip,
  });

  final VoidCallback? onPressed;
  final IconData icon;
  final String tooltip;

  @override
  State<_WindowsRailCirclePageButton> createState() =>
      _WindowsRailCirclePageButtonState();
}

class _WindowsRailCirclePageButtonState
    extends State<_WindowsRailCirclePageButton> {
  var _hovered = false;

  @override
  Widget build(BuildContext context) {
    final brightness = Theme.of(context).brightness;
    return Tooltip(
      message: widget.tooltip,
      child: MouseRegion(
        cursor: widget.onPressed == null ? SystemMouseCursors.basic : SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onPressed,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 140),
            width: 30,
            height: 30,
            decoration: BoxDecoration(
              color: _hovered
                  ? CoveWindowsFluentTokens.elevatedHoverSurface(brightness)
                  : CoveWindowsFluentTokens.contentSurface(brightness),
              shape: BoxShape.circle,
              border: Border.all(
                color: CoveWindowsFluentTokens.border(brightness),
              ),
            ),
            child: Icon(
              widget.icon,
              size: 18,
              color: widget.onPressed == null
                  ? Theme.of(context).disabledColor
                  : Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ),
      ),
    );
  }
}
