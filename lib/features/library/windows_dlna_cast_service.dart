import 'windows_dlna_cast_models.dart';
import 'windows_dlna_cast_service_stub.dart'
    if (dart.library.io) 'windows_dlna_cast_service_io.dart'
    as platform;

export 'windows_dlna_cast_models.dart';

abstract final class WindowsDlnaCastService {
  static Future<List<WindowsDlnaDevice>> discover() => platform.discover();

  static Future<void> play({
    required WindowsDlnaDevice device,
    required Uri source,
    required String title,
    String? subtitle,
    Duration startPosition = Duration.zero,
  }) => platform.play(
    device: device,
    source: source,
    title: title,
    subtitle: subtitle,
    startPosition: startPosition,
  );

  static Future<void> resume(WindowsDlnaDevice device) =>
      platform.resume(device);

  static Future<void> pause(WindowsDlnaDevice device) => platform.pause(device);

  static Future<void> stop(WindowsDlnaDevice device) => platform.stop(device);

  static Future<void> seek(WindowsDlnaDevice device, Duration position) =>
      platform.seek(device, position);

  static Future<void> setVolume(WindowsDlnaDevice device, int volume) =>
      platform.setVolume(device, volume);

  static Future<DlnaPlaybackStatus> status(WindowsDlnaDevice device) =>
      platform.status(device);
}
