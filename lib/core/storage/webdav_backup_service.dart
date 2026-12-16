import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:cryptography/cryptography.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'package:xml/xml.dart';

import '../network/cove_user_agent.dart';
import '../network/cove_http_client.dart';
import '../network/server_http_error_message.dart';
import '../diagnostics/runtime_diagnostic_log.dart';
import '../domain/server.dart';
import '../trakt/trakt_service.dart';
import 'app_preferences.dart';
import 'cove_secure_storage.dart';

class WebDavConfiguration {
  static const defaultRemoteDirectoryName = 'CovePlayer';

  const WebDavConfiguration({
    required this.url,
    required this.userName,
    required this.remotePath,
    this.password = '',
  });

  final String url;
  final String userName;
  final String remotePath;
  final String password;

  /// WebDAV currently uses Basic authentication. Accepting an insecure URL
  /// here would send both the password and optional session backups in clear
  /// text, so transport security is a protocol requirement, not a UI hint.
  static bool isSecureUrl(String value) {
    final uri = Uri.tryParse(value.trim());
    return uri != null &&
        uri.isAbsolute &&
        uri.scheme == 'https' &&
        uri.host.isNotEmpty &&
        uri.userInfo.isEmpty &&
        uri.query.isEmpty &&
        uri.fragment.isEmpty;
  }

  bool get hasSecureUrl => isSecureUrl(url);

  static bool isValidRemotePath(String value) {
    final normalized = value.trim();
    if (normalized.isEmpty) return false;
    return normalized.split('/').every((segment) {
      final part = segment.trim();
      return part.isNotEmpty &&
          part != '.' &&
          part != '..' &&
          !part.contains(RegExp(r'[\\?#\u0000-\u001F\u007F]'));
    });
  }

  bool get hasValidRemotePath => isValidRemotePath(remotePath);

  /// 当 WebDAV 地址已经定位到 CovePlayer 目录时，不重复拼接默认目录名。
  List<String> get remoteDirectoryPathSegments {
    final configured = remotePath
        .trim()
        .split('/')
        .map((segment) => segment.trim())
        .toList(growable: false);
    final baseSegments = Uri.parse(url.trim()).pathSegments
        .where((segment) => segment.isNotEmpty)
        .toList();
    if (baseSegments.isNotEmpty &&
        configured.isNotEmpty &&
        baseSegments.last.toLowerCase() == configured.first.toLowerCase()) {
      return configured.skip(1).toList(growable: false);
    }
    return configured;
  }

  Uri get remoteDirectoryBaseUri {
    if (!hasSecureUrl || !hasValidRemotePath) {
      throw const WebDavBackupException('WebDAV 仅支持 HTTPS 地址');
    }
    final base = Uri.parse(url.trim());
    final basePath = base.path.endsWith('/') ? base.path : '${base.path}/';
    return base.replace(path: basePath);
  }

  Uri get remoteDirectoryUri {
    var directory = remoteDirectoryBaseUri;
    for (final segment in remoteDirectoryPathSegments) {
      directory = directory.replace(path: '${directory.path}$segment/');
    }
    return directory;
  }

  Uri get backupUri =>
      remoteDirectoryUri.resolve(WebDavBackupService.latestBackupFileName);

  bool get isComplete =>
      hasSecureUrl && hasValidRemotePath && userName.trim().isNotEmpty;
}

class WebDavRestorePreflight {
  WebDavRestorePreflight({
    required this.createdAt,
    required Map<String, dynamic> preferences,
    required this.includesLoginSessions,
    this.wasEncrypted = false,
    required List<Server> servers,
    Map<String, dynamic>? serverPlaybackHistory,
    Map<String, dynamic>? proxyRoutes,
    Map<String, dynamic>? aiSubtitleService,
    Map<String, dynamic>? traktAccount,
  }) : preferences = _freezeJsonObject(preferences),
       servers = List<Server>.unmodifiable(servers),
       serverPlaybackHistory = serverPlaybackHistory == null
           ? null
           : _freezeJsonObject(serverPlaybackHistory),
       proxyRoutes = proxyRoutes == null
           ? null
           : _freezeJsonObject(proxyRoutes),
       aiSubtitleService = aiSubtitleService == null
           ? null
           : _freezeJsonObject(aiSubtitleService),
       traktAccount = traktAccount == null
           ? null
           : _freezeJsonObject(traktAccount);

  final DateTime createdAt;
  final Map<String, dynamic> preferences;
  final bool includesLoginSessions;
  final bool wasEncrypted;
  final List<Server> servers;
  final Map<String, dynamic>? serverPlaybackHistory;
  final Map<String, dynamic>? proxyRoutes;
  final Map<String, dynamic>? aiSubtitleService;
  final Map<String, dynamic>? traktAccount;

  bool get hasRestorableSessions => includesLoginSessions && servers.isNotEmpty;
  bool get hasPreferences => preferences.isNotEmpty;
  bool get hasServerPlaybackHistory {
    final records = serverPlaybackHistory?['records'];
    return records is List && records.isNotEmpty;
  }
}

enum WebDavBackupSection {
  appPreferences,
  danmaku,
  serverSessions,
  playbackHistory,
  networkProxy,
  aiSubtitleService,
  traktAccount,
}

class WebDavBackupVersion {
  const WebDavBackupVersion({
    required this.fileName,
    required this.uri,
    required this.createdAt,
    required this.isLatest,
  });

  final String fileName;
  final Uri uri;
  final DateTime? createdAt;
  final bool isLatest;
}

class WebDavBackupService {
  WebDavBackupService({FlutterSecureStorage? storage, http.Client? client})
    : _storage = storage ?? coveSecureStorage,
      _client =
          client ??
          CoveNetworkSecurity.createClient(service: CoveNetworkService.webDav);

  static const _urlKey = 'webdav_url';
  static const _userNameKey = 'webdav_username';
  static const _passwordKey = 'webdav_password';
  static const _remotePathKey = 'webdav_remote_path';
  static const _latestOnlyKey = 'webdav_backup_latest_only';
  static const _includeSessionsKey = 'webdav_backup_include_sessions';
  static const _sectionsKey = 'webdav_backup_sections';

  /// Full WebDAV backups and local preference exports use one strict schema.
  static const schemaVersion = 7;
  static const localConfigurationMaxBytes = 1024 * 1024;
  static const remoteBackupMaxBytes = 1024 * 1024;
  static const remoteRequestTimeout = Duration(seconds: 30);
  static const localConfigurationFormat = 'coveplayer-local-configuration';
  static const localConfigurationVersion = 7;
  static const latestBackupFileName = 'coveplayer-settings-android.json';
  static const historyBackupPrefix = 'coveplayer-settings-android-history-';
  static const historyBackupSuffix = '.json';
  static const maxHistoryBackups = 10;
  static const _localConfigurationFormatMessage = '本地配置文件格式不受支持';
  static const encryptedBackupFormat = 'coveplayer-encrypted-backup';
  static const _encryptedBackupVersion = 1;
  static const _kdfIterations = 600000;
  static const _kdfName = 'pbkdf2-hmac-sha256';
  static const _cipherName = 'aes-256-gcm';

  final FlutterSecureStorage _storage;
  final http.Client _client;

  Future<WebDavConfiguration> readConfiguration() async {
    try {
      final values = await Future.wait([
        _storage.read(key: _urlKey),
        _storage.read(key: _userNameKey),
        _storage.read(key: _passwordKey),
        _storage.read(key: _remotePathKey),
      ]);
      return WebDavConfiguration(
        url: values[0] ?? '',
        userName: values[1] ?? '',
        password: values[2] ?? '',
        remotePath: values[3] ?? WebDavConfiguration.defaultRemoteDirectoryName,
      );
    } on Object catch (error) {
      RuntimeDiagnosticLog.instance.record(
        level: RuntimeDiagnosticLevel.warning,
        category: RuntimeDiagnosticCategory.app,
        event: 'webdav_configuration_restore_failed',
        fields: {'error_type': error.runtimeType.toString()},
      );
      return const WebDavConfiguration(
        url: '',
        userName: '',
        remotePath: WebDavConfiguration.defaultRemoteDirectoryName,
      );
    }
  }

  Future<void> saveConfiguration(WebDavConfiguration value) {
    _ensureCompleteConfiguration(value);
    return Future.wait([
      _storage.write(
        key: _urlKey,
        value: value.url.trim().replaceFirst(RegExp(r'/+$'), ''),
      ),
      _storage.write(key: _userNameKey, value: value.userName.trim()),
      _storage.write(key: _passwordKey, value: value.password),
      _storage.write(key: _remotePathKey, value: value.remotePath.trim()),
    ]);
  }

  Future<bool> readLatestOnly() async =>
      await _storage.read(key: _latestOnlyKey) == 'true';

  Future<void> setLatestOnly(bool value) =>
      _storage.write(key: _latestOnlyKey, value: '$value');

  Future<bool> readIncludeSessions() async =>
      await _storage.read(key: _includeSessionsKey) != 'false';

  Future<void> setIncludeSessions(bool value) =>
      _storage.write(key: _includeSessionsKey, value: '$value');

  Future<Set<WebDavBackupSection>> readBackupSections() async {
    final stored = await _storage.read(key: _sectionsKey);
    if (stored == null) {
      final sessions = await readIncludeSessions();
      return {
        WebDavBackupSection.appPreferences,
        WebDavBackupSection.danmaku,
        if (sessions) WebDavBackupSection.serverSessions,
        if (sessions) WebDavBackupSection.playbackHistory,
      };
    }
    final decoded = jsonDecode(stored);
    if (decoded is! List ||
        decoded.isEmpty ||
        decoded.any((value) => value is! String)) {
      throw const FormatException('备份内容选择无效');
    }
    final names = decoded.cast<String>();
    final selected = {
      for (final name in names)
        WebDavBackupSection.values
            .where((item) => item.name == name)
            .firstOrNull,
    };
    if (selected.contains(null) || selected.length != names.length) {
      throw const FormatException('备份内容选择无效');
    }
    return selected.cast<WebDavBackupSection>();
  }

  Future<void> setBackupSections(Set<WebDavBackupSection> sections) {
    if (sections.isEmpty) throw const FormatException('至少选择一项备份内容');
    return _storage.write(
      key: _sectionsKey,
      value: jsonEncode([
        for (final section in WebDavBackupSection.values)
          if (sections.contains(section)) section.name,
      ]),
    );
  }

  Future<void> testConnection(WebDavConfiguration configuration) async {
    _ensureCompleteConfiguration(configuration);
    final statusCode = await _remoteDirectoryStatus(configuration);
    if (statusCode == 404) {
      await createRemoteDirectory(configuration);
      return;
    }
    _checkRemoteDirectoryStatus(statusCode);
  }

  /// Creates each missing collection below the configured WebDAV base path.
  ///
  /// WebDAV `MKCOL` only creates one level at a time. A 405 response is the
  /// standard response from many servers when that collection already exists,
  /// so it is treated as success and the next level is attempted.
  Future<void> createRemoteDirectory(WebDavConfiguration configuration) async {
    _ensureCompleteConfiguration(configuration);
    var current = configuration.remoteDirectoryBaseUri;
    for (final segment in configuration.remoteDirectoryPathSegments) {
      current = current.replace(path: '${current.path}$segment/');
      final response = await _client
          .send(
            http.Request('MKCOL', current)
              ..headers.addAll(_headers(configuration)),
          )
          .timeout(remoteRequestTimeout);
      if (response.statusCode != 201 && response.statusCode != 405) {
        await response.stream.drain<void>().timeout(remoteRequestTimeout);
        throw WebDavBackupException(
          '创建目录失败：${serverHttpErrorMessage(response.statusCode)}',
        );
      }
      await response.stream.drain<void>().timeout(remoteRequestTimeout);
    }
    _checkRemoteDirectoryStatus(await _remoteDirectoryStatus(configuration));
  }

  String buildBackup({
    required AppPreferences preferences,
    required List<Server> servers,
    required bool includeLoginSessions,
    Set<WebDavBackupSection>? sections,
    Map<String, Object?>? serverPlaybackHistory,
    Map<String, Object?>? traktAccount,
  }) {
    if (sections != null &&
        (sections.isEmpty ||
            sections.contains(WebDavBackupSection.serverSessions) !=
                includeLoginSessions ||
            serverPlaybackHistory != null &&
                !sections.contains(WebDavBackupSection.playbackHistory) ||
            (traktAccount != null) !=
                sections.contains(WebDavBackupSection.traktAccount))) {
      throw const FormatException('备份内容选择无效');
    }
    final values = preferences.toBackupJson();
    final selectedPreferences = sections == null
        ? values
        : <String, Object?>{
            for (final entry in values.entries)
              if ((entry.key.startsWith('danmaku') ||
                      entry.key == 'danmuApiEndpoints')
                  ? sections.contains(WebDavBackupSection.danmaku)
                  : sections.contains(WebDavBackupSection.appPreferences))
                entry.key: entry.value,
          };
    final json = <String, Object?>{
      'schemaVersion': schemaVersion,
      'createdAt': DateTime.now().toUtc().toIso8601String(),
      'preferences': selectedPreferences,
      if (sections != null)
        'selectedPreferenceKeys': selectedPreferences.keys.toList(),
      'includesLoginSessions': includeLoginSessions,
      'serverPlaybackHistory': serverPlaybackHistory,
      if (sections?.contains(WebDavBackupSection.networkProxy) == true)
        'networkProxyRoutes': preferences.exportProxyRoutesBackupJson(),
      if (sections?.contains(WebDavBackupSection.aiSubtitleService) == true)
        'aiSubtitleService': preferences.exportAiSubtitleBackupJson(),
      'traktAccount': ?traktAccount,
    };
    if (includeLoginSessions) {
      json['servers'] = servers.map((server) => server.toJson()).toList();
    }
    return jsonEncode(json);
  }

  Future<String> encryptBackup(String backup, String passphrase) async {
    if (passphrase.isEmpty) {
      throw const WebDavBackupException('请先配置 WebDAV 密码，无法加密备份');
    }
    final random = Random.secure();
    final salt = List<int>.generate(16, (_) => random.nextInt(256));
    final nonce = List<int>.generate(12, (_) => random.nextInt(256));
    final key = await Pbkdf2.hmacSha256(
      iterations: _kdfIterations,
      bits: 256,
    ).deriveKeyFromPassword(password: passphrase, nonce: salt);
    final box = await AesGcm.with256bits().encrypt(
      utf8.encode(backup),
      secretKey: key,
      nonce: nonce,
      aad: _backupAad,
    );
    return jsonEncode({
      'format': encryptedBackupFormat,
      'version': _encryptedBackupVersion,
      'kdf': _kdfName,
      'iterations': _kdfIterations,
      'salt': base64Encode(salt),
      'cipher': _cipherName,
      'nonce': base64Encode(box.nonce),
      'ciphertext': base64Encode(box.cipherText),
      'mac': base64Encode(box.mac.bytes),
    });
  }

  bool isEncryptedBackup(Map<String, dynamic> backup) =>
      backup['format'] == encryptedBackupFormat;

  Future<Map<String, dynamic>> decodeBackup(
    Map<String, dynamic> backup, {
    required String passphrase,
  }) async {
    if (!isEncryptedBackup(backup)) {
      throw const WebDavBackupException('仅支持加密的 WebDAV 备份');
    }
    if (passphrase.isEmpty) {
      throw const WebDavBackupException('请输入备份口令');
    }
    try {
      final parts = _encryptedParts(backup);
      final key = await Pbkdf2.hmacSha256(
        iterations: _kdfIterations,
        bits: 256,
      ).deriveKeyFromPassword(password: passphrase, nonce: parts.salt);
      final plain = await AesGcm.with256bits().decrypt(
        SecretBox(parts.ciphertext, nonce: parts.nonce, mac: Mac(parts.mac)),
        secretKey: key,
        aad: _backupAad,
      );
      return _normalizeBackupDocument(
        _jsonObject(jsonDecode(utf8.decode(plain))),
      );
    } on SecretBoxAuthenticationError {
      throw const WebDavBackupAuthenticationException('备份密码不匹配或文件已损坏');
    } on FormatException {
      throw const WebDavBackupException('加密备份文件格式不受支持');
    }
  }

  List<int> get _backupAad => utf8.encode(
    '$encryptedBackupFormat:$_encryptedBackupVersion:$_kdfName:$_kdfIterations:$_cipherName',
  );

  ({List<int> salt, List<int> nonce, List<int> ciphertext, List<int> mac})
  _encryptedParts(Map<String, dynamic> backup) {
    if (!isEncryptedBackup(backup) ||
        !_hasOnlyKeys(backup, const {
          'format',
          'version',
          'kdf',
          'iterations',
          'salt',
          'cipher',
          'nonce',
          'ciphertext',
          'mac',
        }) ||
        backup['version'] != _encryptedBackupVersion ||
        backup['kdf'] != _kdfName ||
        backup['iterations'] != _kdfIterations ||
        backup['cipher'] != _cipherName) {
      throw const FormatException();
    }
    List<int> field(String key) {
      final value = backup[key];
      if (value is! String) throw const FormatException();
      return base64Decode(value);
    }

    final salt = field('salt');
    final nonce = field('nonce');
    final ciphertext = field('ciphertext');
    final mac = field('mac');
    if (salt.length != 16 || nonce.length != 12 || mac.length != 16) {
      throw const FormatException();
    }
    return (salt: salt, nonce: nonce, ciphertext: ciphertext, mac: mac);
  }

  /// Builds a portable preference-only document without server sessions.
  ///
  /// This has a dedicated envelope rather than reusing the WebDAV schema, so
  /// a local import cannot accidentally be interpreted as a session backup.
  /// Portable configuration export remains preference-only and unencrypted;
  /// encrypted WebDAV session backups use a separate format.
  String buildLocalConfigurationExport({required AppPreferences preferences}) {
    return jsonEncode({
      'format': localConfigurationFormat,
      'version': localConfigurationVersion,
      'createdAt': DateTime.now().toUtc().toIso8601String(),
      'scope': 'preferences',
      'protection': {'scheme': 'none'},
      'preferences': {...preferences.toBackupJson()}
        ..remove('danmakuSeasonOffsets')
        ..remove('danmakuMatchMemories')
        ..remove('danmuApiEndpoints'),
    });
  }

  List<Server> serversFromBackup(Map<String, dynamic> backup) {
    if (backup['includesLoginSessions'] != true) return const [];
    final values = backup['servers'];
    return Server.decodeBackupList(values);
  }

  /// Validates a downloaded backup before showing any restore confirmation.
  ///
  /// This deliberately performs no persistence or controller mutation.
  WebDavRestorePreflight preflightRestore(
    Map<String, dynamic> backup, {
    required AppPreferences preferences,
    void Function(Object? value)? validateServerPlaybackHistory,
    bool wasEncrypted = false,
  }) {
    try {
      final normalized = _normalizeBackupDocument(backup);
      final createdAt = _backupCreatedAt(normalized['createdAt']);
      final preferenceValues = _jsonObject(normalized['preferences']);
      final selectedKeys = normalized['selectedPreferenceKeys'];
      if (selectedKeys == null) {
        preferences.validateBackupJson(preferenceValues);
      } else {
        if (selectedKeys is! List ||
            selectedKeys.any((key) => key is! String) ||
            selectedKeys.length != preferenceValues.length ||
            selectedKeys.toSet().length != selectedKeys.length ||
            !selectedKeys.toSet().containsAll(preferenceValues.keys)) {
          throw const FormatException();
        }
        preferences.validateBackupJson({
          ...preferences.toBackupJson(),
          ...preferenceValues,
        });
      }
      final includesLoginSessions = normalized['includesLoginSessions'];
      if (includesLoginSessions is! bool) throw const FormatException();

      final servers = includesLoginSessions
          ? Server.decodeBackupList(normalized['servers'])
          : const <Server>[];
      if (!includesLoginSessions && normalized.containsKey('servers')) {
        throw const FormatException();
      }
      final rawServerPlaybackHistory = normalized['serverPlaybackHistory'];
      Map<String, dynamic>? serverPlaybackHistory;
      if (rawServerPlaybackHistory != null) {
        if (validateServerPlaybackHistory == null) {
          throw const FormatException();
        }
        validateServerPlaybackHistory(rawServerPlaybackHistory);
        serverPlaybackHistory = _jsonObject(rawServerPlaybackHistory);
      }
      final rawProxyRoutes = normalized['networkProxyRoutes'];
      Map<String, dynamic>? proxyRoutes;
      if (rawProxyRoutes != null) {
        if (!wasEncrypted) throw const FormatException();
        proxyRoutes = _jsonObject(rawProxyRoutes);
        preferences.validateProxyRoutesBackupJson(proxyRoutes);
      }
      final rawAiSubtitleService = normalized['aiSubtitleService'];
      Map<String, dynamic>? aiSubtitleService;
      if (rawAiSubtitleService != null) {
        if (!wasEncrypted) throw const FormatException();
        aiSubtitleService = _jsonObject(rawAiSubtitleService);
        preferences.validateAiSubtitleBackupJson(aiSubtitleService);
      }
      final rawTraktAccount = normalized['traktAccount'];
      Map<String, dynamic>? traktAccount;
      if (rawTraktAccount != null) {
        if (!wasEncrypted) throw const FormatException();
        traktAccount = _jsonObject(rawTraktAccount);
        TraktService.validateBackupJson(traktAccount);
      }
      return WebDavRestorePreflight(
        createdAt: createdAt,
        preferences: preferenceValues,
        includesLoginSessions: includesLoginSessions,
        wasEncrypted: wasEncrypted,
        servers: servers,
        serverPlaybackHistory: serverPlaybackHistory,
        proxyRoutes: proxyRoutes,
        aiSubtitleService: aiSubtitleService,
        traktAccount: traktAccount,
      );
    } on FormatException {
      throw const WebDavBackupException('备份文件格式不受支持');
    }
  }

  /// Validates a local preference-only import without applying it.
  ///
  /// Local configuration files must never carry server sessions. All malformed
  /// input is normalized to a fixed error so callers cannot accidentally
  /// surface imported contents.
  ///
  /// The dedicated envelope is deliberately strict: it accepts only a
  /// preference-only, unprotected export. A future password or one-time-device
  /// transfer must use an audited AEAD envelope and authenticate its metadata
  /// before this method is extended to parse its payload.
  WebDavRestorePreflight preflightLocalConfigurationImport(
    String payload, {
    required AppPreferences preferences,
  }) {
    try {
      // Reject common oversized text before allocating a second UTF-8 buffer.
      // The UTF-8 check still covers multi-byte input below the code-unit cap.
      if (payload.length > localConfigurationMaxBytes ||
          utf8.encode(payload).length > localConfigurationMaxBytes) {
        throw const FormatException();
      }
      final document = _jsonObject(jsonDecode(payload));
      if (!_hasOnlyKeys(document, const {
        'format',
        'version',
        'createdAt',
        'scope',
        'protection',
        'preferences',
      })) {
        throw const FormatException();
      }
      final version = document['version'];
      if (document['format'] != localConfigurationFormat ||
          version is! int ||
          version != localConfigurationVersion ||
          document['scope'] != 'preferences') {
        throw const FormatException();
      }
      final protection = _jsonObject(document['protection']);
      if (!_hasOnlyKeys(protection, const {'scheme'}) ||
          protection['scheme'] != 'none') {
        throw const FormatException();
      }
      final createdAt = _backupCreatedAt(document['createdAt']);
      final preferenceValues = _jsonObject(document['preferences']);
      preferences.validateLocalConfigurationJson(
        preferenceValues,
        version: localConfigurationVersion,
      );
      return WebDavRestorePreflight(
        createdAt: createdAt,
        preferences: preferenceValues,
        includesLoginSessions: false,
        servers: const <Server>[],
        serverPlaybackHistory: null,
      );
    } catch (_) {
      throw const WebDavBackupException(_localConfigurationFormatMessage);
    }
  }

  Future<void> upload(WebDavConfiguration configuration, String backup) async {
    await _uploadFile(configuration, configuration.backupUri, backup);
  }

  Future<void> uploadWithHistory(
    WebDavConfiguration configuration,
    String backup, {
    DateTime? createdAt,
  }) async {
    _ensureCompleteConfiguration(configuration);
    final previous = await _downloadUri(
      configuration,
      configuration.backupUri,
      allowNotFound: true,
    );
    if (previous != null) {
      try {
        _encryptedParts(previous);
      } on FormatException {
        throw const WebDavBackupException('现有备份格式不受支持，无法保存历史版本');
      }
      final fileName = historyBackupFileName(createdAt ?? DateTime.now());
      await _uploadFile(
        configuration,
        configuration.remoteDirectoryUri.resolve(fileName),
        jsonEncode(previous),
        failurePrefix: '历史备份上传失败',
      );
    }
    await upload(configuration, backup);
    try {
      await _pruneHistory(configuration, keepCount: maxHistoryBackups);
    } on WebDavBackupException catch (error) {
      throw WebDavBackupException('备份已上传，但${error.message}');
    } on Object {
      throw const WebDavBackupException('备份已上传，但清理旧版本失败，请检查 WebDAV 目录');
    }
  }

  Future<void> uploadLatestOnly(
    WebDavConfiguration configuration,
    String backup,
  ) async {
    await upload(configuration, backup);
    try {
      await _pruneHistory(configuration, keepCount: 0);
    } on WebDavBackupException catch (error) {
      throw WebDavBackupException('备份已上传，但${error.message}');
    } on Object {
      throw const WebDavBackupException('备份已上传，但清理旧版本失败，请检查 WebDAV 目录');
    }
  }

  Future<void> _pruneHistory(
    WebDavConfiguration configuration, {
    required int keepCount,
  }) async {
    final versions = await listBackupVersions(configuration);
    final history = versions.where((version) => !version.isLatest).toList();
    for (final version in history.skip(keepCount)) {
      final fileName = _safeBackupFileName(
        version.uri,
        configuration.remoteDirectoryUri,
      );
      if (fileName == null ||
          fileName != version.fileName ||
          _historyCreatedAt(fileName) == null) {
        throw const WebDavBackupException('历史备份文件无效');
      }
      final response = await _client
          .delete(version.uri, headers: _headers(configuration))
          .timeout(remoteRequestTimeout);
      if ((response.statusCode < 200 || response.statusCode >= 300) &&
          response.statusCode != 404) {
        throw WebDavBackupException(
          '清理旧版本失败：${serverHttpErrorMessage(response.statusCode)}',
        );
      }
    }
  }

  Future<void> _uploadFile(
    WebDavConfiguration configuration,
    Uri uri,
    String backup, {
    String failurePrefix = '上传失败',
    bool createDirectoryIfMissing = true,
  }) async {
    _ensureCompleteConfiguration(configuration);
    if (utf8.encode(backup).length > remoteBackupMaxBytes) {
      throw const WebDavBackupException('备份文件过大');
    }
    final response = await _client
        .put(
          uri,
          headers: {
            ..._headers(configuration),
            'Content-Type': 'application/json',
          },
          body: backup,
        )
        .timeout(remoteRequestTimeout);
    if (createDirectoryIfMissing &&
        (response.statusCode == 404 || response.statusCode == 409)) {
      await createRemoteDirectory(configuration);
      return _uploadFile(
        configuration,
        uri,
        backup,
        failurePrefix: failurePrefix,
        createDirectoryIfMissing: false,
      );
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw WebDavBackupException(
        '$failurePrefix：${serverHttpErrorMessage(response.statusCode)}',
      );
    }
  }

  Future<int> _remoteDirectoryStatus(WebDavConfiguration configuration) async {
    try {
      final response = await _client
          .send(
            http.Request('OPTIONS', configuration.remoteDirectoryUri)
              ..headers.addAll(_headers(configuration)),
          )
          .timeout(remoteRequestTimeout);
      await response.stream.drain<void>().timeout(remoteRequestTimeout);
      return response.statusCode;
    } on HandshakeException {
      throw const WebDavBackupException('TLS 握手失败，请检查证书和系统时间');
    } on SocketException {
      throw const WebDavBackupException('网络连接失败，请检查真机网络和服务器地址');
    } on http.ClientException {
      throw const WebDavBackupException('WebDAV 请求失败，请检查服务器地址和登录凭据');
    } on TimeoutException {
      throw const WebDavBackupException('连接 WebDAV 服务器超时');
    }
  }

  void _checkRemoteDirectoryStatus(int statusCode) {
    if (statusCode < 200 || statusCode >= 400) {
      throw WebDavBackupException(
        'WebDAV 服务器：${serverHttpErrorMessage(statusCode)}',
      );
    }
  }

  static String historyBackupFileName(DateTime createdAt) {
    final value = createdAt.toUtc();
    String two(int number) => number.toString().padLeft(2, '0');
    String three(int number) => number.toString().padLeft(3, '0');
    return '$historyBackupPrefix${value.year}${two(value.month)}'
        '${two(value.day)}T${two(value.hour)}${two(value.minute)}'
        '${two(value.second)}${three(value.millisecond)}Z$historyBackupSuffix';
  }

  Future<List<WebDavBackupVersion>> listBackupVersions(
    WebDavConfiguration configuration,
  ) async {
    _ensureCompleteConfiguration(configuration);
    final response = await _client
        .send(
          http.Request('PROPFIND', configuration.remoteDirectoryUri)
            ..headers.addAll({
              ..._headers(configuration),
              'Depth': '1',
              'Content-Type': 'application/xml; charset=utf-8',
            })
            ..body = '''<?xml version="1.0" encoding="utf-8"?>
<d:propfind xmlns:d="DAV:"><d:prop><d:resourcetype/></d:prop></d:propfind>''',
        )
        .timeout(remoteRequestTimeout);
    if (response.statusCode != 200 && response.statusCode != 207) {
      await response.stream.drain<void>().timeout(remoteRequestTimeout);
      throw WebDavBackupException(
        '历史备份列表读取失败：${serverHttpErrorMessage(response.statusCode)}',
      );
    }
    try {
      final document = XmlDocument.parse(
        utf8.decode(await _readBoundedResponse(response)),
      );
      final directory = configuration.remoteDirectoryUri;
      final versions = <WebDavBackupVersion>[];
      for (final element in document.descendants.whereType<XmlElement>()) {
        if (element.name.local != 'href') continue;
        final resolved = directory.resolve(element.innerText.trim());
        final fileName = _safeBackupFileName(resolved, directory);
        if (fileName == null) continue;
        if (fileName == latestBackupFileName) {
          versions.add(
            WebDavBackupVersion(
              fileName: fileName,
              uri: directory.resolve(fileName),
              createdAt: null,
              isLatest: true,
            ),
          );
          continue;
        }
        final createdAt = _historyCreatedAt(fileName);
        if (createdAt == null) continue;
        versions.add(
          WebDavBackupVersion(
            fileName: fileName,
            uri: directory.resolve(fileName),
            createdAt: createdAt,
            isLatest: false,
          ),
        );
      }
      final seen = <String>{};
      versions.removeWhere((version) => !seen.add(version.fileName));
      versions.sort((a, b) {
        if (a.isLatest) return -1;
        if (b.isLatest) return 1;
        return b.createdAt!.compareTo(a.createdAt!);
      });
      return versions;
    } on XmlParserException {
      throw const WebDavBackupException('历史备份列表格式不受支持');
    } on FormatException {
      throw const WebDavBackupException('历史备份列表格式不受支持');
    }
  }

  Future<Map<String, dynamic>> downloadVersion(
    WebDavConfiguration configuration,
    WebDavBackupVersion version,
  ) async {
    _ensureCompleteConfiguration(configuration);
    final fileName = _safeBackupFileName(
      version.uri,
      configuration.remoteDirectoryUri,
    );
    if (fileName == null || fileName != version.fileName) {
      throw const WebDavBackupException('历史备份文件无效');
    }
    final data = await _downloadUri(configuration, version.uri);
    if (data == null) {
      throw const WebDavBackupException('下载失败：备份文件不存在');
    }
    return data;
  }

  Future<Map<String, dynamic>> download(
    WebDavConfiguration configuration,
  ) async {
    _ensureCompleteConfiguration(configuration);
    final data = await _downloadUri(configuration, configuration.backupUri);
    if (data == null) {
      throw const WebDavBackupException('下载失败：备份文件不存在');
    }
    return data;
  }

  Future<Map<String, dynamic>?> _downloadUri(
    WebDavConfiguration configuration,
    Uri uri, {
    bool allowNotFound = false,
  }) async {
    final response = await _client
        .send(http.Request('GET', uri)..headers.addAll(_headers(configuration)))
        .timeout(remoteRequestTimeout);
    if (allowNotFound && response.statusCode == 404) {
      await response.stream.drain<void>().timeout(remoteRequestTimeout);
      return null;
    }
    if (response.statusCode != 200) {
      throw WebDavBackupException(
        '下载失败：${serverHttpErrorMessage(response.statusCode)}',
      );
    }
    try {
      final contentLength = response.contentLength;
      if (contentLength != null && contentLength > remoteBackupMaxBytes) {
        throw const WebDavBackupException('备份文件过大');
      }
      final body = await _readBoundedResponse(response);
      final data = _jsonObject(jsonDecode(utf8.decode(body)));
      return data;
    } on FormatException {
      throw WebDavBackupException('备份文件格式不受支持');
    }
  }

  Map<String, dynamic> _normalizeBackupDocument(Map<String, dynamic> backup) {
    final version = backup['schemaVersion'];
    if (version is! int || version != schemaVersion) {
      throw const FormatException();
    }
    return {...backup, 'preferences': _jsonObject(backup['preferences'])};
  }

  Map<String, String> _headers(
    WebDavConfiguration configuration,
  ) => withCovePlayerUserAgent({
    'Authorization':
        'Basic ${base64Encode(utf8.encode('${configuration.userName}:${configuration.password}'))}',
  });

  void dispose() => _client.close();

  void _ensureCompleteConfiguration(WebDavConfiguration configuration) {
    if (!configuration.hasSecureUrl) {
      throw const WebDavBackupException('WebDAV 仅支持 HTTPS 地址');
    }
    if (!configuration.isComplete) {
      throw const WebDavBackupException('WebDAV 配置不完整');
    }
  }

  Future<List<int>> _readBoundedResponse(http.StreamedResponse response) async {
    final bytes = <int>[];
    await for (final chunk in response.stream.timeout(remoteRequestTimeout)) {
      if (bytes.length + chunk.length > remoteBackupMaxBytes) {
        throw const WebDavBackupException('备份文件过大');
      }
      bytes.addAll(chunk);
    }
    return bytes;
  }

  static Map<String, dynamic> _jsonObject(Object? value) {
    if (value is! Map) throw const FormatException();
    final result = <String, dynamic>{};
    for (final entry in value.entries) {
      if (entry.key is! String) throw const FormatException();
      result[entry.key as String] = entry.value;
    }
    return result;
  }

  static DateTime _backupCreatedAt(Object? value) {
    if (value is! String || value.trim().isEmpty) {
      throw const FormatException();
    }
    final createdAt = DateTime.tryParse(value);
    if (createdAt == null) throw const FormatException();
    return createdAt;
  }

  static bool _hasOnlyKeys(Map<String, dynamic> value, Set<String> keys) {
    return value.length == keys.length && value.keys.every(keys.contains);
  }

  static String? _safeBackupFileName(Uri uri, Uri directory) {
    final directoryPath = directory.path.endsWith('/')
        ? directory.path
        : '${directory.path}/';
    if (!uri.path.startsWith(directoryPath)) return null;
    final fileName = uri.path.substring(directoryPath.length);
    if (fileName.contains('/')) return null;
    return fileName == latestBackupFileName ||
            _historyCreatedAt(fileName) != null
        ? fileName
        : null;
  }

  static DateTime? _historyCreatedAt(String fileName) {
    final match = RegExp(
      '^${RegExp.escape(historyBackupPrefix)}(\\d{8})T(\\d{9})Z'
      '${RegExp.escape(historyBackupSuffix)}\$',
    ).firstMatch(fileName);
    if (match == null) return null;
    final date = match.group(1)!;
    final time = match.group(2)!;
    return DateTime.tryParse(
      '${date.substring(0, 4)}-${date.substring(4, 6)}-${date.substring(6, 8)}'
      'T${time.substring(0, 2)}:${time.substring(2, 4)}:${time.substring(4, 6)}'
      '.${time.substring(6)}Z',
    );
  }
}

Map<String, dynamic> _freezeJsonObject(Map<String, dynamic> value) {
  final frozen = <String, dynamic>{};
  for (final entry in value.entries) {
    frozen[entry.key] = _freezeJsonValue(entry.value);
  }
  return UnmodifiableMapView<String, dynamic>(frozen);
}

Object? _freezeJsonValue(Object? value) {
  if (value is Map) {
    final object = <String, dynamic>{};
    for (final entry in value.entries) {
      if (entry.key is! String) throw const FormatException();
      object[entry.key as String] = _freezeJsonValue(entry.value);
    }
    return UnmodifiableMapView<String, dynamic>(object);
  }
  if (value is List) {
    return List<Object?>.unmodifiable(value.map(_freezeJsonValue));
  }
  return value;
}

class WebDavBackupException implements Exception {
  const WebDavBackupException(this.message);
  final String message;
}

class WebDavBackupAuthenticationException extends WebDavBackupException {
  const WebDavBackupAuthenticationException(super.message);
}
