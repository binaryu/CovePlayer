import 'dart:async';
import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import '../../../core/network/cove_http_client.dart';

import '../../../core/network/cove_user_agent.dart';
import '../../../core/domain/danmaku_api_endpoint.dart';
import '../../../core/domain/danmaku_work_identity.dart';
import '../../library/media_item.dart';
import '../danmaku_episode_matcher.dart';
import 'danmaku_models.dart';
import 'danmaku_parser.dart';

export '../../../core/domain/danmaku_api_endpoint.dart';

/// Metadata sent to danmu_api's `POST /api/v2/match` endpoint.
///
/// The standard danmu_api contract accepts filename-like metadata together
/// with optional file and duration fields. Cove has no reason to expose a
/// negotiated playback URL, so it derives only the safe title, season, episode
/// and server-reported duration needed for matching.
class DanmuApiRequest {
  const DanmuApiRequest({
    required this.title,
    this.season,
    this.episode,
    this.year,
    this.mediaType,
    this.durationSeconds,
    this.fileNameHint,
  });

  final String title;
  final int? season;
  final int? episode;
  final int? year;
  final String? mediaType;
  final double? durationSeconds;
  final String? fileNameHint;

  String get _synthesizedFileName {
    final normalized = title.trim();
    if (normalized.isEmpty) return '';
    final seasonNumber = season;
    final episodeNumber = episode;
    if (seasonNumber != null && episodeNumber != null) {
      return '$normalized S${seasonNumber.toString().padLeft(2, '0')}E${episodeNumber.toString().padLeft(2, '0')}';
    }
    if (episodeNumber != null) {
      return '$normalized 第$episodeNumber集';
    }
    if (year != null && year! > 0) {
      return '$normalized $year';
    }
    return normalized;
  }

  String get fileName {
    final hint = fileNameHint?.trim();
    if (hint != null && hint.isNotEmpty && _hintContainsTitle(hint, title)) {
      return hint;
    }
    final synthesized = _synthesizedFileName;
    if (synthesized.isNotEmpty) return synthesized;
    return hint ?? '';
  }

  static bool _hintContainsTitle(String hint, String title) {
    if (hint.toLowerCase().endsWith('.strm')) return false;
    final stem = hint
        .replaceFirst(RegExp(r'\.[a-zA-Z0-9]{2,5}$'), '')
        .replaceAll(RegExp(r'\bS\d{1,3}E\d{1,4}\b', caseSensitive: false), '')
        .replaceAll(RegExp(r'\b(?:EPISODE|EP)\s*\d+\b', caseSensitive: false), '')
        .replaceAll(RegExp(r'第\s*\d+\s*[集话話]'), '')
        .replaceAll(RegExp(r'[\s._\-()\[\]]+'), '')
        .toLowerCase();
    if (stem.length < 2 || RegExp(r'^\d+$').hasMatch(stem)) return false;
    final normTitle = title
        .trim()
        .replaceAll(RegExp(r'[\s._\-()\[\]]+'), '')
        .toLowerCase();
    if (normTitle.isEmpty) return true;
    return stem.contains(normTitle) || normTitle.contains(stem);
  }

  factory DanmuApiRequest.fromMediaItem(MediaItem item) => DanmuApiRequest(
    title: item.seriesName?.trim().isNotEmpty == true
        ? item.seriesName!.trim()
        : item.name,
    season: item.parentIndexNumber,
    episode: item.indexNumber,
    year: item.year,
    mediaType: item.type,
    durationSeconds: item.runtimeTicks == null
        ? null
        : item.runtimeTicks! / 10000000,
    fileNameHint: _fileNameFromPath(item.path),
  );

  static String? _fileNameFromPath(String? path) {
    final value = path?.trim();
    if (value == null || value.isEmpty) return null;
    final uri = Uri.tryParse(value);
    final normalized = (uri != null && uri.path.isNotEmpty ? uri.path : value)
        .replaceAll('\\', '/');
    final name = normalized.split('/').last.trim();
    return name.isEmpty ? null : name;
  }
}

class DanmuApiException implements Exception {
  const DanmuApiException(this.message);

  final String message;

  @override
  String toString() => message;
}

class DanmuApiAnimeResult {
  const DanmuApiAnimeResult({
    required this.animeId,
    required this.animeTitle,
    this.typeDescription,
    this.episodeCount,
  });

  final int animeId;
  final String animeTitle;
  final String? typeDescription;
  final int? episodeCount;

  factory DanmuApiAnimeResult.fromJson(Map<dynamic, dynamic> json) {
    final rawId = json['animeId'];
    final animeId = rawId is int ? rawId : int.tryParse('$rawId');
    final title = json['animeTitle'] ?? json['title'];
    if (animeId == null ||
        animeId <= 0 ||
        title is! String ||
        title.trim().isEmpty) {
      throw const FormatException('Invalid danmaku anime result.');
    }
    final rawType = json['typeDescription'];
    final rawCount = json['episodeCount'];
    return DanmuApiAnimeResult(
      animeId: animeId,
      animeTitle: title.trim(),
      typeDescription:
          rawType is String && rawType.trim().isNotEmpty ? rawType.trim() : null,
      episodeCount: rawCount is int ? rawCount : int.tryParse('$rawCount'),
    );
  }
}

/// One server-provided episode match. The client never chooses an arbitrary
/// candidate when more than one is returned; callers may present the list and
/// persist an explicit media-to-episode decision.
class DanmuApiMatchCandidate {
  const DanmuApiMatchCandidate({
    required this.episodeId,
    required this.label,
    this.description,
    this.animeTitle,
    this.episodeTitle,
    this.workEpisode,
    this.shift = Duration.zero,
    this.automaticMatch = false,
  });

  final int episodeId;
  final String label;
  final String? description;
  final String? animeTitle;
  final String? episodeTitle;
  final DanmakuWorkEpisode? workEpisode;
  final Duration shift;
  final bool automaticMatch;

  factory DanmuApiMatchCandidate.fromJson(
    Map<dynamic, dynamic> json, {
    bool automaticMatch = false,
  }) {
    final rawEpisodeId = json['episodeId'];
    final episodeId = rawEpisodeId is int
        ? rawEpisodeId
        : int.tryParse('$rawEpisodeId');
    if (episodeId == null || episodeId <= 0) {
      throw const FormatException('Invalid danmaku episode ID.');
    }
    String? text(Object? value) =>
        value is String && value.trim().isNotEmpty ? value.trim() : null;
    final anime = text(json['animeTitle']) ?? text(json['animeName']);
    final episode = text(json['episodeTitle']) ?? text(json['title']);
    final rawShift = json['shift'];
    final shiftSeconds = rawShift is num
        ? rawShift.toDouble()
        : double.tryParse('$rawShift');
    final label = episode ?? anime ?? 'Episode $episodeId';
    final description = anime != null && anime != label ? anime : null;
    return DanmuApiMatchCandidate(
      episodeId: episodeId,
      label: label,
      description: description,
      animeTitle: anime,
      episodeTitle: episode,
      workEpisode: DanmakuWorkEpisode.parse(text(json['url'])),
      shift: shiftSeconds == null || !shiftSeconds.isFinite
          ? Duration.zero
          : Duration(
              microseconds: (shiftSeconds * Duration.microsecondsPerSecond)
                  .round(),
            ),
      automaticMatch: automaticMatch,
    );
  }
}

/// Client for the supported danmaku contracts.
///
/// The client intentionally has no global endpoint and does not discover
/// public servers. A user must configure their own deployment first.
class DanmuApiClient {
  DanmuApiClient({http.Client? client})
    : _client =
          client ??
          CoveNetworkSecurity.createClient(service: CoveNetworkService.danmaku),
      _ownsClient = client == null;

  static const _timeout = Duration(seconds: 12);
  static const _maximumXmlBytes = 3 * 1024 * 1024;

  final http.Client _client;
  final bool _ownsClient;

  void close() {
    if (_ownsClient) _client.close();
  }

  Future<void> test(DanmuApiEndpoint endpoint) async {
    final isFongmi = endpoint.protocol == DanmuApiProtocol.fongmi;
    final response = await _get(
      isFongmi
          ? _fongmiUri(
              endpoint.uri,
              const DanmuApiRequest(title: 'CovePlayer', episode: 1),
            )
          : _endpointUri(endpoint.uri, '/api/v2/search/anime', {
              'keyword': 'CovePlayer',
            }),
      headers: const {'accept': 'application/json'},
      endpoint: endpoint,
    );
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw DanmuApiException(_httpFailureMessage(response.statusCode));
    }
    if (endpoint.protocol == DanmuApiProtocol.dandanPlay) {
      try {
        final body = jsonDecode(response.body);
        if (body is Map) _throwDandanError(body, endpoint);
      } on FormatException {
        throw const DanmuApiException('弹弹Play API 返回了无效响应');
      }
    }
    // This is a connectivity check, not a title-match check. A number of
    // self-hosted deployments render HTML or an empty result for a synthetic
    // title while still serving the API correctly for real media. A 2xx route
    // response is therefore sufficient here; loading validates the payload.
  }

  Future<List<DanmakuComment>> loadComments({
    required DanmuApiEndpoint endpoint,
    required DanmuApiRequest request,
  }) async {
    if (request.fileName.isEmpty) {
      throw const DanmuApiException('当前媒体缺少可用于匹配的标题');
    }
    if (endpoint.protocol == DanmuApiProtocol.fongmi) {
      return _loadFongmiComments(endpoint: endpoint, request: request);
    }
    final candidates = await matchCandidates(
      endpoint: endpoint,
      request: request,
    );
    final selected = const DanmakuEpisodeMatcher().selectBestAutomaticCandidate(
      request: request,
      candidates: candidates,
    );
    if (selected == null) {
      throw const DanmuApiException('未找到可靠的自动弹幕匹配');
    }
    return loadCommentsForCandidate(endpoint: endpoint, candidate: selected);
  }

  Future<List<DanmuApiMatchCandidate>> matchCandidates({
    required DanmuApiEndpoint endpoint,
    required DanmuApiRequest request,
  }) async {
    if (endpoint.protocol == DanmuApiProtocol.fongmi) return const [];
    if (request.fileName.isEmpty) {
      throw const DanmuApiException('当前媒体缺少可用于匹配的标题');
    }
    // LogVar's own server and LinPlayer both support two complementary
    // standard routes. `/match` is best when a filename can be parsed, while
    // `/search/episodes` still works when a media server only exposes a clean
    // display title. A failed route must not discard candidates from the other.
    final attempts = await Future.wait([
      _captureCandidates(_match(endpoint, request)),
      _captureCandidates(_searchEpisodeCandidates(endpoint, request)),
    ]);
    final candidates = _deduplicateCandidates(
      attempts.expand((attempt) => attempt.candidates),
    );
    if (candidates.isNotEmpty) return candidates;

    if (attempts.any((attempt) => attempt.completed)) {
      throw const DanmuApiException('未匹配到对应弹幕');
    }
    final error = attempts
        .map((attempt) => attempt.error)
        .whereType<DanmuApiException>()
        .firstOrNull;
    if (error != null) throw error;
    throw const DanmuApiException('服务没有返回有效的匹配结果');
  }

  Future<List<DanmuApiAnimeResult>> searchAnimes({
    required DanmuApiEndpoint endpoint,
    required String keyword,
  }) async {
    final trimmed = keyword.trim();
    if (endpoint.protocol == DanmuApiProtocol.fongmi || trimmed.isEmpty) {
      return const [];
    }
    final response = await _get(
      _endpointUri(endpoint.uri, '/api/v2/search/anime', {'keyword': trimmed}),
      headers: const {'accept': 'application/json'},
      endpoint: endpoint,
    );
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw DanmuApiException(_httpFailureMessage(response.statusCode));
    }
    try {
      final body = jsonDecode(response.body);
      if (body is! Map) return const [];
      _throwDandanError(body, endpoint);
      final animes = body['animes'];
      if (animes is! List) return const [];
      final results = <DanmuApiAnimeResult>[];
      for (final raw in animes.whereType<Map>()) {
        try {
          results.add(DanmuApiAnimeResult.fromJson(raw));
        } on FormatException {
          continue;
        }
      }
      return List.unmodifiable(results);
    } on FormatException {
      throw const DanmuApiException('服务没有返回有效的搜索结果');
    }
  }

  Future<List<DanmuApiMatchCandidate>> bangumiEpisodes({
    required DanmuApiEndpoint endpoint,
    required int animeId,
    String? animeTitle,
  }) async {
    if (endpoint.protocol == DanmuApiProtocol.fongmi || animeId <= 0) {
      return const [];
    }
    final response = await _get(
      _endpointUri(endpoint.uri, '/api/v2/bangumi/$animeId'),
      headers: const {'accept': 'application/json'},
      endpoint: endpoint,
    );
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw DanmuApiException(_httpFailureMessage(response.statusCode));
    }
    try {
      final body = jsonDecode(response.body);
      if (body is! Map) return const [];
      _throwDandanError(body, endpoint);
      final bangumi = body['bangumi'] is Map ? body['bangumi'] as Map : body;
      final resolvedTitle =
          _nonEmptyText(bangumi['animeTitle']) ?? _nonEmptyText(animeTitle);
      final episodes = bangumi['episodes'];
      if (episodes is! List) return const [];
      final results = <DanmuApiMatchCandidate>[];
      for (final raw in episodes.whereType<Map>()) {
        try {
          results.add(
            DanmuApiMatchCandidate.fromJson({
              'episodeId': raw['episodeId'],
              'episodeTitle': raw['episodeTitle'] ?? raw['title'],
              'animeTitle': resolvedTitle,
              'url': raw['url'],
            }),
          );
        } on FormatException {
          continue;
        }
      }
      return List.unmodifiable(results);
    } on FormatException {
      throw const DanmuApiException('服务没有返回有效的剧集列表');
    }
  }

  Future<List<DanmuApiMatchCandidate>> searchByKeyword({
    required DanmuApiEndpoint endpoint,
    required String keyword,
    int? episode,
  }) {
    final trimmed = keyword.trim();
    if (endpoint.protocol == DanmuApiProtocol.fongmi || trimmed.isEmpty) {
      return Future.value(const []);
    }
    return _searchEpisodeCandidatesOnce(
      endpoint,
      DanmuApiRequest(title: trimmed, episode: episode),
      includeEpisode: episode != null,
    );
  }

  Future<List<DanmuApiMatchCandidate>> searchEpisodeCandidates({
    required DanmuApiEndpoint endpoint,
    required DanmuApiRequest request,
    required int episode,
  }) {
    if (endpoint.protocol != DanmuApiProtocol.logVarV2 || episode <= 0) {
      throw const DanmuApiException('当前弹幕端点不支持季级匹配');
    }
    return _searchEpisodeCandidates(
      endpoint,
      DanmuApiRequest(title: request.title, season: request.season, episode: episode),
    );
  }

  Future<List<DanmakuComment>> loadCommentsForCandidate({
    required DanmuApiEndpoint endpoint,
    required DanmuApiMatchCandidate candidate,
    bool requireStableUrl = false,
  }) async {
    final workEpisode = candidate.workEpisode;
    if (requireStableUrl &&
        (endpoint.protocol != DanmuApiProtocol.logVarV2 || workEpisode == null)) {
      throw const DanmuApiException('当前弹幕端点不支持按作品地址读取');
    }
    final comments = await _loadJsonComments(
      requireStableUrl
          ? _endpointUri(endpoint.uri, '/api/v2/comment', {
              'url': workEpisode!.episodeUrl.toString(),
              'format': 'danmux',
            })
          : _endpointUri(endpoint.uri, '/api/v2/comment/${candidate.episodeId}', {
              'withRelated': 'true',
              'format': 'danmux',
            }),
      endpoint: endpoint,
      followRedirects: !requireStableUrl,
    );
    if (candidate.shift == Duration.zero) return comments;
    return comments
        .map(
          (comment) => DanmakuComment(
            start: comment.start + candidate.shift,
            text: comment.text,
            type: comment.type,
            duration: comment.duration,
            color: comment.color,
            fontSize: comment.fontSize,
            count: comment.count,
            gradient: comment.gradient,
            extra: comment.extra,
          ),
        )
        .where((comment) => !comment.start.isNegative)
        .toList(growable: false);
  }

  Future<List<DanmakuComment>> _loadFongmiComments({
    required DanmuApiEndpoint endpoint,
    required DanmuApiRequest request,
  }) async {
    final response = await _get(
      _fongmiUri(endpoint.uri, request),
      headers: const {'accept': 'application/json'},
      endpoint: endpoint,
    );
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw DanmuApiException(_httpFailureMessage(response.statusCode));
    }
    final commentUri = _firstFongmiCommentUri(response.body, endpoint.uri);
    if (commentUri == null) {
      throw const DanmuApiException('没有找到可用的 FongMi 弹幕');
    }
    return _loadXmlComments(commentUri);
  }

  Future<List<DanmakuComment>> _loadXmlComments(Uri uri) async {
    final response = await _get(
      uri,
      headers: const {'accept': 'application/xml, text/xml'},
    );
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw DanmuApiException(_httpFailureMessage(response.statusCode));
    }
    final bytes = response.bodyBytes;
    if (bytes.length > _maximumXmlBytes) {
      throw const DanmuApiException('弹幕文件过大，已取消载入');
    }
    late final List<DanmakuComment> comments;
    try {
      comments = const DanmakuXmlParser().parse(decodeDanmakuBytes(bytes));
    } on FormatException {
      throw const DanmuApiException('弹幕 XML 编码或格式无效');
    }
    if (comments.isEmpty) {
      throw const DanmuApiException('未找到可用的 XML 弹幕');
    }
    return comments;
  }

  Future<List<DanmakuComment>> _loadJsonComments(
    Uri uri, {
    DanmuApiEndpoint? endpoint,
    bool followRedirects = true,
  }) async {
    final response = await _get(
      uri,
      headers: const {'accept': 'application/json'},
      endpoint: endpoint,
      followRedirects: followRedirects,
    );
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw DanmuApiException(_httpFailureMessage(response.statusCode));
    }
    if (response.bodyBytes.length > _maximumXmlBytes) {
      throw const DanmuApiException('弹幕文件过大，已取消载入');
    }
    try {
      final decoded = jsonDecode(response.body);
      if (decoded is! Map) {
        throw const FormatException();
      }
      _throwDandanError(decoded, endpoint);
      if (decoded['comments'] is! List) throw const FormatException();
      final rawComments = decoded['comments'] as List;
      final comments =
          rawComments
              .whereType<Map>()
              .map<DanmakuComment?>(_commentFromJson)
              .whereType<DanmakuComment>()
              .toList(growable: false)
            ..sort((left, right) => left.start.compareTo(right.start));
      if (comments.isEmpty) {
        throw const DanmuApiException('未找到可用的弹幕');
      }
      return comments;
    } on DanmuApiException {
      rethrow;
    } on FormatException {
      throw const DanmuApiException('服务没有返回有效的弹幕响应');
    }
  }

  DanmakuComment? _commentFromJson(Map<dynamic, dynamic> json) {
    final text = json['m'] ?? json['text'];
    if (text is! String || text.trim().isEmpty) return null;
    final fields = (json['p'] is String ? json['p'] as String : '').split(',');
    final startSeconds = double.tryParse(
      fields.isNotEmpty ? fields.first.trim() : '${json['time'] ?? ''}',
    );
    if (startSeconds == null || !startSeconds.isFinite || startSeconds < 0) {
      return null;
    }
    final mode = int.tryParse(
      fields.length > 1 ? fields[1].trim() : '${json['mode'] ?? ''}',
    );
    final colorValue = int.tryParse(
      fields.length > 2 ? fields[2].trim() : '${json['color'] ?? ''}',
    );
    final gradient = _gradientFromJson(json['danmux']);
    return DanmakuComment(
      start: Duration(microseconds: (startSeconds * 1000000).round()),
      text: text.trim(),
      type: switch (mode) {
        4 => DanmakuItemType.bottom,
        5 => DanmakuItemType.top,
        7 => DanmakuItemType.special,
        _ => DanmakuItemType.scroll,
      },
      color: colorValue == null || colorValue < 0 || colorValue > 0xFFFFFF
          ? Colors.white
          : Color(0xFF000000 | colorValue),
      gradient: gradient,
    );
  }

  DanmakuLinearGradient? _gradientFromJson(Object? value) {
    if (value is! Map || value['effects'] is! List) return null;
    for (final rawEffect in value['effects'] as List) {
      if (rawEffect is! Map ||
          rawEffect['type'] != 'gradient' ||
          rawEffect['target'] != 'fill') {
        continue;
      }
      final source = rawEffect['source'];
      if (source is! Map || source['type'] != 'linear') continue;
      final rawAngle = source['angle'];
      final angle = rawAngle is num
          ? rawAngle.toDouble()
          : double.tryParse('$rawAngle');
      final rawStops = source['stops'];
      if (angle == null || !angle.isFinite || rawStops is! List) continue;
      if (rawStops.length < 2 || rawStops.length > 16) continue;

      final stops = <DanmakuGradientStop>[];
      var valid = true;
      for (final rawStop in rawStops) {
        if (rawStop is! Map) {
          valid = false;
          break;
        }
        final rawPosition = rawStop['position'];
        final position = rawPosition is num
            ? rawPosition.toDouble()
            : double.tryParse('$rawPosition');
        final color = _gradientColor(rawStop['color'], rawStop['alpha']);
        if (position == null ||
            !position.isFinite ||
            position < 0 ||
            position > 1 ||
            color == null) {
          valid = false;
          break;
        }
        stops.add(DanmakuGradientStop(position: position, color: color));
      }
      if (!valid) continue;
      stops.sort((left, right) => left.position.compareTo(right.position));
      return DanmakuLinearGradient(
        angle: ((angle % 360) + 360) % 360,
        stops: List.unmodifiable(stops),
      );
    }
    return null;
  }

  Color? _gradientColor(Object? value, Object? rawAlpha) {
    if (value is! String || !RegExp(r'^#[0-9a-fA-F]{6}$').hasMatch(value)) {
      return null;
    }
    final alpha = rawAlpha == null
        ? 1.0
        : rawAlpha is num
        ? rawAlpha.toDouble()
        : double.tryParse('$rawAlpha');
    if (alpha == null || !alpha.isFinite || alpha < 0 || alpha > 1) {
      return null;
    }
    return Color(
      ((alpha * 255).round() << 24) | int.parse(value.substring(1), radix: 16),
    );
  }

  Future<List<DanmuApiMatchCandidate>> _match(
    DanmuApiEndpoint endpoint,
    DanmuApiRequest request,
  ) async {
    final response = await _post(
      _endpointUri(endpoint.uri, '/api/v2/match'),
      headers: const {
        'content-type': 'application/json',
        'accept': 'application/json',
      },
      body: jsonEncode({
        'fileName': request.fileName,
        'fileHash': '',
        'fileSize': 0,
        'videoDuration': request.durationSeconds?.round() ?? 0,
      }),
      endpoint: endpoint,
    );
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw DanmuApiException(_httpFailureMessage(response.statusCode));
    }
    try {
      final body = jsonDecode(response.body);
      if (body is! Map) {
        throw const DanmuApiException('服务没有返回有效的匹配结果');
      }
      _throwDandanError(body, endpoint);
      final matches = body['matches'];
      if (matches is! List || matches.isEmpty) {
        return const [];
      }
      final isMatched = body['isMatched'] == true;
      final candidates = matches
          .whereType<Map>()
          .map(
            (match) => DanmuApiMatchCandidate.fromJson(
              match,
              automaticMatch: isMatched,
            ),
          )
          .toList(growable: false);
      if (candidates.isEmpty) {
        throw const DanmuApiException('服务返回了无效的匹配结果');
      }
      return candidates;
    } on DanmuApiException {
      rethrow;
    } on FormatException {
      throw const DanmuApiException('服务没有返回有效的匹配结果');
    }
  }

  Future<List<DanmuApiMatchCandidate>> _searchEpisodeCandidates(
    DanmuApiEndpoint endpoint,
    DanmuApiRequest request,
  ) async {
    final candidates = await _searchEpisodeCandidatesOnce(
      endpoint,
      request,
      includeEpisode: true,
    );
    if (candidates.isNotEmpty || request.episode == null) return candidates;
    return _searchEpisodeCandidatesOnce(
      endpoint,
      request,
      includeEpisode: false,
    );
  }

  Future<List<DanmuApiMatchCandidate>> _searchEpisodeCandidatesOnce(
    DanmuApiEndpoint endpoint,
    DanmuApiRequest request, {
    required bool includeEpisode,
  }) async {
    final response = await _get(
      _endpointUri(endpoint.uri, '/api/v2/search/episodes', {
        'anime': request.title.trim(),
        if (includeEpisode && request.episode != null)
          'episode': '${request.episode}',
      }),
      headers: const {'accept': 'application/json'},
      endpoint: endpoint,
    );
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw DanmuApiException(_httpFailureMessage(response.statusCode));
    }
    try {
      final body = jsonDecode(response.body);
      if (body is! Map) return const [];
      _throwDandanError(body, endpoint);
      final animes = body['animes'];
      if (animes is! List) return const [];
      return animes
          .whereType<Map>()
          .expand((anime) {
            final animeTitle = _nonEmptyText(anime['animeTitle']);
            final episodes = anime['episodes'];
            if (episodes is! List) return const <DanmuApiMatchCandidate>[];
            return episodes.whereType<Map>().map((episode) {
              final candidate = DanmuApiMatchCandidate.fromJson({
                'episodeId': episode['episodeId'],
                'episodeTitle': episode['episodeTitle'],
                'animeTitle': animeTitle,
                'url': episode['url'],
              });
              return candidate;
            });
          })
          .toList(growable: false);
    } on FormatException {
      throw const DanmuApiException('服务没有返回有效的匹配结果');
    }
  }

  Future<_CandidateAttempt> _captureCandidates(
    Future<List<DanmuApiMatchCandidate>> request,
  ) async {
    try {
      return _CandidateAttempt(candidates: await request, completed: true);
    } on DanmuApiException catch (error) {
      return _CandidateAttempt(error: error);
    } on Object {
      return const _CandidateAttempt();
    }
  }

  List<DanmuApiMatchCandidate> _deduplicateCandidates(
    Iterable<DanmuApiMatchCandidate> candidates,
  ) {
    final keys = <String>{};
    return candidates
        .where((candidate) => keys.add(
              candidate.workEpisode?.episodeUrl.toString() ??
                  'episode:${candidate.episodeId}',
            ))
        .toList(growable: false);
  }

  String? _nonEmptyText(Object? value) =>
      value is String && value.trim().isNotEmpty ? value.trim() : null;

  static Uri _endpointUri(
    Uri base,
    String endpointPath, [
    Map<String, String>? queryParameters,
  ]) {
    final prefix = base.path.replaceFirst(RegExp(r'/+$'), '');
    final suffix = endpointPath.startsWith('/')
        ? endpointPath
        : '/$endpointPath';
    final mergedQuery = <String, String>{
      ...base.queryParameters,
      ...?queryParameters,
    };
    return base.replace(
      path: '$prefix$suffix',
      queryParameters: mergedQuery.isEmpty ? null : mergedQuery,
    );
  }

  static Uri _fongmiUri(Uri endpoint, DanmuApiRequest request) {
    final episode = switch ((request.season, request.episode)) {
      (final season?, final episode?) =>
        'S${season.toString().padLeft(2, '0')}E${episode.toString().padLeft(2, '0')}',
      (_, final episode?) => 'E${episode.toString().padLeft(2, '0')}',
      _ => '',
    };
    return endpoint.replace(
      queryParameters: {
        ...endpoint.queryParameters,
        'name': request.title.trim(),
        if (episode.isNotEmpty) 'episode': episode,
      },
    );
  }

  static Uri? _firstFongmiCommentUri(String body, Uri endpoint) {
    try {
      final decoded = jsonDecode(body);
      if (decoded is! List) return null;
      for (final candidate in decoded) {
        if (candidate is! Map || candidate['url'] is! String) continue;
        final rawUrl = candidate['url'] as String;
        final uri = Uri.tryParse(rawUrl);
        var resolved = uri != null && uri.hasScheme
            ? uri
            : uri == null
            ? null
            : endpoint.resolveUri(uri);
        if (resolved != null && endpoint.queryParameters.isNotEmpty) {
          resolved = resolved.replace(
            queryParameters: {
              ...endpoint.queryParameters,
              ...resolved.queryParameters,
            },
          );
        }
        if (resolved == null ||
            (resolved.scheme != 'http' && resolved.scheme != 'https') ||
            resolved.userInfo.isNotEmpty ||
            resolved.origin != endpoint.origin) {
          continue;
        }
        return resolved;
      }
    } on FormatException {
      return null;
    }
    return null;
  }

  Future<http.Response> _get(
    Uri uri, {
    required Map<String, String> headers,
    DanmuApiEndpoint? endpoint,
    bool followRedirects = true,
  }) => _withNetworkErrors(() async {
    final request = http.Request('GET', uri)
      ..followRedirects = followRedirects && endpoint?.protocol != DanmuApiProtocol.dandanPlay
      ..headers.addAll(_requestHeaders(headers, uri, endpoint));
    return http.Response.fromStream(await _client.send(request));
  });

  Future<http.Response> _post(
    Uri uri, {
    required Map<String, String> headers,
    required String body,
    DanmuApiEndpoint? endpoint,
  }) => _withNetworkErrors(() async {
    final request = http.Request('POST', uri)
      ..followRedirects = endpoint?.protocol != DanmuApiProtocol.dandanPlay
      ..headers.addAll(_requestHeaders(headers, uri, endpoint))
      ..body = body;
    return http.Response.fromStream(await _client.send(request));
  });

  Map<String, String> _requestHeaders(
    Map<String, String> headers,
    Uri uri,
    DanmuApiEndpoint? endpoint,
  ) {
    final result = withCovePlayerUserAgent(headers);
    if (endpoint?.protocol != DanmuApiProtocol.dandanPlay) return result;
    if (uri.origin != 'https://api.dandanplay.net') {
      throw const FormatException('弹弹Play 签名仅用于官方地址');
    }
    final appId = endpoint!.appId.trim();
    final appSecret = endpoint.appSecret.trim();
    final timestamp = DateTime.now().toUtc().millisecondsSinceEpoch ~/ 1000;
    final path = uri.path.isEmpty ? '/' : uri.path;
    final digest = sha256.convert(
      utf8.encode('$appId$timestamp$path$appSecret'),
    );
    return {
      ...result,
      'X-AppId': appId,
      'X-Timestamp': '$timestamp',
      'X-Signature': base64Encode(digest.bytes),
    };
  }

  void _throwDandanError(Map body, DanmuApiEndpoint? endpoint) {
    if (endpoint?.protocol != DanmuApiProtocol.dandanPlay) return;
    if (body['success'] == false ||
        body['errorCode'] is num && (body['errorCode'] as num) != 0) {
      final message = _nonEmptyText(body['errorMessage']);
      throw DanmuApiException(message ?? '弹弹Play API 请求失败');
    }
  }

  Future<http.Response> _withNetworkErrors(
    Future<http.Response> Function() request,
  ) async {
    try {
      return await request().timeout(_timeout);
    } on TimeoutException {
      throw const DanmuApiException('弹幕 API 请求超时，请检查网络或服务状态');
    } on http.ClientException catch (error) {
      throw DanmuApiException(_transportFailureMessage(error.message));
    }
  }

  static String _transportFailureMessage(String detail) {
    final normalized = detail.toLowerCase();
    if (normalized.contains('failed host lookup') ||
        normalized.contains('no address associated')) {
      return '无法连接到弹幕 API：域名无法解析';
    }
    if (normalized.contains('certificate') ||
        normalized.contains('handshake')) {
      return '无法连接到弹幕 API：HTTPS 证书校验失败';
    }
    if (normalized.contains('connection refused')) {
      return '无法连接到弹幕 API：服务器拒绝连接';
    }
    return '无法连接到弹幕 API，请检查地址、证书或局域网连通性';
  }

  static String _httpFailureMessage(int statusCode) => switch (statusCode) {
    401 || 403 => '弹幕 API 地址或访问令牌路径无效',
    404 => '未找到 danmu_api 接口，请检查基础地址',
    429 => '弹幕 API 请求过于频繁，请稍后重试',
    _ => '弹幕 API 请求失败（HTTP $statusCode）',
  };
}

class _CandidateAttempt {
  const _CandidateAttempt({
    this.candidates = const [],
    this.completed = false,
    this.error,
  });

  final List<DanmuApiMatchCandidate> candidates;
  final bool completed;
  final DanmuApiException? error;
}
