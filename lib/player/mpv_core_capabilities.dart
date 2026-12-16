import 'package:media_kit/media_kit.dart';

/// Capabilities that are specific to the bundled libmpv build.
///
/// The MediaKit ABI is shared by several libmpv packages, so an option being
/// known to mpv-Yaozhi does not mean that the DLL currently shipped by Cove
/// implements it.  Probe the native property after the player is initialized
/// before exposing a build-specific control.
enum MpvCoreCapability {
  secondarySubtitle,
  secondarySubtitleScale,
  secondarySubtitlePosition,
  secondarySubtitleAssOverride,
  imageSubtitleHdrPeak,
  imageSubtitleColorspace,
  audioSpdif,
  hwdecExtraFrames,
}

class MpvCoreCapabilities {
  const MpvCoreCapabilities({required this.available, required this.probed});

  const MpvCoreCapabilities.unknown()
    : available = const <MpvCoreCapability>{},
      probed = false;

  final Set<MpvCoreCapability> available;
  final bool probed;

  bool supports(MpvCoreCapability capability) => available.contains(capability);

  bool get supportsNativeSecondaryLayout =>
      supports(MpvCoreCapability.secondarySubtitlePosition) &&
      supports(MpvCoreCapability.secondarySubtitleAssOverride);

  Map<String, Object> toDiagnosticFields() => {
    'probed': probed,
    'secondary_subtitle': supports(MpvCoreCapability.secondarySubtitle),
    'secondary_subtitle_scale': supports(
      MpvCoreCapability.secondarySubtitleScale,
    ),
    'secondary_subtitle_position': supports(
      MpvCoreCapability.secondarySubtitlePosition,
    ),
    'secondary_subtitle_ass_override': supports(
      MpvCoreCapability.secondarySubtitleAssOverride,
    ),
    'image_subtitle_hdr_peak': supports(MpvCoreCapability.imageSubtitleHdrPeak),
    'image_subtitle_colorspace': supports(
      MpvCoreCapability.imageSubtitleColorspace,
    ),
    'audio_spdif': supports(MpvCoreCapability.audioSpdif),
    'hwdec_extra_frames': supports(MpvCoreCapability.hwdecExtraFrames),
  };

  static Future<MpvCoreCapabilities> probe(Player player) async {
    final nativePlayer = player.platform;
    if (nativePlayer is! NativePlayer) {
      return const MpvCoreCapabilities.unknown();
    }

    const probes = <MpvCoreCapability, String>{
      MpvCoreCapability.secondarySubtitle: 'secondary-sid',
      MpvCoreCapability.secondarySubtitleScale: 'secondary-sub-scale',
      MpvCoreCapability.secondarySubtitlePosition: 'secondary-sub-pos',
      MpvCoreCapability.secondarySubtitleAssOverride:
          'secondary-sub-ass-override',
      MpvCoreCapability.imageSubtitleHdrPeak: 'image-subs-hdr-peak',
      MpvCoreCapability.imageSubtitleColorspace: 'image-subs-colorspace',
      MpvCoreCapability.audioSpdif: 'audio-spdif',
      MpvCoreCapability.hwdecExtraFrames: 'hwdec-extra-frames',
    };
    final available = <MpvCoreCapability>{};
    for (final entry in probes.entries) {
      try {
        final value = await nativePlayer.getProperty(entry.value);
        if (value.trim().isNotEmpty) {
          available.add(entry.key);
        }
      } on Object {
        // Unknown properties are expected on older or stock libmpv builds.
      }
    }
    return MpvCoreCapabilities(
      available: Set.unmodifiable(available),
      probed: true,
    );
  }
}
