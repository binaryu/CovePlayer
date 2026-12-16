import 'dart:convert';
import 'dart:io';

import 'package:cryptography/cryptography.dart';

Future<void> main(List<String> args) async {
  final output = File(args.first);
  final env = Platform.environment;
  String read(String name) => env[name]?.trim() ?? '';
  final Map<String, dynamic> services;
  if (args.contains('--stdin')) {
    services = jsonDecode(
      await stdin.transform(utf8.decoder).join(),
    ) as Map<String, dynamic>;
  } else {
    services = {
      'tmdb': {'readAccessToken': read('COVE_TMDB_READ_ACCESS_TOKEN')},
      'trakt': {
        'clientId': read('COVE_TRAKT_CLIENT_ID'),
        'clientSecret': read('COVE_TRAKT_CLIENT_SECRET'),
      },
      'simkl': {'clientId': read('COVE_SIMKL_CLIENT_ID')},
      'dandanPlay': {
        'appId': read('COVE_DANDAN_PLAY_APP_ID'),
        'appSecret': read('COVE_DANDAN_PLAY_APP_SECRET'),
      },
      'sentry': {'dsn': read('COVE_SENTRY_DSN')},
    };
  }
  for (final name in ['trakt', 'dandanPlay']) {
    final fields = services[name] as Map;
    final configured = fields.entries
        .where((entry) => entry.key != 'baseUrl' && entry.value != '')
        .length;
    if (configured == 1) throw StateError('$name 需要同时配置 ID 和 Secret');
  }
  final cipher = AesGcm.with256bits();
  final key = await cipher.newSecretKey();
  final box = await cipher.encrypt(
    utf8.encode(jsonEncode(services)),
    secretKey: key,
  );
  await output.writeAsString(
    jsonEncode({
      'COVE_SERVICE_BUNDLE': base64Encode(box.concatenation()),
      'COVE_SERVICE_KEY': base64Encode(await key.extractBytes()),
    }),
  );
}
