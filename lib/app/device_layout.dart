import 'package:flutter/material.dart';

import '../core/storage/app_preferences.dart';
import 'device_capabilities.dart';

abstract final class DeviceLayout {
  static bool isTv(BuildContext context) {
    final mediaQuery = MediaQuery.of(context);
    return DeviceCapabilities.isTelevision ||
        (mediaQuery.size.shortestSide >= 720 &&
            mediaQuery.navigationMode == NavigationMode.directional);
  }

  static bool useSidebar(
    BuildContext context, [
    AppNavigationMode navigationMode = AppNavigationMode.automatic,
  ]) {
    if (isTv(context)) return true;
    final supportsSidebar = isWideLayout(context);
    return switch (navigationMode) {
      AppNavigationMode.automatic => supportsSidebar,
      AppNavigationMode.bottomBar => false,
      AppNavigationMode.sideRail => supportsSidebar,
    };
  }

  /// Cupertino browsing changes from compact rails to adaptive grids at 600dp.
  static bool isMediumOrWiderLayout(BuildContext context) =>
      MediaQuery.sizeOf(context).width >= 600;

  /// Wide content stays useful even when navigation is intentionally bottom-aligned.
  static bool isWideLayout(BuildContext context) =>
      isTv(context) || MediaQuery.sizeOf(context).width >= 960;

  static int serverGridColumns(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    if (width >= 960) return 6;
    return 2;
  }
}
