part of 'media_server_repository.dart';

extension MediaServerRepositoryRequests on MediaServerRepository {
  Future<Map<String, dynamic>> embyDanmaku(
    Server server,
    String itemId, {
    Future<void>? abortTrigger,
  }) async {
    final response = await _getWithEmbyBase(
      server,
      '/api/danmu/${Uri.encodeComponent(itemId)}',
      const {'option': 'GetJsonById'},
      abortTrigger: abortTrigger,
    );
    return _decode(response);
  }

  Future<MediaItemPage> items(
    Server server,
    String parentId, {
    String? searchTerm,
    String includeItemTypes = 'Movie,Series',
    String sortBy = 'SortName',
    bool descending = false,
    String? filters,
    List<String> genres = const [],
    List<String> studios = const [],
    int? year,
    int startIndex = 0,
    int limit = 60,
    bool recursive = true,
    Future<void>? abortTrigger,
  }) async {
    final query = <String, String>{
      'ParentId': parentId,
      'Recursive': '$recursive',
      'IncludeItemTypes': includeItemTypes,
      'Fields':
          'Overview,PrimaryImageAspectRatio,ProductionYear,CommunityRating,'
          'RecursiveItemCount,UserData,Genres,ProviderIds',
      'SortBy': sortBy,
      'SortOrder': descending ? 'Descending' : 'Ascending',
      'StartIndex': '$startIndex',
      'Limit': '$limit',
      'Filters': ?filters,
      'Genres': ?(genres.isEmpty ? null : genres.join('|')),
      'Studios': ?(studios.isEmpty ? null : studios.join('|')),
      'Years': ?year?.toString(),
      if (searchTerm != null && searchTerm.trim().isNotEmpty)
        'SearchTerm': searchTerm.trim(),
    };
    final response = await _getUserItems(
      server,
      query,
      abortTrigger: abortTrigger,
    );
    return _page(server, response);
  }

  /// Uses Jellyfin's current-user OpenAPI route while retaining Emby's
  /// user-scoped route shape.
  Future<http.Response> _getUserItems(
    Server server,
    Map<String, String>? query, {
    String suffix = '',
    Future<void>? abortTrigger,
  }) {
    final path = server.kind == ServerKind.jellyfin
        ? '/Items$suffix'
        : '/Users/${server.userId}/Items$suffix';
    final resolvedQuery = server.kind == ServerKind.jellyfin
        ? <String, String>{'UserId': server.userId, ...?query}
        : query;
    return _getWithEmbyBase(
      server,
      path,
      resolvedQuery,
      abortTrigger: abortTrigger,
    );
  }

  Future<http.Response> _get(
    Server server,
    String path, [
    Map<String, String>? query,
  ]) async {
    final effectiveAbort = _sessionAbortFor(server);
    final sessionKey = _sessionCache.serverKey(server);
    final now = _now();
    final limitedUntil = _serverRateLimits[sessionKey];
    if (limitedUntil != null && limitedUntil.isAfter(now)) {
      throw MediaServerException(
        '请求过于频繁，请稍后重试。',
        statusCode: 429,
        retryAfter: limitedUntil.difference(now),
      );
    }

    Object? firstError;
    StackTrace? firstStackTrace;
    final routes = _candidateRoutesForSession(server, sessionKey, now);
    for (final route in routes) {
      final cooldownKey = '$sessionKey\u0000$route';
      final routedServer = route == server.url
          ? server
          : server.copyWith(url: route);
      try {
        final response = await _getAtBase(
          routedServer,
          route,
          path,
          query,
          abortTrigger: effectiveAbort,
        );
        if (response.statusCode < 200 || response.statusCode >= 300) {
          throw _responseException(response);
        }
        _routeCooldowns.remove(cooldownKey);
        if (route != server.url) {
          _preferredRequestRoutes[sessionKey] = route;
          _resolvedImageBases[server.id] = route;
          _sessionCache.rememberApiBase(server, route);
        }
        return response;
      } on http.RequestAbortedException {
        rethrow;
      } on MediaServerException catch (error, stackTrace) {
        if (error.statusCode == 429) {
          final retryAfter = error.retryAfter;
          if (retryAfter != null && retryAfter > Duration.zero) {
            _serverRateLimits[sessionKey] = now.add(retryAfter);
          }
          rethrow;
        }
        if (!_isRetryableRouteFailure(error)) rethrow;
        firstError ??= error;
        firstStackTrace ??= stackTrace;
        _routeCooldowns[cooldownKey] = now.add(routeFailureCooldown);
      }
    }
    if (firstError != null) {
      Error.throwWithStackTrace(firstError, firstStackTrace!);
    }
    throw const MediaServerException(
      '无法连接服务器，请检查网络后重试。',
      isTransportFailure: true,
    );
  }

  Future<http.Response> _getWithEmbyBase(
    Server server,
    String path,
    Map<String, String>? query, {
    Future<void>? abortTrigger,
  }) async {
    final effectiveAbort = _combinedAbort(
      abortTrigger,
      _sessionAbortFor(server),
    );
    final sessionKey = _sessionCache.serverKey(server);
    final now = _now();
    final limitedUntil = _serverRateLimits[sessionKey];
    if (limitedUntil != null && limitedUntil.isAfter(now)) {
      throw MediaServerException(
        '请求过于频繁，请稍后重试。',
        statusCode: 429,
        retryAfter: limitedUntil.difference(now),
      );
    }

    Object? firstError;
    StackTrace? firstStackTrace;
    final routes = _candidateRoutesForSession(server, sessionKey, now);
    for (final route in routes) {
      final cooldownKey = '$sessionKey\u0000$route';
      final routedServer = route == server.url
          ? server
          : server.copyWith(url: route);
      try {
        final response = await _getWithEmbyBaseOnRoute(
          routedServer,
          path,
          query,
          abortTrigger: effectiveAbort,
          useSessionCache: route == server.url,
        );
        _routeCooldowns.remove(cooldownKey);
        if (route != server.url) {
          _preferredRequestRoutes[sessionKey] = route;
          _sessionCache.rememberApiBase(server, route);
        }
        return response;
      } on http.RequestAbortedException {
        rethrow;
      } on MediaServerException catch (error, stackTrace) {
        if (error.statusCode == 429) {
          final retryAfter = error.retryAfter;
          if (retryAfter != null && retryAfter > Duration.zero) {
            _serverRateLimits[sessionKey] = now.add(retryAfter);
          }
          rethrow;
        }
        if (!_isRetryableRouteFailure(error)) rethrow;
        firstError ??= error;
        firstStackTrace ??= stackTrace;
        _routeCooldowns[cooldownKey] = now.add(routeFailureCooldown);
      }
    }
    if (firstError != null) {
      Error.throwWithStackTrace(firstError, firstStackTrace!);
    }
    throw const MediaServerException(
      '无法连接服务器，请检查网络后重试。',
      isTransportFailure: true,
    );
  }

  Future<http.Response> _getWithEmbyBaseOnRoute(
    Server server,
    String path,
    Map<String, String>? query, {
    required Future<void>? abortTrigger,
    required bool useSessionCache,
  }) async {
    var resolvedBase = useSessionCache
        ? _sessionCache.apiBaseFor(server) ?? server.url
        : server.url;
    var response = await _getAtBase(
      server,
      resolvedBase,
      path,
      query,
      abortTrigger: abortTrigger,
    );
    if (resolvedBase != server.url && _isRouteCompatibilityFailure(response)) {
      if (useSessionCache) _sessionCache.invalidateApiBase(server);
      resolvedBase = server.url;
      response = await _getAtBase(
        server,
        resolvedBase,
        path,
        query,
        abortTrigger: abortTrigger,
      );
    }
    if (_shouldRetryWithEmbyBase(server, response) &&
        resolvedBase == server.url) {
      try {
        resolvedBase = _withEmbyBasePath(server).url;
        response = await _getAtBase(
          server,
          resolvedBase,
          path,
          query,
          abortTrigger: abortTrigger,
        );
      } on http.RequestAbortedException {
        rethrow;
      } on MediaServerException catch (error) {
        if (error.isTransportFailure) rethrow;
        // Preserve the original route failure so callers can apply their
        // existing optional-route fallback when the compatibility probe
        // itself fails.
      } on Object {
        // Preserve the original route failure for non-transport probe errors.
      }
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw _responseException(response);
    }
    _resolvedImageBases[server.id] = resolvedBase;
    if (useSessionCache) _sessionCache.rememberApiBase(server, resolvedBase);
    return response;
  }

  List<String> _candidateRoutesForSession(
    Server server,
    String sessionKey,
    DateTime now,
  ) {
    final routes = _requestRouteUrls(server);
    final activeRoutes = [
      for (final route in routes)
        if (!(_routeCooldowns['$sessionKey\u0000$route']?.isAfter(now) ??
            false))
          route,
    ];
    if (activeRoutes.isNotEmpty) return activeRoutes;
    return [if (routes.isNotEmpty) routes.first];
  }

  List<String> _requestRouteUrls(Server server) {
    if (server.kind == ServerKind.jellyfin) {
      return [jellyfinBaseWithoutLegacyPrefix(server.url) ?? server.url];
    }
    final verified = server.verifiedRouteUrls
        .map(_normalizedRouteUrl)
        .nonNulls
        .toSet();
    final hidden = server.hiddenRouteUrls
        .map(_normalizedRouteUrl)
        .nonNulls
        .toSet();
    final values = <String>[];
    void add(String value, {bool trusted = false}) {
      final normalized = _normalizedRouteUrl(value);
      if (normalized == null || hidden.contains(normalized)) return;
      if (!trusted && !verified.contains(normalized)) return;
      if (!values.contains(normalized)) values.add(normalized);
    }

    final preferred = _preferredRequestRoutes[_sessionCache.serverKey(server)];
    if (preferred != null) add(preferred);
    add(server.url, trusted: true);
    for (final route in server.routeOrder) {
      add(route);
    }
    for (final route in server.verifiedRouteUrls) {
      add(route);
    }
    add(server.originUrl);
    return values.isEmpty ? [server.url] : values;
  }

  bool _isRetryableRouteFailure(MediaServerException error) =>
      error.isTransportFailure ||
      const {500, 502, 503, 504}.contains(error.statusCode);

  String? _normalizedRouteUrl(String value) {
    final uri = Uri.tryParse(value.trim());
    if (uri == null ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty ||
        uri.query.isNotEmpty ||
        uri.fragment.isNotEmpty ||
        (uri.scheme != 'http' && uri.scheme != 'https')) {
      return null;
    }
    return Uri(
      scheme: uri.scheme.toLowerCase(),
      host: uri.host.toLowerCase(),
      port: uri.hasPort ? uri.port : null,
      path: uri.path.replaceFirst(RegExp(r'/+$'), ''),
    ).toString();
  }

  MediaServerException _responseException(http.Response response) {
    final retryAfter = response.statusCode == 429
        ? _retryAfter(response.headers['retry-after'])
        : null;
    return MediaServerException(
      '请求失败：${serverHttpErrorMessage(response.statusCode)}',
      statusCode: response.statusCode,
      retryAfter: retryAfter,
    );
  }

  Duration? _retryAfter(String? value) {
    final normalized = value?.trim();
    if (normalized == null || normalized.isEmpty) return null;
    final seconds = int.tryParse(normalized);
    if (seconds != null) {
      return seconds <= 0 ? Duration.zero : Duration(seconds: seconds);
    }
    final match = RegExp(
      r'^[A-Za-z]{3},\s+(\d{1,2})\s+([A-Za-z]{3})\s+(\d{4})\s+'
      r'(\d{2}):(\d{2}):(\d{2})\s+GMT$',
    ).firstMatch(normalized);
    if (match == null) return null;
    const months = {
      'jan': 1,
      'feb': 2,
      'mar': 3,
      'apr': 4,
      'may': 5,
      'jun': 6,
      'jul': 7,
      'aug': 8,
      'sep': 9,
      'oct': 10,
      'nov': 11,
      'dec': 12,
    };
    final month = months[match.group(2)!.toLowerCase()];
    if (month == null) return null;
    final date = DateTime.utc(
      int.parse(match.group(3)!),
      month,
      int.parse(match.group(1)!),
      int.parse(match.group(4)!),
      int.parse(match.group(5)!),
      int.parse(match.group(6)!),
    );
    final duration = date.difference(_now().toUtc());
    return duration.isNegative ? Duration.zero : duration;
  }

  Future<http.Response> _postWithEmbyBase(
    Server server,
    String path, {
    bool remove = false,
    Map<String, String>? query,
    bool contentType = false,
    String? body,
    Map<String, String>? requestHeaders,
    Duration? timeout,
    Future<void>? abortTrigger,
    bool pinToServerUrl = false,
  }) async {
    final requestAbort = abortTrigger == null
        ? _sessionAbortFor(server)
        : Future.any<void>([_sessionAbortFor(server), abortTrigger]);
    if (pinToServerUrl) {
      return _postWithEmbyBaseOnRoute(
        server,
        path,
        remove: remove,
        query: query,
        contentType: contentType,
        body: body,
        requestHeaders: requestHeaders,
        timeout: timeout,
        abortTrigger: requestAbort,
        useSessionCache: false,
        cacheServer: server,
        onResolvedBase: (_) {},
      );
    }
    final sessionKey = _sessionCache.serverKey(server);
    final now = _now();
    final limitedUntil = _serverRateLimits[sessionKey];
    if (limitedUntil != null && limitedUntil.isAfter(now)) {
      throw MediaServerException(
        '请求过于频繁，请稍后重试。',
        statusCode: 429,
        retryAfter: limitedUntil.difference(now),
      );
    }

    Object? firstError;
    StackTrace? firstStackTrace;
    http.Response? firstGatewayResponse;
    final routes = _candidateRoutesForSession(server, sessionKey, now);
    for (final route in routes) {
      final cooldownKey = '$sessionKey\u0000$route';
      final routedServer = route == server.url
          ? server
          : server.copyWith(url: route);
      try {
        final response = await _postWithEmbyBaseOnRoute(
          routedServer,
          path,
          remove: remove,
          query: query,
          contentType: contentType,
          body: body,
          requestHeaders: requestHeaders,
          timeout: timeout,
          abortTrigger: requestAbort,
          useSessionCache: route == server.url,
          cacheServer: server,
        );
        if (response.statusCode == 429) {
          final retryAfter = _retryAfter(response.headers['retry-after']);
          if (retryAfter != null && retryAfter > Duration.zero) {
            _serverRateLimits[sessionKey] = now.add(retryAfter);
          }
          return response;
        }
        if (const {502, 503, 504}.contains(response.statusCode)) {
          firstGatewayResponse ??= response;
          _routeCooldowns[cooldownKey] = now.add(routeFailureCooldown);
          continue;
        }
        _routeCooldowns.remove(cooldownKey);
        if (route != server.url &&
            response.statusCode >= 200 &&
            response.statusCode < 300) {
          _preferredRequestRoutes[sessionKey] = route;
          _sessionCache.rememberApiBase(server, route);
        }
        return response;
      } on http.RequestAbortedException {
        rethrow;
      } on MediaServerException catch (error, stackTrace) {
        if (error.statusCode == 429) {
          final retryAfter = error.retryAfter;
          if (retryAfter != null && retryAfter > Duration.zero) {
            _serverRateLimits[sessionKey] = now.add(retryAfter);
          }
          rethrow;
        }
        if (!_isRetryableRouteFailure(error)) rethrow;
        firstError ??= error;
        firstStackTrace ??= stackTrace;
        _routeCooldowns[cooldownKey] = now.add(routeFailureCooldown);
      }
    }
    if (firstGatewayResponse != null) return firstGatewayResponse;
    if (firstError != null) {
      Error.throwWithStackTrace(firstError, firstStackTrace!);
    }
    throw const MediaServerException(
      '无法连接服务器，请检查网络后重试。',
      isTransportFailure: true,
    );
  }

  Future<http.Response> _postWithEmbyBaseOnRoute(
    Server server,
    String path, {
    required bool remove,
    required Map<String, String>? query,
    required bool contentType,
    required String? body,
    required Map<String, String>? requestHeaders,
    required Duration? timeout,
    required Future<void> abortTrigger,
    required bool useSessionCache,
    required Server cacheServer,
    void Function(String)? onResolvedBase,
  }) async {
    var resolvedBase = useSessionCache
        ? _sessionCache.apiBaseFor(server) ?? server.url
        : server.url;
    var response = await _postAtBase(
      server,
      resolvedBase,
      path,
      remove: remove,
      query: query,
      contentType: contentType,
      body: body,
      requestHeaders: requestHeaders,
      timeout: timeout,
      abortTrigger: abortTrigger,
    );
    if (resolvedBase != server.url && _isRouteCompatibilityFailure(response)) {
      if (useSessionCache) _sessionCache.invalidateApiBase(cacheServer);
      resolvedBase = server.url;
      response = await _postAtBase(
        server,
        resolvedBase,
        path,
        remove: remove,
        query: query,
        contentType: contentType,
        body: body,
        requestHeaders: requestHeaders,
        timeout: timeout,
        abortTrigger: abortTrigger,
      );
    }
    if (_shouldRetryWithEmbyBase(server, response) &&
        resolvedBase == server.url) {
      try {
        resolvedBase = _withEmbyBasePath(server).url;
        response = await _postAtBase(
          server,
          resolvedBase,
          path,
          remove: remove,
          query: query,
          contentType: contentType,
          body: body,
          requestHeaders: requestHeaders,
          timeout: timeout,
          abortTrigger: abortTrigger,
        );
      } on http.RequestAbortedException {
        rethrow;
      } on MediaServerException catch (error) {
        if (error.isTransportFailure) rethrow;
        // Keep the original response when the compatibility probe fails.
      } on Object {
        // Keep the original response for non-transport probe errors.
      }
    }
    if (response.statusCode >= 200 && response.statusCode < 300) {
      if (onResolvedBase != null) {
        onResolvedBase(resolvedBase);
      } else {
        _resolvedImageBases[cacheServer.id] = resolvedBase;
        if (useSessionCache) {
          _sessionCache.rememberApiBase(cacheServer, resolvedBase);
        }
      }
    }
    return response;
  }

  MediaItemPage _page(Server server, http.Response response) =>
      MediaItemPage.fromJson(
        _decode(response),
        imageBaseUrl: _resolvedImageBases[server.id] ?? server.url,
      );

  Future<http.Response> _getAtBase(
    Server server,
    String baseUrl,
    String path,
    Map<String, String>? query, {
    Future<void>? abortTrigger,
  }) {
    final uri = Uri.parse('$baseUrl$path').replace(queryParameters: query);
    return _diagnosticRequest(
      method: 'GET',
      operation: _diagnosticOperation(path),
      request: () => _sendRequest(
        method: 'GET',
        uri: uri,
        headers: _headers(server),
        abortTrigger: abortTrigger,
      ),
    );
  }

  Future<http.Response> _postAtBase(
    Server server,
    String baseUrl,
    String path, {
    required bool remove,
    Map<String, String>? query,
    bool contentType = false,
    String? body,
    Map<String, String>? requestHeaders,
    Future<void>? abortTrigger,
    Duration? timeout,
  }) {
    final uri = Uri.parse('$baseUrl$path').replace(queryParameters: query);
    return _diagnosticRequest(
      method: remove ? 'DELETE' : 'POST',
      operation: _diagnosticOperation(path),
      request: () => _sendRequest(
        method: remove ? 'DELETE' : 'POST',
        uri: uri,
        headers: requestHeaders ?? _headers(server, contentType: contentType),
        body: remove ? null : body,
        abortTrigger: abortTrigger,
        timeout: timeout,
      ),
    );
  }

  Future<http.Response> _playbackInfoRequest(
    Server server,
    String itemId, {
    Server? sessionServer,
    required Map<String, String> headers,
    required String body,
    Map<String, String>? query,
    Duration? timeout,
    Future<void>? abortTrigger,
    void Function(String)? onResolvedBase,
  }) => onResolvedBase != null
      ? _postWithEmbyBaseOnRoute(
          server,
          '/Items/$itemId/PlaybackInfo',
          remove: false,
          query: {'UserId': server.userId, ...?query},
          contentType: true,
          body: body,
          requestHeaders: {...headers, 'Content-Type': 'application/json'},
          timeout: timeout,
          abortTrigger: _combinedAbort(
            abortTrigger,
            _sessionAbortFor(sessionServer ?? server),
          ),
          useSessionCache: false,
          cacheServer: server,
          onResolvedBase: onResolvedBase,
        )
      : _postWithEmbyBase(
    server,
    '/Items/$itemId/PlaybackInfo',
    query: {'UserId': server.userId, ...?query},
    body: body,
    requestHeaders: {...headers, 'Content-Type': 'application/json'},
    timeout: timeout,
    abortTrigger: abortTrigger,
  );

  Future<http.Response> _diagnosticRequest({
    required String method,
    required String operation,
    required Future<http.Response> Function() request,
  }) async {
    final stopwatch = Stopwatch()..start();
    try {
      final response = await request();
      stopwatch.stop();
      RuntimeDiagnosticLog.instance.recordNetwork(
        method: method,
        operation: operation,
        statusCode: response.statusCode,
        duration: stopwatch.elapsed,
      );
      return response;
    } on Object catch (error) {
      stopwatch.stop();
      RuntimeDiagnosticLog.instance.recordNetwork(
        method: method,
        operation: operation,
        duration: stopwatch.elapsed,
        error: error,
      );
      rethrow;
    }
  }

  String _diagnosticOperation(String path) {
    final normalized = path.split('?').first;
    if (normalized.contains('/PlaybackInfo')) return 'PlaybackInfo';
    if (normalized.contains('/Items/Counts')) return 'ItemsCounts';
    if (normalized.endsWith('/Views')) return 'LibraryViews';
    if (normalized.contains('/Items/Filters')) return 'ItemFilters';
    if (normalized.contains('/Users/')) return 'UserItems';
    if (normalized.contains('/Shows/')) return 'Shows';
    if (normalized.contains('/Sessions')) return 'Sessions';
    if (normalized.contains('/Videos/')) return 'Video';
    return 'ServerApi';
  }

  bool _shouldRetryWithEmbyBase(Server server, http.Response response) =>
      server.kind == ServerKind.emby &&
      !_usesEmbyBasePath(server) &&
      _isRouteCompatibilityFailure(response);

  bool _isRouteCompatibilityFailure(http.Response response) =>
      (response.statusCode >= 200 &&
          response.statusCode < 300 &&
          _looksLikeHtmlResponse(response)) ||
      response.statusCode == 301 ||
      response.statusCode == 302 ||
      response.statusCode == 307 ||
      response.statusCode == 308 ||
      response.statusCode == 404 ||
      response.statusCode == 405 ||
      response.statusCode == 501;

  bool _looksLikeHtmlResponse(http.Response response) {
    final contentType = response.headers['content-type']?.toLowerCase() ?? '';
    if (contentType.contains('text/html')) return true;
    return response.body.trimLeft().startsWith('<');
  }

  Future<http.Response> _sendRequest({
    required String method,
    required Uri uri,
    required Map<String, String> headers,
    String? body,
    Future<void>? abortTrigger,
    Duration? timeout,
  }) async {
    final combinedAbort = abortTrigger == null
        ? _disposeAbort.future
        : Future.any([_disposeAbort.future, abortTrigger]);
    try {
      return await sendAbortableHttpRequest(
        client: _client,
        method: method,
        uri: uri,
        timeout: timeout ?? requestTimeout,
        headers: headers,
        body: body,
        abortTrigger: combinedAbort,
      );
    } on AbortableHttpTimeoutException {
      throw const MediaServerException(
        '服务器响应超时，请检查网络后重试。',
        isTransportFailure: true,
      );
    } on http.RequestAbortedException {
      rethrow;
    } on http.ClientException {
      throw const MediaServerException(
        '无法连接服务器，请检查网络后重试。',
        isTransportFailure: true,
      );
    }
  }

  Future<void> _sessionAbortFor(Server server) {
    final fingerprint = [
      server.id,
      server.url,
      server.originUrl,
      server.userId,
      server.token,
      server.deviceId,
    ].join('\u0000');
    final current = _sessionAborts[server.id];
    if (current?.fingerprint == fingerprint) return current!.trigger.future;
    if (current != null && !current.trigger.isCompleted) {
      current.trigger.complete();
    }
    final next = _RepositorySessionAbort(fingerprint);
    _sessionAborts[server.id] = next;
    return next.trigger.future;
  }

  Future<void> _combinedAbort(Future<void>? first, Future<void> second) =>
      first == null ? second : Future.any([first, second]);

  Map<String, String> _headers(
    Server server, {
    bool contentType = false,
    PlaybackRuntime? runtime,
  }) => {
    ...mediaServerAuthorizationHeaders(
      server,
      deviceName: runtime?.deviceName ?? 'Android',
    ),
    if (contentType) 'Content-Type': 'application/json',
  };

  Map<String, dynamic> _decode(http.Response response) {
    try {
      final decoded = jsonDecode(response.body);
      if (decoded is Map<String, dynamic>) return decoded;
    } on FormatException {
      throw const MediaServerException('服务器返回了无效的数据');
    }
    throw const MediaServerException('服务器返回了无效的数据');
  }
}
