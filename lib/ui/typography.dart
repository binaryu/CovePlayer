import 'package:flutter/material.dart';

/// Apple iOS Dynamic Type 默认字阶(一 dp 一 pt),加两档 iOS 没有的:
/// [display] 给仪表大数字,[pageTitle] 给 app bar。
///
/// 字号只从这套 token 取,禁裸 fontSize/fontWeight;字重只有 regular 与
/// emphasized 两档,没有中间态。颜色不由字阶携带——标题和数值用
/// onSurface,标签/次要用 onSurfaceVariant,由调用处主题解析。
enum CoveTextStyle {
  display(40, 44, emphasizedWeight: FontWeight.w700),
  largeTitle(34, 41, emphasizedWeight: FontWeight.w700),
  title1(28, 34, emphasizedWeight: FontWeight.w700),
  pageTitle(24, 30, weight: FontWeight.w600, emphasizedWeight: FontWeight.w700),
  title2(22, 28, emphasizedWeight: FontWeight.w700),
  title3(20, 25),
  headline(17, 22, weight: FontWeight.w600),
  body(17, 22),
  callout(16, 21),
  subheadline(15, 20),
  footnote(13, 18),
  caption1(12, 16),
  caption2(11, 13);

  const CoveTextStyle(
    this.size,
    this.leading, {
    this.weight = FontWeight.w400,
    this.emphasizedWeight = FontWeight.w600,
  });

  final double size;
  final double leading;
  final FontWeight weight;
  final FontWeight emphasizedWeight;

  TextStyle of(BuildContext context, {bool emphasized = false}) =>
      _apply(_slotOf(Theme.of(context).textTheme)!, emphasized: emphasized);

  /// 专为标记形状而设的文字,比如图标里的字母——不属于字阶,不给调用点
  /// 当作通用字号用。
  static TextStyle custom(
    BuildContext context, {
    required double size,
    required double leading,
    FontWeight weight = FontWeight.w400,
  }) {
    final textTheme = Theme.of(context).textTheme;
    final base = size < title3.size
        ? textTheme.bodyLarge!
        : textTheme.titleLarge!;
    return base.copyWith(
      fontSize: size,
      height: leading / size,
      fontWeight: weight,
      letterSpacing: 0,
    );
  }

  // 槽位映射经 Material 的 Typography 取家族/字距基础:大字号槽位
  // (headlineLarge 以上)用 display 家族,20dp 以下切换到 text 家族。
  TextStyle? _slotOf(TextTheme theme) => switch (this) {
    CoveTextStyle.display ||
    CoveTextStyle.largeTitle => theme.headlineLarge,
    CoveTextStyle.title1 => theme.headlineMedium,
    CoveTextStyle.pageTitle ||
    CoveTextStyle.title2 => theme.headlineSmall,
    CoveTextStyle.title3 => theme.titleLarge,
    CoveTextStyle.headline => theme.titleMedium,
    CoveTextStyle.body ||
    CoveTextStyle.callout => theme.bodyLarge,
    CoveTextStyle.subheadline => theme.bodyMedium,
    CoveTextStyle.footnote => theme.bodySmall,
    CoveTextStyle.caption1 => theme.labelMedium,
    CoveTextStyle.caption2 => theme.labelSmall,
  };

  TextStyle _apply(TextStyle base, {required bool emphasized}) => base.copyWith(
    fontSize: size,
    height: leading / size,
    fontWeight: emphasized ? emphasizedWeight : weight,
    letterSpacing: 0,
  );
}

/// 把 Material TextTheme 槽位映射到 Cove 字阶,供主题装配一次性注入;
/// 注入后 app 代码不直接读 TextTheme,Material 组件也吃到这套字阶。
TextTheme coveTextTheme(TextTheme theme) => theme.copyWith(
  displayLarge: _override(theme.displayLarge, CoveTextStyle.largeTitle),
  displayMedium: _override(theme.displayMedium, CoveTextStyle.largeTitle),
  displaySmall: _override(theme.displaySmall, CoveTextStyle.largeTitle),
  headlineLarge: _override(theme.headlineLarge, CoveTextStyle.largeTitle),
  headlineMedium: _override(theme.headlineMedium, CoveTextStyle.title1),
  headlineSmall: _override(theme.headlineSmall, CoveTextStyle.title2),
  titleLarge: _override(theme.titleLarge, CoveTextStyle.title3),
  titleMedium: _override(theme.titleMedium, CoveTextStyle.headline),
  titleSmall: _override(
    theme.titleSmall,
    CoveTextStyle.subheadline,
    emphasized: true,
  ),
  bodyLarge: _override(theme.bodyLarge, CoveTextStyle.body),
  bodyMedium: _override(theme.bodyMedium, CoveTextStyle.subheadline),
  bodySmall: _override(theme.bodySmall, CoveTextStyle.footnote),
  labelLarge: _override(theme.labelLarge, CoveTextStyle.subheadline, emphasized: true),
  labelMedium: _override(theme.labelMedium, CoveTextStyle.caption1, emphasized: true),
  labelSmall: _override(theme.labelSmall, CoveTextStyle.caption2, emphasized: true),
);

TextStyle? _override(
  TextStyle? base,
  CoveTextStyle style, {
  bool emphasized = false,
}) =>
    base == null
        ? null
        : style._apply(base, emphasized: emphasized);
