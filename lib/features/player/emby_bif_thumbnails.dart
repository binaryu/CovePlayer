import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../../core/network/cove_http_client.dart';
import '../../core/network/cove_user_agent.dart';
import '../servers/server.dart';
import 'playback_target.dart';

/// Parsed index for a Roku/Emby `.bif` (Base Index Frame) preview archive.
class EmbyBifIndex {
  EmbyBifIndex._(this._data, this._view, this.frameCount, this._multiplierMs);

  static const _magic = <int>[0x89, 0x42, 0x49, 0x46, 0x0d, 0x0a, 0x1a, 0x0a];
  static const _headerSize = 64;
  static const _maximumFrames = 200000;

  final Uint8List _data;
  final ByteData _view;
  final int frameCount;
  final int _multiplierMs;

  static EmbyBifIndex? parse(Uint8List bytes) {
    if (bytes.length < _headerSize + 8) return null;
    for (var i = 0; i < _magic.length; i++) {
      if (bytes[i] != _magic[i]) return null;
    }
    final view = ByteData.sublistView(bytes);
    final imageCount = view.getUint32(12, Endian.little);
    if (imageCount <= 0 || imageCount > _maximumFrames) return null;
    final rawMultiplier = view.getUint32(16, Endian.little);
    final multiplierMs = rawMultiplier == 0 ? 1000 : rawMultiplier;
    final tableBytes = (imageCount + 1) * 8;
    final dataStart = _headerSize + tableBytes;
    if (dataStart > bytes.length) return null;

    var previousOffset = view.getUint32(_headerSize + 4, Endian.little);
    if (previousOffset < dataStart || previousOffset > bytes.length) {
      return null;
    }
    for (var i = 0; i < imageCount; i++) {
      final entryPos = _headerSize + i * 8;
      final nextPos = entryPos + 8;
      final nextOffset = view.getUint32(nextPos + 4, Endian.little);
      if (nextOffset < previousOffset || nextOffset > bytes.length) {
        return null;
      }
      previousOffset = nextOffset;
    }
    return EmbyBifIndex._(bytes, view, imageCount, multiplierMs);
  }

  /// Returns the JPEG frame bytes nearest to [position] at or before it.
  Uint8List? frameAt(Duration position) {
    final targetMs = position.inMilliseconds.clamp(0, 1 << 62);
    var low = 0;
    var high = frameCount - 1;
    var best = 0;
    while (low <= high) {
      final mid = (low + high) >> 1;
      final timestamp = _view.getUint32(_headerSize + mid * 8, Endian.little);
      if (timestamp * _multiplierMs <= targetMs) {
        best = mid;
        low = mid + 1;
      } else {
        high = mid - 1;
      }
    }
    final offset = _headerSize + best * 8 + 4;
    final start = _view.getUint32(offset, Endian.little);
    final end = _view.getUint32(offset + 8, Endian.little);
    if (end <= start) return null;
    // 单张预览可能被图片缓存持有，避免它继续引用已淘汰的整个归档。
    return _data.sublist(start, end);
  }
}

/// Bounded volatile cache for Emby `.bif` timeline seek preview archives.
class EmbyBifThumbnailLoader {
  EmbyBifThumbnailLoader({http.Client? client})
    : _client = client ?? CoveNetworkSecurity.createClient(),
      _externalClient =
          client ??
          CoveNetworkSecurity.createClient(allowInvalidCertificates: false),
      _ownsClient = client == null;

  static const _maximumIndexes = 4;
  static const _maximumArchiveBytes = 32 * 1024 * 1024;
  static const _maximumCacheBytes = 64 * 1024 * 1024;
  static const _maximumNegativeKeys = 32;
  final http.Client _client;
  final http.Client _externalClient;
  final bool _ownsClient;
  final LinkedHashMap<String, EmbyBifIndex> _indexCache = LinkedHashMap();
  final LinkedHashSet<String> _unavailableKeys = LinkedHashSet();
  final Map<String, Future<EmbyBifIndex?>> _inFlight = {};

  Future<Uint8List?> load({
    required Server server,
    required PlaybackTarget target,
    required Duration position,
  }) async {
    if (server.kind != ServerKind.emby) return null;
    final reportUrl = target.reportServerUrl.trim();
    final previewServer = reportUrl.isEmpty || reportUrl == server.url
        ? server
        : server.copyWith(url: reportUrl);
    final key =
        '${Uri.encodeComponent(previewServer.id)}:${Uri.encodeComponent(previewServer.url)}:${target.itemId}:${target.mediaSourceId}';
    if (_unavailableKeys.contains(key)) return null;

    var index = _take(_indexCache, key);
    if (index == null) {
      final pending = _inFlight[key];
      if (pending != null) {
        index = await pending;
      } else {
        final future = _fetchIndex(previewServer, target);
        _inFlight[key] = future;
        try {
          index = await future;
          if (!identical(_inFlight[key], future)) return null;
          if (index != null) {
            _put(_indexCache, key, index);
          } else {
            _markUnavailable(key);
          }
        } finally {
          if (identical(_inFlight[key], future)) {
            _inFlight.remove(key);
          }
        }
      }
    }
    return index?.frameAt(position);
  }

  Future<EmbyBifIndex?> _fetchIndex(
    Server server,
    PlaybackTarget target,
  ) async {
    final base = Uri.tryParse(server.url);
    if (base == null ||
        base.host.isEmpty ||
        (base.scheme != 'http' && base.scheme != 'https')) {
      return null;
    }
    final headers = withCovePlayerUserAgent({
      if (server.token.isNotEmpty) ...mediaServerAuthorizationHeaders(server),
    });
    final query = <String, String>{
      'Width': '320',
      if (target.mediaSourceId.isNotEmpty)
        'MediaSourceId': target.mediaSourceId,
    };

    final basePath = base.path.replaceFirst(RegExp(r'/+$'), '');
    final directUri = base.replace(
      path: '$basePath/Videos/${Uri.encodeComponent(target.itemId)}/index.bif',
      queryParameters: query,
    );
    final direct = await _download(directUri, base, headers);
    final directIndex = direct == null
        ? null
        : EmbyBifIndex.parse(direct.bytes);
    if (directIndex != null) return directIndex;

    final thumbnailSetUri = base.replace(
      path:
          '$basePath/Items/${Uri.encodeComponent(target.itemId)}/ThumbnailSet',
      queryParameters: query,
    );
    try {
      final response = await _download(
        thumbnailSetUri,
        base,
        headers,
        timeout: const Duration(seconds: 8),
      );
      if (response == null) return null;
      final asBif = EmbyBifIndex.parse(response.bytes);
      if (asBif != null) return asBif;
      final decoded = jsonDecode(utf8.decode(response.bytes));
      if (decoded is Map && decoded['BifUrl'] is String) {
        final bifUrl = (decoded['BifUrl'] as String).trim();
        if (bifUrl.isNotEmpty) {
          final parsed = Uri.tryParse(bifUrl);
          if (parsed == null) return null;
          var uri = response.uri.resolveUri(parsed);
          if (!parsed.hasScheme &&
              !parsed.hasAuthority &&
              response.uri == thumbnailSetUri) {
            final path = parsed.path.startsWith('/')
                ? parsed.path
                : '/${parsed.path}';
            uri = uri.replace(
              path: basePath.isNotEmpty && !path.startsWith('$basePath/')
                  ? '$basePath$path'
                  : path,
            );
          }
          final archive = await _download(uri, base, headers);
          return archive == null ? null : EmbyBifIndex.parse(archive.bytes);
        }
      }
    } on Object {
      // Preview thumbnails are best-effort only.
    }
    return null;
  }

  Future<({Uri uri, Uint8List bytes})?> _download(
    Uri uri,
    Uri server,
    Map<String, String> headers, {
    Duration timeout = const Duration(seconds: 10),
  }) async {
    final abort = Completer<void>();
    final timer = Timer(timeout, abort.complete);
    try {
      for (var redirects = 0; redirects <= 5; redirects++) {
        if ((uri.scheme != 'http' && uri.scheme != 'https') ||
            uri.host.isEmpty ||
            uri.userInfo.isNotEmpty) {
          return null;
        }
        final sameOrigin = uri.origin == server.origin;
        final request =
            http.AbortableRequest('GET', uri, abortTrigger: abort.future)
              ..followRedirects = false
              ..headers.addAll(
                sameOrigin ? headers : withCovePlayerUserAgent(),
              );
        final response = await (sameOrigin ? _client : _externalClient).send(
          request,
        );
        if (const {301, 302, 303, 307, 308}.contains(response.statusCode)) {
          await response.stream.listen((_) {}).cancel();
          final location = response.headers['location'];
          if (location == null) return null;
          uri = uri.resolve(location);
          continue;
        }
        if (response.statusCode < 200 ||
            response.statusCode >= 300 ||
            (response.contentLength ?? 0) > _maximumArchiveBytes) {
          await response.stream.listen((_) {}).cancel();
          return null;
        }
        final bytes = BytesBuilder(copy: false);
        await for (final chunk in response.stream) {
          if (chunk.length > _maximumArchiveBytes - bytes.length) return null;
          bytes.add(chunk);
        }
        return (uri: uri, bytes: bytes.takeBytes());
      }
      return null;
    } on Object {
      return null;
    } finally {
      timer.cancel();
    }
  }

  EmbyBifIndex? _take(LinkedHashMap<String, EmbyBifIndex> cache, String key) {
    final value = cache.remove(key);
    if (value != null) cache[key] = value;
    return value;
  }

  void _put(
    LinkedHashMap<String, EmbyBifIndex> cache,
    String key,
    EmbyBifIndex value,
  ) {
    cache.remove(key);
    cache[key] = value;
    var bytes = cache.values.fold<int>(
      0,
      (sum, entry) => sum + entry._data.length,
    );
    while (cache.length > _maximumIndexes || bytes > _maximumCacheBytes) {
      bytes -= cache.remove(cache.keys.first)!._data.length;
    }
  }

  void _markUnavailable(String key) {
    _unavailableKeys.remove(key);
    _unavailableKeys.add(key);
    while (_unavailableKeys.length > _maximumNegativeKeys) {
      _unavailableKeys.remove(_unavailableKeys.first);
    }
  }

  void dispose() {
    _indexCache.clear();
    _unavailableKeys.clear();
    _inFlight.clear();
    if (_ownsClient) {
      _client.close();
      _externalClient.close();
    }
  }
}
