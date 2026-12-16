/// Shared subtitle policy used by timeline parsing and native playback.
///
/// Native backends receive [platformParameters] through the existing Media3
/// PlatformView contract so the product limits are defined in one place.
abstract final class SubtitlePlaybackPolicy {
  static const maximumSubtitleBytes = 8 * 1024 * 1024;
  static const maximumVobSubBytes = 32 * 1024 * 1024;
  static const maximumTimelineCues = 20000;
  static const fallbackFontFamily = 'HarmonyOS Sans SC';
  static const fallbackFontAsset = 'assets/fonts/HarmonyOS_Sans_SC_Regular.ttf';

  static const platformParameters = <String, Object>{
    'maximumSubtitleBytes': maximumSubtitleBytes,
    'fallbackFontAsset': fallbackFontAsset,
  };

  static Map<String, Object> platformParametersFor(String? customFontPath) => {
    ...platformParameters,
    if (customFontPath != null && customFontPath.isNotEmpty)
      'customFontPath': customFontPath,
  };
}
