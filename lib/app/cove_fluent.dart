import 'dart:async';
import 'dart:ui' as ui;

import 'package:fluent_ui/fluent_ui.dart' as fluent;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'platform_interactions.dart';
import '../player/subtitle_playback_policy.dart';
import 'windows_window_controls.dart';

const coveWindowsFontFamily = SubtitlePlaybackPolicy.fallbackFontFamily;

abstract final class CoveWindowsFluentTokens {
  static const double titleBarHeight = 48;
  static const double windowControlWidth = 46;
  static const double paneOpenWidth = 264;
  static const double paneOpenMinWidth = 244;
  static const double paneOpenMaxWidth = 280;
  static const double paneCompactWidth = 60;
  static const double searchWidth = 356;
  static const double controlHeight = 32;
  static const double pageMaxWidth = 1520;
  static const double pageGutter = 24;
  static const double compactPageGutter = 18;
  static const double sectionRadius = 10;
  static const double cardRadius = 10;
  static const double heroRadius = 10;
  static const double popoverRadius = 12;
  static const double controlRadius = 6;
  static const double pillRadius = 999;
  static const BorderRadius sectionBorderRadius = BorderRadius.all(
    Radius.circular(sectionRadius),
  );

  static Color windowControlHover(Brightness brightness) =>
      brightness == Brightness.dark
      ? Colors.white.withValues(alpha: 0.08)
      : Colors.black.withValues(alpha: 0.05);

  static Color windowControlPressed(Brightness brightness) =>
      brightness == Brightness.dark
      ? Colors.white.withValues(alpha: 0.14)
      : Colors.black.withValues(alpha: 0.09);

  static const Color windowCloseHover = Color(0xFFC42B1C);
  static const Color windowClosePressed = Color(0xFFA42619);

  static Color pageBackground(Brightness brightness) =>
      brightness == Brightness.dark
      ? const Color(0xFF121418)
      : const Color(0xFFF7F8FA);

  static Color micaBackground(Brightness brightness) =>
      brightness == Brightness.dark
      ? const Color(0xFF0E1014)
      : const Color(0xFFEFF1F5);

  static Color paneBackground(Brightness brightness) =>
      brightness == Brightness.dark
      ? const Color(0xFF0E1014)
      : const Color(0xFFEFF1F5);

  static Color contentSurface(Brightness brightness) =>
      brightness == Brightness.dark
      ? const Color(0xFF1B1F27)
      : const Color(0xFFFFFFFF);

  static Color contentSurfaceSecondary(Brightness brightness) =>
      brightness == Brightness.dark
      ? const Color(0xFF232833)
      : const Color(0xFFF0F2F6);

  static Color elevatedHoverSurface(Brightness brightness) =>
      brightness == Brightness.dark
      ? const Color(0xFF272D3A)
      : const Color(0xFFE6E9EF);

  static Color selectedPillSurface(Brightness brightness) =>
      brightness == Brightness.dark
      ? Colors.white.withValues(alpha: 0.09)
      : const Color(0xFFE4E8F0);

  static Color selectedIndicatorColor(Brightness brightness) =>
      brightness == Brightness.dark
      ? const Color(0xFF60A5FA)
      : const Color(0xFF2563EB);

  static Color cardBorderColor(Brightness brightness) =>
      brightness == Brightness.dark
      ? Colors.white.withValues(alpha: 0.075)
      : const Color(0xFFE3E7EE);

  static Color chipSurface(Brightness brightness) =>
      brightness == Brightness.dark
      ? Colors.white.withValues(alpha: 0.11)
      : const Color(0xFFEBEEF4);

  static Color glassSurface(Brightness brightness) =>
      brightness == Brightness.dark
      ? const Color(0xCC181C24)
      : const Color(0xEBFFFFFF);

  static Color glassBorder(Brightness brightness) =>
      brightness == Brightness.dark
      ? Colors.white.withValues(alpha: 0.11)
      : Colors.black.withValues(alpha: 0.08);

  static Color keycapSurface(Brightness brightness) =>
      brightness == Brightness.dark
      ? const Color(0xFF222731)
      : const Color(0xFFFFFFFF);

  static Color keycapBorder(Brightness brightness) =>
      brightness == Brightness.dark
      ? Colors.white.withValues(alpha: 0.14)
      : const Color(0xFFD6DBE4);

  static Color border(Brightness brightness) => brightness == Brightness.dark
      ? const Color(0xFF272D39)
      : const Color(0xFFE1E5EC);

  static Color subtleBorder(Brightness brightness) =>
      brightness == Brightness.dark
      ? Colors.white.withValues(alpha: 0.07)
      : Colors.black.withValues(alpha: 0.07);

  static fluent.Typography typography(Brightness brightness) {
    final base = fluent.Typography.fromBrightness(brightness: brightness);
    TextStyle? style(
      TextStyle? source,
      double fontSize,
      double lineHeight,
      FontWeight weight,
    ) => source?.copyWith(
      fontFamily: coveWindowsFontFamily,
      fontSize: fontSize,
      height: lineHeight / fontSize,
      fontWeight: weight,
    );

    return fluent.Typography.raw(
      display: style(base.display, 48, 60, FontWeight.w600),
      titleLarge: style(base.titleLarge, 28, 36, FontWeight.w600),
      title: style(base.title, 24, 32, FontWeight.w600),
      subtitle: style(base.subtitle, 18, 24, FontWeight.w600),
      bodyLarge: style(base.bodyLarge, 16, 22, FontWeight.w400),
      bodyStrong: style(base.bodyStrong, 14, 20, FontWeight.w600),
      body: style(base.body, 14, 20, FontWeight.w400),
      caption: style(base.caption, 12, 16, FontWeight.w400),
    );
  }
}

class CoveWindowsWindowButton extends StatelessWidget {
  const CoveWindowsWindowButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onPressed,
    this.height = CoveWindowsFluentTokens.titleBarHeight,
    this.iconSize,
    this.destructive = false,
    this.darkSurface = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback onPressed;
  final double height;
  final double? iconSize;
  final bool destructive;
  final bool darkSurface;

  @override
  Widget build(BuildContext context) {
    final theme = fluent.FluentTheme.of(context);
    final hoverBackground = destructive
        ? CoveWindowsFluentTokens.windowCloseHover
        : CoveWindowsFluentTokens.windowControlHover(
            darkSurface ? Brightness.dark : theme.brightness,
          );
    final pressedBackground = destructive
        ? CoveWindowsFluentTokens.windowClosePressed
        : CoveWindowsFluentTokens.windowControlPressed(
            darkSurface ? Brightness.dark : theme.brightness,
          );
    return Semantics(
      button: true,
      label: label,
      child: fluent.Tooltip(
        message: label,
        child: SizedBox(
          width: CoveWindowsFluentTokens.windowControlWidth,
          height: height,
          child: fluent.IconButton(
            iconButtonMode: fluent.IconButtonMode.small,
            onPressed: onPressed,
            style: fluent.ButtonStyle(
              padding: const WidgetStatePropertyAll(EdgeInsets.zero),
              shape: const WidgetStatePropertyAll(RoundedRectangleBorder()),
              backgroundColor: WidgetStateProperty.resolveWith((states) {
                if (states.isPressed) return pressedBackground;
                if (states.isHovered || states.isFocused) {
                  return hoverBackground;
                }
                return Colors.transparent;
              }),
              foregroundColor: WidgetStateProperty.resolveWith((states) {
                if (destructive &&
                    (states.isHovered ||
                        states.isFocused ||
                        states.isPressed)) {
                  return Colors.white;
                }
                if (darkSurface) return Colors.white;
                return theme.resources.textFillColorPrimary;
              }),
            ),
            icon: Icon(icon, size: iconSize),
          ),
        ),
      ),
    );
  }
}

/// Supplies the Fluent tokens used by Windows-only Cove UI primitives while
/// keeping the surrounding Material color mode in sync with the app setting.
class CoveWindowsFluentTheme extends StatelessWidget {
  const CoveWindowsFluentTheme({
    super.key,
    required this.child,
    this.accentColor,
  });

  final Widget child;
  final Color? accentColor;

  @override
  Widget build(BuildContext context) {
    final materialTheme = Theme.of(context);
    final brightness = materialTheme.brightness;
    final pageBackground = CoveWindowsFluentTokens.pageBackground(brightness);
    final micaBackground = CoveWindowsFluentTokens.micaBackground(brightness);
    final paneBackground = CoveWindowsFluentTokens.paneBackground(brightness);
    final contentSurface = CoveWindowsFluentTokens.contentSurface(brightness);
    final contentSurfaceSecondary =
        CoveWindowsFluentTokens.contentSurfaceSecondary(brightness);
    final border = CoveWindowsFluentTokens.border(brightness);
    final resolvedAccent = accentColor ?? const Color(0xFF3B82F6);
    final fluentAccent = fluent.AccentColor.swatch({
      'darkest': Color.lerp(resolvedAccent, Colors.black, 0.36)!,
      'darker': Color.lerp(resolvedAccent, Colors.black, 0.24)!,
      'dark': Color.lerp(resolvedAccent, Colors.black, 0.12)!,
      'normal': resolvedAccent,
      'light': Color.lerp(resolvedAccent, Colors.white, 0.14)!,
      'lighter': Color.lerp(resolvedAccent, Colors.white, 0.28)!,
      'lightest': Color.lerp(resolvedAccent, Colors.white, 0.42)!,
    });
    final windowsMaterialTheme = materialTheme.copyWith(
      scaffoldBackgroundColor: pageBackground,
      colorScheme: materialTheme.colorScheme.copyWith(
        primary: resolvedAccent,
        surface: pageBackground,
        surfaceContainerLowest: micaBackground,
        surfaceContainerLow: contentSurface,
        surfaceContainer: contentSurface,
        surfaceContainerHigh: contentSurfaceSecondary,
        surfaceContainerHighest: contentSurfaceSecondary,
        outlineVariant: border,
      ),
      textTheme: materialTheme.textTheme.apply(
        fontFamily: coveWindowsFontFamily,
      ),
      primaryTextTheme: materialTheme.primaryTextTheme.apply(
        fontFamily: coveWindowsFontFamily,
      ),
    );
    final fluentTypography = CoveWindowsFluentTokens.typography(brightness);
    return Theme(
      data: windowsMaterialTheme,
      child: fluent.FluentTheme(
        data: fluent.FluentThemeData(
          brightness: brightness,
          accentColor: fluentAccent,
          fontFamily: coveWindowsFontFamily,
          typography: fluentTypography,
          visualDensity: fluent.VisualDensity.standard,
          scaffoldBackgroundColor: pageBackground,
          micaBackgroundColor: micaBackground,
          acrylicBackgroundColor: CoveWindowsFluentTokens.glassSurface(brightness),
          cardColor: contentSurface,
          navigationPaneTheme: fluent.NavigationPaneThemeData(
            backgroundColor: paneBackground,
            overlayBackgroundColor: paneBackground,
            headerPadding: EdgeInsetsDirectional.zero,
            iconPadding: const EdgeInsetsDirectional.fromSTEB(8, 0, 8, 0),
            labelPadding: const EdgeInsetsDirectional.only(start: 2),
            selectedTextStyle: WidgetStatePropertyAll(
              fluentTypography.body?.copyWith(fontWeight: FontWeight.w600),
            ),
            unselectedTextStyle: WidgetStatePropertyAll(fluentTypography.body),
          ),
        ),
        child: child,
      ),
    );
  }
}

/// Lightweight frosted cinema glass container for Windows desktop overlays,
/// search pills, hero buttons, and floating popovers.
class CoveWindowsGlassSurface extends StatelessWidget {
  const CoveWindowsGlassSurface({
    super.key,
    required this.child,
    this.borderRadius = const BorderRadius.all(
      Radius.circular(CoveWindowsFluentTokens.cardRadius),
    ),
    this.padding,
    this.blur = 18,
    this.enableBlur = true,
    this.color,
    this.borderColor,
    this.borderWidth = 1,
    this.shadows,
  });

  final Widget child;
  final BorderRadius borderRadius;
  final EdgeInsetsGeometry? padding;
  final double blur;
  final bool enableBlur;
  final Color? color;
  final Color? borderColor;
  final double borderWidth;
  final List<BoxShadow>? shadows;

  @override
  Widget build(BuildContext context) {
    final brightness = Theme.of(context).brightness;
    final fill = color ?? CoveWindowsFluentTokens.glassSurface(brightness);
    final border = borderColor ?? CoveWindowsFluentTokens.glassBorder(brightness);
    final inner = Container(
      padding: padding,
      decoration: BoxDecoration(
        color: fill,
        borderRadius: borderRadius,
        border: borderWidth > 0
            ? Border.all(color: border, width: borderWidth)
            : null,
        boxShadow: shadows,
      ),
      child: child,
    );
    if (!enableBlur || blur <= 0) {
      return ClipRRect(borderRadius: borderRadius, child: inner);
    }
    return ClipRRect(
      borderRadius: borderRadius,
      child: BackdropFilter(
        filter: ui.ImageFilter.blur(sigmaX: blur, sigmaY: blur),
        child: inner,
      ),
    );
  }
}

class CoveWindowsMenuItem {
  const CoveWindowsMenuItem({
    required this.label,
    required this.onPressed,
    this.icon,
    this.selected = false,
    this.destructive = false,
    this.separatorBefore = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final bool selected;
  final bool destructive;
  final bool separatorBefore;
}

/// Adds a native Windows context menu without exposing Flyout controllers to
/// business pages. Other platforms keep the supplied child unchanged.
class CoveWindowsContextFlyout extends StatefulWidget {
  const CoveWindowsContextFlyout({
    super.key,
    required this.child,
    required this.items,
  });

  final Widget child;
  final List<CoveWindowsMenuItem> items;

  @override
  State<CoveWindowsContextFlyout> createState() =>
      _CoveWindowsContextFlyoutState();
}

class _CoveWindowsContextFlyoutState extends State<CoveWindowsContextFlyout> {
  final _controller = fluent.FlyoutController();
  late final FocusNode _focusNode;
  late final VoidCallback _focusedContextMenu;

  @override
  void initState() {
    super.initState();
    _focusNode = FocusNode(debugLabel: 'Windows context menu target');
    _focusedContextMenu = _showMenu;
  }

  @override
  void dispose() {
    CoveWindowsWindowControls.unregisterFocusedContextMenu(_focusedContextMenu);
    _focusNode.dispose();
    _controller.dispose();
    super.dispose();
  }

  void _showMenu({Offset? position}) {
    if (_controller.isOpen || widget.items.isEmpty) return;
    final inheritedTheme = Theme.of(context);
    unawaited(
      _controller.showFlyout<void>(
        position: position,
        builder: (_) => Theme(
          data: inheritedTheme,
          child: CoveWindowsFluentTheme(
            child: fluent.MenuFlyout(
              items: [
                for (final item in widget.items) ...[
                  if (item.separatorBefore) const fluent.MenuFlyoutSeparator(),
                  fluent.MenuFlyoutItem(
                    leading: item.icon == null
                        ? null
                        : Icon(
                            item.icon,
                            color: item.destructive ? Colors.red : null,
                          ),
                    text: Text(
                      item.label,
                      style: item.destructive
                          ? const TextStyle(color: Colors.red)
                          : null,
                    ),
                    selected: item.selected,
                    onPressed: item.onPressed,
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  KeyEventResult _handleKeyboard(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    final isContextMenuKey = event.logicalKey == LogicalKeyboardKey.contextMenu;
    final isShiftF10 =
        event.logicalKey == LogicalKeyboardKey.f10 &&
        HardwareKeyboard.instance.isShiftPressed;
    if (!isContextMenuKey && !isShiftF10) return KeyEventResult.ignored;
    _showMenu();
    return KeyEventResult.handled;
  }

  void _handleFocusChange(bool focused) {
    if (focused) {
      CoveWindowsWindowControls.registerFocusedContextMenu(_focusedContextMenu);
    } else {
      CoveWindowsWindowControls.unregisterFocusedContextMenu(
        _focusedContextMenu,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!isWindowsDesktop) return widget.child;
    return CoveWindowsFluentTheme(
      child: fluent.FlyoutTarget(
        controller: _controller,
        child: Focus(
          focusNode: _focusNode,
          onKeyEvent: _handleKeyboard,
          onFocusChange: _handleFocusChange,
          child: Listener(
            behavior: HitTestBehavior.translucent,
            onPointerDown: (_) => _focusNode.requestFocus(),
            child: GestureDetector(
              behavior: HitTestBehavior.translucent,
              onSecondaryTapDown: (details) {
                final overlay = Navigator.of(context).overlay!.context
                    .findRenderObject() as RenderBox;
                _showMenu(position: overlay.globalToLocal(details.globalPosition));
              },
              child: widget.child,
            ),
          ),
        ),
      ),
    );
  }
}
