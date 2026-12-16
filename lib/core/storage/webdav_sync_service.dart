import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;

import '../network/cove_user_agent.dart';
import '../network/cove_http_client.dart';
import '../network/server_http_error_message.dart';
import 'app_preferences.dart';
import 'cove_secure_storage.dart';
import 'webdav_backup_service.dart';

part 'webdav_sync_models.dart';
part 'webdav_sync_service_documents.dart';
part 'webdav_sync_service_merge.dart';
part 'webdav_sync_service_transport.dart';
part 'webdav_sync_service_state.dart';

enum WebDavSyncInitialChoice { cloud, local }

enum WebDavSyncConflictChoice { cloud, local }

enum WebDavSyncStatus {
  synchronized,
  unchanged,
  requiresInitialChoice,
  conflicts,
  localChangesPreserved,
}

class WebDavSyncResult {
  WebDavSyncResult._(
    this.status, {
    Iterable<String> conflictingKeys = const <String>[],
  }) : conflictingKeys = Set<String>.unmodifiable(conflictingKeys);

  final WebDavSyncStatus status;
  final Set<String> conflictingKeys;

  bool get requiresUserAction =>
      status == WebDavSyncStatus.requiresInitialChoice ||
      status == WebDavSyncStatus.conflicts;
}

/// Synchronizes a reviewed preference projection without changing the V6
/// WebDAV backup format.
class WebDavSyncService {
  WebDavSyncService({
    FlutterSecureStorage? storage,
    http.Client? client,
    DateTime Function()? now,
    int checkpointPatchLimit = 24,
    this.requestTimeout = WebDavBackupService.remoteRequestTimeout,
  }) : _storage = storage ?? coveSecureStorage,
       _client =
           client ??
           CoveNetworkSecurity.createClient(service: CoveNetworkService.webDav),
       _now = now ?? DateTime.now,
       _checkpointPatchLimit = checkpointPatchLimit {
    if (checkpointPatchLimit < 2 ||
        checkpointPatchLimit > maxPatchChainLength) {
      throw ArgumentError.value(checkpointPatchLimit, 'checkpointPatchLimit');
    }
  }

  static const protocolVersion = 1;
  static const maxDocumentBytes = 1024 * 1024;
  static const maxPatchChainLength = 32;
  static const syncDirectoryName = 'sync-v1';
  static const _baselineStorageKey = 'webdav_sync_v1_baseline';
  static const _deviceIdStorageKey = 'webdav_sync_v1_device_id';
  static const _snapshotFormat = 'coveplayer-sync-v1-snapshot';
  static const _patchFormat = 'coveplayer-sync-v1-patch';
  static const _headFormat = 'coveplayer-sync-v1-head';
  static const _baselineFormat = 'coveplayer-sync-v1-baseline';
  static final RegExp _hashPattern = RegExp(r'^[0-9a-f]{64}$');
  static final RegExp _strongEtagPattern = RegExp(r'^"[\x21\x23-\x7E]*"$');

  final FlutterSecureStorage _storage;
  final http.Client _client;
  final DateTime Function() _now;
  final int _checkpointPatchLimit;
  final Duration requestTimeout;

  Future<WebDavSyncResult> synchronize(
    WebDavConfiguration configuration, {
    required AppPreferences preferences,
    WebDavSyncInitialChoice? initialChoice,
    Map<String, WebDavSyncConflictChoice>? conflictChoices,
  }) async {
    _ensureCompleteConfiguration(configuration);
    for (var attempt = 0; attempt < 2; attempt++) {
      try {
        return await _synchronizeOnce(
          configuration,
          preferences: preferences,
          initialChoice: initialChoice,
          conflictChoices: conflictChoices,
        );
      } on _WebDavHeadChanged {
        if (attempt == 1) {
          throw const WebDavBackupException('同步期间云端状态已变化，请重试');
        }
      }
    }
    throw const WebDavBackupException('同步期间云端状态已变化，请重试');
  }

  Future<WebDavSyncResult> _synchronizeOnce(
    WebDavConfiguration configuration, {
    required AppPreferences preferences,
    required WebDavSyncInitialChoice? initialChoice,
    required Map<String, WebDavSyncConflictChoice>? conflictChoices,
  }) async {
    final local = _captureState(preferences);
    final localHash = _stateHash(local);
    final remoteIdentity = _configurationIdentity(configuration);
    final remote = await _readRemote(configuration, preferences);

    if (remote == null) {
      await _ensureSyncDirectories(configuration);
      final initialized = await _initializeRemote(configuration, local);
      await _writeBaseline(remoteIdentity, initialized.state);
      return _currentStateHash(preferences) == localHash
          ? WebDavSyncResult._(WebDavSyncStatus.synchronized)
          : WebDavSyncResult._(WebDavSyncStatus.localChangesPreserved);
    }

    final baseline = await _readBaseline(
      remoteIdentity,
      preferences: preferences,
    );
    if (baseline == null) {
      if (initialChoice == null) {
        return WebDavSyncResult._(WebDavSyncStatus.requiresInitialChoice);
      }
      if (initialChoice == WebDavSyncInitialChoice.cloud) {
        return _acceptRemoteState(
          preferences: preferences,
          capturedLocal: local,
          remoteIdentity: remoteIdentity,
          remote: remote,
        );
      }
      if (_currentStateHash(preferences) != localHash) {
        return WebDavSyncResult._(WebDavSyncStatus.localChangesPreserved);
      }
      final published = await _replaceRemoteWithSnapshot(
        configuration,
        remote,
        local,
      );
      await _writeBaseline(remoteIdentity, published.state);
      return _currentStateHash(preferences) == localHash
          ? WebDavSyncResult._(WebDavSyncStatus.synchronized)
          : WebDavSyncResult._(WebDavSyncStatus.localChangesPreserved);
    }

    final merge = _mergeStates(
      baseline.state,
      local,
      remote.state,
      conflictChoices: conflictChoices,
    );
    if (merge.conflicts.isNotEmpty && conflictChoices == null) {
      return WebDavSyncResult._(
        WebDavSyncStatus.conflicts,
        conflictingKeys: merge.conflicts,
      );
    }
    if (merge.conflicts.isNotEmpty) {
      final supplied = conflictChoices!.keys.toSet();
      if (supplied.length != merge.conflicts.length ||
          !supplied.containsAll(merge.conflicts)) {
        throw const WebDavBackupException('同步冲突选择已过期，请重新确认');
      }
    }

    final desired = merge.state;
    if (_stateHash(desired) == remote.stateHash) {
      return _acceptRemoteState(
        preferences: preferences,
        capturedLocal: local,
        remoteIdentity: remoteIdentity,
        remote: remote,
      );
    }
    if (_currentStateHash(preferences) != localHash) {
      return WebDavSyncResult._(WebDavSyncStatus.localChangesPreserved);
    }

    final published = await _publishMergedState(configuration, remote, desired);
    final restored = await preferences.restoreSyncJson(
      published.state,
      ifUnchangedFrom: local,
    );
    if (!restored) {
      return WebDavSyncResult._(WebDavSyncStatus.localChangesPreserved);
    }
    await _writeBaseline(remoteIdentity, published.state);
    return WebDavSyncResult._(WebDavSyncStatus.synchronized);
  }

  Future<WebDavSyncResult> _acceptRemoteState({
    required AppPreferences preferences,
    required Map<String, dynamic> capturedLocal,
    required String remoteIdentity,
    required _RemoteSyncState remote,
  }) async {
    final localHash = _stateHash(capturedLocal);
    if (localHash == remote.stateHash) {
      if (_currentStateHash(preferences) != localHash) {
        await _writeBaseline(remoteIdentity, remote.state);
        return WebDavSyncResult._(WebDavSyncStatus.localChangesPreserved);
      }
      await _writeBaseline(remoteIdentity, remote.state);
      return WebDavSyncResult._(WebDavSyncStatus.unchanged);
    }
    final restored = await preferences.restoreSyncJson(
      remote.state,
      ifUnchangedFrom: capturedLocal,
    );
    if (!restored) {
      return WebDavSyncResult._(WebDavSyncStatus.localChangesPreserved);
    }
    await _writeBaseline(remoteIdentity, remote.state);
    return WebDavSyncResult._(WebDavSyncStatus.synchronized);
  }

  Future<_RemoteSyncState> _initializeRemote(
    WebDavConfiguration configuration,
    Map<String, dynamic> state,
  ) async {
    final deviceId = await _deviceId();
    final snapshot = _snapshotDocument(state, deviceId: deviceId);
    final snapshotHash = snapshot['contentHash']! as String;
    await _writeImmutable(
      configuration,
      _snapshotUri(configuration, snapshotHash),
      snapshot,
    );
    final head = _headDocument(
      snapshotHash: snapshotHash,
      patchHashes: const <String>[],
      stateHash: _stateHash(state),
    );
    await _writeHead(configuration, head, ifNoneMatch: true);
    return _verifyPublishedState(configuration, state);
  }

  Future<_RemoteSyncState> _replaceRemoteWithSnapshot(
    WebDavConfiguration configuration,
    _RemoteSyncState remote,
    Map<String, dynamic> state,
  ) async {
    final snapshot = _snapshotDocument(state, deviceId: await _deviceId());
    final snapshotHash = snapshot['contentHash']! as String;
    await _writeImmutable(
      configuration,
      _snapshotUri(configuration, snapshotHash),
      snapshot,
    );
    await _writeHead(
      configuration,
      _headDocument(
        snapshotHash: snapshotHash,
        patchHashes: const <String>[],
        stateHash: _stateHash(state),
      ),
      ifMatch: remote.etag,
    );
    return _verifyPublishedState(configuration, state);
  }

  Future<_RemoteSyncState> _publishMergedState(
    WebDavConfiguration configuration,
    _RemoteSyncState remote,
    Map<String, dynamic> state,
  ) async {
    final deviceId = await _deviceId();
    late final Map<String, dynamic> head;
    if (remote.patchHashes.length + 1 >= _checkpointPatchLimit) {
      final snapshot = _snapshotDocument(state, deviceId: deviceId);
      final snapshotHash = snapshot['contentHash']! as String;
      await _writeImmutable(
        configuration,
        _snapshotUri(configuration, snapshotHash),
        snapshot,
      );
      head = _headDocument(
        snapshotHash: snapshotHash,
        patchHashes: const <String>[],
        stateHash: _stateHash(state),
      );
    } else {
      final patch = _patchDocument(remote.state, state, deviceId: deviceId);
      final patchHash = patch['contentHash']! as String;
      await _writeImmutable(
        configuration,
        _patchUri(configuration, patchHash),
        patch,
      );
      head = _headDocument(
        snapshotHash: remote.snapshotHash,
        patchHashes: [...remote.patchHashes, patchHash],
        stateHash: _stateHash(state),
      );
    }
    await _writeHead(configuration, head, ifMatch: remote.etag);
    return _verifyPublishedState(configuration, state);
  }

  Future<_RemoteSyncState> _verifyPublishedState(
    WebDavConfiguration configuration,
    Map<String, dynamic> expected,
  ) async {
    final verified = await _readRemote(configuration, null);
    if (verified == null || verified.stateHash != _stateHash(expected)) {
      throw const _WebDavHeadChanged();
    }
    return verified;
  }

  Future<_RemoteSyncState?> _readRemote(
    WebDavConfiguration configuration,
    AppPreferences? preferences,
  ) async {
    final response = await _send(
      http.Request('GET', _headUri(configuration))
        ..headers.addAll(_headers(configuration)),
    );
    if (response.statusCode == 404) {
      await _drain(response);
      return null;
    }
    if (response.statusCode != 200) {
      await _drain(response);
      throw WebDavBackupException(
        '同步索引读取失败：${serverHttpErrorMessage(response.statusCode)}',
      );
    }
    final etag = response.headers['etag']?.trim();
    if (etag == null || !_strongEtagPattern.hasMatch(etag)) {
      await _drain(response);
      throw const WebDavBackupException('服务器未提供强 ETag，已禁用增量同步；普通备份仍可使用');
    }
    final head = _parseHead(await _readJsonResponse(response));
    final snapshot = _parseSnapshot(
      await _readJsonUri(
        configuration,
        _snapshotUri(configuration, head.snapshotHash),
        errorLabel: '同步快照读取失败',
      ),
      expectedHash: head.snapshotHash,
      preferences: preferences,
    );
    var state = snapshot;
    var stateHash = _stateHash(state);
    for (final patchHash in head.patchHashes) {
      final patch = _parsePatch(
        await _readJsonUri(
          configuration,
          _patchUri(configuration, patchHash),
          errorLabel: '同步补丁读取失败',
        ),
        expectedHash: patchHash,
      );
      if (patch.baseStateHash != stateHash) {
        throw const WebDavBackupException('同步补丁链校验失败');
      }
      state = <String, dynamic>{...state};
      for (final operation in patch.operations) {
        state[operation.key] = operation.value;
      }
      preferences?.validateSyncJson(state);
      stateHash = _stateHash(state);
      if (stateHash != patch.resultStateHash) {
        throw const WebDavBackupException('同步补丁内容校验失败');
      }
    }
    if (stateHash != head.stateHash) {
      throw const WebDavBackupException('同步状态校验失败');
    }
    preferences?.validateSyncJson(state);
    return _RemoteSyncState(
      etag: etag,
      snapshotHash: head.snapshotHash,
      patchHashes: head.patchHashes,
      stateHash: stateHash,
      state: state,
    );
  }

  void dispose() => _client.close();
}
