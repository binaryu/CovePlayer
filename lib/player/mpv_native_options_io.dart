import 'dart:io';

import 'package:flutter/services.dart';
import 'package:media_kit/media_kit.dart';

import '../core/diagnostics/runtime_diagnostic_log.dart';
import '../core/storage/app_data_directory.dart';
import '../core/storage/app_preferences.dart';
import '../core/domain/anime4k_policy.dart';
import '../core/domain/mpv_custom_configuration.dart';
import '../core/domain/video_audio_processing.dart';
import 'mpv_buffer_policy.dart';
import 'linux_mpv_stability.dart';
import 'mpv_core_capabilities.dart';
import 'mpv_native_options_result.dart';
import 'mpv_network_policy.dart';
import 'subtitle_layout_policy.dart';
import 'subtitle_playback_policy.dart';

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
}) async {
  final customConfig = applyCustomConfiguration
      ? MpvCustomConfiguration.parse(customConfiguration)
      : const MpvCustomConfiguration(options: [], rejectedLines: []);
  final rejectedConfigurationLines = [...customConfig.rejectedLines];
  final optionIssues = <MpvNativeOptionIssue>[];
  final nativePlayer = player.platform;
  if (nativePlayer is! NativePlayer) {
    return MpvNativeOptionsResult(
      anime4kPlan: Anime4kPolicy.resolve(
        anime4kMode,
        runtimeIssue: Anime4kRuntimeIssue.unsupportedPlatform,
      ),
      rejectedConfigurationLines: customConfig.rejectedLines,
    );
  }
  for (final option in customConfig.options) {
    try {
      await nativePlayer.command([
        'set',
        option.name,
        option.value,
      ], throwOnError: true);
    } on Object {
      rejectedConfigurationLines.add('${option.name} 被当前 mpv 构建拒绝，已跳过');
    }
  }
  if (Platform.isAndroid) {
    await nativePlayer.command(const ['set', 'cache-on-disk', 'no']);
  }
  try {
    await nativePlayer.command([
      'set',
      'replaygain',
      musicReplayGainMode == MusicReplayGainMode.off
          ? 'no'
          : musicReplayGainMode.name,
    ], throwOnError: true);
  } on Object catch (error) {
    RuntimeDiagnosticLog.instance.record(
      level: RuntimeDiagnosticLevel.warning,
      category: RuntimeDiagnosticCategory.playback,
      event: 'music_replaygain_unavailable',
      fields: {
        'requested': musicReplayGainMode.name,
        'error_type': error.runtimeType.toString(),
      },
    );
    if (musicReplayGainMode != MusicReplayGainMode.off ||
        reportReplayGainOffFailure) {
      optionIssues.add(MpvNativeOptionIssue.replayGain);
    }
  }
  if (Platform.isWindows &&
      (gpuNextEnabled ||
          dolbyVisionFixEnabled ||
          hdrSubtitleBrightnessEnabled ||
          hdrToneMapping == MpvHdrToneMapping.spline)) {
    if (hdrSubtitleBrightnessEnabled) {
      try {
        await nativePlayer.command(const [
          'set',
          'vo',
          'gpu-next',
        ], throwOnError: true);
      } on Object {
        RuntimeDiagnosticLog.instance.record(
          level: RuntimeDiagnosticLevel.warning,
          category: RuntimeDiagnosticCategory.playback,
          event: 'hdr_subtitle_renderer_unavailable',
        );
      }
    } else {
      await _applyOptionalCommand(nativePlayer, const [
        'set',
        'vo',
        'gpu-next',
      ]);
    }
  }
  if (Platform.isWindows && hdrSubtitleBrightnessEnabled) {
    try {
      await nativePlayer.command([
        'set',
        'sub-hdr-peak',
        '$hdrSubtitlePeakNits',
      ], throwOnError: true);
    } on Object {
      RuntimeDiagnosticLog.instance.record(
        level: RuntimeDiagnosticLevel.warning,
        category: RuntimeDiagnosticCategory.playback,
        event: 'hdr_subtitle_peak_unavailable',
      );
    }
  } else if (Platform.isWindows) {
    await _applyOptionalCommand(nativePlayer, const [
      'set',
      'sub-hdr-peak',
      'sdr',
    ]);
  }
  await _applyOptionalCommand(nativePlayer, [
    'set',
    'vd-lavc-fast',
    fastDecodeEnabled ? 'yes' : 'no',
  ]);
  await _applyOptionalCommand(nativePlayer, [
    'set',
    'vd-lavc-skiploopfilter',
    fastDecodeEnabled ? 'nonkey' : 'default',
  ]);
  await _applyOptionalCommand(nativePlayer, [
    'set',
    'stretch-image-subs-to-screen',
    stretchImageSubtitlesEnabled ? 'yes' : 'no',
  ]);
  if (dolbyVisionFixEnabled) {
    await _applyOptionalCommand(nativePlayer, const [
      'set',
      'target-colorspace-hint',
      'yes',
    ]);
    await _applyOptionalCommand(nativePlayer, const [
      'set',
      'tone-mapping',
      'spline',
    ]);
    await _applyOptionalCommand(nativePlayer, const [
      'set',
      'hdr-compute-peak',
      'no',
    ]);
  }
  if (Platform.isWindows || Platform.isLinux) {
    try {
      await nativePlayer.command([
        'set',
        'tone-mapping',
        dolbyVisionFixEnabled
            ? 'spline'
            : switch (hdrToneMapping) {
                MpvHdrToneMapping.automatic => 'auto',
                MpvHdrToneMapping.bt2390 => 'bt.2390',
                MpvHdrToneMapping.spline => 'spline',
                MpvHdrToneMapping.hable => 'hable',
              },
      ], throwOnError: true);
    } on Object {
      RuntimeDiagnosticLog.instance.record(
        level: RuntimeDiagnosticLevel.warning,
        category: RuntimeDiagnosticCategory.playback,
        event: 'mpv_hdr_tone_mapping_unavailable',
      );
    }
    try {
      await nativePlayer.command([
        'set',
        'target-peak',
        hdrTargetPeakNits == 0 ? 'auto' : '$hdrTargetPeakNits',
      ], throwOnError: true);
    } on Object {
      RuntimeDiagnosticLog.instance.record(
        level: RuntimeDiagnosticLevel.warning,
        category: RuntimeDiagnosticCategory.playback,
        event: 'mpv_hdr_target_peak_unavailable',
      );
    }
  }

  if (!await applyMpvTlsOptions(
    nativePlayer,
    ignoreInvalidCertificates: ignoreInvalidCertificates,
  )) {
    optionIssues.add(MpvNativeOptionIssue.tlsVerification);
  }
  await _applyOptionalCommand(nativePlayer, [
    'set',
    'network-timeout',
    MpvNetworkPolicy.initialReadTimeoutSeconds,
  ]);
  for (final command in MpvBufferPolicy.resolve(
    bufferPreset,
    timeLimit: bufferTimeLimit,
    byteLimit: bufferByteLimit,
  ).commands) {
    await _applyOptionalCommand(nativePlayer, command);
  }
  final requestedHwdec = dolbyVisionFixEnabled
      ? 'no'
      : switch (decoderPreference) {
          DecoderPreference.automatic => 'auto-safe',
          DecoderPreference.preferHardware => 'auto',
          DecoderPreference.hardwareCopy =>
            Platform.isAndroid ? 'mediacodec-copy' : 'auto-copy',
          DecoderPreference.preferSoftware => 'no',
        };
  try {
    await nativePlayer.command([
      'set',
      'hwdec',
      requestedHwdec,
    ], throwOnError: true);
  } on Object catch (error) {
    optionIssues.add(MpvNativeOptionIssue.decoderPreference);
    RuntimeDiagnosticLog.instance.record(
      level: RuntimeDiagnosticLevel.warning,
      category: RuntimeDiagnosticCategory.playback,
      event: 'mpv_hwdec_setting_rejected',
      fields: {
        'requested': requestedHwdec,
        'error_type': error.runtimeType.toString(),
      },
    );
  }
  await _applyOptionalCommand(nativePlayer, [
    'set',
    'audio-channels',
    audioOutputMode == AudioOutputMode.stereo ? 'stereo' : 'auto',
  ]);

  final plan = await _applyAnime4kShaders(
    nativePlayer,
    Anime4kPolicy.resolve(anime4kMode, runtimeIssue: runtimeIssue),
  );

  await _applySubtitlePositionAndScale(
    nativePlayer,
    subtitleScale: subtitleScale,
    secondarySubtitleScale: secondarySubtitleScale,
    secondarySubtitlePosition: secondarySubtitlePosition,
    secondaryAssOverride: secondaryAssOverride,
    subtitleBottomPadding: subtitleBottomPadding,
    coreCapabilities: coreCapabilities,
  );
  await _applySubtitlePresentation(
    nativePlayer,
    subtitleScale,
    subtitleBold,
    subtitleColor,
    subtitleOpacity,
    subtitleOutlineSize,
    subtitleShadowOffset,
    subtitleBackgroundColor,
    subtitleBackgroundOpacity,
    subtitleFontPath,
    subtitleFontFamily,
    primaryAssOverride,
  );
  await _applySubtitleDelay(nativePlayer, subtitleDelayMilliseconds);
  return MpvNativeOptionsResult(
    anime4kPlan: plan,
    rejectedConfigurationLines: rejectedConfigurationLines,
    optionIssues: List.unmodifiable(optionIssues),
  );
}

Future<bool> applyMpvMusicSound(
  Player player,
  MusicSoundPreferences preferences, {
  required bool removeExisting,
}) async {
  final nativePlayer = player.platform;
  if (nativePlayer is! NativePlayer) {
    throw UnsupportedError('MPV audio filters are unavailable.');
  }
  if (removeExisting) {
    await nativePlayer.command(const [
      'af',
      'remove',
      '@cove_music_sound',
    ], throwOnError: true);
  }
  const frequencies = [60, 230, 910, 3600, 14000];
  final leftGain = preferences.channelMode == MusicChannelMode.right
      ? 0.0
      : preferences.balance > 0
      ? 1 - preferences.balance / 100
      : 1.0;
  final rightGain = preferences.channelMode == MusicChannelMode.left
      ? 0.0
      : preferences.balance < 0
      ? 1 + preferences.balance / 100
      : 1.0;
  final filters = <String>[
    if (preferences.preampDb != 0) 'volume=${preferences.preampDb}dB',
    if (preferences.skipSilence) 'silenceremove=start_periods=1:start_duration=0.3:start_threshold=-50dB:stop_periods=-1:stop_duration=0.3:stop_threshold=-50dB',
    if (preferences.equalizerEnabled) ...[
      for (var index = 0; index < frequencies.length; index++)
        if (preferences.bandGains[index] != 0)
          'equalizer=f=${frequencies[index]}:t=q:w=1:g=${preferences.bandGains[index]}',
      if (preferences.bassBoost > 0)
        'bass=g=${(preferences.bassBoost * 12 / 1000).toStringAsFixed(1)}:f=110',
    ],
    if (preferences.channelMode != MusicChannelMode.stereo ||
        preferences.balance != 0)
      'pan=stereo|c0=${leftGain.toStringAsFixed(2)}*c0|c1=${rightGain.toStringAsFixed(2)}*c1',
  ];
  if (filters.isEmpty) return false;
  await nativePlayer.command([
    'af',
    'add',
    '@cove_music_sound:lavfi=[${filters.join(',')}]',
  ], throwOnError: true);
  return true;
}

Future<bool> applyMpvVideoAudioMode(
  Player player,
  VideoAudioMode mode, {
  required bool removeExisting,
}) async {
  final nativePlayer = player.platform;
  if (nativePlayer is! NativePlayer) {
    throw UnsupportedError('MPV audio filters are unavailable.');
  }
  if (removeExisting) {
    await nativePlayer.command(const [
      'af',
      'remove',
      '@cove_video_audio',
    ], throwOnError: true);
  }
  final filter = switch (mode) {
    VideoAudioMode.original => null,
    VideoAudioMode.dialogue => 'equalizer=f=1800:t=q:w=1:g=2',
    VideoAudioMode.night =>
      'acompressor=threshold=0.25:ratio=3:attack=25:release=350',
  };
  if (filter == null) return false;
  await nativePlayer.command([
    'af',
    'add',
    '@cove_video_audio:lavfi=[$filter]',
  ], throwOnError: true);
  return true;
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
}) async {
  final nativePlayer = player.platform;
  if (nativePlayer is! NativePlayer) return;
  await _applySubtitlePositionAndScale(
    nativePlayer,
    subtitleScale: subtitleScale,
    secondarySubtitleScale: secondarySubtitleScale,
    secondarySubtitlePosition: secondarySubtitlePosition,
    secondaryAssOverride: secondaryAssOverride,
    subtitleBottomPadding: subtitleBottomPadding,
    coreCapabilities: coreCapabilities,
  );
  await _applySubtitlePresentation(
    nativePlayer,
    subtitleScale,
    subtitleBold,
    subtitleColor,
    subtitleOpacity,
    subtitleOutlineSize,
    subtitleShadowOffset,
    subtitleBackgroundColor,
    subtitleBackgroundOpacity,
    subtitleFontPath,
    subtitleFontFamily,
    primaryAssOverride,
  );
  await _applySubtitleDelay(nativePlayer, subtitleDelayMilliseconds);
}

Future<bool> applyMpvTlsOptions(
  NativePlayer nativePlayer, {
  required bool ignoreInvalidCertificates,
}) async {
  var applied = true;
  if (!ignoreInvalidCertificates && Platform.isAndroid) {
    try {
      final caBundle = await _materializeTlsCaBundle();
      await nativePlayer.command([
        'set',
        'tls-ca-file',
        caBundle.path,
      ], throwOnError: true);
    } on Object catch (error) {
      applied = false;
      RuntimeDiagnosticLog.instance.record(
        level: RuntimeDiagnosticLevel.error,
        category: RuntimeDiagnosticCategory.playback,
        event: 'mpv_tls_ca_file_unavailable',
        fields: {'error_type': error.runtimeType.toString()},
      );
    }
  }
  try {
    await nativePlayer.command([
      'set',
      'tls-verify',
      ignoreInvalidCertificates ? 'no' : 'yes',
    ], throwOnError: true);
  } on Object catch (error) {
    applied = false;
    RuntimeDiagnosticLog.instance.record(
      level: RuntimeDiagnosticLevel.error,
      category: RuntimeDiagnosticCategory.playback,
      event: 'mpv_tls_verify_setting_rejected',
      fields: {
        'verify_requested': !ignoreInvalidCertificates,
        'error_type': error.runtimeType.toString(),
      },
    );
  }
  return applied;
}

Future<void> applyMpvNetworkRequestOptions(
  Player player, {
  required Map<String, String> headers,
}) async {
  final nativePlayer = player.platform;
  if (nativePlayer is! NativePlayer) return;
  await _applyOptionalCommand(nativePlayer, [
    'set',
    'user-agent',
    MpvNetworkPolicy.userAgentFor(headers),
  ]);
}

Future<void> runMpvCommand(
  Player player, {
  required List<String> command,
  bool throwOnError = false,
}) async {
  final nativePlayer = player.platform;
  if (nativePlayer is! NativePlayer) {
    throw UnsupportedError('MPV commands are unavailable on this platform.');
  }
  await nativePlayer.command(command, throwOnError: throwOnError);
}

Future<void> _applySubtitlePositionAndScale(
  NativePlayer nativePlayer, {
  required double subtitleScale,
  required double secondarySubtitleScale,
  required int secondarySubtitlePosition,
  required SubtitleAssOverride secondaryAssOverride,
  required double subtitleBottomPadding,
  MpvCoreCapabilities? coreCapabilities,
}) async {
  final primaryScale = SubtitleLayoutPolicy.clampScale(subtitleScale);
  final secondaryScale = SubtitleLayoutPolicy.clampScale(
    secondarySubtitleScale,
  );
  final primaryPos = SubtitleLayoutPolicy.primarySubPos(subtitleBottomPadding);
  final resolvedSecondaryPos = SubtitleLayoutPolicy.resolveSecondaryPosition(
    requestedSecondaryPos: secondarySubtitlePosition,
    primaryBottomPadding: subtitleBottomPadding,
    primaryScale: primaryScale,
    secondaryScale: secondaryScale,
  );
  final probed = coreCapabilities != null && coreCapabilities.probed;

  await _applyOptionalCommand(nativePlayer, [
    'set',
    'sub-scale',
    primaryScale.toStringAsFixed(2),
  ]);
  await _applyOptionalCommand(nativePlayer, [
    'set',
    'sub-pos',
    primaryPos.toStringAsFixed(1),
  ]);
  if (!probed ||
      coreCapabilities.supports(MpvCoreCapability.secondarySubtitleScale)) {
    await _applyOptionalCommand(nativePlayer, [
      'set',
      'secondary-sub-scale',
      secondaryScale.toStringAsFixed(2),
    ]);
  }
  if (!probed ||
      coreCapabilities.supports(MpvCoreCapability.secondarySubtitlePosition)) {
    await _applyOptionalCommand(nativePlayer, [
      'set',
      'secondary-sub-pos',
      resolvedSecondaryPos.round().toString(),
    ]);
  }
  if (!probed ||
      coreCapabilities.supports(
        MpvCoreCapability.secondarySubtitleAssOverride,
      )) {
    await _applyOptionalCommand(nativePlayer, [
      'set',
      'secondary-sub-ass-override',
      secondaryAssOverride.name,
    ]);
  }
}

Future<void> _applySubtitleDelay(NativePlayer nativePlayer, int milliseconds) =>
    _applyOptionalCommand(nativePlayer, [
      'set',
      'sub-delay',
      (milliseconds / 1000).toString(),
    ]);

Future<void> _applySubtitlePresentation(
  NativePlayer nativePlayer,
  double subtitleScale,
  bool subtitleBold,
  int subtitleColor,
  double subtitleOpacity,
  double subtitleOutlineSize,
  double subtitleShadowOffset,
  int subtitleBackgroundColor,
  double subtitleBackgroundOpacity,
  String? subtitleFontPath,
  String? subtitleFontFamily,
  SubtitleAssOverride primaryAssOverride,
) async {
  if (subtitleFontPath != null &&
      subtitleFontPath.isNotEmpty &&
      subtitleFontFamily != null &&
      subtitleFontFamily.isNotEmpty) {
    await _applyOptionalCommand(nativePlayer, [
      'set',
      'sub-fonts-dir',
      File(subtitleFontPath).parent.path,
    ]);
    await _applyOptionalCommand(nativePlayer, [
      'set',
      'sub-font',
      subtitleFontFamily,
    ]);
  } else {
    if (Platform.isLinux) {
      final fontDir = await ensureLinuxSubtitleFallbackFontDir();
      if (fontDir != null) {
        await _applyOptionalCommand(nativePlayer, [
          'set',
          'sub-fonts-dir',
          fontDir,
        ]);
      }
    }
    await _applyOptionalCommand(nativePlayer, [
      'set',
      'sub-font',
      SubtitlePlaybackPolicy.fallbackFontFamily,
    ]);
  }
  await _applyOptionalCommand(nativePlayer, [
    'set',
    'sub-font-size',
    SubtitleLayoutPolicy.baseFontSize.toString(),
  ]);
  await _applyOptionalCommand(nativePlayer, const [
    'set',
    'sub-use-margins',
    'yes',
  ]);
  await _applyOptionalCommand(nativePlayer, const [
    'set',
    'sub-ass-force-margins',
    'no',
  ]);
  await _applyOptionalCommand(nativePlayer, const [
    'set',
    'sub-ass-vsfilter-aspect-compat',
    'yes',
  ]);
  await _applyOptionalCommand(nativePlayer, [
    'set',
    'sub-bold',
    subtitleBold ? 'yes' : 'no',
  ]);
  await _applyOptionalCommand(nativePlayer, [
    'set',
    'sub-color',
    _mpvColor(subtitleColor, subtitleOpacity),
  ]);
  await _applyOptionalCommand(nativePlayer, [
    'set',
    'sub-border-size',
    subtitleOutlineSize.clamp(0.0, 8.0).toString(),
  ]);
  await _applyOptionalCommand(nativePlayer, [
    'set',
    'sub-border-color',
    _mpvColor(0xFF000000, subtitleOpacity),
  ]);
  await _applyOptionalCommand(nativePlayer, [
    'set',
    'sub-shadow-offset',
    subtitleShadowOffset.clamp(0.0, 8.0).toString(),
  ]);
  await _applyOptionalCommand(nativePlayer, [
    'set',
    'sub-shadow-color',
    _mpvColor(0xFF000000, subtitleOpacity),
  ]);
  await _applyOptionalCommand(nativePlayer, const [
    'set',
    'sub-border-style',
    'outline-and-shadow',
  ]);
  await _applyOptionalCommand(nativePlayer, [
    'set',
    'sub-back-color',
    _mpvColor(subtitleBackgroundColor, subtitleBackgroundOpacity),
  ]);
  if (subtitleBackgroundOpacity > 0) {
    await _applyOptionalCommand(nativePlayer, const [
      'set',
      'sub-border-style',
      'background-box',
    ]);
  }
  await _applyOptionalCommand(nativePlayer, [
    'set',
    'sub-ass-override',
    primaryAssOverride.name,
  ]);
  await _applyOptionalCommand(nativePlayer, const [
    'set',
    'embeddedfonts',
    'yes',
  ]);
}

String _mpvColor(int argb, double opacity) {
  final sourceAlpha = (argb >> 24) & 0xFF;
  final alpha = (sourceAlpha * opacity.clamp(0.0, 1.0)).round();
  final value = (alpha << 24) | (argb & 0x00FFFFFF);
  return '#${value.toRadixString(16).padLeft(8, '0')}';
}

Future<void> _applyOptionalCommand(
  NativePlayer nativePlayer,
  List<String> command,
) async {
  try {
    await nativePlayer.command(command);
  } catch (_) {
    // libmpv versions expose different optional properties. Playback remains
    // available when a tuning command is unsupported or rejected.
  }
}

Future<Anime4kPlan> _applyAnime4kShaders(
  NativePlayer nativePlayer,
  Anime4kPlan plan,
) async {
  try {
    await _clearShaders(nativePlayer);
    if (!plan.isEnabled) return plan;

    for (final asset in plan.shaderAssets) {
      final file = await _materializeShader(asset);
      await nativePlayer.command([
        'change-list',
        'glsl-shaders',
        'append',
        file.path,
      ], throwOnError: true);
    }
    return plan;
  } catch (error) {
    // A failed shader command must not leave a partial chain active.
    try {
      await _clearShaders(nativePlayer);
      return Anime4kPolicy.resolve(
        plan.requestedMode,
        runtimeIssue: Anime4kRuntimeIssue.nativeApplicationFailed,
      );
    } catch (cleanupError) {
      RuntimeDiagnosticLog.instance.record(
        level: RuntimeDiagnosticLevel.error,
        category: RuntimeDiagnosticCategory.playback,
        event: 'mpv_anime4k_cleanup_failed',
        fields: {
          'error_type': error.runtimeType.toString(),
          'cleanup_error_type': cleanupError.runtimeType.toString(),
        },
      );
      return Anime4kPlan(
        requestedMode: plan.requestedMode,
        effectiveMode: Anime4kMode.off,
        shaderAssets: const [],
        fallbackReason: Anime4kFallbackReason.nativeApplicationFailed,
      );
    }
  }
}

Future<void> _clearShaders(NativePlayer nativePlayer) => nativePlayer.command(
  const ['change-list', 'glsl-shaders', 'clr', ''],
  throwOnError: true,
);

Future<File> _materializeShader(Anime4kShaderAsset asset) async {
  final directory = await AppDataDirectory.shared.applicationSupportDirectory();
  await directory.create(recursive: true);
  final file = File(
    '${directory.path}${Platform.pathSeparator}'
    '${asset.sha256.substring(0, 12)}-${asset.fileName}',
  );
  final bytes = await rootBundle.load(asset.assetPath);
  if (!await file.exists() || await file.length() != bytes.lengthInBytes) {
    await file.writeAsBytes(
      bytes.buffer.asUint8List(bytes.offsetInBytes, bytes.lengthInBytes),
      flush: true,
    );
  }
  return file;
}

const _tlsCaBundleAsset = 'assets/certs/cacert.pem';
File? _cachedTlsCaBundle;

Future<File> _materializeTlsCaBundle() async {
  final cached = _cachedTlsCaBundle;
  if (cached != null && await cached.exists() && await cached.length() > 0) {
    return cached;
  }
  final directory = await AppDataDirectory.shared.applicationSupportDirectory();
  await directory.create(recursive: true);
  final file = File('${directory.path}${Platform.pathSeparator}cacert.pem');
  final bytes = await rootBundle.load(_tlsCaBundleAsset);
  if (!await file.exists() || await file.length() != bytes.lengthInBytes) {
    await file.writeAsBytes(
      bytes.buffer.asUint8List(bytes.offsetInBytes, bytes.lengthInBytes),
      flush: true,
    );
  }
  _cachedTlsCaBundle = file;
  return file;
}
