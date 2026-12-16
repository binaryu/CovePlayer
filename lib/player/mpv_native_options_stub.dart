import 'package:media_kit/media_kit.dart';

import '../core/storage/app_preferences.dart';
import '../core/domain/anime4k_policy.dart';
import '../core/domain/video_audio_processing.dart';
import 'mpv_core_capabilities.dart';
import 'mpv_native_options_result.dart';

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
}) => Future.value(
  MpvNativeOptionsResult(
    anime4kPlan: Anime4kPolicy.resolve(
      anime4kMode,
      runtimeIssue: Anime4kRuntimeIssue.unsupportedPlatform,
    ),
  ),
);

Future<bool> applyMpvVideoAudioMode(
  Player player,
  VideoAudioMode mode, {
  required bool removeExisting,
}) async => false;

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
}) => Future.value();

Future<void> applyMpvNetworkRequestOptions(
  Player player, {
  required Map<String, String> headers,
}) => Future.value();

Future<bool> applyMpvMusicSound(
  Player player,
  MusicSoundPreferences preferences, {
  required bool removeExisting,
}) => Future.value(false);

Future<void> runMpvCommand(
  Player player, {
  required List<String> command,
  bool throwOnError = false,
}) => Future.error(
  UnsupportedError('MPV commands are unavailable on this platform.'),
);
