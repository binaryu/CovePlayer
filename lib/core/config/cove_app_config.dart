import 'dart:convert';

import 'package:cryptography/cryptography.dart';

/// Build-time application service configuration.
///
/// The local JSON file is consumed by the release tooling and is never added
/// to the Flutter asset bundle. Values are compiled into the application so a
/// public package does not expose the configuration as a loose file.
class CoveAppConfig {
  const CoveAppConfig({
    this.tmdbReadAccessToken = '',
    this.dandanPlayBaseUrl = 'https://api.dandanplay.net',
    this.dandanPlayAppId = '',
    this.dandanPlayAppSecret = '',
    this.traktClientId = '',
    this.traktClientSecret = '',
    this.simklClientId = '',
    this.sentryDsn = '',
  });

  final String tmdbReadAccessToken;
  final String dandanPlayBaseUrl;
  final String dandanPlayAppId;
  final String dandanPlayAppSecret;
  final String traktClientId;
  final String traktClientSecret;
  final String simklClientId;
  final String sentryDsn;

  bool get hasDandanPlayCredentials =>
      dandanPlayAppId.isNotEmpty && dandanPlayAppSecret.isNotEmpty;
  bool get hasTraktCredentials =>
      traktClientId.isNotEmpty && traktClientSecret.isNotEmpty;
  bool get hasSimklClientId => simklClientId.isNotEmpty;

  static Future<CoveAppConfig> load() async {
    const payload = String.fromEnvironment('COVE_SERVICE_BUNDLE');
    const key = String.fromEnvironment('COVE_SERVICE_KEY');
    if (payload.isEmpty && key.isEmpty) return const CoveAppConfig();
    final cipher = AesGcm.with256bits();
    final box = SecretBox.fromConcatenation(
      base64Decode(payload),
      nonceLength: cipher.nonceLength,
      macLength: cipher.macAlgorithm.macLength,
    );
    final bytes = await cipher.decrypt(
      box,
      secretKey: SecretKey(base64Decode(key)),
    );
    return fromJson(jsonDecode(utf8.decode(bytes)));
  }

  static CoveAppConfig fromJson(Object? value) {
    if (value is! Map) return const CoveAppConfig();
    final tmdb = value['tmdb'];
    final dandan = value['dandanPlay'];
    final sentry = value['sentry'];
    final trakt = value['trakt'];
    final simkl = value['simkl'];
    String read(Object? source, String key) =>
        source is Map && source[key] is String
        ? (source[key] as String).trim()
        : '';
    final baseUrl = read(dandan, 'baseUrl');
    return CoveAppConfig(
      tmdbReadAccessToken: read(tmdb, 'readAccessToken'),
      dandanPlayBaseUrl: baseUrl.isEmpty
          ? 'https://api.dandanplay.net'
          : baseUrl,
      dandanPlayAppId: read(dandan, 'appId'),
      dandanPlayAppSecret: read(dandan, 'appSecret'),
      traktClientId: read(trakt, 'clientId'),
      traktClientSecret: read(trakt, 'clientSecret'),
      simklClientId: read(simkl, 'clientId'),
      sentryDsn: read(sentry, 'dsn'),
    );
  }
}
