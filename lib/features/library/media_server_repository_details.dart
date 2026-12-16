part of 'media_server_repository.dart';

extension MediaServerRepositoryDetails on MediaServerRepository {
  Future<MediaDetail> detail(
    Server server,
    String itemId, {
    PlaybackVersionPreference versionPreference =
        PlaybackVersionPreference.automatic,
  }) {
    final key = [
      server.id,
      server.url,
      server.userId,
      server.token,
      itemId,
      versionPreference.name,
    ].join('\u0000');
    final existing = _detailRequests[key];
    if (existing != null) return existing;

    late final Future<MediaDetail> request;
    request = _loadDetail(server, itemId, versionPreference: versionPreference)
        .whenComplete(() {
          if (identical(_detailRequests[key], request)) {
            _detailRequests.remove(key);
          }
        });
    _detailRequests[key] = request;
    return request;
  }

  /// Loads the optional collection hierarchy after the base detail is visible.
  ///
  /// A series can contain hundreds of episodes, so hierarchy data must not be
  /// part of the request that unblocks the detail Hero and playback metadata.
  Future<MediaDetail> detailHierarchy(Server server, MediaDetail detail) {
    if (!_hasDetailHierarchy(detail.type)) return Future.value(detail);
    final key = [
      'hierarchy',
      server.id,
      server.url,
      server.userId,
      server.token,
      detail.id,
      detail.type,
    ].join('\u0000');
    final existing = _detailRequests[key];
    if (existing != null) return existing;

    late final Future<MediaDetail> request;
    request = _loadDetailHierarchy(server, detail).whenComplete(() {
      if (identical(_detailRequests[key], request)) {
        _detailRequests.remove(key);
      }
    });
    _detailRequests[key] = request;
    return request;
  }

  Future<MediaDetail> _loadDetail(
    Server server,
    String itemId, {
    required PlaybackVersionPreference versionPreference,
  }) async {
    final loaded = await _detailJson(server, itemId);
    var json = loaded.json;
    final detailServer = loaded.server;
    // The base item is the only required request. Start all enrichments as
    // soon as it arrives so a slow policy, playback negotiation, or hierarchy
    // endpoint cannot create a serial request waterfall.
    final capabilityFuture = downloadCapability(detailServer);
    final type = json['Type'] as String?;
    final playbackInfoFuture = _isPlayableType(type)
        ? _optionalPlaybackInfoJson(detailServer, itemId)
        : Future<Map<String, dynamic>?>.value();
    final canDownload = await capabilityFuture;
    if (canDownload != null) {
      json = {
        ...json,
        'CanDownload': canDownload && json['CanDownload'] != false,
      };
    }
    // The item DTO only exposes static media sources. PlaybackInfo is the
    // authoritative source for playable versions because it includes the
    // server's dynamic sources and the complete stream metadata. Use it for
    // file-backed items before building the detail model so the version
    // selector reflects what playback negotiation can actually select.
    final playbackInfo = await playbackInfoFuture;
    final sources = playbackInfo?['MediaSources'];
    if (sources is List && sources.isNotEmpty) {
      json = {...json, 'MediaSources': sources};
    }
    return MediaDetail.fromJson(
      json,
      const [],
      seasons: const [],
      imageBaseUrl: detailServer.url,
      versionPreference: versionPreference,
    );
  }

  Future<MediaDetail> _loadDetailHierarchy(
    Server server,
    MediaDetail detail,
  ) async {
    final loaded = await _detailChildren(
      server,
      detail.id,
      detail.type,
      seriesId: detail.seriesId,
    );
    return detail.withHierarchy(
      children: loaded.children,
      seasons: loaded.seasons,
    );
  }

  Future<Map<String, dynamic>?> _optionalPlaybackInfoJson(
    Server server,
    String itemId,
  ) async {
    try {
      return await _playbackInfoJson(server, itemId);
    } on MediaServerException {
      // Static media sources remain usable when a compatible server only
      // accepts the POST negotiation used at play time.
      return null;
    }
  }

  Future<_DetailChildren> _detailChildren(
    Server server,
    String itemId,
    String? type, {
    String? seriesId,
  }) async {
    switch (type) {
      case 'Series':
        final series = await _seriesItems(server, itemId);
        return _DetailChildren(
          children: series.episodes,
          seasons: series.seasons,
        );
      case 'Playlist':
        return _DetailChildren(children: await _playlistItems(server, itemId));
      case 'BoxSet':
        return _DetailChildren(children: await _boxSetItems(server, itemId));
      case 'Season':
        return _DetailChildren(
          children: await _seasonEpisodes(
            server,
            seasonId: itemId,
            seriesId: seriesId,
          ),
        );
      case 'MusicAlbum':
        return _DetailChildren(
          children: await _children(server, itemId, audio: true),
        );
      default:
        return const _DetailChildren();
    }
  }

  Future<Map<String, dynamic>> _playbackInfoJson(
    Server server,
    String itemId,
  ) async {
    final response = await _getWithEmbyBase(
      server,
      '/Items/$itemId/PlaybackInfo',
      {'UserId': server.userId},
    );
    return _decode(response);
  }

  bool _isPlayableType(String? type) => switch (type) {
    'Movie' || 'Episode' || 'Audio' || 'Video' || 'MusicVideo' => true,
    _ => false,
  };

  bool _hasDetailHierarchy(String? type) => switch (type) {
    'Series' || 'Season' || 'Playlist' || 'BoxSet' || 'MusicAlbum' => true,
    _ => false,
  };

  Future<List<MediaItem>> episodeQueue(Server server, MediaItem episode) async {
    if (episode.type != 'Episode') return const [];
    final seasonId = _nonEmptyString(episode.seasonId);
    final seriesId = _nonEmptyString(episode.seriesId);
    if (seasonId != null) {
      return _seasonEpisodes(server, seasonId: seasonId, seriesId: seriesId);
    }
    if (seriesId != null) {
      final items = await _seriesItems(server, seriesId);
      return items.episodes;
    }
    return const [];
  }

  /// Resolves the ordered playable episodes for a series or season container.
  ///
  /// Container details intentionally load their visual hierarchy separately;
  /// playback still needs an episode immediately when the user presses the
  /// primary action, so this method uses the direct episode route on demand.
  Future<List<MediaItem>> playableEpisodesFor(
    Server server,
    MediaItem container,
  ) async {
    switch (container.type) {
      case 'Series':
        try {
          return _episodesFromResponse(
            server,
            await _showEpisodes(server, seriesId: container.id),
          );
        } on MediaServerException catch (error) {
          if (!error.isUnsupportedRoute) rethrow;
          return _children(server, container.id);
        }
      case 'Season':
        return _seasonEpisodes(
          server,
          seasonId: container.id,
          seriesId: _nonEmptyString(container.seriesId),
        );
      default:
        return const [];
    }
  }

  Future<_LoadedDetail> _detailJson(Server server, String itemId) async {
    // Emya's compatible API is mounted below /emby. Its common /Items route
    // can follow a redirect into an incompatible response, so always use its
    // stable user-scoped route. Other Emby servers retain the richer common
    // route and fall back only when that route is unavailable.
    if (server.kind == ServerKind.emby && _usesEmbyBasePath(server)) {
      _resolvedImageBases[server.id] = server.url;
      return _LoadedDetail(
        json: await _userScopedDetail(server, itemId),
        server: server,
      );
    }
    final cachedBase = _sessionCache.apiBaseFor(server);
    if (cachedBase != null && cachedBase != server.url) {
      final cachedServer = server.copyWith(url: cachedBase);
      try {
        return _LoadedDetail(
          json: await _userScopedDetail(cachedServer, itemId),
          server: cachedServer,
        );
      } on Object {
        _sessionCache.invalidateApiBase(server);
      }
    }
    try {
      final response = await _get(server, '/Items', {
        'UserId': server.userId,
        'Ids': itemId,
        'Fields': MediaServerRepository._detailFields,
        'EnableUserData': 'true',
        'EnableImages': 'true',
        'Limit': '1',
      });
      final page = _decode(response);
      try {
        final json = _singleItem(page, expectedId: itemId);
        final resolvedBase = _resolvedImageBases[server.id] ?? server.url;
        _sessionCache.rememberApiBase(server, resolvedBase);
        return _LoadedDetail(
          json: json,
          server: resolvedBase == server.url
              ? server
              : server.copyWith(url: resolvedBase),
        );
      } on MediaServerException {
        if (server.kind != ServerKind.emby) rethrow;
        return await _userScopedDetailWithEmbyBaseFallback(
          server,
          itemId,
          preferEmbyBase: true,
        );
      }
    } on MediaServerException catch (error) {
      if (server.kind != ServerKind.emby || error.isTransportFailure) rethrow;
      return _userScopedDetailWithEmbyBaseFallback(server, itemId);
    } on FormatException {
      if (server.kind != ServerKind.emby) rethrow;
      return _userScopedDetailWithEmbyBaseFallback(server, itemId);
    }
  }

  Future<_LoadedDetail> _userScopedDetailWithEmbyBaseFallback(
    Server server,
    String itemId, {
    bool preferEmbyBase = false,
  }) async {
    if (preferEmbyBase &&
        server.kind == ServerKind.emby &&
        !_usesEmbyBasePath(server)) {
      final detailServer = _withEmbyBasePath(server);
      try {
        final json = await _userScopedDetail(detailServer, itemId);
        _resolvedImageBases[server.id] = detailServer.url;
        _sessionCache.rememberApiBase(server, detailServer.url);
        return _LoadedDetail(json: json, server: detailServer);
      } on Object {
        // Fall through to the existing root-first compatibility path.
      }
    }
    try {
      final json = await _userScopedDetail(server, itemId);
      final resolvedBase = _resolvedImageBases[server.id] ?? server.url;
      _sessionCache.rememberApiBase(server, resolvedBase);
      return _LoadedDetail(
        json: json,
        server: resolvedBase == server.url
            ? server
            : server.copyWith(url: resolvedBase),
      );
    } on Object {
      if (_usesEmbyBasePath(server)) {
        rethrow;
      }
      // Older saved Emya sessions may still contain the host root even though
      // the compatible API is mounted below /emby. This also covers 200 HTML
      // responses after automatic redirects, which do not expose an HTTP route
      // failure to callers.
      final detailServer = _withEmbyBasePath(server);
      final json = await _userScopedDetail(detailServer, itemId);
      _resolvedImageBases[server.id] = detailServer.url;
      _sessionCache.rememberApiBase(server, detailServer.url);
      return _LoadedDetail(json: json, server: detailServer);
    }
  }

  Future<Map<String, dynamic>> _userScopedDetail(
    Server server,
    String itemId,
  ) async {
    final response = await _getUserItems(server, {
      'Fields': MediaServerRepository._detailFields,
    }, suffix: '/$itemId');
    final json = _decode(response);
    if (json['Id']?.toString() != itemId) {
      throw const MediaServerException('服务器返回了错误的媒体详情');
    }
    return json;
  }

  /// Reads the authenticated user's server-side download policy once per
  /// server route for a short period. A missing policy is treated as unknown so
  /// older compatible servers can still rely on the item-level `CanDownload`
  /// value. The session revision makes refresh and re-login invalidate stale
  /// policy data across page repositories.
}
