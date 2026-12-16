import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../config/cove_app_config.dart';
import '../storage/service_credentials.dart';
import '../network/cove_http_client.dart';
import '../storage/cove_secure_storage.dart';

class TraktRequestException implements Exception {
  const TraktRequestException(
    this.statusCode,
    this.message, {
    this.errorCode,
    this.retryAfter,
  });

  final int statusCode;
  final String message;
  final String? errorCode;
  final Duration? retryAfter;

  bool get isInvalidGrant =>
      statusCode == 400 && errorCode?.toLowerCase() == 'invalid_grant';

  bool get isRateLimited => statusCode == 429;

  @override
  String toString() =>
      'TraktRequestException($statusCode${errorCode == null ? '' : ', $errorCode'}, $message)';
}

class TraktEpisodeSummary {
  const TraktEpisodeSummary({
    required this.title,
    required this.season,
    required this.number,
    required this.firstAired,
    required this.episodeType,
  });

  final String title;
  final int season;
  final int number;
  final DateTime? firstAired;
  final String episodeType;

  factory TraktEpisodeSummary.fromJson(Map<String, dynamic> json) =>
      TraktEpisodeSummary(
        title: json['title'] as String? ?? '',
        season: _integer(json['season']) ?? 0,
        number: _integer(json['number']) ?? 0,
        firstAired: _dateTime(json['first_aired']),
        episodeType: json['episode_type'] as String? ?? '',
      );

  bool matches(TraktEpisode episode) =>
      season == episode.season && number == episode.number;

  bool get isPremiere => season == 1 && number == 1;
  bool get isSeasonFinale => episodeType.toLowerCase().contains('finale');

  static int? _integer(Object? value) => value is num ? value.toInt() : null;

  static DateTime? _dateTime(Object? value) =>
      value is String ? DateTime.tryParse(value)?.toLocal() : null;
}

class TraktShowProgress {
  const TraktShowProgress({
    required this.completed,
    required this.aired,
    required this.lastEpisode,
    required this.nextEpisode,
    required this.watchedEpisodes,
  });

  final int completed;
  final int aired;
  final TraktEpisodeSummary? lastEpisode;
  final TraktEpisodeSummary? nextEpisode;
  final Set<String>? watchedEpisodes;

  factory TraktShowProgress.fromJson(Map<String, dynamic> json) =>
      TraktShowProgress(
        completed: _integer(json['completed']) ?? 0,
        aired: _integer(json['aired']) ?? 0,
        lastEpisode: _summary(json['last_episode']),
        nextEpisode: _summary(json['next_episode']),
        watchedEpisodes: _watchedEpisodes(json['seasons']),
      );

  static Set<String>? _watchedEpisodes(Object? seasons) {
    if (seasons is! List) return null;
    final watched = <String>{};
    for (final season in seasons) {
      if (season is! Map) continue;
      final seasonNumber = _integer(season['number']);
      final episodes = season['episodes'];
      if (seasonNumber == null || episodes is! List) continue;
      for (final episode in episodes) {
        if (episode is! Map || episode['completed'] != true) continue;
        final number = _integer(episode['number']);
        if (number != null) watched.add('$seasonNumber:$number');
      }
    }
    return watched;
  }

  bool get caughtUp => aired > 0 && completed >= aired && nextEpisode == null;

  double get completion =>
      aired <= 0 ? 0 : (completed / aired).clamp(0.0, 1.0).toDouble();

  static int? _integer(Object? value) => value is num ? value.toInt() : null;

  static TraktEpisodeSummary? _summary(Object? value) => value is Map
      ? TraktEpisodeSummary.fromJson(Map<String, dynamic>.from(value))
      : null;
}

class TraktEpisode {
  const TraktEpisode({
    required this.showId,
    required this.showTraktId,
    required this.showTitle,
    required this.showYear,
    required this.overview,
    required this.rating,
    required this.title,
    required this.season,
    required this.number,
    required this.firstAired,
    required this.episodeType,
    this.source = 'Trakt',
    this.sourceItemId,
    this.hasExactAirTime = true,
  });

  final int? showId;
  final int? showTraktId;
  final String showTitle;
  final int? showYear;
  final String overview;
  final double? rating;
  final String title;
  final int season;
  final int number;
  final DateTime firstAired;
  final String episodeType;
  final String source;
  final int? sourceItemId;
  final bool hasExactAirTime;

  bool get isPremiere => season == 1 && number == 1;
  bool get isSeasonFinale => episodeType.toLowerCase().contains('finale');

  TraktEpisode copyWithLocalized({
    String? showTitle,
    String? title,
    String? overview,
  }) => TraktEpisode(
    showId: showId,
    showTraktId: showTraktId,
    showTitle: showTitle ?? this.showTitle,
    showYear: showYear,
    overview: overview ?? this.overview,
    rating: rating,
    title: title ?? this.title,
    season: season,
    number: number,
    firstAired: firstAired,
    episodeType: episodeType,
    source: source,
    sourceItemId: sourceItemId,
    hasExactAirTime: hasExactAirTime,
  );

  factory TraktEpisode.fromJson(Map<String, dynamic> json) {
    final show = Map<String, dynamic>.from(json['show'] as Map);
    final episode = Map<String, dynamic>.from(json['episode'] as Map);
    final showIds = show['ids'] is Map
        ? Map<String, dynamic>.from(show['ids'] as Map)
        : const <String, dynamic>{};
    return TraktEpisode(
      showId: _integer(showIds['tmdb']),
      showTraktId: _integer(showIds['trakt']),
      showTitle: (show['title'] as String?)?.trim() ?? '',
      showYear: _integer(show['year']),
      overview: (show['overview'] as String?)?.trim() ?? '',
      rating: (show['rating'] as num?)?.toDouble(),
      title: episode['title'] as String? ?? '',
      season: _integer(episode['season']) ?? 0,
      number: _integer(episode['number']) ?? 0,
      firstAired: DateTime.parse(json['first_aired'] as String).toLocal(),
      episodeType: episode['episode_type'] as String? ?? '',
    );
  }

  static int? _integer(Object? value) => value is num ? value.toInt() : null;
}

class TraktLocalizedText {
  const TraktLocalizedText({required this.title, required this.overview});

  final String title;
  final String overview;
}

class TraktCalendarEntry {
  const TraktCalendarEntry({required this.episode, this.progress});

  final TraktEpisode episode;
  final TraktShowProgress? progress;

  bool get isNextEpisode => progress?.nextEpisode?.matches(episode) ?? false;
  bool get isCaughtUp => progress?.caughtUp ?? false;
  bool get isUpcoming => episode.firstAired.isAfter(DateTime.now());
  bool get isWatched =>
      progress?.watchedEpisodes?.contains(
        '${episode.season}:${episode.number}',
      ) ??
      false;
}

class TraktTrackedShow {
  const TraktTrackedShow({
    required this.tmdbId,
    required this.traktId,
    required this.title,
    this.year,
    this.tvdbId,
  });

  final int tmdbId;
  final int? traktId;
  final String title;
  final int? year;
  final int? tvdbId;
}

class _TimedCalendarValue {
  const _TimedCalendarValue(this.value, this.createdAt);

  final List<TraktEpisode> value;
  final DateTime createdAt;
}

class _TimedProgressValue {
  const _TimedProgressValue(this.value, this.createdAt);

  final TraktShowProgress value;
  final DateTime createdAt;
}

class _TimedProgressMapValue {
  const _TimedProgressMapValue(this.value, this.createdAt);

  final Map<int, TraktShowProgress> value;
  final DateTime createdAt;
}

class TraktDeviceCode {
  const TraktDeviceCode(
    this.code,
    this.userCode,
    this.url,
    this.interval,
    this.expiresIn,
  );
  final String code;
  final String userCode;
  final String url;
  final Duration interval;
  final Duration expiresIn;
}

class TraktService extends ChangeNotifier {
  TraktService(this.defaults, {http.Client? client})
    : _client =
          client ??
          CoveNetworkSecurity.createClient(service: CoveNetworkService.trakt);

  static const _apiBase = 'https://api.trakt.tv';
  static const _authBase = 'https://auth.trakt.tv';
  static const traktCallbackScheme = 'coveplayer';
  static const traktRedirectUri = 'coveplayer://oauth/trakt';
  static const _accountKey = 'trakt_account';
  static const _followsKey = 'trakt_follows';
  static const _syncKey = 'trakt_sync_enabled';
  static const _playbackSyncKey = 'trakt_playback_sync_enabled';
  static const _watchedThresholdKey = 'trakt_watched_threshold_percent';
  static const _pendingKey = 'trakt_pending_history';

  final CoveAppConfig defaults;
  final credentials = ServiceCredentials('trakt');
  CoveAppConfig get config => credentials.active
      ? CoveAppConfig(traktClientId: credentials.id, traktClientSecret: credentials.secret)
      : defaults;

  Future<void> changeApplication(String id, String secret, bool active) async {
    await load();
    if (active && (id.isEmpty || secret.isEmpty)) {
      throw const FormatException('请完整填写应用凭据');
    }
    if (credentials.active != active ||
        active && (credentials.id != id || credentials.secret != secret)) {
      await disconnect();
    }
    await credentials.save(id, secret, active);
    notifyListeners();
  }
  final http.Client _client;
  static const _dataCacheDuration = Duration(minutes: 15);
  Future<void>? _loading;
  Future<void>? _refreshing;
  Future<void> _historyOperation = Future<void>.value();
  Future<void> _playbackOperation = Future<void>.value();
  final Map<String, _TimedCalendarValue> _calendarCache = {};
  final Map<int, _TimedProgressValue> _progressCache = {};
  final Map<int, Future<TraktShowProgress>> _progressRequests = {};
  final Map<String, TraktLocalizedText?> _translationCache = {};
  _TimedProgressMapValue? _progressBatchCache;
  List<TraktTrackedShow>? _trackedShowsCache;
  DateTime? _trackedShowsCachedAt;
  final Map<String, (List<TraktTrackedShow>, DateTime)> _publicShowsCache = {};
  Map<String, dynamic>? _account;
  Map<int, String> _follows = {};
  List<Map<String, dynamic>> _pending = [];
  bool _syncEnabled = false;
  bool _playbackSyncEnabled = false;
  int _watchedThresholdPercent = 80;
  String? syncError;

  bool get connected => _account != null;
  bool get syncEnabled => _syncEnabled;
  bool get playbackSyncEnabled => _playbackSyncEnabled;
  int get watchedThresholdPercent => _watchedThresholdPercent;
  int get pendingCount => _pending.length;
  bool follows(int id) => _follows.containsKey(id);
  Map<int, String> get followedShows => Map.unmodifiable(_follows);

  Future<Map<String, Object?>> exportBackupJson() async {
    await load();
    if (_refreshing != null) await _refreshing;
    await _historyOperation.catchError((Object _) {});
    await _playbackOperation.catchError((Object _) {});
    if (_refreshing != null) await _refreshing;
    return {
      'account': _account == null ? null : Map<String, dynamic>.of(_account!),
      'follows': {
        for (final entry in _follows.entries) '${entry.key}': entry.value,
      },
      'pending': _pending
          .map((entry) => Map<String, dynamic>.of(entry))
          .toList(),
      'syncEnabled': _syncEnabled,
      'playbackSyncEnabled': _playbackSyncEnabled,
      'watchedThreshold': _watchedThresholdPercent,
    };
  }

  static void validateBackupJson(Map<String, dynamic> value) {
    if (value.length != 6 ||
        value.keys.toSet().difference(const {
          'account',
          'follows',
          'pending',
          'syncEnabled',
          'playbackSyncEnabled',
          'watchedThreshold',
        }).isNotEmpty ||
        value['follows'] is! Map ||
        value['pending'] is! List ||
        value['syncEnabled'] is! bool ||
        value['playbackSyncEnabled'] is! bool ||
        value['watchedThreshold'] is! int) {
      throw const FormatException('Trakt 备份格式无效');
    }
    final account = value['account'];
    if (account != null &&
        (account is! Map ||
            account.length != 3 ||
            account['access_token'] is! String ||
            account['refresh_token'] is! String ||
            account['expires_at'] is! String ||
            (account['access_token'] as String).isEmpty ||
            (account['refresh_token'] as String).isEmpty ||
            (account['access_token'] as String).length > 4096 ||
            (account['refresh_token'] as String).length > 4096 ||
            DateTime.tryParse(account['expires_at'] as String) == null)) {
      throw const FormatException('Trakt 备份格式无效');
    }
    final follows = value['follows'] as Map;
    final pending = value['pending'] as List;
    if (follows.length > 1000 ||
        follows.entries.any(
          (entry) =>
              entry.key is! String ||
              (int.tryParse(entry.key as String) ?? 0) <= 0 ||
              entry.value is! String ||
              (entry.value as String).length > 256,
        ) ||
        pending.length > 500 ||
        pending.any(
          (item) =>
              item is! Map ||
              item.length != 5 ||
              item['tmdb'] is! int ||
              item['episode_tmdb'] != null && item['episode_tmdb'] is! int ||
              item['season'] is! int ||
              item['episode'] is! int ||
              item['title'] is! String ||
              (item['title'] as String).length > 256,
        ) ||
        (value['watchedThreshold'] as int) < 50 ||
        (value['watchedThreshold'] as int) > 100 ||
        account == null &&
            (value['syncEnabled'] == true ||
                value['playbackSyncEnabled'] == true ||
                pending.isNotEmpty)) {
      throw const FormatException('Trakt 备份格式无效');
    }
  }

  Future<void> restoreBackupJson(Map<String, dynamic> value) async {
    validateBackupJson(value);
    await load();
    if (_refreshing != null) await _refreshing;
    await _historyOperation.catchError((Object _) {});
    await _playbackOperation.catchError((Object _) {});
    if (_refreshing != null) await _refreshing;
    final account = value['account'];
    if (account == null) {
      await coveSecureStorage.delete(key: _accountKey);
    } else {
      await coveSecureStorage.write(
        key: _accountKey,
        value: jsonEncode(account),
      );
    }
    await coveSecureStorage.write(
      key: _followsKey,
      value: jsonEncode(value['follows']),
    );
    await coveSecureStorage.write(
      key: _pendingKey,
      value: jsonEncode(value['pending']),
    );
    await coveSecureStorage.write(
      key: _syncKey,
      value: '${value['syncEnabled']}',
    );
    await coveSecureStorage.write(
      key: _playbackSyncKey,
      value: '${value['playbackSyncEnabled']}',
    );
    await coveSecureStorage.write(
      key: _watchedThresholdKey,
      value: '${value['watchedThreshold']}',
    );
    _account = account == null
        ? null
        : Map<String, dynamic>.from(account as Map);
    _follows = (value['follows'] as Map).map(
      (key, item) => MapEntry(int.parse(key as String), item as String),
    );
    _pending = (value['pending'] as List)
        .map((item) => Map<String, dynamic>.from(item as Map))
        .toList();
    _syncEnabled = value['syncEnabled'] as bool;
    _playbackSyncEnabled = value['playbackSyncEnabled'] as bool;
    _watchedThresholdPercent = value['watchedThreshold'] as int;
    _calendarCache.clear();
    _progressCache.clear();
    _progressBatchCache = null;
    _trackedShowsCache = null;
    syncError = null;
    notifyListeners();
  }

  void reportSyncError(Object error) {
    syncError = error.toString();
    notifyListeners();
  }

  Future<void> load() => _loading ??= _restore().catchError((Object error) {
    _loading = null;
    throw error;
  });

  Future<void> _restore() async {
    await credentials.load();
    final values = await Future.wait([
      coveSecureStorage.read(key: _accountKey),
      coveSecureStorage.read(key: _followsKey),
      coveSecureStorage.read(key: _syncKey),
      coveSecureStorage.read(key: _pendingKey),
      coveSecureStorage.read(key: _watchedThresholdKey),
      coveSecureStorage.read(key: _playbackSyncKey),
    ]);
    _account = values[0] == null
        ? null
        : jsonDecode(values[0]!) as Map<String, dynamic>;
    _follows = values[1] == null
        ? {}
        : (jsonDecode(values[1]!) as Map<String, dynamic>).map(
            (key, value) => MapEntry(int.parse(key), value as String),
          );
    _syncEnabled = values[2] == 'true' && _account != null;
    _playbackSyncEnabled = values[5] == 'true' && _account != null;
    _pending = values[3] == null
        ? []
        : (jsonDecode(values[3]!) as List<dynamic>)
              .cast<Map<String, dynamic>>();
    final watchedThreshold = int.tryParse(values[4] ?? '');
    _watchedThresholdPercent =
        watchedThreshold != null &&
            watchedThreshold >= 50 &&
            watchedThreshold <= 100
        ? watchedThreshold
        : 80;
    notifyListeners();
  }

  Future<void> setFollow(int id, String title, bool value) async {
    await load();
    final next = Map<int, String>.of(_follows);
    if (value) {
      next[id] = title;
    } else {
      next.remove(id);
    }
    await coveSecureStorage.write(
      key: _followsKey,
      value: jsonEncode(next.map((key, value) => MapEntry('$key', value))),
    );
    _follows = next;
    notifyListeners();
  }

  Future<void> setSyncEnabled(bool value) async {
    await load();
    if (value && !connected) throw StateError('请先连接 Trakt');
    await coveSecureStorage.write(key: _syncKey, value: '$value');
    _syncEnabled = value;
    notifyListeners();
    if (value) unawaited(retryPending());
  }

  Future<void> setPlaybackSyncEnabled(bool value) async {
    await load();
    if (value && !connected) throw StateError('请先连接 Trakt');
    await coveSecureStorage.write(key: _playbackSyncKey, value: '$value');
    _playbackSyncEnabled = value;
    notifyListeners();
  }

  Map<String, Object> _traktMediaIds({int? tmdb, String? imdb, int? tvdb}) {
    final cleanImdb = imdb?.trim();
    return {
      if (tmdb != null && tmdb > 0) 'tmdb': tmdb,
      if (cleanImdb != null && cleanImdb.isNotEmpty) 'imdb': cleanImdb,
      if (tvdb != null && tvdb > 0) 'tvdb': tvdb,
    };
  }

  Future<void> scrobblePlayback({
    required bool playing,
    required double progress,
    int? movieTmdbId,
    String? movieImdbId,
    int? episodeTmdbId,
    String? episodeImdbId,
    int? episodeTvdbId,
    int? showTmdbId,
    String? showImdbId,
    int? showTvdbId,
    int? season,
    int? episode,
    bool stop = false,
  }) async {
    await load();
    if (!_playbackSyncEnabled || !connected) return;
    final movieIds = _traktMediaIds(tmdb: movieTmdbId, imdb: movieImdbId);
    final episodeIds = _traktMediaIds(
      tmdb: episodeTmdbId,
      imdb: episodeImdbId,
      tvdb: episodeTvdbId,
    );
    final showIds = _traktMediaIds(
      tmdb: showTmdbId,
      imdb: showImdbId,
      tvdb: showTvdbId,
    );
    if (movieIds.isEmpty &&
        episodeIds.isEmpty &&
        (showIds.isEmpty || season == null || episode == null)) {
      throw ArgumentError('Trakt 播放进度缺少媒体匹配信息');
    }
    final isMovie = movieIds.isNotEmpty;
    final body = <String, Object?>{
      if (isMovie) 'movie': {'ids': movieIds},
      if (!isMovie && showIds.isNotEmpty) 'show': {'ids': showIds},
      if (!isMovie)
        'episode': {
          if (episodeIds.isNotEmpty) 'ids': episodeIds,
          if (episodeIds.isEmpty) 'season': season,
          if (episodeIds.isEmpty) 'number': episode,
        },
      'progress': progress.clamp(0.0, 100.0),
    };
    final action = stop ? 'stop' : (playing ? 'start' : 'pause');
    _playbackOperation = _playbackOperation
        .catchError((Object _) {})
        .then((_) => _sendPlaybackScrobble(action, body));
    await _playbackOperation;
  }

  Future<void> _sendPlaybackScrobble(
    String action,
    Map<String, Object?> body,
  ) async {
    if (!_playbackSyncEnabled || !connected) return;
    final response = await _client
        .post(
          Uri.parse('$_apiBase/scrobble/$action'),
          headers: _headers(token: await _accessToken()),
          body: jsonEncode(body),
        )
        .timeout(const Duration(seconds: 15));
    _check(response);
    final result = jsonDecode(response.body) as Map<String, dynamic>;
    if (result['action'] != action && result['action'] != 'scrobble') {
      throw StateError('Trakt 未接受播放进度');
    }
    if (syncError != null) {
      syncError = null;
      notifyListeners();
    }
  }

  Future<void> setWatchedThresholdPercent(int value) async {
    if (value < 50 || value > 100 || _watchedThresholdPercent == value) return;
    await coveSecureStorage.write(key: _watchedThresholdKey, value: '$value');
    _watchedThresholdPercent = value;
    notifyListeners();
  }

  Future<void> disconnect() async {
    await load();
    await _historyOperation.catchError((Object _) {});
    await _playbackOperation.catchError((Object _) {});
    await _refreshing;
    await Future.wait([
      coveSecureStorage.delete(key: _accountKey),
      coveSecureStorage.delete(key: _syncKey),
      coveSecureStorage.delete(key: _playbackSyncKey),
      coveSecureStorage.delete(key: _pendingKey),
    ]);
    _account = null;
    _syncEnabled = false;
    _playbackSyncEnabled = false;
    _pending = [];
    _calendarCache.clear();
    _progressCache.clear();
    _progressBatchCache = null;
    _trackedShowsCache = null;
    syncError = null;
    notifyListeners();
  }

  Map<String, String> _headers({String? token}) => {
    'Content-Type': 'application/json',
    'trakt-api-version': '2',
    'trakt-api-key': config.traktClientId,
    if (token != null) 'Authorization': 'Bearer $token',
  };

  Future<http.Response> _postOAuth(String path, Object body) => _client
      .post(
        Uri.parse('$_authBase$path'),
        headers: _headers(),
        body: jsonEncode(body),
      )
      .timeout(const Duration(seconds: 15));

  Future<TraktDeviceCode> requestDeviceCode() async {
    await load();
    if (!config.hasTraktCredentials) throw StateError('当前构建未配置 Trakt 授权');
    final response = await _postOAuth('/oauth/device/code', {
      'client_id': config.traktClientId,
    });
    _check(response);
    final data = jsonDecode(response.body) as Map<String, dynamic>;
    return TraktDeviceCode(
      data['device_code'] as String,
      data['user_code'] as String,
      data['verification_url'] as String,
      Duration(seconds: data['interval'] as int),
      Duration(seconds: data['expires_in'] as int),
    );
  }

  // 返回 false 表示仍在等待用户授权。
  Future<bool> pollDeviceCode(String code) async {
    final response = await _postOAuth('/oauth/device/token', {
      'code': code,
      'client_id': config.traktClientId,
      'client_secret': config.traktClientSecret,
    });
    if (response.statusCode == 400) return false;
    _check(response);
    await _saveAccount(jsonDecode(response.body) as Map<String, dynamic>);
    return true;
  }

  Future<void> _saveAccount(Map<String, dynamic> token) async {
    final expiry = DateTime.fromMillisecondsSinceEpoch(
      ((token['created_at'] as int? ??
                  DateTime.now().millisecondsSinceEpoch ~/ 1000) +
              (token['expires_in'] as int)) *
          1000,
    );
    final account = {
      'access_token': token['access_token'],
      'refresh_token': token['refresh_token'],
      'expires_at': expiry.toIso8601String(),
    };
    await coveSecureStorage.write(key: _accountKey, value: jsonEncode(account));
    if (_account == null) _trackedShowsCache = null;
    _account = account;
    notifyListeners();
  }

  Future<String> _accessToken({bool forceRefresh = false}) async {
    await load();
    if (_account == null) throw StateError('请先连接 Trakt');
    final expiry = DateTime.parse(_account!['expires_at'] as String);
    if (!forceRefresh &&
        DateTime.now().isBefore(expiry.subtract(const Duration(minutes: 2)))) {
      return _account!['access_token'] as String;
    }
    await (_refreshing ??= _refreshToken().whenComplete(
      () => _refreshing = null,
    ));
    return _account!['access_token'] as String;
  }

  Future<void> _refreshToken() async {
    Object? lastError;
    for (var attempt = 0; attempt < 3; attempt++) {
      try {
        final response = await _postOAuth('/oauth/token', {
          'refresh_token': _account!['refresh_token'],
          'client_id': config.traktClientId,
          'client_secret': config.traktClientSecret,
          'redirect_uri': traktRedirectUri,
          'grant_type': 'refresh_token',
        });
        _check(response);
        await _saveAccount(jsonDecode(response.body) as Map<String, dynamic>);
        return;
      } on TraktRequestException catch (error) {
        lastError = error;
        // invalid_grant means the refresh token is genuinely revoked. Other
        // transient errors keep the account and can be retried later.
        if (error.isInvalidGrant ||
            (error.statusCode >= 400 &&
                error.statusCode < 500 &&
                !error.isRateLimited &&
                error.statusCode != 408)) {
          rethrow;
        }
        final delay =
            error.retryAfter ?? Duration(milliseconds: 300 * (1 << attempt));
        await Future<void>.delayed(
          delay > const Duration(seconds: 3)
              ? const Duration(seconds: 3)
              : delay,
        );
      } on TimeoutException catch (error) {
        lastError = error;
        await Future<void>.delayed(
          Duration(milliseconds: 300 * (1 << attempt)),
        );
      }
    }
    Error.throwWithStackTrace(
      lastError ?? StateError('Trakt 刷新失败'),
      StackTrace.current,
    );
  }

  Future<void> exchangeAuthorizationCode({
    required String code,
    required String codeVerifier,
  }) async {
    await load();
    if (!config.hasTraktCredentials) {
      throw StateError('当前构建未配置 Trakt 授权');
    }
    final response = await _postOAuth('/oauth/token', {
      'code': code,
      'code_verifier': codeVerifier,
      'client_id': config.traktClientId,
      'client_secret': config.traktClientSecret,
      'redirect_uri': traktRedirectUri,
      'grant_type': 'authorization_code',
    });
    _check(response);
    await _saveAccount(jsonDecode(response.body) as Map<String, dynamic>);
  }

  Future<List<TraktEpisode>> calendar(
    DateTime start, {
    bool mine = false,
    int days = 7,
    bool forceRefresh = false,
  }) async {
    if (config.traktClientId.isEmpty) {
      throw StateError('当前构建未配置 Trakt 客户端');
    }
    final requestedDays = days.clamp(1, 33);
    final date =
        '${start.year.toString().padLeft(4, '0')}-${start.month.toString().padLeft(2, '0')}-${start.day.toString().padLeft(2, '0')}';
    final cacheKey = '${mine ? 'my' : 'all'}:$date:$requestedDays';
    final cached = _calendarCache[cacheKey];
    if (!forceRefresh &&
        cached != null &&
        DateTime.now().difference(cached.createdAt) < _dataCacheDuration) {
      return cached.value;
    }
    final uri = Uri.parse(
      '$_apiBase/calendars/${mine ? 'my' : 'all'}/shows/$date/$requestedDays',
    ).replace(queryParameters: const {'extended': 'full'});
    final response = mine
        ? await _authorizedGet(uri, timeout: const Duration(seconds: 20))
        : await _client
              .get(uri, headers: _headers())
              .timeout(const Duration(seconds: 20));
    _check(response);
    final episodes =
        (jsonDecode(response.body) as List<dynamic>)
            .map((item) => TraktEpisode.fromJson(item as Map<String, dynamic>))
            .where((item) => item.showTitle.isNotEmpty)
            .toList()
          ..sort((a, b) => a.firstAired.compareTo(b.firstAired));
    final result = mine ? episodes : episodes.take(200).toList(growable: false);
    final value = List<TraktEpisode>.unmodifiable(result);
    _calendarCache[cacheKey] = _TimedCalendarValue(value, DateTime.now());
    return value;
  }

  Future<List<TraktTrackedShow>> trackedShows({
    bool forceRefresh = false,
  }) async {
    await load();
    if (!connected) throw StateError('请先连接 Trakt');
    final cached = _trackedShowsCache;
    if (!forceRefresh &&
        cached != null &&
        _trackedShowsCachedAt != null &&
        DateTime.now().difference(_trackedShowsCachedAt!) <
            _dataCacheDuration) {
      return cached;
    }
    final result = await _loadTrackedShows(const [
      '/sync/watchlist/shows',
      '/sync/watched/shows',
    ], authorized: true);
    _trackedShowsCache = result;
    _trackedShowsCachedAt = DateTime.now();
    return result;
  }

  Future<List<TraktTrackedShow>> publicTrackedShows(
    String username, {
    bool forceRefresh = false,
  }) async {
    final name = username.trim();
    if (name.isEmpty || name.length > 64 || name.contains('/')) {
      throw const FormatException('Trakt 用户名无效');
    }
    final cached = _publicShowsCache[name];
    if (!forceRefresh &&
        cached != null &&
        DateTime.now().difference(cached.$2) < _dataCacheDuration) {
      return cached.$1;
    }
    final userPath = '/users/${Uri.encodeComponent(name)}';
    final result = await _loadTrackedShows([
      '$userPath/watchlist/shows',
      '$userPath/watched/shows',
    ], authorized: false);
    _publicShowsCache[name] = (result, DateTime.now());
    return result;
  }

  Future<List<TraktTrackedShow>> _loadTrackedShows(
    List<String> paths, {
    required bool authorized,
  }) async {
    final shows = <int, TraktTrackedShow>{};
    for (final path in paths) {
      var page = 1;
      while (true) {
        final uri = Uri.parse('$_apiBase$path').replace(
          queryParameters: {
            'extended': 'full',
            'page': '$page',
            'limit': '100',
          },
        );
        final response = authorized
            ? await _authorizedGet(uri)
            : await _client
                  .get(uri, headers: _headers())
                  .timeout(const Duration(seconds: 15));
        _check(response);
        final decoded = jsonDecode(response.body);
        if (decoded is! List) throw const FormatException('Trakt 追剧列表无效');
        for (final item in decoded) {
          if (item is! Map || item['show'] is! Map) continue;
          final show = item['show'] as Map;
          final ids = show['ids'];
          if (ids is! Map) continue;
          final tmdbId = (ids['tmdb'] as num?)?.toInt();
          final title = show['title'];
          if (tmdbId == null ||
              tmdbId <= 0 ||
              title is! String ||
              title.isEmpty) {
            continue;
          }
          shows[tmdbId] = TraktTrackedShow(
            tmdbId: tmdbId,
            traktId: (ids['trakt'] as num?)?.toInt(),
            title: title,
            year: (show['year'] as num?)?.toInt(),
            tvdbId: (ids['tvdb'] as num?)?.toInt(),
          );
        }
        final pageCount = int.tryParse(
          response.headers['x-pagination-page-count'] ?? '1',
        );
        if (pageCount == null || pageCount < page || pageCount > 1000) {
          throw const FormatException('Trakt 追剧分页无效');
        }
        if (page >= pageCount) break;
        page++;
      }
    }
    return List<TraktTrackedShow>.unmodifiable(shows.values);
  }

  Future<Map<int, TraktShowProgress>> watchedProgress({
    bool forceRefresh = false,
  }) async {
    await load();
    if (!connected) throw StateError('请先连接 Trakt');
    return _batchProgress(forceRefresh: forceRefresh);
  }

  Future<TraktLocalizedText?> localizedShow(
    int showTraktId, {
    required String language,
    required String country,
  }) async {
    final cacheKey = '$showTraktId:$language:$country';
    if (_translationCache.containsKey(cacheKey)) {
      return _translationCache[cacheKey];
    }
    final uri = Uri.parse(
      '$_apiBase/shows/$showTraktId/translations/$language',
    );
    final response = await _client
        .get(uri, headers: _headers())
        .timeout(const Duration(seconds: 15));
    _check(response);
    final decoded = jsonDecode(response.body);
    if (decoded is! List) return null;
    final translations = decoded.whereType<Map>().toList(growable: false);
    Map? preferred;
    for (final translation in translations) {
      if (translation['country']?.toString().toLowerCase() == country) {
        preferred = translation;
        break;
      }
    }
    preferred ??= translations.firstOrNull;
    if (preferred == null) {
      _translationCache[cacheKey] = null;
      return null;
    }
    final value = TraktLocalizedText(
      title: (preferred['title'] as String?)?.trim() ?? '',
      overview: (preferred['overview'] as String?)?.trim() ?? '',
    );
    final result = value.title.isEmpty && value.overview.isEmpty ? null : value;
    _translationCache[cacheKey] = result;
    return result;
  }

  Future<List<TraktCalendarEntry>> calendarEntries(
    DateTime start, {
    bool mine = false,
    int days = 7,
    bool forceRefresh = false,
    DateTime? watchedDate,
  }) async {
    final episodes = await calendar(
      start,
      mine: mine,
      days: days,
      forceRefresh: forceRefresh,
    );
    if (!mine || episodes.isEmpty) {
      return episodes
          .map((episode) => TraktCalendarEntry(episode: episode))
          .toList(growable: false);
    }

    final showIds = episodes
        .map((episode) => episode.showTraktId)
        .whereType<int>()
        .toSet()
        .take(24)
        .toList(growable: false);
    final progressByShow = <int, TraktShowProgress>{};
    try {
      progressByShow.addAll(await _batchProgress(forceRefresh: forceRefresh));
    } on Object {
      // 批量接口不可用时仅回退到缺失剧集，保证日历仍能展示播出信息。
      await Future.wait(
        showIds.map((showId) async {
          try {
            progressByShow[showId] = await _showProgress(
              showId,
              forceRefresh: forceRefresh,
            );
          } on Object {
            // 单个剧集进度不可用时，保留原始播出信息。
          }
        }),
      );
    }
    if (watchedDate != null) {
      final detailedIds = episodes
          .where(
            (episode) =>
                episode.firstAired.year == watchedDate.year &&
                episode.firstAired.month == watchedDate.month &&
                episode.firstAired.day == watchedDate.day,
          )
          .map((episode) => episode.showTraktId)
          .whereType<int>()
          .toSet()
          .toList(growable: false);
      var next = 0;
      Future<void> loadNext() async {
        while (next < detailedIds.length) {
          final id = detailedIds[next++];
          progressByShow[id] = await _showProgress(
            id,
            forceRefresh: forceRefresh,
            requireEpisodes: true,
          );
        }
      }

      await Future.wait(
        List.generate(detailedIds.length.clamp(0, 4), (_) => loadNext()),
      );
    }
    return episodes
        .map(
          (episode) => TraktCalendarEntry(
            episode: episode,
            progress: episode.showTraktId == null
                ? null
                : progressByShow[episode.showTraktId],
          ),
        )
        .toList(growable: false);
  }

  Future<TraktShowProgress> _showProgress(
    int showTraktId, {
    bool forceRefresh = false,
    bool requireEpisodes = false,
  }) async {
    final cached = _progressCache[showTraktId];
    if (!forceRefresh &&
        cached != null &&
        (!requireEpisodes || cached.value.watchedEpisodes != null) &&
        DateTime.now().difference(cached.createdAt) < _dataCacheDuration) {
      return cached.value;
    }
    final existing = _progressRequests[showTraktId];
    if (existing != null && !forceRefresh) return existing;
    final request = _loadShowProgress(showTraktId);
    _progressRequests[showTraktId] = request;
    try {
      final progress = await request;
      if (requireEpisodes && progress.watchedEpisodes == null) {
        throw const FormatException('Trakt 未返回分集观看状态');
      }
      _progressCache[showTraktId] = _TimedProgressValue(
        progress,
        DateTime.now(),
      );
      return progress;
    } finally {
      if (_progressRequests[showTraktId] == request) {
        _progressRequests.remove(showTraktId);
      }
    }
  }

  Future<TraktShowProgress> _loadShowProgress(int showTraktId) async {
    final uri = Uri.parse('$_apiBase/shows/$showTraktId/progress/watched')
        .replace(
          queryParameters: const {
            'hidden': 'false',
            'specials': 'false',
            'extended': 'full',
          },
        );
    final response = await _authorizedGet(uri);
    _check(response);
    return TraktShowProgress.fromJson(
      jsonDecode(response.body) as Map<String, dynamic>,
    );
  }

  Future<Map<int, TraktShowProgress>> _batchProgress({
    bool forceRefresh = false,
  }) async {
    final cached = _progressBatchCache;
    if (!forceRefresh &&
        cached != null &&
        DateTime.now().difference(cached.createdAt) < _dataCacheDuration) {
      return cached.value;
    }
    final uri = Uri.parse('$_apiBase/sync/progress/watched')
        .replace(queryParameters: const {'extended': 'full'});
    final response = await _authorizedGet(uri);
    _check(response);
    final decoded = jsonDecode(response.body);
    if (decoded is! List) {
      throw FormatException('Trakt 批量进度响应无效');
    }
    final progress = <int, TraktShowProgress>{};
    for (final value in decoded) {
      if (value is! Map) continue;
      final json = Map<String, dynamic>.from(value);
      final show = json['show'];
      final ids = show is Map ? show['ids'] : null;
      final traktId = ids is Map ? (ids['trakt'] as num?)?.toInt() : null;
      final data = json['progress'];
      if (traktId == null || data is! Map) continue;
      final item = TraktShowProgress.fromJson(Map<String, dynamic>.from(data));
      progress[traktId] = item;
      _progressCache[traktId] = _TimedProgressValue(item, DateTime.now());
    }
    final result = Map<int, TraktShowProgress>.unmodifiable(progress);
    _progressBatchCache = _TimedProgressMapValue(result, DateTime.now());
    return result;
  }

  Future<http.Response> _authorizedGet(
    Uri uri, {
    Duration timeout = const Duration(seconds: 15),
  }) async {
    var token = await _accessToken();
    var response = await _client
        .get(uri, headers: _headers(token: token))
        .timeout(timeout);
    if (response.statusCode != 401) return response;

    // A concurrent request may already have refreshed the single-use token.
    // Reuse the new value when possible; otherwise refresh once and retry.
    final current = _account?['access_token'] as String?;
    if (current == null || current == token) {
      token = await _accessToken(forceRefresh: true);
    } else {
      token = current;
    }
    response = await _client
        .get(uri, headers: _headers(token: token))
        .timeout(timeout);
    return response;
  }

  Future<void> recordWatched({
    required int showTmdbId,
    int? episodeTmdbId,
    required int season,
    required int episode,
    required String title,
  }) async {
    await load();
    if (!_syncEnabled || !connected) return;
    final entry = <String, dynamic>{
      'tmdb': showTmdbId,
      'episode_tmdb': episodeTmdbId,
      'season': season,
      'episode': episode,
      'title': title,
    };
    // 同一播放会话的完成事件可能来自多个内核回调；待处理队列同时承担去重。
    _historyOperation = _historyOperation.catchError((Object _) {}).then((
      _,
    ) async {
      if (!_syncEnabled || !connected) return;
      if (_pending.any(
        (item) =>
            item['tmdb'] == showTmdbId &&
            item['season'] == season &&
            item['episode'] == episode,
      )) {
        return;
      }
      _pending.add(entry);
      await _persistPending();
      await _flushPending();
    });
    await _historyOperation;
  }

  Future<void> retryPending() async {
    await load();
    _historyOperation = _historyOperation
        .catchError((Object _) {})
        .then((_) => _flushPending());
    await _historyOperation;
  }

  Future<void> _persistPending() async {
    await coveSecureStorage.write(
      key: _pendingKey,
      value: jsonEncode(_pending),
    );
    notifyListeners();
  }

  Future<void> _flushPending() async {
    if (!_syncEnabled || !connected) return;
    try {
      await _playbackOperation.catchError((Object _) {});
      while (_pending.isNotEmpty) {
        final entry = _pending.first;
        final episodeId = entry['episode_tmdb'] as int?;
        final response = await _client
            .post(
              Uri.parse(
                episodeId == null
                    ? '$_apiBase/sync/history'
                    : '$_apiBase/scrobble/stop',
              ),
              headers: _headers(token: await _accessToken()),
              body: jsonEncode(
                episodeId == null
                    ? {
                        'shows': [
                          {
                            'ids': {'tmdb': entry['tmdb']},
                            'seasons': [
                              {
                                'number': entry['season'],
                                'episodes': [
                                  {'number': entry['episode']},
                                ],
                              },
                            ],
                          },
                        ],
                      }
                    : {
                        'episode': {
                          'ids': {'tmdb': episodeId},
                        },
                        'progress': 100,
                      },
              ),
            )
            .timeout(const Duration(seconds: 15));
        _check(response);
        final result = jsonDecode(response.body) as Map<String, dynamic>;
        final recorded = episodeId == null
            ? ((result['added'] as Map<String, dynamic>)['episodes'] as int? ??
                      0) >
                  0
            : result['action'] == 'scrobble';
        if (!recorded) {
          throw StateError('Trakt 未匹配到 ${entry['title']} 的剧集');
        }
        _pending.removeAt(0);
        await _persistPending();
      }
      syncError = null;
    } on Object catch (error) {
      syncError = error.toString();
      notifyListeners();
    }
  }

  void _check(http.Response response) {
    if (response.statusCode < 200 || response.statusCode >= 300) {
      String? detail;
      String? errorCode;
      try {
        final body = jsonDecode(response.body);
        if (body is Map<String, dynamic>) {
          errorCode = body['error'] as String?;
          final value =
              body['error_description'] ?? body['message'] ?? body['error'];
          if (value is String && value.trim().isNotEmpty) detail = value.trim();
        }
      } on FormatException {
        // Trakt 返回非 JSON 时保留仅包含状态码的错误。
      }
      Duration? retryAfter;
      final header = response.headers['retry-after'];
      final seconds = int.tryParse(header ?? '');
      if (seconds != null && seconds > 0) {
        retryAfter = Duration(seconds: seconds.clamp(1, 3));
      }
      throw TraktRequestException(
        response.statusCode,
        'Trakt 请求失败 (HTTP ${response.statusCode})${detail == null ? '' : ': $detail'}',
        errorCode: errorCode,
        retryAfter: retryAfter,
      );
    }
  }

  @override
  void dispose() {
    _client.close();
    super.dispose();
  }
}
