import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../core/network/cove_http_client.dart';
import '../../core/network/cove_user_agent.dart';

class TvmazeCalendarEpisode {
  const TvmazeCalendarEpisode({
    required this.season,
    required this.number,
    required this.title,
    required this.firstAired,
    required this.hasExactAirTime,
  });

  final int season;
  final int number;
  final String title;
  final DateTime firstAired;
  final bool hasExactAirTime;
}

class TvmazeCalendarClient {
  TvmazeCalendarClient()
    : _client = CoveNetworkSecurity.createClient(
        service: CoveNetworkService.metadata,
      );

  final http.Client _client;
  Future<void> _requestSlot = Future<void>.value();

  Future<List<TvmazeCalendarEpisode>> episodesForTvdb(int tvdbId) async {
    final show = await _get(
      Uri.https('api.tvmaze.com', '/lookup/shows', {'thetvdb': '$tvdbId'}),
    );
    if (show == null) return const [];
    if (show is! Map || show['id'] is! int || (show['id'] as int) <= 0) {
      throw const FormatException('TVmaze 剧集身份无效');
    }
    final episodes = await _get(
      Uri.https('api.tvmaze.com', '/shows/${show['id']}/episodes'),
    );
    if (episodes is! List) {
      throw const FormatException('TVmaze 分集响应无效');
    }
    return [
      for (final value in episodes)
        if (value is Map) ?_episode(value),
    ];
  }

  TvmazeCalendarEpisode? _episode(Map value) {
    final season = value['season'];
    final number = value['number'];
    if (season is! int || season <= 0 || number is! int || number <= 0) {
      return null;
    }
    final stamp = DateTime.tryParse(value['airstamp'] as String? ?? '');
    final day = DateTime.tryParse(value['airdate'] as String? ?? '');
    if (stamp == null && day == null) return null;
    return TvmazeCalendarEpisode(
      season: season,
      number: number,
      title: (value['name'] as String?)?.trim() ?? '',
      firstAired: stamp?.toLocal() ?? day!,
      hasExactAirTime: stamp != null,
    );
  }

  Future<dynamic> _get(Uri uri) async {
    // TVmaze 对请求速率有限制，并发剧集共用一个请求起点队列。
    final slot = _requestSlot;
    _requestSlot = slot.then(
      (_) => Future<void>.delayed(const Duration(milliseconds: 550)),
    );
    await slot;
    final response = await _client
        .get(uri, headers: withCovePlayerUserAgent())
        .timeout(const Duration(seconds: 15));
    if (response.statusCode == 404) return null;
    if (response.statusCode != 200) {
      throw StateError('TVmaze 请求失败 (HTTP ${response.statusCode})');
    }
    if (response.body.length > 5 * 1024 * 1024) {
      throw const FormatException('TVmaze 响应过大');
    }
    return jsonDecode(response.body);
  }

  void dispose() => _client.close();
}
