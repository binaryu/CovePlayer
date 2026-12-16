import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../domain/server.dart';
import 'cove_secure_storage.dart';
import 'server_session_file_store_stub.dart'
    if (dart.library.io) 'server_session_file_store_io.dart';

class StoredServerSession {
  StoredServerSession({
    required List<Server> servers,
    required this.activeServerId,
  }) : servers = List<Server>.unmodifiable(servers);

  final List<Server> servers;
  final String? activeServerId;
}

class SessionStore {
  SessionStore({
    FlutterSecureStorage? storage,
    ServerSessionFileStore? sessionFileStore,
  }) : _storage = storage ?? coveSecureStorage,
       _sessionFileStore = sessionFileStore ?? createServerSessionFileStore();

  static const _serversKey = 'servers';
  static const _activeServerIdKey = 'active_server_id';
  static const _serverPasswordKeyPrefix = 'server_password:';

  final FlutterSecureStorage _storage;
  final ServerSessionFileStore? _sessionFileStore;

  Future<StoredServerSession> readSession() async {
    final fileStore = _sessionFileStore;
    if (fileStore == null) {
      final servers = await _readSecureServers();
      final activeServerId = await _storage.read(key: _activeServerIdKey);
      return StoredServerSession(
        servers: servers,
        activeServerId: activeServerId,
      );
    }

    final local = await fileStore.read();
    return StoredServerSession(
      servers: _decodeServers(local.encodedServers),
      activeServerId: local.activeServerId,
    );
  }

  Future<List<Server>> readServers() async => (await readSession()).servers;

  Future<void> writeServers(List<Server> servers) {
    final encoded = Server.encodeList(servers);
    final fileStore = _sessionFileStore;
    return fileStore == null
        ? _storage.write(key: _serversKey, value: encoded)
        : fileStore.writeServers(encoded);
  }

  Future<String?> readActiveServerId() async {
    final fileStore = _sessionFileStore;
    return fileStore == null
        ? _storage.read(key: _activeServerIdKey)
        : (await fileStore.read()).activeServerId;
  }

  Future<void> writeActiveServerId(String id) {
    final fileStore = _sessionFileStore;
    return fileStore == null
        ? _storage.write(key: _activeServerIdKey, value: id)
        : fileStore.writeActiveServerId(id);
  }

  /// Passwords stay device-local and are excluded from session backups.
  Future<String?> readServerPassword(String serverId) {
    return _storage.read(key: _serverPasswordKey(serverId));
  }

  Future<void> writeServerPassword(String serverId, String password) {
    final key = _serverPasswordKey(serverId);
    if (password.isEmpty) return _storage.delete(key: key);
    return _storage.write(key: key, value: password);
  }

  Future<void> deleteServerPassword(String serverId) {
    return _storage.delete(key: _serverPasswordKey(serverId));
  }

  String _serverPasswordKey(String serverId) {
    final encoded = base64Url.encode(utf8.encode(serverId)).replaceAll('=', '');
    return '$_serverPasswordKeyPrefix$encoded';
  }

  Future<List<Server>> _readSecureServers() async {
    final raw = await _storage.read(key: _serversKey);
    return _decodeServers(raw);
  }

  List<Server> _decodeServers(String? raw) =>
      raw == null ? const [] : Server.decodeList(raw);
}
