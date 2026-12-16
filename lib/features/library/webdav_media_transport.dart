part of 'webdav_media_source.dart';

class WebDavEntry {
  const WebDavEntry({
    required this.uri,
    required this.name,
    required this.isDirectory,
    this.size,
  });

  final Uri uri;
  final String name;
  final bool isDirectory;
  final int? size;
}

abstract interface class WebDavTransport {
  Map<String, String> get playbackHeaders;

  Future<List<WebDavEntry>> list(Uri directory);
  Future<WebDavEntry> stat(Uri resource);
  Future<Stream<List<int>>> openRead(
    Uri resource, {
    int? start,
    int? endExclusive,
  });
  Future<List<int>> readBytes(Uri resource, {required int maximumBytes});
  void dispose();
}

abstract interface class CancellableWebDavTransport {
  void cancelPendingRequests();
}

class HttpWebDavTransport
    implements WebDavTransport, CancellableWebDavTransport {
  HttpWebDavTransport({
    required this.root,
    required String username,
    required String password,
    http.Client? client,
  }) : _client =
           client ??
           CoveNetworkSecurity.createClient(service: CoveNetworkService.webDav),
       _ownsClient = client == null,
       playbackHeaders = withCovePlayerUserAgent(
         username.isEmpty && password.isEmpty
             ? const {}
             : {
                 'Authorization':
                     'Basic ${base64Encode(utf8.encode('$username:$password'))}',
               },
       );

  static const _maximumDirectoryBytes = 4 * 1024 * 1024;
  static const _bodyIdleTimeout = Duration(seconds: 30);

  final Uri root;
  final http.Client _client;
  final bool _ownsClient;
  final Set<Completer<void>> _pendingAborts = {};
  final Set<_AbortableWebDavResponse> _activeResponses = {};

  @override
  final Map<String, String> playbackHeaders;

  @override
  Future<List<WebDavEntry>> list(Uri directory) =>
      _propfind(directory, depth: 1);

  @override
  Future<WebDavEntry> stat(Uri resource) async {
    final entries = await _propfind(resource, depth: 0);
    if (entries.isEmpty) {
      throw const MediaSourceException('The WebDAV resource is unavailable.');
    }
    return entries.first;
  }

  Future<List<WebDavEntry>> _propfind(Uri uri, {required int depth}) async {
    _assertOwned(uri);
    final response = await _send(
      'PROPFIND',
      uri,
      headers: {
        ...playbackHeaders,
        'Depth': '$depth',
        'Content-Type': 'application/xml; charset=utf-8',
      },
      body: '''<?xml version="1.0" encoding="utf-8"?>
<d:propfind xmlns:d="DAV:"><d:prop><d:displayname/><d:resourcetype/>
<d:getcontentlength/></d:prop></d:propfind>''',
    );
    try {
      if (response.statusCode != 207 &&
          response.statusCode != 200 &&
          response.statusCode != 206) {
        throw MediaSourceException(
          'WebDAV directory request failed (${response.statusCode}).',
        );
      }
      final bytes = await _boundedBytes(
        response.stream.timeout(_bodyIdleTimeout),
        _maximumDirectoryBytes,
      );
      final document = XmlDocument.parse(utf8.decode(bytes));
      final entries = <WebDavEntry>[];
      for (final responseElement
          in document.descendants.whereType<XmlElement>().where(
            (element) => element.name.local == 'response',
          )) {
        final href = _firstText(responseElement, 'href');
        if (href == null) continue;
        final resolved = uri.resolve(href).replace(query: null, fragment: null);
        if (!_owns(resolved)) continue;
        final resourceType = responseElement.descendants
            .whereType<XmlElement>()
            .where((element) => element.name.local == 'resourcetype')
            .firstOrNull;
        final isDirectory =
            resourceType?.descendants.whereType<XmlElement>().any(
              (element) => element.name.local == 'collection',
            ) ==
            true;
        final normalized = isDirectory && !resolved.path.endsWith('/')
            ? resolved.replace(path: '${resolved.path}/')
            : resolved;
        final displayName = _firstText(responseElement, 'displayname');
        final fallbackName = normalized.pathSegments
            .where((segment) => segment.isNotEmpty)
            .lastOrNull;
        entries.add(
          WebDavEntry(
            uri: normalized,
            name: displayName?.trim().isNotEmpty == true
                ? displayName!.trim()
                : fallbackName ?? 'WebDAV',
            isDirectory: isDirectory,
            size: int.tryParse(
              _firstText(responseElement, 'getcontentlength') ?? '',
            ),
          ),
        );
      }
      return List.unmodifiable(entries);
    } finally {
      await response.release();
    }
  }

  @override
  Future<List<int>> readBytes(Uri resource, {required int maximumBytes}) async {
    final bytes = <int>[];
    await for (final chunk in await openRead(
      resource,
      start: 0,
      endExclusive: maximumBytes + 1,
    )) {
      if (bytes.length + chunk.length > maximumBytes) {
        throw const MediaSourceException('The remote response is too large.');
      }
      bytes.addAll(chunk);
    }
    return List.unmodifiable(bytes);
  }

  @override
  Future<Stream<List<int>>> openRead(
    Uri resource, {
    int? start,
    int? endExclusive,
  }) async {
    _assertOwned(resource);
    final rangeStart = start ?? 0;
    final hasRange = start != null || endExclusive != null;
    if (rangeStart < 0 ||
        (endExclusive != null && endExclusive <= rangeStart)) {
      throw const MediaSourceException('The WebDAV range is invalid.');
    }
    final headers = Map<String, String>.of(playbackHeaders);
    if (hasRange) {
      headers['Range'] =
          'bytes=$rangeStart-${endExclusive == null ? '' : endExclusive - 1}';
      headers['Accept-Encoding'] = 'identity';
    }
    final response = await _send('GET', resource, headers: headers);
    try {
      final status = response.statusCode;
      if (status == 416 &&
          hasRange &&
          rangeStart == 0 &&
          response.response.headers['content-range']?.trim().toLowerCase() ==
              'bytes */0') {
        await response.release();
        return const Stream<List<int>>.empty();
      }
      if (status != 200 && status != 206) {
        throw MediaSourceException('WebDAV file request failed ($status).');
      }
      final encoding = response.response.headers['content-encoding'];
      if (hasRange &&
          encoding != null &&
          encoding.trim().toLowerCase() != 'identity') {
        throw const MediaSourceException('The WebDAV range is encoded.');
      }
      var resourceLength = response.response.contentLength;
      int? expectedBytes =
          status == 200 &&
              (encoding == null || encoding.trim().toLowerCase() == 'identity')
          ? response.response.contentLength
          : null;
      if (status == 206) {
        if (!hasRange) {
          throw const MediaSourceException(
            'Unexpected WebDAV partial response.',
          );
        }
        final value = response.response.headers['content-range'];
        final match = value == null
            ? null
            : RegExp(
                r'^bytes\s+(\d+)-(\d+)/(\d+|\*)$',
                caseSensitive: false,
              ).firstMatch(value.trim());
        final first = int.tryParse(match?.group(1) ?? '');
        final last = int.tryParse(match?.group(2) ?? '');
        final total = int.tryParse(match?.group(3) ?? '');
        if (first == null ||
            last == null ||
            (match?.group(3) != '*' && total == null) ||
            first != rangeStart ||
            last < first ||
            (total != null && last >= total) ||
            (endExclusive != null && last >= endExclusive) ||
            (endExclusive != null &&
                last + 1 < endExclusive &&
                (total == null || last + 1 != total))) {
          throw const MediaSourceException(
            'The WebDAV Content-Range is invalid.',
          );
        }
        expectedBytes = last - first + 1;
        if (response.response.contentLength != null &&
            response.response.contentLength != expectedBytes) {
          throw const MediaSourceException(
            'The WebDAV range length is invalid.',
          );
        }
        resourceLength = total;
      } else if (hasRange && rangeStart != 0) {
        throw const MediaSourceException(
          'The WebDAV server ignored the range.',
        );
      }
      return _WebDavReadStream(
        _releaseWhenDone(response, expectedBytes: expectedBytes),
        resourceLength: resourceLength,
        response: response,
      );
    } on Object {
      await response.release();
      rethrow;
    }
  }

  Future<_AbortableWebDavResponse> _send(
    String method,
    Uri uri, {
    Map<String, String> headers = const {},
    String? body,
  }) async {
    final abort = Completer<void>();
    var abortedByTimeout = false;
    final timeout = Timer(const Duration(seconds: 15), () {
      if (abort.isCompleted) return;
      abortedByTimeout = true;
      abort.complete();
    });
    _pendingAborts.add(abort);
    final request = http.AbortableRequest(
      method,
      uri,
      abortTrigger: abort.future,
    )..headers.addAll(headers);
    if (body != null) request.body = body;
    try {
      final response = await _client.send(request);
      timeout.cancel();
      late final _AbortableWebDavResponse wrapped;
      wrapped = _AbortableWebDavResponse(
        response,
        onRelease: () {
          _pendingAborts.remove(abort);
          _activeResponses.remove(wrapped);
        },
      );
      _activeResponses.add(wrapped);
      return wrapped;
    } on http.RequestAbortedException {
      timeout.cancel();
      _pendingAborts.remove(abort);
      if (abortedByTimeout) {
        throw const MediaSourceException('The WebDAV request timed out.');
      }
      throw const MediaSourceException('The WebDAV request was canceled.');
    } catch (_) {
      timeout.cancel();
      _pendingAborts.remove(abort);
      rethrow;
    }
  }

  Stream<List<int>> _releaseWhenDone(
    _AbortableWebDavResponse response, {
    int? expectedBytes,
  }) async* {
    var received = 0;
    try {
      await for (final chunk in response.stream.timeout(_bodyIdleTimeout)) {
        received += chunk.length;
        if (expectedBytes != null && received > expectedBytes) {
          throw const MediaSourceException('The WebDAV range is too long.');
        }
        yield chunk;
      }
      if (expectedBytes != null && received != expectedBytes) {
        throw const MediaSourceException('The WebDAV range ended early.');
      }
    } finally {
      await response.release();
    }
  }

  Future<List<int>> _boundedBytes(Stream<List<int>> stream, int maximum) async {
    final bytes = <int>[];
    await for (final chunk in stream) {
      if (bytes.length + chunk.length > maximum) {
        throw const MediaSourceException('The remote response is too large.');
      }
      bytes.addAll(chunk);
    }
    return List.unmodifiable(bytes);
  }

  String? _firstText(XmlElement parent, String name) => parent.descendants
      .whereType<XmlElement>()
      .where((element) => element.name.local == name)
      .map((element) => element.innerText)
      .where((value) => value.trim().isNotEmpty)
      .firstOrNull;

  bool _owns(Uri uri) =>
      uri.scheme == root.scheme &&
      uri.host.toLowerCase() == root.host.toLowerCase() &&
      uri.port == root.port &&
      (uri.path == root.path || uri.path.startsWith(root.path));

  void _assertOwned(Uri uri) {
    if (!_owns(uri)) {
      throw const MediaSourceException(
        'The WebDAV resource is outside the configured root.',
      );
    }
  }

  @override
  void dispose() {
    cancelPendingRequests();
    if (_ownsClient) _client.close();
  }

  @override
  void cancelPendingRequests() {
    for (final abort in List<Completer<void>>.of(_pendingAborts)) {
      if (!abort.isCompleted) abort.complete();
    }
    for (final response in List<_AbortableWebDavResponse>.of(
      _activeResponses,
    )) {
      unawaited(response.release());
    }
  }
}

class _WebDavReadStream extends StreamView<List<int>>
    implements RangeReadMetadata {
  _WebDavReadStream(
    super.stream, {
    required this.resourceLength,
    required this.response,
  });

  @override
  final int? resourceLength;
  final _AbortableWebDavResponse response;

  @override
  Future<void> cancelRead() => response.release();
}

class _AbortableWebDavResponse {
  _AbortableWebDavResponse(this.response, {required this.onRelease});

  final http.StreamedResponse response;
  final void Function() onRelease;
  late final StreamController<List<int>> _bodyController =
      StreamController<List<int>>(
        onListen: _startBody,
        onPause: () => _bodySubscription?.pause(),
        onResume: () => _bodySubscription?.resume(),
        onCancel: _cancelBody,
      );
  StreamSubscription<List<int>>? _bodySubscription;
  var _bodyStarted = false;
  var _released = false;

  int get statusCode => response.statusCode;
  Stream<List<int>> get stream => _bodyController.stream;

  void _startBody() {
    if (_bodyStarted) return;
    _bodyStarted = true;
    _bodySubscription = response.stream.listen(
      _bodyController.add,
      onError: (Object error, StackTrace stack) {
        _bodyController.addError(error, stack);
      },
      onDone: () => unawaited(_bodyController.close()),
    );
  }

  Future<void> _cancelBody() async {
    await _bodySubscription?.cancel();
  }

  Future<void> release() async {
    if (_released) return;
    _released = true;
    onRelease();
    if (_bodySubscription != null) {
      await _bodySubscription!.cancel();
    } else if (!_bodyStarted) {
      _bodyStarted = true;
      try {
        final subscription = response.stream.listen((_) {}, onError: (_) {});
        await subscription.cancel();
      } on Object {
        // The body may already have been claimed by a completed consumer.
      }
    }
    if (_bodyController.hasListener && !_bodyController.isClosed) {
      await _bodyController.close();
    }
  }
}

extension<T> on Iterable<T> {
  T? get firstOrNull => isEmpty ? null : first;
  T? get lastOrNull => isEmpty ? null : last;
}
