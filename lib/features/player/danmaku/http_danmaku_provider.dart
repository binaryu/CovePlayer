import 'dart:async';

import 'package:http/http.dart' as http;

import '../../../core/network/cove_http_client.dart';
import '../../../core/network/cove_user_agent.dart';
import 'danmaku_models.dart';
import 'danmaku_parser.dart';

/// Loads an XML danmaku sidecar from a remote HTTP(S) or loopback proxy URI.
class HttpDanmakuProvider implements DanmakuProvider {
  HttpDanmakuProvider(
    this.uri, {
    this.headers = const {},
    this.parser = const DanmakuXmlParser(),
    this.client,
  });

  final Uri uri;
  final Map<String, String> headers;
  final DanmakuXmlParser parser;
  final http.Client? client;

  @override
  DanmakuSource get source => DanmakuSource.localFile;

  @override
  Future<List<DanmakuComment>> load() async {
    final ownsClient = client == null;
    final activeClient = client ?? CoveNetworkSecurity.createClient();
    try {
      final response = await activeClient
          .get(uri, headers: withCovePlayerUserAgent(headers))
          .timeout(const Duration(seconds: 15));
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw http.ClientException(
          'HTTP ${response.statusCode} while loading danmaku.',
          uri,
        );
      }
      return parser.parse(decodeDanmakuBytes(response.bodyBytes));
    } finally {
      if (ownsClient) {
        activeClient.close();
      }
    }
  }
}
