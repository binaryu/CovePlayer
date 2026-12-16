import 'dart:convert';

enum ServerKind { emby, jellyfin }

class ServerRoutePreference {
  const ServerRoutePreference({required this.name, required this.url});

  final String name;
  final String url;

  Map<String, String> toJson() => {'name': name, 'url': url};
}

class Server {
  const Server({
    required this.id,
    required this.kind,
    required this.url,
    required this.token,
    required this.userId,
    required this.userName,
    required this.deviceId,
    this._originUrl = '',
    this.serverName,
    this.icon,
    this.streamUrlPrefix = '',
    this.note = '',
    this.routeName = '主线路',
    this.routeOrder = const [],
    this.manualRoutes = const [],
    this.verifiedRouteUrls = const [],
    this.hiddenRouteUrls = const [],
    this.libraryOrder = const [],
    this.hiddenLibraryIds = const [],
    this.lastOpenedAt,
    this.isPrivate = false,
    this.includeInAggregation = true,
  });

  final String id;
  final ServerKind kind;
  final String url;
  final String token;
  final String userId;
  final String userName;
  final String deviceId;
  final String _originUrl;
  final String? serverName;
  final String? icon;
  final String streamUrlPrefix;
  final String note;
  final String routeName;
  final List<String> routeOrder;
  final List<ServerRoutePreference> manualRoutes;
  final List<String> verifiedRouteUrls;
  final List<String> hiddenRouteUrls;
  final List<String> libraryOrder;
  final List<String> hiddenLibraryIds;
  final DateTime? lastOpenedAt;
  final bool isPrivate;
  final bool includeInAggregation;

  /// The authenticated server address. [url] may point at a user-selected,
  /// verified Emby route while this remains stable for route discovery.
  String get originUrl => _originUrl.trim().isEmpty ? url : _originUrl;

  String get hostName {
    final uri = Uri.tryParse(url);
    return uri?.host.isNotEmpty == true ? uri!.host : url;
  }

  String get displayName {
    if (serverName?.trim().isNotEmpty == true) return serverName!.trim();
    return hostName;
  }

  String get label =>
      '${kind.name == 'emby' ? 'Emby' : 'Jellyfin'} · $displayName';

  Server copyWith({
    String? url,
    String? originUrl,
    String? userName,
    String? serverName,
    String? icon,
    String? streamUrlPrefix,
    String? note,
    String? routeName,
    List<String>? routeOrder,
    List<ServerRoutePreference>? manualRoutes,
    List<String>? verifiedRouteUrls,
    List<String>? hiddenRouteUrls,
    List<String>? libraryOrder,
    List<String>? hiddenLibraryIds,
    DateTime? lastOpenedAt,
    bool? isPrivate,
    bool? includeInAggregation,
  }) => Server(
    id: id,
    kind: kind,
    url: url ?? this.url,
    token: token,
    userId: userId,
    userName: userName ?? this.userName,
    deviceId: deviceId,
    originUrl: originUrl ?? this.originUrl,
    serverName: serverName ?? this.serverName,
    icon: icon ?? this.icon,
    streamUrlPrefix: streamUrlPrefix ?? this.streamUrlPrefix,
    note: note ?? this.note,
    routeName: routeName ?? this.routeName,
    routeOrder: List<String>.unmodifiable(routeOrder ?? this.routeOrder),
    manualRoutes: List<ServerRoutePreference>.unmodifiable(
      manualRoutes ?? this.manualRoutes,
    ),
    verifiedRouteUrls: List<String>.unmodifiable(
      verifiedRouteUrls ?? this.verifiedRouteUrls,
    ),
    hiddenRouteUrls: List<String>.unmodifiable(
      hiddenRouteUrls ?? this.hiddenRouteUrls,
    ),
    libraryOrder: List<String>.unmodifiable(libraryOrder ?? this.libraryOrder),
    hiddenLibraryIds: List<String>.unmodifiable(
      hiddenLibraryIds ?? this.hiddenLibraryIds,
    ),
    lastOpenedAt: lastOpenedAt ?? this.lastOpenedAt,
    isPrivate: isPrivate ?? this.isPrivate,
    includeInAggregation: includeInAggregation ?? this.includeInAggregation,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'kind': kind.name,
    'url': url,
    'originUrl': originUrl,
    'token': token,
    'userId': userId,
    'userName': userName,
    'deviceId': deviceId,
    'serverName': ?serverName,
    'icon': ?icon,
    'streamUrlPrefix': streamUrlPrefix,
    'note': note,
    'routeName': routeName,
    'routeOrder': List<String>.of(routeOrder),
    'manualRoutes': manualRoutes.map((route) => route.toJson()).toList(),
    'verifiedRouteUrls': List<String>.of(verifiedRouteUrls),
    'hiddenRouteUrls': List<String>.of(hiddenRouteUrls),
    'libraryOrder': List<String>.of(libraryOrder),
    'hiddenLibraryIds': List<String>.of(hiddenLibraryIds),
    'lastOpenedAt': ?lastOpenedAt?.toIso8601String(),
    'isPrivate': isPrivate,
    'includeInAggregation': includeInAggregation,
  };

  static String encodeList(List<Server> servers) {
    return jsonEncode(servers.map((server) => server.toJson()).toList());
  }

  static List<Server> decodeList(String raw) {
    return decodeBackupList(jsonDecode(raw));
  }

  /// Parses a serialized session list without silently dropping bad records.
  ///
  /// WebDAV restore uses this before the user confirms replacing sessions.
  static List<Server> decodeBackupList(Object? value) {
    if (value is! List) _invalidBackupPayload();

    final servers = <Server>[];
    final ids = <String>{};
    for (final raw in value) {
      final fields = _backupObject(raw);
      final url = _serverUrl(fields);
      final server = Server(
        id: _requiredBackupString(fields, 'id'),
        kind: _serverKind(fields),
        url: url,
        token: _requiredBackupString(fields, 'token'),
        userId: _requiredBackupString(fields, 'userId'),
        userName: _requiredBackupString(fields, 'userName'),
        deviceId: _requiredBackupString(fields, 'deviceId'),
        originUrl: _optionalBackupUrl(fields, 'originUrl') ?? url,
        serverName: _optionalBackupString(fields, 'serverName'),
        icon: _optionalBackupString(fields, 'icon'),
        streamUrlPrefix: _optionalBackupString(fields, 'streamUrlPrefix') ?? '',
        note: _optionalBackupString(fields, 'note') ?? '',
        routeName: _optionalBackupString(fields, 'routeName') ?? '主线路',
        routeOrder: _requiredBackupStringList(fields, 'routeOrder'),
        manualRoutes: _requiredBackupRoutes(fields, 'manualRoutes'),
        verifiedRouteUrls:
            _optionalBackupStringList(fields, 'verifiedRouteUrls') ?? const [],
        hiddenRouteUrls: _requiredBackupStringList(fields, 'hiddenRouteUrls'),
        libraryOrder:
            _optionalBackupStringList(fields, 'libraryOrder') ?? const [],
        hiddenLibraryIds:
            _optionalBackupStringList(fields, 'hiddenLibraryIds') ?? const [],
        lastOpenedAt: _optionalBackupDate(fields, 'lastOpenedAt'),
        isPrivate: _optionalBackupBool(fields, 'isPrivate') ?? false,
        includeInAggregation:
            _optionalBackupBool(fields, 'includeInAggregation') ?? true,
      );
      if (!ids.add(server.id)) _invalidBackupPayload();
      servers.add(server);
    }
    return List<Server>.unmodifiable(servers);
  }

  static Map<String, dynamic> _backupObject(Object? raw) {
    if (raw is! Map) _invalidBackupPayload();
    final fields = <String, dynamic>{};
    for (final entry in raw.entries) {
      if (entry.key is! String) _invalidBackupPayload();
      fields[entry.key as String] = entry.value;
    }
    return fields;
  }

  static String _requiredBackupString(Map<String, dynamic> fields, String key) {
    final value = fields[key];
    if (value is! String || value.trim().isEmpty) _invalidBackupPayload();
    return value;
  }

  static String? _optionalBackupString(
    Map<String, dynamic> fields,
    String key,
  ) {
    final value = fields[key];
    if (value == null) return null;
    if (value is! String) _invalidBackupPayload();
    return value;
  }

  static ServerKind _serverKind(Map<String, dynamic> fields) {
    return switch (_requiredBackupString(fields, 'kind')) {
      'emby' => ServerKind.emby,
      'jellyfin' => ServerKind.jellyfin,
      _ => _invalidBackupPayload(),
    };
  }

  static String _serverUrl(Map<String, dynamic> fields) {
    final url = _requiredBackupString(fields, 'url');
    if (!_isValidServerUrl(url)) _invalidBackupPayload();
    return url;
  }

  static String? _optionalBackupUrl(Map<String, dynamic> fields, String key) {
    final url = _optionalBackupString(fields, key);
    if (url == null) return null;
    if (!_isValidServerUrl(url)) _invalidBackupPayload();
    return url;
  }

  static bool _isValidServerUrl(String value) {
    final uri = Uri.tryParse(value);
    return uri != null &&
        uri.host.isNotEmpty &&
        (uri.scheme == 'http' || uri.scheme == 'https');
  }

  static List<String>? _optionalBackupStringList(
    Map<String, dynamic> fields,
    String key,
  ) {
    final value = fields[key];
    if (value == null) return null;
    if (value is! List) _invalidBackupPayload();
    final ids = <String>[];
    final seen = <String>{};
    for (final id in value) {
      if (id is! String || id.trim().isEmpty || !seen.add(id)) {
        _invalidBackupPayload();
      }
      ids.add(id);
    }
    return List<String>.unmodifiable(ids);
  }

  static List<String> _requiredBackupStringList(
    Map<String, dynamic> fields,
    String key,
  ) {
    final value = _optionalBackupStringList(fields, key);
    if (value == null) _invalidBackupPayload();
    return value;
  }

  static List<ServerRoutePreference>? _optionalBackupRoutes(
    Map<String, dynamic> fields,
    String key,
  ) {
    final value = fields[key];
    if (value == null) return null;
    if (value is! List) _invalidBackupPayload();
    final routes = <ServerRoutePreference>[];
    final urls = <String>{};
    for (final raw in value) {
      if (raw is! Map) _invalidBackupPayload();
      final name = raw['name'];
      final url = raw['url'];
      if (name is! String || name.trim().isEmpty || url is! String) {
        _invalidBackupPayload();
      }
      if (!_isValidServerUrl(url) || !urls.add(url)) _invalidBackupPayload();
      routes.add(ServerRoutePreference(name: name.trim(), url: url));
    }
    return List<ServerRoutePreference>.unmodifiable(routes);
  }

  static List<ServerRoutePreference> _requiredBackupRoutes(
    Map<String, dynamic> fields,
    String key,
  ) {
    final value = _optionalBackupRoutes(fields, key);
    if (value == null) _invalidBackupPayload();
    return value;
  }

  static DateTime? _optionalBackupDate(
    Map<String, dynamic> fields,
    String key,
  ) {
    final value = fields[key];
    if (value == null) return null;
    if (value is! String) _invalidBackupPayload();
    final date = DateTime.tryParse(value);
    if (date == null) _invalidBackupPayload();
    return date;
  }

  static bool? _optionalBackupBool(Map<String, dynamic> fields, String key) {
    final value = fields[key];
    if (value == null) return null;
    if (value is! bool) _invalidBackupPayload();
    return value;
  }

  static Never _invalidBackupPayload() {
    throw const FormatException('Invalid server backup payload.');
  }

  /// Orders only visible server views while retaining the server's original
  /// order for views the user has not configured yet.
  List<T> arrangeLibraries<T>(
    Iterable<T> values,
    String Function(T value) idOf,
  ) {
    final byId = <String, T>{};
    for (final value in values) {
      final id = idOf(value);
      if (id.isNotEmpty) byId.putIfAbsent(id, () => value);
    }
    final hidden = hiddenLibraryIds.toSet();
    final result = <T>[];
    final added = <String>{};
    for (final id in libraryOrder) {
      final value = byId[id];
      if (value != null && !hidden.contains(id) && added.add(id)) {
        result.add(value);
      }
    }
    for (final entry in byId.entries) {
      if (!hidden.contains(entry.key) && added.add(entry.key)) {
        result.add(entry.value);
      }
    }
    return result;
  }
}
