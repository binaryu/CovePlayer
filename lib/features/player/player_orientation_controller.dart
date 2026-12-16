import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../../core/storage/app_preferences.dart';
import '../../player/platform_channel_contract.dart';

enum PlayerScreenOrientation { landscape, portrait }

/// Platform boundary for the small amount of Android orientation policy that
/// cannot be inferred reliably from Flutter's current layout orientation.
abstract interface class PlayerOrientationPlatform {
  Future<bool> isAutoRotateEnabled();

  Future<void> setSensorLandscapeOrientation();

  Future<void> restoreBrowseOrientation();

  Future<void> setPreferredOrientations(List<DeviceOrientation> orientations);

  Future<void> setEnabledSystemUIMode(SystemUiMode mode);
}

class SystemPlayerOrientationPlatform implements PlayerOrientationPlatform {
  const SystemPlayerOrientationPlatform();

  static const _channel = MethodChannel(CovePlatformChannels.deviceOrientation);

  @override
  Future<bool> isAutoRotateEnabled() async {
    if (defaultTargetPlatform != TargetPlatform.android) return false;
    try {
      return await _channel.invokeMethod<bool>('isAutoRotateEnabled') ?? false;
    } on PlatformException {
      // An unavailable native implementation must never make the app force an
      // orientation that the user may have locked at system level.
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  @override
  Future<void> setSensorLandscapeOrientation() async {
    if (defaultTargetPlatform != TargetPlatform.android) return;
    try {
      await _channel.invokeMethod<void>('setSensorLandscapeOrientation');
    } on PlatformException {
      await setPreferredOrientations(const [
        DeviceOrientation.landscapeLeft,
        DeviceOrientation.landscapeRight,
      ]);
    } on MissingPluginException {
      await setPreferredOrientations(const [
        DeviceOrientation.landscapeLeft,
        DeviceOrientation.landscapeRight,
      ]);
    }
  }

  @override
  Future<void> restoreBrowseOrientation() async {
    if (defaultTargetPlatform != TargetPlatform.android) return;
    try {
      await _channel.invokeMethod<void>('restoreBrowseOrientation');
    } on PlatformException {
      await setPreferredOrientations(const []);
    } on MissingPluginException {
      await setPreferredOrientations(const []);
    }
  }

  @override
  Future<void> setPreferredOrientations(List<DeviceOrientation> orientations) =>
      SystemChrome.setPreferredOrientations(orientations);

  @override
  Future<void> setEnabledSystemUIMode(SystemUiMode mode) =>
      SystemChrome.setEnabledSystemUIMode(mode);
}

/// Coordinates player orientation and system bars without racing platform
/// channel calls during a quick player open, settings change, or dismiss.
///
/// The player owns its playback orientation. Android's system rotation lock is
/// intentionally not allowed to force a portrait player surface; both
/// landscape sensors remain available while the player is open.
class PlayerOrientationController {
  PlayerOrientationController({
    PlayerOrientationPlatform? platform,
    bool? isAndroid,
  }) : _platform = platform ?? const SystemPlayerOrientationPlatform(),
       _isAndroid =
           isAndroid ?? defaultTargetPlatform == TargetPlatform.android;

  static const _landscapeOrientations = <DeviceOrientation>[
    DeviceOrientation.landscapeLeft,
    DeviceOrientation.landscapeRight,
  ];
  static const _portraitOrientations = <DeviceOrientation>[
    DeviceOrientation.portraitUp,
    DeviceOrientation.portraitDown,
  ];
  final PlayerOrientationPlatform _platform;
  final bool _isAndroid;
  Future<void> _operations = Future<void>.value();
  bool _disposed = false;
  bool _landscapeLocked = false;
  PlayerScreenOrientation? _manualOrientation;
  PlayerDefaultOrientation _defaultOrientation =
      PlayerDefaultOrientation.sensorLandscape;

  bool get landscapeLocked => _landscapeLocked;

  PlayerDefaultOrientation get defaultOrientation => _defaultOrientation;

  /// Enters the immersive player surface using the current orientation policy.
  Future<void> enter() => _enqueue(() async {
    if (!_isAndroid || _disposed) return;
    await _applyOrientationPolicy();
    if (_disposed) return;
    await _platform.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  });

  Future<void> setDefaultOrientation(
    PlayerDefaultOrientation orientation, {
    int? videoWidth,
    int? videoHeight,
  }) {
    _defaultOrientation = orientation;
    return _enqueue(() async {
      if (!_isAndroid ||
          _disposed ||
          _landscapeLocked ||
          _manualOrientation != null) {
        return;
      }
      await _applyOrientationPolicy(
        videoWidth: videoWidth,
        videoHeight: videoHeight,
      );
    });
  }

  /// Refreshes the automatic policy after returning from system UI, where the
  /// user may have changed Android's rotation lock.
  Future<void> refreshAutomaticOrientation() => _enqueue(() async {
    if (!_isAndroid ||
        _disposed ||
        _landscapeLocked ||
        _manualOrientation != null) {
      return;
    }
    await _applyOrientationPolicy();
  });

  /// Applies a direction selected from the in-player menu for this session.
  /// The selected direction remains in effect until the player is dismissed
  /// or the user explicitly changes the direction again.
  Future<void> setScreenOrientation(PlayerScreenOrientation orientation) {
    _manualOrientation = orientation;
    _landscapeLocked = false;
    return _enqueue(() async {
      if (!_isAndroid || _disposed) return;
      await _applyOrientationPolicy();
    });
  }

  Future<void> setLandscapeLocked(bool value) {
    _landscapeLocked = value;
    _manualOrientation = null;
    return _enqueue(() async {
      if (!_isAndroid || _disposed) return;
      if (value) {
        await _platform.setSensorLandscapeOrientation();
      } else {
        await _applyOrientationPolicy();
      }
    });
  }

  /// Queues restoration after all prior operations. Calls already queued by
  /// the widget become no-ops once disposal begins, so a late enter request
  /// cannot put the dismissed player back into landscape.
  Future<void> dispose() {
    if (_disposed) return _operations;
    _disposed = true;
    return _enqueue(() async {
      if (!_isAndroid) return;
      await _platform.restoreBrowseOrientation();
      await _platform.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    });
  }

  Future<void> _applyOrientationPolicy({
    int? videoWidth,
    int? videoHeight,
  }) async {
    if (_landscapeLocked) {
      await _platform.setSensorLandscapeOrientation();
      return;
    }
    final manualOrientation = _manualOrientation;
    if (manualOrientation != null) {
      await _platform.setPreferredOrientations(
        manualOrientation == PlayerScreenOrientation.landscape
            ? _landscapeOrientations
            : _portraitOrientations,
      );
      return;
    }
    if (_disposed) return;
    if (_defaultOrientation == PlayerDefaultOrientation.sensorLandscape) {
      await _platform.setSensorLandscapeOrientation();
      return;
    }
    final orientations = switch (_defaultOrientation) {
      PlayerDefaultOrientation.landscape => const [
        DeviceOrientation.landscapeLeft,
      ],
      PlayerDefaultOrientation.sensorLandscape => _landscapeOrientations,
      PlayerDefaultOrientation.portrait => const [DeviceOrientation.portraitUp],
      PlayerDefaultOrientation.sensorPortrait => const [
        DeviceOrientation.portraitUp,
        DeviceOrientation.portraitDown,
      ],
      PlayerDefaultOrientation.sensor => DeviceOrientation.values,
      PlayerDefaultOrientation.video =>
        (videoWidth != null && videoHeight != null && videoHeight > videoWidth)
            ? const [DeviceOrientation.portraitUp]
            : const [DeviceOrientation.landscapeLeft],
    };
    await _platform.setPreferredOrientations(orientations);
  }

  Future<void> _enqueue(Future<void> Function() operation) {
    _operations = _operations
        .then<void>((_) => operation())
        .onError((Object _, StackTrace _) {});
    return _operations;
  }
}
