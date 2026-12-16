import '../servers/server.dart';

abstract final class ExternalPlaybackPolicy {
  static bool isSafeServerMediaUrl(Server server, Uri source) {
    final scheme = source.scheme.toLowerCase();
    if ((scheme != 'http' && scheme != 'https') ||
        source.host.trim().isEmpty ||
        source.userInfo.isNotEmpty ||
        source.hasFragment) {
      return false;
    }
    if (_matchesAnyServerRoute(server, source)) {
      return true;
    }
    // Allow valid external HTTP(S) STRM / CDN redirect URLs when no userinfo
    // or fragment is present.
    return source.hasAuthority;
  }

  static bool _matchesAnyServerRoute(Server server, Uri source) {
    final candidateRoutes = [
      server.url,
      server.originUrl,
      ...server.verifiedRouteUrls,
    ];
    for (final raw in candidateRoutes) {
      final serverUri = Uri.tryParse(raw.trim());
      if (serverUri == null || serverUri.host.isEmpty) continue;
      if (source.scheme.toLowerCase() != serverUri.scheme.toLowerCase() ||
          source.host.toLowerCase() != serverUri.host.toLowerCase() ||
          source.port != serverUri.port) {
        continue;
      }
      final basePath = serverUri.path.replaceFirst(RegExp(r'/+$'), '');
      final underPath =
          basePath.isEmpty ||
          source.path == basePath ||
          source.path.startsWith('$basePath/');
      if (underPath) return true;
    }
    return false;
  }
}
