import 'dart:async';
import 'dart:convert';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:http/http.dart' as http;

import '../../app/device_capabilities.dart';
import '../../core/diagnostics/runtime_diagnostic_log.dart';
import '../../core/network/abortable_http_request.dart';
import '../../core/network/cove_http_client.dart';
import '../../core/network/server_http_error_message.dart';
import '../../core/storage/app_preferences.dart';
import '../player/device_profile.dart';
import '../servers/server.dart';
import '../servers/server_session_cache.dart';
import '../player/playback_target.dart';
import '../player/player_setting_models.dart';
import 'media_item.dart';
import 'media_image_request.dart';
import 'playback_media_source.dart';
import 'remote_subtitle.dart';

part 'media_server_repository_requests.dart';
part 'media_server_repository_details.dart';
part 'media_server_repository_metadata.dart';
part 'media_server_repository_playback.dart';
part 'media_server_repository_hierarchy.dart';
part 'media_server_repository_subtitles.dart';

class MediaServerRepository {
  MediaServerRepository({
    http.Client? client,
    Future<bool> Function()? isWifiConnection,
    ServerSessionCache? sessionCache,
    DateTime Function()? now,
    this.routeFailureCooldown = const Duration(seconds: 30),
    this.requestTimeout = const Duration(seconds: 15),
  }) : _ownsClient = client == null,
       _client = client ?? CoveNetworkSecurity.createClient(),
       _sessionCache =
           sessionCache ??
           (client == null ? ServerSessionCache.shared : ServerSessionCache()),
       _isWifiConnection = isWifiConnection ?? _defaultIsWifiConnection,
       _now = now ?? DateTime.now;

  final bool _ownsClient;
  final http.Client _client;
  final ServerSessionCache _sessionCache;
  final Future<bool> Function() _isWifiConnection;
  final DateTime Function() _now;
  final Duration routeFailureCooldown;
  final Duration requestTimeout;
  final Completer<void> _disposeAbort = Completer<void>();
  final Map<String, String> _resolvedImageBases = {};
  final Map<String, Future<MediaDetail>> _detailRequests = {};
  final _nextChapters = <(String, String, String), Future<({List<MediaChapter> chapters, Object? trickplayJson})>>{};
  final Map<String, _DownloadCapabilityCache> _downloadCapabilityRequests = {};
  final Map<String, DateTime> _routeCooldowns = {};
  final Map<String, DateTime> _serverRateLimits = {};
  final Map<String, String?> _streamRangePrefixes = {};
  final Map<String, String> _preferredRequestRoutes = {};
  final Map<String, _RepositorySessionAbort> _sessionAborts = {};

  static const _detailFields =
      'Overview,OriginalTitle,Genres,Taglines,People,Studios,ProductionLocations,'
      'PrimaryImageAspectRatio,ProductionYear,CommunityRating,RecursiveItemCount,'
      'CriticRating,OfficialRating,UserData,ImageTags,BackdropImageTags,'
      'ParentBackdropItemId,ParentBackdropImageTags,SeriesPrimaryImageTag,'
      'MediaSources,RunTimeTicks,SeriesId,SeasonId,SeriesName,IndexNumber,'
      'ParentIndexNumber,Path,ProviderIds,ExternalUrls,DateCreated';
  static const _resumeFields =
      'Overview,PrimaryImageAspectRatio,ProductionYear,CommunityRating,'
      'RecursiveItemCount,UserData,ImageTags,BackdropImageTags,'
      'SeriesPrimaryImageTag,RunTimeTicks,SeriesName,SeriesId,SeasonId,'
      'IndexNumber,ParentIndexNumber,Path,ProviderIds';
  static const _downloadCapabilityTtl = Duration(minutes: 5);

  static Future<bool> _defaultIsWifiConnection() async =>
      (await Connectivity().checkConnectivity()).contains(
        ConnectivityResult.wifi,
      );

  Future<ServerLibrarySummary> librarySummary(
    Server server, {
    Future<void>? abortTrigger,
  }) async {
    try {
      final resolvedCounts = await _itemCounts(
        server,
        abortTrigger: abortTrigger,
      );
      final counts = resolvedCounts?.counts;
      if (counts != null && !counts.isEmpty) {
        return ServerLibrarySummary(
          isReachable: true,
          movies: counts.movies,
          series: counts.series,
          episodes: counts.episodes,
        );
      }
      return await _legacyLibrarySummary(
        resolvedCounts?.server ?? server,
        reachableOnFailure: counts != null,
        abortTrigger: abortTrigger,
      );
    } on MediaServerException catch (error) {
      if (error.isTransportFailure) {
        return const ServerLibrarySummary(isReachable: false);
      }
      return _legacyLibrarySummary(server, abortTrigger: abortTrigger);
    } on Object {
      return const ServerLibrarySummary(isReachable: false);
    }
  }

  /// Returns grouped library totals for the statistics detail panel.
  ///
  /// The regular summary uses `/Items/Counts` so server cards stay cheap. The
  /// user-items query applies the server's presentation grouping and is used
  /// only for the panel's "without multiple versions" column.
  Future<ServerLibrarySummary> librarySummaryWithoutVersions(
    Server server, {
    Future<void>? abortTrigger,
  }) => _legacyLibrarySummary(server, abortTrigger: abortTrigger);

  Future<_ResolvedLibraryCounts?> _itemCounts(
    Server server, {
    Future<void>? abortTrigger,
  }) async {
    _LibraryCounts? counts;
    try {
      counts = _libraryCounts(
        await _getWithEmbyBase(
          server,
          '/Items/Counts',
          null,
          abortTrigger: abortTrigger,
        ),
      );
    } on MediaServerException catch (error) {
      if (error.isTransportFailure) rethrow;
    }
    if (server.kind != ServerKind.emby ||
        _usesEmbyBasePath(server) ||
        (counts != null && !counts.isEmpty)) {
      return counts == null ? null : _ResolvedLibraryCounts(counts, server);
    }

    // Some Emya root routes return a syntactically valid but empty response.
    // Probe its documented API mount before treating that result as real data.
    final emya = _withEmbyBasePath(server);
    try {
      final response = await _getAtBase(
        server,
        emya.url,
        '/Items/Counts',
        null,
        abortTrigger: abortTrigger,
      );
      if (response.statusCode < 200 || response.statusCode >= 300) {
        return counts == null ? null : _ResolvedLibraryCounts(counts, server);
      }
      final resolved = _libraryCounts(response);
      if (resolved != null) {
        _resolvedImageBases[server.id] = emya.url;
        return _ResolvedLibraryCounts(resolved, emya);
      }
      return counts == null ? null : _ResolvedLibraryCounts(counts, server);
    } on Object {
      return counts == null ? null : _ResolvedLibraryCounts(counts, server);
    }
  }

  _LibraryCounts? _libraryCounts(http.Response response) {
    final json = _decode(response);
    final movies = json['MovieCount'];
    final series = json['SeriesCount'];
    final episodes = json['EpisodeCount'];
    if (movies is! num || series is! num || episodes is! num) return null;
    if (movies < 0 || series < 0 || episodes < 0) return null;
    return _LibraryCounts(
      movies: movies.toInt(),
      series: series.toInt(),
      episodes: episodes.toInt(),
    );
  }

  Future<ServerLibrarySummary> _legacyLibrarySummary(
    Server server, {
    bool reachableOnFailure = false,
    Future<void>? abortTrigger,
  }) async {
    try {
      final results = await Future.wait([
        _getUserItems(server, {
          'Recursive': 'true',
          'IncludeItemTypes': 'Movie',
          'Limit': '0',
        }, abortTrigger: abortTrigger),
        _getUserItems(server, {
          'Recursive': 'true',
          'IncludeItemTypes': 'Series',
          'Limit': '0',
        }, abortTrigger: abortTrigger),
        _getUserItems(server, {
          'Recursive': 'true',
          'IncludeItemTypes': 'Episode',
          'Limit': '0',
        }, abortTrigger: abortTrigger),
      ]);
      return ServerLibrarySummary(
        isReachable: true,
        movies: _page(server, results[0]).total,
        series: _page(server, results[1]).total,
        episodes: _page(server, results[2]).total,
      );
    } on Object {
      return ServerLibrarySummary(isReachable: reachableOnFailure);
    }
  }

  Future<List<MediaItem>> libraries(
    Server server, {
    Future<void>? abortTrigger,
  }) async {
    final response = await _getWithEmbyBase(
      server,
      server.kind == ServerKind.jellyfin
          ? '/UserViews'
          : '/Users/${server.userId}/Views',
      server.kind == ServerKind.jellyfin ? {'UserId': server.userId} : null,
      abortTrigger: abortTrigger,
    );
    return _page(server, response).items;
  }

  Future<MediaLibraryFacets> libraryFacets(
    Server server,
    String parentId, {
    String includeItemTypes = 'Movie,Series',
    Future<void>? abortTrigger,
  }) async {
    final response = await _getWithEmbyBase(server, '/Items/Filters', {
      'UserId': server.userId,
      'ParentId': parentId,
      'Recursive': 'true',
      'IncludeItemTypes': includeItemTypes,
    }, abortTrigger: abortTrigger);
    final json = _decode(response);
    return MediaLibraryFacets(
      genres: _stringList(json['Genres']),
      studios: _stringList(json['Studios']),
      years: _integerList(json['Years']),
    );
  }

  Future<MediaItemPage> musicAlbums(
    Server server,
    String parentId, {
    int startIndex = 0,
    int limit = 60,
    Future<void>? abortTrigger,
  }) => items(
    server,
    parentId,
    includeItemTypes: 'MusicAlbum',
    sortBy: 'SortName',
    startIndex: startIndex,
    limit: limit,
    abortTrigger: abortTrigger,
  );

  Future<List<MediaItem>> resumeItems(
    Server server, {
    Future<void>? abortTrigger,
  }) async {
    final items = server.kind == ServerKind.jellyfin
        ? await _jellyfinResumeItems(server, abortTrigger: abortTrigger)
        : await _embyResumeItems(server, abortTrigger: abortTrigger);
    // Resume endpoints already filter for resumable items. The client only
    // removes unplayable or completed anomalies. Some Emby servers omit the
    // playback position for episodes that they still include in this feed.
    return items
        .where((item) => item.isPlayable && !item.isPlayed)
        .toList(growable: false);
  }

  Future<List<MediaItem>> _embyResumeItems(
    Server server, {
    Future<void>? abortTrigger,
  }) async {
    final response = await _getWithEmbyBase(
      server,
      '/Users/${server.userId}/Items/Resume',
      {
        'ExcludeActiveSessions': 'true',
        'IncludeItemTypes': 'Movie,Series,Episode',
        'Fields': _resumeFields,
        'EnableImages': 'true',
        'EnableImageTypes': 'Primary,Backdrop',
        'ImageTypeLimit': '1',
        'Limit': '20',
      },
      abortTrigger: abortTrigger,
    );
    return _page(server, response).items;
  }

  Future<List<MediaItem>> watchHistory(
    Server server, {
    int? maxItems,
    Future<void>? abortTrigger,
  }) async {
    if (maxItems != null && maxItems <= 0) return const [];
    const pageSize = 100;
    final items = <MediaItem>[];
    final seenItemIds = <String>{};
    var startIndex = 0;
    var total = 0;
    while (true) {
      final remaining = maxItems == null ? pageSize : maxItems - items.length;
      final limit = remaining < pageSize ? remaining : pageSize;
      final page = await _homeItemsPage(
        server,
        {
          'Filters': 'IsPlayed',
          'SortBy': 'DatePlayed',
          'SortOrder': 'Descending',
        },
        includeItemTypes: 'Movie,Episode',
        startIndex: startIndex,
        limit: limit,
        abortTrigger: abortTrigger,
      );
      var foundNewItem = false;
      for (final item in page.items) {
        if (!seenItemIds.add(item.id)) continue;
        foundNewItem = true;
        if (item.lastPlayedAt != null) items.add(item);
      }
      if (page.total > total) total = page.total;
      if (page.items.isEmpty ||
          !foundNewItem ||
          (maxItems != null && items.length >= maxItems) ||
          (total > 0 && startIndex + page.items.length >= total) ||
          page.items.length < limit) {
        break;
      }
      startIndex += page.items.length;
    }
    return items;
  }

  Future<List<MediaItem>> nextUpItems(
    Server server, {
    Future<void>? abortTrigger,
  }) async {
    final response = await _getWithEmbyBase(server, '/Shows/NextUp', {
      'UserId': server.userId,
      'Fields': _resumeFields,
      'EnableImages': 'true',
      'EnableImageTypes': 'Primary,Backdrop',
      'ImageTypeLimit': '1',
      'Limit': '50',
    }, abortTrigger: abortTrigger);
    return _page(server, response).items;
  }

  Future<List<MediaItem>> latestItems(
    Server server, {
    Future<void>? abortTrigger,
  }) => _homeItems(server, {
    'SortBy': 'DateCreated',
    'SortOrder': 'Descending',
  }, abortTrigger: abortTrigger);

  Future<List<MediaItem>> recommendedItems(
    Server server, {
    Future<void>? abortTrigger,
  }) => _homeItems(
    server,
    {'SortBy': 'Random', 'SortOrder': 'Ascending'},
    includeItemTypes: 'Movie,Series',
    abortTrigger: abortTrigger,
  );

  /// Discovers personal playlists and box sets without changing server state.
  /// The detail route chooses a playlist-specific endpoint where order matters.
  Future<List<MediaItem>> collections(
    Server server, {
    Future<void>? abortTrigger,
  }) async {
    final pages = await Future.wait([
      _collectionItems(server, 'Playlist', abortTrigger: abortTrigger),
      _collectionItems(server, 'BoxSet', abortTrigger: abortTrigger),
    ]);
    return [for (final page in pages) ...page];
  }

  Future<List<MediaItem>> _collectionItems(
    Server server,
    String itemType, {
    Future<void>? abortTrigger,
  }) async {
    // Jellyfin gives these two collection types dedicated root resolution only
    // when queried one at a time. Querying separately also remains compatible
    // with Emby, then preserves each server-defined sort order on merge.
    final response = await _getUserItems(server, {
      'Recursive': 'true',
      'IncludeItemTypes': itemType,
      'Fields': 'Overview,PrimaryImageAspectRatio,ProductionYear,CommunityRating,RecursiveItemCount,UserData,ImageTags',
      'SortBy': 'SortName',
      'SortOrder': 'Ascending',
      'Limit': '50',
    }, abortTrigger: abortTrigger);
    return _page(server, response).items;
  }

  Future<void> setFavorite(Server server, String itemId, bool favorite) async {
    var response = await _postWithEmbyBase(
      server,
      server.kind == ServerKind.jellyfin
          ? '/UserFavoriteItems/$itemId'
          : '/Users/${server.userId}/FavoriteItems/$itemId',
      remove: !favorite,
    );
    if (server.kind == ServerKind.jellyfin &&
        _isRouteCompatibilityFailure(response)) {
      response = await _postWithEmbyBase(
        server,
        '/Users/${server.userId}/FavoriteItems/$itemId',
        remove: !favorite,
      );
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw MediaServerException('无法${favorite ? '收藏' : '取消收藏'}媒体');
    }
  }

  /// Updates a user's manual watched state using the compatible route for the
  /// selected server. Emby expects a POST suffix for the unplayed transition,
  /// while Jellyfin accepts DELETE on the normal played-items route.
  Future<void> setPlayed(Server server, String itemId, bool played) async {
    var response = server.kind == ServerKind.jellyfin
        ? await _postWithEmbyBase(
            server,
            '/UserPlayedItems/$itemId',
            remove: !played,
          )
        : played
        ? await _postWithEmbyBase(
            server,
            '/Users/${server.userId}/PlayedItems/$itemId',
          )
        : server.kind == ServerKind.emby
        ? await _postWithEmbyBase(
            server,
            '/Users/${server.userId}/PlayedItems/$itemId/Delete',
          )
        : await _postWithEmbyBase(
            server,
            '/Users/${server.userId}/PlayedItems/$itemId',
            remove: true,
          );
    if (server.kind == ServerKind.jellyfin &&
        _isRouteCompatibilityFailure(response)) {
      response = await _postWithEmbyBase(
        server,
        '/Users/${server.userId}/PlayedItems/$itemId',
        remove: !played,
      );
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw MediaServerException('无法${played ? '标为已看' : '标为未看'}媒体');
    }
  }

  /// Removes only the resumable presentation state. This does not delete the
  /// media, its play history, or its downloaded cache.
  Future<void> hideFromResume(Server server, String itemId) async {
    final response = server.kind == ServerKind.jellyfin
        ? await _postWithEmbyBase(
            server,
            '/UserItems/$itemId/UserData',
            query: {'userId': server.userId},
            contentType: true,
            body: jsonEncode({'PlaybackPositionTicks': 0}),
          )
        : await _postWithEmbyBase(
            server,
            '/Users/${server.userId}/Items/$itemId/HideFromResume',
            query: const {'Hide': 'true'},
          );
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw const MediaServerException('无法从继续观看中移除媒体');
    }
  }

  Future<List<MediaItem>> favorites(
    Server server, {
    String includeItemTypes = 'Movie,Series',
    String sortBy = 'SortName',
    bool descending = false,
    Future<void>? abortTrigger,
  }) async {
    final response = await _getUserItems(server, {
      'Recursive': 'true',
      'IncludeItemTypes': includeItemTypes,
      'Fields': 'UserData,ImageTags,ProductionYear',
      'Filters': 'IsFavorite',
      'SortBy': sortBy,
      'SortOrder': descending ? 'Descending' : 'Ascending',
      'Limit': '100',
    }, abortTrigger: abortTrigger);
    return _page(server, response).items;
  }

  Future<List<MediaItem>> calendarFavoriteSeries(Server server) async {
    const pageSize = 100;
    final items = <MediaItem>[];
    final seen = <String>{};
    var startIndex = 0;
    while (true) {
      final response = await _getUserItems(server, {
        'Recursive': 'true',
        'IncludeItemTypes': 'Series',
        'Fields': 'UserData,ProductionYear,ProviderIds',
        'Filters': 'IsFavorite',
        'SortBy': 'SortName',
        'SortOrder': 'Ascending',
        'StartIndex': '$startIndex',
        'Limit': '$pageSize',
      });
      final page = _page(server, response);
      final added = page.items.where((item) => seen.add(item.id)).toList();
      items.addAll(added);
      startIndex += page.items.length;
      if (page.items.isEmpty ||
          added.isEmpty ||
          page.items.length < pageSize ||
          (page.total > 0 && startIndex >= page.total)) {
        break;
      }
    }
    return List.unmodifiable(items);
  }

  Future<List<MediaItem>> _homeItems(
    Server server,
    Map<String, String> sort, {
    String includeItemTypes = 'Movie,Series,Episode',
    Future<void>? abortTrigger,
  }) async => (await _homeItemsPage(
    server,
    sort,
    includeItemTypes: includeItemTypes,
    abortTrigger: abortTrigger,
  )).items;

  Future<MediaItemPage> _homeItemsPage(
    Server server,
    Map<String, String> sort, {
    String includeItemTypes = 'Movie,Series,Episode',
    int startIndex = 0,
    int limit = 20,
    Future<void>? abortTrigger,
  }) async {
    final response = await _getUserItems(server, {
      ...sort,
      'Recursive': 'true',
      'IncludeItemTypes': includeItemTypes,
      'Fields': 'Overview,PrimaryImageAspectRatio,ProductionYear,CommunityRating,CriticRating,OfficialRating,RecursiveItemCount,Genres,UserData,ImageTags,BackdropImageTags,SeriesPrimaryImageTag,RunTimeTicks,SeriesName,SeriesId,SeasonId,IndexNumber,ParentIndexNumber,Path,ProviderIds',
      'StartIndex': '$startIndex',
      'Limit': '$limit',
    }, abortTrigger: abortTrigger);
    return _page(server, response);
  }

  Future<List<MediaItem>> _jellyfinResumeItems(
    Server server, {
    Future<void>? abortTrigger,
  }) async {
    // Jellyfin exposes this endpoint under UserItems; Emby uses the
    // user-scoped Items/Resume route above.
    final response = await _getWithEmbyBase(server, '/UserItems/Resume', {
      'userId': server.userId,
      'ExcludeActiveSessions': 'true',
      'IncludeItemTypes': 'Movie,Series,Episode',
      'Fields': _resumeFields,
      'EnableImages': 'true',
      'EnableImageTypes': 'Primary,Backdrop',
      'ImageTypeLimit': '1',
      'Limit': '20',
    }, abortTrigger: abortTrigger);
    return _page(server, response).items;
  }

  /// Compatibility URL accessor for older callers.
  ///
  /// New UI code should keep the full [MediaImageRequest] so that the
  /// authorization header and cache identity travel with the image request.
  /// This URI intentionally contains no server token.
  @Deprecated('Use MediaImageRequest.primary and keep its headers.')
  static Uri primaryImageUrl(
    Server server,
    MediaItem item, {
    int maxHeight = 480,
  }) => MediaImageRequest.primaryForId(
    server,
    itemId: item.id,
    primaryImageTag: item.primaryImageTag,
    imageBaseUrl: item.imageBaseUrl,
    role: MediaImageRole.poster,
    quality: ImageQuality.standard,
    maxHeight: maxHeight,
  ).uri;

  Future<List<MediaItem>> searchByProvider(
    Server server, MapEntry<String, String> provider, String types,
  ) async {
    final response = await _getUserItems(server, {
      'AnyProviderIdEquals': '${provider.key}.${provider.value}',
      'Recursive': 'true',
      'IncludeItemTypes': types,
      'Fields': 'ProviderIds,ProductionYear,UserData,Overview,PrimaryImageAspectRatio',
      'Limit': '50',
    });
    final page = _page(server, response);
    if (page.total > page.items.length) return const [];
    return page.items.where((item) => item.providerIds.entries.any((pair) =>
        pair.key.toLowerCase() == provider.key && pair.value == provider.value)).toList();
  }

  Future<List<MediaItem>> search(
    Server server,
    String term, {
    String includeItemTypes = 'Movie,Series,Episode',
    Future<void>? abortTrigger,
  }) async {
    if (term.trim().isEmpty) return const [];
    final response = await _getUserItems(server, {
      'SearchTerm': term.trim(),
      'Recursive': 'true',
      'IncludeItemTypes': includeItemTypes,
      'Fields': 'Overview,PrimaryImageAspectRatio,ProductionYear,CommunityRating,RecursiveItemCount,UserData,MediaSources,MediaStreams,ProviderIds',
      'Limit': '50',
    }, abortTrigger: abortTrigger);
    return _page(server, response).items;
  }

  /// Finds the same playable item on every authenticated server. Results are
  /// emitted as each server completes so one slow server does not hold back
  /// sources already found elsewhere.
  Stream<OtherPlaybackSourceSearchResult> searchOtherPlaybackSources(
    Iterable<Server> servers, {
    required MediaItem reference,
    required Iterable<String> titleTerms,
    String? seriesTmdbId,
    bool requireSeriesTmdbMatch = false,
    Future<void>? abortTrigger,
  }) {
    final normalizedTerms = titleTerms
        .map((term) => term.trim())
        .where((term) => term.isNotEmpty)
        .toSet()
        .take(3)
        .toList(growable: false);
    final uniqueServers = <String, Server>{};
    for (final server in servers) {
      if (server.id.trim().isNotEmpty && server.token.trim().isNotEmpty) {
        uniqueServers[server.id] = server;
      }
    }
    late final StreamController<OtherPlaybackSourceSearchResult> controller;
    final cancellation = Completer<void>();
    var started = false;
    controller = StreamController<OtherPlaybackSourceSearchResult>(
      onListen: () {
        if (started) return;
        started = true;
        final total = uniqueServers.length;
        final entriesByServer = <String, List<OtherPlaybackSource>>{};
        var completed = 0;
        var unavailable = 0;

        void publish() {
          if (controller.isClosed || !controller.hasListener) return;
          controller.add(
            OtherPlaybackSourceSearchResult(
              entries: List.unmodifiable([
                for (final server in uniqueServers.values)
                  ...entriesByServer[server.id] ?? const [],
              ]),
              completedServers: completed,
              totalServers: total,
              unavailableServers: unavailable,
            ),
          );
        }

        Future<void> searchServer(Server server) async {
          try {
            entriesByServer[server.id] =
                await _searchOtherPlaybackSourcesOnServer(
                  server,
                  reference: reference,
                  terms: normalizedTerms,
                  seriesTmdbId: seriesTmdbId,
                  requireSeriesTmdbMatch: requireSeriesTmdbMatch,
                  abortTrigger: abortTrigger == null
                      ? cancellation.future
                      : Future.any([abortTrigger, cancellation.future]),
                );
          } on http.RequestAbortedException {
            unavailable++;
          } on Object {
            unavailable++;
          } finally {
            completed++;
            publish();
            if (completed == total && !controller.isClosed) {
              await controller.close();
            }
          }
        }

        publish();
        if (total == 0 || normalizedTerms.isEmpty) {
          unawaited(controller.close());
          return;
        }
        for (final server in uniqueServers.values) {
          unawaited(searchServer(server));
        }
      },
      onCancel: () {
        if (!cancellation.isCompleted) cancellation.complete();
      },
    );
    return controller.stream;
  }

  Future<List<OtherPlaybackSource>> _searchOtherPlaybackSourcesOnServer(
    Server server, {
    required MediaItem reference,
    required List<String> terms,
    String? seriesTmdbId,
    required bool requireSeriesTmdbMatch,
    Future<void>? abortTrigger,
  }) async {
    if (reference.type == 'Episode' &&
        reference.parentIndexNumber != null &&
        reference.indexNumber != null) {
      return _searchMatchingEpisode(
        server,
        reference: reference,
        terms: terms,
        seriesTmdbId: seriesTmdbId,
        requireSeriesTmdbMatch: requireSeriesTmdbMatch,
        abortTrigger: abortTrigger,
      );
    }

    for (final term in terms) {
      final response = await _getUserItems(server, {
        'SearchTerm': term,
        'Recursive': 'true',
        'IncludeItemTypes': reference.type,
        'Fields': 'Overview,PrimaryImageAspectRatio,ProductionYear,CommunityRating,RecursiveItemCount,UserData,ImageTags,RunTimeTicks,SeriesName,SeriesId,SeasonId,IndexNumber,ParentIndexNumber,MediaSources,ProviderIds,DateCreated',
        'SortBy': 'SortName',
        'SortOrder': 'Ascending',
        'Limit': '50',
      }, abortTrigger: abortTrigger);
      final matches = <OtherPlaybackSource>[];
      for (final json in _itemJsonValues(response)) {
        final item = _mediaItem(server, json);
        if (!item.isPlayable || !_sameStandaloneItem(reference, item, terms)) {
          continue;
        }
        final match = await _otherPlaybackSource(server, item, json);
        if (match.mediaSources.isNotEmpty) matches.add(match);
      }
      if (matches.isNotEmpty) return matches;
    }
    return const [];
  }

  Future<List<OtherPlaybackSource>> _searchMatchingEpisode(
    Server server, {
    required MediaItem reference,
    required List<String> terms,
    String? seriesTmdbId,
    required bool requireSeriesTmdbMatch,
    required Future<void>? abortTrigger,
  }) async {
    for (final term in terms) {
      final seriesResponse = await _getUserItems(server, {
        'SearchTerm': term,
        'Recursive': 'true',
        'IncludeItemTypes': 'Series',
        'Fields': 'PrimaryImageAspectRatio,ProductionYear,RecursiveItemCount,UserData,ImageTags,ProviderIds',
        'Limit': '20',
      }, abortTrigger: abortTrigger);
      final series = _itemJsonValues(seriesResponse)
          .map((json) => (json: json, item: _mediaItem(server, json)))
          .where(
            (candidate) => (requireSeriesTmdbMatch ||
                (seriesTmdbId != null && candidate.item.tmdbId != null))
                ? candidate.item.tmdbId == seriesTmdbId
                : _sameTitle(candidate.item.name, term),
          )
          .firstOrNull;
      if (series == null) continue;

      final episodeResponse = await _getWithEmbyBase(
        server,
        '/Shows/${series.item.id}/Episodes',
        {
          'UserId': server.userId,
          'Fields': 'PrimaryImageAspectRatio,ProductionYear,UserData,ImageTags,RunTimeTicks,SeriesName,SeriesId,SeasonId,IndexNumber,ParentIndexNumber,MediaSources,ProviderIds,DateCreated',
          'EnableUserData': 'true',
          if (requireSeriesTmdbMatch)
            'Season': '${reference.parentIndexNumber}',
          'IsMissing': 'false',
          'Limit': '500',
        },
        abortTrigger: abortTrigger,
      );
      final episodeCount =
          series.item.recursiveItemCount ??
          (_decode(episodeResponse)['TotalRecordCount'] as num?)?.toInt();
      final matches = <OtherPlaybackSource>[];
      for (final json in _itemJsonValues(episodeResponse)) {
        final item = _mediaItem(server, json);
        if (item.type != 'Episode' ||
            item.isMissing ||
            item.isVirtual ||
            item.parentIndexNumber != reference.parentIndexNumber ||
            item.indexNumber != reference.indexNumber) {
          continue;
        }
        final match = await _otherPlaybackSource(
          server,
          item,
          json,
          episodeCount: episodeCount,
        );
        if (match.mediaSources.isNotEmpty) matches.add(match);
      }
      if (matches.isNotEmpty) return matches;
    }
    return const [];
  }

  List<Map<String, dynamic>> _itemJsonValues(http.Response response) {
    final values = _decode(response)['Items'];
    if (values is! List) return const [];
    return values
        .whereType<Map>()
        .map((value) => Map<String, dynamic>.from(value))
        .toList(growable: false);
  }

  MediaItem _mediaItem(Server server, Map<String, dynamic> json) =>
      MediaItem.fromJson(
        json,
        imageBaseUrl: _resolvedImageBases[server.id] ?? server.url,
      );

  Future<OtherPlaybackSource> _otherPlaybackSource(
    Server server,
    MediaItem item,
    Map<String, dynamic> json, {
    int? episodeCount,
  }) async {
    var sources = PlaybackMediaSource.fromJsonList(json['MediaSources']);
    if (sources.isEmpty) {
      final detail = await _detailJson(server, item.id);
      sources = PlaybackMediaSource.fromJsonList(detail.json['MediaSources']);
    }
    if (sources.isEmpty) {
      final playbackInfo = await _optionalPlaybackInfoJson(server, item.id);
      sources = PlaybackMediaSource.fromJsonList(playbackInfo?['MediaSources']);
    }
    sources = sources.where(_isConcretePlaybackSource).toList(growable: false);
    return OtherPlaybackSource(
      server: server,
      item: item,
      mediaSources: sources,
      episodeCount: episodeCount,
      addedAt: DateTime.tryParse(json['DateCreated'] as String? ?? ''),
    );
  }

  bool _isConcretePlaybackSource(PlaybackMediaSource source) =>
      source.bitrate != null ||
      source.sizeBytes != null ||
      source.width != null ||
      source.height != null ||
      source.videoCodec != null ||
      source.container != null ||
      source.supportsDirectPlay ||
      source.supportsDirectStream ||
      source.supportsTranscoding;

  bool _sameStandaloneItem(
    MediaItem reference,
    MediaItem candidate,
    List<String> terms,
  ) {
    if (reference.type != candidate.type) return false;
    if (reference.tmdbId != null && candidate.tmdbId != null) {
      return reference.tmdbId == candidate.tmdbId;
    }
    if (_sharesProviderId(reference.providerIds, candidate.providerIds)) {
      return true;
    }
    if (reference.year != null &&
        candidate.year != null &&
        reference.year != candidate.year) {
      return false;
    }
    return terms.any((term) => _sameTitle(candidate.name, term));
  }

  bool _sharesProviderId(
    Map<String, String> reference,
    Map<String, String> candidate,
  ) {
    for (final entry in reference.entries) {
      final value = candidate.entries
          .where((other) => other.key.toLowerCase() == entry.key.toLowerCase())
          .map((other) => other.value.trim())
          .firstOrNull;
      if (value != null && value.isNotEmpty && value == entry.value.trim()) {
        return true;
      }
    }
    return false;
  }

  bool _sameTitle(String left, String right) =>
      _normalizedTitle(left) == _normalizedTitle(right);

  String _normalizedTitle(String value) => value
      .trim()
      .toLowerCase()
      .replaceAll(RegExp(r'[\s\-_.:,;·•/\\()\[\]{}]+'), '');

  void dispose() {
    if (!_disposeAbort.isCompleted) _disposeAbort.complete();
    if (_ownsClient) _client.close();
  }
}

class MediaLibraryFacets {
  const MediaLibraryFacets({
    this.genres = const [],
    this.studios = const [],
    this.years = const [],
  });

  final List<String> genres;
  final List<String> studios;
  final List<int> years;
}

class MediaDownloadTarget {
  const MediaDownloadTarget({
    required this.source,
    required this.headers,
    this.contentLength,
  });

  final Uri source;
  final Map<String, String> headers;
  final int? contentLength;
}

List<String> _stringList(Object? value) => value is List
    ? value
          .whereType<String>()
          .map((item) => item.trim())
          .where((item) => item.isNotEmpty)
          .toList(growable: false)
    : const [];

List<int> _integerList(Object? value) => value is List
    ? value
          .map((item) => item is num ? item.toInt() : int.tryParse('$item'))
          .whereType<int>()
          .where((item) => item > 0)
          .toSet()
          .toList(growable: false)
    : const [];

int _byIndexNumber(MediaItem left, MediaItem right) =>
    (left.indexNumber ?? 0).compareTo(right.indexNumber ?? 0);

int _byEpisodeIndex(MediaItem left, MediaItem right) {
  final season = (left.parentIndexNumber ?? 0).compareTo(
    right.parentIndexNumber ?? 0,
  );
  if (season != 0) return season;
  final episode = (left.indexNumber ?? 0).compareTo(right.indexNumber ?? 0);
  return episode != 0 ? episode : left.name.compareTo(right.name);
}

String? _nonEmptyString(Object? value) {
  final text = value?.toString().trim();
  return text == null || text.isEmpty ? null : text;
}

class _SeriesItems {
  const _SeriesItems({this.seasons = const [], required this.episodes});

  final List<MediaItem> seasons;
  final List<MediaItem> episodes;
}

class _LibraryCounts {
  const _LibraryCounts({
    required this.movies,
    required this.series,
    required this.episodes,
  });

  final int movies;
  final int series;
  final int episodes;

  bool get isEmpty => movies == 0 && series == 0 && episodes == 0;
}

class _ResolvedLibraryCounts {
  const _ResolvedLibraryCounts(this.counts, this.server);

  final _LibraryCounts counts;
  final Server server;
}

class _RepositorySessionAbort {
  _RepositorySessionAbort(this.fingerprint);

  final String fingerprint;
  final Completer<void> trigger = Completer<void>();
}

class ServerLibrarySummary {
  const ServerLibrarySummary({
    required this.isReachable,
    this.movies = 0,
    this.series = 0,
    this.episodes = 0,
  });

  final bool isReachable;
  final int movies;
  final int series;
  final int episodes;
}

class OtherPlaybackSource {
  const OtherPlaybackSource({
    required this.server,
    required this.item,
    required this.mediaSources,
    this.episodeCount,
    this.addedAt,
  });

  final Server server;
  final MediaItem item;
  final List<PlaybackMediaSource> mediaSources;
  final int? episodeCount;
  final DateTime? addedAt;
}

class OtherPlaybackSourceSearchResult {
  const OtherPlaybackSourceSearchResult({
    required this.entries,
    required this.completedServers,
    required this.totalServers,
    required this.unavailableServers,
  });

  final List<OtherPlaybackSource> entries;
  final int completedServers;
  final int totalServers;
  final int unavailableServers;

  bool get isComplete => completedServers == totalServers;
}

class MediaServerException implements Exception {
  const MediaServerException(
    this.message, {
    this.statusCode,
    this.isTransportFailure = false,
    this.retryAfter,
  });

  final String message;
  final int? statusCode;
  final bool isTransportFailure;
  final Duration? retryAfter;

  @override
  String toString() => message;

  bool get isUnsupportedRoute =>
      statusCode == 404 || statusCode == 405 || statusCode == 501;

  bool get isRouteCompatibilityFailure =>
      isUnsupportedRoute ||
      statusCode == 301 ||
      statusCode == 302 ||
      statusCode == 307 ||
      statusCode == 308;
}

class _LoadedDetail {
  const _LoadedDetail({required this.json, required this.server});

  final Map<String, dynamic> json;
  final Server server;
}

class _DetailChildren {
  const _DetailChildren({this.children = const [], this.seasons = const []});

  final List<MediaItem> children;
  final List<MediaItem> seasons;
}

class _DownloadCapabilityCache {
  const _DownloadCapabilityCache({
    required this.fetchedAt,
    required this.value,
  });

  final DateTime fetchedAt;
  final Future<bool?> value;
}
