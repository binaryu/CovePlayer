import 'package:flutter/foundation.dart';

/// Whether pointer secondary-click affordances are expected by the host OS.
bool get supportsDesktopPointerInteractions =>
    !kIsWeb &&
    switch (defaultTargetPlatform) {
      TargetPlatform.windows ||
      TargetPlatform.macOS ||
      TargetPlatform.linux => true,
      _ => false,
    };

bool get isWindowsDesktop =>
    !kIsWeb && defaultTargetPlatform == TargetPlatform.windows;
