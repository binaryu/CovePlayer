import 'package:flutter/painting.dart';

/// 全 app 圆角取值,按组件最短边选择——同一半径在 64dp 高时是柔和卡片、
/// 24dp 时是 pill、400dp 时是方块,一个半径走天下是错误的一致性。
///
/// 所有圆角都是超椭圆([RoundedSuperellipseBorder]/`ClipRSuperellipse`),
/// 包括 pill:StadiumBorder 的圆帽与直边衔接处有曲率跳变,超椭圆全半径
/// 混掉它;方形时超椭圆恰好是圆。
abstract final class CoveCorner {
  static const double none = 0;
  static const double xs = 4;
  static const double sm = 8;
  static const double md = 16;
  static const double lg = 20;
  static const double xl = 24;
  static const double xxl = 28;

  /// iOS 27 UIAlertController 的角,比 sheet 更圆。
  static const double alert = 34;

  /// pill 与圆。超椭圆在方角趋近 0 时退化为圆,一个 token 兼用。
  static const double full = 1000;

  /// 取 ≤ 最短边 1/3 的最大 token。尺寸来自 LayoutBuilder 或随文字缩放时
  /// 必须用它。唯一刻意例外:全宽物(列表行、分组行)宽而矮,角得比高度
  /// 暗示的大才读得成卡,固定用 [xl] 不走 fit。[alert]/[full] 不参与 fit。
  static double fit(double shortestSide) {
    final limit = shortestSide / 3;
    if (limit >= xxl) return xxl;
    if (limit >= xl) return xl;
    if (limit >= lg) return lg;
    if (limit >= md) return md;
    if (limit >= sm) return sm;
    if (limit >= xs) return xs;
    return none;
  }
}

/// 同心嵌套圆角是派生的不是 token:外角 = 内角 + 内边距。
/// 为单个组件往 [CoveCorner] 加值是 scale 失控的开始;真装不下的,在组件
/// 文件内命名一个值。
double coveNestedCorner(double innerCorner, double inset) =>
    innerCorner + inset;

abstract final class CoveRadius {
  static const BorderRadius none = BorderRadius.zero;
  static const BorderRadius xs = BorderRadius.all(Radius.circular(CoveCorner.xs));
  static const BorderRadius sm = BorderRadius.all(Radius.circular(CoveCorner.sm));
  static const BorderRadius md = BorderRadius.all(Radius.circular(CoveCorner.md));
  static const BorderRadius lg = BorderRadius.all(Radius.circular(CoveCorner.lg));
  static const BorderRadius xl = BorderRadius.all(Radius.circular(CoveCorner.xl));
  static const BorderRadius xxl = BorderRadius.all(
    Radius.circular(CoveCorner.xxl),
  );
  static const BorderRadius full = BorderRadius.all(
    Radius.circular(CoveCorner.full),
  );

  static BorderRadius all(double corner) => BorderRadius.circular(corner);
  static BorderRadius top(double corner) =>
      BorderRadius.vertical(top: Radius.circular(corner));
  static BorderRadius vertical({double top = 0, double bottom = 0}) =>
      BorderRadius.vertical(top: Radius.circular(top), bottom: Radius.circular(bottom));
}

abstract final class CoveShape {
  static const RoundedSuperellipseBorder none = RoundedSuperellipseBorder();
  static const RoundedSuperellipseBorder xs = RoundedSuperellipseBorder(
    borderRadius: CoveRadius.xs,
  );
  static const RoundedSuperellipseBorder sm = RoundedSuperellipseBorder(
    borderRadius: CoveRadius.sm,
  );
  static const RoundedSuperellipseBorder md = RoundedSuperellipseBorder(
    borderRadius: CoveRadius.md,
  );
  static const RoundedSuperellipseBorder lg = RoundedSuperellipseBorder(
    borderRadius: CoveRadius.lg,
  );
  static const RoundedSuperellipseBorder xl = RoundedSuperellipseBorder(
    borderRadius: CoveRadius.xl,
  );
  static const RoundedSuperellipseBorder xxl = RoundedSuperellipseBorder(
    borderRadius: CoveRadius.xxl,
  );
  static const RoundedSuperellipseBorder full = RoundedSuperellipseBorder(
    borderRadius: CoveRadius.full,
  );

  static RoundedSuperellipseBorder all(double corner) =>
      RoundedSuperellipseBorder(borderRadius: CoveRadius.all(corner));
  static RoundedSuperellipseBorder top(double corner) =>
      RoundedSuperellipseBorder(borderRadius: CoveRadius.top(corner));
  static RoundedSuperellipseBorder vertical({
    double top = 0,
    double bottom = 0,
  }) => RoundedSuperellipseBorder(
    borderRadius: CoveRadius.vertical(top: top, bottom: bottom),
  );
  static RoundedSuperellipseBorder of(BorderRadius borderRadius) =>
      RoundedSuperellipseBorder(borderRadius: borderRadius);
}
