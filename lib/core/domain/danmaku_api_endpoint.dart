enum DanmuApiProtocol { logVarV2, fongmi, dandanPlay }

/// A configured LogVar, FongMi, or official dandanplay deployment.
///
/// [baseUrl] may be a LogVar deployment root (including its optional token
/// path) or a FongMi endpoint ending in `/danmaku`. Only authentication query
/// parameters are retained (`token`, `api_key`, `apikey`, `key`, and
/// `access_token`); dynamic request parameters such as `name` and `episode`
/// are rejected so a copied request URL cannot pin matching to one episode.
/// Fragments and embedded credentials are always rejected.
class DanmuApiEndpoint {
  const DanmuApiEndpoint({
    required this.name,
    required this.baseUrl,
    this.enabled = true,
    this.appId = '',
    this.appSecret = '',
  });

  final String name;
  final String baseUrl;
  final bool enabled;
  final String appId;
  final String appSecret;

  Uri get uri => Uri.parse(baseUrl);

  String get displayName => name.trim().isEmpty ? uri.host : name.trim();

  DanmuApiProtocol get protocol {
    if (appId.trim().isNotEmpty && appSecret.trim().isNotEmpty) {
      return DanmuApiProtocol.dandanPlay;
    }
    final path = uri.path.toLowerCase().replaceFirst(RegExp(r'/+$'), '');
    return path.endsWith('/danmaku')
        ? DanmuApiProtocol.fongmi
        : DanmuApiProtocol.logVarV2;
  }

  DanmuApiEndpoint copyWith({
    String? name,
    String? baseUrl,
    bool? enabled,
    String? appId,
    String? appSecret,
  }) => DanmuApiEndpoint(
    name: name ?? this.name,
    baseUrl: baseUrl ?? this.baseUrl,
    enabled: enabled ?? this.enabled,
    appId: appId ?? this.appId,
    appSecret: appSecret ?? this.appSecret,
  );

  Map<String, Object?> toJson() => {
    'name': name,
    'baseUrl': baseUrl,
    'enabled': enabled,
    if (appId.isNotEmpty) 'appId': appId,
    if (appSecret.isNotEmpty) 'appSecret': appSecret,
  };

  static DanmuApiEndpoint? tryParse({
    required String name,
    required String baseUrl,
    bool enabled = true,
    String appId = '',
    String appSecret = '',
  }) {
    final normalized = _normalizeBaseUrl(baseUrl);
    if (normalized == null) return null;
    return DanmuApiEndpoint(
      name: name.trim(),
      baseUrl: normalized,
      enabled: enabled,
      appId: appId.trim(),
      appSecret: appSecret.trim(),
    );
  }

  static DanmuApiEndpoint? fromJson(Object? value) {
    if (value is! Map) return null;
    final rawName = value['name'];
    final rawBaseUrl = value['baseUrl'];
    final rawEnabled = value['enabled'];
    if (rawName is! String || rawBaseUrl is! String || rawEnabled is! bool) {
      return null;
    }
    final rawAppId = value['appId'];
    final rawAppSecret = value['appSecret'];
    return tryParse(
      name: rawName,
      baseUrl: rawBaseUrl,
      enabled: rawEnabled,
      appId: rawAppId is String ? rawAppId : '',
      appSecret: rawAppSecret is String ? rawAppSecret : '',
    );
  }

  static String? _normalizeBaseUrl(String input) {
    final candidate = input.trim();
    if (candidate.isEmpty) return null;
    final parsed = Uri.tryParse(candidate);
    if (parsed == null ||
        (parsed.scheme != 'http' && parsed.scheme != 'https') ||
        parsed.host.isEmpty ||
        parsed.hasFragment ||
        parsed.userInfo.isNotEmpty) {
      return null;
    }
    final queryParameters = parsed.queryParameters;
    const authenticationKeys = {
      'token',
      'api_key',
      'apikey',
      'key',
      'access_token',
    };
    if (queryParameters.keys.any(
      (key) => !authenticationKeys.contains(key.toLowerCase()),
    )) {
      return null;
    }
    final path = _normalizePath(parsed.path.replaceFirst(RegExp(r'/+$'), ''));
    return parsed
        .replace(
          path: path,
          queryParameters: queryParameters.isEmpty ? null : queryParameters,
          fragment: null,
        )
        .toString();
  }

  static String _normalizePath(String path) {
    final lowerCasePath = path.toLowerCase();
    if (lowerCasePath.endsWith('/danmaku')) return path;

    const knownApiSuffixes = [
      '/api/v2/fongmi/danmaku',
      '/api/v2/search/anime',
      '/api/v2/search/episodes',
      '/api/v2/match',
      '/api/v2/comment',
      '/api/v2/bangumi',
      '/api/v2',
    ];
    for (final suffix in knownApiSuffixes) {
      final suffixIndex = lowerCasePath.lastIndexOf(suffix);
      if (suffixIndex >= 0) {
        return path.substring(0, suffixIndex);
      }
    }
    return path;
  }
}
