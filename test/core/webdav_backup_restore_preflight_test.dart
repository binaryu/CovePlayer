import 'dart:convert';

import 'package:cove_player/core/storage/app_preferences.dart';
import 'package:cove_player/core/storage/webdav_backup_service.dart';
import 'package:cove_player/features/servers/server.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

const _server = Server(
  id: 'https://emby.example.com::user-1',
  kind: ServerKind.emby,
  url: 'https://emby.example.com',
  token: 'token-1',
  userId: 'user-1',
  userName: 'Alice',
  deviceId: 'device-1',
);

void main() {
  late AppPreferences preferences;
  late WebDavBackupService service;

  setUp(() {
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    preferences = AppPreferences();
    service = WebDavBackupService();
  });

  tearDown(() => service.dispose());

  Map<String, dynamic> backup({bool includesLoginSessions = false}) {
    return jsonDecode(
          service.buildBackup(
            preferences: preferences,
            servers: const [_server],
            includeLoginSessions: includesLoginSessions,
          ),
        )
        as Map<String, dynamic>;
  }

  test(
    'preflight returns immutable validated values without restoring them',
    () {
      final preview = service.preflightRestore(
        backup(includesLoginSessions: true),
        preferences: preferences,
      );

      expect(preview.createdAt, isA<DateTime>());
      expect(preview.preferences, preferences.toBackupJson());
      expect(preview.includesLoginSessions, isTrue);
      expect(preview.hasRestorableSessions, isTrue);
      expect(preview.servers, hasLength(1));
      expect(preview.servers.single.id, _server.id);
      expect(preview.servers.single.token, _server.token);
      expect(
        () => preview.preferences['themeMode'] = 'dark',
        throwsUnsupportedError,
      );
      final accentColors = preview.preferences['accentColors'] as List<Object?>;
      expect(() => accentColors.add(0xFF000000), throwsUnsupportedError);
      expect(() => preview.servers.add(_server), throwsUnsupportedError);
      expect(preferences.themeMode, ThemeMode.system);
    },
  );

  test('WebDAV preferences reject removed legacy accent-theme values', () {
    final document = backup();
    final values = Map<String, dynamic>.from(
      document['preferences'] as Map<String, dynamic>,
    )..['accentTheme'] = 'teal';
    document['preferences'] = values;

    expect(
      () => service.preflightRestore(document, preferences: preferences),
      throwsA(isA<WebDavBackupException>()),
    );
  });

  test('WebDAV rejects every pre-V5 backup schema', () {
    for (final version in [1, 2, 3, 4]) {
      final document = backup()..['schemaVersion'] = version;
      expect(
        () => service.preflightRestore(document, preferences: preferences),
        throwsA(isA<WebDavBackupException>()),
      );
    }
  });

  test('WebDAV preflight validates and freezes appearance preferences', () async {
    await preferences.setPaletteStyle(AppPaletteStyle.vibrant);
    await preferences.setColorSpec(AppColorSpec.spec2025);
    await preferences.setCupertinoGlassStyle(CupertinoGlassStyle.frosted);
    final preview = service.preflightRestore(
      backup(),
      preferences: preferences,
    );

    expect(preview.preferences['miuixPaletteStyle'], 'vibrant');
    expect(preview.preferences['colorSpec'], 'spec2025');
    expect(preview.preferences['cupertinoGlassStyle'], 'frosted');
    expect(
      () => preview.preferences['miuixPaletteStyle'] = 'neutral',
      throwsUnsupportedError,
    );
    expect(
      () => preview.preferences['colorSpec'] = 'spec2021',
      throwsUnsupportedError,
    );

    for (final invalid in [
      <String, Object?>{'miuixPaletteStyle': 'unsupported'},
      <String, Object?>{'colorSpec': 'future'},
      <String, Object?>{'cupertinoGlassStyle': 'true'},
    ]) {
      final document = backup();
      document['preferences'] = <String, dynamic>{
        ...document['preferences'] as Map<String, dynamic>,
        ...invalid,
      };
      expect(
        () => service.preflightRestore(document, preferences: preferences),
        throwsA(isA<WebDavBackupException>()),
      );
    }
  });

  test(
    'WebDAV rejects insecure transport before sending Basic credentials',
    () async {
      final client = _UnexpectedClient();
      final insecureService = WebDavBackupService(client: client);
      addTearDown(insecureService.dispose);
      const insecureConfiguration = WebDavConfiguration(
        url: 'http://dav.example.com',
        userName: 'alice',
        password: 'secret',
        remotePath: 'CovePlayer',
      );

      expect(insecureConfiguration.hasSecureUrl, isFalse);
      await expectLater(
        insecureService.testConnection(insecureConfiguration),
        throwsA(
          isA<WebDavBackupException>().having(
            (error) => error.message,
            'message',
            'WebDAV 仅支持 HTTPS 地址',
          ),
        ),
      );
      expect(client.wasCalled, isFalse);
    },
  );

  test(
    'WebDAV rejects remote paths that can escape the configured directory',
    () async {
      final client = _UnexpectedClient();
      final invalidService = WebDavBackupService(client: client);
      addTearDown(invalidService.dispose);
      const configuration = WebDavConfiguration(
        url: 'https://dav.example.com/files',
        userName: 'alice',
        password: 'secret',
        remotePath: '../outside',
      );

      expect(configuration.hasValidRemotePath, isFalse);
      expect(configuration.isComplete, isFalse);
      await expectLater(
        invalidService.testConnection(configuration),
        throwsA(isA<WebDavBackupException>()),
      );
      expect(client.wasCalled, isFalse);
    },
  );

  test(
    'WebDAV keeps nested remote paths below the configured URL path',
    () async {
      final client = _RecordingClient(http.Response('', 204));
      final nestedService = WebDavBackupService(client: client);
      addTearDown(nestedService.dispose);
      const configuration = WebDavConfiguration(
        url: 'https://dav.example.com/files',
        userName: 'alice',
        password: 'secret',
        remotePath: 'CovePlayer/weekly',
      );

      await nestedService.testConnection(configuration);

      expect(client.request.url.path, '/files/CovePlayer/weekly/');
      expect(
        configuration.backupUri.path,
        '/files/CovePlayer/weekly/coveplayer-settings-android.json',
      );
    },
  );

  test(
    'WebDAV creates nested remote directories one level at a time',
    () async {
      final client = _SequenceClient([
        http.Response('', 201),
        http.Response('', 201),
        http.Response('', 204),
      ]);
      final directoryService = WebDavBackupService(client: client);
      addTearDown(directoryService.dispose);
      const configuration = WebDavConfiguration(
        url: 'https://dav.example.com/files',
        userName: 'alice',
        password: 'secret',
        remotePath: 'CovePlayer/weekly',
      );

      await directoryService.createRemoteDirectory(configuration);

      expect(client.requests.take(2).map((request) => request.method), [
        'MKCOL',
        'MKCOL',
      ]);
      expect(client.requests[0].url.path, '/files/CovePlayer/');
      expect(client.requests[1].url.path, '/files/CovePlayer/weekly/');
    },
  );

  test('WebDAV treats existing remote directories as successful', () async {
    final client = _SequenceClient([
      http.Response('', 405),
      http.Response('', 405),
      http.Response('', 204),
    ]);
    final directoryService = WebDavBackupService(client: client);
    addTearDown(directoryService.dispose);

    await directoryService.createRemoteDirectory(
      const WebDavConfiguration(
        url: 'https://dav.example.com',
        userName: 'alice',
        password: 'secret',
        remotePath: 'CovePlayer/weekly',
      ),
    );

    expect(client.requests, hasLength(3));
  });

  test('WebDAV stops directory creation on an unexpected response', () async {
    final client = _SequenceClient([
      http.Response('', 201),
      http.Response('', 403),
    ]);
    final directoryService = WebDavBackupService(client: client);
    addTearDown(directoryService.dispose);

    await expectLater(
      directoryService.createRemoteDirectory(
        const WebDavConfiguration(
          url: 'https://dav.example.com',
          userName: 'alice',
          password: 'secret',
          remotePath: 'CovePlayer/weekly',
        ),
      ),
      throwsA(
        isA<WebDavBackupException>().having(
          (error) => error.message,
          'message',
          '创建目录失败：无访问权限，请联系服主确认账号或 IP 限制',
        ),
      ),
    );
    expect(client.requests, hasLength(2));
  });

  test(
    'WebDAV archives the previous version before uploading the latest file',
    () async {
      final encrypted = await service.encryptBackup(jsonEncode(backup()), 'secret');
      final previous = jsonDecode(encrypted) as Map<String, dynamic>;
      final client = _SequenceClient([
        http.Response.bytes(utf8.encode(jsonEncode(previous)), 200),
        http.Response('', 201),
        http.Response('', 201),
        http.Response('<d:multistatus xmlns:d="DAV:"/>', 207),
      ]);
      final historyService = WebDavBackupService(client: client);
      addTearDown(historyService.dispose);
      const configuration = WebDavConfiguration(
        url: 'https://dav.example.com/files',
        userName: 'alice',
        password: 'secret',
        remotePath: 'CovePlayer',
      );
      final createdAt = DateTime.utc(2026, 8, 13, 12, 34, 56, 789);

      await historyService.uploadWithHistory(
        configuration,
        encrypted,
        createdAt: createdAt,
      );

      expect(client.requests.map((request) => request.method), [
        'GET', 'PUT', 'PUT', 'PROPFIND',
      ]);
      expect(jsonDecode((client.requests[1] as http.Request).body), previous);
      expect(
        client.requests[2].url.path,
        '/files/CovePlayer/coveplayer-settings-android.json',
      );
      expect(
        client.requests[1].url.path,
        '/files/CovePlayer/coveplayer-settings-android-history-20260813T123456789Z.json',
      );
    },
  );

  test('WebDAV lists only same-directory timestamped backup files', () async {
    final xml = '''<?xml version="1.0" encoding="utf-8"?>
<d:multistatus xmlns:d="DAV:">
  <d:response><d:href>/files/CovePlayer/</d:href></d:response>
  <d:response><d:href>/files/CovePlayer/coveplayer-settings-android.json</d:href></d:response>
  <d:response><d:href>/files/CovePlayer/coveplayer-settings-android-history-20260812T123456000Z.json</d:href></d:response>
  <d:response><d:href>/files/CovePlayer/coveplayer-settings-android-history-20260813T123456000Z.json</d:href></d:response>
  <d:response><d:href>/files/outside/coveplayer-settings-android-history-20260814T123456000Z.json</d:href></d:response>
  <d:response><d:href>/files/CovePlayer/random.json</d:href></d:response>
</d:multistatus>''';
    final client = _StaticClient(http.Response(xml, 207));
    final historyService = WebDavBackupService(client: client);
    addTearDown(historyService.dispose);

    final versions = await historyService.listBackupVersions(
      const WebDavConfiguration(
        url: 'https://dav.example.com/files',
        userName: 'alice',
        password: 'secret',
        remotePath: 'CovePlayer',
      ),
    );

    expect(versions.map((version) => version.fileName), [
      'coveplayer-settings-android.json',
      'coveplayer-settings-android-history-20260813T123456000Z.json',
      'coveplayer-settings-android-history-20260812T123456000Z.json',
    ]);
    expect(versions.first.isLatest, isTrue);
  });

  test(
    'WebDAV rejects a history download outside its configured directory',
    () async {
      final client = _UnexpectedClient();
      final historyService = WebDavBackupService(client: client);
      addTearDown(historyService.dispose);
      const configuration = WebDavConfiguration(
        url: 'https://dav.example.com/files',
        userName: 'alice',
        password: 'secret',
        remotePath: 'CovePlayer',
      );
      final version = WebDavBackupVersion(
        fileName:
            'coveplayer-settings-android-history-20260813T123456000Z.json',
        uri: Uri.parse(
          'https://dav.example.com/files/outside/coveplayer-settings-android-history-20260813T123456000Z.json',
        ),
        createdAt: null,
        isLatest: false,
      );

      await expectLater(
        historyService.downloadVersion(configuration, version),
        throwsA(isA<WebDavBackupException>()),
      );
      expect(client.wasCalled, isFalse);
    },
  );

  test(
    'WebDAV limits declared backup response size before reading it',
    () async {
      final oversizedService = WebDavBackupService(
        client: _StaticClient(
          http.Response('', 200),
          contentLength: WebDavBackupService.remoteBackupMaxBytes + 1,
        ),
      );
      addTearDown(oversizedService.dispose);

      await expectLater(
        oversizedService.download(
          const WebDavConfiguration(
            url: 'https://dav.example.com',
            userName: 'alice',
            password: 'secret',
            remotePath: 'CovePlayer',
          ),
        ),
        throwsA(isA<WebDavBackupException>()),
      );
    },
  );

  test('invalid preferences fail preflight without changing current state', () {
    final document = backup();
    document['preferences'] = <String, dynamic>{'themeMode': 'unsupported'};

    expect(
      () => service.preflightRestore(document, preferences: preferences),
      throwsA(isA<WebDavBackupException>()),
    );
    expect(preferences.themeMode, ThemeMode.system);
  });

  test('an empty claimed session list remains a valid preference restore', () {
    final document = backup(includesLoginSessions: true);
    document['servers'] = <Object?>[];

    final preview = service.preflightRestore(
      document,
      preferences: preferences,
    );

    expect(preview.includesLoginSessions, isTrue);
    expect(preview.servers, isEmpty);
    expect(preview.hasRestorableSessions, isFalse);
  });

  test('preflight rejects malformed restore document fields', () {
    final invalidDocuments = <Map<String, dynamic>>[
      <String, dynamic>{...backup(), 'schemaVersion': 1.0},
      <String, dynamic>{...backup(), 'createdAt': 'not-a-date'},
      <String, dynamic>{...backup(), 'includesLoginSessions': 'false'},
      <String, dynamic>{
        ...backup(),
        'preferences': const <String, dynamic>{'autoPlayNext': 'true'},
      },
      <String, dynamic>{...backup(), 'servers': <Object?>[]},
      <String, dynamic>{...backup(includesLoginSessions: true)}
        ..remove('servers'),
    ];

    for (final document in invalidDocuments) {
      expect(
        () => service.preflightRestore(document, preferences: preferences),
        throwsA(isA<WebDavBackupException>()),
      );
    }
  });

  test(
    'claimed sessions reject every malformed server instead of dropping it',
    () {
      Map<String, dynamic> withServers(Object? servers) {
        final document = backup(includesLoginSessions: true);
        document['servers'] = servers;
        return document;
      }

      Map<String, dynamic> serverPayload([Map<String, dynamic>? changes]) => {
        ..._server.toJson(),
        ...?changes,
      };

      final malformedLists = <Object?>[
        <Object?>['not-an-object'],
        <Object?>[
          serverPayload(<String, dynamic>{'token': ''}),
        ],
        <Object?>[
          serverPayload(<String, dynamic>{'kind': 'other'}),
        ],
        <Object?>[
          serverPayload(<String, dynamic>{'url': 'file:///not-a-server'}),
        ],
        <Object?>[
          serverPayload(<String, dynamic>{'note': 42}),
        ],
        <Object?>[
          serverPayload(<String, dynamic>{'lastOpenedAt': 'not-a-date'}),
        ],
        <Object?>[serverPayload(), serverPayload()],
      ];

      expect(
        () => service.preflightRestore(
          withServers(<String, dynamic>{}),
          preferences: preferences,
        ),
        throwsA(isA<WebDavBackupException>()),
      );
      for (final servers in malformedLists) {
        expect(
          () => service.preflightRestore(
            withServers(servers),
            preferences: preferences,
          ),
          throwsA(isA<WebDavBackupException>()),
        );
      }
    },
  );

  test('download wraps malformed JSON documents as backup errors', () async {
    final invalidService = WebDavBackupService(
      client: _StaticClient(http.Response('[]', 200)),
    );
    addTearDown(invalidService.dispose);

    await expectLater(
      invalidService.download(
        const WebDavConfiguration(
          url: 'https://dav.example.com',
          userName: 'alice',
          password: 'secret',
          remotePath: 'CovePlayer',
        ),
      ),
      throwsA(isA<WebDavBackupException>()),
    );
  });
}

class _StaticClient extends http.BaseClient {
  _StaticClient(this.response, {this.contentLength});

  final http.Response response;
  final int? contentLength;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    return http.StreamedResponse(
      Stream<List<int>>.value(response.bodyBytes),
      response.statusCode,
      headers: response.headers,
      contentLength: contentLength,
    );
  }
}

class _RecordingClient extends _StaticClient {
  _RecordingClient(super.response);

  late http.BaseRequest request;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest value) async {
    request = value;
    return super.send(value);
  }
}

class _SequenceClient extends http.BaseClient {
  _SequenceClient(this.responses);

  final List<http.Response> responses;
  final requests = <http.BaseRequest>[];

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    requests.add(request);
    final response = responses.removeAt(0);
    return http.StreamedResponse(
      Stream<List<int>>.value(response.bodyBytes),
      response.statusCode,
      headers: response.headers,
    );
  }
}

class _UnexpectedClient extends http.BaseClient {
  var wasCalled = false;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) {
    wasCalled = true;
    throw StateError('The client must not receive an insecure request.');
  }
}
