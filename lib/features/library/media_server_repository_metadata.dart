part of 'media_server_repository.dart';

extension MediaServerRepositoryMetadata on MediaServerRepository {
  Future<bool?> downloadCapability(Server server) {
    final key = [
      server.id,
      server.url,
      server.userId,
      _sessionCache.revisionFor(server),
    ].join('\u0000');
    final cached = _downloadCapabilityRequests[key];
    if (cached != null &&
        _now().difference(cached.fetchedAt) <
            MediaServerRepository._downloadCapabilityTtl) {
      return cached.value;
    }
    final value = _loadDownloadCapability(server);
    _downloadCapabilityRequests[key] = _DownloadCapabilityCache(
      fetchedAt: _now(),
      value: value,
    );
    return value;
  }

  /// Drops the short-lived policy result after a user explicitly refreshes a
  /// server or a download request receives a permission response.
  void invalidateDownloadCapability(Server server) {
    _sessionCache.invalidateDownloadPolicy(server);
    _downloadCapabilityRequests.removeWhere(
      (key, _) => key.startsWith('${server.id}\u0000'),
    );
  }

  Future<bool?> _loadDownloadCapability(Server server) async {
    try {
      final response = await _getWithEmbyBase(
        server,
        '/Users/${server.userId}',
        null,
      );
      final json = _decode(response);
      final policy = json['Policy'];
      final value = policy is Map ? policy['EnableContentDownloading'] : null;
      return value is bool ? value : null;
    } on Object {
      return null;
    }
  }

  /// Builds Emby's official original-file download endpoint. The URL is only
  /// handed to Android's DownloadManager; no download request is made here.
  /// Authentication remains in request headers so no token is persisted in
  /// the URL.
  Future<MediaDownloadTarget> downloadTarget(
    Server server,
    String itemId, {
    bool? itemCanDownload,
    int? expectedBytes,
  }) async {
    if (itemCanDownload == false) {
      throw const MediaServerException('服务器已禁用此媒体的离线下载', statusCode: 403);
    }
    if (await downloadCapability(server) == false) {
      throw const MediaServerException('服务器已禁用离线下载', statusCode: 403);
    }
    final base = _usesEmbyBasePath(server)
        ? server.url
        : (_sessionCache.apiBaseFor(server) ??
              _resolvedImageBases[server.id] ??
              server.url);
    return MediaDownloadTarget(
      source: Uri.parse('$base/Items/$itemId/Download'),
      headers: _headers(server),
      contentLength: expectedBytes,
    );
  }

  bool _usesEmbyBasePath(Server server) =>
      Uri.tryParse(server.url)?.path.toLowerCase().endsWith('/emby') ?? false;

  Server _withEmbyBasePath(Server server) {
    final uri = Uri.tryParse(server.url);
    if (uri == null || uri.host.isEmpty || _usesEmbyBasePath(server)) {
      return server;
    }
    return server.copyWith(
      url: uri
          .replace(path: '${uri.path.replaceFirst(RegExp(r'/+$'), '')}/emby')
          .toString(),
    );
  }

  Map<String, dynamic> _singleItem(
    Map<String, dynamic> page, {
    String? expectedId,
  }) {
    final items = page['Items'];
    if (items is! List || items.isEmpty) {
      throw const MediaServerException('服务器没有返回媒体详情');
    }
    if (expectedId != null) {
      for (final value in items) {
        if (value is Map && value['Id']?.toString() == expectedId) {
          return Map<String, dynamic>.from(value);
        }
      }
      throw const MediaServerException('服务器返回了错误的媒体详情');
    }
    if (items.first is! Map) {
      throw const MediaServerException('服务器没有返回媒体详情');
    }
    return Map<String, dynamic>.from(items.first as Map);
  }

  /// Similarity providers are optional on both server families. A missing
  /// provider or an older Emby route must leave the primary detail view usable.
  Future<List<MediaItem>> similarItems(Server server, String itemId) async {
    try {
      final response = await _getWithEmbyBase(
        server,
        '/Items/$itemId/Similar',
        {
          'UserId': server.userId,
          'Fields': 'Overview,PrimaryImageAspectRatio,ProductionYear,CommunityRating,RecursiveItemCount,UserData,ImageTags',
          'Limit': '20',
        },
      );
      return _page(server, response).items;
    } on Object {
      return const [];
    }
  }

  /// Loads the server-side hierarchy for an item. Ancestors are optional
  /// enrichment: a missing route or restricted permission must not block the
  /// item's primary detail page.
  Future<List<MediaItem>> ancestors(Server server, String itemId) async {
    final response = await _getWithEmbyBase(
      server,
      '/Items/$itemId/Ancestors',
      {
        'UserId': server.userId,
        'Fields': 'Overview,PrimaryImageAspectRatio,ProductionYear,CommunityRating,RecursiveItemCount,UserData,ImageTags,SeriesName,SeriesId,SeasonId,IndexNumber,ParentIndexNumber,Path',
      },
    );
    final decoded = jsonDecode(response.body);
    final values = decoded is List
        ? decoded
        : (decoded is Map ? decoded['Items'] : null);
    if (values is! List) return const [];
    return values
        .whereType<Map>()
        .map(
          (value) => MediaItem.fromJson(
            Map<String, dynamic>.from(value),
            imageBaseUrl: _resolvedImageBases[server.id] ?? server.url,
          ),
        )
        .where(
          (item) => item.id.trim().isNotEmpty && item.name.trim().isNotEmpty,
        )
        .toList(growable: false);
  }

  /// Returns only server-owned trailers and special features. Remote trailer
  /// URLs are deliberately not accepted here because they bypass the current
  /// server's authorization and playback path.
  Future<List<MediaItem>> localExtras(Server server, String itemId) async {
    final results = await Future.wait([
      _optionalItemCollection(server, itemId, 'LocalTrailers'),
      _optionalItemCollection(server, itemId, 'SpecialFeatures'),
    ]);
    final items = <MediaItem>[];
    final seen = <String>{};
    for (final result in results) {
      for (final item in result) {
        if (seen.add(item.id)) items.add(item);
      }
    }
    return items;
  }

  Future<List<MediaItem>> _optionalItemCollection(
    Server server,
    String itemId,
    String collection,
  ) async {
    try {
      final response = await _getUserItems(server, {
        'Fields': 'Overview,PrimaryImageAspectRatio,ProductionYear,CommunityRating,RecursiveItemCount,UserData,ImageTags,RunTimeTicks,SeriesName,SeriesId,SeasonId,IndexNumber,ParentIndexNumber,Path',
      }, suffix: '/$itemId/$collection');
      final decoded = jsonDecode(response.body);
      if (decoded is! List) return const [];
      return decoded
          .whereType<Map>()
          .map(
            (value) => MediaItem.fromJson(
              Map<String, dynamic>.from(value),
              imageBaseUrl: _resolvedImageBases[server.id] ?? server.url,
            ),
          )
          .where(
            (item) =>
                item.id.trim().isNotEmpty &&
                item.name.trim().isNotEmpty &&
                item.isPlayable,
          )
          .toList(growable: false);
    } on Object {
      return const [];
    }
  }

  /// Loads a person's works through their opaque server-assigned ID. Do not
  /// substitute a name search here: names are neither stable nor unique.
  Future<List<MediaItem>> personItems(Server server, String personId) async {
    final normalizedPersonId = personId.trim();
    if (normalizedPersonId.isEmpty) return const [];
    final query = <String, String>{
      'UserId': server.userId,
      'PersonIds': normalizedPersonId,
      'Recursive': 'true',
      'IncludeItemTypes': 'Movie,Series,Episode',
      'Fields': 'Overview,PrimaryImageAspectRatio,ProductionYear,CommunityRating,RecursiveItemCount,UserData,ImageTags,RunTimeTicks,SeriesName,SeriesId,SeasonId,IndexNumber,ParentIndexNumber,Path',
      'SortBy': 'ProductionYear,SortName',
      'SortOrder': 'Descending',
      'Limit': '100',
    };
    try {
      final response = await _getWithEmbyBase(server, '/Items', query);
      return _page(server, response).items;
    } on MediaServerException catch (error) {
      if (server.kind != ServerKind.emby || !error.isUnsupportedRoute) {
        rethrow;
      }
      final userScopedQuery = Map<String, String>.from(query)..remove('UserId');
      final response = await _getUserItems(server, userScopedQuery);
      return _page(server, response).items;
    }
  }

  /// Searches people indexed by the authenticated media server.
  Future<List<MediaPerson>> searchPeople(Server server, String term) async {
    final normalizedTerm = term.trim();
    if (normalizedTerm.isEmpty) return const [];
    final response = await _getWithEmbyBase(server, '/Persons', {
      'UserId': server.userId,
      'SearchTerm': normalizedTerm,
      'Fields': 'Overview,ProviderIds,ProductionLocations,PremiereDate,EndDate,ImageTags',
      'EnableImages': 'true',
      'EnableImageTypes': 'Primary',
      'ImageTypeLimit': '1',
      'Limit': '50',
    });
    final json = _decode(response);
    return MediaPerson.fromJsonList(
      json['Items'],
      imageBaseUrl: _resolvedImageBases[server.id] ?? server.url,
    );
  }

  /// Loads the full server-side person profile. Media detail responses only
  /// include a compact [BaseItemPerson], so profile fields must be requested
  /// from the dedicated persons endpoint.
  Future<MediaPerson?> personDetails(Server server, String name) async {
    final normalizedName = name.trim();
    if (normalizedName.isEmpty) return null;
    final response = await _getWithEmbyBase(server, '/Persons', {
      'UserId': server.userId,
      'SearchTerm': normalizedName,
      'Fields': 'Overview,ProviderIds,ProductionLocations,PremiereDate,EndDate,ImageTags',
      'EnableImages': 'true',
      'Limit': '100',
    });
    final json = _decode(response);
    final values = json['Items'];
    if (values is! List) return null;
    final foldedName = normalizedName.toLowerCase();
    for (final value in values) {
      if (value is! Map) continue;
      final person = MediaPerson.fromJson(
        Map<String, dynamic>.from(value),
        imageBaseUrl: _resolvedImageBases[server.id] ?? server.url,
      );
      if (person.name.trim().toLowerCase() == foldedName) return person;
    }
    return null;
  }
}
