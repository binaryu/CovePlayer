import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'adaptive_range_prefetch.dart';

class WebDavProxyFile {
  const WebDavProxyFile({
    required this.name,
    required this.size,
    this.isDirectory = false,
  });

  final String name;
  final int size;
  final bool isDirectory;
}

class _WebDavProxyResponse {
  _WebDavProxyResponse(this.response);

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
    } on HttpException {
      // A committed response may be shorter than its declared length.
    } on SocketException {
      // The player may have closed its connection during cleanup.
    }
  }
}

typedef WebDavProxyStat = Future<WebDavProxyFile> Function(Uri resource);
typedef WebDavProxyOpenRead =
    Future<Stream<List<int>>> Function(
      Uri resource, {
      int? start,
      int? endExclusive,
    });

class WebDavRangeProxy {
  WebDavRangeProxy({required this.stat, required this.openRead});

  final WebDavProxyStat stat;
  final WebDavProxyOpenRead openRead;
  final AdaptiveRangePrefetch _prefetch = AdaptiveRangePrefetch();
  final Map<String, Uri> _resources = {};
  final Map<String, Map<HttpResponse, _WebDavProxyResponse>> _activeResponses =
      {};
  HttpServer? _server;
  var _listening = false;
  var _disposed = false;

  bool get isSupported => true;

  Future<Uri> urlFor(Uri resource) async {
    if (_disposed) {
      throw StateError('The WebDAV range proxy has been disposed.');
    }
    final token = _newToken();
    _resources[token] = resource;
    try {
      final server = await _ensureServer();
      if (_disposed || !_resources.containsKey(token)) {
        throw StateError('The WebDAV range proxy has been disposed.');
      }
      if (!_listening) {
        _listening = true;
        unawaited(_listen(server));
      }
      return Uri(
        scheme: 'http',
        host: InternetAddress.loopbackIPv4.address,
        port: server.port,
        path: '/webdav/$token',
      );
    } catch (_) {
      _resources.remove(token);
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
      throw StateError('The WebDAV range proxy has been disposed.');
    }
    final installed = _server;
    if (installed != null) {
      await bound.close(force: true);
      return installed;
    }
    _server = bound;
    return bound;
  }

  void release(Uri proxyUrl) {
    final segments = proxyUrl.pathSegments;
    if (segments.length != 2 || segments.first != 'webdav') return;
    final token = segments.last;
    _resources.remove(token);
    _prefetch.release(token);
    final responses = _activeResponses.remove(token);
    for (final response
        in responses?.values ?? const <_WebDavProxyResponse>{}) {
      unawaited(response.close());
    }
  }

  Future<void> _listen(HttpServer server) async {
    await for (final request in server) {
      unawaited(_handle(request));
    }
  }

  Future<void> _handle(HttpRequest request) async {
    final response = request.response;
    String? token;
    try {
      if (request.method != 'GET' && request.method != 'HEAD') {
        response.statusCode = HttpStatus.methodNotAllowed;
        return;
      }
      final segments = request.uri.pathSegments;
      token = segments.length == 2 && segments.first == 'webdav'
          ? segments.last
          : null;
      final resource = token == null ? null : _resources[token];
      if (token == null || resource == null || request.uri.hasQuery) {
        response.statusCode = HttpStatus.notFound;
        return;
      }
      final activeResponse = _WebDavProxyResponse(response);
      (_activeResponses[token] ??= {})[response] = activeResponse;
      if (_resources[token] != resource) {
        response.statusCode = HttpStatus.notFound;
        return;
      }
      final file = await stat(resource);
      if (_resources[token] != resource) {
        response.statusCode = HttpStatus.notFound;
        return;
      }
      if (file.isDirectory || file.size < 0) {
        response.statusCode = HttpStatus.badRequest;
        return;
      }
      final requestedRange = request.method == 'GET'
          ? request.headers.value(HttpHeaders.rangeHeader)
          : null;
      final multipleRanges = requestedRange != null &&
          RegExp(
            r'^bytes\s*=\s*\d*-\d*(?:\s*,\s*\d*-\d*)+$',
            caseSensitive: false,
          ).hasMatch(requestedRange.trim());
      final rangeHeader = multipleRanges ? null : requestedRange;
      final range = _parseRange(rangeHeader, file.size);
      if (range == null && rangeHeader != null) {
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
      if (request.method == 'GET' && endExclusive > start) {
        final stream = await _prefetch.openRead(
          resourceToken: token,
          start: start,
          endExclusive: endExclusive,
          resourceLength: file.size,
          openRead: (readStart, readEndExclusive) => openRead(
            resource,
            start: readStart,
            endExclusive: readEndExclusive,
          ),
        );
        if (_resources[token] != resource) {
          await stream.listen((_) {}, onError: (_) {}).cancel();
          response.statusCode = HttpStatus.notFound;
          return;
        }
        late final StreamSubscription<List<int>> subscription;
        subscription = stream.listen(
          (chunk) {
            if (activeResponse.isClosed) return;
            subscription.pause();
            try {
              response.add(chunk);
              unawaited(
                response.flush().then(
                  (_) {
                    if (!activeResponse.isClosed) subscription.resume();
                  },
                  onError: (Object error, StackTrace stack) {
                    activeResponse.completeError(error, stack);
                  },
                ),
              );
            } on Object catch (error, stack) {
              activeResponse.completeError(error, stack);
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
    } on Object {
      try {
        response.statusCode = HttpStatus.badGateway;
        response.headers.removeAll(HttpHeaders.contentRangeHeader);
        response.contentLength = 0;
      } on StateError {
        // A partial response has already been committed and must be closed.
      }
    } finally {
      final active = token == null ? null : _activeResponses[token];
      final activeResponse = active?.remove(response);
      if (token != null && active?.isEmpty == true) {
        _activeResponses.remove(token);
      }
      await activeResponse?.close();
      if (activeResponse == null) {
        try {
          await response.close();
        } on StateError {
          // A concurrent release may already have closed the response.
        } on SocketException {
          // The player may have closed its connection during cleanup.
        }
      }
    }
  }

  (int, int)? _parseRange(String? value, int length) {
    if (value == null) return null;
    final match = RegExp(
      r'^bytes=(\d*)-(\d*)$',
      caseSensitive: false,
    ).firstMatch(value.trim());
    if (match == null || length <= 0) return null;
    final startText = match.group(1)!;
    final endText = match.group(2)!;
    if (startText.isEmpty) {
      final suffix = int.tryParse(endText);
      if (suffix == null || suffix <= 0) return null;
      return ((length - suffix).clamp(0, length), length);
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
    final endExclusive = endInclusive >= length - 1
        ? length
        : endInclusive + 1;
    return (start, endExclusive);
  }

  String _contentType(String name) => switch (_extension(name)) {
    'mp4' || 'm4v' => 'video/mp4',
    'mkv' || 'mka' => 'video/x-matroska',
    'webm' => 'video/webm',
    'mp3' => 'audio/mpeg',
    'aac' => 'audio/aac',
    'flac' => 'audio/flac',
    'ogg' || 'oga' || 'opus' => 'audio/ogg',
    'wav' => 'audio/wav',
    'srt' => 'application/x-subrip',
    'vtt' => 'text/vtt',
    _ => 'application/octet-stream',
  };

  String _extension(String name) {
    final dot = name.lastIndexOf('.');
    return dot < 0 ? '' : name.substring(dot + 1).toLowerCase();
  }

  String _newToken() {
    final random = Random.secure();
    String token;
    do {
      token = base64UrlEncode(
        List<int>.generate(24, (_) => random.nextInt(256)),
      ).replaceAll('=', '');
    } while (_resources.containsKey(token));
    return token;
  }

  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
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
}
