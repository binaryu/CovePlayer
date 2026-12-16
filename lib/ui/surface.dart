import 'package:flutter/material.dart';

import 'color.dart';

/// 四级深度。每级取"比所坐表面深一级"的填充,由 [CoveSurfaceScope] 沿
/// widget 树自动传递——widget 永远不在调用点自己挑级别,判断"我在 sheet
/// 里所以换个颜色"是这类系统要消灭的 bug。
///
/// 亮色里 card 比 page 亮(surfaceBright),block 回落到 page 色,相对
/// 所坐的 card 是暗一级;暗色只向亮走且步距更大(6→15→21→27)——暗色里
/// 更暗的一步读起来像"洞"而不是"层"。inset 是地板,不允许第五级:
/// 需要第五级时,答案是减少容器嵌套。
enum CoveSurfaceLevel {
  page,
  card,
  block,
  inset;

  CoveSurfaceLevel get next => switch (this) {
    page => card,
    card => block,
    block || inset => inset,
  };

  /// 浮层(dialog、菜单、popup、dock、toast)取"floating 级":亮色=card、
  /// 暗色=block——暗色里阴影看不见,浮层必须比它盖住的卡片更亮才浮得起来。
  static CoveSurfaceLevel floatingOf(ColorScheme colorScheme) =>
      colorScheme.brightness == Brightness.dark ? block : card;

  Color colorOf(ColorScheme colorScheme) {
    final dark = colorScheme.brightness == Brightness.dark;
    return switch (this) {
      page => dark ? colorScheme.surface : colorScheme.surfaceContainer,
      card => dark ? colorScheme.surfaceContainer : colorScheme.surfaceBright,
      block =>
        dark ? colorScheme.surfaceContainerHigh : colorScheme.surfaceContainer,
      inset => colorScheme.surfaceContainerHighest,
    };
  }
}

class CoveSurfaceScope extends StatelessWidget {
  const CoveSurfaceScope({
    super.key,
    required this.level,
    required this.child,
  });

  final CoveSurfaceLevel level;
  final Widget child;

  static CoveSurfaceLevel? maybeOf(BuildContext context) => context
      .dependOnInheritedWidgetOfExactType<_CoveSurfaceLevelScope>()
      ?.level;

  static CoveSurfaceLevel of(BuildContext context) =>
      maybeOf(context) ?? CoveSurfaceLevel.page;

  @override
  Widget build(BuildContext context) =>
      _CoveSurfaceLevelScope(level: level, child: child);
}

class _CoveSurfaceLevelScope extends InheritedWidget {
  const _CoveSurfaceLevelScope({required this.level, required super.child});

  final CoveSurfaceLevel level;

  @override
  bool updateShouldNotify(_CoveSurfaceLevelScope oldWidget) =>
      level != oldWidget.level;
}

extension CoveSurfaceContext on BuildContext {
  CoveSurfaceLevel get coveSurfaceLevel => CoveSurfaceScope.of(this);

  /// 共享表面组件(卡片、行)用它读当前级别再"升起一级"。
  CoveSurfaceLevel get coveRaisedSurfaceLevel => coveSurfaceLevel.next;
}

extension CoveElevatedScheme on ColorScheme {
  /// 暗色下 sheet 整体上浮一级的 scheme:scrim 在暗色页面上几乎不显,
  /// 不上浮 sheet 与被盖物糊成一片。上浮意味着 sheet 的 page 取它盖住的
  /// 卡片的 tone,卡片取 block 的 tone;inset 是地板,只按自身步距同步抬。
  /// 亮色保持原级。
  ColorScheme get coveElevated {
    if (brightness != Brightness.dark) {
      return this;
    }
    final lift = surfaceContainer.coveTone - surface.coveTone;
    Color raise(Color color) => color.coveShiftTone(lift);
    return copyWith(
      surface: surfaceContainer,
      surfaceDim: raise(surfaceDim),
      surfaceBright: raise(surfaceBright),
      surfaceContainerLowest: raise(surfaceContainerLowest),
      surfaceContainerLow: raise(surfaceContainerLow),
      surfaceContainer: surfaceContainerHigh,
      surfaceContainerHigh: surfaceContainerHighest,
      surfaceContainerHighest: surfaceContainerHighest.coveShiftTone(
        surfaceContainerHighest.coveTone - surfaceContainerHigh.coveTone,
      ),
    );
  }
}

/// 暗色 sheet 的包装:把子树的 ColorScheme 换成上浮一级的版本,页面和
/// sheet 里同一个卡片组件因此长一样的层次。亮色下是透明包装。
///
/// 页面/弹层开在来源 context 的 navigator 上,所以 sheet 的 route 内容
/// 需要显式包一层;`Theme.of(context).elevated` 读取的是包装后的 scheme。
class CoveElevatedSurfaceTheme extends StatelessWidget {
  const CoveElevatedSurfaceTheme({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Theme(
      data: Theme.of(context).copyWith(colorScheme: scheme.coveElevated),
      child: child,
    );
  }
}
