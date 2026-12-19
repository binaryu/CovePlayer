import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../player/platform_channel_contract.dart';
import 'platform_interactions.dart';

enum WindowsPlayerWindowMode { main, detached, pictureInPicture }

class WindowsOpenMediaAssociationStatus {
  const WindowsOpenMediaAssociationStatus({
    required this.fileTypesRegistered,
    required this.protocolRegistered,
  });

  final bool fileTypesRegistered;
  final bool protocolRegistered;

  bool get isRegistered => fileTypesRegistered && protocolRegistered;
  bool get isPartial => fileTypesRegistered != protocolRegistered;
}

extension on WindowsPlayerWindowMode {
  String get nativeName => switch (this) {
    WindowsPlayerWindowMode.main => 'main',
    WindowsPlayerWindowMode.detached => 'detached',
    WindowsPlayerWindowMode.pictureInPicture => 'pictureInPicture',
  };
}

/// Small Flutter-to-runner boundary for the Windows client chrome.
///
/// Keeping these commands in the app layer lets the title bar stay a normal
/// Flutter widget while the runner remains responsible for native window
/// placement and system commands.
abstract final class CoveWindowsWindowControls {
  static const _channel = MethodChannel(CovePlatformChannels.windowControl);

  static final ValueNotifier<bool> fullscreenState = ValueNotifier(false);
  static final ValueNotifier<bool> maximizedState = ValueNotifier(false);
  static final ValueNotifier<WindowsPlayerWindowMode> playerWindowMode =
      ValueNotifier(WindowsPlayerWindowMode.main);
  static final ValueNotifier<bool> playerWindowAlwaysOnTop = ValueNotifier(
    false,
  );
  static final ValueNotifier<String?> lastSystemMediaCommand = ValueNotifier(
    null,
  );
  static var _eventHandlerInstalled = false;
  static VoidCallback? _focusedContextMenu;
  static ValueChanged<String>? _systemMediaCommand;
  static VoidCallback? _playerWindowCloseRequested;
  static AsyncCallback? _openMediaRequestsChanged;
  static AsyncCallback? _preparePlayerForOpenMedia;

  static bool get _supported =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.windows ||
          defaultTargetPlatform == TargetPlatform.linux);

  static bool get supportsOpenMediaAssociations => isWindowsOnly;

  static bool get supportsCustomCaptionButtons => isWindowsOnly;

  static bool get supportsDetachedPlayerWindow => isWindowsOnly;

  static bool get supportsSecondaryDisplayBlackout => isWindowsOnly;

  static Future<void> setWindowTheme({required bool isDark}) {
    if (!isLinuxDesktop) return Future<void>.value();
    return _invokeWithArguments('setWindowTheme', isDark);
  }

  /// Keeps Flutter chrome in sync with F11/Esc handled by the native runner.
  static void initialize() {
    if (!_supported || _eventHandlerInstalled) return;
    _eventHandlerInstalled = true;
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'contextMenuRequested') {
        _focusedContextMenu?.call();
        return;
      }
      if (call.method == 'systemMediaCommand' && call.arguments is String) {
        final command = call.arguments as String;
        lastSystemMediaCommand.value = command;
        _systemMediaCommand?.call(command);
        return;
      }
      if (call.method == 'windowStateChanged' && call.arguments is bool) {
        final value = call.arguments as bool;
        if (maximizedState.value != value) maximizedState.value = value;
        return;
      }
      if (call.method == 'playerWindowModeChanged' && call.arguments is Map) {
        final arguments = call.arguments as Map;
        final mode = switch (arguments['mode']) {
          'detached' => WindowsPlayerWindowMode.detached,
          'pictureInPicture' => WindowsPlayerWindowMode.pictureInPicture,
          _ => WindowsPlayerWindowMode.main,
        };
        final alwaysOnTop = arguments['alwaysOnTop'] == true;
        if (playerWindowMode.value != mode) playerWindowMode.value = mode;
        if (playerWindowAlwaysOnTop.value != alwaysOnTop) {
          playerWindowAlwaysOnTop.value = alwaysOnTop;
        }
        return;
      }
      if (call.method == 'playerWindowCloseRequested') {
        _playerWindowCloseRequested?.call();
        return;
      }
      if (call.method == 'openMediaRequestsChanged') {
        await _openMediaRequestsChanged?.call();
        return;
      }
      if (call.method != 'fullscreenChanged' || call.arguments is! bool) {
        return;
      }
      final value = call.arguments as bool;
      if (fullscreenState.value != value) fullscreenState.value = value;
    });
  }

  static void registerFocusedContextMenu(VoidCallback callback) {
    if (!_supported) return;
    initialize();
    _focusedContextMenu = callback;
  }

  static void unregisterFocusedContextMenu(VoidCallback callback) {
    if (identical(_focusedContextMenu, callback)) {
      _focusedContextMenu = null;
    }
  }

  static void registerSystemMediaCommand(ValueChanged<String> callback) {
    if (!_supported) return;
    initialize();
    _systemMediaCommand = callback;
    unawaited(_setSystemMediaCommandEnabled(true));
  }

  static void unregisterSystemMediaCommand(ValueChanged<String> callback) {
    if (identical(_systemMediaCommand, callback)) {
      _systemMediaCommand = null;
      unawaited(_setSystemMediaCommandEnabled(false));
    }
  }

  static void registerPlayerWindowCloseRequested(VoidCallback callback) {
    if (!_supported) return;
    initialize();
    _playerWindowCloseRequested = callback;
  }

  static void unregisterPlayerWindowCloseRequested(VoidCallback callback) {
    if (identical(_playerWindowCloseRequested, callback)) {
      _playerWindowCloseRequested = null;
    }
  }

  static void registerOpenMediaRequestsChanged(AsyncCallback callback) {
    if (!_supported) return;
    initialize();
    _openMediaRequestsChanged = callback;
  }

  static void unregisterOpenMediaRequestsChanged(AsyncCallback callback) {
    if (identical(_openMediaRequestsChanged, callback)) {
      _openMediaRequestsChanged = null;
    }
  }

  static void registerPlayerOpenMediaExit(AsyncCallback callback) {
    if (!_supported) return;
    _preparePlayerForOpenMedia = callback;
  }

  static void unregisterPlayerOpenMediaExit(AsyncCallback callback) {
    if (identical(_preparePlayerForOpenMedia, callback)) {
      _preparePlayerForOpenMedia = null;
    }
  }

  static Future<void> preparePlayerForOpenMedia() async {
    if (!_supported) return;
    await _preparePlayerForOpenMedia?.call();
  }

  static Future<List<String>> takePendingOpenRequests() async {
    if (!_supported) return const [];
    initialize();
    try {
      final values = await _channel.invokeListMethod<Object?>(
        'takePendingOpenRequests',
      );
      return values
              ?.whereType<String>()
              .where((value) => value.isNotEmpty && value.length <= 32768)
              .toList(growable: false) ??
          const [];
    } on MissingPluginException {
      return const [];
    } on PlatformException {
      return const [];
    }
  }

  static Future<WindowsOpenMediaAssociationStatus>
  openMediaAssociationStatus() async {
    if (!_supported) {
      return const WindowsOpenMediaAssociationStatus(
        fileTypesRegistered: false,
        protocolRegistered: false,
      );
    }
    initialize();
    try {
      final values = await _channel.invokeMapMethod<Object?, Object?>(
        'getOpenMediaAssociationStatus',
      );
      return WindowsOpenMediaAssociationStatus(
        fileTypesRegistered: values?['fileTypesRegistered'] == true,
        protocolRegistered: values?['protocolRegistered'] == true,
      );
    } on MissingPluginException {
      return const WindowsOpenMediaAssociationStatus(
        fileTypesRegistered: false,
        protocolRegistered: false,
      );
    } on PlatformException {
      return const WindowsOpenMediaAssociationStatus(
        fileTypesRegistered: false,
        protocolRegistered: false,
      );
    }
  }

  static Future<bool> registerOpenMediaAssociations() =>
      _invokeBoolean('registerOpenMediaAssociations');

  static Future<bool> unregisterOpenMediaAssociations() =>
      _invokeBoolean('unregisterOpenMediaAssociations');

  static Future<bool> setFullscreen(bool enabled) async {
    if (!_supported) return false;
    initialize();
    try {
      final succeeded =
          await _channel.invokeMethod<bool>('setFullscreen', enabled) ?? false;
      if (succeeded && fullscreenState.value != enabled) {
        fullscreenState.value = enabled;
      }
      return fullscreenState.value;
    } on MissingPluginException {
      return fullscreenState.value;
    } on PlatformException {
      return fullscreenState.value;
    }
  }

  static Future<bool> setPlayerWindowMode(WindowsPlayerWindowMode mode) async {
    if (!_supported) return false;
    initialize();
    try {
      final changed =
          await _channel.invokeMethod<bool>(
            'setPlayerWindowMode',
            mode.nativeName,
          ) ??
          false;
      if (changed && playerWindowMode.value != mode) {
        playerWindowMode.value = mode;
        final alwaysOnTop = switch (mode) {
          WindowsPlayerWindowMode.main => false,
          WindowsPlayerWindowMode.pictureInPicture => true,
          WindowsPlayerWindowMode.detached => playerWindowAlwaysOnTop.value,
        };
        if (playerWindowAlwaysOnTop.value != alwaysOnTop) {
          playerWindowAlwaysOnTop.value = alwaysOnTop;
        }
      }
      return changed;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  static Future<bool> setPlayerWindowAlwaysOnTop(bool enabled) async {
    if (!_supported) return false;
    initialize();
    try {
      final changed =
          await _channel.invokeMethod<bool>(
            'setPlayerWindowAlwaysOnTop',
            enabled,
          ) ??
          false;
      if (changed && playerWindowAlwaysOnTop.value != enabled) {
        playerWindowAlwaysOnTop.value = enabled;
      }
      return changed;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  static Future<bool> setDimSecondaryDisplays(bool enabled) async {
    if (!_supported) return false;
    initialize();
    try {
      return await _channel.invokeMethod<bool>(
            'setDimSecondaryDisplays',
            enabled,
          ) ??
          false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  static Future<bool> setTaskbarPlaybackState({
    required bool visible,
    required bool playing,
    required bool hasPrevious,
    required bool hasNext,
  }) async {
    if (!_supported) return false;
    initialize();
    try {
      return await _channel.invokeMethod<bool>('setTaskbarPlaybackState', {
            'visible': visible,
            'playing': playing,
            'hasPrevious': hasPrevious,
            'hasNext': hasNext,
          }) ??
          false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  static Future<void> startDrag() => _invoke('startDrag');

  static Future<void> minimize() => _invoke('minimize');

  static Future<void> toggleMaximize() => _invoke('toggleMaximize');

  static Future<void> close() => _invoke('close');

  static Future<void> _invoke(String method) async {
    await _invokeWithArguments(method);
  }

  static Future<void> _setSystemMediaCommandEnabled(bool enabled) =>
      _invokeWithArguments('setSystemMediaCommandEnabled', enabled);

  static Future<void> _invokeWithArguments(
    String method, [
    Object? arguments,
  ]) async {
    if (!_supported) return;
    initialize();
    try {
      await _channel.invokeMethod<void>(method, arguments);
    } on MissingPluginException {
      // The channel is intentionally a no-op on non-Windows test targets.
    } on PlatformException {
      // Window commands are best effort; the Flutter shell remains usable.
    }
  }

  static Future<bool> _invokeBoolean(String method) async {
    if (!_supported) return false;
    initialize();
    try {
      return await _channel.invokeMethod<bool>(method) ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }
}
