part of 'app_preferences.dart';

extension AppPreferencesProxy on AppPreferences {
  Map<CoveNetworkService, CoveProxyRoute> get networkProxyRoutes =>
      Map.unmodifiable(_networkProxyRoutes);

  CoveProxyRoute proxyRoute(CoveNetworkService service) =>
      _networkProxyRoutes[service] ?? const CoveProxyRoute();

  Map<String, Object?> exportProxyRoutesBackupJson() => {
    for (final entry in _networkProxyRoutes.entries)
      entry.key.name: entry.value.toJson(),
  };

  void validateProxyRoutesBackupJson(Map<String, dynamic> value) {
    for (final entry in value.entries) {
      if (!CoveNetworkService.values.any(
            (service) => service.name == entry.key,
          ) ||
          entry.value is! Map) {
        throw const FormatException('代理备份格式无效');
      }
      final raw = entry.value as Map;
      if (raw.keys.any(
            (key) =>
                key is! String ||
                !const {
                  'mode',
                  'host',
                  'port',
                  'username',
                  'password',
                  'bypassLan',
                  'proxyDomains',
                }.contains(key),
          ) ||
          raw['mode'] is! String ||
          raw['host'] != null && raw['host'] is! String ||
          raw['port'] != null && raw['port'] is! int ||
          raw['username'] != null && raw['username'] is! String ||
          raw['password'] != null && raw['password'] is! String ||
          raw['bypassLan'] != null && raw['bypassLan'] is! bool ||
          raw['proxyDomains'] != null && raw['proxyDomains'] is! List) {
        throw const FormatException('代理备份格式无效');
      }
      final route = CoveProxyRoute.fromJson(raw);
      if (route.mode == CoveProxyMode.direct ||
          !route.isConfigured ||
          route.mode.name != raw['mode']) {
        throw const FormatException('代理备份格式无效');
      }
    }
  }

  Future<void> restoreProxyRoutesBackupJson(Map<String, dynamic> value) async {
    validateProxyRoutesBackupJson(value);
    final routes = <CoveNetworkService, CoveProxyRoute>{
      for (final entry in value.entries)
        CoveNetworkService.values.firstWhere(
          (service) => service.name == entry.key,
        ): CoveProxyRoute.fromJson(
          entry.value,
        ),
    };
    await _storage.write(
      key: AppPreferences._networkProxyRoutesKey,
      value: jsonEncode({
        for (final entry in routes.entries)
          entry.key.name: entry.value.toJson(),
      }),
    );
    _networkProxyRoutes = Map.unmodifiable(routes);
    notifyListeners();
  }

  Future<void> setProxyRoute(
    CoveNetworkService service,
    CoveProxyRoute route,
  ) async {
    if (!route.isConfigured) {
      throw ArgumentError('代理配置需要有效的主机、端口和域名规则');
    }
    _networkProxyRoutes = Map.unmodifiable({
      ..._networkProxyRoutes,
      service: route,
    });
    notifyListeners();
    await _storage.write(
      key: AppPreferences._networkProxyRoutesKey,
      value: jsonEncode({
        for (final entry in _networkProxyRoutes.entries)
          entry.key.name: entry.value.toJson(),
      }),
    );
  }
}

Map<CoveNetworkService, CoveProxyRoute> _proxyRoutesFor(String? value) {
  if (value == null || value.isEmpty) return const {};
  try {
    final decoded = jsonDecode(value);
    if (decoded is! Map) return const {};
    final result = <CoveNetworkService, CoveProxyRoute>{};
    for (final service in CoveNetworkService.values) {
      final route = CoveProxyRoute.fromJson(decoded[service.name]);
      if (route.mode != CoveProxyMode.direct) result[service] = route;
    }
    return Map.unmodifiable(result);
  } on FormatException {
    return const {};
  }
}
