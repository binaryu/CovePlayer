import 'package:flutter_test/flutter_test.dart';

import 'package:cove_player/core/config/cove_app_config.dart';

void main() {
  test('parses the unified service configuration', () {
    final config = CoveAppConfig.fromJson({
      'tmdb': {'readAccessToken': 'tmdb-token'},
      'dandanPlay': {
        'baseUrl': 'https://api.dandanplay.net',
        'appId': 'app-id',
        'appSecret': 'app-secret',
      },
      'sentry': {'dsn': 'https://public@example.ingest.sentry.io/1'},
    });

    expect(config.tmdbReadAccessToken, 'tmdb-token');
    expect(config.dandanPlayBaseUrl, 'https://api.dandanplay.net');
    expect(config.hasDandanPlayCredentials, isTrue);
    expect(config.sentryDsn, 'https://public@example.ingest.sentry.io/1');
  });

  test('uses safe defaults for missing configuration', () {
    final config = CoveAppConfig.fromJson(const {});

    expect(config.tmdbReadAccessToken, isEmpty);
    expect(config.dandanPlayBaseUrl, 'https://api.dandanplay.net');
    expect(config.hasDandanPlayCredentials, isFalse);
    expect(config.sentryDsn, isEmpty);
  });
}
