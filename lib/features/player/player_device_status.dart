import 'package:flutter/services.dart';

import '../../player/platform_channel_contract.dart';

class PlayerDeviceStatus {
  const PlayerDeviceStatus({
    this.batteryPercent,
    this.isCharging = false,
    this.receiveBytesPerSecond,
    this.networkType = PlayerNetworkType.other,
  });

  final int? batteryPercent;
  final bool isCharging;
  final int? receiveBytesPerSecond;
  final PlayerNetworkType networkType;

  factory PlayerDeviceStatus.fromMap(Map<Object?, Object?> value) =>
      PlayerDeviceStatus(
        batteryPercent: (value['batteryPercent'] as num?)?.toInt(),
        isCharging: value['isCharging'] as bool? ?? false,
        receiveBytesPerSecond: (value['receiveBytesPerSecond'] as num?)
            ?.toInt(),
        networkType: PlayerNetworkType.fromWireValue(
          value['networkType'] as String?,
        ),
      );
}

enum PlayerNetworkType {
  wifi,
  cellular,
  other;

  static PlayerNetworkType fromWireValue(String? value) => switch (value) {
    'wifi' => wifi,
    'cellular' => cellular,
    _ => other,
  };
}

class PlayerDeviceStatusReader {
  PlayerDeviceStatusReader._();

  static const _channel = MethodChannel(
    CovePlatformChannels.playerDeviceStatus,
  );

  static Future<PlayerDeviceStatus> read() async {
    try {
      final value = await _channel.invokeMethod<Map<Object?, Object?>>('read');
      return value == null
          ? const PlayerDeviceStatus()
          : PlayerDeviceStatus.fromMap(value);
    } on MissingPluginException {
      return const PlayerDeviceStatus();
    } on PlatformException {
      return const PlayerDeviceStatus();
    }
  }
}
