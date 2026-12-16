import 'dart:convert';
import 'dart:math';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../../core/storage/cove_secure_storage.dart';

enum RemoteMediaProtocol {
  webDav, smb, cloud115, alist;

  bool get supported => this == webDav || this == smb;
}

class RemoteMediaConnection {
  RemoteMediaConnection({
    String? id,
    required this.protocol,
    required String name,
    required String endpoint,
    this.username = '',
    this.password = '',
    this.domain = '',
    this.port = 445,
    this.rootPath = '/',
    this.accessToken = '',
    this.refreshToken = '',
    this.tokenExpiresAt = 0,
    this.reauthorizationRequired = false,
    this.cloud115UserId = '',
    this.directoryPassword = '',
  }) : id = _normalizedId(id),
       name = _required(name, 'name'),
       endpoint = _normalizeEndpoint(protocol, endpoint) {
    if (protocol == RemoteMediaProtocol.smb && port != 445) {
      throw ArgumentError.value(
        port,
        'port',
        'smb_connect currently supports the standard SMB port 445 only',
      );
    }
  }

  final String id;
  final RemoteMediaProtocol protocol;
  final String name;
  final String endpoint;
  final String username;
  final String password;
  final String domain;
  final int port;
  final String rootPath;
  final String accessToken;
  final String refreshToken;
  final int tokenExpiresAt;
  final bool reauthorizationRequired;
  final String cloud115UserId;
  final String directoryPassword;

  RemoteMediaConnection withAlistToken(String token) => RemoteMediaConnection(
    id: id,
    protocol: protocol,
    name: name,
    endpoint: endpoint,
    username: username,
    password: password,
    rootPath: rootPath,
    accessToken: token,
    directoryPassword: directoryPassword,
  );

  RemoteMediaConnection with115Tokens({
    required String accessToken,
    required String refreshToken,
    required int tokenExpiresAt,
    bool reauthorizationRequired = false,
  }) => RemoteMediaConnection(
    id: id,
    protocol: protocol,
    name: name,
    endpoint: endpoint,
    username: username,
    password: password,
    domain: domain,
    port: port,
    rootPath: rootPath,
    accessToken: accessToken,
    refreshToken: refreshToken,
    tokenExpiresAt: tokenExpiresAt,
    reauthorizationRequired: reauthorizationRequired,
    cloud115UserId: cloud115UserId,
  );

  Uri get webDavRoot {
    if (protocol != RemoteMediaProtocol.webDav) {
      throw StateError('This connection is not WebDAV.');
    }
    final uri = Uri.parse(endpoint);
    return uri.replace(
      path: uri.path.endsWith('/') ? uri.path : '${uri.path}/',
      query: null,
      fragment: null,
    );
  }

  String get normalizedSmbRoot {
    var value = rootPath.trim().replaceAll('\\', '/');
    value = value.replaceAll(RegExp('/+'), '/');
    if (!value.startsWith('/')) value = '/$value';
    if (value.length > 1 && value.endsWith('/')) {
      value = value.substring(0, value.length - 1);
    }
    if (value.split('/').contains('..')) {
      throw const FormatException('SMB root cannot contain parent segments.');
    }
    return value;
  }

  String get normalizedAlistRoot {
    var value = rootPath.trim().replaceAll(RegExp('/+'), '/');
    if (!value.startsWith('/')) value = '/$value';
    if (value.length > 1 && value.endsWith('/')) {
      value = value.substring(0, value.length - 1);
    }
    if (value.split('/').any((part) => part == '.' || part == '..')) {
      throw const FormatException('AList root cannot contain parent segments.');
    }
    return value;
  }

  Map<String, Object> toJson() => {
    'id': id,
    'protocol': protocol.name,
    'name': name,
    'endpoint': endpoint,
    'username': username,
    'password': password,
    'domain': domain,
    'port': port,
    'rootPath': rootPath,
    if (protocol == RemoteMediaProtocol.alist) ...{
      'accessToken': accessToken,
      'directoryPassword': directoryPassword,
    },
    if (protocol == RemoteMediaProtocol.cloud115) ...{
      'accessToken': accessToken,
      'refreshToken': refreshToken,
      'tokenExpiresAt': tokenExpiresAt,
      'reauthorizationRequired': reauthorizationRequired,
      'cloud115UserId': cloud115UserId,
    },
  };

  static RemoteMediaConnection? fromJson(Object? value) {
    if (value is! Map) return null;
    try {
      final protocol = RemoteMediaProtocol.values.firstWhere(
        (entry) => entry.name == value['protocol'],
      );
      return RemoteMediaConnection(
        id: value['id'] as String?,
        protocol: protocol,
        name: value['name'] as String,
        endpoint: value['endpoint'] as String,
        username: value['username'] as String? ?? '',
        password: value['password'] as String? ?? '',
        domain: value['domain'] as String? ?? '',
        port: (value['port'] as num?)?.toInt() ?? 445,
        rootPath: value['rootPath'] as String? ?? '/',
        accessToken: value['accessToken'] as String? ?? '',
        refreshToken: value['refreshToken'] as String? ?? '',
        tokenExpiresAt: (value['tokenExpiresAt'] as num?)?.toInt() ?? 0,
        reauthorizationRequired: value['reauthorizationRequired'] == true,
        cloud115UserId: value['cloud115UserId'] as String? ?? '',
        directoryPassword: value['directoryPassword'] as String? ?? '',
      );
    } on Object {
      return null;
    }
  }

  static String _normalizedId(String? value) {
    final normalized = value?.trim();
    if (normalized != null &&
        RegExp(r'^[a-zA-Z0-9_-]{8,80}$').hasMatch(normalized)) {
      return normalized;
    }
    final random = Random.secure();
    final bytes = List<int>.generate(18, (_) => random.nextInt(256));
    return base64UrlEncode(bytes).replaceAll('=', '');
  }

  static String _required(String value, String name) {
    final normalized = value.trim();
    if (normalized.isEmpty || normalized.length > 120) {
      throw ArgumentError.value(value, name, 'must contain 1-120 characters');
    }
    return normalized;
  }

  static String _normalizeEndpoint(RemoteMediaProtocol protocol, String value) {
    final normalized = value.trim();
    if (protocol == RemoteMediaProtocol.smb) {
      if (normalized.isEmpty ||
          normalized.length > 255 ||
          normalized.contains(RegExp(r'[/\\@]'))) {
        throw ArgumentError.value(value, 'endpoint', 'must be an SMB host');
      }
      return normalized;
    }
    final uri = Uri.tryParse(normalized);
    if (uri == null ||
        !uri.hasAuthority ||
        (uri.scheme != 'http' && uri.scheme != 'https') ||
        uri.userInfo.isNotEmpty ||
        uri.hasQuery ||
        uri.hasFragment) {
      throw ArgumentError.value(value, 'endpoint', 'must be an HTTP(S) URL without embedded credentials');
    }
    return uri.toString();
  }
}

class RemoteMediaConnectionStore {
  RemoteMediaConnectionStore({FlutterSecureStorage? storage})
    : _storage = storage ?? coveSecureStorage;

  static const storageKey = 'cove_remote_media_connections_v1';
  static const _maximumConnections = 16;

  final FlutterSecureStorage _storage;
  static Future<void> _pendingWrites = Future<void>.value();

  Future<List<RemoteMediaConnection>> read() async {
    await _pendingWrites;
    final values = await _read();
    return List.unmodifiable(values.where((entry) => entry.protocol.supported));
  }

  Future<List<RemoteMediaConnection>> _read() async {
    try {
      final raw = await _storage.read(key: storageKey);
      if (raw == null) return const [];
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      final ids = <String>{};
      return List.unmodifiable(
        decoded
            .map(RemoteMediaConnection.fromJson)
            .whereType<RemoteMediaConnection>()
            .where((entry) => ids.add(entry.id)),
      );
    } on Object {
      return const [];
    }
  }

  Future<void> upsert(RemoteMediaConnection connection) => _mutate(() async {
    if (!connection.protocol.supported) {
      throw UnsupportedError(connection.protocol.name);
    }
    final values = (await _read()).where((entry) => entry.id != connection.id);
    await _write([connection, ...values]);
  });

  Future<void> remove(String id) => _mutate(() async {
    await _write((await _read()).where((entry) => entry.id != id).toList());
  });

  Future<RemoteMediaConnection> update115Tokens({
    required RemoteMediaConnection connection,
    required String expectedRefreshToken,
  }) => _mutate(() async {
    final values = await _read();
    final index = values.indexWhere((entry) => entry.id == connection.id);
    if (index < 0) throw StateError('115 连接已被删除');
    final current = values[index];
    if (current.refreshToken != expectedRefreshToken) return current;
    final updated = current.with115Tokens(
      accessToken: connection.accessToken,
      refreshToken: connection.refreshToken,
      tokenExpiresAt: connection.tokenExpiresAt,
      reauthorizationRequired: connection.reauthorizationRequired,
    );
    final next = values.toList()..[index] = updated;
    await _write(next);
    return updated;
  });

  Future<T> _mutate<T>(Future<T> Function() action) {
    final operation = _pendingWrites.then((_) => action());
    _pendingWrites = operation.then<void>(
      (_) {},
      onError: (Object _, StackTrace _) {},
    );
    return operation;
  }

  Future<void> _write(List<RemoteMediaConnection> values) => _storage.write(
    key: storageKey,
    value: jsonEncode(
      [
        ...values.where((entry) => entry.protocol.supported).take(_maximumConnections),
        ...values.where((entry) => !entry.protocol.supported),
      ].map((entry) => entry.toJson()).toList(),
    ),
  );
}
