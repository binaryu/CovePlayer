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

/// True only when running natively on Microsoft Windows.
bool get isWindowsOnly =>
    !kIsWeb && defaultTargetPlatform == TargetPlatform.windows;

/// True only when running natively on Linux desktop.
bool get isLinuxDesktop =>
    !kIsWeb && defaultTargetPlatform == TargetPlatform.linux;

/// True for desktop shells sharing the modern sidebar + cinema layout.
bool get isDesktopShell => isWindowsOnly || isLinuxDesktop;

/// Shared desktop shell flag (Windows + Linux). Use [isWindowsOnly] for
/// Win32-specific APIs such as custom caption buttons, external mpv handoff,
/// taskbar thumbnails, or file associations.
bool get isWindowsDesktop => isDesktopShell;
