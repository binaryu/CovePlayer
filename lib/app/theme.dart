import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../core/storage/app_preferences.dart';
import 'cove_design.dart';
import 'cove_motion.dart';
import 'device_capabilities.dart';

abstract final class AppTheme {
  static const _seed = Color(0xFF386C9F);
  static const _cupertinoSeed = Color(0xFF007AFF);
  static const _lightSurface = Color(0xFFF7F8FC);
  static const _darkSurface = Color(0xFF111419);

  static ThemeData light([
    AppVisualStyle style = AppVisualStyle.material3,
    ColorScheme? dynamicScheme,
    Color? accentColor,
    AppMotionPreference motionPreference = AppMotionPreference.standard,
    AppPageTransition pageTransition = AppPageTransition.system,
    AppPaletteStyle paletteStyle = AppPaletteStyle.tonalSpot,
    AppColorSpec colorSpec = AppColorSpec.spec2021,
    bool materialDynamicColorEnabled = true,
  ]) => _build(
    Brightness.light,
    style,
    dynamicScheme,
    accentColor: accentColor,
    motionPreference: motionPreference,
    pageTransition: pageTransition,
    paletteStyle: paletteStyle,
    colorSpec: colorSpec,
    materialDynamicColorEnabled: materialDynamicColorEnabled,
  );

  static ThemeData dark({
    AppVisualStyle style = AppVisualStyle.material3,
    ColorScheme? dynamicScheme,
    Color? accentColor,
    bool amoledDarkMode = false,
    AppMotionPreference motionPreference = AppMotionPreference.standard,
    AppPageTransition pageTransition = AppPageTransition.system,
    AppPaletteStyle paletteStyle = AppPaletteStyle.tonalSpot,
    AppColorSpec colorSpec = AppColorSpec.spec2021,
    bool materialDynamicColorEnabled = true,
  }) => _build(
    Brightness.dark,
    style,
    dynamicScheme,
    accentColor: accentColor,
    amoledDarkMode: amoledDarkMode,
    motionPreference: motionPreference,
    pageTransition: pageTransition,
    paletteStyle: paletteStyle,
    colorSpec: colorSpec,
    materialDynamicColorEnabled: materialDynamicColorEnabled,
  );

  static ThemeData _build(
    Brightness brightness,
    AppVisualStyle style,
    ColorScheme? dynamicScheme, {
    required Color? accentColor,
    bool amoledDarkMode = false,
    required AppMotionPreference motionPreference,
    required AppPageTransition pageTransition,
    required AppPaletteStyle paletteStyle,
    required AppColorSpec colorSpec,
    required bool materialDynamicColorEnabled,
  }) {
    final isDark = brightness == Brightness.dark;
    final isAmoled = isDark && amoledDarkMode;
    final seed =
        accentColor ??
        (style == AppVisualStyle.cupertino ? _cupertinoSeed : _seed);
    final androidMaterial =
        !kIsWeb &&
        defaultTargetPlatform == TargetPlatform.android &&
        !DeviceCapabilities.isTelevision &&
        style == AppVisualStyle.material3;
    final fixedSurface = isAmoled
        ? Colors.black
        : isDark
        ? _darkSurface
        : _lightSurface;
    final usePlatformDynamic =
        materialDynamicColorEnabled &&
        accentColor == null &&
        dynamicScheme != null;
    final dynamicSchemeVariant = _dynamicSchemeVariant(paletteStyle);
    final useDirectDynamic =
        usePlatformDynamic &&
        paletteStyle == AppPaletteStyle.tonalSpot &&
        colorSpec == AppColorSpec.spec2021;
    final generatedScheme = _scheme(
      brightness: brightness,
      seed: usePlatformDynamic ? dynamicScheme.primary : seed,
      surface: androidMaterial ? null : fixedSurface,
      dynamicScheme: useDirectDynamic ? dynamicScheme : null,
      dynamicSchemeVariant: dynamicSchemeVariant,
      colorSpec: colorSpec,
      isAmoled: isAmoled,
    );
    final scheme = generatedScheme;
    final surface = scheme.surface;
    final onSurface = androidMaterial
        ? scheme.onSurface
        : isDark
        ? const Color(0xFFE9EDF3)
        : const Color(0xFF1D232D);
    final subdued = androidMaterial
        ? scheme.onSurfaceVariant
        : isDark
        ? const Color(0xFFBFC6D1)
        : const Color(0xFF657080);

    return ThemeData(
      colorScheme: scheme,
      useMaterial3: true,
      scaffoldBackgroundColor: surface,
      pageTransitionsTheme: covePageTransitionsTheme(
        motionPreference,
        pageTransition,
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: surface,
        foregroundColor: onSurface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        titleTextStyle: TextStyle(
          color: onSurface,
          fontSize: 20,
          fontWeight: FontWeight.w600,
        ),
      ),
      textTheme: ThemeData(brightness: brightness).textTheme
          .apply(bodyColor: onSurface, displayColor: onSurface)
          .copyWith(
            titleLarge: TextStyle(
              color: onSurface,
              fontSize: 21,
              fontWeight: FontWeight.w600,
            ),
            titleMedium: TextStyle(
              color: onSurface,
              fontWeight: FontWeight.w600,
            ),
            bodySmall: TextStyle(color: subdued),
          ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: isAmoled ? Colors.black : scheme.surfaceContainer,
        indicatorColor: scheme.primaryContainer,
        height: CoveDesign.navigationBarHeight,
        labelTextStyle: WidgetStateProperty.resolveWith(
          (states) => TextStyle(
            color: states.contains(WidgetState.selected)
                ? scheme.onPrimaryContainer
                : subdued,
            fontWeight: states.contains(WidgetState.selected)
                ? FontWeight.w600
                : FontWeight.w500,
          ),
        ),
      ),
      navigationRailTheme: NavigationRailThemeData(
        backgroundColor: isAmoled ? Colors.black : scheme.surfaceContainer,
        indicatorColor: scheme.primaryContainer,
        selectedIconTheme: IconThemeData(color: scheme.onPrimaryContainer),
        unselectedIconTheme: IconThemeData(color: subdued),
        selectedLabelTextStyle: TextStyle(
          color: scheme.onPrimaryContainer,
          fontWeight: FontWeight.w600,
        ),
        unselectedLabelTextStyle: TextStyle(color: subdued),
      ),
      focusColor: scheme.primary.withValues(alpha: .18),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: CoveDesign.controlMinimumSize,
          textStyle: const TextStyle(fontWeight: FontWeight.w600),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: CoveDesign.controlMinimumSize,
          textStyle: const TextStyle(fontWeight: FontWeight.w600),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          minimumSize: CoveDesign.controlMinimumSize,
          textStyle: const TextStyle(fontWeight: FontWeight.w600),
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(
          minimumSize: CoveDesign.iconButtonMinimumSize,
        ),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: scheme.primary,
        linearTrackColor: scheme.surfaceContainerHighest,
        circularTrackColor: Colors.transparent,
      ),
      cardTheme: CardThemeData(
        color: isAmoled ? const Color(0xFF0C0C0C) : scheme.surfaceContainer,
        margin: EdgeInsets.zero,
        elevation: 0,
        shape: CoveDesign.contentSurfaceShape,
      ),
      dividerTheme: DividerThemeData(color: scheme.outlineVariant),
      dialogTheme: DialogThemeData(
        backgroundColor: scheme.surfaceContainerHigh,
        surfaceTintColor: Colors.transparent,
        elevation: 6,
        insetPadding: CoveDesign.dialogInsetPadding,
        constraints: CoveDesign.compactDialogConstraints,
        shape: CoveDesign.dialogShape,
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: scheme.surfaceContainerHigh,
        surfaceTintColor: Colors.transparent,
        shape: CoveDesign.bottomSheetShape,
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? scheme.onPrimary
              : scheme.outline,
        ),
        trackColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? scheme.primary
              : scheme.surfaceContainerHighest,
        ),
        trackOutlineColor: WidgetStatePropertyAll(scheme.outlineVariant),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: isAmoled
            ? const Color(0xFF0C0C0C)
            : scheme.surfaceContainerHighest,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(CoveDesign.contentSurfaceRadius),
          borderSide: BorderSide(color: scheme.outlineVariant),
        ),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 12,
          vertical: 12,
        ),
      ),
      // Mirrors the compact Material 3 SnackbarHost treatment used by
      // OmniSIM: inverse surface gives transient messages a clear hierarchy
      // over media artwork and settings surfaces without page-specific toast
      // implementations.
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: scheme.inverseSurface,
        contentTextStyle: TextStyle(
          color: scheme.onInverseSurface,
          fontWeight: FontWeight.w600,
        ),
        actionTextColor: scheme.inversePrimary,
        elevation: 6,
        insetPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(8)),
        ),
      ),
    );
  }

  static ColorScheme _scheme({
    required Brightness brightness,
    required Color seed,
    required Color? surface,
    required ColorScheme? dynamicScheme,
    required DynamicSchemeVariant dynamicSchemeVariant,
    required AppColorSpec colorSpec,
    required bool isAmoled,
  }) {
    final scheme =
        dynamicScheme?.copyWith(brightness: brightness, surface: surface) ??
        ColorScheme.fromSeed(
          seedColor: seed,
          brightness: brightness,
          surface: surface,
          dynamicSchemeVariant: dynamicSchemeVariant,
          contrastLevel: colorSpec == AppColorSpec.spec2025 ? .1 : 0,
        );
    if (!isAmoled) return scheme;

    return scheme.copyWith(
      surface: Colors.black,
      surfaceDim: Colors.black,
      surfaceBright: const Color(0xFF121212),
      surfaceContainerLowest: Colors.black,
      surfaceContainerLow: const Color(0xFF050505),
      surfaceContainer: const Color(0xFF080808),
      surfaceContainerHigh: const Color(0xFF0C0C0C),
      surfaceContainerHighest: const Color(0xFF121212),
    );
  }

  static DynamicSchemeVariant _dynamicSchemeVariant(AppPaletteStyle style) =>
      switch (style) {
        AppPaletteStyle.tonalSpot => DynamicSchemeVariant.tonalSpot,
        AppPaletteStyle.fidelity => DynamicSchemeVariant.fidelity,
        AppPaletteStyle.monochrome => DynamicSchemeVariant.monochrome,
        AppPaletteStyle.neutral => DynamicSchemeVariant.neutral,
        AppPaletteStyle.vibrant => DynamicSchemeVariant.vibrant,
        AppPaletteStyle.expressive => DynamicSchemeVariant.expressive,
        AppPaletteStyle.content => DynamicSchemeVariant.content,
        AppPaletteStyle.rainbow => DynamicSchemeVariant.rainbow,
        AppPaletteStyle.fruitSalad => DynamicSchemeVariant.fruitSalad,
      };
}
