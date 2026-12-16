import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart' show ColorScheme, Divider, Material, MaterialType, Theme;
import 'package:flutter/physics.dart';
import 'package:flutter/rendering.dart'
    show RenderPointerListener, RenderRepaintBoundary;
import 'package:flutter/services.dart' show HapticFeedback;

import 'cove_motion.dart';
import 'cove_cupertino_scope.dart';
import 'device_capabilities.dart';
import 'device_layout.dart';
import '../core/storage/app_preferences.dart';
import '../ui/apple_material.dart';
import '../ui/apple_theme.dart';
import '../ui/color.dart';
import '../ui/surface.dart';
import '../ui/typography.dart';

export 'cove_cupertino_scope.dart';

/// Cupertino 页面只允许使用这三种骨架角色。
enum CoveCupertinoPageRole { root, standard, immersive }

enum CoveCupertinoFloatingSurfaceStyle { neutral, onMedia }

abstract final class CoveCupertinoLayout {
  static bool usesAndroidStyle(BuildContext context) =>
      !kIsWeb &&
      defaultTargetPlatform == TargetPlatform.android &&
      !DeviceLayout.isTv(context);

  static bool isTablet(BuildContext context) =>
      MediaQuery.sizeOf(context).shortestSide >= 600;

  static bool usesAndroidPhoneLayout(BuildContext context) =>
      usesAndroidStyle(context) && !isTablet(context);

  static bool topNavigation(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    if (CoveCupertinoGeneralScope.maybeOf(context)
            ?.cupertinoLandscapeMenuBottom ==
        true) {
      return false;
    }
    return isTablet(context) && size.width >= 960 && size.width > size.height;
  }

  static double heroHeight(BuildContext context, {bool detail = false}) {
    final size = MediaQuery.sizeOf(context);
    if (!isTablet(context)) {
      // Capy portrait baseline: roughly 42% of the available screen height.
      // Keep detail art slightly taller without shrinking the home hero.
      return (size.height * (detail ? .48 : .42)).clamp(
        detail ? 360.0 : 340.0,
        detail ? 520.0 : 500.0,
      );
    }
    return (size.height * (size.width > size.height ? .74 : .60)).clamp(
      400.0,
      760.0,
    );
  }
}

/// Cupertino 组件的稳定几何与动效参数。
abstract final class CoveCupertinoTokens {
  static const pageHorizontalInset = 16.0;
  static const compactPageInset = 16.0;
  static const pageTopInset = 4.0;
  static const pageBottomInset = 20.0;
  // 悬浮 Dock 会覆盖滚动内容，根页面末端需要留出完整的触控高度。
  static const rootNavigationClearance = 112.0;

  static const navigationBarHeight = 40.0;
  static const controlSize = 40.0;
  static const controlIconSize = 19.0;
  static const rowIconSize = 26.0;
  static const groupContentInset = 14.0;
  static const formFieldRadius = 10.0;
  static const formFieldVerticalInset = 7.0;
  static const formFieldSpacing = 12.0;

  static const posterCardWidth = 100.0;
  static const posterCardSpacing = 10.0;
  static const posterAspectRatio = 2 / 3;
  static const landscapeCardWidth = 156.0;
  static const landscapeAspectRatio = 16 / 9;

  // iOS 26 精致超椭圆圆角比例：海报错落有致、分组卡片收紧不显臃肿。
  static const posterRadius = 12.0;
  static const thumbnailRadius = 14.0;
  static const groupRadius = 18.0;
  static const floatingControlRadius = 20.0;
  static const floatingPillRadius = 22.0;
  static const floatingNavigationRadius = 28.0;
  static const modalRadius = 28.0;
  static const anchoredMenuWidth = 188.0;
  static const anchoredMenuRowHeight = 40.0;
  static const anchoredMenuRadius = 18.0;
  static const anchoredMenuHorizontalInset = 8.0;
  static const anchoredMenuVerticalInset = 6.0;
  static const anchoredMenuDuration = Duration(milliseconds: 450);

  static const dockHeight = 62.0;
  static const dockTabHeight = 54.0;
  static const dockSearchSize = 56.0;
  static const dockBottomInset = 10.0;

  static const immediateDuration = Duration(milliseconds: 140);
  static const stateDuration = Duration(milliseconds: 180);
  static const transitionDuration = Duration(milliseconds: 280);

  static const overlayBlur = 22.0;
  static const overlayShadow = BoxShadow(
    color: Color(0x16000000),
    blurRadius: 16,
    offset: Offset(0, 5),
  );
}

/// 页面与控件只能通过这些语义颜色建立层级。
abstract final class CoveCupertinoColors {
  static const pageBackground = CupertinoDynamicColor.withBrightness(
    color: Color(0xFFF2F2F7),
    darkColor: Color(0xFF111216),
  );
  static const floatingSurface = CupertinoDynamicColor.withBrightness(
    color: Color(0x9EFFFFFF),
    darkColor: Color(0x8C23252A),
  );
  static const floatingBorder = CupertinoDynamicColor.withBrightness(
    color: Color(0xD6FFFFFF),
    darkColor: Color(0x3DFFFFFF),
  );
  static const mediaFloatingSurface = Color(0x9616181D);
  static const mediaFloatingBorder = Color(0x2EFFFFFF);
  static const mediaFloatingInk = Color(0xFFF3F2F0);

  /// 玻璃 tint/backer 在亮暗两种外观下的固定调性。暗色黑主导但压低 alpha，
  /// 让 Dock 背后的页面颜色透出来——Capy 的玻璃读起来是"有色雾"而非黑板。
  static const glassTintLight = Color(0x5CFFFFFF);
  static const glassTintDark = Color(0x4D101014);
  static const glassBackerLight = Color(0x12FFFFFF);
  static const glassBackerDark = Color(0x33000000);

  static Color baseBackground(BuildContext context) =>
      CoveCupertinoLayout.usesAndroidStyle(context) &&
          CoveSurfaceScope.maybeOf(context) != null
      ? CoveSurfaceLevel.page.colorOf(Theme.of(context).colorScheme)
      : pageBackground.resolveFrom(context);

  static Color background(BuildContext context) {
    final preferences = CoveCupertinoGeneralScope.maybeOf(context);
    if (preferences?.cupertinoBackgroundStyle ==
        CupertinoBackgroundStyle.dynamicColor) {
      return CoveCupertinoGeneralScope.artworkOf(context)?.color ??
          baseBackground(context);
    }
    return baseBackground(context);
  }

  static Color groupedSurface(BuildContext context) {
    final level = CoveSurfaceScope.maybeOf(context);
    if (level != null) return level.next.colorOf(Theme.of(context).colorScheme);
    return CupertinoColors.secondarySystemGroupedBackground.resolveFrom(
      context,
    );
  }

  static Color controlAccent(BuildContext context) =>
      CoveCupertinoLayout.usesAndroidStyle(context)
      ? Theme.of(context).colorScheme.primary
      : CupertinoColors.label.resolveFrom(context);

  static Color selectionAccent(BuildContext context) =>
      CoveCupertinoLayout.usesAndroidStyle(context)
      ? Theme.of(context).colorScheme.primary
      : CupertinoColors.activeBlue.resolveFrom(context);

  static Color primaryText(BuildContext context) =>
      CoveCupertinoLayout.usesAndroidStyle(context)
      ? Theme.of(context).colorScheme.onSurface
      : CupertinoColors.label.resolveFrom(context);

  static Color secondaryText(BuildContext context) =>
      CoveCupertinoLayout.usesAndroidStyle(context)
      ? Theme.of(context).colorScheme.onSurfaceVariant
      : CupertinoColors.secondaryLabel.resolveFrom(context);
}

class CoveCupertinoBackdrop extends StatelessWidget {
  const CoveCupertinoBackdrop({super.key, this.color, this.heroTint});
  final Color? color;

  /// Hero 取色浓色：非空时背景改为自顶部向下沉入页面底色的长渐变
  /// （Capy 首页的"环境色雾"），整页沉浸而非灰底。
  final Color? heroTint;

  @override
  Widget build(BuildContext context) {
    final background = color ?? CoveCupertinoColors.background(context);
    final style = CoveCupertinoGeneralScope.maybeOf(context)
        ?.cupertinoBackgroundStyle;
    final artwork = CoveCupertinoGeneralScope.artworkOf(context);
    if (heroTint != null) {
      final base = CoveCupertinoColors.baseBackground(context);
      final tint = heroTint!;
      return DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            stops: const [0, .48, 1],
            colors: [tint, Color.lerp(tint, base, .55)!, base],
          ),
        ),
      );
    }
    if (style == CupertinoBackgroundStyle.artwork && artwork?.image != null) {
      final foreground = ColoredBox(color: background.withValues(alpha: .76));
      return Stack(
        fit: StackFit.expand,
        children: [
          Image(image: artwork!.image!, fit: BoxFit.cover),
          if (DeviceCapabilities.prefersReducedEffects)
            foreground
          else
            BackdropFilter(
              filter: ui.ImageFilter.blur(sigmaX: 60, sigmaY: 60),
              child: foreground,
            ),
        ],
      );
    }
    if (style == CupertinoBackgroundStyle.dynamicColor &&
        artwork?.color != null) {
      // Hero 取色的长渐变：颜色在近半页保持可感知，再缓慢沉入页面底色。
      final base = CoveCupertinoColors.baseBackground(context);
      final tint = artwork!.color!;
      return DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            stops: const [0, .48, 1],
            colors: [tint, Color.lerp(tint, base, .55)!, base],
          ),
        ),
      );
    }
    return ColoredBox(
      color: style == CupertinoBackgroundStyle.defaultColor
          ? CoveCupertinoColors.baseBackground(context)
          : background,
    );
  }
}

/// 文本角色固定字号、字重和字距，颜色仍由当前主题解析。
abstract final class CoveCupertinoTypography {
  static double navigationBarHeight(BuildContext context) => math.max(
    CoveCupertinoTokens.navigationBarHeight,
    MediaQuery.textScalerOf(context).scale(CoveTextStyle.headline.size) *
            CoveTextStyle.headline.leading /
            CoveTextStyle.headline.size +
        4,
  );

  static TextStyle rootTitle(BuildContext context) => (CoveCupertinoLayout.usesAndroidStyle(context)
          ? CoveTextStyle.largeTitle
          : CoveTextStyle.title1)
      .of(context, emphasized: true)
      .copyWith(color: CoveCupertinoColors.primaryText(context));

  static TextStyle navigationTitle(BuildContext context) => CoveTextStyle
      .headline
      .of(context, emphasized: true)
      .copyWith(color: CoveCupertinoColors.primaryText(context));

  static TextStyle sectionTitle(BuildContext context) => CoveTextStyle.headline
      .of(context, emphasized: true)
      .copyWith(color: CoveCupertinoColors.primaryText(context));

  static TextStyle settingsTitle(BuildContext context) => CoveTextStyle.callout
      .of(context)
      .copyWith(color: Theme.of(context).colorScheme.onSurface);

  static TextStyle settingsValue(BuildContext context) => CoveTextStyle.callout
      .of(context)
      .copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant);

  static TextStyle settingsDescription(BuildContext context) =>
      CoveTextStyle.footnote
      .of(context)
      .copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant);

  static TextStyle body(BuildContext context) =>
      (AppleMediaTypographyScope.contains(context)
              ? CoveTextStyle.caption1
              : CoveTextStyle.subheadline)
          .of(context, emphasized: AppleMediaTypographyScope.contains(context))
          .copyWith(color: CoveCupertinoColors.primaryText(context));

  static TextStyle metadata(BuildContext context) =>
      (AppleMediaTypographyScope.contains(context)
              ? CoveTextStyle.caption2
              : CoveTextStyle.caption1)
          .of(context)
          .copyWith(color: CoveCupertinoColors.secondaryText(context));

  static TextStyle status(BuildContext context) => CoveTextStyle.footnote
      .of(context)
      .copyWith(color: CoveCupertinoColors.secondaryText(context));
}

/// 旧页面与新 Apple 展示层共享同一套浮层材质和降级策略。
class CoveCupertinoMaterialSurface extends StatelessWidget {
  const CoveCupertinoMaterialSurface({
    super.key,
    required this.child,
    required this.borderRadius,
    required this.fallbackColor,
    required this.borderColor,
    this.liquid = true,
    this.frostedFallback = false,
    this.elevated = false,
    this.allowLargeCorners = false,
    this.blur = CoveCupertinoTokens.overlayBlur,
    this.brightness,
  });

  final Widget child;
  final BorderRadius borderRadius;
  final Color fallbackColor;
  final Color borderColor;
  final bool liquid;
  final bool frostedFallback;
  final bool elevated;
  final bool allowLargeCorners;
  final double blur;
  final Brightness? brightness;

  @override
  Widget build(BuildContext context) => AppleMaterialSurface(
    role: 'cupertino-floating',
    borderRadius: borderRadius,
    fillColor: fallbackColor,
    borderColor: borderColor,
    allowLiquid: liquid,
    forceSolid: !liquid && !frostedFallback,
    elevated: elevated,
    allowLargeCorners: allowLargeCorners,
    blur: blur,
    brightness: brightness,
    child: child,
  );
}

/// 普通内容保持平面；该表面只用于悬浮导航与悬浮操作。
class CoveCupertinoFloatingSurface extends StatelessWidget {
  const CoveCupertinoFloatingSurface({
    super.key,
    required this.child,
    this.shape = BoxShape.rectangle,
    this.style = CoveCupertinoFloatingSurfaceStyle.neutral,
    this.allowLargeCorners = false,
    this.borderRadius = const BorderRadius.all(
      Radius.circular(CoveCupertinoTokens.floatingControlRadius),
    ),
  });

  final Widget child;
  final BoxShape shape;
  final CoveCupertinoFloatingSurfaceStyle style;
  final bool allowLargeCorners;
  final BorderRadius borderRadius;

  @override
  Widget build(BuildContext context) {
    final onMedia = style == CoveCupertinoFloatingSurfaceStyle.onMedia;
    final radius = shape == BoxShape.circle
        ? BorderRadius.circular(CoveCupertinoTokens.controlSize / 2)
        : borderRadius;
    return CoveCupertinoMaterialSurface(
      borderRadius: radius,
      fallbackColor: onMedia
          ? CoveCupertinoColors.mediaFloatingSurface
          : CoveCupertinoColors.floatingSurface.resolveFrom(context),
      borderColor: onMedia
          ? CoveCupertinoColors.mediaFloatingBorder
          : CoveCupertinoColors.floatingBorder.resolveFrom(context),
      liquid: true,
      frostedFallback: true,
      elevated: true,
      brightness: onMedia ? Brightness.dark : null,
      allowLargeCorners: allowLargeCorners,
      child: ClipRSuperellipse(borderRadius: radius, child: child),
    );
  }
}

class CoveCupertinoAnchoredMenuItem<T> {
  const CoveCupertinoAnchoredMenuItem({
    this.key,
    required this.value,
    required this.label,
    this.icon,
    this.leading,
    this.selected,
    this.enabled = true,
    this.destructive = false,
    this.separatorBefore = false,
    this.children,
    this.submenuTitle,
    this.useCircleCheckmark = false,
  });

  final Key? key;
  final T value;
  final String label;
  final IconData? icon;
  final Widget? leading;
  final bool? selected;
  final bool enabled;
  final bool destructive;
  final bool separatorBefore;
  final List<CoveCupertinoAnchoredMenuItem<T>>? children;
  final String? submenuTitle;
  final bool useCircleCheckmark;

  bool get hasSubmenu => children != null && children!.isNotEmpty;
}

class CoveCupertinoMenuAnchor extends StatefulWidget {
  const CoveCupertinoMenuAnchor({
    super.key,
    required this.builder,
    this.enabled = true,
    this.onPointerOpen,
  });

  final WidgetBuilder builder;
  final bool enabled;
  final ValueChanged<BuildContext>? onPointerOpen;

  @override
  State<CoveCupertinoMenuAnchor> createState() =>
      _CoveCupertinoMenuAnchorState();
}

class _CoveCupertinoMenuAnchorState extends State<CoveCupertinoMenuAnchor> {
  final _boundaryKey = GlobalKey();
  bool _hidden = false;
  bool _busy = false;
  PointerDownEvent? _pointerDown;
  _CoveMenuPress? _press;

  void _startPress(BuildContext anchorContext) {
    final down = _pointerDown;
    if (down == null || _busy) return;
    final press = _CoveMenuPress(
      pointer: down.pointer,
      origin: down.position,
      slop: computeHitSlop(down.kind, MediaQuery.maybeGestureSettingsOf(context)),
    );
    _press = press;
    widget.onPointerOpen?.call(anchorContext);
  }

  void _finishPress(_CoveMenuPress? press) {
    if (press == null) return;
    if (identical(_press, press)) _press = null;
    press.dispose();
  }

  Future<ui.Image?> capture() async {
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted) return null;
    final boundary = _boundaryKey.currentContext?.findRenderObject();
    if (boundary is! RenderRepaintBoundary || !boundary.hasSize) return null;
    final image = await boundary.toImage(
      pixelRatio: MediaQuery.devicePixelRatioOf(context),
    );
    if (!mounted) {
      image.dispose();
      return null;
    }
    setState(() => _hidden = true);
    return image;
  }

  void reveal() {
    _busy = false;
    if (mounted && _hidden) setState(() => _hidden = false);
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    key: _boundaryKey,
    child: Opacity(
      opacity: _hidden ? 0 : 1,
      child: Builder(
        builder: (anchorContext) {
          final child = widget.builder(anchorContext);
          if (!widget.enabled || widget.onPointerOpen == null) return child;
          final delay = Scrollable.maybeOf(anchorContext) == null
              ? Duration.zero
              : kPressTimeout;
          return Listener(
            onPointerDown: (event) => _pointerDown = event,
            onPointerUp: (event) {
              if (_pointerDown?.pointer == event.pointer) _pointerDown = null;
            },
            onPointerCancel: (event) {
              if (_pointerDown?.pointer == event.pointer) _pointerDown = null;
              if (_press?.pointer == event.pointer) _press?.cancel();
            },
            child: RawGestureDetector(
              excludeFromSemantics: true,
              gestures: {
                LongPressGestureRecognizer:
                    GestureRecognizerFactoryWithHandlers<LongPressGestureRecognizer>(
                      () => LongPressGestureRecognizer(duration: delay),
                      (recognizer) {
                        recognizer.onLongPressStart = (_) =>
                            _startPress(anchorContext);
                        recognizer.onLongPressMoveUpdate = (details) =>
                            _press?.move(details.globalPosition);
                        recognizer.onLongPressEnd = (details) =>
                            _press?.release(details.globalPosition);
                      },
                    ),
              },
              child: child,
            ),
          );
        },
      ),
    ),
  );
}

class _CoveMenuPress extends ChangeNotifier {
  _CoveMenuPress({
    required this.pointer,
    required this.origin,
    required this.slop,
  });

  final int pointer;
  final Offset origin;
  final double slop;
  Offset? position;
  bool moved = false;
  bool finished = false;
  bool cancelled = false;

  void move(Offset value) {
    if (finished) return;
    moved = moved || (value - origin).distance > slop;
    if (!moved) return;
    position = value;
    notifyListeners();
  }

  void release(Offset value) {
    if (finished) return;
    moved = moved || (value - origin).distance > slop;
    position = value;
    finished = true;
    notifyListeners();
  }

  void cancel() {
    if (finished) return;
    cancelled = true;
    finished = true;
    notifyListeners();
  }
}

class _CoveCupertinoMenuRoute<T> extends RawDialogRoute<T> {
  _CoveCupertinoMenuRoute({
    required super.pageBuilder,
    required super.barrierLabel,
    required super.barrierColor,
    required super.transitionDuration,
    required this.dismissDuration,
  }) : super(
         barrierDismissible: true,
         transitionBuilder: _identityMenuTransition,
       );

  final Duration dismissDuration;

  @override
  Duration get reverseTransitionDuration => dismissDuration;

  @override
  bool didPop(T? result) {
    final animationController = controller;
    if (animationController != null && animationController.value > 0) {
      animationController.reverseDuration =
          dismissDuration * (1 / animationController.value);
    }
    return super.didPop(result);
  }
}

Widget _identityMenuTransition(
  BuildContext context,
  Animation<double> animation,
  Animation<double> secondaryAnimation,
  Widget child,
) => child;

Future<T?> showCoveCupertinoMenuRoute<T>({
  required BuildContext context,
  BuildContext? anchorContext,
  required String barrierLabel,
  required Color barrierColor,
  bool hideAnchor = true,
  required Widget Function(BuildContext, Animation<double>, ui.Image?)
  pageBuilder,
}) async {
  final reduced =
      CoveMotionScope.preferenceOf(context) == AppMotionPreference.reduced;
  final animate = CoveMotion.shouldAnimate(context);
  final navigator = Navigator.of(context, rootNavigator: true);
  final candidate = anchorContext
      ?.findAncestorStateOfType<_CoveCupertinoMenuAnchorState>();
  final anchor = candidate?.widget.enabled == true ? candidate : null;
  final press = anchor?._press;
  if (anchor?._busy == true) return null;
  if (anchor != null) anchor._busy = true;
  ui.Image? image;
  try {
    if (hideAnchor && !reduced && animate) image = await anchor?.capture();
    if (!context.mounted || !navigator.mounted) return null;
    final route = _CoveCupertinoMenuRoute<T>(
      barrierLabel: barrierLabel,
      barrierColor: barrierColor,
      transitionDuration: CoveMotion.duration(
        context,
        standard: !hideAnchor && CoveCupertinoLayout.usesAndroidStyle(context)
            ? const Duration(milliseconds: 220)
            : CoveCupertinoTokens.anchoredMenuDuration,
        reduced: const Duration(milliseconds: 80),
      ),
      dismissDuration: CoveMotion.duration(
        context,
        standard: Duration(milliseconds: image == null ? 200 : 500),
        reduced: const Duration(milliseconds: 80),
      ),
      pageBuilder: (context, animation, _) =>
          pageBuilder(context, animation, image),
    );
    // Navigator 会取消页面上的活动指针，先解除它对本次菜单手势的跟踪。
    if (press != null && !press.finished) {
      final listener = navigator.context.findRenderObject();
      if (listener is RenderPointerListener) {
        listener.onPointerCancel?.call(PointerCancelEvent(pointer: press.pointer));
      }
    }
    final resultFuture = navigator.push<T>(route);
    route.animation?.addStatusListener((status) {
      if (status == AnimationStatus.dismissed) anchor?.reveal();
    });
    final result = await resultFuture;
    await route.completed;
    return result;
  } finally {
    anchor?.reveal();
    image?.dispose();
    anchor?._finishPress(press);
  }
}

class CoveCupertinoMenuTransition extends StatefulWidget {
  const CoveCupertinoMenuTransition({
    super.key,
    required this.animation,
    required this.origin,
    required this.reducedMotion,
    required this.anchorSize,
    this.sourceImage,
    required this.child,
  });

  final Animation<double> animation;
  final Offset origin;
  final bool reducedMotion;
  final Size anchorSize;
  final ui.Image? sourceImage;
  final Widget child;

  @override
  State<CoveCupertinoMenuTransition> createState() =>
      _CoveCupertinoMenuTransitionState();
}

class _CoveCupertinoMenuTransitionState
    extends State<CoveCupertinoMenuTransition> {
  double _closingFrom = 1;

  @override
  void initState() {
    super.initState();
    widget.animation.addStatusListener(_onStatus);
  }

  @override
  void didUpdateWidget(CoveCupertinoMenuTransition oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.animation != widget.animation) {
      oldWidget.animation.removeStatusListener(_onStatus);
      widget.animation.addStatusListener(_onStatus);
    }
  }

  void _onStatus(AnimationStatus status) {
    if (status == AnimationStatus.reverse) {
      setState(() => _closingFrom = widget.animation.value);
    }
  }

  @override
  void dispose() {
    widget.animation.removeStatusListener(_onStatus);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.reducedMotion || !CoveMotion.shouldAnimate(context)) {
      return FadeTransition(opacity: widget.animation, child: widget.child);
    }
    return _CoveCupertinoMenuMotion(
      animation: widget.animation,
      origin: widget.origin,
      anchorSize: widget.anchorSize,
      sourceImage: widget.sourceImage,
      closingFrom: _closingFrom,
      child: widget.child,
    );
  }
}

class _CoveCupertinoMenuMotion extends InheritedWidget {
  const _CoveCupertinoMenuMotion({
    required this.animation,
    required this.origin,
    required this.anchorSize,
    required this.sourceImage,
    required this.closingFrom,
    required super.child,
  });

  final Animation<double> animation;
  final Offset origin;
  final Size anchorSize;
  final ui.Image? sourceImage;
  final double closingFrom;

  static _CoveCupertinoMenuMotion? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_CoveCupertinoMenuMotion>();

  @override
  bool updateShouldNotify(_CoveCupertinoMenuMotion oldWidget) =>
      animation != oldWidget.animation ||
      origin != oldWidget.origin ||
      anchorSize != oldWidget.anchorSize ||
      sourceImage != oldWidget.sourceImage ||
      closingFrom != oldWidget.closingFrom;
}

class CoveCupertinoMenuSurface extends StatefulWidget {
  const CoveCupertinoMenuSurface({
    super.key,
    required this.radius,
    required this.builder,
    required this.child,
  });

  final double radius;
  final Widget Function(BuildContext, BorderRadius, AppleMaterialDroplet?, Widget)
  builder;
  final Widget child;

  @override
  State<CoveCupertinoMenuSurface> createState() =>
      _CoveCupertinoMenuSurfaceState();
}

class _CoveCupertinoMenuSurfaceState extends State<CoveCupertinoMenuSurface> {
  final _contentKey = GlobalKey();
  final _open = SpringSimulation(
    SpringDescription.withDampingRatio(mass: 1, stiffness: 400, ratio: .754),
    0,
    1,
    0,
  );
  final _corners = SpringSimulation(
    SpringDescription.withDampingRatio(mass: 1, stiffness: 324, ratio: .75),
    1,
    0,
    0,
  );
  final _return = SpringSimulation(
    SpringDescription.withDampingRatio(mass: 1, stiffness: 165, ratio: .8),
    0,
    1,
    0,
  );
  Size? _contentSize;
  bool _measureScheduled = false;

  void _scheduleMeasure() {
    if (_measureScheduled) return;
    _measureScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _measureScheduled = false;
      if (!mounted) return;
      final box = _contentKey.currentContext?.findRenderObject();
      if (box is RenderBox && box.hasSize && box.size != _contentSize) {
        setState(() => _contentSize = box.size);
      }
    });
  }

  double _pulse(double time, double peak, double sharpness) {
    if (time <= 0) return 0;
    final phase = time / peak;
    return math.exp(sharpness * (1 + math.log(phase) - phase));
  }

  _CoveMenuFrame _settled(Size size) => _CoveMenuFrame(
    body: Offset.zero & size,
    radius: widget.radius,
    drop: null,
    blend: 0,
    contentScale: 1,
    contentOpacity: 1,
    contentBlur: 0,
    sourceOpacity: 0,
    sourceBlur: 0,
    opacity: 1,
  );

  _CoveMenuFrame _opening(
    _CoveCupertinoMenuMotion motion,
    Size size,
    double time,
  ) {
    final card = Offset.zero & size;
    final anchor = Rect.fromCenter(
      center: motion.origin,
      width: motion.anchorSize.width,
      height: motion.anchorSize.height,
    );
    final progress = _open.x(time);
    final settled = progress.clamp(0.0, 1.0);
    final width = ui.lerpDouble(anchor.shortestSide * .41, size.width, progress)!;
    final aspect = ui.lerpDouble(1, size.height / size.width, progress)!;
    final distance = card.center.dy - anchor.center.dy;
    final dip = motion.sourceImage == null
        ? 0.0
        : distance.sign *
              (math.min(distance.abs() / 30, 1) * 23 + .124 * distance.abs()) *
              _pulse(time, .098, 3.3);
    final body = Rect.fromCenter(
      center: Offset.lerp(anchor.center, card.center, progress)! + Offset(0, dip),
      width: math.max(0, width),
      height: math.max(0, width * aspect),
    );
    final rounding =
        (widget.radius + size.width * .48 * _corners.x(math.max(0, time - .07))) *
        body.width /
        size.width;
    final inner = card.deflate(anchor.longestSide * .125 + 36);
    final target = Offset.lerp(anchor.center, card.center, .25)!;
    final inside = inner.isEmpty
        ? card.center
        : Offset(
            target.dx.clamp(inner.left, inner.right),
            target.dy.clamp(inner.top, inner.bottom),
          );
    final dropSize = Size.lerp(anchor.size, anchor.size * .25, progress)!;
    final drop = motion.sourceImage == null
        ? null
        : Rect.fromCenter(
            center: Offset.lerp(anchor.center, inside, progress)!,
            width: math.max(0, dropSize.width),
            height: math.max(0, dropSize.height),
          );
    final under = (settled / .25).clamp(0.0, 1.0);
    final bump = 1.9 * _pulse(time, .069, 2.1);
    return _CoveMenuFrame(
      body: body,
      radius: math.max(0, math.min(body.height / 2, rounding)),
      drop: drop,
      blend: 28,
      contentScale: size.width == 0 ? 1 : body.width / size.width,
      contentOpacity: settled,
      contentBlur: math.sqrt(math.pow(4 * (1 - settled), 2) + bump * bump),
      sourceOpacity: 1 - under,
      sourceBlur: 4 * under,
      opacity: 1,
    );
  }

  _CoveMenuFrame _frame(_CoveCupertinoMenuMotion motion, Size size) {
    final animation = motion.animation;
    if (animation.status != AnimationStatus.reverse) {
      return animation.value >= 1
          ? _settled(size)
          : _opening(motion, size, animation.value * .45);
    }
    final start = motion.closingFrom >= 1
        ? _settled(size)
        : _opening(motion, size, motion.closingFrom * .45);
    final elapsed = motion.closingFrom <= 0
        ? 1.0
        : (1 - animation.value / motion.closingFrom).clamp(0.0, 1.0);
    final anchor = Rect.fromCenter(
      center: motion.origin,
      width: motion.anchorSize.width,
      height: motion.anchorSize.height,
    );
    if (motion.sourceImage == null) {
      final fade = Curves.easeOut.transform(elapsed);
      final scale = ui.lerpDouble(1, .8, fade)!;
      final body = Rect.fromCenter(
        center: motion.origin + (start.body.center - motion.origin) * scale,
        width: start.body.width * scale,
        height: start.body.height * scale,
      );
      return start.copyWith(
        body: body,
        radius: start.radius * scale,
        contentScale: start.contentScale * scale,
        opacity: 1 - fade,
      );
    }
    final time = elapsed * .5;
    final settle = 1 - Curves.easeIn.transform(((time - .4) / .1).clamp(0.0, 1.0));
    final progress = 1 + (_return.x(time) - 1) * settle;
    final distance = start.body.center.dy - anchor.center.dy;
    final dip = math.min(.21 * distance.abs(), 22) * _pulse(time, .072, 2.4);
    final lift = math.min(.25 * distance.abs(), 19) * _pulse(time, .176, 4.9);
    final width = ui.lerpDouble(
      start.body.width,
      anchor.shortestSide * .41 * start.body.width /
          math.max(start.body.width, start.body.height),
      progress,
    )!;
    final aspect = ui.lerpDouble(
      start.body.height / math.max(start.body.width, .001),
      1,
      progress,
    )!;
    final body = Rect.fromCenter(
      center: Offset.lerp(start.body.center, anchor.center, progress)! +
          Offset(0, distance.sign * dip * settle),
      width: math.max(0, width),
      height: math.max(0, width * aspect),
    );
    final initialDrop = start.drop ?? Rect.fromCenter(
      center: Offset.lerp(anchor.center, start.body.center, .25)!,
      width: anchor.width * .25,
      height: anchor.height * .25,
    );
    final drop = Rect.lerp(initialDrop, anchor, progress)!.shift(
      Offset(0, -distance.sign * lift * settle),
    );
    final absorbed = const Interval(.6, .9, curve: Curves.easeInOut).transform(elapsed);
    final reveal = start.contentOpacity *
        (1 - Curves.easeOut.transform((time / .1).clamp(0.0, 1.0)));
    return _CoveMenuFrame(
      body: body,
      radius: ui.lerpDouble(start.radius, start.body.width / 2, progress)! *
          body.width /
          math.max(start.body.width, .001),
      drop: drop,
      blend: 28 * math.min(1, time / .05) * (1 - absorbed),
      contentScale: math.min(body.width / size.width, body.height / size.height),
      contentOpacity: reveal,
      contentBlur: 8 * (1 - reveal),
      sourceOpacity: ui.lerpDouble(
        .2,
        1,
        Curves.ease.transform((time / .47).clamp(0.0, 1.0)),
      )!,
      sourceBlur: 0,
      opacity: 1,
    );
  }

  @override
  Widget build(BuildContext context) {
    final motion = _CoveCupertinoMenuMotion.maybeOf(context);
    if (motion == null) {
      return widget.builder(
        context,
        BorderRadius.circular(widget.radius),
        null,
        widget.child,
      );
    }
    _scheduleMeasure();
    return AnimatedBuilder(
      animation: motion.animation,
      child: NotificationListener<SizeChangedLayoutNotification>(
        onNotification: (_) {
          _scheduleMeasure();
          return false;
        },
        child: SizeChangedLayoutNotifier(
          child: KeyedSubtree(key: _contentKey, child: widget.child),
        ),
      ),
      builder: (context, child) {
        final size = _contentSize;
        final frame = size == null || size.isEmpty ? null : _frame(motion, size);
        final body = frame?.body;
        final drop = frame?.drop;
        final imageRect = drop ?? (frame == null && motion.sourceImage != null
            ? Rect.fromCenter(
                center: motion.origin,
                width: motion.anchorSize.width,
                height: motion.anchorSize.height,
              )
            : null);
        final transform = frame == null || size == null
            ? Matrix4.identity()
            : (Matrix4.translationValues(body!.center.dx, body.center.dy, 0)
                ..scaleByDouble(frame.contentScale, frame.contentScale, 1, 1)
                ..translateByDouble(-size.width / 2, -size.height / 2, 0, 1));
        return Stack(
          clipBehavior: Clip.none,
          children: [
            if (frame != null && body != null && !body.isEmpty)
              Positioned.fromRect(
                rect: body,
                child: IgnorePointer(
                  child: Opacity(
                    opacity: frame.opacity,
                    child: widget.builder(
                      context,
                      BorderRadius.circular(math.max(0, frame.radius)),
                      drop == null
                          ? null
                          : AppleMaterialDroplet(
                              rect: drop.shift(-body.topLeft),
                              blend: frame.blend,
                            ),
                      const SizedBox.expand(),
                    ),
                  ),
                ),
              ),
            ClipPath(
              clipper: frame == null ? null : _CoveMenuContentClipper(body!, frame.radius),
              child: Transform(
                transform: transform,
                child: Opacity(
                  opacity: frame == null ? 0 : frame.contentOpacity * frame.opacity,
                  child: ImageFiltered(
                    enabled: frame != null && frame.contentBlur >= .1,
                    imageFilter: ui.ImageFilter.blur(
                      sigmaX: frame?.contentBlur ?? 0,
                      sigmaY: frame?.contentBlur ?? 0,
                    ),
                    child: child,
                  ),
                ),
              ),
            ),
            if (imageRect != null && motion.sourceImage != null &&
                (frame?.sourceOpacity ?? 1) > 0)
              Positioned.fromRect(
                rect: imageRect,
                child: IgnorePointer(
                  child: Opacity(
                    opacity: frame?.sourceOpacity ?? 1,
                    child: ImageFiltered(
                      imageFilter: ui.ImageFilter.blur(
                        sigmaX: frame?.sourceBlur ?? 0,
                        sigmaY: frame?.sourceBlur ?? 0,
                      ),
                      child: RawImage(
                        image: motion.sourceImage,
                        fit: BoxFit.fill,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _CoveMenuFrame {
  const _CoveMenuFrame({
    required this.body,
    required this.radius,
    required this.drop,
    required this.blend,
    required this.contentScale,
    required this.contentOpacity,
    required this.contentBlur,
    required this.sourceOpacity,
    required this.sourceBlur,
    required this.opacity,
  });

  final Rect body;
  final double radius;
  final Rect? drop;
  final double blend;
  final double contentScale;
  final double contentOpacity;
  final double contentBlur;
  final double sourceOpacity;
  final double sourceBlur;
  final double opacity;

  _CoveMenuFrame copyWith({
    Rect? body,
    double? radius,
    double? contentScale,
    double? opacity,
  }) => _CoveMenuFrame(
    body: body ?? this.body,
    radius: radius ?? this.radius,
    drop: drop,
    blend: blend,
    contentScale: contentScale ?? this.contentScale,
    contentOpacity: contentOpacity,
    contentBlur: contentBlur,
    sourceOpacity: sourceOpacity,
    sourceBlur: sourceBlur,
    opacity: opacity ?? this.opacity,
  );
}

class _CoveMenuContentClipper extends CustomClipper<Path> {
  const _CoveMenuContentClipper(this.body, this.radius);

  final Rect body;
  final double radius;

  @override
  Path getClip(Size size) => Path()
    ..addRSuperellipse(
      RSuperellipse.fromRectAndRadius(body, Radius.circular(math.max(0, radius))),
    );

  @override
  bool shouldReclip(_CoveMenuContentClipper oldClipper) =>
      body != oldClipper.body || radius != oldClipper.radius;
}

Future<T?> showCoveCupertinoAnchoredMenu<T>(
  BuildContext context, {
  BuildContext? anchorContext,
  Rect? anchorRect,
  required String barrierLabel,
  required List<CoveCupertinoAnchoredMenuItem<T>> items,
  bool onMedia = false,
}) async {
  assert((anchorContext == null) != (anchorRect == null));
  Rect anchor;
  if (anchorRect != null) {
    anchor = anchorRect;
  } else {
    final renderObject = anchorContext!.findRenderObject();
    if (renderObject is! RenderBox || !renderObject.hasSize) return null;
    anchor = renderObject.localToGlobal(Offset.zero) & renderObject.size;
  }
  final reducedMotion =
      CoveMotionScope.preferenceOf(context) == AppMotionPreference.reduced;
  final press = anchorContext
      ?.findAncestorStateOfType<_CoveCupertinoMenuAnchorState>()
      ?._press;
  return showCoveCupertinoMenuRoute<T>(
    context: context,
    anchorContext: anchorContext,
    barrierLabel: barrierLabel,
    barrierColor: const Color(0x10000000),
    hideAnchor: false,
    pageBuilder: (overlayContext, animation, sourceImage) {
      final size = MediaQuery.sizeOf(overlayContext);
      final androidStyle = CoveCupertinoLayout.usesAndroidStyle(overlayContext);
      final textScaler = MediaQuery.textScalerOf(overlayContext);
      final insets = MediaQuery.paddingOf(overlayContext) +
          MediaQuery.viewInsetsOf(overlayContext);
      final safeWidth = math.max(0.0, size.width - insets.horizontal);
      final safeHeight = math.max(0.0, size.height - insets.vertical);
      final horizontalMargin = math.min(16.0, safeWidth / 2);
      final verticalMargin = math.min(16.0, safeHeight / 2);
      var preferredWidth = CoveCupertinoTokens.anchoredMenuWidth;
      void collectPreferredWidth(
        List<CoveCupertinoAnchoredMenuItem<T>> entries, {
        String? headerTitle,
      }) {
        if (!androidStyle) return;
        var labelStyle = DefaultTextStyle.of(overlayContext).style.merge(
          CoveTextStyle.subheadline.of(overlayContext),
        );
        if (MediaQuery.boldTextOf(overlayContext)) {
          labelStyle = labelStyle.copyWith(fontWeight: FontWeight.bold);
        }
        if (headerTitle != null) {
          final headerWidth = TextPainter.computeWidth(
            text: TextSpan(
              text: headerTitle,
              style: labelStyle.copyWith(fontWeight: FontWeight.w600),
            ),
            textDirection: Directionality.of(overlayContext),
            textScaler: textScaler,
            locale: Localizations.maybeLocaleOf(overlayContext),
          );
          preferredWidth = math.max(preferredWidth, 56 + headerWidth);
        }
        for (final item in entries) {
          final labelWidth = TextPainter.computeWidth(
            text: TextSpan(text: item.label, style: labelStyle),
            textDirection: Directionality.of(overlayContext),
            textScaler: textScaler,
            locale: Localizations.maybeLocaleOf(overlayContext),
          );
          final trailingWidth =
              (item.selected == true || item.hasSubmenu) ? 24 : 0;
          final rowWidth =
              40 +
              labelWidth +
              (item.leading != null ? 36 : (item.icon == null ? 0 : 32)) +
              trailingWidth;
          preferredWidth = math.max(preferredWidth, rowWidth);
          if (item.hasSubmenu) {
            collectPreferredWidth(
              item.children!,
              headerTitle: item.submenuTitle ?? item.label,
            );
          }
        }
      }

      if (androidStyle) {
        preferredWidth = items.any((item) => item.leading != null) ? 220 : 192;
        collectPreferredWidth(items);
        preferredWidth = math.min(preferredWidth, 260);
      }
      final width = preferredWidth
          .clamp(0.0, safeWidth - horizontalMargin * 2)
          .toDouble();
      final verticalInset = androidStyle
          ? 6.0
          : CoveCupertinoTokens.anchoredMenuVerticalInset;
      final rowHeight = androidStyle
          ? 20 + math.max(
              24,
              textScaler.scale(CoveTextStyle.subheadline.size) *
                  CoveTextStyle.subheadline.leading /
                  CoveTextStyle.subheadline.size,
            )
          : math.max(
              CoveCupertinoTokens.anchoredMenuRowHeight,
              textScaler.scale(15) * 1.5,
            );
      double computeMenuHeight(
        List<CoveCupertinoAnchoredMenuItem<T>> entries, {
        required bool hasBackHeader,
      }) {
        final headerHeight = hasBackHeader
            ? rowHeight + (androidStyle ? 9.0 : .5)
            : 0.0;
        return verticalInset * 2 +
            headerHeight +
            rowHeight * entries.length +
            (androidStyle ? 17 : .5) *
                entries.where((item) => item.separatorBefore).length;
      }

      double maxNestedHeight(List<CoveCupertinoAnchoredMenuItem<T>> entries) {
        var result = 0.0;
        for (final item in entries) {
          if (item.hasSubmenu) {
            result = math.max(
              result,
              computeMenuHeight(item.children!, hasBackHeader: true),
            );
            result = math.max(result, maxNestedHeight(item.children!));
          }
        }
        return result;
      }

      final rootContentHeight = computeMenuHeight(items, hasBackHeader: false);
      final maxMenuContentHeight = math.max(
        rootContentHeight,
        maxNestedHeight(items),
      );
      final capHeight = math.min(
        safeHeight - verticalMargin * 2,
        androidStyle
            ? verticalInset * 2 + rowHeight * 8 + 17
            : maxMenuContentHeight,
      );
      final height = math.min(rootContentHeight, capHeight);
      final maxHeight = math.min(maxMenuContentHeight, capHeight);
      final minLeft = insets.left + horizontalMargin;
      final maxLeft = math.max(
        minLeft,
        size.width - insets.right - horizontalMargin - width,
      );
      final minTop = insets.top + verticalMargin;
      final maxTop = math.max(
        minTop,
        size.height - insets.bottom - verticalMargin - maxHeight,
      );
      // 左侧触发器向左对齐展开；右侧工具栏触发器（如 [+ | ↻ | ...] 中的 +）
      // 贴紧右侧安全区边缘展开，避免跨屏挡住左侧页面标题。
      final preferredLeft = anchor.center.dx < size.width * .5
          ? anchor.left
          : math.max(anchor.right - width, math.min(anchor.left, maxLeft));
      final left = preferredLeft.clamp(minLeft, maxLeft).toDouble();
      final spaceBelow = size.height - insets.bottom - verticalMargin - anchor.bottom - 6;
      final spaceAbove = anchor.top - minTop - 6;
      final placementHeight = androidStyle ? maxHeight : height;
      final opensBelow = spaceBelow >= placementHeight ||
          (androidStyle && spaceBelow > spaceAbove && spaceAbove < placementHeight);
      final preferredTop =
          opensBelow ? anchor.bottom + 6 : anchor.top - 6 - placementHeight;
      final top = preferredTop.clamp(minTop, maxTop).toDouble();
      final content = _CoveCupertinoAnchoredMenuContent<T>(
        items: items,
        androidStyle: androidStyle,
        height: maxHeight,
        verticalInset: math.min(verticalInset, height / 2),
        press: press,
      );
      return Stack(
        children: [
          Positioned(
            left: left,
            top: top,
            width: width,
            child: CoveCupertinoMenuTransition(
              animation: animation,
              origin: anchor.center - Offset(left, top),
              anchorSize: anchor.size,
              reducedMotion: reducedMotion,
              sourceImage: sourceImage,
              child: CoveCupertinoMenuSurface(
                radius: androidStyle
                    ? 20
                    : CoveCupertinoTokens.anchoredMenuRadius,
                builder: (context, radius, droplet, child) =>
                    AppleMaterialSurface(
                      role: 'cupertino-floating',
                      borderRadius: radius,
                      fillColor: onMedia
                          ? CoveCupertinoColors.mediaFloatingSurface
                          : CoveCupertinoColors.floatingSurface.resolveFrom(
                              context,
                            ),
                      borderColor: onMedia
                          ? CoveCupertinoColors.mediaFloatingBorder
                          : CoveCupertinoColors.floatingBorder.resolveFrom(
                              context,
                            ),
                      brightness: onMedia ? Brightness.dark : null,
                      elevated: true,
                      allowLargeCorners: true,
                      blur: CoveCupertinoTokens.overlayBlur,
                      droplet: droplet,
                      child: onMedia
                          ? ColoredBox(
                              color: const Color(0x6616181D),
                              child: child,
                            )
                          : androidStyle
                          ? ColoredBox(
                              color: CupertinoColors
                                  .secondarySystemGroupedBackground
                                  .resolveFrom(context)
                                  .withValues(alpha: .32),
                              child: child,
                            )
                          : child,
                    ),
                child: onMedia
                    ? Theme(
                        data: Theme.of(context).copyWith(
                          colorScheme: const ColorScheme.dark(
                            primary: Color(0xFF64B5FF),
                            onSurface: CoveCupertinoColors.mediaFloatingInk,
                          ),
                        ),
                        child: content,
                      )
                    : content,
              ),
            ),
          ),
        ],
      );
    },
  );
}

class _CoveCupertinoAnchoredMenuContent<T> extends StatefulWidget {
  const _CoveCupertinoAnchoredMenuContent({
    required this.items,
    required this.androidStyle,
    required this.height,
    required this.verticalInset,
    this.press,
  });

  final List<CoveCupertinoAnchoredMenuItem<T>> items;
  final bool androidStyle;
  final double height;
  final double verticalInset;
  final _CoveMenuPress? press;

  @override
  State<_CoveCupertinoAnchoredMenuContent<T>> createState() =>
      _CoveCupertinoAnchoredMenuContentState<T>();
}

class _CoveCupertinoAnchoredMenuContentState<T>
    extends State<_CoveCupertinoAnchoredMenuContent<T>> {
  final _viewportKey = GlobalKey();
  final _backRowKey = GlobalKey();
  final List<CoveCupertinoAnchoredMenuItem<T>> _submenuStack = [];
  late List<GlobalKey> _rowKeys =
      List.generate(widget.items.length, (_) => GlobalKey());
  final _scrollController = ScrollController();
  int? _pressedIndex;
  bool _handledRelease = false;
  bool _selected = false;
  bool _navigatingForward = true;
  int? _rowPointer;
  Offset? _rowOrigin;
  double _rowSlop = 0;
  bool _rowMoved = false;
  bool _rowScrolling = false;

  List<CoveCupertinoAnchoredMenuItem<T>> get _activeItems =>
      _submenuStack.isEmpty ? widget.items : _submenuStack.last.children!;

  @override
  void initState() {
    super.initState();
    widget.press?.addListener(_updatePress);
    if (widget.androidStyle) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final index = _activeItems.indexWhere((item) => item.selected == true);
        final selected = index < 0 || index >= _rowKeys.length
            ? null
            : _rowKeys[index].currentContext;
        if (!mounted || selected == null) return;
        Scrollable.maybeOf(selected)?.position.ensureVisible(
          selected.findRenderObject()!,
          alignment: 3 / 6.5,
        );
      });
    }
    WidgetsBinding.instance.addPostFrameCallback((_) => _updatePress());
  }

  @override
  void dispose() {
    widget.press?.removeListener(_updatePress);
    _scrollController.dispose();
    super.dispose();
  }

  int? _indexAt(Offset position) {
    final viewport = _viewportKey.currentContext?.findRenderObject();
    if (viewport is! RenderBox ||
        !viewport.hasSize ||
        !(Offset.zero & viewport.size).contains(viewport.globalToLocal(position))) {
      return null;
    }
    if (_submenuStack.isNotEmpty) {
      final backBox = _backRowKey.currentContext?.findRenderObject();
      if (backBox is RenderBox &&
          backBox.hasSize &&
          (Offset.zero & backBox.size).contains(backBox.globalToLocal(position))) {
        return -1;
      }
    }
    final activeItems = _activeItems;
    final count = math.min(_rowKeys.length, activeItems.length);
    for (var i = 0; i < count; i++) {
      final box = _rowKeys[i].currentContext?.findRenderObject();
      if (activeItems[i].enabled &&
          box is RenderBox &&
          box.hasSize &&
          (Offset.zero & box.size).contains(box.globalToLocal(position))) {
        return i;
      }
    }
    return null;
  }

  void _setPressedIndex(int? index, {bool feedback = false}) {
    if (index != _pressedIndex) {
      if (index != null && feedback) HapticFeedback.selectionClick();
      setState(() => _pressedIndex = index);
    }
  }

  void _select(int index) {
    if (_selected) return;
    if (index == -1) {
      _popSubmenu();
      return;
    }
    final activeItems = _activeItems;
    if (index < 0 || index >= activeItems.length) return;
    final item = activeItems[index];
    if (item.hasSubmenu) {
      HapticFeedback.selectionClick();
      setState(() {
        _navigatingForward = true;
        _submenuStack.add(item);
        _rowKeys = List.generate(_activeItems.length, (_) => GlobalKey());
        _pressedIndex = null;
      });
      if (_scrollController.hasClients) {
        _scrollController.jumpTo(0);
      }
      return;
    }
    _selected = true;
    Navigator.of(context).pop(item.value);
  }

  void _popSubmenu() {
    if (_submenuStack.isEmpty || _selected) return;
    HapticFeedback.selectionClick();
    setState(() {
      _navigatingForward = false;
      _submenuStack.removeLast();
      _rowKeys = List.generate(_activeItems.length, (_) => GlobalKey());
      _pressedIndex = null;
    });
    if (_scrollController.hasClients) {
      _scrollController.jumpTo(0);
    }
  }

  void _updatePress() {
    final press = widget.press;
    if (!mounted || press == null || _handledRelease) return;
    final position = press.position;
    final index = !press.cancelled && press.moved && position != null
        ? _indexAt(position)
        : null;
    _setPressedIndex(index, feedback: !press.finished);
    if (press.finished) {
      _handledRelease = true;
      if (index != null) _select(index);
    }
  }

  void _rowDown(PointerDownEvent event) {
    if (_rowPointer != null ||
        event.buttons != kPrimaryButton ||
        (widget.press != null && !widget.press!.finished)) {
      return;
    }
    final index = _indexAt(event.position);
    if (index == null) return;
    _rowPointer = event.pointer;
    _rowOrigin = event.position;
    _rowSlop = computeHitSlop(
      event.kind,
      MediaQuery.maybeGestureSettingsOf(context),
    );
    _rowMoved = false;
    _rowScrolling = false;
    _setPressedIndex(index);
  }

  void _rowMove(PointerMoveEvent event) {
    if (event.pointer != _rowPointer) return;
    final delta = event.position - _rowOrigin!;
    _rowMoved = _rowMoved || delta.distance > _rowSlop;
    if (!_rowMoved) return;
    if (_scrollController.hasClients &&
        _scrollController.position.maxScrollExtent > 0 &&
        delta.dy.abs() > _rowSlop) {
      _rowScrolling = true;
    }
    _setPressedIndex(
      _rowScrolling ? null : _indexAt(event.position),
      feedback: !_rowScrolling,
    );
  }

  void _rowUp(PointerUpEvent event) {
    if (event.pointer != _rowPointer) return;
    final index = _rowMoved && !_rowScrolling ? _indexAt(event.position) : null;
    _rowPointer = null;
    _rowOrigin = null;
    _setPressedIndex(null);
    if (index != null) _select(index);
  }

  void _rowCancel(PointerCancelEvent event) {
    if (event.pointer != _rowPointer) return;
    _rowPointer = null;
    _rowOrigin = null;
    _setPressedIndex(null);
  }

  @override
  Widget build(BuildContext context) {
    final activeItems = _activeItems;
    final parentItem = _submenuStack.isEmpty ? null : _submenuStack.last;
    final levelKey = ValueKey(
      'menu-level-${_submenuStack.length}-${parentItem?.label ?? 'root'}',
    );
    return Padding(
      padding: EdgeInsets.symmetric(
        horizontal: CoveCupertinoTokens.anchoredMenuHorizontalInset,
        vertical: widget.verticalInset,
      ),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: math.max(0, widget.height - widget.verticalInset * 2),
        ),
        child: Listener(
          onPointerDown: _rowDown,
          onPointerMove: _rowMove,
          onPointerUp: _rowUp,
          onPointerCancel: _rowCancel,
          child: SingleChildScrollView(
            key: _viewportKey,
            controller: _scrollController,
            physics: const ClampingScrollPhysics(),
            child: AnimatedSize(
              duration: CoveMotion.duration(
                context,
                standard: const Duration(milliseconds: 220),
                reduced: Duration.zero,
              ),
              curve: Curves.easeOutCubic,
              alignment: Alignment.topCenter,
              child: AnimatedSwitcher(
                duration: CoveMotion.duration(
                  context,
                  standard: const Duration(milliseconds: 190),
                  reduced: Duration.zero,
                ),
                switchInCurve: Curves.easeOutCubic,
                switchOutCurve: Curves.easeInCubic,
                layoutBuilder: (currentChild, previousChildren) => Stack(
                  alignment: Alignment.topCenter,
                  children: [
                    ...previousChildren,
                    ?currentChild,
                  ],
                ),
                transitionBuilder: (child, animation) {
                  final isCurrent = child.key == levelKey;
                  final dx = _navigatingForward
                      ? (isCurrent ? 0.14 : -0.14)
                      : (isCurrent ? -0.14 : 0.14);
                  return FadeTransition(
                    opacity: animation,
                    child: SlideTransition(
                      position: Tween<Offset>(
                        begin: Offset(dx, 0),
                        end: Offset.zero,
                      ).animate(animation),
                      child: child,
                    ),
                  );
                },
                child: Column(
                  key: levelKey,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (parentItem != null) ...[
                      KeyedSubtree(
                        key: _backRowKey,
                        child: _CoveCupertinoAnchoredMenuBackRow(
                          title: parentItem.submenuTitle ?? parentItem.label,
                          pressed: _pressedIndex == -1,
                          onBack: _popSubmenu,
                        ),
                      ),
                      Padding(
                        padding: EdgeInsets.symmetric(
                          vertical: widget.androidStyle ? 4 : 0,
                        ),
                        child: Container(
                          height: widget.androidStyle ? 1 : .5,
                          color: CupertinoColors.separator.resolveFrom(context),
                        ),
                      ),
                    ],
                    for (var index = 0; index < activeItems.length; index++) ...[
                      if (activeItems[index].separatorBefore)
                        Padding(
                          padding: EdgeInsets.symmetric(
                            vertical: widget.androidStyle ? 8 : 0,
                          ),
                          child: Container(
                            height: widget.androidStyle ? 1 : .5,
                            color: CupertinoColors.separator.resolveFrom(context),
                          ),
                        ),
                      KeyedSubtree(
                        key: index < _rowKeys.length ? _rowKeys[index] : null,
                        child: _CoveCupertinoAnchoredMenuRow<T>(
                          key: activeItems[index].key,
                          item: activeItems[index],
                          pressed: index == _pressedIndex,
                          onSelected: () => _select(index),
                        ),
                      ),
                    ],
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

class _CoveCupertinoAnchoredMenuBackRow extends StatelessWidget {
  const _CoveCupertinoAnchoredMenuBackRow({
    required this.title,
    required this.onBack,
    this.pressed = false,
  });

  final String title;
  final VoidCallback onBack;
  final bool pressed;

  @override
  Widget build(BuildContext context) {
    final androidStyle = CoveCupertinoLayout.usesAndroidStyle(context);
    final color = CoveCupertinoColors.primaryText(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: pressed ? Theme.of(context).highlightColor : null,
        borderRadius: BorderRadius.circular(12),
      ),
      child: CupertinoButton(
        minimumSize: Size(
          0,
          androidStyle ? 42 : CoveCupertinoTokens.anchoredMenuRowHeight,
        ),
        padding: EdgeInsets.symmetric(
          horizontal: androidStyle
              ? 12
              : CoveCupertinoTokens.anchoredMenuHorizontalInset,
          vertical: androidStyle ? 10 : 0,
        ),
        alignment: Alignment.centerLeft,
        onPressed: onBack,
        child: Row(
          children: [
            Icon(
              CupertinoIcons.chevron_back,
              size: androidStyle ? 18 : 17,
              color: color.withValues(alpha: 0.85),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style:
                    (androidStyle
                            ? CoveTextStyle.subheadline.of(
                                context,
                                emphasized: true,
                              )
                            : const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                              ))
                        .copyWith(color: color),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CoveCupertinoAnchoredMenuRow<T> extends StatelessWidget {
  const _CoveCupertinoAnchoredMenuRow({
    super.key,
    required this.item,
    required this.onSelected,
    this.pressed = false,
  });

  final CoveCupertinoAnchoredMenuItem<T> item;
  final VoidCallback onSelected;
  final bool pressed;

  @override
  Widget build(BuildContext context) {
    final androidStyle = CoveCupertinoLayout.usesAndroidStyle(context);
    final color = item.destructive
        ? androidStyle
              ? Theme.of(context).colorScheme.error
              : CupertinoColors.systemRed.resolveFrom(context)
        : CoveCupertinoColors.primaryText(context);
    final useCircleCheck = item.useCircleCheckmark || !androidStyle;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: pressed ? Theme.of(context).highlightColor : null,
        borderRadius: BorderRadius.circular(12),
      ),
      child: CupertinoButton(
        minimumSize: Size(
          0,
          androidStyle ? 44 : CoveCupertinoTokens.anchoredMenuRowHeight,
        ),
        padding: EdgeInsets.symmetric(
          horizontal: androidStyle
              ? 12
              : CoveCupertinoTokens.anchoredMenuHorizontalInset,
          vertical: androidStyle ? 10 : 0,
        ),
        alignment: Alignment.centerLeft,
        onPressed: item.enabled ? onSelected : null,
        child: Opacity(
          opacity: item.enabled || !androidStyle ? 1 : .3,
          child: Row(
            children: [
              if (item.leading != null || item.icon != null) ...[
                item.leading ??
                    Icon(item.icon, size: androidStyle ? 20 : 19, color: color),
                SizedBox(width: androidStyle ? 12 : 10),
              ],
              Expanded(
                child: Text(
                  item.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: androidStyle
                      ? CoveTextStyle.subheadline
                            .of(context)
                            .copyWith(color: color)
                      : TextStyle(
                          color: color,
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                        ),
                ),
              ),
              if (item.hasSubmenu) ...[
                SizedBox(width: androidStyle ? 8 : 10),
                Icon(
                  CupertinoIcons.chevron_forward,
                  size: 14,
                  color: CoveCupertinoColors.secondaryText(context),
                ),
              ] else if (item.selected == true) ...[
                SizedBox(width: androidStyle ? 8 : 10),
                Icon(
                  useCircleCheck
                      ? CupertinoIcons.check_mark_circled_solid
                      : CupertinoIcons.check_mark,
                  size: 20,
                  color: useCircleCheck
                      ? CupertinoColors.systemGreen.resolveFrom(context)
                      : CoveCupertinoColors.selectionAccent(context),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// 播放器与其他深色场景共用的轻量玻璃菜单。
///
/// 面板统一经 [CoveCupertinoMaterialSurface] 渲染：支持 shader 的
/// Android 走玻璃，其余走同色磨砂/实底；内容行由调用方自行描述。
Future<T?> showCoveCupertinoGlassMenu<T>({
  required BuildContext context,
  BuildContext? anchorContext,
  RelativeRect? position,
  BoxConstraints constraints = const BoxConstraints(
    minWidth: 150,
    maxWidth: 320,
  ),
  Color fallbackColor = const Color(0xF01D1D20),
  Color borderColor = const Color(0x24FFFFFF),
  double radius = 18,
  bool fitToContent = false,
  required WidgetBuilder builder,
}) {
  assert((anchorContext == null) != (position == null));
  return showGeneralDialog<T>(
    context: context,
    barrierDismissible: true,
    barrierLabel: '菜单',
    barrierColor: const Color(0x00000000),
    pageBuilder: (overlayContext, _, _) {
      final resolved = position ?? _relativeRectFromAnchor(anchorContext!);
      return Stack(
        children: [
          Positioned.fill(
            child: CustomSingleChildLayout(
              delegate: _CoveGlassMenuLayoutDelegate(resolved, fitToContent),
              child: ConstrainedBox(
                constraints: constraints,
                child: CoveCupertinoMaterialSurface(
                  borderRadius: BorderRadius.circular(radius),
                  fallbackColor: fallbackColor,
                  borderColor: borderColor,
                  frostedFallback: true,
                  elevated: true,
                  blur: 16,
                  child: Material(
                    type: MaterialType.transparency,
                    child: builder(overlayContext),
                  ),
                ),
              ),
            ),
          ),
        ],
      );
    },
    transitionBuilder: (context, animation, _, child) {
      final curve = CurvedAnimation(parent: animation, curve: Curves.easeOut);
      return FadeTransition(
        opacity: curve,
        child: ScaleTransition(
          alignment: Alignment.topLeft,
          scale: Tween<double>(begin: .96, end: 1).animate(curve),
          child: child,
        ),
      );
    },
  );
}

RelativeRect _relativeRectFromAnchor(BuildContext anchorContext) {
  final anchor = anchorContext.findRenderObject();
  final overlay = Overlay.of(anchorContext).context.findRenderObject();
  if (anchor is! RenderBox || !anchor.hasSize) {
    return RelativeRect.fill;
  }
  if (overlay is! RenderBox || !overlay.hasSize) {
    final box = anchor;
    return RelativeRect.fromSize(
      box.localToGlobal(Offset.zero) & box.size,
      MediaQuery.sizeOf(anchorContext),
    );
  }
  final rect = Rect.fromPoints(
    anchor.localToGlobal(Offset.zero, ancestor: overlay),
    anchor.localToGlobal(
      anchor.size.bottomRight(Offset.zero),
      ancestor: overlay,
    ),
  );
  return RelativeRect.fromRect(rect, Offset.zero & overlay.size);
}

/// 菜单行/列的统一分隔线。
class CoveCupertinoMenuDivider extends StatelessWidget {
  const CoveCupertinoMenuDivider({super.key, this.inset = 12});

  final double inset;

  @override
  Widget build(BuildContext context) => Container(
    height: .5,
    margin: EdgeInsets.symmetric(horizontal: inset),
    color: const Color(0x33FFFFFF),
  );
}

/// 玻璃菜单的通用行容器：统一最小高度与按压语义，内容自由组合。
class CoveCupertinoGlassMenuRow extends StatelessWidget {
  const CoveCupertinoGlassMenuRow({
    super.key,
    required this.child,
    this.onPressed,
    this.onLongPress,
    this.enabled = true,
    this.minHeight = 40,
  });

  final Widget child;
  final VoidCallback? onPressed;
  final VoidCallback? onLongPress;
  final bool enabled;
  final double minHeight;

  @override
  Widget build(BuildContext context) {
    final row = ConstrainedBox(
      constraints: BoxConstraints(minHeight: minHeight),
      child: child,
    );
    if (!enabled || (onPressed == null && onLongPress == null)) {
      return Opacity(opacity: enabled ? 1 : .45, child: row);
    }
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onPressed,
      onLongPress: onLongPress,
      child: row,
    );
  }
}

class _CoveGlassMenuLayoutDelegate extends SingleChildLayoutDelegate {
  const _CoveGlassMenuLayoutDelegate(this.position, this.fitToContent);

  final RelativeRect position;
  final bool fitToContent;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) =>
      fitToContent ? constraints.loosen() : constraints;

  @override
  Offset getPositionForChild(Size size, Size childSize) {
    // 与系统弹出菜单一致：优先锚点下方；放不下时翻转到锚点上方。
    final anchorHeight = (size.height - position.top - position.bottom).clamp(
      0.0,
      size.height,
    );
    double y = position.top + anchorHeight + 6;
    if (y + childSize.height > size.height - 12) {
      y = (position.top - childSize.height - 6).clamp(
        12.0,
        math.max(12.0, size.height - childSize.height - 12),
      );
    }
    final x = position.left
        .clamp(12.0, math.max(12.0, size.width - childSize.width - 12))
        .toDouble();
    return Offset(x, y);
  }

  @override
  bool shouldRelayout(_CoveGlassMenuLayoutDelegate oldDelegate) =>
      oldDelegate.position != position ||
      oldDelegate.fitToContent != fitToContent;
}

class CoveCupertinoInsetFieldRow extends StatelessWidget {
  const CoveCupertinoInsetFieldRow({
    super.key,
    required this.label,
    required this.child,
  });

  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: const BoxConstraints(minHeight: 48),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final stacked = constraints.maxWidth < 280 ||
              MediaQuery.textScalerOf(context).scale(16) > 19;
          final title = Text(
            label,
            style: stacked
                ? CoveCupertinoTypography.settingsDescription(context)
                : CoveCupertinoTypography.settingsTitle(context),
          );
          if (stacked) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [const SizedBox(height: 4), title, child],
            );
          }
          return Row(
            children: [
              SizedBox(width: 86, child: title),
              const SizedBox(width: 8),
              Expanded(child: child),
            ],
          );
        },
      ),
    ),
  );
}

class CoveCupertinoFormField extends StatelessWidget {
  const CoveCupertinoFormField({
    super.key,
    required this.label,
    required this.controller,
    this.placeholder,
    this.keyboardType,
    this.obscureText = false,
    this.enableSuggestions = true,
    this.autocorrect = true,
    this.enabled = true,
    this.maxLength,
    this.suffix,
    this.onChanged,
    this.onSubmitted,
    this.validator,
  });

  final String label;
  final TextEditingController controller;
  final String? placeholder;
  final TextInputType? keyboardType;
  final bool obscureText;
  final bool enableSuggestions;
  final bool autocorrect;
  final bool enabled;
  final int? maxLength;
  final Widget? suffix;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final FormFieldValidator<String>? validator;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Padding(
        padding: const EdgeInsets.only(left: 4, bottom: 7),
        child: Text(label, style: CoveCupertinoTypography.settingsDescription(context)),
      ),
      Container(
        decoration: BoxDecoration(
          color: CupertinoColors.secondarySystemGroupedBackground.resolveFrom(
            context,
          ),
          borderRadius: BorderRadius.circular(
            CoveCupertinoLayout.usesAndroidStyle(context)
                ? 12
                : CoveCupertinoTokens.formFieldRadius,
          ),
          border: CoveCupertinoLayout.usesAndroidStyle(context)
              ? null
              : Border.all(
                  color: CupertinoColors.separator.resolveFrom(context),
                  width: .5,
                ),
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            minHeight: CoveCupertinoTokens.controlSize,
          ),
          child: Stack(
            children: [
              Padding(
                padding: EdgeInsets.only(
                  right: suffix == null ? 0 : CoveCupertinoTokens.controlSize,
                ),
                child: CupertinoTextFormFieldRow(
                  controller: controller,
                  style: CoveCupertinoTypography.settingsTitle(context),
                  placeholder: placeholder,
                  keyboardType: keyboardType,
                  obscureText: obscureText,
                  enableSuggestions: enableSuggestions,
                  autocorrect: autocorrect,
                  enabled: enabled,
                  maxLength: maxLength,
                  onChanged: onChanged,
                  onFieldSubmitted: onSubmitted,
                  validator: validator,
                  padding: const EdgeInsets.symmetric(
                    horizontal: CoveCupertinoTokens.groupContentInset,
                    vertical: CoveCupertinoTokens.formFieldVerticalInset,
                  ),
                  decoration: const BoxDecoration(),
                ),
              ),
              if (suffix != null)
                Positioned.fill(
                  child: Align(
                    alignment: Alignment.centerRight,
                    child: SizedBox.square(
                      dimension: CoveCupertinoTokens.controlSize,
                      child: Center(child: suffix),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    ],
  );
}

/// 设置项共用的彩色图标底座。
class CoveCupertinoSettingsIcon extends StatelessWidget {
  const CoveCupertinoSettingsIcon({
    super.key,
    required this.icon,
    this.color = CupertinoColors.systemBlue,
  });

  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return ClipRSuperellipse(
      borderRadius: BorderRadius.circular(8),
      child: ColoredBox(
        color: CupertinoDynamicColor.resolve(color, context),
        child: SizedBox.square(
          dimension: CoveCupertinoTokens.rowIconSize,
          child: Icon(icon, size: 18, color: CupertinoColors.white),
        ),
      ),
    );
  }
}

/// 设置分组和普通管理内容使用稳定实色，不使用模糊或悬浮阴影。
class CoveCupertinoGroupedSurface extends StatelessWidget {
  const CoveCupertinoGroupedSurface({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final level = CoveSurfaceScope.maybeOf(context);
    final scheme = Theme.of(context).colorScheme;
    final surface = DecoratedBox(
      decoration: ShapeDecoration(
        color: CoveCupertinoColors.groupedSurface(context),
        shape: RoundedSuperellipseBorder(
          borderRadius: BorderRadius.circular(CoveCupertinoTokens.groupRadius),
          side: BorderSide(
            color: scheme.onSurface.withValues(alpha: .05),
            width: .5,
          ),
        ),
      ),
      child: ClipRSuperellipse(
        borderRadius: BorderRadius.circular(CoveCupertinoTokens.groupRadius),
        child: child,
      ),
    );
    return level == null
        ? surface
        : CoveSurfaceScope(level: level.next, child: surface);
  }
}

class CoveCupertinoGroupedRow extends StatelessWidget {
  const CoveCupertinoGroupedRow({
    super.key,
    required this.first,
    required this.last,
    required this.child,
    this.inset = 50,
  });

  final bool first;
  final bool last;
  final Widget child;
  final double inset;

  @override
  Widget build(BuildContext context) {
    const corner = Radius.circular(CoveCupertinoTokens.groupRadius);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: CoveCupertinoColors.groupedSurface(context),
        borderRadius: BorderRadius.vertical(
          top: first ? corner : Radius.zero,
          bottom: last ? corner : Radius.zero,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          child,
          if (!last)
            Divider(
              height: .5,
              thickness: .5,
              indent: inset,
              endIndent: 12,
              color: Theme.of(context).colorScheme.onSurface.withValues(alpha: .13),
            ),
        ],
      ),
    );
  }
}

class CoveCupertinoModalSurface extends StatelessWidget {
  const CoveCupertinoModalSurface({
    super.key,
    required this.child,
    this.borderRadius = const BorderRadius.all(
      Radius.circular(CoveCupertinoTokens.modalRadius),
    ),
  });

  final Widget child;
  final BorderRadius borderRadius;

  @override
  Widget build(BuildContext context) {
    final scoped = CoveSurfaceScope.maybeOf(context) != null;
    final scheme = Theme.of(context).colorScheme;
    final level = scheme.brightness == Brightness.dark
        ? CoveSurfaceLevel.card
        : CoveSurfaceLevel.page;
    final content = scoped
        ? CoveSurfaceScope(level: level, child: child)
        : child;
    if (CoveCupertinoLayout.usesAndroidStyle(context)) {
      final color = scoped
          ? level.colorOf(scheme)
          : CupertinoColors.secondarySystemBackground.resolveFrom(context);
      return CoveCupertinoMaterialSurface(
        borderRadius: borderRadius,
        fallbackColor: color.withValues(alpha: .68),
        borderColor: CoveCupertinoColors.floatingBorder.resolveFrom(context),
        frostedFallback: true,
        elevated: true,
        child: ClipRSuperellipse(
          borderRadius: borderRadius,
          child: ColoredBox(color: color.withValues(alpha: .32), child: content),
        ),
      );
    }
    return ClipRSuperellipse(
      borderRadius: borderRadius,
      child: ColoredBox(
        color: scoped
            ? level.colorOf(scheme)
            : CupertinoColors.secondarySystemBackground.resolveFrom(context),
        child: content,
      ),
    );
  }
}

class CoveCupertinoAlert extends StatelessWidget {
  const CoveCupertinoAlert({
    super.key,
    this.title,
    this.content,
    this.actions = const [],
    this.constraints,
  });

  final Widget? title;
  final Widget? content;
  final List<Widget> actions;
  final BoxConstraints? constraints;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
      child: ConstrainedBox(
        constraints: (constraints ?? const BoxConstraints(maxWidth: 348))
            .enforce(
              BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * .8),
            ),
        child: CoveCupertinoModalSurface(
          child: Material(
            type: MaterialType.transparency,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (title != null)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 18, 20, 4),
                    child: DefaultTextStyle(
                      style: Theme.of(context).textTheme.titleLarge!
                          .copyWith(color: scheme.onSurface),
                      child: title!,
                    ),
                  ),
                if (content != null)
                  Flexible(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
                      child: DefaultTextStyle(
                        style: Theme.of(context).textTheme.bodyMedium!
                            .copyWith(color: scheme.onSurfaceVariant),
                        child: content!,
                      ),
                    ),
                  ),
                if (actions.isNotEmpty)
                  DecoratedBox(
                    decoration: BoxDecoration(
                      border: Border(
                        top: BorderSide(
                          color: CupertinoColors.separator
                              .resolveFrom(context)
                              .withValues(alpha: 0.35),
                          width: 0.5,
                        ),
                      ),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                      child: LayoutBuilder(
                        builder: (context, constraints) => OverflowBar(
                          alignment: MainAxisAlignment.center,
                          overflowAlignment: OverflowBarAlignment.center,
                          spacing: 8,
                          overflowSpacing: 8,
                          children: [
                            for (final action in actions)
                              ConstrainedBox(
                                constraints: BoxConstraints(
                                  minWidth: actions.length == 2
                                      ? (constraints.maxWidth - 8) / 2
                                      : constraints.maxWidth,
                                  maxWidth: constraints.maxWidth,
                                ),
                                child: IntrinsicWidth(child: action),
                              ),
                          ],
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
  }
}

class CoveCupertinoAlertAction extends StatelessWidget {
  const CoveCupertinoAlertAction({
    super.key,
    required this.child,
    required this.onPressed,
    this.primary = false,
    this.destructive = false,
  });

  final Widget child;
  final VoidCallback? onPressed;
  final bool primary;
  final bool destructive;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return CupertinoButton(
      minimumSize: const Size(0, 48),
      padding: const EdgeInsets.symmetric(horizontal: 12),
      color: primary ? scheme.primary : scheme.surfaceContainerHighest,
      borderRadius: BorderRadius.circular(24),
      onPressed: onPressed,
      child: DefaultTextStyle(
        style: CoveCupertinoTypography.body(context).copyWith(
          color: destructive
              ? scheme.coveDestructive
              : primary
              ? scheme.onPrimary
              : scheme.onSurface,
        ),
        child: child,
      ),
    );
  }
}
