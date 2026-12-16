import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/cupertino.dart' show CupertinoTheme;
import 'package:flutter/gestures.dart' show VelocityTracker, kTouchSlop;
import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/services.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';

import '../app/cove_localizations.dart';
import '../app/cove_navigation.dart';
import '../app/cove_cupertino_design.dart';
import '../core/storage/app_preferences.dart';
import 'apple_material.dart';
import 'icons/media_navigation_glyphs.dart';
import 'shape.dart';
import 'typography.dart';

/// Four neutral media destinations with an independent search orb.
/// Pointer-down raises a tab immediately; horizontal movement tracks the finger
/// and pointer-cancel restores the last committed destination.
class AppleNavigationDock extends StatefulWidget {
  const AppleNavigationDock({
    super.key,
    this.destinations,
    required this.index,
    required this.collapsed,
    required this.hidden,
    required this.onExpand,
    required this.onSearch,
    required this.onChanged,
    this.onMedia = false,
  });

  final List<CoveNavigationDestination>? destinations;
  final int index;
  final bool onMedia;
  final bool collapsed;
  final bool hidden;
  final VoidCallback onExpand;
  final VoidCallback onSearch;
  final ValueChanged<int> onChanged;

  @override
  State<AppleNavigationDock> createState() => _AppleNavigationDockState();
}

class _AppleNavigationDockState extends State<AppleNavigationDock>
    with SingleTickerProviderStateMixin {
  static const _destinations = <(MediaNavigationGlyph, String)>[
    (MediaNavigationGlyph.media, '媒体'),
    (MediaNavigationGlyph.watching, '观看'),
    (MediaNavigationGlyph.resources, '资源'),
    (MediaNavigationGlyph.settings, '设置'),
  ];
  int get _destinationCount =>
      widget.destinations?.length ?? _destinations.length;

  Widget _icon(int index, Color color, double size) {
    final destination = widget.destinations?[index];
    if (destination == null) {
      return MediaNavigationGlyphView(
        glyph: _destinations[index].$1,
        color: color,
        size: size,
      );
    }
    return Icon(
      index == widget.index ? destination.selectedIcon : destination.icon,
      color: color,
      size: size,
    );
  }

  static final _followSpring = SpringDescription.withDurationAndBounce(
    duration: const Duration(milliseconds: 180),
  );
  static final _settleSpring = SpringDescription.withDurationAndBounce(
    duration: const Duration(milliseconds: 400),
    bounce: .15,
  );

  late final AnimationController _lensPosition = AnimationController.unbounded(
    vsync: this,
  );
  TextDirection? _lensDirection;
  double? _lensTarget;
  VelocityTracker? _velocityTracker;
  int? _pointerId;
  int? _pressedIndex;
  double? _pressedVisualPosition;
  double? _pointerStartX;
  int? _startVisualIndex;
  bool _dragging = false;

  int _visualIndex(int index) => Directionality.of(context) == TextDirection.rtl
      ? _destinationCount - 1 - index
      : index;

  int _indexAt(Offset localPosition, double width) {
    final unit = (localPosition.dx / width).clamp(0.0, .999999);
    return _visualIndex((unit * _destinationCount).floor());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final direction = Directionality.of(context);
    if (_lensDirection != direction) {
      _lensDirection = direction;
      _lensTarget = _visualIndex(widget.index).toDouble();
      _lensPosition.value = _lensTarget!;
    } else if (MediaQuery.disableAnimationsOf(context) &&
        _lensPosition.isAnimating) {
      _lensPosition.value =
          _lensTarget ?? _visualIndex(widget.index).toDouble();
    }
  }

  @override
  void didUpdateWidget(covariant AppleNavigationDock oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.collapsed || widget.hidden) {
      _pointerId = null;
      _pressedIndex = null;
      _pressedVisualPosition = null;
      _pointerStartX = null;
      _startVisualIndex = null;
      _velocityTracker = null;
      _dragging = false;
    }
    if (CoveCupertinoLayout.usesAndroidStyle(context) &&
        _pointerId == null &&
        (oldWidget.index != widget.index ||
            widget.collapsed ||
            widget.hidden)) {
      _moveLensTo(_visualIndex(widget.index).toDouble());
    }
  }

  @override
  void dispose() {
    _lensPosition.dispose();
    super.dispose();
  }

  void _moveLensTo(double target, {bool following = false, double? velocity}) {
    if (_lensTarget == target && velocity == null) return;
    _lensTarget = target;
    if (MediaQuery.disableAnimationsOf(context)) {
      _lensPosition.value = target;
      return;
    }
    _lensPosition.animateWith(
      SpringSimulation(
        following ? _followSpring : _settleSpring,
        _lensPosition.value,
        target,
        velocity ?? _lensPosition.velocity,
      ),
    );
  }

  bool _inside(Offset position, Size size) =>
      position.dx >= 0 &&
      position.dx <= size.width &&
      position.dy >= 0 &&
      position.dy <= size.height;

  void _pointerDown(PointerDownEvent event, Size size) {
    if (widget.collapsed || _pointerId != null || size.width <= 0) return;
    _pointerId = event.pointer;
    final index = _indexAt(event.localPosition, size.width);
    _pointerStartX = event.localPosition.dx;
    _startVisualIndex = _visualIndex(index);
    _dragging = false;
    if (CoveCupertinoLayout.usesAndroidStyle(context)) {
      _velocityTracker = VelocityTracker.withKind(event.kind)
        ..addPosition(event.timeStamp, event.localPosition);
      _moveLensTo(_startVisualIndex!.toDouble());
    }
    setState(() {
      _pressedIndex = index;
      _pressedVisualPosition = null;
    });
    unawaited(HapticFeedback.lightImpact());
  }

  void _pointerMove(PointerMoveEvent event, Size size) {
    if (event.pointer != _pointerId || size.width <= 0) return;
    final androidStyle = CoveCupertinoLayout.usesAndroidStyle(context);
    if (androidStyle) {
      _velocityTracker?.addPosition(event.timeStamp, event.localPosition);
    }
    final delta = event.localPosition.dx - _pointerStartX!;
    final dragging = _dragging || delta.abs() >= kTouchSlop;
    _dragging = dragging;
    final inside = _inside(event.localPosition, size);
    final next = inside ? _indexAt(event.localPosition, size.width) : null;
    final position = inside && dragging
        ? (androidStyle
                  ? event.localPosition.dx / (size.width / _destinationCount) -
                        .5
                  : _startVisualIndex! +
                        delta / (size.width / _destinationCount))
              .clamp(0.0, (_destinationCount - 1).toDouble())
              .toDouble()
        : null;
    final changed = next != _pressedIndex;
    if (!changed && position == _pressedVisualPosition) return;
    if (androidStyle) {
      _moveLensTo(
        position ?? _visualIndex(next ?? widget.index).toDouble(),
        following: position != null,
      );
    }
    setState(() {
      _pressedIndex = next;
      _pressedVisualPosition = position;
    });
    if (changed && next != null) unawaited(HapticFeedback.selectionClick());
  }

  void _pointerUp(PointerUpEvent event, Size size) {
    if (event.pointer != _pointerId) return;
    var target = size.width > 0 && _inside(event.localPosition, size)
        ? _indexAt(event.localPosition, size.width)
        : null;
    if (CoveCupertinoLayout.usesAndroidStyle(context)) {
      _velocityTracker?.addPosition(event.timeStamp, event.localPosition);
      final unit = size.width / _destinationCount;
      final velocity = _velocityTracker?.getVelocity().pixelsPerSecond.dx ?? 0;
      if (_dragging && target != null && unit > 0) {
        final current = _visualIndex(target);
        final projected =
            (event.localPosition.dx / unit - .5 + velocity * .1 / unit)
                .round()
                .clamp(current - 1, current + 1)
                .clamp(0, _destinationCount - 1);
        if (projected != current) {
          target = _visualIndex(projected);
          unawaited(HapticFeedback.selectionClick());
        }
      }
      _moveLensTo(
        _visualIndex(target ?? widget.index).toDouble(),
        velocity: _dragging && target != null && unit > 0
            ? (velocity / unit).clamp(-12.0, 12.0)
            : null,
      );
    }
    _resetPointer();
    if (target != null && target != widget.index) widget.onChanged(target);
  }

  void _pointerCancel(PointerCancelEvent event) {
    if (event.pointer == _pointerId) {
      if (CoveCupertinoLayout.usesAndroidStyle(context)) {
        _moveLensTo(_visualIndex(widget.index).toDouble());
      }
      _resetPointer();
    }
  }

  void _resetPointer() {
    if (!mounted) return;
    setState(() {
      _pointerId = null;
      _pressedIndex = null;
      _pressedVisualPosition = null;
      _pointerStartX = null;
      _startVisualIndex = null;
      _velocityTracker = null;
      _dragging = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final useAndroidStyle = CoveCupertinoLayout.usesAndroidStyle(context);
    final scheme = Theme.of(context).colorScheme;
    final glass =
        CoveCupertinoGeneralScope.maybeOf(context)?.cupertinoGlassStyle !=
        CupertinoGlassStyle.none;
    final onMedia = glass && widget.onMedia;
    final brightness = onMedia ? Brightness.dark : Theme.of(context).brightness;
    final accent = useAndroidStyle || glass
        ? scheme.primary
        : CupertinoTheme.of(context).primaryColor;
    final androidHighlight = onMedia
        ? CoveCupertinoColors.mediaFloatingInk.withValues(alpha: .14)
        : accent.withValues(alpha: brightness == Brightness.light ? .10 : .18);
    final androidHighlightBorder = brightness == Brightness.light
        ? const Color(0xCCFFFFFF)
        : const Color(0x29FFFFFF);
    final panelFill = onMedia
        ? CoveCupertinoColors.mediaFloatingSurface
        : !glass
        ? (brightness == Brightness.light
            ? const Color(0xFFF9F9FB)
            : const Color(0xFF28282C))
        : brightness == Brightness.light
        ? (useAndroidStyle && !CoveCupertinoLayout.isTablet(context)
              ? scheme.surface.withValues(alpha: .84)
              : const Color(0x99FFFFFF))
        : const Color(0x8A1F2126);
    final ink = brightness == Brightness.light
        ? const Color(0xFF161719)
        : const Color(0xFFF3F2F0);
    final mutedInk = brightness == Brightness.light
        ? const Color(0xFF1C1C1E)
        : const Color(0xFFD1D1D6);
    final outline = onMedia
        ? CoveCupertinoColors.mediaFloatingBorder
        : brightness == Brightness.light
        ? (glass ? const Color(0x70FFFFFF) : const Color(0x1A000000))
        : const Color(0x38FFFFFF);
    final screenWidth = MediaQuery.sizeOf(context).width;
    final horizontalInset = screenWidth > 552 ? (screenWidth - 520) / 2 : 16.0;
    const searchSize = 56.0;
    const searchGap = 12.0;
    final dockMaxWidth =
        screenWidth - horizontalInset * 2 - searchSize - searchGap;
    final bottom = MediaQuery.viewPaddingOf(context).bottom + 10;
    final reducedMotion = MediaQuery.disableAnimationsOf(context);
    final scaledLabelSize = MediaQuery.textScalerOf(context).scale(9);
    final labelLines = scaledLabelSize > 11.7 ? 2 : 1;
    final dockHeight = math.max(56.0, 33 + scaledLabelSize * 1.2 * labelLines);

    return Positioned(
      left: horizontalInset,
      right: horizontalInset,
      bottom: bottom,
      height: dockHeight + 12,
      child: GlassBackdropGroup(
        child: AnimatedSlide(
          offset: widget.hidden ? const Offset(0, 1.8) : Offset.zero,
          duration: reducedMotion
              ? Duration.zero
              : const Duration(milliseconds: 190),
          curve: Curves.easeOutCubic,
          child: ExcludeSemantics(
            excluding: widget.hidden,
            child: ExcludeFocus(
              excluding: widget.hidden,
              child: IgnorePointer(
                ignoring: widget.hidden,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    AnimatedPositioned(
                      duration: reducedMotion
                          ? Duration.zero
                          : const Duration(milliseconds: 210),
                      curve: Curves.easeOutCubic,
                      left: 0,
                      bottom: 3,
                      width: widget.collapsed ? 56 : dockMaxWidth,
                      height: widget.collapsed ? 56 : dockHeight,
                      child: AnimatedContainer(
                        duration: reducedMotion
                            ? Duration.zero
                            : const Duration(milliseconds: 210),
                        curve: Curves.easeOutCubic,
                        child: AppleMaterialSurface(
                          role: 'navigation-dock',
                          borderRadius: CoveRadius.full,
                          fillColor: panelFill,
                          borderColor: outline,
                          brightness: brightness,
                          elevated: true,
                          child: RepaintBoundary(
                            child: AnimatedSwitcher(
                              duration: reducedMotion
                                  ? Duration.zero
                                  : const Duration(milliseconds: 120),
                              switchInCurve: Curves.easeOut,
                              switchOutCurve: Curves.easeIn,
                              child: widget.collapsed
                                  ? _CollapsedEntry(
                                      key: const ValueKey('collapsed-entry'),
                                      icon: _icon(widget.index, ink, 24),
                                      onExpand: widget.onExpand,
                                    )
                                  : LayoutBuilder(
                                      key: const ValueKey(
                                        'expanded-destinations',
                                      ),
                                      builder: (context, constraints) {
                                        final itemWidth =
                                            constraints.maxWidth /
                                            _destinationCount;
                                        final highlight =
                                            _pressedVisualPosition ??
                                            _visualIndex(widget.index)
                                                .toDouble();
                                        final lens = IgnorePointer(
                                          child: AnimatedScale(
                                            scale: _pressedIndex == null
                                                ? 1
                                                : 1.06,
                                            duration: reducedMotion
                                                ? Duration.zero
                                                : const Duration(
                                                    milliseconds: 90,
                                                  ),
                                            child: DecoratedBox(
                                              decoration: ShapeDecoration(
                                                color: useAndroidStyle
                                                    ? Color.alphaBlend(
                                                        ink.withValues(
                                                          alpha:
                                                              _pressedIndex ==
                                                                  null
                                                              ? 0
                                                              : .08,
                                                        ),
                                                        androidHighlight,
                                                      )
                                                    : ink.withValues(
                                                        alpha:
                                                            _pressedIndex ==
                                                                null
                                                            ? .12
                                                            : .18,
                                                      ),
                                                shape: StadiumBorder(
                                                  side: glass
                                                      ? BorderSide(
                                                          color:
                                                              androidHighlightBorder,
                                                          width: 0.5,
                                                        )
                                                      : BorderSide.none,
                                                ),
                                              ),
                                            ),
                                          ),
                                        );
                                        return Listener(
                                          behavior: HitTestBehavior.opaque,
                                          onPointerDown: (event) =>
                                              _pointerDown(
                                                event,
                                                constraints.biggest,
                                              ),
                                          onPointerMove: (event) =>
                                              _pointerMove(
                                                event,
                                                constraints.biggest,
                                              ),
                                          onPointerUp: (event) => _pointerUp(
                                            event,
                                            constraints.biggest,
                                          ),
                                          onPointerCancel: _pointerCancel,
                                          child: Stack(
                                            fit: StackFit.expand,
                                            children: [
                                              if (useAndroidStyle)
                                                AnimatedBuilder(
                                                  animation: _lensPosition,
                                                  child: lens,
                                                  builder: (context, child) {
                                                    final position = _lensPosition
                                                        .value
                                                        .clamp(
                                                          0.0,
                                                          (_destinationCount -
                                                                  1)
                                                              .toDouble(),
                                                        );
                                                    final speed = reducedMotion
                                                        ? 0.0
                                                        : (_lensPosition
                                                                      .velocity
                                                                      .abs() /
                                                                  8)
                                                              .clamp(0.0, 1.0);
                                                    final center =
                                                        (position + .5) *
                                                        itemWidth;
                                                    final maxWidth =
                                                        math.min(
                                                          center,
                                                          constraints.maxWidth -
                                                              center,
                                                        ) *
                                                        2;
                                                    final stretch = math.min(
                                                      1 + .1 * speed,
                                                      math.max(
                                                        1.0,
                                                        maxWidth /
                                                            (itemWidth - 4),
                                                      ),
                                                    );
                                                    return Positioned(
                                                      left:
                                                          position * itemWidth +
                                                          2,
                                                      width: itemWidth - 4,
                                                      top: 4,
                                                      bottom: 4,
                                                      child: Transform.scale(
                                                        scaleX: stretch,
                                                        scaleY: 1 - .03 * speed,
                                                        child: child,
                                                      ),
                                                    );
                                                  },
                                                )
                                              else
                                                AnimatedPositioned(
                                                  duration:
                                                      reducedMotion ||
                                                          _pressedVisualPosition !=
                                                              null
                                                      ? Duration.zero
                                                      : const Duration(
                                                          milliseconds: 190,
                                                        ),
                                                  curve: Curves.easeOutCubic,
                                                  left:
                                                      highlight * itemWidth + 2,
                                                  width: itemWidth - 4,
                                                  top: 4,
                                                  bottom: 4,
                                                  child: lens,
                                                ),
                                              Row(
                                                children: [
                                                  for (
                                                    var i = 0;
                                                    i < _destinationCount;
                                                    i++
                                                  )
                                                    Expanded(
                                                      child: _Destination(
                                                        icon: _icon(
                                                          i,
                                                          (useAndroidStyle ||
                                                                      !glass) &&
                                                                  i ==
                                                                      widget
                                                                          .index
                                                              ? accent
                                                              : ink,
                                                          22,
                                                        ),
                                                        label:
                                                            widget
                                                                .destinations?[i]
                                                                .label ??
                                                            context.l10n.text(
                                                              _destinations[i]
                                                                  .$2,
                                                            ),
                                                        selected:
                                                            i == widget.index,
                                                        raised:
                                                            i == _pressedIndex,
                                                        labelLines: labelLines,
                                                        ink:
                                                            (useAndroidStyle ||
                                                                    !glass) &&
                                                                i ==
                                                                    widget.index
                                                            ? accent
                                                            : ink,
                                                        mutedInk: mutedInk,
                                                        onTap: () =>
                                                            widget.onChanged(i),
                                                      ),
                                                    ),
                                                ],
                                              ),
                                            ],
                                          ),
                                        );
                                      },
                                    ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    Positioned(
                      right: 0,
                      bottom: 3,
                      width: searchSize,
                      height: searchSize,
                      child: _SearchOrb(
                        dimension: searchSize,
                        fillColor: panelFill,
                        borderColor: outline,
                        ink: ink,
                        brightness: brightness,
                        onTap: widget.onSearch,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Destination extends StatefulWidget {
  const _Destination({
    required this.icon,
    required this.label,
    required this.selected,
    required this.raised,
    required this.labelLines,
    required this.ink,
    required this.mutedInk,
    required this.onTap,
  });

  final Widget icon;
  final String label;
  final bool selected;
  final bool raised;
  final int labelLines;
  final Color ink;
  final Color mutedInk;
  final VoidCallback onTap;

  @override
  State<_Destination> createState() => _DestinationState();
}

class _DestinationState extends State<_Destination> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final reducedMotion = MediaQuery.disableAnimationsOf(context);
    return Semantics(
      button: true,
      selected: widget.selected,
      label: widget.label,
      onTap: widget.onTap,
      child: ExcludeSemantics(
        child: FocusableActionDetector(
          onShowFocusHighlight: (focused) => setState(() => _focused = focused),
          actions: <Type, Action<Intent>>{
            ActivateIntent: CallbackAction<ActivateIntent>(
              onInvoke: (_) {
                widget.onTap();
                return null;
              },
            ),
          },
          child: AnimatedScale(
            scale: widget.raised && widget.labelLines == 1 && !reducedMotion
                ? 1.08
                : 1,
            duration: reducedMotion
                ? Duration.zero
                : const Duration(milliseconds: 90),
            curve: Curves.easeOutCubic,
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(24),
                border: _focused
                    ? Border.all(
                        color: widget.ink.withValues(alpha: .8),
                        width: 2,
                      )
                    : null,
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 4),
                child: SizedBox.expand(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      widget.icon,
                      const SizedBox(height: 3),
                      Text(
                        widget.label,
                        textAlign: TextAlign.center,
                        maxLines: widget.labelLines,
                        overflow: TextOverflow.ellipsis,
                        style: CoveTextStyle.caption2
                            .of(context, emphasized: widget.selected)
                            .copyWith(
                              color: widget.selected
                                  ? widget.ink
                                  : widget.mutedInk,
                              fontSize: 9,
                              height: 1.2,
                              fontWeight: widget.selected
                                  ? FontWeight.w600
                                  : FontWeight.w500,
                            ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _CollapsedEntry extends StatelessWidget {
  const _CollapsedEntry({
    super.key,
    required this.icon,
    required this.onExpand,
  });

  final Widget icon;
  final VoidCallback onExpand;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: context.l10n.text('展开导航'),
    onTap: onExpand,
    child: ExcludeSemantics(
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onExpand,
          customBorder: const CircleBorder(),
          splashFactory: NoSplash.splashFactory,
          child: Center(child: icon),
        ),
      ),
    ),
  );
}

class _SearchOrb extends StatefulWidget {
  const _SearchOrb({
    required this.dimension,
    required this.fillColor,
    required this.borderColor,
    required this.ink,
    required this.brightness,
    required this.onTap,
  });

  final double dimension;
  final Color fillColor;
  final Color borderColor;
  final Color ink;
  final Brightness brightness;
  final VoidCallback onTap;

  @override
  State<_SearchOrb> createState() => _SearchOrbState();
}

class _SearchOrbState extends State<_SearchOrb> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    return Listener(
      onPointerDown: (_) => setState(() => _pressed = true),
      onPointerUp: (_) => setState(() => _pressed = false),
      onPointerCancel: (_) => setState(() => _pressed = false),
      child: AnimatedScale(
        scale: _pressed && !MediaQuery.disableAnimationsOf(context) ? .94 : 1,
        duration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : const Duration(milliseconds: 105),
        curve: Curves.easeOutCubic,
        child: Semantics(
          button: true,
          label: context.l10n.text('搜索媒体'),
          onTap: widget.onTap,
          child: ExcludeSemantics(
            child: AppleMaterialSurface(
              role: 'search-orb',
              borderRadius: BorderRadius.circular(widget.dimension / 2),
              fillColor: widget.fillColor,
              borderColor: widget.borderColor,
              brightness: widget.brightness,
              elevated: true,
              child: SizedBox.expand(
                child: Material(
                  color: Colors.transparent,
                  shape: const CircleBorder(),
                  child: InkWell(
                    onTap: widget.onTap,
                    customBorder: const CircleBorder(),
                    splashFactory: NoSplash.splashFactory,
                    child: Center(
                      child: Icon(
                        Icons.search_rounded,
                        size: 24,
                        color: widget.ink,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
