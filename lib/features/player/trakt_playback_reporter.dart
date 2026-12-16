import '../../core/trakt/trakt_service.dart';
import '../library/media_item.dart';

typedef TraktShowIds = ({int? tmdbId, String? imdbId, int? tvdbId});

class TraktPlaybackReporter {
  TraktPlaybackReporter({
    required this.trakt,
    this.resolveShowTmdbId,
    this.resolveShowIds,
  });

  final TraktService trakt;
  final Future<int?> Function(MediaItem)? resolveShowTmdbId;
  final Future<TraktShowIds> Function(MediaItem)? resolveShowIds;
  static const _refreshInterval = Duration(minutes: 1);

  Future<void> _operation = Future<void>.value();
  String? _itemId;
  bool? _lastPlaying;
  DateTime? _lastSent;

  Future<TraktShowIds> _resolveShowIdsFor(MediaItem item) async {
    if (resolveShowIds != null) {
      return resolveShowIds!(item);
    }
    if (resolveShowTmdbId != null) {
      return (tmdbId: await resolveShowTmdbId!(item), imdbId: null, tvdbId: null);
    }
    return (tmdbId: null, imdbId: null, tvdbId: null);
  }

  void _enqueueScrobble({
    required MediaItem item,
    required bool playing,
    required bool stop,
    required Duration position,
    required Duration duration,
  }) {
    final progress = position.inMilliseconds * 100 / duration.inMilliseconds;
    final tmdbId = int.tryParse(item.tmdbId ?? '');
    final imdbId = item.imdbId?.trim().isNotEmpty == true
        ? item.imdbId!.trim()
        : null;
    final tvdbId = int.tryParse(item.tvdbId ?? '');
    final hasEpisodeId = tmdbId != null || imdbId != null || tvdbId != null;
    final showIdRequest = item.type == 'Episode' && !hasEpisodeId
        ? _resolveShowIdsFor(item).then<TraktShowIds>(
            (value) => value,
            onError: (Object error) {
              trakt.reportSyncError(error);
              return (tmdbId: null, imdbId: null, tvdbId: null);
            },
          )
        : null;
    _operation = _operation.then((_) async {
      try {
        if (item.type == 'Movie') {
          if (tmdbId == null && imdbId == null) {
            throw StateError('电影缺少 TMDB / IMDB ID');
          }
          await trakt.scrobblePlayback(
            playing: playing,
            stop: stop,
            progress: progress,
            movieTmdbId: tmdbId,
            movieImdbId: imdbId,
          );
        } else {
          final showIds = await showIdRequest;
          final hasShowId =
              showIds != null &&
              (showIds.tmdbId != null ||
                  (showIds.imdbId?.trim().isNotEmpty ?? false) ||
                  showIds.tvdbId != null);
          if (!hasEpisodeId && !hasShowId) {
            throw StateError('剧集缺少 TMDB / IMDB / TVDB ID');
          }
          await trakt.scrobblePlayback(
            playing: playing,
            stop: stop,
            progress: progress,
            episodeTmdbId: tmdbId,
            episodeImdbId: imdbId,
            episodeTvdbId: tvdbId,
            showTmdbId: showIds?.tmdbId,
            showImdbId: showIds?.imdbId,
            showTvdbId: showIds?.tvdbId,
            season: item.parentIndexNumber,
            episode: item.indexNumber,
          );
        }
      } on Object catch (error) {
        trakt.reportSyncError(error);
      }
    });
  }

  void update({
    required MediaItem? item,
    required bool playing,
    required bool buffering,
    required Duration position,
    required Duration duration,
  }) {
    if (!trakt.playbackSyncEnabled ||
        item == null ||
        duration <= Duration.zero ||
        buffering ||
        (item.type != 'Episode' && item.type != 'Movie')) {
      return;
    }
    if (_itemId != item.id) {
      _itemId = item.id;
      _lastPlaying = null;
      _lastSent = null;
    }
    if (!playing && _lastPlaying != true) return;
    final now = DateTime.now();
    if (_lastPlaying == playing &&
        (!playing || now.difference(_lastSent!) < _refreshInterval)) {
      return;
    }
    _lastPlaying = playing;
    _lastSent = now;
    _enqueueScrobble(
      item: item,
      playing: playing,
      stop: false,
      position: position,
      duration: duration,
    );
  }

  /// Sends a final `/scrobble/stop` update and awaits completion when exiting.
  Future<void> flushStop({
    required MediaItem? item,
    required Duration position,
    required Duration duration,
  }) async {
    if (trakt.playbackSyncEnabled &&
        item != null &&
        duration > Duration.zero &&
        (item.type == 'Episode' || item.type == 'Movie') &&
        _itemId == item.id &&
        _lastPlaying != null) {
      _lastPlaying = false;
      _lastSent = DateTime.now();
      _enqueueScrobble(
        item: item,
        playing: false,
        stop: true,
        position: position,
        duration: duration,
      );
    }
    await _operation;
  }
}
