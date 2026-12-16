import '../library/media_server_repository.dart';
import '../library/media_swr_controller.dart';
import '../servers/server.dart';

/// Caches only complete, reachable library counts for a single server user.
class ServerLibrarySummaryController
    extends MediaSwrController<ServerLibrarySummary> {
  ServerLibrarySummaryController(
    Server server,
    Future<ServerLibrarySummary> Function() fetch, {
    super.store,
    Future<ServerLibrarySummary> Function(Future<void> abortTrigger)?
    abortableFetch,
  }) : super(
         server,
         resourceKey,
         () async {
           final summary = await fetch();
           if (!summary.isReachable) {
             throw const ServerLibrarySummaryUnavailableException();
           }
           return summary;
         },
         _encode,
         _decode,
         abortableFetch: abortableFetch == null
             ? null
             : (abortTrigger) async {
                 final summary = await abortableFetch(abortTrigger);
                 if (!summary.isReachable) {
                   throw const ServerLibrarySummaryUnavailableException();
                 }
                 return summary;
               },
       );

  static const resourceKey = 'server/library-summary';

  static Map<String, dynamic> _encode(ServerLibrarySummary summary) => {
    'isReachable': summary.isReachable,
    'movies': summary.movies,
    'series': summary.series,
    if (summary.episodes != 0) 'episodes': summary.episodes,
  };

  static ServerLibrarySummary _decode(Map<String, dynamic> payload) {
    final isReachable = payload['isReachable'];
    final movies = payload['movies'];
    final series = payload['series'];
    final episodes = payload['episodes'] ?? 0;
    if (isReachable is! bool ||
        !isReachable ||
        movies is! int ||
        movies < 0 ||
        series is! int ||
        series < 0 ||
        episodes is! int ||
        episodes < 0) {
      throw const FormatException('Invalid server library summary snapshot.');
    }
    return ServerLibrarySummary(
      isReachable: isReachable,
      movies: movies,
      series: series,
      episodes: episodes,
    );
  }
}

class ServerLibrarySummaryUnavailableException implements Exception {
  const ServerLibrarySummaryUnavailableException();
}
