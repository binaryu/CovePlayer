import 'dart:async';
import 'dart:convert';

import 'package:cove_player/core/storage/app_preferences.dart';
import 'package:cove_player/core/storage/webdav_backup_service.dart';
import 'package:cove_player/core/storage/webdav_sync_service.dart';
import 'package:cove_player/features/player/danmaku/danmu_api.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

const _configuration = WebDavConfiguration(
  url: 'https://dav.example.com/files',
  userName: 'alice',
  password: 'secret',
  remotePath: 'CovePlayer',
);

const _headPath = '/files/CovePlayer/sync-v1/head.json';

void main() {
  test(
    'sync projection is an exact allowlist and preserves excluded values',
    () async {
      final storage = _MemorySecureStorage();
      final preferences = AppPreferences(storage: storage);
      await preferences.setDanmuApiEndpoints(const [
        DanmuApiEndpoint(
          name: 'Private',
          baseUrl: 'https://danmu.example.com/api/v2?token=secret-token',
        ),
      ]);

      final projection = preferences.toSyncJson();
      expect(projection.keys.toSet(), AppPreferences.syncPreferenceKeys);
      for (final key in const [
        'danmuApiEndpoints',
        'mediaDisplayPreferences',
        'danmakuMatchMemories',
        'playbackSelectionPreferences',
      ]) {
        expect(projection.containsKey(key), isFalse, reason: key);
      }
      expect(jsonEncode(projection), isNot(contains('secret-token')));

      final restored = Map<String, dynamic>.from(projection)
        ..['themeMode'] = ThemeMode.dark.name;
      expect(await preferences.restoreSyncJson(restored), isTrue);
      expect(preferences.themeMode, ThemeMode.dark);
      expect(
        preferences.danmuApiEndpoints.single.baseUrl,
        contains('secret-token'),
      );
    },
  );

  test('first sync creates immutable snapshot and conditional head', () async {
    final server = _MemoryWebDavClient();
    final storage = _MemorySecureStorage();
    final preferences = AppPreferences(storage: storage);
    final service = WebDavSyncService(storage: storage, client: server);
    addTearDown(service.dispose);

    final result = await service.synchronize(
      _configuration,
      preferences: preferences,
    );

    expect(result.status, WebDavSyncStatus.synchronized);
    final head = server.jsonAt(_headPath);
    expect(head['patches'], isEmpty);
    final snapshotPath =
        '/files/CovePlayer/sync-v1/snapshots/${head['snapshotHash']}.json';
    final snapshot = server.jsonAt(snapshotPath);
    expect(
      (snapshot['state'] as Map<String, dynamic>).keys.toSet(),
      AppPreferences.syncPreferenceKeys,
    );
    expect(
      server.requests.where((request) => request.method == 'PUT'),
      everyElement(
        isA<_RecordedRequest>().having(
          (request) => request.headers['if-none-match'],
          'If-None-Match',
          '*',
        ),
      ),
    );
  });

  test(
    'existing cloud without a baseline requires an explicit choice',
    () async {
      final server = _MemoryWebDavClient();
      final first = _Device(server);
      final second = _Device(server);
      addTearDown(first.dispose);
      addTearDown(second.dispose);
      await first.sync();
      await second.preferences.setThemeMode(ThemeMode.light);

      final preview = await second.sync();
      expect(preview.status, WebDavSyncStatus.requiresInitialChoice);
      expect(second.preferences.themeMode, ThemeMode.light);

      final applied = await second.sync(
        initialChoice: WebDavSyncInitialChoice.cloud,
      );
      expect(applied.status, WebDavSyncStatus.synchronized);
      expect(second.preferences.themeMode, ThemeMode.system);
    },
  );

  test(
    'non-conflicting device changes merge through a content-addressed patch',
    () async {
      final server = _MemoryWebDavClient();
      final first = _Device(server);
      final second = _Device(server);
      addTearDown(first.dispose);
      addTearDown(second.dispose);
      await first.sync();
      await second.sync(initialChoice: WebDavSyncInitialChoice.cloud);

      await first.preferences.setThemeMode(ThemeMode.dark);
      await first.sync();
      await second.preferences.setAutoPlayNext(false);
      final result = await second.sync();

      expect(result.status, WebDavSyncStatus.synchronized);
      expect(second.preferences.themeMode, ThemeMode.dark);
      expect(second.preferences.autoPlayNext, isFalse);
      final head = server.jsonAt(_headPath);
      expect(head['patches'], hasLength(2));
      final patchPuts = server.requests.where(
        (request) =>
            request.method == 'PUT' && request.path.contains('/patches/'),
      );
      expect(
        patchPuts,
        everyElement(
          isA<_RecordedRequest>().having(
            (request) => request.headers['if-none-match'],
            'If-None-Match',
            '*',
          ),
        ),
      );
      expect(
        server.requests
            .where(
              (request) => request.method == 'PUT' && request.path == _headPath,
            )
            .last
            .headers['if-match'],
        isNotEmpty,
      );
    },
  );

  test(
    'same-field conflicts are immutable until the user resolves them',
    () async {
      final server = _MemoryWebDavClient();
      final first = _Device(server);
      final second = _Device(server);
      addTearDown(first.dispose);
      addTearDown(second.dispose);
      await first.sync();
      await second.sync(initialChoice: WebDavSyncInitialChoice.cloud);
      await first.preferences.setThemeMode(ThemeMode.dark);
      await first.sync();
      await second.preferences.setThemeMode(ThemeMode.light);
      final headBefore = server.rawAt(_headPath);

      final preview = await second.sync();

      expect(preview.status, WebDavSyncStatus.conflicts);
      expect(preview.conflictingKeys, {'themeMode'});
      expect(
        () => preview.conflictingKeys.add('autoPlayNext'),
        throwsUnsupportedError,
      );
      expect(second.preferences.themeMode, ThemeMode.light);
      expect(server.rawAt(_headPath), headBefore);

      final resolved = await second.sync(
        conflictChoices: const {'themeMode': WebDavSyncConflictChoice.local},
      );
      expect(resolved.status, WebDavSyncStatus.synchronized);
      expect(second.preferences.themeMode, ThemeMode.light);
    },
  );

  test(
    'tampered snapshot fails before preferences or baseline change',
    () async {
      final server = _MemoryWebDavClient();
      final device = _Device(server);
      addTearDown(device.dispose);
      await device.sync();
      await device.preferences.setThemeMode(ThemeMode.dark);
      final head = server.jsonAt(_headPath);
      final snapshotPath =
          '/files/CovePlayer/sync-v1/snapshots/${head['snapshotHash']}.json';
      final snapshot = server.jsonAt(snapshotPath);
      (snapshot['state'] as Map<String, dynamic>)['themeMode'] = 'light';
      server.overwriteRaw(snapshotPath, jsonEncode(snapshot));

      await expectLater(device.sync(), throwsA(isA<WebDavBackupException>()));
      expect(device.preferences.themeMode, ThemeMode.dark);
    },
  );

  test(
    'missing strong ETag disables sync without changing preferences',
    () async {
      final server = _MemoryWebDavClient();
      final device = _Device(server);
      addTearDown(device.dispose);
      await device.sync();
      await device.preferences.setThemeMode(ThemeMode.dark);
      server.provideEtag = false;

      await expectLater(
        device.sync(),
        throwsA(
          isA<WebDavBackupException>().having(
            (error) => error.message,
            'message',
            contains('强 ETag'),
          ),
        ),
      );
      expect(device.preferences.themeMode, ThemeMode.dark);
    },
  );

  test('malformed ETag is not accepted as a strong validator', () async {
    final server = _MemoryWebDavClient();
    final device = _Device(server);
    addTearDown(device.dispose);
    await device.sync();
    server.etagOverride = 'not-quoted';

    await expectLater(
      device.sync(),
      throwsA(
        isA<WebDavBackupException>().having(
          (error) => error.message,
          'message',
          contains('强 ETag'),
        ),
      ),
    );
  });

  test('a server that silently ignores preconditions is rejected', () async {
    final server = _MemoryWebDavClient()..ignorePreconditions = true;
    final device = _Device(server);
    addTearDown(device.dispose);

    await expectLater(
      device.sync(),
      throwsA(
        isA<WebDavBackupException>().having(
          (error) => error.message,
          'message',
          contains('未正确执行条件写入'),
        ),
      ),
    );
  });

  test('a 412 head race is re-read once and retried safely', () async {
    final server = _MemoryWebDavClient();
    final device = _Device(server);
    addTearDown(device.dispose);
    await device.sync();
    await device.preferences.setThemeMode(ThemeMode.dark);
    server.rejectNextHeadUpdate = true;

    final result = await device.sync();

    expect(result.status, WebDavSyncStatus.synchronized);
    expect(server.rejectedHeadUpdates, 1);
    expect(
      server.requests.where(
        (request) =>
            request.method == 'PUT' &&
            request.path == _headPath &&
            request.headers.containsKey('if-match'),
      ),
      hasLength(3),
    );
  });

  test('a real concurrent head update is merged after the 412 retry', () async {
    final server = _MemoryWebDavClient();
    final first = _Device(server);
    final second = _Device(server);
    addTearDown(first.dispose);
    addTearDown(second.dispose);
    await first.sync();
    await second.sync(initialChoice: WebDavSyncInitialChoice.cloud);
    await first.preferences.setThemeMode(ThemeMode.dark);
    await second.preferences.setAutoPlayNext(false);
    var concurrentUpdateRan = false;
    server.beforeRequest = (request) async {
      if (!concurrentUpdateRan &&
          request.method == 'PUT' &&
          request.url.path == _headPath &&
          request.headers.keys.any((key) => key.toLowerCase() == 'if-match')) {
        concurrentUpdateRan = true;
        await first.sync();
      }
    };

    final result = await second.sync();
    server.beforeRequest = null;

    expect(concurrentUpdateRan, isTrue);
    expect(result.status, WebDavSyncStatus.synchronized);
    expect(second.preferences.themeMode, ThemeMode.dark);
    expect(second.preferences.autoPlayNext, isFalse);
  });

  test('checkpoint replaces a bounded patch chain with a snapshot', () async {
    final server = _MemoryWebDavClient();
    final storage = _MemorySecureStorage();
    final preferences = AppPreferences(storage: storage);
    final service = WebDavSyncService(
      storage: storage,
      client: server,
      checkpointPatchLimit: 2,
    );
    addTearDown(service.dispose);
    await service.synchronize(_configuration, preferences: preferences);
    await preferences.setThemeMode(ThemeMode.dark);
    await service.synchronize(_configuration, preferences: preferences);
    expect(server.jsonAt(_headPath)['patches'], hasLength(1));

    await preferences.setAutoPlayNext(false);
    await service.synchronize(_configuration, preferences: preferences);

    expect(server.jsonAt(_headPath)['patches'], isEmpty);
  });

  test('a local edit during network I/O is never overwritten', () async {
    final server = _MemoryWebDavClient();
    final device = _Device(server);
    addTearDown(device.dispose);
    await device.sync();
    var changed = false;
    server.beforeRequest = (request) async {
      if (!changed &&
          request.method == 'GET' &&
          request.url.path == _headPath) {
        changed = true;
        await device.preferences.setThemeMode(ThemeMode.dark);
      }
    };

    final result = await device.sync();

    expect(result.status, WebDavSyncStatus.localChangesPreserved);
    expect(device.preferences.themeMode, ThemeMode.dark);
  });

  test(
    'a rejected restore keeps the old baseline for the next merge',
    () async {
      final server = _MemoryWebDavClient();
      final first = _Device(server);
      final second = _Device(server);
      addTearDown(first.dispose);
      addTearDown(second.dispose);
      await first.sync();
      await second.sync(initialChoice: WebDavSyncInitialChoice.cloud);
      await first.preferences.setThemeMode(ThemeMode.dark);
      await first.sync();
      var changed = false;
      server.beforeRequest = (request) async {
        if (!changed &&
            request.method == 'GET' &&
            request.url.path == _headPath) {
          changed = true;
          await second.preferences.setAutoPlayNext(false);
        }
      };

      final interrupted = await second.sync();
      server.beforeRequest = null;
      final retried = await second.sync();

      expect(interrupted.status, WebDavSyncStatus.localChangesPreserved);
      expect(retried.status, WebDavSyncStatus.synchronized);
      expect(second.preferences.themeMode, ThemeMode.dark);
      expect(second.preferences.autoPlayNext, isFalse);
    },
  );

  test('timed out error bodies are cancelled', () async {
    final server = _MemoryWebDavClient();
    final device = _Device(
      server,
      requestTimeout: const Duration(milliseconds: 20),
    );
    addTearDown(device.dispose);
    await device.sync();
    server.hangHeadErrorBody = true;

    await expectLater(
      device.sync(),
      throwsA(
        isA<WebDavBackupException>().having(
          (error) => error.message,
          'message',
          contains('读取超时'),
        ),
      ),
    );
    expect(server.hungStreamCancelled, isTrue);
  });
}

class _Device {
  _Device(
    this.server, {
    Duration requestTimeout = WebDavBackupService.remoteRequestTimeout,
  }) : storage = _MemorySecureStorage() {
    preferences = AppPreferences(storage: storage);
    service = WebDavSyncService(
      storage: storage,
      client: server,
      requestTimeout: requestTimeout,
    );
  }

  final _MemoryWebDavClient server;
  final _MemorySecureStorage storage;
  late AppPreferences preferences;
  late WebDavSyncService service;

  Future<WebDavSyncResult> sync({
    WebDavSyncInitialChoice? initialChoice,
    Map<String, WebDavSyncConflictChoice>? conflictChoices,
  }) {
    return service.synchronize(
      _configuration,
      preferences: preferences,
      initialChoice: initialChoice,
      conflictChoices: conflictChoices,
    );
  }

  void dispose() => service.dispose();
}

class _MemorySecureStorage extends FlutterSecureStorage {
  final Map<String, String> values = <String, String>{};

  @override
  Future<String?> read({
    required String key,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async => values[key];

  @override
  Future<void> write({
    required String key,
    required String? value,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    if (value == null) {
      values.remove(key);
    } else {
      values[key] = value;
    }
  }

  @override
  Future<void> delete({
    required String key,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    values.remove(key);
  }
}

class _MemoryWebDavClient extends http.BaseClient {
  final Map<String, _StoredResource> _files = <String, _StoredResource>{};
  final Set<String> _collections = <String>{};
  final List<_RecordedRequest> requests = <_RecordedRequest>[];
  var provideEtag = true;
  String? etagOverride;
  var ignorePreconditions = false;
  var hangHeadErrorBody = false;
  var hungStreamCancelled = false;
  var rejectNextHeadUpdate = false;
  var rejectedHeadUpdates = 0;
  var _version = 0;
  Future<void> Function(http.BaseRequest request)? beforeRequest;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    await beforeRequest?.call(request);
    final path = request.url.path;
    final headers = <String, String>{
      for (final entry in request.headers.entries)
        entry.key.toLowerCase(): entry.value,
    };
    final body = request is http.Request ? request.body : '';
    requests.add(_RecordedRequest(request.method, path, headers, body));

    if (request.method == 'MKCOL') {
      final created = _collections.add(path);
      return _response('', created ? 201 : 405);
    }
    if (request.method == 'GET') {
      if (path == _headPath && hangHeadErrorBody) {
        final controller = StreamController<List<int>>(
          onCancel: () => hungStreamCancelled = true,
        );
        return http.StreamedResponse(controller.stream, 500);
      }
      final resource = _files[path];
      if (resource == null) return _response('', 404);
      return _response(
        resource.body,
        200,
        headers: provideEtag
            ? {'etag': etagOverride ?? resource.etag}
            : const {},
      );
    }
    if (request.method == 'PUT') {
      final current = _files[path];
      if (!ignorePreconditions &&
          headers['if-none-match'] == '*' &&
          current != null) {
        return _response('', 412);
      }
      final ifMatch = headers['if-match'];
      if (!ignorePreconditions && ifMatch != null) {
        if (path == _headPath && rejectNextHeadUpdate) {
          rejectNextHeadUpdate = false;
          rejectedHeadUpdates++;
          return _response('', 412);
        }
        if (current == null || current.etag != ifMatch) {
          return _response('', 412);
        }
      }
      final status = current == null ? 201 : 204;
      _files[path] = _StoredResource(body, '"${++_version}"');
      return _response('', status);
    }
    return _response('', 405);
  }

  Map<String, dynamic> jsonAt(String path) =>
      jsonDecode(_files[path]!.body) as Map<String, dynamic>;

  String rawAt(String path) => _files[path]!.body;

  void overwriteRaw(String path, String body) {
    final current = _files[path]!;
    _files[path] = _StoredResource(body, current.etag);
  }

  http.StreamedResponse _response(
    String body,
    int statusCode, {
    Map<String, String> headers = const {},
  }) {
    final bytes = utf8.encode(body);
    return http.StreamedResponse(
      Stream<List<int>>.value(bytes),
      statusCode,
      headers: headers,
      contentLength: bytes.length,
    );
  }
}

class _StoredResource {
  const _StoredResource(this.body, this.etag);
  final String body;
  final String etag;
}

class _RecordedRequest {
  const _RecordedRequest(this.method, this.path, this.headers, this.body);
  final String method;
  final String path;
  final Map<String, String> headers;
  final String body;
}
