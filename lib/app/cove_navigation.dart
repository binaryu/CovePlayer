import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:fluent_ui/fluent_ui.dart' as fluent;

import '../core/storage/app_preferences.dart';
import 'cove_design.dart';
import 'cove_design_system.dart';
import 'cove_fluent.dart';
import 'cove_localizations.dart';
import 'cove_motion.dart';
import 'cove_windows_command_palette.dart';
import 'device_layout.dart';
import 'platform_interactions.dart';
import 'windows_window_controls.dart';

part 'cove_navigation_models.dart';
part 'cove_navigation_windows.dart';
part 'cove_navigation_mobile_shell.dart';

const _floatingNavigationPreferredItemWidth = 80.0;
const _floatingNavigationMinimumItemWidth = CoveDesign.controlHeight;
const _floatingNavigationSurfaceInset = 4.0;
const _floatingNavigationPreferredHorizontalInset = CoveDesign.space16;
const _floatingNavigationMinimumHorizontalInset = CoveDesign.space8;
const _floatingNavigationIconSize = 22.0;
const _floatingNavigationIconSlotHeight = 28.0;
const _floatingNavigationLabelGap = 2.0;
const _floatingNavigationVerticalPadding = 8.0;
const _floatingNavigationBaseHeight = 60.0;
const _floatingNavigationIndicatorHeight = 52.0;
const _floatingNavigationMinimumIndicatorWidth = 34.0;
const _floatingNavigationMaximumIndicatorWidth = 84.0;
const _floatingNavigationIndicatorHorizontalInset = 2.0;
const _floatingNavigationLabelHorizontalInset = CoveDesign.space8;

enum _CoveFloatingLabelVisibility { all, selectedOnly }

/// Resolves a fixed geometry for the complete bar before any destination is
/// built. Selection is therefore a visual transition, never a row relayout.
class _CoveFloatingNavigationLayout {
  const _CoveFloatingNavigationLayout({
    required this.surfaceWidth,
    required this.itemWidth,
    required this.horizontalInset,
    required this.labelVisibility,
    required this.labelLineCount,
  });

  final double surfaceWidth;
  final double itemWidth;
  final double horizontalInset;
  final _CoveFloatingLabelVisibility labelVisibility;
  final int labelLineCount;

  static _CoveFloatingNavigationLayout resolve(
    BuildContext context,
    List<CoveNavigationDestination> destinations,
    double availableWidth,
  ) {
    final count = destinations.length;
    final labelStyle =
        Theme.of(context).textTheme.labelSmall ??
        const TextStyle(fontSize: 12, height: 1.3);
    final maxLabelWidth = _maxLabelWidth(
      destinations,
      labelStyle,
      MediaQuery.textScalerOf(context),
      Directionality.of(context),
    );
    final horizontalInset = _resolveHorizontalInset(availableWidth, count);
    final availableSurfaceWidth = math.max(
      0.0,
      availableWidth - horizontalInset * 2,
    );
    final availableItemsWidth = math.max(
      0.0,
      availableSurfaceWidth - _floatingNavigationSurfaceInset * 2,
    );
    final idealItemWidth = math.max(
      _floatingNavigationPreferredItemWidth,
      maxLabelWidth + _floatingNavigationLabelHorizontalInset * 2,
    );
    final itemWidth = math.min(idealItemWidth, availableItemsWidth / count);
    final labelVisibility =
        maxLabelWidth + _floatingNavigationLabelHorizontalInset * 2 <= itemWidth
        ? _CoveFloatingLabelVisibility.all
        : _CoveFloatingLabelVisibility.selectedOnly;

    return _CoveFloatingNavigationLayout(
      surfaceWidth: itemWidth * count + _floatingNavigationSurfaceInset * 2,
      itemWidth: itemWidth,
      horizontalInset: horizontalInset,
      labelVisibility: labelVisibility,
      // Reserve two lines whenever a selected label might need to wrap. The
      // bar height consequently remains stable while moving between tabs.
      labelLineCount: labelVisibility == _CoveFloatingLabelVisibility.all
          ? 1
          : 2,
    );
  }

  static double _resolveHorizontalInset(double availableWidth, int count) {
    final minimumSurfaceWidth =
        count * _floatingNavigationMinimumItemWidth +
        _floatingNavigationSurfaceInset * 2;
    if (availableWidth >=
        minimumSurfaceWidth + _floatingNavigationPreferredHorizontalInset * 2) {
      return _floatingNavigationPreferredHorizontalInset;
    }
    if (availableWidth >=
        minimumSurfaceWidth + _floatingNavigationMinimumHorizontalInset * 2) {
      return _floatingNavigationMinimumHorizontalInset;
    }
    return 0;
  }

  static double _maxLabelWidth(
    List<CoveNavigationDestination> destinations,
    TextStyle style,
    TextScaler textScaler,
    TextDirection textDirection,
  ) {
    var width = 0.0;
    for (final destination in destinations) {
      final painter = TextPainter(
        text: TextSpan(text: destination.label, style: style),
        textDirection: textDirection,
        textScaler: textScaler,
        maxLines: 1,
      )..layout();
      width = math.max(width, painter.width);
    }
    return width;
  }
}

class _CoveFloatingNavigationMetrics {
  const _CoveFloatingNavigationMetrics({
    required this.layout,
    required this.navigationHeight,
    required this.outerExtent,
  });

  final _CoveFloatingNavigationLayout layout;
  final double navigationHeight;
  final double outerExtent;

  static _CoveFloatingNavigationMetrics resolve(
    BuildContext context,
    List<CoveNavigationDestination> destinations,
    double availableWidth,
  ) {
    final layout = _CoveFloatingNavigationLayout.resolve(
      context,
      destinations,
      availableWidth,
    );
    final navigationHeight = _floatingNavigationHeight(
      context,
      layout.labelLineCount,
    );
    return _CoveFloatingNavigationMetrics(
      layout: layout,
      navigationHeight: navigationHeight,
      outerExtent:
          8 +
          navigationHeight +
          math.max(MediaQuery.paddingOf(context).bottom, 14),
    );
  }
}

double _floatingNavigationHeight(BuildContext context, int labelLineCount) =>
    math.max(
      _floatingNavigationBaseHeight,
      _floatingNavigationIconSlotHeight +
          _floatingNavigationLabelGap +
          _floatingNavigationLabelHeight(context, labelLineCount) +
          _floatingNavigationVerticalPadding,
    );

double _floatingNavigationLabelHeight(BuildContext context, int lineCount) {
  final labelStyle = Theme.of(context).textTheme.labelSmall;
  final fontSize = labelStyle?.fontSize ?? 12;
  final lineHeight = fontSize * (labelStyle?.height ?? 1.35);
  final scaledLabelHeight = MediaQuery.textScalerOf(context).scale(lineHeight);
  return scaledLabelHeight * lineCount;
}

/// Keeps every root tab mounted while giving the newly selected tab a small,
/// non-destructive transition.
class CoveTabStage extends StatelessWidget {
  const CoveTabStage({
    super.key,
    required this.selectedIndex,
    required this.children,
  });

  final int selectedIndex;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    // The compact root layout prioritizes reliable immediate content changes;
    // routes and the navigation indicator still carry the selected motion.
    if (!CoveMotion.shouldAnimate(context) ||
        MediaQuery.sizeOf(context).width < 720) {
      return IndexedStack(
        index: selectedIndex,
        sizing: StackFit.expand,
        children: [
          for (var index = 0; index < children.length; index++)
            ExcludeFocus(
              excluding: index != selectedIndex,
              child: TickerMode(
                enabled: index == selectedIndex,
                child: children[index],
              ),
            ),
        ],
      );
    }
    final duration = CoveMotion.duration(
      context,
      standard: const Duration(milliseconds: 240),
      reduced: const Duration(milliseconds: 130),
    );
    return ClipRect(
      child: Stack(
        fit: StackFit.expand,
        children: [
          for (var index = 0; index < children.length; index++)
            _CoveTabStageItem(
              selected: index == selectedIndex,
              duration: duration,
              child: children[index],
            ),
        ],
      ),
    );
  }
}

class _CoveTabStageItem extends StatelessWidget {
  const _CoveTabStageItem({
    required this.selected,
    required this.duration,
    required this.child,
  });

  final bool selected;
  final Duration duration;
  final Widget child;

  @override
  Widget build(BuildContext context) => ExcludeFocus(
    excluding: !selected,
    child: IgnorePointer(
      ignoring: !selected,
      child: ExcludeSemantics(
        excluding: !selected,
        child: AnimatedOpacity(
          opacity: selected ? 1 : 0,
          duration: duration,
          curve: Curves.easeOutCubic,
          child: AnimatedSlide(
            offset: selected ? Offset.zero : const Offset(0, -.018),
            duration: duration,
            curve: Curves.easeOutCubic,
            child: TickerMode(enabled: selected, child: child),
          ),
        ),
      ),
    ),
  );
}
