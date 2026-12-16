/// Validation rules for OpenAI-compatible AI subtitle translation endpoints.
abstract final class AiSubtitleEndpointPolicy {
  static bool isLocalOrLanHost(String rawHost) {
    final host = rawHost
        .trim()
        .toLowerCase()
        .replaceAll('[', '')
        .replaceAll(']', '');
    if (host.isEmpty) return false;
    if (host == 'localhost' ||
        host == '127.0.0.1' ||
        host == '::1' ||
        host.endsWith('.local')) {
      return true;
    }
    final parts = host.split('.');
    if (parts.length == 4) {
      final a = int.tryParse(parts[0]);
      final b = int.tryParse(parts[1]);
      final c = int.tryParse(parts[2]);
      final d = int.tryParse(parts[3]);
      if (a != null &&
          b != null &&
          c != null &&
          d != null &&
          a >= 0 &&
          a <= 255 &&
          b >= 0 &&
          b <= 255 &&
          c >= 0 &&
          c <= 255 &&
          d >= 0 &&
          d <= 255) {
        if (a == 10 || a == 127) return true;
        if (a == 192 && b == 168) return true;
        if (a == 172 && b >= 16 && b <= 31) return true;
      }
    }
    return false;
  }

  static bool isValidApiBaseUrl(Uri? uri) {
    if (uri == null ||
        uri.host.trim().isEmpty ||
        uri.userInfo.isNotEmpty ||
        uri.hasQuery ||
        uri.hasFragment) {
      return false;
    }
    final scheme = uri.scheme.toLowerCase();
    if (scheme == 'https') return true;
    if (scheme == 'http') return isLocalOrLanHost(uri.host);
    return false;
  }

  static bool requiresApiKey(Uri uri) => !isLocalOrLanHost(uri.host);
}
