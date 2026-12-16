import 'package:media_kit/media_kit.dart';

import '../core/storage/app_preferences.dart';
import '../core/domain/anime4k_policy.dart';
import '../core/domain/video_audio_processing.dart';
import 'mpv_core_capabilities.dart';
import 'mpv_native_options_result.dart';
import 'mpv_native_options_stub.dart'
    if (dart.library.io) 'mpv_native_options_io.dart'
    as implementation;

export 'mpv_native_options_result.dart';

Future<MpvNativeOptionsResult> applyMpvNativeOptions(
  Player player, {
  required Anime4kMode anime4kMode,
  required String customConfiguration,
  required bool gpuNextEnabled,
  required bool hdrSubtitleBrightnessEnabled,
  required int hdrSubtitlePeakNits,
  required MpvHdrToneMapping hdrToneMapping,
  required int hdrTargetPeakNits,
  required bool fastDecodeEnabled,
  required bool dolbyVisionFixEnabled,
  required bool stretchImageSubtitlesEnabled,
  required BufferPreset bufferPreset,
  required DecoderPreference decoderPreference,
  required BufferTimeLimit bufferTimeLimit,
  required BufferByteLimit bufferByteLimit,
  required AudioOutputMode audioOutputMode,
  required MusicReplayGainMode musicReplayGainMode,
  required double subtitleScale,
  bool subtitleBold = false,
  double secondarySubtitleScale = 1.0,
  int secondarySubtitlePosition = 0,
  SubtitleAssOverride primaryAssOverride = SubtitleAssOverride.no,
  SubtitleAssOverride secondaryAssOverride = SubtitleAssOverride.strip,
  required double subtitleBottomPadding,
  double subtitleTopPadding = .05,
  int subtitleBackgroundColor = 0xFF000000,
  double subtitleBackgroundOpacity = 0,
  required int subtitleDelayMilliseconds,
  int subtitleColor = 0xFFFFFFFF,
  double subtitleOpacity = 1.0,
  double subtitleOutlineSize = 2.5,
  double subtitleShadowOffset = 1.0,
  String? subtitleFontPath,
  String? subtitleFontFamily,
  bool ignoreInvalidCertificates = true,
  Anime4kRuntimeIssue runtimeIssue = Anime4kRuntimeIssue.none,
  bool applyCustomConfiguration = true,
  bool reportReplayGainOffFailure = false,
  MpvCoreCapabilities? coreCapabilities,
}) {
  return implementation.applyMpvNativeOptions(
    player,
    anime4kMode: anime4kMode,
    customConfiguration: customConfiguration,
    gpuNextEnabled: gpuNextEnabled,
    hdrSubtitleBrightnessEnabled: hdrSubtitleBrightnessEnabled,
    hdrSubtitlePeakNits: hdrSubtitlePeakNits,
    hdrToneMapping: hdrToneMapping,
    hdrTargetPeakNits: hdrTargetPeakNits,
    fastDecodeEnabled: fastDecodeEnabled,
    dolbyVisionFixEnabled: dolbyVisionFixEnabled,
    stretchImageSubtitlesEnabled: stretchImageSubtitlesEnabled,
    bufferPreset: bufferPreset,
    decoderPreference: decoderPreference,
    bufferTimeLimit: bufferTimeLimit,
    bufferByteLimit: bufferByteLimit,
    audioOutputMode: audioOutputMode,
    musicReplayGainMode: musicReplayGainMode,
    subtitleScale: subtitleScale,
    subtitleBold: subtitleBold,
    secondarySubtitleScale: secondarySubtitleScale,
    secondarySubtitlePosition: secondarySubtitlePosition,
    primaryAssOverride: primaryAssOverride,
    secondaryAssOverride: secondaryAssOverride,
    subtitleBottomPadding: subtitleBottomPadding,
    subtitleTopPadding: subtitleTopPadding,
    subtitleBackgroundColor: subtitleBackgroundColor,
    subtitleBackgroundOpacity: subtitleBackgroundOpacity,
    subtitleDelayMilliseconds: subtitleDelayMilliseconds,
    subtitleColor: subtitleColor,
    subtitleOpacity: subtitleOpacity,
    subtitleOutlineSize: subtitleOutlineSize,
    subtitleShadowOffset: subtitleShadowOffset,
    subtitleFontPath: subtitleFontPath,
    subtitleFontFamily: subtitleFontFamily,
    ignoreInvalidCertificates: ignoreInvalidCertificates,
    runtimeIssue: runtimeIssue,
    applyCustomConfiguration: applyCustomConfiguration,
    reportReplayGainOffFailure: reportReplayGainOffFailure,
    coreCapabilities: coreCapabilities,
  );
}

Future<void> applyMpvSubtitleStyle(
  Player player, {
  required double subtitleScale,
  bool subtitleBold = false,
  double secondarySubtitleScale = 1.0,
  int secondarySubtitlePosition = 0,
  SubtitleAssOverride primaryAssOverride = SubtitleAssOverride.no,
  SubtitleAssOverride secondaryAssOverride = SubtitleAssOverride.strip,
  required double subtitleBottomPadding,
  double subtitleTopPadding = .05,
  int subtitleBackgroundColor = 0xFF000000,
  double subtitleBackgroundOpacity = 0,
  required int subtitleDelayMilliseconds,
  int subtitleColor = 0xFFFFFFFF,
  double subtitleOpacity = 1.0,
  double subtitleOutlineSize = 2.5,
  double subtitleShadowOffset = 1.0,
  String? subtitleFontPath,
  String? subtitleFontFamily,
  MpvCoreCapabilities? coreCapabilities,
}) {
  return implementation.applyMpvSubtitleStyle(
    player,
    subtitleScale: subtitleScale,
    subtitleBold: subtitleBold,
    secondarySubtitleScale: secondarySubtitleScale,
    secondarySubtitlePosition: secondarySubtitlePosition,
    primaryAssOverride: primaryAssOverride,
    secondaryAssOverride: secondaryAssOverride,
    subtitleBottomPadding: subtitleBottomPadding,
    subtitleTopPadding: subtitleTopPadding,
    subtitleBackgroundColor: subtitleBackgroundColor,
    subtitleBackgroundOpacity: subtitleBackgroundOpacity,
    subtitleDelayMilliseconds: subtitleDelayMilliseconds,
    subtitleColor: subtitleColor,
    subtitleOpacity: subtitleOpacity,
    subtitleOutlineSize: subtitleOutlineSize,
    subtitleShadowOffset: subtitleShadowOffset,
    subtitleFontPath: subtitleFontPath,
    subtitleFontFamily: subtitleFontFamily,
    coreCapabilities: coreCapabilities,
  );
}

Future<bool> applyMpvVideoAudioMode(
  Player player,
  VideoAudioMode mode, {
  required bool removeExisting,
}) => implementation.applyMpvVideoAudioMode(
  player,
  mode,
  removeExisting: removeExisting,
);

Future<bool> applyMpvMusicSound(
  Player player,
  MusicSoundPreferences preferences, {
  required bool removeExisting,
}) => implementation.applyMpvMusicSound(
  player,
  preferences,
  removeExisting: removeExisting,
);

Future<void> applyMpvNetworkRequestOptions(
  Player player, {
  required Map<String, String> headers,
}) => implementation.applyMpvNetworkRequestOptions(player, headers: headers);

Future<void> runMpvCommand(
  Player player,
  List<String> command, {
  bool throwOnError = false,
}) => implementation.runMpvCommand(
  player,
  command: command,
  throwOnError: throwOnError,
);
