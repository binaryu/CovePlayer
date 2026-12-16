part of 'webdav_sync_service.dart';

extension _WebDavDocuments on WebDavSyncService {
  _HeadDocument _parseHead(Map<String, dynamic> value) {
    _requireOnlyKeys(value, const {
      'format',
      'version',
      'updatedAt',
      'snapshotHash',
      'patches',
      'stateHash',
      'contentHash',
    });
    _verifyDocumentHash(value);
    if (value['format'] != WebDavSyncService._headFormat ||
        value['version'] != WebDavSyncService.protocolVersion ||
        !_validDate(value['updatedAt']) ||
        !_validHash(value['snapshotHash']) ||
        !_validHash(value['stateHash'])) {
      throw const WebDavBackupException('同步索引格式不受支持');
    }
    final rawPatches = value['patches'];
    if (rawPatches is! List ||
        rawPatches.length > WebDavSyncService.maxPatchChainLength) {
      throw const WebDavBackupException('同步索引格式不受支持');
    }
    final patches = <String>[];
    final seen = <String>{};
    for (final raw in rawPatches) {
      if (!_validHash(raw) || !seen.add(raw as String)) {
        throw const WebDavBackupException('同步索引格式不受支持');
      }
      patches.add(raw);
    }
    return _HeadDocument(
      snapshotHash: value['snapshotHash']! as String,
      patchHashes: patches,
      stateHash: value['stateHash']! as String,
    );
  }

  Map<String, dynamic> _parseSnapshot(
    Map<String, dynamic> value, {
    required String expectedHash,
    required AppPreferences? preferences,
  }) {
    _requireOnlyKeys(value, const {
      'format',
      'version',
      'createdAt',
      'deviceId',
      'stateHash',
      'state',
      'contentHash',
    });
    _verifyDocumentHash(value, expectedHash: expectedHash);
    if (value['format'] != WebDavSyncService._snapshotFormat ||
        value['version'] != WebDavSyncService.protocolVersion ||
        !_validDate(value['createdAt']) ||
        !_validHash(value['deviceId']) ||
        !_validHash(value['stateHash'])) {
      throw const WebDavBackupException('同步快照格式不受支持');
    }
    final state = _jsonObject(value['state']);
    preferences?.validateSyncJson(state);
    if (_stateHash(state) != value['stateHash']) {
      throw const WebDavBackupException('同步快照内容校验失败');
    }
    return state;
  }

  _PatchDocument _parsePatch(
    Map<String, dynamic> value, {
    required String expectedHash,
  }) {
    _requireOnlyKeys(value, const {
      'format',
      'version',
      'createdAt',
      'deviceId',
      'baseStateHash',
      'resultStateHash',
      'operations',
      'contentHash',
    });
    _verifyDocumentHash(value, expectedHash: expectedHash);
    if (value['format'] != WebDavSyncService._patchFormat ||
        value['version'] != WebDavSyncService.protocolVersion ||
        !_validDate(value['createdAt']) ||
        !_validHash(value['deviceId']) ||
        !_validHash(value['baseStateHash']) ||
        !_validHash(value['resultStateHash'])) {
      throw const WebDavBackupException('同步补丁格式不受支持');
    }
    final rawOperations = value['operations'];
    if (rawOperations is! List ||
        rawOperations.isEmpty ||
        rawOperations.length > AppPreferences.syncPreferenceKeys.length) {
      throw const WebDavBackupException('同步补丁格式不受支持');
    }
    final operations = <_PatchOperation>[];
    String? previousKey;
    for (final raw in rawOperations) {
      final operation = _jsonObject(raw);
      _requireOnlyKeys(operation, const {'key', 'value'});
      final key = operation['key'];
      if (key is! String ||
          !AppPreferences.syncPreferenceKeys.contains(key) ||
          (previousKey != null && key.compareTo(previousKey) <= 0)) {
        throw const WebDavBackupException('同步补丁格式不受支持');
      }
      _canonicalJson(operation['value']);
      operations.add(_PatchOperation(key, operation['value']));
      previousKey = key;
    }
    return _PatchDocument(
      baseStateHash: value['baseStateHash']! as String,
      resultStateHash: value['resultStateHash']! as String,
      operations: operations,
    );
  }

  Map<String, dynamic> _snapshotDocument(
    Map<String, dynamic> state, {
    required String deviceId,
  }) {
    return _withContentHash(<String, dynamic>{
      'format': WebDavSyncService._snapshotFormat,
      'version': WebDavSyncService.protocolVersion,
      'createdAt': _now().toUtc().toIso8601String(),
      'deviceId': deviceId,
      'stateHash': _stateHash(state),
      'state': state,
    });
  }

  Map<String, dynamic> _patchDocument(
    Map<String, dynamic> base,
    Map<String, dynamic> result, {
    required String deviceId,
  }) {
    final keys = AppPreferences.syncPreferenceKeys.toList()..sort();
    final operations = <Map<String, dynamic>>[];
    for (final key in keys) {
      if (!_jsonEquals(base[key], result[key])) {
        operations.add(<String, dynamic>{'key': key, 'value': result[key]});
      }
    }
    if (operations.isEmpty) {
      throw StateError('A sync patch must change at least one preference.');
    }
    return _withContentHash(<String, dynamic>{
      'format': WebDavSyncService._patchFormat,
      'version': WebDavSyncService.protocolVersion,
      'createdAt': _now().toUtc().toIso8601String(),
      'deviceId': deviceId,
      'baseStateHash': _stateHash(base),
      'resultStateHash': _stateHash(result),
      'operations': operations,
    });
  }

  Map<String, dynamic> _headDocument({
    required String snapshotHash,
    required List<String> patchHashes,
    required String stateHash,
  }) {
    return _withContentHash(<String, dynamic>{
      'format': WebDavSyncService._headFormat,
      'version': WebDavSyncService.protocolVersion,
      'updatedAt': _now().toUtc().toIso8601String(),
      'snapshotHash': snapshotHash,
      'patches': patchHashes,
      'stateHash': stateHash,
    });
  }
}
