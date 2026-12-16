part of 'webdav_sync_service.dart';

extension _WebDavState on WebDavSyncService {
  Future<_LocalBaseline?> _readBaseline(
    String remoteIdentity, {
    required AppPreferences preferences,
  }) async {
    final raw = await _storage.read(key: WebDavSyncService._baselineStorageKey);
    if (raw == null || raw.isEmpty) return null;
    try {
      final value = _jsonObject(jsonDecode(raw));
      _requireOnlyKeys(value, const {
        'format',
        'version',
        'remoteId',
        'stateHash',
        'state',
        'contentHash',
      });
      _verifyDocumentHash(value);
      if (value['format'] != WebDavSyncService._baselineFormat ||
          value['version'] != WebDavSyncService.protocolVersion ||
          value['remoteId'] != remoteIdentity ||
          !_validHash(value['stateHash'])) {
        return null;
      }
      final state = _jsonObject(value['state']);
      preferences.validateSyncJson(state);
      if (_stateHash(state) != value['stateHash']) return null;
      return _LocalBaseline(state);
    } catch (_) {
      return null;
    }
  }

  Future<void> _writeBaseline(
    String remoteIdentity,
    Map<String, dynamic> state,
  ) async {
    final value = _withContentHash(<String, dynamic>{
      'format': WebDavSyncService._baselineFormat,
      'version': WebDavSyncService.protocolVersion,
      'remoteId': remoteIdentity,
      'stateHash': _stateHash(state),
      'state': state,
    });
    await _storage.write(
      key: WebDavSyncService._baselineStorageKey,
      value: _canonicalJson(value),
    );
  }

  Future<String> _deviceId() async {
    final existing = await _storage.read(
      key: WebDavSyncService._deviceIdStorageKey,
    );
    if (_validHash(existing)) return existing!;
    final random = Random.secure();
    final bytes = List<int>.generate(32, (_) => random.nextInt(256));
    final value = sha256.convert(bytes).toString();
    await _storage.write(
      key: WebDavSyncService._deviceIdStorageKey,
      value: value,
    );
    return value;
  }

  String _configurationIdentity(WebDavConfiguration configuration) {
    return _hash(<String, dynamic>{
      'directory': configuration.remoteDirectoryUri.toString(),
      'userName': configuration.userName.trim(),
    });
  }

  Map<String, dynamic> _captureState(AppPreferences preferences) {
    final state = Map<String, dynamic>.from(preferences.toSyncJson());
    preferences.validateSyncJson(state);
    return state;
  }

  String _currentStateHash(AppPreferences preferences) =>
      _stateHash(Map<String, dynamic>.from(preferences.toSyncJson()));

  String _stateHash(Map<String, dynamic> state) => _hash(state);

  Map<String, dynamic> _withContentHash(Map<String, dynamic> value) => {
    ...value,
    'contentHash': _hash(value),
  };

  void _verifyDocumentHash(Map<String, dynamic> value, {String? expectedHash}) {
    final contentHash = value['contentHash'];
    if (!_validHash(contentHash) ||
        (expectedHash != null && contentHash != expectedHash)) {
      throw const WebDavBackupException('同步文件哈希校验失败');
    }
    final unhashed = <String, dynamic>{...value}..remove('contentHash');
    if (_hash(unhashed) != contentHash) {
      throw const WebDavBackupException('同步文件哈希校验失败');
    }
  }

  Uri _headUri(WebDavConfiguration configuration) => configuration
      .remoteDirectoryUri
      .resolve('${WebDavSyncService.syncDirectoryName}/head.json');

  Uri _snapshotUri(WebDavConfiguration configuration, String hash) {
    if (!_validHash(hash)) {
      throw const WebDavBackupException('同步快照路径无效');
    }
    return configuration.remoteDirectoryUri.resolve(
      '${WebDavSyncService.syncDirectoryName}/snapshots/$hash.json',
    );
  }

  Uri _patchUri(WebDavConfiguration configuration, String hash) {
    if (!_validHash(hash)) {
      throw const WebDavBackupException('同步补丁路径无效');
    }
    return configuration.remoteDirectoryUri.resolve(
      '${WebDavSyncService.syncDirectoryName}/patches/$hash.json',
    );
  }

  void _ensureCompleteConfiguration(WebDavConfiguration configuration) {
    if (!configuration.hasSecureUrl) {
      throw const WebDavBackupException('WebDAV 仅支持 HTTPS 地址');
    }
    if (!configuration.isComplete) {
      throw const WebDavBackupException('WebDAV 配置不完整');
    }
  }
}
