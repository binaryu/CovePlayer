import 'package:package_info_plus/package_info_plus.dart';

/// Provides the build version shown to users and included in explicit local
/// playback support bundles. It never includes server or media identifiers.
class CoveAppVersion {
  const CoveAppVersion._();

  static const releaseVersion = '0.1.0';
  static const releaseStage = 'stable';
  static const fallback = releaseVersion;
  static const _buildVersion = String.fromEnvironment('COVE_BUILD_VERSION');

  static String format(String version, {String buildNumber = ''}) {
    final normalized = version.trim();
    if (!RegExp(r'^\d+\.\d+\.\d+(?:-[a-f0-9]{9})?$').hasMatch(normalized) ||
        (buildNumber.isNotEmpty && !RegExp(r'^\d+$').hasMatch(buildNumber))) {
      return fallback;
    }
    return buildNumber.isEmpty ? normalized : '$normalized+$buildNumber';
  }

  static Future<String> load() async {
    if (_buildVersion.isNotEmpty) return _buildVersion;
    try {
      final info = await PackageInfo.fromPlatform();
      return format(info.version, buildNumber: info.buildNumber);
    } on Object {
      return fallback;
    }
  }

  /// Returns a stable three-part version for the independent release channel.
  /// Platform metadata is ignored because it is not part of a GitHub tag.
  static Future<String> loadReleaseVersion() async {
    try {
      final info = await PackageInfo.fromPlatform();
      final candidate = info.version.trim();
      if (RegExp(r'^\d+\.\d+\.\d+$').hasMatch(candidate)) {
        return candidate;
      }
    } on Object {
      // The checked-in fallback still makes a bounded, stable comparison.
    }
    return releaseVersion;
  }
}
