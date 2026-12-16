import 'dart:math' as math;

import 'package:flutter/foundation.dart' show clampDouble;
import 'package:flutter/material.dart';
import 'package:material_color_utilities/material_color_utilities.dart'
    show
        DynamicColor,
        Hct,
        MaterialDynamicColors,
        SchemeContent,
        SchemeMonochrome,
        SchemeTonalSpot,
        TonalPalette;

/// Cove 全局配色的四种风格。风格要改的是一眼能看到的东西(表面、primary、
/// 选中态),而不是 Material 九个 variant 只动的 secondary/tertiary。
enum CoveColorStyle { vivid, tinted, soft, monochrome }

/// 由一个函数生成整套 [ColorScheme]:先取 Material scheme,再按需替换角色。
///
/// - 表面保持近灰(chroma 封顶),修掉 Material 按 seed 染色的默认行为;
///   tinted 风格显式选择表面带 seed 色相。
/// - primary 保持用户选的种子色(像 Apple accent):亮色收 tone 35-60 保证
///   白字可读,暗色抬 3 个 tone 收进 50-75。
/// - 暗色 onSurface 用 tone 97 而非 90,与亮色标题同对比度。
/// - 暗色表面阶梯 tone 15/21/27 对齐 iOS 27 分组卡片,步距约亮色 2.3 倍。
ColorScheme coveColorScheme({
  required Color seedColor,
  required Brightness brightness,
  CoveColorStyle style = CoveColorStyle.vivid,
}) {
  final dark = brightness == Brightness.dark;
  final seed = Hct.fromInt(seedColor.toARGB32());
  final scheme = switch (style) {
    CoveColorStyle.vivid ||
    CoveColorStyle.tinted => SchemeContent(
      sourceColorHct: seed,
      isDark: dark,
      contrastLevel: 0,
    ),
    CoveColorStyle.soft => SchemeTonalSpot(
      sourceColorHct: seed,
      isDark: dark,
      contrastLevel: 0,
    ),
    CoveColorStyle.monochrome => SchemeMonochrome(
      sourceColorHct: seed,
      isDark: dark,
      contrastLevel: 0,
    ),
  };

  // primaryContainer 从 primary 的色板取(封 chroma),不从 seed 自身 tone 取:
  // 黄 seed 会填出一块纯黄,红 seed 看着像报错。
  final primaryPalette = scheme.primaryPalette;
  final containerPalette = TonalPalette.of(
    primaryPalette.hue,
    math.min(primaryPalette.chroma, _primaryContainerChroma),
  );

  // tinted 风格:全表面统一 seed 色相、chroma 收到种子的 1/6,封顶 10。
  final tintChroma = style == CoveColorStyle.tinted
      ? math.min(seed.chroma / _tintDivisor, _maxTintChroma)
      : null;

  Color neutral(DynamicColor role, double maxChroma, [double? darkTone]) {
    final palette = role.palette(scheme);
    return Color(
      Hct.from(
        palette.hue,
        tintChroma ?? math.min(palette.chroma, maxChroma),
        (dark ? darkTone : null) ?? role.getTone(scheme),
      ).toInt(),
    );
  }

  final paperChroma = dark ? _surfaceChroma : _paperChroma;
  final accentTone = _accentTone(seed, dark);
  final useSeedAccent = style == CoveColorStyle.vivid ||
      style == CoveColorStyle.tinted;
  final primary = useSeedAccent
      ? accentTone == seed.tone
            ? seedColor
            : Color(Hct.from(seed.hue, seed.chroma, accentTone).toInt())
      : Color(MaterialDynamicColors.primary.getArgb(scheme));
  final onPrimary = useSeedAccent
      ? accentTone <= _maxAccentTone
            ? Colors.white
            : Color(TonalPalette.of(seed.hue, seed.chroma).get(10))
      : Color(MaterialDynamicColors.onPrimary.getArgb(scheme));

  return ColorScheme(
    brightness: brightness,
    primary: primary,
    onPrimary: onPrimary,
    surfaceTint: primary,
    primaryContainer: Color(containerPalette.get(dark ? 30 : 90)),
    onPrimaryContainer: Color(containerPalette.get(dark ? 90 : 30)),
    secondary: Color(MaterialDynamicColors.secondary.getArgb(scheme)),
    onSecondary: Color(MaterialDynamicColors.onSecondary.getArgb(scheme)),
    secondaryContainer: Color(
      MaterialDynamicColors.secondaryContainer.getArgb(scheme),
    ),
    onSecondaryContainer: Color(
      MaterialDynamicColors.onSecondaryContainer.getArgb(scheme),
    ),
    tertiary: Color(MaterialDynamicColors.tertiary.getArgb(scheme)),
    onTertiary: Color(MaterialDynamicColors.onTertiary.getArgb(scheme)),
    tertiaryContainer: Color(
      MaterialDynamicColors.tertiaryContainer.getArgb(scheme),
    ),
    onTertiaryContainer: Color(
      MaterialDynamicColors.onTertiaryContainer.getArgb(scheme),
    ),
    error: Color(MaterialDynamicColors.error.getArgb(scheme)),
    onError: Color(MaterialDynamicColors.onError.getArgb(scheme)),
    errorContainer: Color(MaterialDynamicColors.errorContainer.getArgb(scheme)),
    onErrorContainer: Color(
      MaterialDynamicColors.onErrorContainer.getArgb(scheme),
    ),
    outline: Color(MaterialDynamicColors.outline.getArgb(scheme)),
    onSurface: dark
        ? Color(
            MaterialDynamicColors.onSurface.palette(scheme).get(
              _darkOnSurfaceTone,
            ),
          )
        : Color(MaterialDynamicColors.onSurface.getArgb(scheme)),
    onSurfaceVariant: Color(MaterialDynamicColors.onSurfaceVariant.getArgb(scheme)),
    inverseSurface: Color(MaterialDynamicColors.inverseSurface.getArgb(scheme)),
    onInverseSurface: Color(
      MaterialDynamicColors.inverseOnSurface.getArgb(scheme),
    ),
    inversePrimary: Color(MaterialDynamicColors.inversePrimary.getArgb(scheme)),
    shadow: Color(MaterialDynamicColors.shadow.getArgb(scheme)),
    scrim: Color(MaterialDynamicColors.scrim.getArgb(scheme)),
    surface: neutral(MaterialDynamicColors.surface, paperChroma),
    surfaceBright: neutral(MaterialDynamicColors.surfaceBright, paperChroma),
    surfaceDim: neutral(MaterialDynamicColors.surfaceDim, _surfaceChroma),
    surfaceContainerLowest: neutral(
      MaterialDynamicColors.surfaceContainerLowest,
      _surfaceChroma,
    ),
    surfaceContainerLow: neutral(
      MaterialDynamicColors.surfaceContainerLow,
      _surfaceChroma,
    ),
    surfaceContainer: neutral(
      MaterialDynamicColors.surfaceContainer,
      _surfaceChroma,
      _darkCardTone,
    ),
    surfaceContainerHigh: neutral(
      MaterialDynamicColors.surfaceContainerHigh,
      _surfaceChroma,
      _darkBlockTone,
    ),
    surfaceContainerHighest: neutral(
      MaterialDynamicColors.surfaceContainerHighest,
      _surfaceChroma,
      _darkInsetTone,
    ),
    outlineVariant: neutral(MaterialDynamicColors.outlineVariant, 4),
  );
}

const _surfaceChroma = 3.0;
const _paperChroma = 1.5;
const _tintDivisor = 6.0;
const _maxTintChroma = 10.0;
const _primaryContainerChroma = 48.0;
const _darkOnSurfaceTone = 97;
const _darkCardTone = 15.0;
const _darkBlockTone = 21.0;
const _darkInsetTone = 27.0;
const _minAccentTone = 35.0;
const _maxAccentTone = 60.0;
const _darkAccentLift = 3.0;
const _minDarkAccentTone = 50.0;
const _maxDarkAccentTone = 75.0;

double _accentTone(Hct seed, bool dark) => dark
    ? clampDouble(
        seed.tone + _darkAccentLift,
        _minDarkAccentTone,
        _maxDarkAccentTone,
      )
    : clampDouble(seed.tone, _minAccentTone, _maxAccentTone);

/// 状态色固定板,不受 seed 调和:调和会把橙拉向红,警告和错误就分不清了
/// (Material 的 error 本就不受 seed 影响,success/warning 照做)。
final _successPalette = TonalPalette.fromHct(Hct.fromInt(0xFF4CAF50));
final _warningPalette = TonalPalette.fromHct(Hct.fromInt(0xFFFF9800));

extension CoveStatusColors on ColorScheme {
  Color _toneOf(TonalPalette palette, int light, int dark) =>
      Color(palette.get(brightness == Brightness.dark ? dark : light));

  Color get coveSuccess => _toneOf(_successPalette, 40, 80);
  Color get coveSuccessContainer => _toneOf(_successPalette, 90, 30);
  Color get coveOnSuccessContainer => _toneOf(_successPalette, 30, 90);
  Color get coveWarning => _toneOf(_warningPalette, 40, 80);
  Color get coveWarningContainer => _toneOf(_warningPalette, 90, 30);
  Color get coveOnWarningContainer => _toneOf(_warningPalette, 30, 90);

  /// iOS 27 的 systemRed,alert 里的破坏性动作用它,不与 error 混用;
  /// 两种外观同色,让"删除"在任何模式下读起来都是同一个动作。
  Color get coveDestructive =>
      Color(brightness == Brightness.dark ? 0xFFFF4245 : 0xFFFF383C);

  Color get coveModalScrim => scrim.withValues(alpha: 0.32);

  /// iOS 27 的 alert 背后变暗程度。
  Color get coveAlertScrim =>
      scrim.withValues(alpha: brightness == Brightness.dark ? 0.48 : 0.2);

  /// 分隔线统一半透明 hairline(onSurface @ 14%):任何表面、亮暗模式
  /// 对比度一致;outlineVariant 在暗色页面上对比度是亮色的两倍且带 seed 色相。
  Color get coveHairline => onSurface.withValues(alpha: 0.14);
}

extension CoveColorTone on Color {
  double get coveTone => Hct.fromInt(toARGB32()).tone;

  Color coveShiftTone(double delta) {
    final hct = Hct.fromInt(toARGB32());
    return Color(
      Hct.from(
        hct.hue,
        hct.chroma,
        clampDouble(hct.tone + delta, 0, 100),
      ).toInt(),
    );
  }
}
