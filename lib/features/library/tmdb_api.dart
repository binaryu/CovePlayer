import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../core/network/cove_user_agent.dart';
import '../../core/network/cove_http_client.dart';
import '../../core/storage/cove_secure_storage.dart';
import '../../core/storage/app_preferences.dart';
import 'media_item.dart';

const _tmdbImageBase = 'https://image.tmdb.org/t/p';

enum TmdbFailure { configuration, connection, timeout, other }

class TmdbApiException implements Exception {
  const TmdbApiException(
    this.statusCode,
    this.message, {
    this.failure = TmdbFailure.other,
  });

  final int? statusCode;
  final String message;
  final TmdbFailure failure;

  @override
  String toString() => 'TmdbApiException($statusCode, $message)';
}

class TmdbFilterOption {
  const TmdbFilterOption({required this.id, required this.name});

  final String id;
  final String name;
}

/// Optional TMDB v4 Read Access Token client.
///
/// TMDB is an optional public-content source. Search results stay in the
/// public domain and never become playable server media automatically.
class TmdbClient {
  TmdbClient({
    required String token,
    this._preferences,
    http.Client? client,
    this.requestTimeout = const Duration(seconds: 10),
  }) : _token = token.trim(),
       _client =
           client ??
           CoveNetworkSecurity.createClient(
             service: CoveNetworkService.metadata,
           ),
       _ownsClient = client == null;

  final String _token;
  final AppPreferences? _preferences;
  final http.Client _client;
  final bool _ownsClient;
  final Duration requestTimeout;
  final Map<String, Future<TmdbMediaDetail?>> _mediaRequests = {};
  final Map<String, Future<TmdbPersonDetail?>> _personRequests = {};
  static const _persistentCacheKey = 'tmdb_detail_cache_v1';
  static const _persistentCacheTtl = Duration(days: 30);
  static const _persistentCacheLimit = 40;
  Future<void>? _persistentCacheLoading;
  Future<void> _persistentCacheWriting = Future<void>.value();
  final Map<String, _TmdbCacheEntry> _persistentCache = {};

  bool get isConfigured =>
      (_preferences?.tmdbReadAccessToken ?? _token).isNotEmpty;

  String? imageUrl(String? path, {String size = 'w500'}) =>
      tmdbImageUrl(path, size: size, preferences: _preferences);

  Future<List<TmdbFilterOption>> filterOptions({
    required String kind,
    required bool isMovie,
    String language = 'zh-CN',
    String query = '',
  }) async {
    final path = switch (kind) {
      'genre' => '/3/genre/${isMovie ? 'movie' : 'tv'}/list',
      'watchProvider' => '/3/watch/providers/${isMovie ? 'movie' : 'tv'}',
      'company' => '/3/search/company',
      _ => throw ArgumentError.value(kind, 'kind'),
    };
    if (kind == 'company' && query.trim().isEmpty) return const [];
    final json = await _get(
      path,
      language: language,
      query: {
        if (kind == 'company') 'query': query.trim(),
        if (kind == 'watchProvider') 'watch_region': 'CN',
      },
    );
    final values = json[kind == 'genre' ? 'genres' : 'results'];
    if (values is! List) throw const TmdbApiException(null, 'TMDB 筛选项响应无效');
    return values
        .whereType<Map>()
        .map((item) {
          final id = item['id'] ?? item['provider_id'];
          final name = item['name'] ?? item['provider_name'];
          return TmdbFilterOption(id: '$id', name: name is String ? name : '');
        })
        .where((item) => item.id != 'null' && item.name.isNotEmpty)
        .toList(growable: false);
  }

  Future<List<TmdbDiscoveryItem>> discover(
    TmdbDiscoveryCategory category, {
    String language = 'zh-CN',
    int page = 1,
    String? genreId,
    String? watchProviderId,
    String? companyId,
    String region = 'CN',
    bool topRated = false,
  }) async {
    if (page < 1 || page > 500) {
      throw const TmdbApiException(null, 'TMDB 页码无效');
    }
    final path = switch (category) {
      TmdbDiscoveryCategory.trending => '/3/trending/all/week',
      TmdbDiscoveryCategory.movies =>
        topRated ? '/3/movie/top_rated' : '/3/movie/popular',
      TmdbDiscoveryCategory.nowPlaying => '/3/movie/now_playing',
      TmdbDiscoveryCategory.series => '/3/tv/popular',
      TmdbDiscoveryCategory.animation => '/3/discover/tv',
    };
    final isDiscover =
        category == TmdbDiscoveryCategory.animation ||
        genreId != null ||
        watchProviderId != null ||
        companyId != null;
    final resolvedPath = isDiscover
        ? category == TmdbDiscoveryCategory.series ||
                  category == TmdbDiscoveryCategory.animation
              ? '/3/discover/tv'
              : '/3/discover/movie'
        : path;
    final json = await _get(
      resolvedPath,
      language: language,
      usePersistentCache: false,
      query: {
        'page': '$page',
        if (category == TmdbDiscoveryCategory.animation) 'with_genres': '16',
        if (genreId != null && genreId.trim().isNotEmpty)
          'with_genres': genreId.trim(),
        if (watchProviderId != null && watchProviderId.trim().isNotEmpty) ...{
          'with_watch_providers': watchProviderId.trim(),
          'watch_region': region.trim().isEmpty ? 'CN' : region.trim(),
        },
        if (companyId != null && companyId.trim().isNotEmpty)
          'with_companies': companyId.trim(),
      },
    );
    final results = json['results'];
    if (results is! List) throw const TmdbApiException(null, 'TMDB 列表响应无效');
    return results
        .whereType<Map>()
        .where((item) => item['media_type'] != 'person')
        .map(
          (item) => TmdbDiscoveryItem.fromJson(
            item,
            isMovie:
                category == TmdbDiscoveryCategory.movies ||
                category == TmdbDiscoveryCategory.nowPlaying ||
                item['media_type'] == 'movie',
          ),
        )
        .toList(growable: false);
  }

  Future<List<TmdbDiscoveryItem>> search(String query) async {
    final term = query.trim();
    if (term.isEmpty) return const [];
    final json = await _get('/3/search/multi', query: {'query': term});
    final results = json['results'];
    if (results is! List) throw const TmdbApiException(null, 'TMDB 搜索响应无效');
    return results
        .whereType<Map>()
        .where(
          (item) => item['media_type'] == 'movie' || item['media_type'] == 'tv',
        )
        .map(
          (item) => TmdbDiscoveryItem.fromJson(
            item,
            isMovie: item['media_type'] == 'movie',
          ),
        )
        .where((item) => item.title.trim().isNotEmpty)
        .toList(growable: false);
  }

  Future<List<TmdbPersonSearchItem>> searchPeople(String query) async {
    final term = query.trim();
    if (term.isEmpty) return const [];
    final json = await _get('/3/search/person', query: {'query': term});
    final results = json['results'];
    if (results is! List) {
      throw const TmdbApiException(null, 'TMDB 演员搜索响应无效');
    }
    return results
        .whereType<Map>()
        .map(TmdbPersonSearchItem.fromJson)
        .where((item) => item.name.trim().isNotEmpty)
        .toList(growable: false);
  }

  Future<TmdbMediaDetail?> media(MediaItem item) {
    final id = item.tmdbId;
    if (!isConfigured || id == null || !_isNumericId(id)) {
      return Future<TmdbMediaDetail?>.value();
    }
    return _requestMedia(id, isMovie: item.type == 'Movie');
  }

  Future<TmdbMediaDetail?> discoveryDetail(TmdbDiscoveryItem item) {
    if (!isConfigured) return Future<TmdbMediaDetail?>.value();
    return _requestMedia('${item.id}', isMovie: item.isMovie);
  }

  Future<List<TmdbEpisode>> seasonEpisodes(
    int seriesId,
    int seasonNumber, {
    bool fresh = false,
  }) async {
    final json = await _get(
      '/3/tv/$seriesId/season/$seasonNumber',
      usePersistentCache: !fresh,
    );
    final episodes = json['episodes'];
    if (episodes is! List) throw const TmdbApiException(null, 'TMDB 分集响应无效');
    return episodes
        .whereType<Map>()
        .map(TmdbEpisode.fromJson)
        .toList(growable: false);
  }

  Future<List<TmdbCalendarEpisode>> calendarEpisodesForShow(
    int seriesId,
    DateTime start,
    DateTime end,
  ) async {
    final detail = await _get('/3/tv/$seriesId', usePersistentCache: false);
    final showTitle = detail['name'] as String? ?? '';
    final last = detail['last_episode_to_air'];
    final next = detail['next_episode_to_air'];
    DateTime? airedDate(Object? value) => value is Map
        ? DateTime.tryParse(value['air_date'] as String? ?? '')
        : null;
    final lastDate = airedDate(last);
    final nextDate = airedDate(next);
    if (lastDate != null &&
        lastDate.isBefore(start) &&
        (nextDate == null || nextDate.isAfter(end))) {
      return const [];
    }
    final seasons = <int>{
      if (last is Map && last['season_number'] is int)
        last['season_number'] as int,
      if (next is Map && next['season_number'] is int)
        next['season_number'] as int,
    }..removeWhere((number) => number <= 0);
    if (seasons.isEmpty &&
        !const {'Ended', 'Canceled'}.contains(detail['status'])) {
      final summaries = detail['seasons'];
      if (summaries is List) {
        final numbers =
            summaries
                .whereType<Map>()
                .map((season) => season['season_number'])
                .whereType<int>()
                .where((number) => number > 0)
                .toList()
              ..sort();
        if (numbers.isNotEmpty) seasons.add(numbers.last);
      }
    }
    final result = <TmdbCalendarEpisode>[];
    for (final season in seasons) {
      final episodes = await seasonEpisodes(seriesId, season, fresh: true);
      for (final episode in episodes) {
        final date = DateTime.tryParse(episode.airDate ?? '');
        if (date == null || date.isBefore(start) || date.isAfter(end)) continue;
        result.add(
          TmdbCalendarEpisode(
            season: season,
            episode: episode,
            day: date,
            showTitle: showTitle,
          ),
        );
      }
    }
    return List.unmodifiable(result);
  }

  Future<TmdbMediaDetail?> _requestMedia(String id, {required bool isMovie}) {
    final key = '$id|${isMovie ? 'Movie' : 'Series'}';
    final existing = _mediaRequests[key];
    if (existing != null) return existing;
    final request = _loadMedia(id, isMovie: isMovie);
    _mediaRequests[key] = request;
    unawaited(
      request.then<void>(
        (_) => _removeMediaRequest(key, request),
        onError: (Object _, StackTrace stackTrace) =>
            _removeMediaRequest(key, request),
      ),
    );
    return request;
  }

  Future<TmdbPersonDetail?> person(MediaPerson person) {
    final id = person.tmdbId;
    if (!isConfigured || id == null || !_isNumericId(id)) {
      return Future<TmdbPersonDetail?>.value();
    }
    final existing = _personRequests[id];
    if (existing != null) return existing;
    final request = _loadPerson(id);
    _personRequests[id] = request;
    unawaited(
      request.then<void>(
        (_) => _removePersonRequest(id, request),
        onError: (Object _, StackTrace stackTrace) =>
            _removePersonRequest(id, request),
      ),
    );
    return request;
  }

  void _removeMediaRequest(String key, Future<TmdbMediaDetail?> request) {
    if (identical(_mediaRequests[key], request)) _mediaRequests.remove(key);
  }

  void _removePersonRequest(String key, Future<TmdbPersonDetail?> request) {
    if (identical(_personRequests[key], request)) _personRequests.remove(key);
  }

  Future<TmdbMediaDetail> _loadMedia(String id, {required bool isMovie}) async {
    final path = isMovie ? 'movie' : 'tv';
    final json = await _get(
      '/3/$path/$id',
      append: 'external_ids,credits,images,recommendations,videos',
      query: {'include_image_language': 'zh,en,null'},
    );
    return TmdbMediaDetail.fromJson(json, isMovie: isMovie);
  }

  Future<TmdbPersonDetail> _loadPerson(String id) async {
    final json = await _get(
      '/3/person/$id',
      append: 'external_ids,combined_credits,images',
    );
    return TmdbPersonDetail.fromJson(json);
  }

  /// Loads the localized series title and overview used by external feeds
  /// such as Trakt. The caller supplies the app's resolved language.
  Future<TmdbLocalizedText?> localizedSeries(
    int id, {
    required String language,
  }) async {
    if (!isConfigured || id <= 0) return null;
    final json = await _get('/3/tv/$id', language: language);
    final title = (json['name'] as String?)?.trim();
    final overview = (json['overview'] as String?)?.trim();
    if ((title == null || title.isEmpty) &&
        (overview == null || overview.isEmpty)) {
      return null;
    }
    return TmdbLocalizedText(title: title, overview: overview);
  }

  /// Loads one localized season in a single request so a calendar does not
  /// need one network request per episode.
  Future<Map<int, TmdbLocalizedText>> localizedSeason(
    int seriesId,
    int season, {
    required String language,
  }) async {
    if (!isConfigured || seriesId <= 0 || season < 0) return const {};
    final json = await _get(
      '/3/tv/$seriesId/season/$season',
      language: language,
    );
    final values = json['episodes'];
    if (values is! List) return const {};
    final result = <int, TmdbLocalizedText>{};
    for (final value in values) {
      if (value is! Map) continue;
      final number = (value['episode_number'] as num?)?.toInt();
      if (number == null) continue;
      final title = (value['name'] as String?)?.trim();
      final overview = (value['overview'] as String?)?.trim();
      result[number] = TmdbLocalizedText(title: title, overview: overview);
    }
    return Map.unmodifiable(result);
  }

  void dispose() {
    if (_ownsClient) _client.close();
  }

  Future<Map<String, dynamic>> widgetQuery(String path, Map<String, String> query) {
    final endpoint = path.replaceFirst(RegExp(r'^/?(3/)?'), '');
    if (!RegExp(r'^(movie|tv|search|discover|trending|genre|person|collection|find|list|watch|configuration)(/[a-zA-Z0-9_-]+)*$').hasMatch(endpoint)) {
      throw const FormatException('组件不支持此 TMDB 接口');
    }
    final parameters = Map<String, String>.of(query)..removeWhere(
      (key, _) => const {'api_key', 'access_token', 'session_id', 'guest_session_id', 'callback'}.contains(key.toLowerCase()),
    );
    return _get('/3/$endpoint', query: parameters);
  }

  Future<Map<String, dynamic>> _get(
    String path, {
    String? append,
    String language = 'zh-CN',
    Map<String, String> query = const {},
    bool usePersistentCache = true,
  }) async {
    final credential = _preferences?.tmdbReadAccessToken ?? _token;
    if (credential.isEmpty) {
      throw const TmdbApiException(
        null,
        'TMDB 未配置',
        failure: TmdbFailure.configuration,
      );
    }
    final preferredLanguage = _preferences?.tmdbLanguage ?? '';
    final resolvedLanguage = preferredLanguage.isNotEmpty
        ? preferredLanguage
        : language.trim().isEmpty
        ? 'zh-CN'
        : language;
    final apiKey = RegExp(r'^[0-9a-fA-F]{32}$').hasMatch(credential);
    final base = Uri.parse(
      _preferences?.tmdbApiBaseUrl ?? 'https://api.themoviedb.org',
    );
    final cacheUri = base.replace(
      path: '${base.path.replaceFirst(RegExp(r'/$'), '')}$path',
      queryParameters: {
        'language': resolvedLanguage,
        'append_to_response': ?append,
        ...query,
      },
    );
    final uri = apiKey
        ? cacheUri.replace(
            queryParameters: {
              ...cacheUri.queryParameters,
              'api_key': credential,
            },
          )
        : cacheUri;
    final cacheable =
        path.startsWith('/3/movie/') ||
        path.startsWith('/3/tv/') ||
        path.startsWith('/3/person/');
    if (cacheable && usePersistentCache) {
      await _loadPersistentCache();
      final cached = _persistentCache[cacheUri.toString()];
      if (cached != null &&
          DateTime.now().difference(cached.createdAt) < _persistentCacheTtl) {
        return Map<String, dynamic>.from(cached.value);
      }
    }
    late final http.Response response;
    try {
      final request = http.Request('GET', uri)
        ..followRedirects = false
        ..headers.addAll(withCovePlayerUserAgent({
          if (!apiKey) 'Authorization': 'Bearer $credential',
          'Accept': 'application/json',
        }));
      response = await _client.send(request).then(http.Response.fromStream).timeout(requestTimeout);
    } on http.ClientException {
      throw const TmdbApiException(
        null,
        'TMDB 网络请求失败',
        failure: TmdbFailure.connection,
      );
    } on TimeoutException {
      throw const TmdbApiException(
        null,
        'TMDB 请求超时',
        failure: TmdbFailure.timeout,
      );
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw TmdbApiException(response.statusCode, 'TMDB 请求失败');
    }
    if (response.body.length > 2 * 1024 * 1024) {
      throw const TmdbApiException(null, 'TMDB 响应过大');
    }
    final decoded = jsonDecode(response.body);
    if (decoded is! Map) throw const TmdbApiException(null, 'TMDB 响应无效');
    final value = Map<String, dynamic>.from(decoded);
    if (cacheable && usePersistentCache) {
      _persistentCache[cacheUri.toString()] = _TmdbCacheEntry(
        value,
        DateTime.now(),
      );
      final entries = _persistentCache.entries.toList()
        ..sort(
          (left, right) =>
              left.value.createdAt.compareTo(right.value.createdAt),
        );
      while (entries.length > _persistentCacheLimit) {
        _persistentCache.remove(entries.removeAt(0).key);
      }
      unawaited(_persistCache());
    }
    return value;
  }

  Future<void> _loadPersistentCache() async {
    final existing = _persistentCacheLoading;
    if (existing != null) return existing;
    final loading = _restorePersistentCache();
    _persistentCacheLoading = loading;
    try {
      await loading;
    } finally {
      if (identical(_persistentCacheLoading, loading)) {
        _persistentCacheLoading = null;
      }
    }
  }

  Future<void> _restorePersistentCache() async {
    try {
      final raw = await coveSecureStorage.read(key: _persistentCacheKey);
      if (raw == null || raw.isEmpty) return;
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return;
      for (final entry in decoded.entries) {
        if (entry.key is! String || entry.value is! Map) continue;
        final value = Map<String, dynamic>.from(entry.value as Map);
        final createdAt = DateTime.tryParse(
          value['createdAt'] as String? ?? '',
        );
        final payload = value['value'];
        if (createdAt == null ||
            payload is! Map ||
            DateTime.now().difference(createdAt) >= _persistentCacheTtl) {
          continue;
        }
        _persistentCache[entry.key as String] = _TmdbCacheEntry(
          Map<String, dynamic>.from(payload),
          createdAt,
        );
      }
    } on Object {
      // A corrupt optional cache is a miss; TMDB remains authoritative.
      _persistentCache.clear();
    }
  }

  Future<void> _persistCache() {
    final snapshot = <String, dynamic>{
      for (final entry in _persistentCache.entries)
        entry.key: {
          'createdAt': entry.value.createdAt.toIso8601String(),
          'value': entry.value.value,
        },
    };
    final write = _persistentCacheWriting.then<void>(
      (_) => coveSecureStorage.write(
        key: _persistentCacheKey,
        value: jsonEncode(snapshot),
      ),
    );
    _persistentCacheWriting = write.catchError((Object _) {});
    return write;
  }
}

class _TmdbCacheEntry {
  const _TmdbCacheEntry(this.value, this.createdAt);

  final Map<String, dynamic> value;
  final DateTime createdAt;
}

class TmdbLocalizedText {
  const TmdbLocalizedText({this.title, this.overview});

  final String? title;
  final String? overview;
}

enum TmdbDiscoveryCategory { trending, movies, series, animation, nowPlaying }

class TmdbDiscoveryItem {
  const TmdbDiscoveryItem({
    this.widgetProviderIds,
    this.hasKnownMediaType = true,
    required this.id,
    required this.title,
    required this.overview,
    required this.isMovie,
    this.posterPath,
    this.backdropPath,
    this.date,
    this.rating,
  });
  final Map<String, String>? widgetProviderIds;
  final bool hasKnownMediaType;
  final int id;
  final String title;
  final String overview;
  final bool isMovie;
  final String? posterPath;
  final String? backdropPath;
  final String? date;
  final double? rating;
  factory TmdbDiscoveryItem.fromJson(Map json, {required bool isMovie}) =>
      TmdbDiscoveryItem(
        id: (json['id'] as num).toInt(),
        title: (json[isMovie ? 'title' : 'name'] as String?) ?? '',
        overview: (json['overview'] as String?) ?? '',
        isMovie: isMovie,
        posterPath: json['poster_path'] as String?,
        backdropPath: json['backdrop_path'] as String?,
        date: json[isMovie ? 'release_date' : 'first_air_date'] as String?,
        rating: (json['vote_average'] as num?)?.toDouble(),
      );
}

class TmdbPersonSearchItem {
  const TmdbPersonSearchItem({
    required this.id,
    required this.name,
    required this.profilePath,
    required this.knownFor,
  });

  final int id;
  final String name;
  final String? profilePath;
  final List<String> knownFor;

  factory TmdbPersonSearchItem.fromJson(Map json) {
    final knownFor = json['known_for'];
    return TmdbPersonSearchItem(
      id: (json['id'] as num?)?.toInt() ?? 0,
      name: json['name'] as String? ?? '',
      profilePath: json['profile_path'] as String?,
      knownFor: knownFor is List
          ? knownFor
                .whereType<Map>()
                .map((item) => (item['title'] ?? item['name']) as String?)
                .whereType<String>()
                .where((value) => value.trim().isNotEmpty)
                .take(2)
                .toList(growable: false)
          : const [],
    );
  }
}

class TmdbMediaDetail {
  const TmdbMediaDetail({
    required this.id,
    required this.title,
    required this.originalTitle,
    required this.seasons,
    required this.overview,
    required this.releaseDate,
    required this.genres,
    required this.voteAverage,
    required this.runtimeMinutes,
    required this.homepage,
    required this.imdbId,
    required this.isMovie,
    this.cast = const [],
    this.artwork = const [],
    this.recommendations = const [],
    this.videos = const [],
    this.countries = const [],
    this.companies = const [],
    this.originalLanguage,
  });

  final int id;
  final String title;
  final String? originalTitle;
  final List<TmdbSeason> seasons;
  final String? overview;
  final String? releaseDate;
  final List<String> genres;
  final double? voteAverage;
  final int? runtimeMinutes;
  final String? homepage;
  final String? imdbId;
  final bool isMovie;

  final List<TmdbCastMember> cast;
  final List<String> artwork;
  final List<TmdbDiscoveryItem> recommendations;
  final List<TmdbVideo> videos;
  final List<String> countries;
  final List<String> companies;
  final String? originalLanguage;

  factory TmdbMediaDetail.fromJson(
    Map<String, dynamic> json, {
    required bool isMovie,
  }) {
    final genres = json['genres'];
    final seasons = json['seasons'];
    final externalIds = json['external_ids'];
    final credits = json['credits'] as Map?;
    final images = json['images'] as Map?;
    final recommended = json['recommendations'] as Map?;
    final videoData = json['videos'] as Map?;
    final ids = externalIds is Map ? externalIds : const <String, dynamic>{};
    final runtime = isMovie
        ? json['runtime']
        : (json['episode_run_time'] is List &&
                  (json['episode_run_time'] as List).isNotEmpty
              ? (json['episode_run_time'] as List).first
              : null);
    return TmdbMediaDetail(
      id: (json['id'] as num?)?.toInt() ?? 0,
      title: (isMovie ? json['title'] : json['name']) as String? ?? '',
      originalTitle:
          (isMovie ? json['original_title'] : json['original_name']) as String?,
      seasons: seasons is List
          ? seasons
                .whereType<Map>()
                .map(TmdbSeason.fromJson)
                .where((season) => season.episodeCount > 0)
                .toList(growable: false)
          : const [],
      overview: json['overview'] as String?,
      releaseDate:
          (isMovie ? json['release_date'] : json['first_air_date']) as String?,
      genres: genres is List
          ? genres
                .whereType<Map>()
                .map((entry) => entry['name'] as String?)
                .whereType<String>()
                .where((value) => value.trim().isNotEmpty)
                .toList(growable: false)
          : const [],
      voteAverage: (json['vote_average'] as num?)?.toDouble(),
      runtimeMinutes: (runtime as num?)?.toInt(),
      homepage: json['homepage'] as String?,
      imdbId: ids['imdb_id'] as String?,
      isMovie: isMovie,
      cast: (credits?['cast'] as List? ?? const [])
          .whereType<Map>()
          .map(TmdbCastMember.fromJson)
          .toList(growable: false),
      artwork: <String>{
        if (json['backdrop_path'] is String) json['backdrop_path'] as String,
        if (json['poster_path'] is String) json['poster_path'] as String,
        for (final image
            in (images?['backdrops'] as List? ?? const []).whereType<Map>())
          if (image['file_path'] is String) image['file_path'] as String,
        for (final image
            in (images?['posters'] as List? ?? const []).whereType<Map>())
          if (image['file_path'] is String) image['file_path'] as String,
      }.toList(growable: false),
      recommendations: (recommended?['results'] as List? ?? const [])
          .whereType<Map>()
          .map((entry) => TmdbDiscoveryItem.fromJson(entry, isMovie: isMovie))
          .toList(growable: false),
      videos: (videoData?['results'] as List? ?? const [])
          .whereType<Map>()
          .where(
            (entry) => entry['site'] == 'YouTube' || entry['site'] == 'Vimeo',
          )
          .map(TmdbVideo.fromJson)
          .toList(growable: false),
      countries: (json['production_countries'] as List? ?? const [])
          .whereType<Map>()
          .map((entry) => entry['name'])
          .whereType<String>()
          .toList(growable: false),
      companies: (json['production_companies'] as List? ?? const [])
          .whereType<Map>()
          .map((entry) => entry['name'])
          .whereType<String>()
          .toList(growable: false),
      originalLanguage: json['original_language'] as String?,
    );
  }
}

class TmdbCastMember {
  const TmdbCastMember({
    required this.id,
    required this.name,
    this.role,
    this.profilePath,
  });
  final int id;
  final String name;
  final String? role;
  final String? profilePath;
  factory TmdbCastMember.fromJson(Map value) => TmdbCastMember(
    id: (value['id'] as num).toInt(),
    name: value['name'] as String? ?? '',
    role: value['character'] as String?,
    profilePath: value['profile_path'] as String?,
  );
}

class TmdbVideo {
  const TmdbVideo({required this.name, required this.url});
  final String name;
  final Uri url;
  factory TmdbVideo.fromJson(Map value) => TmdbVideo(
    name: value['name'] as String? ?? '',
    url: value['site'] == 'YouTube'
        ? Uri.https('www.youtube.com', '/watch', {'v': value['key'] as String})
        : Uri.https('vimeo.com', '/${value['key']}'),
  );
}

class TmdbSeason {
  const TmdbSeason({
    required this.number,
    required this.name,
    required this.episodeCount,
  });

  final int number;
  final String name;
  final int episodeCount;

  factory TmdbSeason.fromJson(Map json) => TmdbSeason(
    number: (json['season_number'] as num).toInt(),
    name: json['name'] as String? ?? '',
    episodeCount: (json['episode_count'] as num?)?.toInt() ?? 0,
  );
}

class TmdbEpisode {
  const TmdbEpisode({
    required this.number,
    required this.name,
    this.stillPath,
    this.airDate,
    this.overview,
    this.rating,
    this.runtimeMinutes,
  });

  final int number;
  final String name;
  final String? stillPath;
  final String? airDate;
  final String? overview;
  final double? rating;
  final int? runtimeMinutes;

  factory TmdbEpisode.fromJson(Map json) => TmdbEpisode(
    number: (json['episode_number'] as num).toInt(),
    name: json['name'] as String? ?? '',
    stillPath: json['still_path'] as String?,
    airDate: json['air_date'] as String?,
    overview: json['overview'] as String?,
    rating: (json['vote_average'] as num?)?.toDouble(),
    runtimeMinutes: (json['runtime'] as num?)?.toInt(),
  );
}

class TmdbCalendarEpisode {
  const TmdbCalendarEpisode({
    required this.season,
    required this.episode,
    required this.day,
    required this.showTitle,
  });

  final int season;
  final TmdbEpisode episode;
  final DateTime day;
  final String showTitle;
}

class TmdbPersonDetail {
  const TmdbPersonDetail({
    required this.id,
    required this.name,
    required this.biography,
    required this.birthday,
    required this.deathday,
    required this.placeOfBirth,
    required this.knownForDepartment,
    required this.profilePath,
    required this.homepage,
    required this.imdbId,
    required this.instagramId,
    required this.twitterId,
    required this.facebookId,
    required this.credits,
  });

  final int id;
  final String name;
  final String? biography;
  final String? birthday;
  final String? deathday;
  final String? placeOfBirth;
  final String? knownForDepartment;
  final String? profilePath;
  final String? homepage;
  final String? imdbId;
  final String? instagramId;
  final String? twitterId;
  final String? facebookId;
  final List<TmdbCredit> credits;

  factory TmdbPersonDetail.fromJson(Map<String, dynamic> json) {
    final externalIds = json['external_ids'];
    final ids = externalIds is Map ? externalIds : const <String, dynamic>{};
    final combined = json['combined_credits'];
    final credits = combined is Map ? combined['cast'] : null;
    return TmdbPersonDetail(
      id: (json['id'] as num?)?.toInt() ?? 0,
      name: json['name'] as String? ?? '',
      biography: json['biography'] as String?,
      birthday: json['birthday'] as String?,
      deathday: json['deathday'] as String?,
      placeOfBirth: json['place_of_birth'] as String?,
      knownForDepartment: json['known_for_department'] as String?,
      profilePath: json['profile_path'] as String?,
      homepage: json['homepage'] as String?,
      imdbId: ids['imdb_id'] as String?,
      instagramId: ids['instagram_id'] as String?,
      twitterId: ids['twitter_id'] as String?,
      facebookId: ids['facebook_id'] as String?,
      credits: credits is List
          ? credits
                .whereType<Map>()
                .map(TmdbCredit.fromJson)
                .where((credit) => credit.id > 0 && credit.title.isNotEmpty)
                .toList(growable: false)
          : const [],
    );
  }
}

class TmdbCredit {
  const TmdbCredit({
    required this.id,
    required this.title,
    required this.mediaType,
    required this.character,
    required this.posterPath,
    required this.releaseDate,
  });

  final int id;
  final String title;
  final String mediaType;
  final String? character;
  final String? posterPath;
  final String? releaseDate;

  factory TmdbCredit.fromJson(Map json) => TmdbCredit(
    id: (json['id'] as num?)?.toInt() ?? 0,
    title: (json['title'] ?? json['name']) as String? ?? '',
    mediaType: json['media_type'] as String? ?? '',
    character: json['character'] as String?,
    posterPath: json['poster_path'] as String?,
    releaseDate: (json['release_date'] ?? json['first_air_date']) as String?,
  );

  Uri get url => Uri.https('www.themoviedb.org', '/$mediaType/$id');
}

String? tmdbImageUrl(
  String? path, {
  String size = 'w500',
  AppPreferences? preferences,
}) => path == null || path.trim().isEmpty
    ? null
    : path.startsWith('https://') || path.startsWith('http://')
    ? path
    : '${preferences?.tmdbImageBaseUrl ?? _tmdbImageBase}/$size$path';

abstract final class TmdbUrls {
  static Uri? forMedia(MediaItem item) {
    final id = item.tmdbId;
    if (id == null || !_isNumericId(id)) return null;
    final type = item.type == 'Movie'
        ? 'movie'
        : item.type == 'Series'
        ? 'tv'
        : null;
    return type == null ? null : Uri.https('www.themoviedb.org', '/$type/$id');
  }

  static Uri? forPerson(MediaPerson person) {
    final id = person.tmdbId;
    return id == null || !_isNumericId(id)
        ? null
        : Uri.https('www.themoviedb.org', '/person/$id');
  }

  static Uri? forImdb(String? id) =>
      id == null || !RegExp(r'^tt\d+$').hasMatch(id.trim())
      ? null
      : Uri.https('www.imdb.com', '/title/${id.trim()}');

  static Uri? forPersonImdb(String? id) =>
      id == null || !RegExp(r'^nm\d+$').hasMatch(id.trim())
      ? null
      : Uri.https('www.imdb.com', '/name/${id.trim()}');
}

bool _isNumericId(String value) => RegExp(r'^\d+$').hasMatch(value.trim());
