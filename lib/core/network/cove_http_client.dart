import 'package:http/http.dart' as http;

import 'cove_proxy_route.dart';

import 'cove_http_client_stub.dart'
    if (dart.library.io) 'cove_http_client_io.dart'
    as implementation;

export 'cove_proxy_route.dart';

/// Shared certificate policy for CovePlayer-owned server and WebDAV traffic.
///
/// Self-signed/private servers can opt in through the explicit setting.
/// Third-party clients (TMDB, danmaku and update checks) do not use this
/// factory and therefore retain their platform certificate policy.
abstract final class CoveNetworkSecurity {
  static bool _ignoreInvalidCertificates = false;
  static Map<CoveNetworkService, CoveProxyRoute> _proxyRoutes = const {};

  static bool get ignoreInvalidCertificates => _ignoreInvalidCertificates;

  static void setIgnoreInvalidCertificates(bool value) {
    _ignoreInvalidCertificates = value;
  }

  static void setProxyRoutes(Map<CoveNetworkService, CoveProxyRoute> value) {
    _proxyRoutes = Map.unmodifiable(value);
  }

  static CoveProxyRoute routeFor(CoveNetworkService service) =>
      _proxyRoutes[service] ?? const CoveProxyRoute();

  static http.Client createClient({
    CoveNetworkService service = CoveNetworkService.mediaServer,
    bool allowInvalidCertificates = true,
  }) => implementation.createClient(
    () => allowInvalidCertificates && _ignoreInvalidCertificates,
    () => routeFor(service),
  );
}
