part of 'webdav_sync_service.dart';

extension _WebDavTransport on WebDavSyncService {
  Future<void> _ensureSyncDirectories(WebDavConfiguration configuration) async {
    var current = configuration.remoteDirectoryBaseUri;
    for (final segment in configuration.remoteDirectoryPathSegments) {
      current = current.replace(path: '${current.path}$segment/');
      await _createCollection(configuration, current);
    }
    final syncRoot = current.resolve('${WebDavSyncService.syncDirectoryName}/');
    await _createCollection(configuration, syncRoot);
    await _createCollection(configuration, syncRoot.resolve('snapshots/'));
    await _createCollection(configuration, syncRoot.resolve('patches/'));
  }

  Future<void> _createCollection(
    WebDavConfiguration configuration,
    Uri uri,
  ) async {
    final response = await _send(
      http.Request('MKCOL', uri)..headers.addAll(_headers(configuration)),
    );
    if (response.statusCode != 201 && response.statusCode != 405) {
      await _drain(response);
      throw WebDavBackupException(
        '同步目录创建失败：${serverHttpErrorMessage(response.statusCode)}',
      );
    }
    await _drain(response);
  }

  Future<void> _writeImmutable(
    WebDavConfiguration configuration,
    Uri uri,
    Map<String, dynamic> document,
  ) async {
    final response = await _send(
      http.Request('PUT', uri)
        ..headers.addAll({
          ..._headers(configuration),
          'Content-Type': 'application/json',
          'If-None-Match': '*',
        })
        ..body = _canonicalJson(document),
    );
    if (response.statusCode == 412) {
      await _drain(response);
      final existing = await _readJsonUri(
        configuration,
        uri,
        errorLabel: '同步对象校验失败',
      );
      if (_canonicalJson(existing) != _canonicalJson(document)) {
        throw const WebDavBackupException('同步对象内容冲突');
      }
      return;
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      await _drain(response);
      throw WebDavBackupException(
        '同步对象上传失败：${serverHttpErrorMessage(response.statusCode)}',
      );
    }
    await _drain(response);
    final probe = await _send(
      http.Request('PUT', uri)
        ..headers.addAll({
          ..._headers(configuration),
          'Content-Type': 'application/json',
          'If-None-Match': '*',
        })
        ..body = _canonicalJson(document),
    );
    if (probe.statusCode != 412) {
      await _drain(probe);
      throw const WebDavBackupException('服务器未正确执行条件写入，已禁用增量同步；普通备份仍可使用');
    }
    await _drain(probe);
    final stored = await _readJsonUri(
      configuration,
      uri,
      errorLabel: '同步对象校验失败',
    );
    if (_canonicalJson(stored) != _canonicalJson(document)) {
      throw const WebDavBackupException('同步对象内容冲突');
    }
  }

  Future<void> _writeHead(
    WebDavConfiguration configuration,
    Map<String, dynamic> document, {
    String? ifMatch,
    bool ifNoneMatch = false,
  }) async {
    if ((ifMatch == null) == !ifNoneMatch) {
      throw StateError('A head write requires exactly one precondition.');
    }
    final response = await _send(
      http.Request('PUT', _headUri(configuration))
        ..headers.addAll({
          ..._headers(configuration),
          'Content-Type': 'application/json',
          'If-Match': ?ifMatch,
          if (ifNoneMatch) 'If-None-Match': '*',
        })
        ..body = _canonicalJson(document),
    );
    if (response.statusCode == 412) {
      await _drain(response);
      throw const _WebDavHeadChanged();
    }
    if (response.statusCode == 400 ||
        response.statusCode == 405 ||
        response.statusCode == 428) {
      await _drain(response);
      throw const WebDavBackupException('服务器不支持条件写入，已禁用增量同步；普通备份仍可使用');
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      await _drain(response);
      throw WebDavBackupException(
        '同步索引更新失败：${serverHttpErrorMessage(response.statusCode)}',
      );
    }
    await _drain(response);
    final probe = await _send(
      http.Request('PUT', _headUri(configuration))
        ..headers.addAll({
          ..._headers(configuration),
          'Content-Type': 'application/json',
          'If-Match': ?ifMatch,
          if (ifNoneMatch) 'If-None-Match': '*',
        })
        ..body = _canonicalJson(document),
    );
    if (probe.statusCode != 412) {
      await _drain(probe);
      throw const WebDavBackupException('服务器未正确执行条件写入，已禁用增量同步；普通备份仍可使用');
    }
    await _drain(probe);
  }

  Future<Map<String, dynamic>> _readJsonUri(
    WebDavConfiguration configuration,
    Uri uri, {
    required String errorLabel,
  }) async {
    final response = await _send(
      http.Request('GET', uri)..headers.addAll(_headers(configuration)),
    );
    if (response.statusCode != 200) {
      await _drain(response);
      throw WebDavBackupException(
        '$errorLabel：${serverHttpErrorMessage(response.statusCode)}',
      );
    }
    return _readJsonResponse(response);
  }

  Future<Map<String, dynamic>> _readJsonResponse(
    http.StreamedResponse response,
  ) async {
    try {
      final contentLength = response.contentLength;
      if (contentLength != null &&
          contentLength > WebDavSyncService.maxDocumentBytes) {
        await _cancel(response);
        throw const WebDavBackupException('同步文件过大');
      }
      final bytes = <int>[];
      await for (final chunk in response.stream.timeout(requestTimeout)) {
        if (bytes.length + chunk.length > WebDavSyncService.maxDocumentBytes) {
          throw const WebDavBackupException('同步文件过大');
        }
        bytes.addAll(chunk);
      }
      return _jsonObject(jsonDecode(utf8.decode(bytes)));
    } on TimeoutException {
      throw const WebDavBackupException('同步文件读取超时');
    } on FormatException {
      throw const WebDavBackupException('同步文件格式不受支持');
    }
  }

  Future<http.StreamedResponse> _send(http.BaseRequest request) {
    return _client.send(request).timeout(requestTimeout);
  }

  Future<void> _drain(http.StreamedResponse response) async {
    final subscription = response.stream.listen(null, cancelOnError: true);
    try {
      await subscription.asFuture<void>().timeout(requestTimeout);
    } on TimeoutException {
      await subscription.cancel();
      throw const WebDavBackupException('WebDAV 响应读取超时');
    }
  }

  Future<void> _cancel(http.StreamedResponse response) async {
    final subscription = response.stream.listen(null);
    await subscription.cancel();
  }

  Map<String, String> _headers(
    WebDavConfiguration configuration,
  ) => withCovePlayerUserAgent({
    'Authorization':
        'Basic ${base64Encode(utf8.encode('${configuration.userName}:${configuration.password}'))}',
  });
}
