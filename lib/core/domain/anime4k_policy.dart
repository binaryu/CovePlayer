enum Anime4kMode {
  off,
  fast,
  balanced,
  highQuality,
  adaptiveSharpen,
  modeA,
  modeAHq,
  modeB,
  modeBHq,
  modeCHq,
}

enum Anime4kRuntimeIssue {
  none,
  unsupportedPlatform,
  hardwareDecodeIncompatible,
  performanceBudgetExceeded,
  nativeApplicationFailed,
}

enum Anime4kFallbackReason {
  unsupportedPlatform,
  hardwareDecodeIncompatible,
  performanceBudgetExceeded,
  nativeApplicationFailed,
  shaderAssetUnavailable,
  requestedProfileNotPackaged,
}

enum Anime4kShaderAsset {
  clampHighlights,
  deblurOriginalX2,
  cnnMediumX2,
  restoreCnnM,
  restoreCnnVl,
  restoreCnnSoftM,
  restoreCnnSoftVl,
  autoDownscalePreX2,
  autoDownscalePreX4,
  upscaleCnnX2Vl,
  upscaleDenoiseCnnX2M,
  upscaleDenoiseCnnX2Vl,
  adaptiveSharpen,
}

extension Anime4kShaderAssetMetadata on Anime4kShaderAsset {
  String get assetPath => 'assets/shaders/$fileName';

  String get fileName => switch (this) {
    Anime4kShaderAsset.clampHighlights => 'Anime4K_Clamp_Highlights.glsl',
    Anime4kShaderAsset.deblurOriginalX2 =>
      'Anime4K_Upscale_Deblur_Original_x2.glsl',
    Anime4kShaderAsset.cnnMediumX2 => 'Anime4K_Upscale_CNN_x2_M.glsl',
    Anime4kShaderAsset.restoreCnnM => 'Anime4K_Restore_CNN_M.glsl',
    Anime4kShaderAsset.restoreCnnVl => 'Anime4K_Restore_CNN_VL.glsl',
    Anime4kShaderAsset.restoreCnnSoftM => 'Anime4K_Restore_CNN_Soft_M.glsl',
    Anime4kShaderAsset.restoreCnnSoftVl => 'Anime4K_Restore_CNN_Soft_VL.glsl',
    Anime4kShaderAsset.autoDownscalePreX2 => 'Anime4K_AutoDownscalePre_x2.glsl',
    Anime4kShaderAsset.autoDownscalePreX4 => 'Anime4K_AutoDownscalePre_x4.glsl',
    Anime4kShaderAsset.upscaleCnnX2Vl => 'Anime4K_Upscale_CNN_x2_VL.glsl',
    Anime4kShaderAsset.upscaleDenoiseCnnX2M =>
      'Anime4K_Upscale_Denoise_CNN_x2_M.glsl',
    Anime4kShaderAsset.upscaleDenoiseCnnX2Vl =>
      'Anime4K_Upscale_Denoise_CNN_x2_VL.glsl',
    Anime4kShaderAsset.adaptiveSharpen => 'adaptive-sharpen.glsl',
  };

  String get sha256 => switch (this) {
    Anime4kShaderAsset.clampHighlights =>
      '835229966F494343A29DD0E352CBB0D67F41FBD89BF7930C760DF80B9C8143A3',
    Anime4kShaderAsset.deblurOriginalX2 =>
      '8EEEA23F935D525AB3DCED29C9A44E47C702D0C56C9258D3CDA701285213B15B',
    Anime4kShaderAsset.cnnMediumX2 =>
      '249DC3BE467F556ED3361DEEA79F42BAC1AE57456C22588C2CC3C2EE8808909C',
    Anime4kShaderAsset.restoreCnnM =>
      'DD515C307D97D8E5C809F263DD94174CC5667B8C1299082CDFF14E6DDFC8D4BC',
    Anime4kShaderAsset.restoreCnnVl =>
      'DA18324507C31947943A4401DDCAEA669A027705C5D8F4675AECA8A671C2EEA7',
    Anime4kShaderAsset.restoreCnnSoftM =>
      'DF1CDC360D6FBFD51B6D6DEEC99AEFB747D0DE72CC1C0FF271CD48758A6A0C5A',
    Anime4kShaderAsset.restoreCnnSoftVl =>
      '05A5063819673F68A9359450D560B05DEE005067BDE76F2DAF10544A7C059F4E',
    Anime4kShaderAsset.autoDownscalePreX2 =>
      '9141668CED0B26512253E6396E805820716F35B57C92950D9DA489F8B96A7BA4',
    Anime4kShaderAsset.autoDownscalePreX4 =>
      'DADB7B713CFA1D810C55B5DEFF616072F3390E546FED1E6A54F80EA555F7B95D',
    Anime4kShaderAsset.upscaleCnnX2Vl =>
      'FF9028A58AAC9AD470ECBE379C1ACCF72443B348FA59EAC7AF1F091E333C733E',
    Anime4kShaderAsset.upscaleDenoiseCnnX2M =>
      'CA51390EABCA94ED3E1D9B40DC15B34045CC966F232BA9490AE0B4C1834D94F6',
    Anime4kShaderAsset.upscaleDenoiseCnnX2Vl =>
      'A0D50717724CD5C0AD5130D2A8FEC6A837BA250190039F71B933F61D953CAD04',
    Anime4kShaderAsset.adaptiveSharpen =>
      '827FB3D662AC9A91B4075E9117FE6E1DBC1C06D85959BA719CDB954DFB7FB8E4',
  };

  String get licenseAssetPath => 'assets/shaders/LICENSE';

  String get sourceUrl => this == Anime4kShaderAsset.adaptiveSharpen
      ? 'https://gist.github.com/igv/8a77e4eb8276753b54bb94c1c50c317e'
      : 'https://github.com/bloc97/Anime4K/tree/master/glsl';
}

class Anime4kPlan {
  const Anime4kPlan({
    required this.requestedMode,
    required this.effectiveMode,
    required this.shaderAssets,
    this.fallbackReason,
  });

  final Anime4kMode requestedMode;
  final Anime4kMode effectiveMode;
  final List<Anime4kShaderAsset> shaderAssets;
  final Anime4kFallbackReason? fallbackReason;

  bool get isEnabled => shaderAssets.isNotEmpty;
  bool get isFallback => fallbackReason != null;
}

/// Resolves a user preference into the shader chain that is actually safe to
/// use in the current runtime. This module intentionally has no Flutter or
/// libmpv dependency so fallback behavior remains unit-testable.
class Anime4kPolicy {
  const Anime4kPolicy._();

  static const packagedAssets = <Anime4kShaderAsset>{
    Anime4kShaderAsset.clampHighlights,
    Anime4kShaderAsset.deblurOriginalX2,
    Anime4kShaderAsset.cnnMediumX2,
    Anime4kShaderAsset.restoreCnnM,
    Anime4kShaderAsset.restoreCnnVl,
    Anime4kShaderAsset.restoreCnnSoftM,
    Anime4kShaderAsset.restoreCnnSoftVl,
    Anime4kShaderAsset.autoDownscalePreX2,
    Anime4kShaderAsset.autoDownscalePreX4,
    Anime4kShaderAsset.upscaleCnnX2Vl,
    Anime4kShaderAsset.upscaleDenoiseCnnX2M,
    Anime4kShaderAsset.upscaleDenoiseCnnX2Vl,
    Anime4kShaderAsset.adaptiveSharpen,
  };

  static Anime4kPlan resolve(
    Anime4kMode requestedMode, {
    Anime4kRuntimeIssue runtimeIssue = Anime4kRuntimeIssue.none,
    Set<Anime4kShaderAsset> availableAssets = packagedAssets,
  }) {
    if (requestedMode == Anime4kMode.off) {
      return const Anime4kPlan(
        requestedMode: Anime4kMode.off,
        effectiveMode: Anime4kMode.off,
        shaderAssets: [],
      );
    }

    final runtimeFallback = switch (runtimeIssue) {
      Anime4kRuntimeIssue.none => null,
      Anime4kRuntimeIssue.unsupportedPlatform =>
        Anime4kFallbackReason.unsupportedPlatform,
      Anime4kRuntimeIssue.hardwareDecodeIncompatible =>
        Anime4kFallbackReason.hardwareDecodeIncompatible,
      Anime4kRuntimeIssue.performanceBudgetExceeded =>
        Anime4kFallbackReason.performanceBudgetExceeded,
      Anime4kRuntimeIssue.nativeApplicationFailed =>
        Anime4kFallbackReason.nativeApplicationFailed,
    };
    if (runtimeFallback != null) {
      return Anime4kPlan(
        requestedMode: requestedMode,
        effectiveMode: Anime4kMode.off,
        shaderAssets: const [],
        fallbackReason: runtimeFallback,
      );
    }

    if (requestedMode == Anime4kMode.adaptiveSharpen) {
      if (availableAssets.contains(Anime4kShaderAsset.adaptiveSharpen)) {
        return const Anime4kPlan(
          requestedMode: Anime4kMode.adaptiveSharpen,
          effectiveMode: Anime4kMode.adaptiveSharpen,
          shaderAssets: [Anime4kShaderAsset.adaptiveSharpen],
        );
      }
      return const Anime4kPlan(
        requestedMode: Anime4kMode.adaptiveSharpen,
        effectiveMode: Anime4kMode.off,
        shaderAssets: [],
        fallbackReason: Anime4kFallbackReason.shaderAssetUnavailable,
      );
    }

    const fastChain = [Anime4kShaderAsset.clampHighlights];
    if (!availableAssets.contains(Anime4kShaderAsset.clampHighlights)) {
      return Anime4kPlan(
        requestedMode: requestedMode,
        effectiveMode: Anime4kMode.off,
        shaderAssets: const [],
        fallbackReason: Anime4kFallbackReason.shaderAssetUnavailable,
      );
    }

    if (requestedMode == Anime4kMode.fast) {
      return const Anime4kPlan(
        requestedMode: Anime4kMode.fast,
        effectiveMode: Anime4kMode.fast,
        shaderAssets: fastChain,
      );
    }

    final requestedChain = switch (requestedMode) {
      Anime4kMode.balanced => const [
        Anime4kShaderAsset.deblurOriginalX2,
        Anime4kShaderAsset.clampHighlights,
      ],
      Anime4kMode.highQuality => const [
        Anime4kShaderAsset.cnnMediumX2,
        Anime4kShaderAsset.clampHighlights,
      ],
      Anime4kMode.modeA => const [
        Anime4kShaderAsset.clampHighlights,
        Anime4kShaderAsset.restoreCnnM,
        Anime4kShaderAsset.cnnMediumX2,
        Anime4kShaderAsset.autoDownscalePreX2,
        Anime4kShaderAsset.autoDownscalePreX4,
        Anime4kShaderAsset.cnnMediumX2,
      ],
      Anime4kMode.modeAHq => const [
        Anime4kShaderAsset.clampHighlights,
        Anime4kShaderAsset.restoreCnnVl,
        Anime4kShaderAsset.upscaleCnnX2Vl,
        Anime4kShaderAsset.restoreCnnM,
        Anime4kShaderAsset.autoDownscalePreX2,
        Anime4kShaderAsset.autoDownscalePreX4,
        Anime4kShaderAsset.cnnMediumX2,
      ],
      Anime4kMode.modeB => const [
        Anime4kShaderAsset.clampHighlights,
        Anime4kShaderAsset.restoreCnnSoftM,
        Anime4kShaderAsset.cnnMediumX2,
        Anime4kShaderAsset.autoDownscalePreX2,
        Anime4kShaderAsset.autoDownscalePreX4,
        Anime4kShaderAsset.cnnMediumX2,
      ],
      Anime4kMode.modeBHq => const [
        Anime4kShaderAsset.clampHighlights,
        Anime4kShaderAsset.restoreCnnSoftVl,
        Anime4kShaderAsset.upscaleCnnX2Vl,
        Anime4kShaderAsset.restoreCnnSoftM,
        Anime4kShaderAsset.autoDownscalePreX2,
        Anime4kShaderAsset.autoDownscalePreX4,
        Anime4kShaderAsset.cnnMediumX2,
      ],
      Anime4kMode.modeCHq => const [
        Anime4kShaderAsset.clampHighlights,
        Anime4kShaderAsset.upscaleDenoiseCnnX2Vl,
        Anime4kShaderAsset.autoDownscalePreX2,
        Anime4kShaderAsset.autoDownscalePreX4,
        Anime4kShaderAsset.cnnMediumX2,
      ],
      Anime4kMode.off ||
      Anime4kMode.fast ||
      Anime4kMode.adaptiveSharpen => fastChain,
    };
    if (requestedChain.every(availableAssets.contains)) {
      return Anime4kPlan(
        requestedMode: requestedMode,
        effectiveMode: requestedMode,
        shaderAssets: requestedChain,
      );
    }

    // A complete high-cost chain is required; otherwise use the known-safe
    // fast chain and expose the fallback to the caller.
    return Anime4kPlan(
      requestedMode: requestedMode,
      effectiveMode: Anime4kMode.fast,
      shaderAssets: fastChain,
      fallbackReason: Anime4kFallbackReason.requestedProfileNotPackaged,
    );
  }
}

Anime4kMode? anime4kModeFromPersistedValue(String? value) => switch (value) {
  'off' => Anime4kMode.off,
  'fast' => Anime4kMode.fast,
  'balanced' => Anime4kMode.balanced,
  'highQuality' => Anime4kMode.highQuality,
  'adaptiveSharpen' => Anime4kMode.adaptiveSharpen,
  'modeA' => Anime4kMode.modeA,
  'modeAHq' => Anime4kMode.modeAHq,
  'modeB' => Anime4kMode.modeB,
  'modeBHq' => Anime4kMode.modeBHq,
  'modeCHq' => Anime4kMode.modeCHq,
  _ => null,
};
