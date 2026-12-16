import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../config/cove_app_config.dart';
import '../storage/service_credentials.dart';
import '../network/cove_http_client.dart';
import '../storage/cove_secure_storage.dart';

class SimklException implements Exception {
  const SimklException(this.message);

  final String message;

  @override
  String toString() => message;
}

class SimklPlaybackRecord {
  const SimklPlaybackRecord({
    required this.progress,
    this.season,
    this.episode,
    this.sameEpisode = true,
    this.episodeUncertain = false,
  });

  final double progress;
  final int? season;
  final int? episode;
  final bool sameEpisode;
  final bool episodeUncertain;
}

class SimklService extends ChangeNotifier {
  SimklService(this.defaults);

  static const callbackScheme = 'coveplayer';
  static const redirectUri = 'coveplayer://oauth/simkl';
  static const _accountKey = 'simkl_account_v2';
  static const _syncKey = 'simkl_playback_sync_enabled';
  static const _appVersion = String.fromEnvironment(
    'COVE_BUILD_VERSION',
    defaultValue: '0.1.0',
  );

  final CoveAppConfig defaults;
  final credentials = ServiceCredentials('simkl');
  CoveAppConfig get config => credentials.active
      ? CoveAppConfig(simklClientId: credentials.id)
      : defaults;

  Future<void> changeApplication(String id, String secret, bool active) async {
    await load();
    if (active && (id.isEmpty)) {
      throw const FormatException('请完整填写应用凭据');
    }
    if (credentials.active != active ||
        active && (credentials.id != id || credentials.secret != secret)) {
      await disconnect();
    }
    await credentials.save(id, secret, active);
    _notify();
  }
  final _client = CoveNetworkSecurity.createClient(
    service: CoveNetworkService.simkl,
  );
  Future<void>? _loading;
  Future<void> _operation = Future<void>.value();
  Map<String, dynamic>? _account;
  bool _playbackSyncEnabled = false;
  int _playbackSyncRevision = 0;
  List<String?>? _playbackActivities;
  List<dynamic>? _playbackSessions;
  bool _disposed = false;
  String? syncError;

  bool get connected =>
      _account != null && _account!['client_id'] == config.simklClientId;
  bool get hasWriteScope =>
      connected &&
      (_account!['scope'] as String).split(' ').contains('media:write');
  bool get playbackSyncEnabled =>
      connected && hasWriteScope && _playbackSyncEnabled;
  int get playbackSyncRevision => _playbackSyncRevision;

  Future<void> load() => _loading ??= _load().catchError((Object error) {
    _loading = null;
    throw error;
  });

  Future<void> _load() async {
    await credentials.load();
    final values = await Future.wait([
      coveSecureStorage.read(key: _accountKey),
      coveSecureStorage.read(key: _syncKey),
    ]);
    final saved = values[0];
    if (saved != null) {
      try {
        final decoded = jsonDecode(saved);
        if (decoded is! Map ||
            decoded['client_id'] is! String ||
            decoded['access_token'] is! String ||
            decoded['refresh_token'] is! String ||
            decoded['scope'] is! String ||
            decoded['expires_at'] is! int) {
          throw const FormatException();
        }
        _account = Map<String, dynamic>.from(decoded);
      } on Object {
        throw const SimklException('无法读取本机 Simkl 授权信息');
      }
    }
    _playbackSyncEnabled = values[1] == 'true';
    _notify();
  }

  Future<void> exchangeAuthorizationCode({
    required String code,
    required String codeVerifier,
  }) async {
    await load();
    if (!config.hasSimklClientId) {
      throw const SimklException('当前构建未配置 Simkl 应用 ID');
    }
    await _serialize(() async {
      final response = await _postForm('/oauth2/token', {
        'grant_type': 'authorization_code',
        'client_id': config.simklClientId,
        'code': code,
        'redirect_uri': redirectUri,
        'code_verifier': codeVerifier,
      });
      await _saveToken(response);
      await coveSecureStorage.write(key: _syncKey, value: 'false');
      _playbackSyncEnabled = false;
      _playbackSyncRevision += 1;
      _clearPlaybackCache();
      syncError = null;
      _notify();
    });
  }

  Future<void> setPlaybackSyncEnabled(bool enabled) async {
    await load();
    await _serialize(() async {
      if (enabled && !hasWriteScope) {
        throw const SimklException('需要重新授权 Simkl 的媒体写入权限');
      }
      await coveSecureStorage.write(key: _syncKey, value: '$enabled');
      _playbackSyncEnabled = enabled;
      _playbackSyncRevision += 1;
      _clearPlaybackCache();
      if (!enabled) syncError = null;
      _notify();
    });
  }

  Future<void> disconnect() async {
    await load();
    await _serialize(() async {
      if (connected) {
        await _postForm('/oauth2/revoke', {
          'client_id': config.simklClientId,
          'token': _account!['refresh_token'] as String,
        });
      }
      await coveSecureStorage.delete(key: _accountKey);
      await coveSecureStorage.delete(key: _syncKey);
      _account = null;
      _playbackSyncEnabled = false;
      _playbackSyncRevision += 1;
      _clearPlaybackCache();
      syncError = null;
      _notify();
    });
  }

  Future<void> scrobble({
    required String action,
    required double progress,
    required Map<String, Object> media,
    required int syncRevision,
  }) async {
    await load();
    await _serialize(() async {
      if (!playbackSyncEnabled || syncRevision != _playbackSyncRevision) return;
      _clearPlaybackCache();
      final expiresAt = _account!['expires_at'] as int;
      if (DateTime.now().millisecondsSinceEpoch >= expiresAt - 60000) {
        await _refresh();
      }
      final uri = Uri.https('api.simkl.com', '/scrobble/$action', {
        'client_id': config.simklClientId,
        'app-name': 'coveplayer',
        'app-version': _appVersion,
      });
      final body = jsonEncode({
        ...media,
        'progress': double.parse(progress.clamp(0, 100).toStringAsFixed(2)),
      });
      Future<http.Response> send() => _request(
        () => _client.post(
          uri,
          headers: {
            'Authorization': 'Bearer ${_account!['access_token']}',
            'Content-Type': 'application/json',
            'User-Agent': 'CovePlayer/$_appVersion',
          },
          body: body,
        ),
      );
      var response = await send();
      if (response.statusCode == 401) {
        await _refresh();
        response = await send();
      }
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw SimklException('Simkl 同步失败（HTTP ${response.statusCode}）');
      }
      Object? decoded;
      try {
        decoded = jsonDecode(response.body);
      } on FormatException {
        throw const SimklException('Simkl 返回了无法识别的同步结果');
      }
      final result = decoded is Map ? decoded['action'] : null;
      final accepted = switch (action) {
        'start' => result == 'start',
        'pause' => result == 'pause',
        'stop' => result == 'pause' || result == 'scrobble',
        _ => false,
      };
      if (!accepted) {
        throw const SimklException('Simkl 未确认播放记录');
      }
      if (syncError != null) {
        syncError = null;
        _notify();
      }
    });
  }

  Future<SimklPlaybackRecord?> playbackProgress(
    Map<String, Object> media, {
    required int syncRevision,
  }) async {
    await load();
    return _serialize(() async {
      if (!playbackSyncEnabled || syncRevision != _playbackSyncRevision) {
        throw const SimklException('Simkl 连接或同步设置已变化');
      }
      if (!(_account!['scope'] as String).split(' ').contains('media:read')) {
        throw const SimklException('需要重新授权 Simkl 的媒体读取权限');
      }
      final activities = await _getJson('/sync/activities');
      if (activities is! Map) {
        throw const SimklException('Simkl 返回了无法识别的同步状态');
      }
      final timestamps = <String?>[];
      for (final domain in ['tv_shows', 'anime', 'movies']) {
        final block = activities[domain];
        if (block is! Map ||
            !block.containsKey('playback') ||
            (block['playback'] != null && block['playback'] is! String)) {
          throw const SimklException('Simkl 返回了无法识别的同步状态');
        }
        timestamps.add(block['playback'] as String?);
      }
      var sessions = _playbackSessions;
      if (sessions == null || !listEquals(timestamps, _playbackActivities)) {
        final response = await _getJson('/sync/playback');
        if (response is! List || response.length >= 10000) {
          throw const SimklException('Simkl 返回的暂停记录不完整');
        }
        sessions = response;
        _playbackSessions = sessions;
        _playbackActivities = timestamps;
      }

      final movie = media['movie'];
      final work = movie ?? media['show'];
      final ids = work is Map ? work['ids'] : null;
      final requestedEpisode = media['episode'];
      if (ids is! Map || (movie == null && requestedEpisode is! Map)) {
        throw const SimklException('无法识别需要同步的媒体');
      }
      final candidates = <Map>[];
      Map? matching;
      for (final entry in sessions) {
        if (entry is! Map) {
          throw const SimklException('Simkl 返回了无法识别的暂停记录');
        }
        if (entry['type'] != (movie == null ? 'episode' : 'movie')) continue;
        final remoteWork = movie == null
            ? entry['show'] ?? entry['anime']
            : entry['movie'] ?? entry['anime'];
        final remoteIds = remoteWork is Map ? remoteWork['ids'] : null;
        if (remoteIds is! Map) {
          throw const SimklException('Simkl 暂停记录缺少作品标识');
        }
        candidates.add(entry);
        var matches = false;
        var conflicts = false;
        for (final key in ['tmdb', 'imdb', 'tvdb']) {
          final left = ids[key]?.toString().trim().toLowerCase();
          final right = remoteIds[key]?.toString().trim().toLowerCase();
          if (left == null || left.isEmpty || right == null || right.isEmpty) {
            continue;
          }
          if (left == right) {
            matches = true;
          } else {
            conflicts = true;
          }
        }
        if (!matches) continue;
        if (conflicts) {
          throw const SimklException('Simkl 暂停记录的作品标识不一致');
        }
        if (matching != null) {
          throw const SimklException('Simkl 暂停记录的作品标识不明确');
        }
        matching = entry;
      }
      if (matching == null && candidates.isNotEmpty) {
        final simklId = await _resolveSimklId(ids, isMovie: movie != null);
        for (final entry in candidates) {
          final work = movie == null
              ? entry['show'] ?? entry['anime']
              : entry['movie'] ?? entry['anime'];
          final remoteIds = (work as Map)['ids'] as Map;
          final remoteId = remoteIds['simkl']?.toString();
          if (remoteId == null || remoteId.isEmpty) {
            throw const SimklException('Simkl 暂停记录缺少作品标识');
          }
          if (remoteId == simklId) {
            if (matching != null) {
              throw const SimklException('Simkl 暂停记录的作品标识不明确');
            }
            matching = entry;
          }
        }
      }
      if (matching == null) return null;
      final progress = matching['progress'];
      if (progress is! num ||
          !progress.isFinite ||
          progress < 0 ||
          progress > 100) {
        throw const SimklException('Simkl 暂停记录的进度不明确');
      }
      if (movie != null) {
        return SimklPlaybackRecord(progress: progress.toDouble());
      }

      final episode = matching['episode'];
      if (episode is! Map ||
          episode['season'] is! int ||
          episode['number'] is! int) {
        throw const SimklException('Simkl 暂停记录缺少剧集编号');
      }
      final remoteWork = matching['show'] ?? matching['anime'];
      final remoteIds = (remoteWork as Map)['ids'] as Map;
      final tvdbMatches =
          ids['tvdb'] != null &&
          ids['tvdb'].toString() == remoteIds['tvdb']?.toString();
      final tvdbSeason = episode['tvdb_season'];
      final tvdbNumber = episode['tvdb_number'];
      final hasTvdbNumbers = tvdbSeason is int && tvdbNumber is int;
      final season = tvdbMatches && hasTvdbNumbers
          ? tvdbSeason
          : episode['season'] as int;
      final number = tvdbMatches && hasTvdbNumbers
          ? tvdbNumber
          : episode['number'] as int;
      final isAnime =
          matching['anime'] != null || remoteWork['anime_type'] != null;
      final uncertain =
          isAnime &&
          (!hasTvdbNumbers ||
              tvdbSeason != episode['season'] ||
              tvdbNumber != episode['number']);
      final requested = requestedEpisode as Map;
      return SimklPlaybackRecord(
        progress: progress.toDouble(),
        season: season,
        episode: number,
        sameEpisode:
            !uncertain &&
            season == requested['season'] &&
            number == requested['number'],
        episodeUncertain: uncertain,
      );
    });
  }

  Future<String> _resolveSimklId(Map ids, {required bool isMovie}) async {
    final uri = Uri.https('api.simkl.com', '/redirect', {
      'client_id': config.simklClientId,
      'app-name': 'coveplayer',
      'app-version': _appVersion,
      'to': 'simkl',
      'type': isMovie ? 'movie' : 'tv',
      for (final key in ['tmdb', 'imdb', 'tvdb'])
        if (ids[key] != null) key: ids[key].toString(),
    });
    final request = http.Request('GET', uri)
      ..followRedirects = false
      ..headers['User-Agent'] = 'CovePlayer/$_appVersion';
    late final http.StreamedResponse response;
    try {
      response = await _client
          .send(request)
          .timeout(const Duration(seconds: 20));
      await response.stream.drain<void>().timeout(const Duration(seconds: 20));
    } on Object {
      throw const SimklException('无法连接 Simkl，请检查网络');
    }
    final location = Uri.tryParse(response.headers['location'] ?? '');
    final match = location == null
        ? null
        : RegExp(r'^/(?:movies|tv|anime)/(\d+)(?:/|$)')
              .firstMatch(location.path);
    if (response.statusCode != 301 ||
        location?.scheme != 'https' ||
        location?.host != 'simkl.com' ||
        match == null) {
      throw const SimklException('无法确认 Simkl 中的作品标识');
    }
    return match.group(1)!;
  }

  Future<Object?> _getJson(String path) async {
    final expiresAt = _account!['expires_at'] as int;
    if (DateTime.now().millisecondsSinceEpoch >= expiresAt - 60000) {
      await _refresh();
    }
    final uri = Uri.https('api.simkl.com', path, {
      'client_id': config.simklClientId,
      'app-name': 'coveplayer',
      'app-version': _appVersion,
    });
    Future<http.Response> send() => _request(
      () => _client.get(
        uri,
        headers: {
          'Authorization': 'Bearer ${_account!['access_token']}',
          'User-Agent': 'CovePlayer/$_appVersion',
        },
      ),
    );
    var response = await send();
    if (response.statusCode == 401) {
      await _refresh();
      response = await send();
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw SimklException('读取 Simkl 进度失败（HTTP ${response.statusCode}）');
    }
    try {
      return jsonDecode(response.body);
    } on FormatException {
      throw const SimklException('Simkl 返回了无法识别的进度数据');
    }
  }

  void _clearPlaybackCache() {
    _playbackActivities = null;
    _playbackSessions = null;
  }

  void reportSyncError(Object error) {
    syncError = error is SimklException ? error.message : 'Simkl 同步未完成';
    _notify();
  }

  Future<void> _refresh() async {
    final account = _account;
    if (account == null) throw const SimklException('请重新连接 Simkl');
    final response = await _postForm('/oauth2/token', {
      'grant_type': 'refresh_token',
      'client_id': config.simklClientId,
      'refresh_token': account['refresh_token'] as String,
    });
    await _saveToken(response);
  }

  Future<http.Response> _postForm(String path, Map<String, String> body) async {
    final response = await _request(
      () => _client.post(
        Uri.https('api.simkl.com', path),
        headers: {'User-Agent': 'CovePlayer/$_appVersion'},
        body: body,
      ),
    );
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw SimklException('Simkl 授权操作失败（HTTP ${response.statusCode}）');
    }
    return response;
  }

  Future<http.Response> _request(
    Future<http.Response> Function() request,
  ) async {
    try {
      return await request().timeout(const Duration(seconds: 20));
    } on Object {
      throw const SimklException('无法连接 Simkl，请检查网络');
    }
  }

  Future<void> _saveToken(http.Response response) async {
    Object? value;
    try {
      value = jsonDecode(response.body);
    } on FormatException {
      throw const SimklException('Simkl 返回了无法识别的授权信息');
    }
    if (value is! Map ||
        value['access_token'] is! String ||
        (value['access_token'] as String).isEmpty ||
        value['refresh_token'] is! String ||
        (value['refresh_token'] as String).isEmpty ||
        value['token_type'] is! String ||
        (value['token_type'] as String).toLowerCase() != 'bearer' ||
        value['expires_in'] is! num ||
        (value['expires_in'] as num) <= 0 ||
        value['scope'] is! String) {
      throw const SimklException('Simkl 返回的授权信息不完整');
    }
    final account = <String, Object>{
      'client_id': config.simklClientId,
      'access_token': value['access_token'] as String,
      'refresh_token': value['refresh_token'] as String,
      'scope': value['scope'] as String,
      'expires_at':
          DateTime.now().millisecondsSinceEpoch +
          (value['expires_in'] as num).toInt() * 1000,
    };
    await coveSecureStorage.write(key: _accountKey, value: jsonEncode(account));
    _account = Map<String, dynamic>.from(account);
  }

  Future<T> _serialize<T>(Future<T> Function() action) {
    final result = _operation.then((_) => action());
    _operation = result.then<void>(
      (_) {},
      onError: (Object _, StackTrace _) {},
    );
    return result;
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _client.close();
    super.dispose();
  }
}
