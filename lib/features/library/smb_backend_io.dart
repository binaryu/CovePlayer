part of 'smb_media_source_io.dart';

class SmbConnectBackend implements SmbBackend, CancellableSmbBackend {
  SmbConnectBackend(this.connection) {
    if (connection.protocol != RemoteMediaProtocol.smb) {
      throw ArgumentError.value(connection.protocol, 'connection');
    }
    if (connection.port != 445) {
      throw ArgumentError.value(connection.port, 'connection.port');
    }
  }

  final RemoteMediaConnection connection;
  final Set<SmbConnect> _activeClients = {};
  var _requestGeneration = 0;

  Future<SmbConnect> _connect() async {
    final generation = _requestGeneration;
    final client = await SmbConnect.connectAuth(
      host: connection.endpoint,
      username: connection.username,
      password: connection.password,
      domain: connection.domain,
      debugPrint: false,
    );
    if (generation != _requestGeneration) {
      await client.close();
      throw const MediaSourceException('The SMB request was canceled.');
    }
    _activeClients.add(client);
    return client;
  }

  Future<void> _close(SmbConnect client) async {
    if (!_activeClients.remove(client)) return;
    await client.close();
  }

  @override
  Future<List<SmbEntry>> list(String path) async {
    final normalized = _normalizeSmbPath(path);
    final client = await _connect();
    try {
      final files = normalized == '/'
          ? await client.listShares()
          : await client.listFiles(
              await client.file(
                normalized.endsWith('/') ? normalized : '$normalized/',
              ),
            );
      return List.unmodifiable(
        files
            .where((file) => file.name != '.' && file.name != '..')
            .map(_entry),
      );
    } finally {
      await _close(client);
    }
  }

  @override
  Future<SmbEntry> stat(String path) async {
    final normalized = _normalizeSmbPath(path);
    if (normalized == '/') {
      return const SmbEntry(path: '/', name: 'SMB', isDirectory: true, size: 0);
    }
    final client = await _connect();
    try {
      final file = await client.file(normalized);
      if (!file.isExists) {
        throw const MediaSourceException('The SMB resource is unavailable.');
      }
      return _entry(file);
    } finally {
      await _close(client);
    }
  }

  @override
  Future<Stream<List<int>>> openRead(
    String path, {
    int? start,
    int? endExclusive,
  }) async {
    final client = await _connect();
    try {
      final file = await client.file(_normalizeSmbPath(path));
      if (!file.isExists || file.isDirectory()) {
        throw const MediaSourceException('The SMB file is unavailable.');
      }
      final stream = await client.openRead(file, start, endExclusive);
      return _closeWithStream(client, stream);
    } on Object {
      await _close(client);
      rethrow;
    }
  }

  Stream<List<int>> _closeWithStream(
    SmbConnect client,
    Stream<List<int>> stream,
  ) async* {
    try {
      await for (final chunk in stream) {
        yield chunk;
      }
    } finally {
      await _close(client);
    }
  }

  @override
  Future<List<int>> readBytes(String path, {required int maximumBytes}) async {
    final bytes = <int>[];
    await for (final chunk in await openRead(
      path,
      start: 0,
      endExclusive: maximumBytes + 1,
    )) {
      if (bytes.length + chunk.length > maximumBytes) {
        throw const MediaSourceException('The SMB file is too large.');
      }
      bytes.addAll(chunk);
    }
    return List.unmodifiable(bytes);
  }

  SmbEntry _entry(SmbFile file) => SmbEntry(
    path: _normalizeSmbPath(file.path),
    name: file.name,
    isDirectory: file.isDirectory(),
    size: file.size,
  );

  @override
  void cancelPendingRequests() {
    _requestGeneration++;
    final clients = List<SmbConnect>.of(_activeClients);
    _activeClients.clear();
    for (final client in clients) {
      unawaited(client.close());
    }
  }
}
