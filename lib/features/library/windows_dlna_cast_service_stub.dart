import 'windows_dlna_cast_models.dart';

Future<List<WindowsDlnaDevice>> discover() async => const [];

Future<void> play({
  required WindowsDlnaDevice device,
  required Uri source,
  required String title,
  String? subtitle,
  Duration startPosition = Duration.zero,
}) async {
  throw UnsupportedError('DLNA casting is unavailable on this platform');
}

Future<void> resume(WindowsDlnaDevice device) async =>
    throw UnsupportedError('DLNA casting is unavailable on this platform');
Future<void> pause(WindowsDlnaDevice device) async =>
    throw UnsupportedError('DLNA casting is unavailable on this platform');
Future<void> stop(WindowsDlnaDevice device) async =>
    throw UnsupportedError('DLNA casting is unavailable on this platform');
Future<void> seek(WindowsDlnaDevice device, Duration position) async =>
    throw UnsupportedError('DLNA casting is unavailable on this platform');
Future<void> setVolume(WindowsDlnaDevice device, int volume) async =>
    throw UnsupportedError('DLNA casting is unavailable on this platform');
Future<DlnaPlaybackStatus> status(WindowsDlnaDevice device) async =>
    throw UnsupportedError('DLNA casting is unavailable on this platform');
