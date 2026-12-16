import 'dart:async';

import 'package:flutter/widgets.dart';

import '../../core/storage/app_preferences.dart';
import '../library/media_item.dart';
import '../library/media_server_repository.dart';
import '../library/tmdb_api.dart';
import 'forward_widgets.dart';
import '../servers/server.dart';
import '../servers/session_controller.dart';

class CupertinoHomeContentSnapshot {
  const CupertinoHomeContentSnapshot({
    required this.source,
    required this.connectionState,
    this.server,
    this.mediaItems = const [],
    this.tmdbItems = const [],
    this.statistics,
    this.error,
    this.refreshError,
  });

  final CupertinoHomeDataSourceConfiguration source;
  final ConnectionState connectionState;
  final Server? server;
  final List<MediaItem> mediaItems;
  final List<TmdbDiscoveryItem> tmdbItems;
  final ServerLibrarySummary? statistics;
  final Object? error;
  final Object? refreshError;

  bool get hasData =>
      mediaItems.isNotEmpty || tmdbItems.isNotEmpty || statistics != null;
  bool get isWaiting => connectionState == ConnectionState.waiting;
}

class CupertinoHomeContentController extends ChangeNotifier {
  CupertinoHomeContentController({
    required this.session,
    required String tmdbToken,
    this.preferences,
    required this._page,
    this._defaultServerId,
  }) : _tmdb = TmdbClient(token: tmdbToken, preferences: preferences) {
    session.addListener(_onServersChanged);
    ForwardWidgets.instance.addListener(_widgetsChanged);
    preferences?.addListener(_onTmdbPreferencesChanged);
    unawaited(refresh());
  }

  static const carouselKey = '__carousel__';

  final SessionController session;
  final AppPreferences? preferences;
  final _repository = MediaServerRepository();
  final TmdbClient _tmdb;
  final snapshots = <String, CupertinoHomeContentSnapshot>{};
  final _revisions = <String, int>{};
  CupertinoHomePageConfiguration _page;
  String? _defaultServerId;
  bool _disposed = false;
  String? _tmdbConfiguration;

  void update({
    required CupertinoHomePageConfiguration page,
    String? defaultServerId,
  }) {
    final changed =
        _configurationSignature(_page, _defaultServerId) !=
        _configurationSignature(page, defaultServerId);
    _page = page;
    _defaultServerId = defaultServerId;
    if (changed) unawaited(refresh(clearRemoved: true));
  }

  void _widgetsChanged() {
    for (final entry in snapshots.entries.toList()) {
      if (entry.value.source.provider == CupertinoHomeDataProvider.script) {
        snapshots.remove(entry.key);
        unawaited(load(entry.key, entry.value.source));
      }
    }
  }

  Future<void> refresh({bool clearRemoved = false, bool force = false}) async {
    final sources = <String, CupertinoHomeDataSourceConfiguration>{
      if (_page.carouselEnabled) carouselKey: _page.carouselSource,
      for (final component in _page.components)
        if (!component.hidden) component.id: component.dataSource,
    };
    if (clearRemoved) {
      snapshots.removeWhere((key, _) => !sources.containsKey(key));
      _revisions.removeWhere((key, _) => !sources.containsKey(key));
    }
    await Future.wait([
      for (final entry in sources.entries)
        load(entry.key, !clearRemoved && entry.value.provider == CupertinoHomeDataProvider.script
            ? snapshots[entry.key]?.source ?? entry.value : entry.value, force: force),
    ]);
  }

  Future<void> load(
    String key,
    CupertinoHomeDataSourceConfiguration source, {
    bool force = true,
  }) async {
    if (_disposed) return;
    final revision = (_revisions[key] ?? 0) + 1;
    _revisions[key] = revision;
    final oldSnapshot = snapshots[key];
    final previous =
        oldSnapshot?.source.toJson().toString() == source.toJson().toString()
        ? oldSnapshot
        : null;
    snapshots[key] = CupertinoHomeContentSnapshot(
      source: source,
      connectionState: ConnectionState.waiting,
      server: previous?.server,
      mediaItems: previous?.mediaItems ?? const [],
      tmdbItems: previous?.tmdbItems ?? const [],
      statistics: previous?.statistics,
    );
    notifyListeners();
    try {
      if (source.provider == CupertinoHomeDataProvider.server) {
        final server = _serverFor(source.serverId);
        if (server == null) throw StateError('页面组件没有可用的媒体服务器');
        if (source.serverSource == CupertinoHomeComponentSource.statistics) {
          final summary = await _repository.librarySummary(server);
          if (!summary.isReachable) throw StateError('资源统计暂不可用');
          if (!_accept(key, revision)) return;
          snapshots[key] = CupertinoHomeContentSnapshot(
            source: source,
            connectionState: ConnectionState.done,
            server: server,
            statistics: summary,
          );
          notifyListeners();
          return;
        }
        final items = await _loadServer(server, source);
        if (!_accept(key, revision)) return;
        snapshots[key] = CupertinoHomeContentSnapshot(
          source: source,
          connectionState: ConnectionState.done,
          server: server,
          mediaItems: items,
        );
      } else {
        final items = source.provider == CupertinoHomeDataProvider.script
            ? await ForwardWidgets.instance.load(source, _tmdb, force: force)
            : await _loadTmdb(source);
        if (!_accept(key, revision)) return;
        snapshots[key] = CupertinoHomeContentSnapshot(
          source: source,
          connectionState: ConnectionState.done,
          tmdbItems: items,
        );
      }
    } catch (error) {
      if (!_accept(key, revision)) return;
      final hasPrevious = previous?.hasData == true;
      snapshots[key] = CupertinoHomeContentSnapshot(
        source: source,
        connectionState: ConnectionState.done,
        server: previous?.server,
        mediaItems: previous?.mediaItems ?? const [],
        tmdbItems: previous?.tmdbItems ?? const [],
        statistics: previous?.statistics,
        error: hasPrevious ? null : error,
        refreshError: hasPrevious ? error : null,
      );
    }
    notifyListeners();
  }

  Server? _serverFor(String? requestedId) {
    if (requestedId != null) {
      return session.servers
          .where((server) => server.id == requestedId)
          .firstOrNull;
    }
    final id = _defaultServerId;
    return session.servers.where((server) => server.id == id).firstOrNull ??
        session.servers
            .where((server) => server.id == session.activeServer?.id)
            .firstOrNull ??
        session.servers.firstOrNull;
  }

  Future<List<MediaItem>> _loadServer(
    Server server,
    CupertinoHomeDataSourceConfiguration source,
  ) async {
    if (source.serverSource == CupertinoHomeComponentSource.library) {
      final libraryId = source.filterId;
      if (libraryId == null) throw StateError('请选择媒体库');
      final libraries = await _repository.libraries(server);
      final library = libraries
          .where((item) => item.id == libraryId)
          .firstOrNull;
      if (library == null) throw StateError('所选媒体库已不可用');
      final result = await _repository.items(
        server,
        libraryId,
        includeItemTypes: switch (library.collectionType) {
          'movies' => 'Movie',
          'tvshows' => 'Series',
          'music' => 'MusicAlbum',
          _ => 'Movie,Series,Video,MusicAlbum',
        },
        sortBy: 'DateCreated',
        descending: true,
        limit: 30,
      );
      return result.items;
    }
    final libraryId = source.filterId;
    if (libraryId != null) {
      final result = await _repository.items(
        server,
        libraryId,
        includeItemTypes: 'Movie,Series',
        sortBy: 'DateCreated',
        descending: true,
        limit: 30,
      );
      return result.items;
    }
    return switch (source.serverSource) {
      CupertinoHomeComponentSource.featured => _repository.recommendedItems(
        server,
      ),
      CupertinoHomeComponentSource.resume => _repository.resumeItems(server),
      CupertinoHomeComponentSource.latest => _repository.latestItems(server),
      CupertinoHomeComponentSource.library => const [],
      CupertinoHomeComponentSource.libraries => _repository.libraries(server),
      CupertinoHomeComponentSource.statistics => const [],
    };
  }

  Future<List<TmdbDiscoveryItem>> _loadTmdb(
    CupertinoHomeDataSourceConfiguration source,
  ) async {
    if (source.tmdbQuery == CupertinoHomeTmdbQuery.company &&
        source.tmdbMediaType == CupertinoHomeTmdbMediaType.series) {
      throw StateError('TMDB 剧集不支持出品公司筛选');
    }
    final category = switch (source.tmdbQuery) {
      CupertinoHomeTmdbQuery.trending => TmdbDiscoveryCategory.trending,
      CupertinoHomeTmdbQuery.nowPlaying => TmdbDiscoveryCategory.nowPlaying,
      CupertinoHomeTmdbQuery.topRated => TmdbDiscoveryCategory.movies,
      CupertinoHomeTmdbQuery.movies => TmdbDiscoveryCategory.movies,
      CupertinoHomeTmdbQuery.series => TmdbDiscoveryCategory.series,
      CupertinoHomeTmdbQuery.animation => TmdbDiscoveryCategory.animation,
      CupertinoHomeTmdbQuery.genre ||
      CupertinoHomeTmdbQuery.watchProvider ||
      CupertinoHomeTmdbQuery.company =>
        source.tmdbMediaType == CupertinoHomeTmdbMediaType.series
            ? TmdbDiscoveryCategory.series
            : TmdbDiscoveryCategory.movies,
    };
    final items = <TmdbDiscoveryItem>[];
    for (
      var page = source.page;
      page <= 500 && items.length < source.itemCount;
      page++
    ) {
      final batch = await _tmdb.discover(
        category,
        language: source.language,
        page: page,
        topRated: source.tmdbQuery == CupertinoHomeTmdbQuery.topRated,
        genreId: source.tmdbQuery == CupertinoHomeTmdbQuery.genre
            ? source.filterId
            : null,
        watchProviderId:
            source.tmdbQuery == CupertinoHomeTmdbQuery.watchProvider
            ? source.filterId
            : null,
        companyId: source.tmdbQuery == CupertinoHomeTmdbQuery.company
            ? source.filterId
            : null,
      );
      items.addAll(batch);
      if (batch.isEmpty) break;
    }
    return items.take(source.itemCount).toList(growable: false);
  }

  bool _accept(String key, int revision) =>
      !_disposed && _revisions[key] == revision;

  void _onServersChanged() {
    if (!_disposed) unawaited(refresh());
  }

  void _onTmdbPreferencesChanged() {
    final value = preferences;
    if (_disposed || value == null) return;
    final configuration =
        '${value.tmdbReadAccessToken}|${value.tmdbApiBaseUrl}|${value.tmdbLanguage}';
    if (_tmdbConfiguration == configuration) return;
    _tmdbConfiguration = configuration;
    unawaited(refresh());
  }

  String _configurationSignature(
    CupertinoHomePageConfiguration page,
    String? defaultServerId,
  ) => '$defaultServerId|${page.toJson()}';

  @override
  void dispose() {
    _disposed = true;
    session.removeListener(_onServersChanged);
    ForwardWidgets.instance.removeListener(_widgetsChanged);
    preferences?.removeListener(_onTmdbPreferencesChanged);
    _repository.dispose();
    _tmdb.dispose();
    super.dispose();
  }
}
