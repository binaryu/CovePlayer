import 'dart:async';
import 'dart:ui';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart'
    show
        ColorScheme,
        DynamicSchemeVariant,
        Tooltip,
        LinearProgressIndicator,
        Material,
        Theme;
import 'package:flutter/services.dart';

import '../../app/cove_cupertino_design.dart';
import '../../app/artwork_average_color.dart';
import '../../app/display_layout.dart';
import '../../app/cove_localizations.dart';
import '../../app/cove_modal.dart';
import '../../app/cove_motion.dart';
import '../../app/device_capabilities.dart';
import '../../core/storage/app_preferences.dart';
import '../../ui/apple_home_card_button.dart';
import '../../ui/typography.dart';

import '../../core/cache/cove_image_cache_manager.dart';
import '../library/media_image_request.dart';
import '../library/media_item.dart';
import '../servers/server.dart';

/// Cupertino 模式的页面画布。内容负责滚动，导航与操作控件保持悬浮。
class CoveCupertinoPage extends StatelessWidget {
  const CoveCupertinoPage({
    super.key,
    required this.title,
    required this.children,
    this.role = CoveCupertinoPageRole.root,
    this.trailing,
    this.header,
    this.onRefresh,
    this.scrollController,
  });
  final String title;
  final List<Widget> children;
  final CoveCupertinoPageRole role;
  final Widget? trailing;
  final Widget? header;
  final Future<void> Function()? onRefresh;
  final ScrollController? scrollController;

  @override
  Widget build(BuildContext context) {
    assert(
      role != CoveCupertinoPageRole.immersive,
      '沉浸页面必须让内容延伸至安全区，并自行提供叠加导航。',
    );
    final canPop =
        role == CoveCupertinoPageRole.standard &&
        Navigator.of(context).canPop();
    final background = CoveCupertinoColors.background(context);
    final page = Material(
      color: background,
      child: Stack(
        fit: StackFit.expand,
        children: [
          const CoveCupertinoBackdrop(),
          DefaultTextStyle(
            style: Theme.of(context).textTheme.bodyMedium!
                .copyWith(decoration: TextDecoration.none),
            child: CustomScrollView(
              controller: scrollController,
              primary: false,
              physics: const BouncingScrollPhysics(
                parent: AlwaysScrollableScrollPhysics(),
              ),
              slivers: [
                SliverToBoxAdapter(
                  child: SafeArea(
                    bottom: false,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(
                        CoveCupertinoTokens.pageHorizontalInset,
                        CoveCupertinoTokens.pageTopInset,
                        CoveCupertinoTokens.pageHorizontalInset,
                        CoveCupertinoTokens.pageTopInset,
                      ),
                      child:
                          header ??
                          (role == CoveCupertinoPageRole.standard
                              ? SizedBox(
                                  height: CoveCupertinoTypography.navigationBarHeight(
                                    context,
                                  ),
                                  child: Stack(
                                    alignment: Alignment.center,
                                    children: [
                                      Padding(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 56,
                                        ),
                                        child: Text(
                                          context.l10n.text(title),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style:
                                              CoveCupertinoTypography.navigationTitle(
                                                context,
                                              ),
                                        ),
                                      ),
                                      if (canPop)
                                        Align(
                                          alignment: Alignment.centerLeft,
                                          child: CoveCupertinoGlassIconButton(
                                            icon: CupertinoIcons.back,
                                            label: context.l10n.text('返回'),
                                            onPressed: () =>
                                                Navigator.pop(context),
                                          ),
                                        ),
                                      if (trailing != null)
                                        Align(
                                          alignment: Alignment.centerRight,
                                          child: trailing,
                                        ),
                                    ],
                                  ),
                                )
                              : Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        context.l10n.text(title),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style:
                                            CoveCupertinoTypography.rootTitle(
                                              context,
                                            ),
                                      ),
                                    ),
                                    ?trailing,
                                  ],
                                )),
                    ),
                  ),
                ),
                if (onRefresh != null)
                  CupertinoSliverRefreshControl(onRefresh: onRefresh),
                SliverPadding(
                  padding: EdgeInsets.fromLTRB(
                    CoveCupertinoTokens.pageHorizontalInset,
                    6,
                    CoveCupertinoTokens.pageHorizontalInset,
                    (role == CoveCupertinoPageRole.root
                            ? CoveCupertinoTokens.rootNavigationClearance
                            : CoveCupertinoTokens.pageBottomInset) +
                        MediaQuery.paddingOf(context).bottom,
                  ),
                  sliver: SliverList.list(children: children),
                ),
              ],
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            top: 0,
            height: MediaQuery.paddingOf(context).top,
            child: IgnorePointer(child: ColoredBox(color: background)),
          ),
        ],
      ),
    );
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value:
          (background.computeLuminance() > .35
                  ? SystemUiOverlayStyle.dark
                  : SystemUiOverlayStyle.light)
              .copyWith(statusBarColor: const Color(0x00000000)),
      child: page,
    );
  }
}

/// 沉浸页面的图片和场景延伸到安全区，导航控件由 overlays 叠加。
class CoveCupertinoImmersivePage extends StatelessWidget {
  const CoveCupertinoImmersivePage({
    super.key,
    required this.slivers,
    this.overlays = const [],
    this.onRefresh,
    this.backgroundColor,
    this.backgroundTint,
    this.scrollController,
  });

  final List<Widget> slivers;
  final List<Widget> overlays;
  final Future<void> Function()? onRefresh;
  final Color? backgroundColor;
  final Color? backgroundTint;
  final ScrollController? scrollController;

  @override
  Widget build(BuildContext context) => Material(
    color: backgroundColor ?? CoveCupertinoColors.background(context),
    child: DefaultTextStyle(
      style: Theme.of(context).textTheme.bodyMedium!
          .copyWith(decoration: TextDecoration.none),
      child: Stack(
        fit: StackFit.expand,
        children: [
          CoveCupertinoBackdrop(
            color: backgroundColor,
            heroTint: backgroundTint,
          ),
          CustomScrollView(
            controller: scrollController,
            primary: false,
            physics: const BouncingScrollPhysics(
              parent: AlwaysScrollableScrollPhysics(),
            ),
            slivers: [
              if (onRefresh != null)
                CupertinoSliverRefreshControl(onRefresh: onRefresh),
              ...slivers,
            ],
          ),
          ...overlays,
        ],
      ),
    ),
  );
}

class CoveCupertinoGlassIconButton extends StatelessWidget {
  const CoveCupertinoGlassIconButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onPressed,
  });
  final IconData icon;
  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => CoveCupertinoFloatingSurface(
    shape: BoxShape.circle,
    child: SizedBox.square(
      dimension: CoveCupertinoTokens.controlSize,
      child: Tooltip(
        message: label,
        child: CupertinoButton(
          minimumSize: Size.zero,
          padding: EdgeInsets.zero,
          onPressed: onPressed,
          child: Icon(
            icon,
            size: CoveCupertinoTokens.controlIconSize,
            color: CupertinoColors.label
                .resolveFrom(context)
                .withValues(alpha: onPressed == null ? .35 : 1.0),
          ),
        ),
      ),
    ),
  );
}

Future<T?> showCoveCupertinoPicker<T>(
  BuildContext context, {
  required String title,
  required Map<T, String> options,
  required T? selected,
  BuildContext? anchorContext,
}) {
  final compact = CoveCupertinoLayout.usesAndroidStyle(context) &&
      options.values.every((label) => label.runes.length <= 18);
  if (anchorContext != null && options.length <= (compact ? 8 : 4)) {
    return showCoveCupertinoAnchoredMenu<T>(
      context,
      anchorContext: anchorContext,
      barrierLabel: context.l10n.text('关闭选项'),
      items: [
        for (final entry in options.entries)
          CoveCupertinoAnchoredMenuItem<T>(
            value: entry.key,
            label: entry.value,
            selected: selected == entry.key,
          ),
      ],
    );
  }
  return showCoveChoiceDialog<T>(
    context,
    title: context.l10n.text(title),
    value: selected,
    presentation: CoveChoicePresentation.adaptiveSheet,
    choices: [
      for (final entry in options.entries)
        CoveChoiceOption<T>(value: entry.key, label: entry.value),
    ],
  );
}

class CoveCupertinoFloatingTabBar extends StatefulWidget {
  const CoveCupertinoFloatingTabBar({
    super.key,
    required this.index,
    required this.onChanged,
    required this.onSearch,
    required this.collapsed,
    required this.hidden,
    required this.onExpand,
  });
  final int index;
  final ValueChanged<int> onChanged;
  final VoidCallback? onSearch;
  final bool collapsed;
  final bool hidden;
  final VoidCallback onExpand;

  @override
  State<CoveCupertinoFloatingTabBar> createState() =>
      _CoveCupertinoFloatingTabBarState();
}

class CoveCupertinoTabletNavigation extends StatelessWidget {
  const CoveCupertinoTabletNavigation({
    super.key,
    required this.index,
    required this.onChanged,
    required this.onSearch,
  });
  final int index;
  final ValueChanged<int> onChanged;
  final VoidCallback onSearch;

  @override
  Widget build(BuildContext context) => Positioned(
    top: MediaQuery.paddingOf(context).top + 8,
    left: (MediaQuery.sizeOf(context).width - 360) / 2,
    width: 360,
    height: 48,
    child: CoveCupertinoLiquidSurface(
      radius: 26,
      floating: true,
      child: Padding(
        padding: const EdgeInsets.all(4),
        child: Row(
          children: [
            for (var value = 0; value < 4; value++)
              Expanded(
                child: Semantics(
                  selected: value == index,
                  button: true,
                  child: CupertinoButton(
                    padding: EdgeInsets.zero,
                    minimumSize: const Size(0, 40),
                    onPressed: () => onChanged(value),
                    child: AnimatedContainer(
                      duration: CoveMotion.duration(
                        context,
                        standard: CoveCupertinoTokens.stateDuration,
                        reduced: Duration.zero,
                      ),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(22),
                        color: value == index
                            ? CupertinoColors.tertiarySystemFill.resolveFrom(
                                context,
                              )
                            : null,
                      ),
                      child: Text(
                        context.l10n.text(
                          const ['媒体', '观看', '资源', '设置'][value],
                        ),
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: value == index
                              ? FontWeight.w700
                              : FontWeight.w500,
                          color: CupertinoColors.label.resolveFrom(context),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            CupertinoButton(
              padding: EdgeInsets.zero,
              minimumSize: const Size.square(40),
              onPressed: onSearch,
              child: const Icon(
                CupertinoIcons.search,
                semanticLabel: '搜索媒体',
                size: 23,
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class _CoveCupertinoFloatingTabBarState
    extends State<CoveCupertinoFloatingTabBar>
    with TickerProviderStateMixin {
  static const _items = [
    // Capy 基调：激活态换实心圆润 glyph。CupertinoIcons 无 calendar_fill，
    // 「观看」保持描边并如实记录。
    (CupertinoIcons.tv, CupertinoIcons.tv_fill, '媒体'),
    (CupertinoIcons.calendar, CupertinoIcons.calendar, '观看'),
    (CupertinoIcons.folder, CupertinoIcons.folder_fill, '资源'),
    (CupertinoIcons.gear, CupertinoIcons.gear_solid, '设置'),
  ];

  late final AnimationController _selectionController = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 380),
  );
  late final Listenable _dockAnimation = _selectionController;
  late double _fromIndex = widget.index.toDouble();
  late double _toIndex = widget.index.toDouble();
  double? _dragPosition;
  int? _hoveredIndex;
  bool _searchPressed = false;

  Duration get _selectionDuration => CoveMotion.duration(
    context,
    standard: const Duration(milliseconds: 380),
    reduced: Duration.zero,
  );

  double get _selectionPosition {
    if (_dragPosition case final dragPosition?) return dragPosition;
    if (!_selectionController.isAnimating) return _toIndex;
    final curve = _selectionDuration == Duration.zero
        ? Curves.easeOutCubic
        : Curves.easeOutBack;
    final progress = curve.transform(_selectionController.value);
    return lerpDouble(_fromIndex, _toIndex, progress) ?? _toIndex;
  }

  @override
  void didUpdateWidget(CoveCupertinoFloatingTabBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    final duration = _selectionDuration;
    _selectionController.duration = duration;
    if (duration == Duration.zero && _selectionController.isAnimating) {
      _selectionController.stop();
      _fromIndex = widget.index.toDouble();
      _toIndex = widget.index.toDouble();
      _selectionController.value = 1;
    }
    if (oldWidget.index == widget.index) return;
    if (_toIndex == widget.index.toDouble() &&
        _selectionController.isAnimating) {
      return;
    }
    _fromIndex = _selectionPosition;
    _toIndex = widget.index.toDouble();
    if (duration == Duration.zero) {
      _selectionController.value = 1;
      return;
    }
    _selectionController.forward(from: 0);
  }

  @override
  void dispose() {
    _selectionController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Positioned(
    left: MediaQuery.sizeOf(context).width > 552
        ? (MediaQuery.sizeOf(context).width - 520) / 2
        : 16,
    right: MediaQuery.sizeOf(context).width > 552
        ? (MediaQuery.sizeOf(context).width - 520) / 2
        : 16,
    bottom:
        MediaQuery.viewPaddingOf(context).bottom +
        CoveCupertinoTokens.dockBottomInset,
    height: CoveCupertinoTokens.dockHeight,
    child: AnimatedSlide(
      offset: widget.hidden ? const Offset(0, 1.8) : Offset.zero,
      duration: CoveCupertinoTokens.stateDuration,
      child: IgnorePointer(
        ignoring: widget.hidden,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned(
              left: 0,
              right: CoveCupertinoTokens.dockSearchSize + 12,
              top: 0,
              bottom: 0,
              child: LayoutBuilder(
                builder: (context, dockConstraints) {
                  final contentWidth = dockConstraints.maxWidth - 6;
                  final reduced =
                      !CoveMotion.shouldAnimate(context) ||
                      CoveMotionScope.preferenceOf(context) ==
                          AppMotionPreference.reduced;
                  return TweenAnimationBuilder<double>(
                    tween: Tween(end: widget.collapsed ? 1 : 0),
                    duration: CoveMotion.duration(
                      context,
                      standard: CoveCupertinoTokens.stateDuration,
                      reduced: const Duration(milliseconds: 80),
                    ),
                    curve: Curves.easeOutCubic,
                    builder: (context, progress, _) {
                      final shapeProgress = reduced
                          ? (widget.collapsed ? 1.0 : 0.0)
                          : progress;
                      final width = lerpDouble(
                        dockConstraints.maxWidth,
                        CoveCupertinoTokens.dockSearchSize,
                        shapeProgress,
                      )!;
                      final expandedOpacity = (1 - progress * 3).clamp(
                        0.0,
                        1.0,
                      );
                      final compactOpacity = (progress * 3 - 2).clamp(0.0, 1.0);
                      return Align(
                        alignment: Alignment.centerLeft,
                        child: SizedBox(
                          width: width,
                          height: lerpDouble(
                            CoveCupertinoTokens.dockHeight,
                            CoveCupertinoTokens.dockSearchSize,
                            shapeProgress,
                          ),
                          child: CoveCupertinoLiquidSurface(
                            radius:
                                CoveCupertinoTokens.floatingNavigationRadius,
                            floating: true,
                            child: ClipRSuperellipse(
                              borderRadius: BorderRadius.circular(
                                CoveCupertinoTokens.floatingNavigationRadius,
                              ),
                              child: Stack(
                                clipBehavior: Clip.hardEdge,
                                children: [
                                  Positioned(
                                    left: 0,
                                    top: 0,
                                    width: dockConstraints.maxWidth,
                                    height: CoveCupertinoTokens.dockHeight,
                                    child: IgnorePointer(
                                      ignoring: widget.collapsed,
                                      child: ExcludeSemantics(
                                        excluding: widget.collapsed,
                                        child: Opacity(
                                          opacity: expandedOpacity,
                                          child: _expandedNavigation(
                                            context,
                                            contentWidth,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                  Positioned(
                                    left: 0,
                                    top: 0,
                                    width: CoveCupertinoTokens.dockSearchSize,
                                    height: CoveCupertinoTokens.dockSearchSize,
                                    child: IgnorePointer(
                                      ignoring: !widget.collapsed,
                                      child: ExcludeSemantics(
                                        excluding: !widget.collapsed,
                                        child: Opacity(
                                          opacity: compactOpacity,
                                          child: Semantics(
                                            button: true,
                                            label: context.l10n.text('展开导航'),
                                            child: CupertinoButton(
                                              minimumSize: const Size.square(
                                                CoveCupertinoTokens
                                                    .dockSearchSize,
                                              ),
                                              padding: EdgeInsets.zero,
                                              onPressed: widget.onExpand,
                                              child: Icon(
                                                _items[widget.index].$2,
                                                size: 23,
                                                color: CupertinoColors.label
                                                    .resolveFrom(context),
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      );
                    },
                  );
                },
              ),
            ),
            Positioned(
              right: 0,
              top: 2,
              width: CoveCupertinoTokens.dockSearchSize,
              height: CoveCupertinoTokens.dockSearchSize,
              child: Listener(
                onPointerDown: (_) => setState(() => _searchPressed = true),
                onPointerUp: (_) => setState(() => _searchPressed = false),
                onPointerCancel: (_) => setState(() => _searchPressed = false),
                child: AnimatedScale(
                  scale: _searchPressed ? 1.09 : 1,
                  duration: Duration(milliseconds: _searchPressed ? 140 : 240),
                  curve: Curves.easeOutCubic,
                  child: Semantics(
                    button: true,
                    label: context.l10n.text('搜索媒体'),
                    child: _CoveCupertinoSearchOrb(
                      dimension: CoveCupertinoTokens.dockSearchSize,
                      onTap: widget.onSearch,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );

  Widget _expandedNavigation(BuildContext context, double contentWidth) =>
      GestureDetector(
        behavior: HitTestBehavior.opaque,
        onLongPressStart: (details) =>
            _startLongPress(details.localPosition.dx, contentWidth),
        onLongPressMoveUpdate: (details) =>
            _updateLongPress(details.localPosition.dx, contentWidth),
        onLongPressEnd: (_) => _finishLongPress(commit: true),
        onLongPressCancel: () => _finishLongPress(commit: false),
        child: Padding(
          padding: const EdgeInsets.all(3),
          child: AnimatedBuilder(
            animation: _dockAnimation,
            builder: (context, _) {
              final tabWidth = contentWidth / _items.length;
              final position = _selectionPosition.clamp(
                0.0,
                (_items.length - 1).toDouble(),
              );
              return Stack(
                clipBehavior: Clip.none,
                children: [
                  Positioned(
                    left: position * tabWidth,
                    top: 0,
                    width: tabWidth,
                    height: CoveCupertinoTokens.dockTabHeight,
                    child: _selectionDroplet(context),
                  ),
                  Row(
                    children: [
                      for (
                        var itemIndex = 0;
                        itemIndex < _items.length;
                        itemIndex++
                      )
                        Expanded(child: _tabItem(context, itemIndex, position)),
                    ],
                  ),
                ],
              );
            },
          ),
        ),
      );

  Widget _tabItem(
    BuildContext context,
    int itemIndex,
    double selectionPosition,
  ) {
    final selected = itemIndex == widget.index;
    final item = _items[itemIndex];
    final activation = (1 - (selectionPosition - itemIndex).abs()).clamp(
      0.0,
      1.0,
    );
    // 深色胶囊上的激活项转白；未激活保持次要标签色。
    final color = Color.lerp(
      CupertinoColors.secondaryLabel.resolveFrom(context),
      CupertinoColors.white,
      Curves.easeOut.transform(activation),
    );
    return Semantics(
      button: true,
      selected: selected,
      label: context.l10n.text(item.$3),
      child: CupertinoButton(
        minimumSize: Size(0, CoveCupertinoTokens.dockTabHeight),
        padding: EdgeInsets.zero,
        pressedOpacity: .76,
        onPressed: () => widget.onChanged(itemIndex),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(activation > .5 ? item.$2 : item.$1, size: 22, color: color),
            const SizedBox(height: 3),
            Text(
              context.l10n.text(item.$3),
              maxLines: 1,
              style: TextStyle(
                color: color,
                fontSize: 11,
                fontWeight: activation > .5 ? FontWeight.w600 : FontWeight.w500,
                letterSpacing: 0,
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _startLongPress(double localX, double contentWidth) {
    _selectionController.stop();
    _hoveredIndex = null;
    _updateLongPress(localX, contentWidth);
    unawaited(HapticFeedback.lightImpact());
  }

  void _updateLongPress(double localX, double contentWidth) {
    final tabWidth = contentWidth / _items.length;
    final position = ((localX - 4) / tabWidth - .5).clamp(
      0.0,
      (_items.length - 1).toDouble(),
    );
    final hoveredIndex = position.round();
    if (_hoveredIndex != null && hoveredIndex != _hoveredIndex) {
      unawaited(HapticFeedback.selectionClick());
    }
    setState(() {
      _dragPosition = position;
      _hoveredIndex = hoveredIndex;
    });
  }

  void _finishLongPress({required bool commit}) {
    final start = _dragPosition;
    if (start == null) return;
    final target = commit ? start.round() : widget.index;
    setState(() {
      _dragPosition = null;
      _hoveredIndex = null;
      _fromIndex = start;
      _toIndex = target.toDouble();
    });
    _selectionController.duration = _selectionDuration;
    if (_selectionDuration == Duration.zero) {
      _selectionController.stop();
      _selectionController.value = 1;
    } else {
      _selectionController.forward(from: 0);
    }
    if (commit && target != widget.index) widget.onChanged(target);
  }

  Widget _selectionDroplet(BuildContext context) {
    // Capy 基调：活跃 droplet 是玻璃上的白色高光药丸，icon/文字保持白色。
    return DecoratedBox(
      decoration: BoxDecoration(
        color: const Color(0x3DFFFFFF),
        borderRadius: BorderRadius.circular(24),
      ),
    );
  }
}

/// Dock 右侧的独立搜索大圆钮：Capy 是暖白实心 orb（暗色深灰），不是玻璃。
class _CoveCupertinoSearchOrb extends StatelessWidget {
  const _CoveCupertinoSearchOrb({required this.dimension, required this.onTap});

  final double dimension;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final dark = CupertinoTheme.brightnessOf(context) == Brightness.dark;
    return DecoratedBox(
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        boxShadow: [CoveCupertinoTokens.overlayShadow],
      ),
      child: CupertinoButton(
        minimumSize: Size.square(dimension),
        padding: EdgeInsets.zero,
        pressedOpacity: .82,
        onPressed: onTap,
        child: DecoratedBox(
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: dark ? const Color(0xE6222226) : const Color(0xFFF3EFE7),
          ),
          child: Icon(
            CupertinoIcons.search,
            size: 23,
            color: CupertinoColors.label.resolveFrom(context),
          ),
        ),
      ),
    );
  }
}

class CoveCupertinoLiquidSurface extends StatelessWidget {
  const CoveCupertinoLiquidSurface({
    super.key,
    required this.radius,
    required this.child,
    this.borderColor,
    this.elevated = true,
    this.floating = false,
  });

  final double radius;
  final Widget child;
  final Color? borderColor;
  final bool elevated;
  final bool floating;

  @override
  Widget build(BuildContext context) {
    final preferences = CoveCupertinoGeneralScope.maybeOf(context);
    final liquid =
        floating &&
        preferences?.cupertinoGlassStyle == CupertinoGlassStyle.liquid;
    final radiusValue = BorderRadius.circular(radius);
    final fallbackColor = DeviceCapabilities.prefersReducedEffects
        ? CupertinoColors.secondarySystemGroupedBackground.resolveFrom(context)
        : liquid
        ? CupertinoTheme.brightnessOf(context) == Brightness.light
              ? CoveCupertinoColors.glassTintLight
              : CoveCupertinoColors.glassTintDark
        : CupertinoColors.systemBackground
              .resolveFrom(context)
              .withValues(alpha: .72);
    return CoveCupertinoMaterialSurface(
      borderRadius: radiusValue,
      fallbackColor: fallbackColor,
      borderColor:
          borderColor ??
          (CupertinoTheme.brightnessOf(context) == Brightness.light
              ? const Color(0x82FFFFFF)
              : const Color(0x24FFFFFF)),
      liquid: liquid,
      frostedFallback: floating,
      elevated: elevated,
      blur: defaultTargetPlatform == TargetPlatform.android ? 30 : 18,
      child: ClipRSuperellipse(borderRadius: radiusValue, child: child),
    );
  }
}

class CoveCupertinoGroup extends StatelessWidget {
  const CoveCupertinoGroup({
    super.key,
    required this.children,
    this.dividerInset = 64,
  });
  final List<Widget> children;
  final double dividerInset;

  @override
  Widget build(BuildContext context) => CoveCupertinoGroupedSurface(
    child: Column(
      children: [
        for (var i = 0; i < children.length; i++) ...[
          if (i > 0)
            Container(
              height: .5,
              margin: EdgeInsets.only(left: dividerInset),
              color: CupertinoColors.separator.resolveFrom(context),
            ),
          children[i],
        ],
      ],
    ),
  );
}

class CoveCupertinoRow extends StatelessWidget {
  const CoveCupertinoRow({
    super.key,
    required this.title,
    required this.icon,
    required this.onTap,
    this.subtitle,
    this.trailing,
    this.color = CupertinoColors.systemBlue,
  });
  final String title;
  final String? subtitle;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => CupertinoButton(
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
    onPressed: onTap,
    child: Row(
      children: [
        Container(
          width: CoveCupertinoTokens.rowIconSize,
          height: CoveCupertinoTokens.rowIconSize,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          child: Icon(icon, size: 17, color: CupertinoColors.white),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                context.l10n.text(title),
                style: CoveCupertinoTypography.body(context),
              ),
              if (subtitle != null)
                Padding(
                  padding: const EdgeInsets.only(top: 3),
                  child: Text(
                    context.l10n.text(subtitle!),
                    style: CoveCupertinoTypography.metadata(context),
                  ),
                ),
            ],
          ),
        ),
        ?trailing,
        const SizedBox(width: 8),
        Icon(
          CupertinoIcons.chevron_forward,
          size: 15,
          color: CupertinoColors.tertiaryLabel.resolveFrom(context),
        ),
      ],
    ),
  );
}

class CoveCupertinoSectionTitle extends StatelessWidget {
  const CoveCupertinoSectionTitle(this.title, {super.key, this.trailing});
  final String title;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 22, bottom: 10),
    child: Row(
      children: [
        Expanded(
          child: Text(
            context.l10n.text(title),
            style: CoveCupertinoTypography.sectionTitle(context),
          ),
        ),
        ?trailing,
      ],
    ),
  );
}

class CoveCupertinoLibrarySectionTitle extends StatelessWidget {
  const CoveCupertinoLibrarySectionTitle({
    super.key,
    required this.title,
    required this.onOpen,
    this.count,
    this.trailing,
  });

  final String title;
  final int? count;
  final VoidCallback onOpen;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 26, bottom: 12),
    child: Row(
      children: [
        Expanded(
          child: CupertinoButton(
            minimumSize: const Size(0, 44),
            padding: EdgeInsets.zero,
            onPressed: onOpen,
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: CoveTextStyle.headline.of(context, emphasized: true)
                        .copyWith(color: CoveCupertinoColors.primaryText(context)),
                  ),
                ),
                if (count != null) ...[
                  DecoratedBox(
                    decoration: BoxDecoration(
                      // 中性胶囊徽章：不再使用系统蓝强调，随主题明暗解析。
                      color: CupertinoColors.tertiarySystemFill.resolveFrom(
                        context,
                      ),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      child: Text(
                        '$count',
                        style: CoveTextStyle.caption1.of(context, emphasized: true)
                            .copyWith(
                              fontFeatures: const [FontFeature.tabularFigures()],
                              color: CoveCupertinoColors.secondaryText(context),
                            ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 5),
                ],
                Icon(
                  CupertinoIcons.chevron_forward,
                  size: 16,
                  color: CupertinoColors.secondaryLabel.resolveFrom(context),
                ),
              ],
            ),
          ),
        ),
        if (trailing != null) ...[const SizedBox(width: 4), trailing!],
      ],
    ),
  );
}

class CoveCupertinoStatus extends StatelessWidget {
  const CoveCupertinoStatus({super.key, required this.message, this.onRetry});
  final String message;
  final VoidCallback? onRetry;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 20),
    child: Column(
      children: [
        Text(
          context.l10n.text(message),
          textAlign: TextAlign.center,
          style: CoveCupertinoTypography.status(context),
        ),
        if (onRetry != null)
          CupertinoButton(
            onPressed: onRetry,
            child: Text(context.l10n.text('重试')),
          ),
      ],
    ),
  );
}

Future<Color> coveCupertinoHeroSurfaceColor(
  BuildContext context,
  ImageProvider provider,
) async {
  final theme = Theme.of(context);
  final base = CoveCupertinoColors.background(context);
  final seedColor = await artworkAverageColor(provider);
  final extracted = ColorScheme.fromSeed(
    seedColor: seedColor,
    brightness: theme.brightness,
    dynamicSchemeVariant: DynamicSchemeVariant.fidelity,
  );
  return Color.lerp(base, extracted.surfaceContainer, .68)!;
}

class CoveCupertinoServerHero extends StatelessWidget {
  const CoveCupertinoServerHero({
    super.key,
    required this.server,
    required this.item,
    required this.background,
    required this.onOpen,
    this.onImageProvider,
  });

  final Server server;
  final MediaItem item;
  final Color background;
  final VoidCallback onOpen;
  final ValueChanged<ImageProvider>? onImageProvider;

  @override
  Widget build(BuildContext context) => AppleScopedCardButton(
    minimumSize: Size.zero,
    padding: EdgeInsets.zero,
    pressedOpacity: .9,
    onPressed: onOpen,
    child: Stack(
      fit: StackFit.expand,
      children: [
        CoveCupertinoMediaImage(
          server: server,
          item: item,
          landscape: true,
          borderRadius: BorderRadius.zero,
          onImageProvider: onImageProvider,
        ),
        CoveCupertinoHeroOverlay(
          background: background,
          title: item.name,
          logo: item.logoImageTag == null ? null : _logo(context),
          metadata: _metadata(context),
          overview: item.overview,
        ),
      ],
    ),
  );

  Widget _logo(BuildContext context) {
    final image = MediaImageRequest.logo(
      server,
      item,
      quality: AppDisplayLayoutScope.imageQualityOf(context),
    );
    return SizedBox(
      height: 52,
      width: double.infinity,
      child: CachedNetworkImage(
        imageUrl: image.uri.toString(),
        httpHeaders: image.headers,
        cacheKey: image.cacheKey,
        cacheManager: CoveImageCacheManager.instance,
        fit: BoxFit.contain,
        errorWidget: (_, _, _) => Text(
          item.name,
          maxLines: 1,
          textAlign: TextAlign.center,
          overflow: TextOverflow.ellipsis,
          style: CoveCupertinoTypography.rootTitle(context),
        ),
      ),
    );
  }

  Widget _metadata(BuildContext context) {
    final labelColor = CupertinoColors.secondaryLabel.resolveFrom(context);
    final textStyle = CoveTextStyle.caption1
        .of(context, emphasized: true)
        .copyWith(color: labelColor);
    final genre =
        item.genres.firstOrNull ??
        switch (item.type) {
          'Movie' => context.l10n.text('电影'),
          'Series' => context.l10n.text('剧集'),
          _ => null,
        };
    final metadata = <Widget>[
      if (item.rating case final rating?)
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              CupertinoIcons.star_fill,
              size: 13,
              color: CupertinoColors.systemYellow,
            ),
            const SizedBox(width: 3),
            Text(rating.toStringAsFixed(1), style: textStyle),
          ],
        ),
      if (item.year case final year?) Text('$year', style: textStyle),
      if (genre != null) Text(genre, style: textStyle),
      if (item.officialRating?.trim() case final String officialRating
          when officialRating.isNotEmpty)
        DecoratedBox(
          decoration: BoxDecoration(
            border: Border.all(color: labelColor, width: 1),
            borderRadius: BorderRadius.circular(4),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
            child: Text(officialRating, style: textStyle),
          ),
        ),
    ];
    return Semantics(
      label: [
        if (item.rating != null) '评分 ${item.rating!.toStringAsFixed(1)}',
        if (item.year != null) '${item.year}',
        ?genre,
        if (item.officialRating?.trim().isNotEmpty == true)
          item.officialRating!.trim(),
      ].join('，'),
      child: ExcludeSemantics(
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (var index = 0; index < metadata.length; index++) ...[
                if (index > 0) ...[
                  const SizedBox(width: 7),
                  Text('·', style: textStyle),
                  const SizedBox(width: 7),
                ],
                metadata[index],
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class CoveCupertinoHeroOverlay extends StatelessWidget {
  const CoveCupertinoHeroOverlay({
    super.key,
    required this.background,
    required this.title,
    required this.metadata,
    this.logo,
    this.overview,
  });

  final Color background;
  final String title;
  final Widget metadata;
  final Widget? logo;
  final String? overview;

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      // 无黑影：图片后段直接沉入页面环境色，文字压在雾化色上（Capy 观感）。
      DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            stops: const [0, .40, .62, .82, 1],
            colors: [
              const Color(0x00000000),
              const Color(0x00000000),
              background.withValues(alpha: .55),
              background.withValues(alpha: .92),
              background,
            ],
          ),
        ),
      ),
      Positioned(
        left: CoveCupertinoTokens.pageHorizontalInset + 6,
        right: CoveCupertinoTokens.pageHorizontalInset + 6,
        bottom: 30,
        child: Align(
          alignment: Alignment.bottomCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                logo ??
                    Text(
                      title,
                      maxLines: 2,
                      textAlign: TextAlign.center,
                      overflow: TextOverflow.ellipsis,
                      style: CoveCupertinoTypography.rootTitle(context),
                    ),
                const SizedBox(height: 8),
                metadata,
                if (overview?.trim().isNotEmpty == true) ...[
                  const SizedBox(height: 8),
                  Text(
                    overview!.trim(),
                    maxLines: 2,
                    textAlign: TextAlign.center,
                    overflow: TextOverflow.ellipsis,
                    style: CoveCupertinoTypography.status(context)
                        .copyWith(height: 1.25),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    ],
  );
}

String coveCupertinoServerRailMetadata(
  MediaItem item, {
  required bool resume,
  required bool landscape,
  required bool showYear,
  required bool showRating,
}) {
  if (resume && item.type == 'Episode') {
    // Capy 继续观看卡的元数据格式：S1:E3 · 第 3 集（S:E + 集名）。
    final label = [
      if (item.parentIndexNumber != null && item.indexNumber != null)
        'S${item.parentIndexNumber}:E${item.indexNumber}'
      else ...[
        if (item.parentIndexNumber != null) 'S${item.parentIndexNumber}',
        if (item.indexNumber != null) 'E${item.indexNumber}',
      ],
      if (item.name.isNotEmpty) item.name,
    ].join(' · ');
    if (label.isNotEmpty) return label;
  }
  return [
    if (landscape) item.name,
    if (showYear && item.year != null) '${item.year}',
    if (showRating && item.rating != null)
      '★ ${item.rating!.toStringAsFixed(1)}',
  ].join(' · ');
}

class CoveCupertinoContentRail extends StatelessWidget {
  const CoveCupertinoContentRail({
    super.key,
    required this.count,
    required this.titleAt,
    required this.metadataAt,
    required this.imageAt,
    required this.onOpen,
    this.onOpenFrom,
    this.landscape = false,
    this.resume = false,
    this.hero = false,
    this.scale = 1,
    this.showTitle = true,
    this.showRank = false,
  });

  final int count;
  final String Function(int) titleAt;
  final String Function(int) metadataAt;
  final Widget Function(int) imageAt;
  final void Function(int) onOpen;
  final void Function(int, Rect)? onOpenFrom;
  final bool landscape;
  final bool resume;
  final bool hero;
  final double scale;
  final bool showTitle;
  final bool showRank;

  @override
  Widget build(BuildContext context) {
    final width =
        (hero
            ? 300.0
            : resume
            // Capy 基准：继续观看卡固定 156dp 宽，16:9 图 + 下方标题/元数据。
            ? 156.0
            : landscape
            ? CoveCupertinoTokens.landscapeCardWidth
            : CoveCupertinoTokens.posterCardWidth) *
        scale;
    final imageHeight = hero
        ? 190.0 * scale
        : width /
              (landscape || resume
                  ? CoveCupertinoTokens.landscapeAspectRatio
                  : CoveCupertinoTokens.posterAspectRatio);
    return SizedBox(
      height:
          imageHeight +
          (showTitle ? MediaQuery.textScalerOf(context).scale(20) * 2 + 22 : 0),
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        physics: const BouncingScrollPhysics(),
        itemCount: count,
        separatorBuilder: (_, _) => SizedBox(
          width: landscape || resume || hero
              ? 12
              : CoveCupertinoTokens.posterCardSpacing,
        ),
        itemBuilder: (context, index) => SizedBox(
          width: width,
          child: Builder(
            builder: (cardContext) => AppleScopedCardButton(
              padding: EdgeInsets.zero,
              alignment: Alignment.topLeft,
              onPressed: () {
                final box = cardContext.findRenderObject() as RenderBox;
                final rect = box.localToGlobal(Offset.zero) & box.size;
                if (onOpenFrom case final callback?) {
                  callback(index, rect);
                } else {
                  onOpen(index);
                }
              },
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: width,
                    height: imageHeight,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        imageAt(index),
                        if (showRank)
                          Positioned(
                            left: 7,
                            top: 7,
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                color: const Color(0xCC000000),
                                borderRadius: BorderRadius.circular(5),
                              ),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 7,
                                  vertical: 4,
                                ),
                                child: Text(
                                  '#${index + 1}',
                                  style: const TextStyle(
                                    color: CupertinoColors.white,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  if (showTitle) ...[
                    const SizedBox(height: 8),
                    Text(
                      titleAt(index),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: CoveTextStyle.footnote
                          .of(context, emphasized: true)
                          .copyWith(color: CoveCupertinoColors.primaryText(context)),
                    ),
                    Text(
                      metadataAt(index),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: CoveTextStyle.caption1.of(context).copyWith(
                        color: CoveCupertinoColors.secondaryText(context),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class CoveCupertinoLibraryRail extends StatelessWidget {
  const CoveCupertinoLibraryRail({
    super.key,
    required this.server,
    required this.libraries,
    required this.onOpen,
    this.scale = 1,
    this.showTitle = true,
    this.showRank = false,
  });

  final Server server;
  final List<MediaItem> libraries;
  final ValueChanged<MediaItem>? onOpen;
  final double scale;
  final bool showTitle;
  final bool showRank;

  @override
  Widget build(BuildContext context) => SizedBox(
    height:
        124 * scale +
        (showTitle
            ? 14 +
                  MediaQuery.textScalerOf(context).scale(
                        CoveTextStyle.footnote.size,
                      ) *
                      CoveTextStyle.footnote.leading /
                      CoveTextStyle.footnote.size +
                  MediaQuery.textScalerOf(context).scale(
                        CoveTextStyle.caption1.size,
                      ) *
                      CoveTextStyle.caption1.leading /
                      CoveTextStyle.caption1.size
            : 0),
    child: ListView.separated(
      scrollDirection: Axis.horizontal,
      physics: const BouncingScrollPhysics(),
      itemCount: libraries.length,
      separatorBuilder: (_, _) => const SizedBox(width: 12),
      itemBuilder: (context, index) {
        final library = libraries[index];
        final count = library.recursiveItemCount;
        final content = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 188 * scale,
              height: 124 * scale,
              child: Stack(
                children: [
                  Positioned.fill(
                    child: CoveCupertinoMediaImage(
                      server: server,
                      item: library,
                      landscape: true,
                      borderRadius: BorderRadius.circular(
                        CoveCupertinoTokens.thumbnailRadius,
                      ),
                    ),
                  ),
                  if (showRank && !showTitle)
                    Positioned(
                      left: 8,
                      top: 8,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: const Color(0xB3000000),
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          child: Text(
                            '${index + 1}',
                            style: const TextStyle(
                              color: CupertinoColors.white,
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            if (showTitle) ...[
              const SizedBox(height: 8),
              Text(
                showRank ? '${index + 1} ${library.name}' : library.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: CoveTextStyle.footnote
                    .of(context, emphasized: true)
                    .copyWith(color: CoveCupertinoColors.primaryText(context)),
              ),
              if (count != null)
                Text(
                  '$count 项',
                  maxLines: 1,
                  style: CoveTextStyle.caption1.of(context).copyWith(
                    color: CoveCupertinoColors.secondaryText(context),
                  ),
                ),
            ],
          ],
        );
        return SizedBox(
          width: 188 * scale,
          child: onOpen == null
              ? content
              : AppleScopedCardButton(
                  minimumSize: Size.zero,
                  padding: EdgeInsets.zero,
                  alignment: Alignment.topLeft,
                  onPressed: () => onOpen!(library),
                  child: content,
                ),
        );
      },
    ),
  );
}

class CoveCupertinoMediaImage extends StatelessWidget {
  const CoveCupertinoMediaImage({
    super.key,
    required this.server,
    required this.item,
    this.landscape = false,
    this.borderRadius = const BorderRadius.all(
      Radius.circular(CoveCupertinoTokens.posterRadius),
    ),
    this.onImageProvider,
  });
  final Server server;
  final MediaItem item;
  final bool landscape;
  final BorderRadius borderRadius;
  final ValueChanged<ImageProvider>? onImageProvider;
  @override
  Widget build(BuildContext context) {
    final unplayedCount =
        item.isSeries &&
            AppDisplayLayoutScope.showSeriesEpisodeCountsOf(context)
        ? item.unplayedItemCount
        : null;
    final playedSeries =
        item.isSeries &&
        AppDisplayLayoutScope.showSeriesEpisodeCountsOf(context) &&
        item.isPlayed &&
        (unplayedCount == null || unplayedCount == 0);
    final rating =
        !landscape && AppDisplayLayoutScope.showPosterRatingsOf(context)
        ? item.rating
        : null;
    final quality = AppDisplayLayoutScope.imageQualityOf(context);
    final image = MediaImageRequest.bestAvailable(
      server,
      item,
      landscape: landscape,
      role: landscape ? MediaImageRole.episode : MediaImageRole.poster,
      quality: quality,
    );
    final placeholder = DecoratedBox(
      decoration: BoxDecoration(
        color: CupertinoColors.secondarySystemFill.resolveFrom(context),
        borderRadius: borderRadius,
        border: Border.all(
          color: CupertinoColors.separator
              .resolveFrom(context)
              .withValues(alpha: 0.35),
          width: 0.5,
        ),
      ),
      child: Center(
        child: Icon(
          item.isFolder ? CupertinoIcons.folder_fill : CupertinoIcons.film,
          size: 24,
          color: CupertinoColors.tertiaryLabel.resolveFrom(context),
        ),
      ),
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        final logicalWidth = constraints.hasBoundedWidth
            ? constraints.maxWidth
            : (landscape ? 320.0 : CoveCupertinoTokens.posterCardWidth);
        final cacheWidth =
            (logicalWidth * MediaQuery.devicePixelRatioOf(context))
                .ceil()
                .clamp(128, landscape ? 960 : 540);
        return ClipRSuperellipse(
          borderRadius: borderRadius,
          child: Stack(
            fit: StackFit.passthrough,
            children: [
              CachedNetworkImage(
                imageUrl: image.uri.toString(),
                memCacheWidth: cacheWidth,
                httpHeaders: image.headers,
                cacheKey: image.cacheKey,
                cacheManager: CoveImageCacheManager.instance,
                fit: BoxFit.cover,
                fadeInDuration: const Duration(milliseconds: 140),
                fadeOutDuration: Duration.zero,
                imageBuilder: (context, provider) {
                  onImageProvider?.call(provider);
                  return Image(
                    image: provider,
                    fit: BoxFit.cover,
                    filterQuality: FilterQuality.medium,
                  );
                },
                placeholder: (_, _) => placeholder,
                errorWidget: (_, _, _) => placeholder,
              ),
              if (!landscape && unplayedCount != null && unplayedCount > 0)
                PositionedDirectional(
                  top: 6,
                  end: 6,
                  child: _CupertinoPosterBadge(
                    label: '未看 $unplayedCount 集',
                    value: '$unplayedCount',
                  ),
                )
              else if (!landscape && playedSeries)
                const PositionedDirectional(
                  top: 6,
                  end: 6,
                  child: _CupertinoPosterBadge(label: '已看', value: '✓'),
                ),
              if (rating != null)
                PositionedDirectional(
                  bottom: 8,
                  end: 6,
                  child: _CupertinoPosterBadge(
                    label: '评分 ${rating.toStringAsFixed(1)}',
                    value: rating.toStringAsFixed(1),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

class CoveCupertinoResumeArtwork extends StatelessWidget {
  const CoveCupertinoResumeArtwork({
    super.key,
    required this.server,
    required this.item,
  });

  final Server server;
  final MediaItem item;

  @override
  Widget build(BuildContext context) {
    final duration = item.runtimeTicks ?? 0;
    if (duration <= 0) {
      return CoveCupertinoMediaImage(
        server: server,
        item: item,
        landscape: true,
      );
    }
    final progress = ((item.resumeTicks ?? 0) / duration).clamp(0.0, 1.0);
    return Stack(
      fit: StackFit.expand,
      children: [
        CoveCupertinoMediaImage(server: server, item: item, landscape: true),
        // Capy 继续观看卡只有底部细进度药丸，不放剩余时间徽章。
        Positioned(
          left: 8,
          right: 8,
          bottom: 7,
          child: ClipRSuperellipse(
            borderRadius: BorderRadius.circular(2),
            child: LinearProgressIndicator(
              minHeight: 3,
              value: progress,
              color: CupertinoColors.white,
              backgroundColor: const Color(0x66000000),
            ),
          ),
        ),
      ],
    );
  }
}

class _CupertinoPosterBadge extends StatelessWidget {
  const _CupertinoPosterBadge({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Semantics(
    label: context.l10n.text(label),
    child: ExcludeSemantics(
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: const Color(0x8A000000),
          borderRadius: BorderRadius.circular(6),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
          child: Text(
            value,
            style: const TextStyle(
              color: CupertinoColors.white,
              fontSize: 10,
              fontWeight: FontWeight.w600,
              height: 1.1,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),
        ),
      ),
    ),
  );
}
