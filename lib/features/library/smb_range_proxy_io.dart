part of 'smb_media_source_io.dart';

class _SmbProxyResponse {
  _SmbProxyResponse(this.response);

  final HttpResponse response;
  final Completer<void> _done = Completer<void>();
  StreamSubscription<List<int>>? _subscription;
  Future<void>? _closeFuture;
  var _closed = false;

  Future<void> get done => _done.future;

  bool get isClosed => _closed;

  void attach(StreamSubscription<List<int>> subscription) {
    if (_closed) {
      unawaited(subscription.cancel());
      return;
    }
    _subscription = subscription;
  }

  void complete() {
    if (!_done.isCompleted) _done.complete();
  }

  void completeError(Object error, StackTrace stack) {
    if (!_done.isCompleted) _done.completeError(error, stack);
  }

  Future<void> close() => _closeFuture ??= _close();

  Future<void> _close() async {
    _closed = true;
    await _subscription?.cancel();
    complete();
    try {
      await response.close();
    } on StateError {
      // A concurrent request cleanup may already have closed the response.
    }
  }
}

abstract interface class SmbBackend {
  Future<List<SmbEntry>> list(String path);
  Future<SmbEntry> stat(String path);
  Future<Stream<List<int>>> openRead(
    String path, {
    int? start,
    int? endExclusive,
  });
  Future<List<int>> readBytes(String path, {required int maximumBytes});
}

abstract interface class CancellableSmbBackend {
  void cancelPendingRequests();
}

class SmbRangeProxy {
  final AdaptiveRangePrefetch _prefetch = AdaptiveRangePrefetch();
  final Map<String, SmbBackend> _backends = {};
  final Map<String, ({SmbBackend backend, String path, String session})>
  _resources = {};
  final Map<String, Map<HttpResponse, _SmbProxyResponse>> _activeResponses = {};
  HttpServer? _server;
  var _disposed = false;

  String register(SmbBackend backend) {
    if (_disposed) {
      throw StateError('The SMB range proxy has been disposed.');
    }
    final token = _newToken(_backends.keys);
    _backends[token] = backend;
    return token;
  }

  void unregister(String token) {
    _backends.remove(token);
    final resourceTokens = _resources.entries
        .where((entry) => entry.value.session == token)
        .map((entry) => entry.key)
        .toList(growable: false);
    for (final resourceToken in resourceTokens) {
      _releaseResource(resourceToken);
    }
  }

  Future<Uri> urlFor(String token, String path) async {
    if (_disposed) {
      throw const MediaSourceException('The SMB playback proxy is closed.');
    }
    final backend = _backends[token];
    if (backend == null) {
      throw const MediaSourceException('The SMB playback session expired.');
    }
    final normalizedPath = _normalizeSmbPath(path);
    final resourceToken = _newToken(_resources.keys);
    _resources[resourceToken] = (
      backend: backend,
      path: normalizedPath,
      session: token,
    );
    try {
      final server = await _ensureServer();
      final resource = _resources[resourceToken];
      if (_disposed ||
          !identical(_backends[token], backend) ||
          resource == null ||
          resource.session != token ||
          !identical(resource.backend, backend)) {
        throw const MediaSourceException('The SMB playback session expired.');
      }
      if (server == _server && !_listening) {
        _listening = true;
        unawaited(_listen(server));
      }
      return Uri(
        scheme: 'http',
        host: InternetAddress.loopbackIPv4.address,
        port: server.port,
        path: '/smb/$resourceToken',
      );
    } catch (_) {
      _resources.remove(resourceToken);
      rethrow;
    }
  }

  Future<HttpServer> _ensureServer() async {
    final current = _server;
    if (current != null) return current;
    final bound = await HttpServer.bind(
      InternetAddress.loopbackIPv4,
      0,
      shared: false,
    );
    if (_disposed) {
      await bound.close(force: true);
      throw const MediaSourceException('The SMB playback proxy is closed.');
    }
    final installed = _server;
    if (installed != null) {
      await bound.close(force: true);
      return installed;
    }
    _server = bound;
    return bound;
  }

  String pathFor(String session, Uri uri) {
    final segments = uri.pathSegments;
    final resource = segments.length == 2 && segments.first == 'smb'
        ? _resources[segments.last]
        : null;
    if (resource == null || resource.session != session) {
      throw const MediaSourceException('The SMB playback resource expired.');
    }
    return resource.path;
  }

  void release(Uri proxyUrl) {
    final segments = proxyUrl.pathSegments;
    if (segments.length != 2 || segments.first != 'smb') return;
    _releaseResource(segments.last);
  }

  void _releaseResource(String token) {
    _resources.remove(token);
    _prefetch.release(token);
    final responses = _activeResponses.remove(token);
    for (final response in responses?.values ?? const <_SmbProxyResponse>{}) {
      unawaited(response.close());
    }
  }

  var _listening = false;

  Future<void> _listen(HttpServer server) async {
    await for (final request in server) {
      unawaited(_handle(request));
    }
  }

  Future<void> _handle(HttpRequest request) async {
    final response = request.response;
    String? resourceToken;
    try {
      if (request.method != 'GET' && request.method != 'HEAD') {
        response.statusCode = HttpStatus.methodNotAllowed;
        return;
      }
      final segments = request.uri.pathSegments;
      resourceToken = segments.length == 2 && segments.first == 'smb'
          ? segments.last
          : null;
      final resource = resourceToken == null ? null : _resources[resourceToken];
      if (resourceToken == null || resource == null || request.uri.hasQuery) {
        response.statusCode = HttpStatus.notFound;
        return;
      }
      final activeResponse = _SmbProxyResponse(response);
      (_activeResponses[resourceToken] ??= {})[response] = activeResponse;
      if (_resources[resourceToken] != resource) {
        response.statusCode = HttpStatus.notFound;
        return;
      }
      await _serveResource(
        request: request,
        response: response,
        resourceToken: resourceToken,
        resource: resource,
        activeResponse: activeResponse,
      );
    } on Object {
      try {
        response.statusCode = HttpStatus.internalServerError;
      } on StateError {
        // The stream may already have committed a partial response.
      }
    } finally {
      final active = resourceToken == null
          ? null
          : _activeResponses[resourceToken];
      final activeResponse = active?.remove(response);
      if (resourceToken != null && active?.isEmpty == true) {
        _activeResponses.remove(resourceToken);
      }
      await activeResponse?.close();
      if (activeResponse == null) {
        try {
          await response.close();
        } on StateError {
          // A concurrent release may already have closed the response.
        }
      }
    }
  }

  Future<void> _serveResource({
    required HttpRequest request,
    required HttpResponse response,
    required String resourceToken,
    required ({SmbBackend backend, String path, String session}) resource,
    required _SmbProxyResponse activeResponse,
  }) async {
    final file = await resource.backend.stat(resource.path);
    if (_resources[resourceToken] != resource) {
      response.statusCode = HttpStatus.notFound;
      return;
    }
    if (file.isDirectory || file.size < 0) {
      response.statusCode = HttpStatus.badRequest;
      return;
    }
    final range = _parseRange(
      request.headers.value(HttpHeaders.rangeHeader),
      file.size,
    );
    if (range == null &&
        request.headers.value(HttpHeaders.rangeHeader) != null) {
      response.statusCode = HttpStatus.requestedRangeNotSatisfiable;
      response.headers.set(
        HttpHeaders.contentRangeHeader,
        'bytes */${file.size}',
      );
      return;
    }
    final start = range?.$1 ?? 0;
    final endExclusive = range?.$2 ?? file.size;
    response.statusCode = range == null
        ? HttpStatus.ok
        : HttpStatus.partialContent;
    response.headers.set(HttpHeaders.acceptRangesHeader, 'bytes');
    response.headers.set(
      HttpHeaders.contentTypeHeader,
      _contentType(file.name),
    );
    response.contentLength = endExclusive - start;
    response.headers.set(HttpHeaders.cacheControlHeader, 'no-store');
    if (range != null) {
      response.headers.set(
        HttpHeaders.contentRangeHeader,
        'bytes $start-${endExclusive - 1}/${file.size}',
      );
    }
    if (request.method != 'GET' || endExclusive <= start) return;

    final stream = await _prefetch.openRead(
      resourceToken: resourceToken,
      start: start,
      endExclusive: endExclusive,
      resourceLength: file.size,
      openRead: (readStart, readEndExclusive) => resource.backend.openRead(
        resource.path,
        start: readStart,
        endExclusive: readEndExclusive,
      ),
    );
    if (_resources[resourceToken] != resource) {
      await stream.listen((_) {}, onError: (_) {}).cancel();
      response.statusCode = HttpStatus.notFound;
      return;
    }
    final subscription = stream.listen(
      (chunk) {
        if (activeResponse.isClosed) return;
        try {
          response.add(chunk);
        } on StateError {
          unawaited(activeResponse.close());
        }
      },
      onError: (Object error, StackTrace stack) {
        activeResponse.completeError(error, stack);
      },
      onDone: activeResponse.complete,
    );
    activeResponse.attach(subscription);
    await activeResponse.done;
  }

  (int, int)? _parseRange(String? value, int length) {
    if (value == null) return null;
    final match = RegExp(r'^bytes=(\d*)-(\d*)$').firstMatch(value.trim());
    if (match == null || length <= 0) return null;
    final startText = match.group(1)!;
    final endText = match.group(2)!;
    if (startText.isEmpty) {
      final suffix = int.tryParse(endText);
      if (suffix == null || suffix <= 0) return null;
      final start = (length - suffix).clamp(0, length);
      return (start, length);
    }
    final start = int.tryParse(startText);
    final endInclusive = endText.isEmpty ? length - 1 : int.tryParse(endText);
    if (start == null ||
        endInclusive == null ||
        start < 0 ||
        start >= length ||
        endInclusive < start) {
      return null;
    }
    return (start, (endInclusive + 1).clamp(start, length));
  }

  String _contentType(String name) => switch (_extension(name)) {
    'mp4' || 'm4v' => 'video/mp4',
    'mkv' || 'mka' => 'video/x-matroska',
    'webm' => 'video/webm',
    'mp3' => 'audio/mpeg',
    'aac' => 'audio/aac',
    'ac3' || 'eac3' => 'audio/ac3',
    'flac' => 'audio/flac',
    'm4a' => 'audio/mp4',
    'ogg' || 'oga' || 'opus' => 'audio/ogg',
    'wav' => 'audio/wav',
    'srt' => 'application/x-subrip',
    'vtt' => 'text/vtt',
    _ => 'application/octet-stream',
  };

  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    _backends.clear();
    _resources.clear();
    _prefetch.dispose();
    final responses = [
      for (final active in _activeResponses.values) ...active.values,
    ];
    _activeResponses.clear();
    for (final response in responses) {
      unawaited(response.close());
    }
    _listening = false;
    final server = _server;
    _server = null;
    await server?.close(force: true);
  }

  String _newToken(Iterable<String> existing) {
    final random = Random.secure();
    String token;
    do {
      token = base64UrlEncode(
        List<int>.generate(18, (_) => random.nextInt(256)),
      ).replaceAll('=', '');
    } while (existing.contains(token));
    return token;
  }
}
