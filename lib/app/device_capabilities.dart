import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

enum DevicePerformanceTier { standard, reduced }

abstract final class DeviceCapabilities {
  static const _channel = MethodChannel('cove_player/device_capabilities');
  static const _reducedMemoryThresholdBytes = 1152 * 1024 * 1024;

  static bool _isTelevision = false;
  static DevicePerformanceTier _performanceTier =
      DevicePerformanceTier.standard;
  static Set<String> _videoCodecs = const {};
  static Set<String> _audioCodecs = const {};

  static bool get isTelevision => _isTelevision;
  static DevicePerformanceTier get performanceTier => _performanceTier;
  static bool get prefersReducedEffects =>
      _performanceTier == DevicePerformanceTier.reduced;
  static Set<String> get videoCodecs => _videoCodecs;
  static Set<String> get audioCodecs => _audioCodecs;

  static Future<void> initialize() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    try {
      _isTelevision =
          await _channel.invokeMethod<bool>('isTelevision') ?? false;
      final memory = await _channel.invokeMapMethod<String, dynamic>(
        'memoryInfo',
      );
      final isLowRamDevice = memory?['isLowRamDevice'] == true;
      final totalMemoryBytes = memory?['totalMemoryBytes'];
      final hasReducedMemory =
          totalMemoryBytes is int &&
          totalMemoryBytes > 0 &&
          totalMemoryBytes < _reducedMemoryThresholdBytes;
      _performanceTier = isLowRamDevice || hasReducedMemory
          ? DevicePerformanceTier.reduced
          : DevicePerformanceTier.standard;
      final codecs = await _channel.invokeMapMethod<String, dynamic>(
        'mediaCodecs',
      );
      _videoCodecs = _codecSet(codecs?['video']);
      _audioCodecs = _codecSet(codecs?['audio']);
    } on PlatformException {
      _isTelevision = false;
      _performanceTier = DevicePerformanceTier.standard;
      _videoCodecs = const {};
      _audioCodecs = const {};
    } on MissingPluginException {
      _isTelevision = false;
      _performanceTier = DevicePerformanceTier.standard;
      _videoCodecs = const {};
      _audioCodecs = const {};
    }
  }

  static Future<void> setHighestRefreshRate(bool enabled) async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    await _channel.invokeMethod<void>('setHighestRefreshRate', {
      'enabled': enabled,
    });
  }

  static Set<String> _codecSet(Object? value) => value is List
      ? Set.unmodifiable(
          value
              .whereType<String>()
              .map((codec) => codec.trim().toLowerCase())
              .where((codec) => codec.isNotEmpty),
        )
      : const {};
}
