import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:media_kit/media_kit.dart';

import '../core/diagnostics/runtime_diagnostic_log.dart';
import '../core/storage/app_data_directory.dart';
import '../core/storage/app_preferences.dart';

const linuxHwdecFirstFrameTimeout = Duration(milliseconds: 2500);

const _linuxFallbackFontAssets = <({String asset, String fileName})>[
  (
    asset: 'assets/fonts/HarmonyOS_Sans_SC_Regular.ttf',
    fileName: 'HarmonyOS_Sans_SC_Regular.ttf',
  ),
  (
    asset: 'assets/fonts/HarmonyOS_Sans_SC_Bold.ttf',
    fileName: 'HarmonyOS_Sans_SC_Bold.ttf',
  ),
];

final _hwdecErrorPatterns = <RegExp>[
  RegExp(r'vaapi.*(?:fail|error|unable|unsupported)', caseSensitive: false),
  RegExp(r'vdpau.*(?:fail|error|unable|unsupported)', caseSensitive: false),
  RegExp(r'(?:cuda|nvdec).*(?:fail|error|cannot load)', caseSensitive: false),
  RegExp(r'hwdec.*(?:fail|error|init.*fail)', caseSensitive: false),
  RegExp(r'failed creating.*(?:vaapi|vdpau|hardware).*surface',
      caseSensitive: false),
  RegExp(r'error while decoding.*hwaccel', caseSensitive: false),
  RegExp(r'cannot load libcuda', caseSensitive: false),
];

/// Returns true when a native mpv log line indicates Linux hardware decoding
/// failed to initialize or decode and should fall back to software decoding.
bool isLinuxHwdecFailureLog(String message) {
  final trimmed = message.trim();
  if (trimmed.isEmpty) return false;
  return _hwdecErrorPatterns.any((pattern) => pattern.hasMatch(trimmed));
}

Future<String>? _fallbackFontDirFuture;

/// Copies bundled CJK-capable HarmonyOS Sans SC fonts into the app support
/// directory so Linux `libass` renders Chinese/CJK subtitles without relying
/// on system font packages.
Future<String?> ensureLinuxSubtitleFallbackFontDir() async {
  if (!Platform.isLinux) return null;
  final existing = _fallbackFontDirFuture;
  if (existing != null) {
    final path = await existing;
    return path.isEmpty ? null : path;
  }
  final future = _materializeFallbackFonts();
  _fallbackFontDirFuture = future;
  final path = await future;
  return path.isEmpty ? null : path;
}

Future<String> _materializeFallbackFonts() async {
  try {
    final support = await AppDataDirectory.shared.applicationSupportDirectory();
    final dir = Directory(
      '${support.path}${Platform.pathSeparator}subtitle_fallback_fonts',
    );
    await dir.create(recursive: true);
    for (final entry in _linuxFallbackFontAssets) {
      final target = File('${dir.path}${Platform.pathSeparator}${entry.fileName}');
      if (await target.exists() && await target.length() > 0) continue;
      final data = await rootBundle.load(entry.asset);
      await target.writeAsBytes(
        data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
        flush: true,
      );
    }
    return dir.path;
  } on Object catch (error) {
    RuntimeDiagnosticLog.instance.record(
      level: RuntimeDiagnosticLevel.warning,
      category: RuntimeDiagnosticCategory.playback,
      event: 'linux_subtitle_font_materialize_failed',
      fields: {'error_type': error.runtimeType.toString()},
    );
    return '';
  }
}

/// Watches Linux `libmpv` playback for missing first frames or hardware
/// decoder errors and drops back to `hwdec=no` once per playback session.
class LinuxHwdecFallbackWatchdog {
  LinuxHwdecFallbackWatchdog({
    required this.enabled,
    required this.decoderPreference,
    required this.onFallback,
    this.timeout = linuxHwdecFirstFrameTimeout,
  });

  final bool enabled;
  final DecoderPreference decoderPreference;
  final Future<void> Function(String reason) onFallback;
  final Duration timeout;

  Timer? _timer;
  bool _firstFrameRendered = false;
  bool _fallbackTriggered = false;
  bool _disposed = false;

  bool get _canFallback =>
      enabled &&
      !_disposed &&
      !_fallbackTriggered &&
      !_firstFrameRendered &&
      decoderPreference != DecoderPreference.preferSoftware;

  bool get fallbackTriggered => _fallbackTriggered;

  void onMediaReady() {
    if (!_canFallback || _timer != null) return;
    _timer = Timer(timeout, () {
      _timer = null;
      unawaited(_trigger('first_frame_timeout'));
    });
  }

  void onFirstFrame() {
    _firstFrameRendered = true;
    _timer?.cancel();
    _timer = null;
  }

  void onNativeLog(String message) {
    if (!_canFallback) return;
    if (isLinuxHwdecFailureLog(message)) {
      unawaited(_trigger('hwdec_log_error'));
    }
  }

  Future<void> _trigger(String reason) async {
    if (!_canFallback) return;
    _fallbackTriggered = true;
    _timer?.cancel();
    _timer = null;
    await onFallback(reason);
  }

  void dispose() {
    _disposed = true;
    _timer?.cancel();
    _timer = null;
  }
}

/// Switches a live Linux `NativePlayer` to software decoding safely.
Future<void> applyLinuxSoftwareDecodeFallback(
  Player player, {
  required String reason,
}) async {
  final nativePlayer = player.platform;
  if (nativePlayer is! NativePlayer) return;
  try {
    await nativePlayer.command(const ['set', 'hwdec', 'no']);
    RuntimeDiagnosticLog.instance.record(
      level: RuntimeDiagnosticLevel.warning,
      category: RuntimeDiagnosticCategory.playback,
      event: 'linux_hwdec_fallback_software',
      fields: {'reason': reason},
    );
  } on Object catch (error) {
    RuntimeDiagnosticLog.instance.record(
      level: RuntimeDiagnosticLevel.warning,
      category: RuntimeDiagnosticCategory.playback,
      event: 'linux_hwdec_fallback_failed',
      fields: {'reason': reason, 'error_type': error.runtimeType.toString()},
    );
  }
}
