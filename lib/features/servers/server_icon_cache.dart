import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../../core/cache/cove_image_cache_manager.dart';
import '../../core/network/cove_user_agent.dart';
import 'server.dart';

/// Keeps user-imported server icons available when their original host is
/// unavailable. Entries still participate in the user's image cache limit.
class ServerIconCache {
  ServerIconCache._();

  static const _maximumIconBytes = 1024 * 1024;
  static const _maximumAge = Duration(days: 3650);

  static String keyFor(String url) => 'server-icon:$url';

  static Map<String, String>? headersFor(Server server, String url) {
    final iconUri = Uri.tryParse(url);
    final serverUri = Uri.tryParse(server.url);
    if (iconUri == null || serverUri == null) return null;
    if (iconUri.scheme != serverUri.scheme ||
        iconUri.host != serverUri.host ||
        iconUri.port != serverUri.port) {
      return null;
    }
    return mediaServerAuthorizationHeaders(server);
  }

  static Future<void> prefetch(String url, http.Client client) async {
    final response = await client.send(
      http.Request('GET', Uri.parse(url))
        ..headers.addAll(withCovePlayerUserAgent()),
    );
    if (response.statusCode < 200 || response.statusCode >= 300) return;
    final declaredLength = int.tryParse(
      response.headers['content-length'] ?? '',
    );
    if (declaredLength != null && declaredLength > _maximumIconBytes) return;

    final bytes = <int>[];
    await for (final chunk in response.stream) {
      bytes.addAll(chunk);
      if (bytes.length > _maximumIconBytes) return;
    }
    if (bytes.isEmpty) return;
    await CoveImageCacheManager.instance.putFile(
      url,
      Uint8List.fromList(bytes),
      key: keyFor(url),
      maxAge: _maximumAge,
      fileExtension: _extensionFor(response.headers['content-type']),
    );
  }

  static String _extensionFor(String? contentType) {
    final type = contentType?.toLowerCase() ?? '';
    if (type.contains('png')) return 'png';
    if (type.contains('jpeg') || type.contains('jpg')) return 'jpg';
    if (type.contains('webp')) return 'webp';
    if (type.contains('gif')) return 'gif';
    return 'img';
  }
}
