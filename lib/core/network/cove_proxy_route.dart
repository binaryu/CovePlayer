import 'dart:convert';

enum CoveNetworkService {
  mediaServer,
  webDav,
  metadata,
  danmaku,
  updates,
  trakt,
  simkl,
  iconCatalog,
}

enum CoveProxyMode { direct, system, http, socks5 }

class CoveProxyRoute {
  const CoveProxyRoute({
    this.mode = CoveProxyMode.direct,
    this.host = '',
    this.port = 0,
    this.username = '',
    this.password = '',
    this.bypassLan = false,
    this.proxyDomains = const [],
  });

  factory CoveProxyRoute.fromJson(Object? value) {
    if (value is! Map) return const CoveProxyRoute();
    final modeName = value['mode'];
    final mode = modeName is String
        ? CoveProxyMode.values
              .where((item) => item.name == modeName)
              .firstOrNull
        : null;
    final host = value['host'] is String
        ? (value['host'] as String).trim()
        : '';
    final port = value['port'] is num ? (value['port'] as num).toInt() : 0;
    final username = value['username'] is String
        ? value['username'] as String
        : '';
    final password = value['password'] is String
        ? value['password'] as String
        : '';
    final bypassLan = value['bypassLan'] == true;
    final domains = value['proxyDomains'];
    if (domains != null &&
        (domains is! List ||
            domains.length > 32 ||
            domains.any(
              (domain) => domain is! String || !isValidProxyDomain(domain),
            ))) {
      return const CoveProxyRoute();
    }
    if (mode == null || host.length > 255 || port < 0 || port > 65535) {
      return const CoveProxyRoute();
    }
    return CoveProxyRoute(
      mode: mode,
      host: host,
      port: port,
      username: username,
      password: password,
      bypassLan: bypassLan,
      proxyDomains: domains == null
          ? const []
          : List<String>.unmodifiable(domains.cast<String>()),
    );
  }

  final CoveProxyMode mode;
  final String host;
  final int port;
  final String username;
  final String password;
  final bool bypassLan;
  final List<String> proxyDomains;

  bool get isConfigured =>
      (mode != CoveProxyMode.http && mode != CoveProxyMode.socks5 ||
          (host.isNotEmpty && port > 0)) &&
      (mode != CoveProxyMode.socks5 ||
          (password.isEmpty || username.isNotEmpty) &&
              utf8.encode(username).length <= 255 &&
              utf8.encode(password).length <= 255) &&
      proxyDomains.length <= 32 &&
      proxyDomains.every(isValidProxyDomain);

  bool shouldBypass(Uri uri) {
    final destination = uri.host.toLowerCase();
    if (bypassLan && isLanProxyDestination(destination)) return true;
    return proxyDomains.isNotEmpty &&
        !proxyDomains.any((domain) {
          final suffix = domain.toLowerCase();
          return destination == suffix || destination.endsWith('.$suffix');
        });
  }

  Map<String, Object?> toJson() => {
    'mode': mode.name,
    if (host.isNotEmpty) 'host': host,
    if (port > 0) 'port': port,
    if (username.isNotEmpty) 'username': username,
    if (password.isNotEmpty) 'password': password,
    if (bypassLan) 'bypassLan': true,
    if (proxyDomains.isNotEmpty) 'proxyDomains': proxyDomains,
  };
}

bool isValidProxyDomain(String domain) =>
    domain.isNotEmpty &&
    domain.length <= 253 &&
    domain == domain.trim() &&
    !domain.startsWith('.') &&
    !domain.endsWith('.') &&
    RegExp(r'^[a-zA-Z0-9-]+(\.[a-zA-Z0-9-]+)*$').hasMatch(domain);

bool isLanProxyDestination(String host) {
  if (host == 'localhost' ||
      host.endsWith('.local') ||
      !host.contains('.') && !host.contains(':')) {
    return true;
  }
  final parts = host.split('.').map(int.tryParse).toList();
  if (parts.length == 4 &&
      parts.every((part) => part != null && part >= 0 && part <= 255)) {
    final first = parts[0]!;
    final second = parts[1]!;
    return first == 10 ||
        first == 127 ||
        first == 192 && second == 168 ||
        first == 172 && second >= 16 && second <= 31 ||
        first == 169 && second == 254;
  }
  final ipv6 = host.replaceAll('[', '').replaceAll(']', '').toLowerCase();
  return ipv6 == '::1' ||
      ipv6.startsWith('fc') ||
      ipv6.startsWith('fd') ||
      ipv6.startsWith('fe8') ||
      ipv6.startsWith('fe9') ||
      ipv6.startsWith('fea') ||
      ipv6.startsWith('feb');
}
