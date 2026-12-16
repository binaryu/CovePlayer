import 'package:flutter/material.dart';

/// Shared layout and geometry tokens for the Cove interface.
///
/// These values describe the visual rhythm of the product rather than a
/// particular Material component, so pages can reuse them without coupling to
/// a specific presentation widget.
abstract final class CoveDesign {
  static const double space4 = 4;
  static const double space8 = 8;
  static const double space10 = 10;
  static const double space12 = 12;
  static const double space16 = 16;
  static const double space20 = 20;
  static const double space24 = 24;
  static const double space32 = 32;

  static const EdgeInsets pagePadding = EdgeInsets.symmetric(
    horizontal: space20,
    vertical: space16,
  );
  static const EdgeInsets compactPagePadding = EdgeInsets.symmetric(
    horizontal: space16,
    vertical: space12,
  );
  static const EdgeInsets sectionHorizontalPadding = EdgeInsets.symmetric(
    horizontal: space20,
  );
  static const EdgeInsets dialogInsetPadding = EdgeInsets.symmetric(
    horizontal: space20,
    vertical: space24,
  );

  static const double compactSectionGap = space16;
  static const double sectionGap = space24;
  static const double largeSectionGap = space32;

  /// Maintains a 48dp minimum hit target across button variants.
  static const double controlHeight = 48;
  static const Size controlMinimumSize = Size(controlHeight, controlHeight);
  static const Size iconButtonMinimumSize = Size.square(controlHeight);
  static const double navigationBarHeight = 64;

  // Material 3 shape scale. Components select the smallest semantic shape
  // that fits their role instead of sharing one arbitrary radius.
  static const double shapeExtraSmall = 4;
  static const double shapeSmall = 8;
  static const double shapeMedium = 12;
  static const double shapeLarge = 16;
  static const double shapeExtraLarge = 28;

  static const double contentSurfaceRadius = shapeMedium;
  static const BorderRadius contentSurfaceBorderRadius = BorderRadius.all(
    Radius.circular(contentSurfaceRadius),
  );
  static const RoundedRectangleBorder contentSurfaceShape =
      RoundedRectangleBorder(borderRadius: contentSurfaceBorderRadius);

  static const double posterRadius = shapeSmall;
  static const BorderRadius posterBorderRadius = BorderRadius.all(
    Radius.circular(posterRadius),
  );

  static const double dialogRadius = shapeExtraLarge;
  static const BorderRadius dialogBorderRadius = BorderRadius.all(
    Radius.circular(dialogRadius),
  );
  static const RoundedRectangleBorder dialogShape = RoundedRectangleBorder(
    borderRadius: dialogBorderRadius,
  );
  static const double compactDialogMaxWidth = 400;
  static const BoxConstraints compactDialogConstraints = BoxConstraints(
    maxWidth: compactDialogMaxWidth,
  );

  static const double bottomSheetRadius = shapeExtraLarge;
  static const BorderRadius bottomSheetBorderRadius = BorderRadius.vertical(
    top: Radius.circular(bottomSheetRadius),
  );
  static const RoundedRectangleBorder bottomSheetShape = RoundedRectangleBorder(
    borderRadius: bottomSheetBorderRadius,
  );
}
