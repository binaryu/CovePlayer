import 'dart:collection';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:http/http.dart' as http;

import '../../core/network/cove_user_agent.dart';
import '../../core/network/cove_http_client.dart';
import '../servers/server.dart';
import 'playback_target.dart';

/// Small, volatile cache for cropped Jellyfin Trickplay previews.
///
/// The server must explicitly advertise [TrickplayInfo]. No preview is shown
/// for an unsupported backend or a failed montage request.
class JellyfinTrickplayLoader {
  JellyfinTrickplayLoader({http.Client? client})
    : _client = client ?? CoveNetworkSecurity.createClient(),
      _ownsClient = client == null;

  static const _maximumImages = 18;
  final http.Client _client;
  final bool _ownsClient;
  final LinkedHashMap<String, Uint8List> _previewCache = LinkedHashMap();
  final LinkedHashMap<String, Uint8List> _montageCache = LinkedHashMap();

  Future<Uint8List?> load({
    required Server server,
    required PlaybackTarget target,
    required Duration position,
  }) async {
    final info = target.trickplay;
    if (server.kind != ServerKind.jellyfin || info == null) return null;
    final reportUrl = target.reportServerUrl.trim();
    final previewServer = reportUrl.isEmpty || reportUrl == server.url
        ? server
        : server.copyWith(url: reportUrl);
    final tile = (position.inMilliseconds ~/ info.intervalMilliseconds).clamp(
      0,
      1 << 30,
    );
    final serverKey =
        '${Uri.encodeComponent(previewServer.id)}:${Uri.encodeComponent(previewServer.url)}';
    final cacheKey =
        '$serverKey:${target.itemId}:${target.mediaSourceId}:${info.width}:${info.height}:${info.tileWidth}:${info.tileHeight}:${info.intervalMilliseconds}:$tile';
    final cached = _take(_previewCache, cacheKey);
    if (cached != null) return cached;
    final montageIndex = tile ~/ info.tilesPerSheet;
    final montageKey =
        '$serverKey:${target.itemId}:${target.mediaSourceId}:${info.width}:${info.height}:${info.tileWidth}:${info.tileHeight}:${info.intervalMilliseconds}:$montageIndex';
    var montage = _take(_montageCache, montageKey);
    if (montage == null) {
      final uri = _trickplayUri(previewServer, target, info, montageIndex);
      if (uri == null) return null;
      late final http.Response response;
      try {
        response = await _client
            .get(
              uri,
              headers: withCovePlayerUserAgent({
                'accept': 'image/jpeg',
                if (previewServer.token.isNotEmpty)
                  ...mediaServerAuthorizationHeaders(previewServer),
              }),
            )
            .timeout(const Duration(seconds: 6));
      } on Object {
        // Trickplay is an enhancement only. A network, timeout, or client
        // failure must leave the regular seek gesture fully usable.
        return null;
      }
      if (response.statusCode < 200 ||
          response.statusCode >= 300 ||
          !_looksLikeJpeg(response.bodyBytes)) {
        return null;
      }
      montage = response.bodyBytes;
      _put(_montageCache, montageKey, montage);
    }
    final preview = await _crop(
      montage,
      info: info,
      tile: tile % info.tilesPerSheet,
    );
    if (preview != null) _put(_previewCache, cacheKey, preview);
    return preview;
  }

  Uri? _trickplayUri(
    Server server,
    PlaybackTarget target,
    TrickplayInfo info,
    int montageIndex,
  ) {
    final base = Uri.tryParse(server.url);
    if (base == null ||
        base.host.isEmpty ||
        (base.scheme != 'http' && base.scheme != 'https')) {
      return null;
    }
    final basePath = base.path.replaceFirst(RegExp(r'/+$'), '');
    return base.replace(
      path:
          '$basePath/Videos/${Uri.encodeComponent(target.itemId)}/Trickplay/'
          '${info.width}/$montageIndex.jpg',
      queryParameters: {'MediaSourceId': target.mediaSourceId},
    );
  }

  Future<Uint8List?> _crop(
    Uint8List source, {
    required TrickplayInfo info,
    required int tile,
  }) async {
    if (tile < 0 || tile >= info.tilesPerSheet) return null;
    ui.Codec? codec;
    ui.Image? image;
    ui.Picture? picture;
    ui.Image? cropped;
    try {
      codec = await ui.instantiateImageCodec(source);
      final decoded = await codec.getNextFrame().then((frame) => frame.image);
      image = decoded;
      if (decoded.width <= 0 ||
          decoded.height <= 0 ||
          decoded.width % info.tileWidth != 0 ||
          decoded.height % info.tileHeight != 0) {
        return null;
      }
      final tileWidth = decoded.width / info.tileWidth;
      final tileHeight = decoded.height / info.tileHeight;
      if (tileWidth < 1 || tileHeight < 1) return null;
      final recorder = ui.PictureRecorder();
      final canvas = ui.Canvas(recorder);
      final row = tile ~/ info.tileWidth;
      final column = tile % info.tileWidth;
      canvas.drawImageRect(
        decoded,
        ui.Rect.fromLTWH(
          column * tileWidth,
          row * tileHeight,
          tileWidth,
          tileHeight,
        ),
        ui.Rect.fromLTWH(0, 0, tileWidth, tileHeight),
        ui.Paint(),
      );
      picture = recorder.endRecording();
      cropped = await picture.toImage(tileWidth.round(), tileHeight.round());
      final data = await cropped.toByteData(format: ui.ImageByteFormat.png);
      return data?.buffer.asUint8List();
    } catch (_) {
      return null;
    } finally {
      cropped?.dispose();
      picture?.dispose();
      image?.dispose();
      codec?.dispose();
    }
  }

  static bool _looksLikeJpeg(Uint8List bytes) =>
      bytes.length >= 3 &&
      bytes[0] == 0xff &&
      bytes[1] == 0xd8 &&
      bytes[2] == 0xff;

  Uint8List? _take(LinkedHashMap<String, Uint8List> cache, String key) {
    final value = cache.remove(key);
    if (value != null) cache[key] = value;
    return value;
  }

  void _put(
    LinkedHashMap<String, Uint8List> cache,
    String key,
    Uint8List value,
  ) {
    cache.remove(key);
    cache[key] = value;
    while (cache.length > _maximumImages) {
      cache.remove(cache.keys.first);
    }
  }

  void dispose() {
    _previewCache.clear();
    _montageCache.clear();
    if (_ownsClient) _client.close();
  }
}
