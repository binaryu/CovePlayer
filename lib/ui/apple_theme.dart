import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';

import '../app/device_layout.dart';
import 'color.dart';
import 'shape.dart';
import 'surface.dart';
import 'typography.dart';

/// Limits the smaller media hierarchy to migrated Apple Home subtrees. Shared
/// rails outside this scope (settings, other themes and platforms) are unchanged.
class AppleMediaTypographyScope extends InheritedWidget {
  const AppleMediaTypographyScope({super.key, required super.child});

  static bool contains(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AppleMediaTypographyScope>() !=
      null;

  @override
  bool updateShouldNotify(AppleMediaTypographyScope oldWidget) => false;
}

/// Apple 展示层共享同一套色板和字阶；媒体区可单独启用更紧凑的层级。
class AppleMaterialTheme extends StatelessWidget {
  const AppleMaterialTheme({
    super.key,
    required this.child,
    this.compactMedia = true,
  });

  final Widget child;
  final bool compactMedia;

  @override
  Widget build(BuildContext context) {
    final current = Theme.of(context);
    final dark = current.brightness == Brightness.dark;
    final baseScheme = coveColorScheme(
      seedColor: current.colorScheme.primary,
      brightness: current.brightness,
    );
    final useAndroidStyle = !kIsWeb &&
        defaultTargetPlatform == TargetPlatform.android &&
        !DeviceLayout.isTv(context);
    final scheme = useAndroidStyle
        ? baseScheme.copyWith(
            primary: dark ? const Color(0xFF0A84FF) : const Color(0xFF007AFF),
            onPrimary: Colors.white,
            surface: dark ? const Color(0xFF17181A) : const Color(0xFFFAF9F7),
            onSurface: dark ? const Color(0xFFF5F5F4) : const Color(0xFF19191B),
            onSurfaceVariant: dark
                ? const Color(0xFFB9B9BF)
                : const Color(0xFF626269),
            surfaceBright: dark ? const Color(0xFF2C2C2E) : Colors.white,
            surfaceContainer: dark
                ? const Color(0xFF1C1C1E)
                : const Color(0xFFF2F2F4),
            surfaceContainerHigh: dark
                ? const Color(0xFF2C2C2E)
                : const Color(0xFFE5E5EA),
            surfaceContainerHighest: dark
                ? const Color(0xFF3A3A3C)
                : const Color(0xFFD1D1D6),
          )
        : baseScheme.copyWith(
            primary: dark ? const Color(0xFF0A84FF) : const Color(0xFF007AFF),
            onPrimary: Colors.white,
            surface: dark ? const Color(0xFF111216) : const Color(0xFFF2F2F7),
            surfaceBright: dark ? const Color(0xFF2C2C2E) : Colors.white,
            surfaceContainer: dark
                ? const Color(0xFF1C1C1E)
                : const Color(0xFFF2F2F7),
            surfaceContainerHigh: dark
                ? const Color(0xFF2C2C2E)
                : const Color(0xFFE5E5EA),
            surfaceContainerHighest: dark
                ? const Color(0xFF3A3A3C)
                : const Color(0xFFD1D1D6),
          );
    final scoped = CoveSurfaceScope(level: CoveSurfaceLevel.page, child: child);
    return Theme(
      data: current.copyWith(
        colorScheme: scheme,
        scaffoldBackgroundColor: CoveSurfaceLevel.page.colorOf(scheme),
        textTheme: coveTextTheme(current.textTheme),
        cardTheme: current.cardTheme.copyWith(
          color: CoveSurfaceLevel.card.colorOf(scheme),
          surfaceTintColor: Colors.transparent,
          elevation: 0,
          shape: CoveShape.xl,
          clipBehavior: Clip.antiAlias,
        ),
        popupMenuTheme: current.popupMenuTheme.copyWith(
          color: CoveSurfaceLevel.floatingOf(scheme).colorOf(scheme),
          surfaceTintColor: Colors.transparent,
          shape: CoveShape.lg,
        ),
        bottomSheetTheme: current.bottomSheetTheme.copyWith(
          backgroundColor: CoveSurfaceLevel.page.colorOf(scheme),
          surfaceTintColor: Colors.transparent,
          shape: CoveShape.top(CoveCorner.xxl),
        ),
        dialogTheme: current.dialogTheme.copyWith(
          backgroundColor: CoveSurfaceLevel.floatingOf(scheme).colorOf(scheme),
          surfaceTintColor: Colors.transparent,
          shape: CoveShape.all(CoveCorner.alert),
        ),
        dividerTheme: current.dividerTheme.copyWith(
          color: scheme.onSurface.withValues(alpha: .14),
          thickness: .5,
        ),
        splashFactory: NoSplash.splashFactory,
      ),
      child: compactMedia ? AppleMediaTypographyScope(child: scoped) : scoped,
    );
  }
}
