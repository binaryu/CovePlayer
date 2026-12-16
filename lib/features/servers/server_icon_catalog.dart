import 'dart:async';
import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;

import '../../core/network/cove_user_agent.dart';
import '../../core/network/cove_http_client.dart';
import '../../core/network/server_http_error_message.dart';
import '../../core/storage/cove_secure_storage.dart';
import 'server_icon_cache.dart';

abstract class ServerIconCatalogStore {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
  Future<void> delete(String key);
}

class SecureServerIconCatalogStore implements ServerIconCatalogStore {
  SecureServerIconCatalogStore({FlutterSecureStorage? storage})
    : _storage = storage ?? coveSecureStorage;

  final FlutterSecureStorage _storage;

  @override
  Future<String?> read(String key) => _storage.read(key: key);

  @override
  Future<void> write(String key, String value) =>
      _storage.write(key: key, value: value);

  @override
  Future<void> delete(String key) => _storage.delete(key: key);
}

typedef ServerIconImagePrefetcher = Future<void> Function(String url);

class ServerIconEntry {
  const ServerIconEntry({required this.name, required this.url});

  final String name;
  final String url;

  Map<String, String> toJson() => {'name': name, 'url': url};

  static ServerIconEntry? fromJson(Object? value) {
    if (value is! Map || value['name'] is! String || value['url'] is! String) {
      return null;
    }
    final name = (value['name'] as String).trim();
    final url = (value['url'] as String).trim();
    final uri = Uri.tryParse(url);
    if (name.isEmpty || uri == null || !uri.hasScheme || uri.host.isEmpty) {
      return null;
    }
    if (uri.scheme != 'https') return null;
    return ServerIconEntry(name: name, url: uri.toString());
  }
}

class ServerIconPack {
  const ServerIconPack({
    required this.sourceUrl,
    required this.name,
    required this.description,
    required this.icons,
  });

  final String sourceUrl;
  final String name;
  final String description;
  final List<ServerIconEntry> icons;

  Map<String, Object> toJson() => {
    'sourceUrl': sourceUrl,
    'name': name,
    'description': description,
    'icons': icons.map((icon) => icon.toJson()).toList(growable: false),
  };

  static ServerIconPack? fromStoredJson(Object? value) {
    if (value is! Map ||
        value['sourceUrl'] is! String ||
        value['name'] is! String ||
        value['icons'] is! List) {
      return null;
    }
    final sourceUrl = (value['sourceUrl'] as String).trim();
    final name = (value['name'] as String).trim();
    final icons = (value['icons'] as List)
        .map(ServerIconEntry.fromJson)
        .whereType<ServerIconEntry>()
        .toList(growable: false);
    if (sourceUrl.isEmpty || name.isEmpty || icons.isEmpty) return null;
    final uri = Uri.tryParse(sourceUrl);
    if (uri == null || uri.scheme != 'https' || uri.host.isEmpty) return null;
    return ServerIconPack(
      sourceUrl: uri.toString(),
      name: name,
      description: value['description'] is String
          ? (value['description'] as String).trim()
          : '',
      icons: icons,
    );
  }

  static ServerIconPack parse(String sourceUrl, String body) {
    final normalizedBody = body.startsWith('\ufeff') ? body.substring(1) : body;
    final decoded = jsonDecode(normalizedBody);
    if (decoded is! Map) throw const FormatException('图标包格式无效');
    final name = decoded['name'];
    final description = decoded['description'];
    final rawIcons = decoded['icons'];
    if (name is! String || rawIcons is! List) {
      throw const FormatException('图标包缺少名称或图标列表');
    }
    final icons = rawIcons
        .map(ServerIconEntry.fromJson)
        .whereType<ServerIconEntry>()
        .toList(growable: false);
    if (name.trim().isEmpty || icons.isEmpty) {
      throw const FormatException('图标包没有可用图标');
    }
    return ServerIconPack(
      sourceUrl: sourceUrl,
      name: name.trim(),
      description: description is String ? description.trim() : '',
      icons: icons,
    );
  }
}

class ServerIconCatalog {
  ServerIconCatalog({
    http.Client? client,
    ServerIconCatalogStore? storage,
    ServerIconImagePrefetcher? prefetchIcon,
  }) : _client =
           client ??
           CoveNetworkSecurity.createClient(
             service: CoveNetworkService.iconCatalog,
           ),
       _storage = storage ?? SecureServerIconCatalogStore() {
    _prefetchIcon =
        prefetchIcon ?? ((url) => ServerIconCache.prefetch(url, _client));
  }

  static const _packsKey = 'server_icon_packs_v1';
  static const _prefetchIconLimit = 200;
  static const builtInSourceUrl =
      'https://raw.githubusercontent.com/lige47/QuanX-icon-rule/refs/heads/main/lige-emby-icon.json';
  final http.Client _client;
  final ServerIconCatalogStore _storage;
  late final ServerIconImagePrefetcher _prefetchIcon;

  Future<List<ServerIconPack>> load({bool ensureBuiltIn = true}) async {
    final packs = await _packs();
    if (!ensureBuiltIn) return packs;
    if (packs.any((pack) => pack.sourceUrl == builtInSourceUrl)) {
      return packs;
    }
    try {
      final builtIn = await fetch(builtInSourceUrl);
      final updated = [...packs, builtIn];
      await _writePacks(updated);
      return updated;
    } on Object {
      // The built-in catalog is online data. Existing snapshots remain usable
      // when it cannot be reached during startup.
      return packs;
    }
  }

  static bool isBuiltIn(ServerIconPack pack) =>
      pack.sourceUrl == builtInSourceUrl;

  Future<ServerIconPack> add(String sourceUrl) async {
    final source = _validatedSource(sourceUrl);
    final pack = await fetch(source);
    final existing = await _packs();
    final updated = [
      ...existing.where((item) => item.sourceUrl != source),
      pack,
    ];
    await _writePacks(updated);
    unawaited(_prefetchPacks([pack]));
    return pack;
  }

  /// Replaces the saved snapshot only after its source has been fetched and
  /// parsed successfully, so a transient failure leaves the usable pack intact.
  Future<ServerIconPack> refresh(String sourceUrl) async {
    final source = _validatedSource(sourceUrl);
    final pack = await fetch(source);
    final existing = await _packs();
    if (!existing.any((item) => item.sourceUrl == source)) {
      throw const FormatException('图标包不存在');
    }
    await _writePacks([
      for (final item in existing) item.sourceUrl == source ? pack : item,
    ]);
    unawaited(_prefetchPacks([pack]));
    return pack;
  }

  Future<void> remove(String sourceUrl) async {
    final source = _validatedSource(sourceUrl);
    final packs = await _packs();
    await _writePacks(
      packs.where((pack) => pack.sourceUrl != source).toList(growable: false),
    );
  }

  Future<ServerIconPack> fetch(String sourceUrl) async {
    final source = _validatedSource(sourceUrl);
    final response = await _client.get(
      Uri.parse(source),
      headers: withCovePlayerUserAgent(),
    );
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw FormatException(
        '图标包请求失败：${serverHttpErrorMessage(response.statusCode)}',
      );
    }
    final contentType = response.headers['content-type']?.toLowerCase() ?? '';
    if (contentType.contains('text/html')) {
      throw const FormatException('图标包地址返回了网页，请使用 JSON 原始文件地址');
    }
    final body = utf8.decode(response.bodyBytes, allowMalformed: true);
    return ServerIconPack.parse(source, body);
  }

  Future<List<ServerIconPack>> _packs() async {
    final raw = await _storage.read(_packsKey);
    if (raw == null) return const [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      return decoded
          .map(ServerIconPack.fromStoredJson)
          .whereType<ServerIconPack>()
          .fold(<String, ServerIconPack>{}, (packs, pack) {
            packs[pack.sourceUrl] = pack;
            return packs;
          })
          .values
          .toList(growable: false);
    } on FormatException {
      return const [];
    }
  }

  Future<void> _writePacks(List<ServerIconPack> packs) => _storage.write(
    _packsKey,
    jsonEncode(packs.map((pack) => pack.toJson()).toList(growable: false)),
  );

  Future<void> _prefetchPacks(List<ServerIconPack> packs) async {
    for (final pack in packs) {
      final prefetchCount = pack.icons.length.clamp(0, _prefetchIconLimit);
      for (var index = 0; index < prefetchCount; index += 8) {
        final end = (index + 8).clamp(0, prefetchCount).toInt();
        await Future.wait(
          pack.icons
              .sublist(index, end)
              .map((icon) => _prefetchIcon(icon.url).catchError((_) {})),
        );
      }
    }
  }

  String _validatedSource(String value) {
    final uri = Uri.tryParse(_normalizeSourceInput(value));
    if (uri == null || uri.scheme != 'https' || uri.host.isEmpty) {
      throw const FormatException('请输入有效的 HTTPS 图标包地址');
    }
    return uri.toString();
  }

  String _normalizeSourceInput(String value) {
    var normalized = value
        .replaceAll(RegExp(r'[\u200e\u200f\u202a-\u202e\u2066-\u2069]'), '')
        .trim();
    final markdown = RegExp(r'^\[[^\]]*\]\((https://[^\s)]+)\)[，,。.]?$')
        .firstMatch(normalized);
    if (markdown != null) normalized = markdown.group(1)!;
    if (normalized.startsWith('<') && normalized.endsWith('>')) {
      normalized = normalized.substring(1, normalized.length - 1).trim();
    }
    normalized = normalized.replaceFirst(RegExp(r'[，,。.;；]+$'), '');
    return normalized;
  }

  void dispose() => _client.close();
}
