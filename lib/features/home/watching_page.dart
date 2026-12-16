import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/cupertino.dart' as cupertino;

import '../../app/cove_localizations.dart';
import '../../app/cove_cupertino_design.dart';
import '../../app/cove_design_system.dart';
import '../../app/cove_feedback.dart';
import '../../app/cove_modal.dart';
import '../../app/router.dart';
import '../../core/cache/cove_image_cache_manager.dart';
import '../../core/trakt/trakt_service.dart';
import '../../core/storage/app_preferences.dart';
import '../../ui/typography.dart';
import '../library/media_item.dart';
import '../library/cupertino_media_menu.dart';
import '../library/media_server_repository.dart';
import '../servers/server.dart';
import '../servers/server_icon_cache.dart';
import '../servers/session_controller.dart';
import 'media_rail.dart';
import 'cupertino_home_components.dart';
import 'trakt_calendar_page.dart';

class WatchingPage extends StatefulWidget {
  const WatchingPage({
    super.key,
    required this.server,
    this.initialSection = WatchingSection.nextUp,
  });
  final Server server;
  final WatchingSection initialSection;

  @override
  State<WatchingPage> createState() => _WatchingPageState();
}

class _WatchingPageState extends State<WatchingPage> {
  final _repository = MediaServerRepository();
  late Future<List<MediaItem>> _history;
  late Future<List<MediaItem>> _nextUp;
  late WatchingSection _section;
  Completer<void>? _requestAbort;

  @override
  void initState() {
    super.initState();
    _section = widget.initialSection;
    _reload();
  }

  void _reload() {
    final previous = _requestAbort;
    if (previous != null && !previous.isCompleted) previous.complete();
    final requestAbort = Completer<void>();
    _requestAbort = requestAbort;
    _history = _repository.watchHistory(
      widget.server,
      abortTrigger: requestAbort.future,
    );
    _nextUp = _repository.nextUpItems(
      widget.server,
      abortTrigger: requestAbort.future,
    );
  }

  Future<void> _refresh() async {
    setState(_reload);
    await Future.wait([_history, _nextUp]);
  }

  void _open(MediaItem item) => Navigator.of(context).pushNamed(
    AppRoutes.detail,
    arguments: ServerMediaItemArguments(server: widget.server, item: item),
  );

  @override
  void dispose() {
    final requestAbort = _requestAbort;
    if (requestAbort != null && !requestAbort.isCompleted) {
      requestAbort.complete();
    }
    _repository.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final showingNextUp = _section == WatchingSection.nextUp;
    final list = ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
      children: [
        CoveSegmentedControl<WatchingSection>(
          value: _section,
          items: [
            CoveSegmentedItem(
              value: WatchingSection.nextUp,
              icon: const Icon(Icons.skip_next_rounded),
              label: context.l10n.text('下一集'),
            ),
            CoveSegmentedItem(
              value: WatchingSection.history,
              icon: const Icon(Icons.history_rounded),
              label: context.l10n.text('观看记录'),
            ),
          ],
          onChanged: (value) => setState(() => _section = value),
        ),
        const SizedBox(height: 12),
        MediaRailSection(
          title: context.l10n.text(showingNextUp ? '下一集' : '观看记录'),
          server: widget.server,
          future: showingNextUp ? _nextUp : _history,
          onOpen: _open,
          onRetry: () => setState(_reload),
          showProgress: !showingNextUp,
          hideWhenEmpty: showingNextUp,
        ),
      ],
    );
    final interfaceStyle = CoveDesignSystemScope.of(context);
    if (interfaceStyle == CoveInterfaceStyle.cupertino) {
      return _buildCupertino(context, showingNextUp);
    }
    if (interfaceStyle == CoveInterfaceStyle.fluent) {
      return CovePageScaffold(title: context.l10n.text('观看管理'), body: list);
    }
    return Scaffold(
      appBar: AppBar(title: Text(context.l10n.text('观看管理'))),
      body: RefreshIndicator(onRefresh: _refresh, child: list),
    );
  }

  Widget _buildCupertino(BuildContext context, bool showingNextUp) {
    final future = showingNextUp ? _nextUp : _history;
    return CoveCupertinoPage(
      title: context.l10n.text('观看'),
      role: CoveCupertinoPageRole.standard,
      onRefresh: _refresh,
      children: [
        CoveSegmentedControl<WatchingSection>(
          value: _section,
          items: [
            CoveSegmentedItem(
              value: WatchingSection.nextUp,
              label: context.l10n.text('下一集'),
            ),
            CoveSegmentedItem(
              value: WatchingSection.history,
              label: context.l10n.text('观看记录'),
            ),
          ],
          onChanged: (value) => setState(() => _section = value),
        ),
        const SizedBox(height: 18),
        CoveCupertinoSectionTitle(
          context.l10n.text(showingNextUp ? '下一集' : '观看记录'),
        ),
        FutureBuilder<List<MediaItem>>(
          future: future,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return const Padding(
                padding: EdgeInsets.all(32),
                child: cupertino.CupertinoActivityIndicator(),
              );
            }
            if (snapshot.hasError) {
              return CoveCupertinoStatus(
                message: context.l10n.text('暂时无法加载观看内容'),
                onRetry: () => setState(_reload),
              );
            }
            final items = snapshot.data ?? const <MediaItem>[];
            if (items.isEmpty) {
              return CoveCupertinoStatus(
                message: context.l10n.text(
                  showingNextUp ? '暂无下一集内容' : '暂无观看记录',
                ),
              );
            }
            return Column(
              children: [
                for (final item in items)
                  _WatchingLandscapeRow(
                    server: widget.server,
                    item: item,
                    showResumePosition: !showingNextUp,
                    showLastPlayed: !showingNextUp,
                    onOpen: () => _open(item),
                  ),
              ],
            );
          },
        ),
      ],
    );
  }
}

enum WatchingSection { nextUp, history }

enum _CupertinoWatchingSection {
  continueWatching,
  favorites,
  following,
  statistics,
}

class _WatchingStatisticsSource {
  const _WatchingStatisticsSource({
    required this.server,
    this.items = const [],
    this.failed = false,
  });

  final Server server;
  final List<MediaItem> items;
  final bool failed;
}

enum _WatchingItemAction { favorite, played, removeResume }

class CupertinoWatchingPage extends StatefulWidget {
  const CupertinoWatchingPage({
    super.key,
    required this.session,
    required this.trakt,
    required this.preferences,
  });

  final SessionController session;
  final TraktService trakt;
  final AppPreferences preferences;

  @override
  State<CupertinoWatchingPage> createState() => _CupertinoWatchingPageState();
}

class _CupertinoWatchingPageState extends State<CupertinoWatchingPage> {
  final _repository = MediaServerRepository();
  final _calendarKey = GlobalKey<TraktCalendarViewState>();
  var _section = _CupertinoWatchingSection.continueWatching;
  bool? _groupByServer;
  bool get _grouped =>
      _groupByServer ?? !CoveCupertinoLayout.usesAndroidStyle(context);
  String? _selectedServerId;
  final Set<String> _expandedServerIds = {};
  Completer<void>? _requestAbort;
  Map<String, Future<List<MediaItem>>> _continueWatching = const {};
  Map<String, Future<List<MediaItem>>> _favorites = const {};
  Future<CalendarServerShows>? _calendarShowsRequest;
  late Future<List<_WatchingStatisticsSource>> _statistics;
  bool _statisticsDirty = false;
  final Map<String, List<MediaItem>> _cachedItems = {};
  final Set<String> _refreshingSources = {};
  final Set<String> _failedSources = {};

  @override
  void initState() {
    super.initState();
    _selectedServerId = widget.session.activeServer?.id;
    _expandedServerIds.addAll(widget.session.servers.map((server) => server.id));
    _reload();
  }

  void _reload() {
    _calendarShowsRequest = null;
    final previous = _requestAbort;
    if (previous != null && !previous.isCompleted) previous.complete();
    final abort = Completer<void>();
    _requestAbort = abort;
    final servers = List<Server>.of(widget.session.servers);
    _continueWatching = {};
    _favorites = {};
    for (final section in const [
      _CupertinoWatchingSection.continueWatching,
      _CupertinoWatchingSection.favorites,
    ]) {
      for (final server in servers) {
        _startSourceLoad(
          section,
          server,
          abortTrigger: abort.future,
          notify: false,
        );
      }
    }
    _statistics = _loadStatistics(servers, abort.future);
    _statisticsDirty = false;
  }

  Future<List<_WatchingStatisticsSource>> _loadStatistics(
    List<Server> servers,
    Future<void> abortTrigger,
  ) async {
    return Future.wait(
      servers.map((server) async {
        try {
          final results = await Future.wait([
            _statisticsRequest(
              _repository
                  .watchHistory(server, maxItems: 500, abortTrigger: abortTrigger)
                  .timeout(const Duration(seconds: 20)),
            ),
            _statisticsRequest(
              (_continueWatching[server.id] ??
                      Future.value(const <MediaItem>[]))
                  .timeout(const Duration(seconds: 20)),
            ),
          ]);
          final itemsById = <String, MediaItem>{};
          for (final item in [...results[0].items, ...results[1].items]) {
            itemsById[item.id] = item;
          }
          final items = itemsById.values.toList(growable: false)
            ..sort(
              (left, right) => (right.lastPlayedAt ?? DateTime(0)).compareTo(
                left.lastPlayedAt ?? DateTime(0),
              ),
            );
          return _WatchingStatisticsSource(
            server: server,
            items: items,
            failed: results.any((result) => result.failed),
          );
        } on Object {
          return _WatchingStatisticsSource(server: server, failed: true);
        }
      }),
    );
  }

  static Future<({List<MediaItem> items, bool failed})> _statisticsRequest(
    Future<List<MediaItem>> request,
  ) async {
    try {
      return (items: await request, failed: false);
    } on Object {
      return (items: const <MediaItem>[], failed: true);
    }
  }

  static Future<T> _observe<T>(Future<T> future) {
    future.then<void>((_) {}, onError: (Object _, StackTrace _) {});
    return future;
  }

  Future<void> _refresh() async {
    if (_section == _CupertinoWatchingSection.following) {
      await _calendarKey.currentState?.refresh();
      return;
    }
    if (_section == _CupertinoWatchingSection.statistics) {
      setState(_reload);
      await _statistics;
      return;
    }
    final futures = <Future<List<MediaItem>>>[];
    for (final server in List<Server>.of(widget.session.servers)) {
      futures.add(_startSourceLoad(_section, server));
    }
    for (final future in futures) {
      try {
        await future;
      } on Object {
        // 每个服务器分组独立显示错误，离线来源不阻塞其余来源刷新。
      }
    }
  }

  Future<CalendarServerShows> _calendarShows(bool forceRefresh) {
    if (forceRefresh) _calendarShowsRequest = null;
    return _calendarShowsRequest ??= _loadCalendarShows();
  }

  Future<void> _playCalendarEpisode(
    TraktEpisode episode,
    bool Function() isCurrent,
  ) async {
    final tmdbId = episode.showId;
    if (tmdbId == null || tmdbId <= 0) return;
    final activeServer = widget.session.activeServer;
    final servers = widget.session.servers;
    final title = episode.showTitle;
    final result = await _repository.searchOtherPlaybackSources(
      [
        ?activeServer,
        ...servers.where((server) => server.id != activeServer?.id),
      ],
      reference: MediaItem(
        id: 'tmdb:$tmdbId:${episode.season}:${episode.number}',
        name: episode.title,
        type: 'Episode',
        isFolder: false,
        isVirtual: true,
        seriesName: title,
        parentIndexNumber: episode.season,
        indexNumber: episode.number,
      ),
      titleTerms: {title},
      seriesTmdbId: '$tmdbId',
      requireSeriesTmdbMatch: true,
    ).last;
    if (!mounted ||
        !isCurrent() ||
        _section != _CupertinoWatchingSection.following ||
        ModalRoute.of(context)?.isCurrent == false) {
      return;
    }
    final match = result.entries.firstOrNull;
    if (match == null) {
      showCoveFeedback(
        context,
        context.l10n.text(result.unavailableServers > 0
            ? '部分媒体服务器不可用，暂未找到本集'
            : '媒体库中未找到本集'),
      );
      return;
    }
    await Navigator.of(context, rootNavigator: true).pushNamed(
      AppRoutes.detail,
      arguments: ServerMediaItemArguments(
        server: match.server,
        item: match.item,
        autoplay: true,
      ),
    );
  }

  Future<CalendarServerShows> _loadCalendarShows() async {
    final sources = widget.preferences.calendarServerSources;
    final shows = <int, TraktTrackedShow>{};
    var failedSources = 0;
    for (final server in List<Server>.of(widget.session.servers)) {
      for (final source in sources) {
        try {
          final items = switch (source) {
            CalendarServerSource.continueWatching =>
              await _repository.resumeItems(server),
            CalendarServerSource.recentHistory =>
              await _repository.watchHistory(server, maxItems: 100),
            CalendarServerSource.favorites =>
              await _repository.calendarFavoriteSeries(server),
          };
          final seriesById = <String, Future<MediaDetail>>{};
          for (final item in items) {
            final MediaItem series;
            if (item.isSeries) {
              series = item;
            } else if (item.type == 'Episode' && item.seriesId != null) {
              series = await (seriesById[item.seriesId!] ??= _repository.detail(
                server,
                item.seriesId!,
              ));
            } else {
              continue;
            }
            final tmdbId = int.tryParse(series.tmdbId ?? '');
            if (tmdbId == null || tmdbId <= 0) continue;
            final tvdbId = int.tryParse(
              series.providerIds.entries
                      .where(
                        (entry) =>
                            entry.key.toLowerCase() == 'tvdb' ||
                            entry.key.toLowerCase() == 'thetvdb',
                      )
                      .firstOrNull
                      ?.value ??
                  '',
            );
            shows.putIfAbsent(
              tmdbId,
              () => TraktTrackedShow(
                tmdbId: tmdbId,
                traktId: null,
                title: series.name,
                year: series.year,
                tvdbId: tvdbId,
              ),
            );
          }
        } on Object {
          failedSources++;
        }
      }
    }
    return CalendarServerShows(
      shows: List.unmodifiable(shows.values),
      failedSources: failedSources,
    );
  }

  Future<List<MediaItem>> _startSourceLoad(
    _CupertinoWatchingSection section,
    Server server, {
    Future<void>? abortTrigger,
    bool notify = true,
  }) {
    final key = _sourceKey(section, server);
    if (section == _CupertinoWatchingSection.continueWatching) {
      _statisticsDirty = true;
    }
    final future = _observe(switch (section) {
      _CupertinoWatchingSection.continueWatching => _repository.resumeItems(
        server,
        abortTrigger: abortTrigger,
      ),
      _CupertinoWatchingSection.following => throw StateError(
        '追更日历不使用媒体服务器数据源',
      ),
      _CupertinoWatchingSection.statistics => throw StateError(
        '观看统计不使用单服务器数据源',
      ),
      _CupertinoWatchingSection.favorites => _repository.favorites(
        server,
        includeItemTypes: 'Movie,Series,Episode,Video',
        abortTrigger: abortTrigger,
      ),
    });
    _futuresFor(section)[server.id] = future;
    _refreshingSources.add(key);
    _failedSources.remove(key);
    if (notify && mounted) setState(() {});
    future.then<void>(
      (items) {
        if (!mounted || _futuresFor(section)[server.id] != future) return;
        setState(() {
          _cachedItems[key] = items;
          _refreshingSources.remove(key);
          _failedSources.remove(key);
        });
      },
      onError: (Object _, StackTrace _) {
        if (!mounted || _futuresFor(section)[server.id] != future) return;
        setState(() {
          _refreshingSources.remove(key);
          _failedSources.add(key);
        });
      },
    );
    return future;
  }

  Map<String, Future<List<MediaItem>>> _futuresFor(
    _CupertinoWatchingSection section,
  ) => switch (section) {
    _CupertinoWatchingSection.continueWatching => _continueWatching,
    _CupertinoWatchingSection.following => throw StateError('追更日历不使用媒体服务器数据源'),
    _CupertinoWatchingSection.statistics => throw StateError('观看统计不使用单服务器数据源'),
    _CupertinoWatchingSection.favorites => _favorites,
  };

  String _sourceKey(_CupertinoWatchingSection section, Server server) =>
      '${section.name}:${server.id}';

  void _retrySource(Server server) {
    _startSourceLoad(_section, server);
  }

  Future<List<MediaItem>> _futureFor(Server server) => switch (_section) {
    _CupertinoWatchingSection.continueWatching =>
      _continueWatching[server.id] ?? Future.value(const <MediaItem>[]),
    _CupertinoWatchingSection.following => throw StateError('追更日历不使用媒体服务器数据源'),
    _CupertinoWatchingSection.statistics => throw StateError('观看统计不使用单服务器数据源'),
    _CupertinoWatchingSection.favorites =>
      _favorites[server.id] ?? Future.value(const <MediaItem>[]),
  };

  Server? get _selectedServer {
    final servers = widget.session.servers;
    return servers
            .where((server) => server.id == _selectedServerId)
            .firstOrNull ??
        servers.firstOrNull;
  }

  Future<void> _showServerPicker() async {
    final servers = widget.session.servers;
    Widget buildPicker(
      BuildContext sheetContext,
      ScrollController? scrollController,
    ) => CoveModalSheetContent(
        title: '选择服务器',
        showDragHandle: true,
        scrollController: scrollController,
        contentPadding: const EdgeInsets.fromLTRB(16, 0, 16, 18),
        content: Column(
          children: [
            for (final (index, server) in servers.indexed)
              CoveCupertinoGroupedRow(
                first: index == 0,
                last: index == servers.length - 1,
                child: cupertino.CupertinoButton(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 11,
                  ),
                  onPressed: () => Navigator.pop(sheetContext, server),
                  child: Row(
                    children: [
                      _serverIcon(server, 26),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          server.displayName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: CoveCupertinoColors.primaryText(sheetContext),
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      if (server.id == _selectedServer?.id)
                        Icon(
                          cupertino.CupertinoIcons.check_mark,
                          color: CoveCupertinoColors.selectionAccent(context),
                        ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      );
    final selected = await showCoveAdaptiveSheet<Server>(
      context,
      barrierLabel: '关闭服务器选择',
      builder: (sheetContext) => buildPicker(sheetContext, null),
      snapBuilder: (sheetContext, controller) =>
          buildPicker(sheetContext, controller),
    );
    if (!mounted || selected == null) return;
    setState(() => _selectedServerId = selected.id);
  }

  void _open(Server server, MediaItem item) => Navigator.of(context).pushNamed(
    AppRoutes.detail,
    arguments: ServerMediaItemArguments(server: server, item: item),
  );

  @override
  void dispose() {
    final requestAbort = _requestAbort;
    if (requestAbort != null && !requestAbort.isCompleted) {
      requestAbort.complete();
    }
    _repository.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final servers = widget.session.servers;
    return CoveCupertinoPage(
      title: '',
      header: _header(context),
      onRefresh: _refresh,
      children: [
        if (_section == _CupertinoWatchingSection.following)
          TraktCalendarView(
            key: _calendarKey,
            trakt: widget.trakt,
            preferences: widget.preferences,
            serverShows: _calendarShows,
            playLibraryEpisode: servers.isEmpty ? null : _playCalendarEpisode,
          )
        else if (_section == _CupertinoWatchingSection.statistics)
          _statisticsView(context)
        else if (servers.isEmpty)
          const CoveCupertinoStatus(message: '添加媒体来源后，这里会显示观看内容')
        else if (_section == _CupertinoWatchingSection.continueWatching &&
            !_grouped)
          _mergedContinueWatching(servers)
        else if (_section == _CupertinoWatchingSection.continueWatching)
          for (final server in servers) _serverGroup(context, server)
        else
          _selectedServerContent(context),
      ],
    );
  }

  Widget _header(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Row(
      children: [
        if (CoveCupertinoLayout.usesAndroidStyle(context))
          Expanded(
            child: Text(
              context.l10n.text('观看'),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: CoveCupertinoTypography.rootTitle(context),
            ),
          ),
        Flexible(
          fit: CoveCupertinoLayout.usesAndroidStyle(context)
              ? FlexFit.loose
              : FlexFit.tight,
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            clipBehavior: Clip.none,
            child: _modeBar(context),
          ),
        ),
        if (_section == _CupertinoWatchingSection.continueWatching) ...[
          const SizedBox(width: 8),
          CoveCupertinoGlassIconButton(
            icon: _grouped
                ? cupertino.CupertinoIcons.list_bullet
                : cupertino.CupertinoIcons.square_grid_2x2,
            label: _grouped ? '合并为列表' : '按服务器分组',
            onPressed: () => setState(() => _groupByServer = !_grouped),
          ),
        ] else if (_section == _CupertinoWatchingSection.favorites) ...[
          const SizedBox(width: 8),
          _serverPickerButton(context),
        ],
      ],
    ),
  );

  Widget _modeBar(BuildContext context) {
    const options = <(_CupertinoWatchingSection, IconData, String)>[
      (
        _CupertinoWatchingSection.continueWatching,
        cupertino.CupertinoIcons.clock,
        '继续观看',
      ),
      (
        _CupertinoWatchingSection.favorites,
        cupertino.CupertinoIcons.heart,
        '收藏',
      ),
      (
        _CupertinoWatchingSection.following,
        cupertino.CupertinoIcons.arrow_clockwise,
        '追更',
      ),
      (
        _CupertinoWatchingSection.statistics,
        cupertino.CupertinoIcons.chart_bar,
        '统计',
      ),
    ];
    final active = options.firstWhere((item) => item.$1 == _section);
    final ink = cupertino.CupertinoColors.label.resolveFrom(context);
    Future<void> showSectionMenu(BuildContext anchorContext) async {
      final selected =
          await showCoveCupertinoAnchoredMenu<_CupertinoWatchingSection>(
            context,
            anchorContext: anchorContext,
            barrierLabel: context.l10n.text('关闭选项'),
            items: [
              for (final item in options)
                CoveCupertinoAnchoredMenuItem(
                  value: item.$1,
                  icon: item.$2,
                  label: context.l10n.text(item.$3),
                  selected: item.$1 == _section,
                ),
            ],
          );
      if (!mounted || selected == null) return;
      setState(() {
        _section = selected;
        final abort = _requestAbort;
        if (selected == _CupertinoWatchingSection.statistics &&
            _statisticsDirty &&
            abort != null) {
          _statistics = _loadStatistics(
            List<Server>.of(widget.session.servers),
            abort.future,
          );
          _statisticsDirty = false;
        }
      });
    }

    return CoveCupertinoMenuAnchor(
      enabled: CoveCupertinoLayout.usesAndroidStyle(context),
      onPointerOpen: showSectionMenu,
      builder: (anchorContext) => Semantics(
        label: context.l10n.text('切换观看分类'),
        value: context.l10n.text(active.$3),
        child: CoveCupertinoFloatingSurface(
          borderRadius: BorderRadius.circular(22),
          child: cupertino.CupertinoButton(
            minimumSize: const Size(0, 44),
            padding: const EdgeInsets.symmetric(horizontal: 14),
            onPressed: () => showSectionMenu(anchorContext),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(active.$2, size: 20, color: ink),
                const SizedBox(width: 8),
                Text(
                  context.l10n.text(active.$3),
                  style: TextStyle(
                    color: ink,
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(width: 8),
                Icon(cupertino.CupertinoIcons.chevron_down, size: 14, color: ink),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _statisticsView(BuildContext context) =>
      FutureBuilder<List<_WatchingStatisticsSource>>(
        future: _statistics,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Padding(
              padding: EdgeInsets.all(32),
              child: cupertino.CupertinoActivityIndicator(),
            );
          }
          if (snapshot.hasError) {
            return CoveCupertinoStatus(
              message: '暂时无法加载观看统计',
              onRetry: () => setState(_reload),
            );
          }
          final sources = snapshot.data ?? const <_WatchingStatisticsSource>[];
          if (sources.isEmpty) {
            return const CoveCupertinoStatus(message: '添加媒体来源后，这里会显示观看统计');
          }
          final failedSources = sources.where((source) => source.failed).toList();
          // Server history only exposes last-played timestamps, not elapsed
          // playback time. Count only timestamped activity; never infer minutes
          // from the media runtime metadata.
          final entries = [
            for (final source in sources)
              for (final item in source.items)
                if (item.lastPlayedAt != null)
                  _WatchingHistoryEntry(server: source.server, item: item),
          ]..sort(
              (left, right) => right.item.lastPlayedAt!.compareTo(
                left.item.lastPlayedAt!,
              ),
            );
          if (entries.isEmpty) {
            return Column(
              children: [
                if (failedSources.isNotEmpty)
                  _statisticsFailureStatus(failedSources),
                if (failedSources.length < sources.length)
                  CoveCupertinoStatus(
                    message: failedSources.isEmpty
                        ? '暂无可统计的观看记录'
                        : '已完整加载的来源暂无可统计的观看记录',
                  ),
              ],
            );
          }
          final activeDays = entries
              .map((entry) => entry.item.lastPlayedAt!.toLocal())
              .map((value) => DateTime(value.year, value.month, value.day))
              .toSet()
              .length;
          // Keep counts grouped by source and title; don't merge bare IDs or
          // equal titles across servers into a single item identity.
          final top = <(String, String), (String, int)>{};
          for (final entry in entries) {
            final item = entry.item;
            final title = item.seriesName?.trim().isNotEmpty == true
                ? item.seriesName!.trim()
                : item.name;
            final key = (entry.server.id, title);
            final sourceTitle = '${entry.server.displayName} · $title';
            top[key] = (sourceTitle, (top[key]?.$2 ?? 0) + 1);
          }
          final topEntries = top.values
              .map((value) => MapEntry(value.$1, value.$2))
              .toList()
            ..sort((left, right) => right.value.compareTo(left.value));
          final availableSources = sources
              .where((source) => !source.failed)
              .length;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (failedSources.isNotEmpty)
                _statisticsFailureStatus(failedSources),
              _statisticsOverview(
                context,
                entryCount: entries.length,
                activeDays: activeDays,
                availableSources: availableSources,
                sourceCount: sources.length,
              ),
              CoveCupertinoSectionTitle('来源媒体条目计数'),
              _topContentRanking(context, topEntries.take(5).toList()),
              const SizedBox(height: 22),
              _recentStatisticsList(context, entries, sources),
            ],
          );
        },
      );

  Widget _statisticsFailureStatus(List<_WatchingStatisticsSource> sources) =>
      CoveCupertinoStatus(
        message:
            '以下来源的观看记录部分或全部加载失败：${sources.map((source) => source.server.displayName).join('、')}',
        onRetry: () => setState(_reload),
      );

  Widget _statisticsOverview(
    BuildContext context, {
    required int entryCount,
    required int activeDays,
    required int availableSources,
    required int sourceCount,
  }) => CoveCupertinoGroupedSurface(
    child: Padding(
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: cupertino.CupertinoColors.tertiarySystemFill
                      .resolveFrom(context),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  cupertino.CupertinoIcons.chart_bar,
                  size: 19,
                  color: cupertino.CupertinoColors.label.resolveFrom(context),
                ),
              ),
              const SizedBox(width: 10),
              Text('观看概览', style: CoveCupertinoTypography.body(context)),
            ],
          ),
          const SizedBox(height: 14),
          Text(
            '$entryCount',
            maxLines: 1,
            overflow: TextOverflow.fade,
            softWrap: false,
            style: TextStyle(
              color: cupertino.CupertinoColors.label.resolveFrom(context),
              fontSize: 32,
              fontWeight: FontWeight.w700,
              letterSpacing: 0,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          Text(
            '条近期媒体记录 · 基于服务器最近观看时间，不代表完整播放次数或实际时长',
            style: CoveCupertinoTypography.metadata(context),
          ),
          const SizedBox(height: 22),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: _statisticsMetric(context, '$entryCount', '记录条目'),
              ),
              _statisticsMetricDivider(context),
              Expanded(
                child: _statisticsMetric(context, '$activeDays', '活跃天数'),
              ),
              _statisticsMetricDivider(context),
              Expanded(
                child: _statisticsMetric(
                  context,
                  availableSources == sourceCount
                      ? '$availableSources'
                      : '$availableSources/$sourceCount',
                  availableSources == sourceCount ? '统计来源' : '完整来源',
                ),
              ),
            ],
          ),
        ],
      ),
    ),
  );

  Widget _statisticsMetric(BuildContext context, String value, String label) =>
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            value,
            maxLines: 1,
            style: TextStyle(
              color: cupertino.CupertinoColors.label.resolveFrom(context),
              fontSize: 18,
              fontWeight: FontWeight.w700,
              letterSpacing: 0,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          const SizedBox(height: 3),
          Text(label, style: CoveCupertinoTypography.metadata(context)),
        ],
      );

  Widget _statisticsMetricDivider(BuildContext context) => Container(
    width: .5,
    height: 38,
    margin: const EdgeInsets.symmetric(horizontal: 12),
    color: cupertino.CupertinoColors.separator.resolveFrom(context),
  );

  Widget _topContentRanking(
    BuildContext context,
    List<MapEntry<String, int>> entries,
  ) {
    final highest = entries.first.value;
    return CoveCupertinoGroupedSurface(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 15, 16, 16),
        child: Column(
          children: [
            for (var index = 0; index < entries.length; index++) ...[
              if (index > 0) const SizedBox(height: 15),
              Row(
                children: [
                  SizedBox(
                    width: 24,
                    child: Text(
                      '${index + 1}',
                      style: TextStyle(
                        color: index == 0
                            ? CoveCupertinoColors.selectionAccent(context)
                            : cupertino.CupertinoColors.secondaryLabel
                                  .resolveFrom(context),
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                  Expanded(
                    child: Text(
                      entries[index].key,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: CoveCupertinoTypography.body(context),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Text(
                    '${entries[index].value} 条',
                    style: CoveCupertinoTypography.metadata(context),
                  ),
                ],
              ),
              const SizedBox(height: 7),
              Padding(
                padding: const EdgeInsets.only(left: 24),
                child: ClipRSuperellipse(
                  borderRadius: BorderRadius.circular(3),
                  child: SizedBox(
                    height: 5,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        ColoredBox(
                          color: cupertino.CupertinoColors.systemGrey5
                              .resolveFrom(context),
                        ),
                        FractionallySizedBox(
                          alignment: Alignment.centerLeft,
                          widthFactor: entries[index].value / highest,
                          child: ColoredBox(
                            color: CoveCupertinoColors.selectionAccent(context),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _viewAllHistoryButton(
    BuildContext context,
    List<_WatchingStatisticsSource> sources,
  ) => cupertino.CupertinoButton(
    minimumSize: const Size(0, 32),
    padding: const EdgeInsets.only(left: 8),
    onPressed: () => Navigator.of(context).push(
      cupertino.CupertinoPageRoute<void>(
        builder: (_) => _WatchingHistoryBrowsePage(
          entries: _historyEntries(sources),
          failedSources: [
            for (final source in sources)
              if (source.failed) source.server.displayName,
          ],
        ),
      ),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          '查看全部',
          style: TextStyle(
            color: cupertino.CupertinoColors.label.resolveFrom(context),
            fontSize: 12,
            fontWeight: FontWeight.w600,
            letterSpacing: 0,
          ),
        ),
        const SizedBox(width: 2),
        Icon(
          cupertino.CupertinoIcons.chevron_forward,
          size: 13,
          color: cupertino.CupertinoColors.secondaryLabel.resolveFrom(context),
        ),
      ],
    ),
  );

  List<_WatchingHistoryEntry> _historyEntries(
    List<_WatchingStatisticsSource> sources,
  ) {
    final entries = [
      for (final source in sources)
        for (final item in source.items)
          _WatchingHistoryEntry(server: source.server, item: item),
    ];
    entries.sort(
      (left, right) => (right.item.lastPlayedAt ?? DateTime(0)).compareTo(
        left.item.lastPlayedAt ?? DateTime(0),
      ),
    );
    return entries;
  }

  Widget _recentStatisticsList(
    BuildContext context,
    List<_WatchingHistoryEntry> entries,
    List<_WatchingStatisticsSource> sources,
  ) => CoveCupertinoGroupedSurface(
    child: Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '最近观看',
                  style: CoveCupertinoTypography.body(context).copyWith(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              _viewAllHistoryButton(context, sources),
            ],
          ),
          const SizedBox(height: 4),
          for (final entry in entries.take(4))
            _recentStatisticsItem(context, entry),
        ],
      ),
    ),
  );

  Widget _recentStatisticsItem(
    BuildContext context,
    _WatchingHistoryEntry entry,
  ) {
    final item = entry.item;
    final series = item.seriesName?.trim();
    final title = series == null || series.isEmpty ? item.name : series;
    final episode = _watchingEpisodeLabel(item);
    return CupertinoMediaMenu(
      server: entry.server,
      item: item,
      onChanged: () => _refreshAfterAction(entry.server),
      onOtherPlatformLongPress: () => _showItemActions(entry.server, item),
      child: cupertino.CupertinoButton(
        minimumSize: Size.zero,
        padding: const EdgeInsets.symmetric(vertical: 8),
        alignment: Alignment.centerLeft,
        onPressed: () => _open(entry.server, item),
        child: Row(
          children: [
            SizedBox(
              width: 44,
              height: 62,
              child: CoveCupertinoMediaImage(
                server: entry.server,
                item: item,
                borderRadius: BorderRadius.circular(8),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    [title, ?episode].join(' · '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: CoveCupertinoTypography.body(context).copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${entry.server.displayName} · ${_watchingHistoryDateLabel(item.lastPlayedAt)}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: CoveCupertinoTypography.metadata(context),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _serverPickerButton(BuildContext context) => cupertino.CupertinoButton(
    minimumSize: const Size.square(CoveCupertinoTokens.controlSize),
    padding: EdgeInsets.zero,
    onPressed: _showServerPicker,
    child: CoveCupertinoFloatingSurface(
      shape: BoxShape.circle,
      child: SizedBox.square(
        dimension: CoveCupertinoTokens.controlSize,
        child: Center(
          child: _selectedServer == null
              ? const Icon(cupertino.CupertinoIcons.cloud, size: 21)
              : _serverIcon(_selectedServer!, 25),
        ),
      ),
    ),
  );

  Widget _serverGroup(BuildContext context, Server server) =>
      FutureBuilder<List<MediaItem>>(
        future: _futureFor(server),
        initialData: _cachedItems[_sourceKey(_section, server)],
        builder: (context, snapshot) {
          final key = _sourceKey(_section, server);
          final hasCachedValue = _cachedItems.containsKey(key);
          final items = hasCachedValue
              ? _cachedItems[key]!
              : snapshot.data ?? const <MediaItem>[];
          final expanded = _expandedServerIds.contains(server.id);
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _sourceHeading(
                context,
                server,
                count: hasCachedValue ||
                        (snapshot.connectionState == ConnectionState.done &&
                            !snapshot.hasError)
                    ? items.length
                    : null,
                expanded: expanded,
                onPressed: () => setState(() {
                  if (expanded) {
                    _expandedServerIds.remove(server.id);
                  } else {
                    _expandedServerIds.add(server.id);
                  }
                }),
              ),
              if (expanded && hasCachedValue && _failedSources.contains(key))
                _cachedSourceFailure(server),
              if (expanded)
                _serverContent(
                  context,
                  server,
                  snapshot,
                  hasCachedValue: hasCachedValue,
                ),
              const SizedBox(height: 6),
            ],
          );
        },
      );

  Widget _selectedServerContent(BuildContext context) {
    final server = _selectedServer;
    if (server == null) {
      return const CoveCupertinoStatus(message: '没有可用的媒体服务器');
    }
    return FutureBuilder<List<MediaItem>>(
      future: _futureFor(server),
      initialData: _cachedItems[_sourceKey(_section, server)],
      builder: (context, snapshot) {
        final key = _sourceKey(_section, server);
        final hasCachedValue = _cachedItems.containsKey(key);
        final items = hasCachedValue
            ? _cachedItems[key]!
            : snapshot.data ?? const <MediaItem>[];
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _sourceHeading(context, server),
            if (hasCachedValue && _failedSources.contains(key))
              _cachedSourceFailure(server),
            if (_section == _CupertinoWatchingSection.favorites &&
                (snapshot.connectionState == ConnectionState.done ||
                    hasCachedValue) &&
                (!snapshot.hasError || hasCachedValue) &&
                items.isNotEmpty)
              _favoriteGroups(context, server, items)
            else
              _serverContent(
                context,
                server,
                snapshot,
                hasCachedValue: hasCachedValue,
              ),
          ],
        );
      },
    );
  }

  Widget _mergedContinueWatching(List<Server> servers) {
    final entries = <({Server server, MediaItem item})>[];
    final failedServers = <Server>[];
    var loading = false;
    for (final server in servers) {
      final key = _sourceKey(_CupertinoWatchingSection.continueWatching, server);
      loading = loading || _refreshingSources.contains(key);
      if (_failedSources.contains(key)) failedServers.add(server);
      final items = _cachedItems[key];
      if (items != null) {
        entries.addAll(items.map((item) => (server: server, item: item)));
      }
    }
    entries.sort(
      (left, right) => (right.item.lastPlayedAt ?? DateTime(0)).compareTo(
        left.item.lastPlayedAt ?? DateTime(0),
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < entries.length; i++)
          _landscapeRow(
            entries[i].server,
            entries[i].item,
            featured: i == 0 && CoveCupertinoLayout.usesAndroidStyle(context),
          ),
        for (final server in failedServers) _mergedSourceFailureStatus(server),
        if (loading)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 20),
            child: Center(child: cupertino.CupertinoActivityIndicator()),
          ),
        if (entries.isEmpty && !loading && failedServers.isEmpty)
          const CoveCupertinoStatus(message: '暂无继续观看内容'),
      ],
    );
  }

  Widget _cachedSourceFailure(Server server) => CoveCupertinoStatus(
    message: '${server.displayName}刷新失败，显示上次结果',
    onRetry: () => _retrySource(server),
  );

  Widget _mergedSourceFailureStatus(Server server) {
    final key = _sourceKey(_CupertinoWatchingSection.continueWatching, server);
    return CoveCupertinoStatus(
      message: _cachedItems.containsKey(key)
          ? '${server.displayName}加载失败，显示上次结果'
          : '${server.displayName}加载失败',
      onRetry: () => _startSourceLoad(
        _CupertinoWatchingSection.continueWatching,
        server,
      ),
    );
  }

  Widget _sourceHeading(
    BuildContext context,
    Server server, {
    int? count,
    bool? expanded,
    VoidCallback? onPressed,
  }) {
    final key = _sourceKey(_section, server);
    final heading = Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        children: [
          _serverIcon(server, 30),
          const SizedBox(width: 11),
          Expanded(
            child: Text.rich(
              TextSpan(
                text: server.displayName,
                children: [
                  if (count != null)
                    TextSpan(
                      text: '  ($count)',
                      style: TextStyle(
                        color: cupertino.CupertinoColors.secondaryLabel
                            .resolveFrom(context),
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                ],
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: cupertino.CupertinoColors.label.resolveFrom(context),
                fontSize: 17,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          if (_failedSources.contains(key))
            Semantics(
              label: '${server.displayName}加载失败，重试',
              button: true,
              child: cupertino.CupertinoButton(
                minimumSize: const Size.square(44),
                padding: EdgeInsets.zero,
                onPressed: () => _retrySource(server),
                child: const Icon(cupertino.CupertinoIcons.refresh, size: 18),
              ),
            )
          else if (_refreshingSources.contains(key))
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 7),
              child: cupertino.CupertinoActivityIndicator(radius: 8),
            )
          else if (expanded != null)
            Icon(
              expanded
                  ? cupertino.CupertinoIcons.chevron_down
                  : cupertino.CupertinoIcons.chevron_forward,
              size: 16,
              color: cupertino.CupertinoColors.secondaryLabel.resolveFrom(
                context,
              ),
            ),
        ],
      ),
    );
    if (onPressed == null) return heading;
    return cupertino.CupertinoButton(
      minimumSize: const Size(0, 44),
      padding: EdgeInsets.zero,
      alignment: Alignment.centerLeft,
      onPressed: onPressed,
      child: heading,
    );
  }

  Widget _serverIcon(Server server, double size) {
    final icon = server.icon?.trim();
    return ClipOval(
      child: ColoredBox(
        color: cupertino.CupertinoColors.systemGrey5.resolveFrom(context),
        child: SizedBox.square(
          dimension: size,
          child: icon == null || icon.isEmpty
              ? _defaultServerIcon(server, size)
              : icon.startsWith('asset:')
              ? Image.asset(
                  icon.substring('asset:'.length),
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) => _defaultServerIcon(server, size),
                )
              : CachedNetworkImage(
                  imageUrl: icon,
                  httpHeaders: ServerIconCache.headersFor(server, icon),
                  cacheKey: ServerIconCache.keyFor(icon),
                  cacheManager: CoveImageCacheManager.instance,
                  fit: BoxFit.cover,
                  placeholder: (_, _) => _defaultServerIcon(server, size),
                  errorWidget: (_, _, _) => _defaultServerIcon(server, size),
                ),
        ),
      ),
    );
  }

  Widget _defaultServerIcon(Server server, double size) => Padding(
    padding: EdgeInsets.all(size * .19),
    child: Image.asset(
      server.kind == ServerKind.emby
          ? 'assets/images/servers/emby.png'
          : 'assets/images/servers/jellyfin.png',
      fit: BoxFit.contain,
    ),
  );

  Widget _serverContent(
    BuildContext context,
    Server server,
    AsyncSnapshot<List<MediaItem>> snapshot, {
    required bool hasCachedValue,
  }) {
    if (snapshot.connectionState != ConnectionState.done && !hasCachedValue) {
      return const SizedBox(
        height: 116,
        child: Center(child: cupertino.CupertinoActivityIndicator()),
      );
    }
    if (snapshot.hasError && !hasCachedValue) {
      return CoveCupertinoStatus(
        message: '暂时无法加载此来源',
        onRetry: () => _retrySource(server),
      );
    }
    final items = hasCachedValue
        ? _cachedItems[_sourceKey(_section, server)]!
        : snapshot.data ?? const <MediaItem>[];
    if (items.isEmpty) {
      return CoveCupertinoStatus(
        message: switch (_section) {
          _CupertinoWatchingSection.continueWatching => '此来源暂无继续观看内容',
          _CupertinoWatchingSection.following => '暂无追更内容',
          _CupertinoWatchingSection.statistics => '暂无观看统计',
          _CupertinoWatchingSection.favorites => '此来源暂无收藏内容',
        },
      );
    }
    return Column(
      children: [for (final item in items) _landscapeRow(server, item)],
    );
  }

  Widget _favoriteGroups(
    BuildContext context,
    Server server,
    List<MediaItem> items,
  ) {
    const labels = {
      'Movie': '电影',
      'Series': '剧集',
      'Episode': '节目',
      'Video': '视频',
    };
    final groups = <String, List<MediaItem>>{};
    for (final item in items) {
      final label = labels[item.type] ?? '其他';
      groups.putIfAbsent(label, () => []).add(item);
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final entry in groups.entries) ...[
          Padding(
            padding: const EdgeInsets.only(top: 8, bottom: 10),
            child: Row(
              children: [
                Icon(
                  switch (entry.key) {
                    '电影' => cupertino.CupertinoIcons.film,
                    '剧集' => cupertino.CupertinoIcons.tv,
                    '节目' || '视频' => cupertino.CupertinoIcons.play_rectangle_fill,
                    _ => cupertino.CupertinoIcons.folder,
                  },
                  size: 18,
                  color: cupertino.CupertinoColors.secondaryLabel.resolveFrom(
                    context,
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  entry.key,
                  style: CoveCupertinoLayout.usesAndroidStyle(context)
                      ? CoveTextStyle.subheadline
                            .of(context, emphasized: true)
                            .copyWith(
                              color: CoveCupertinoColors.primaryText(context),
                            )
                      : TextStyle(
                          color: cupertino.CupertinoColors.label.resolveFrom(
                            context,
                          ),
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                ),
                const SizedBox(width: 7),
                Text(
                  '(${entry.value.length})',
                  style: CoveCupertinoLayout.usesAndroidStyle(context)
                      ? CoveCupertinoTypography.settingsDescription(context)
                      : TextStyle(
                          color: cupertino.CupertinoColors.secondaryLabel
                              .resolveFrom(context),
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                        ),
                ),
              ],
            ),
          ),
          _posterGrid(server, entry.value),
          const SizedBox(height: 12),
        ],
      ],
    );
  }

  Widget _posterGrid(Server server, List<MediaItem> items) => LayoutBuilder(
    builder: (context, constraints) {
      const spacing = 10.0;
      final textScaler = MediaQuery.textScalerOf(context);
      final scale = textScaler.scale(14) / 14;
      final columns = ((constraints.maxWidth + spacing) / (108 * scale))
          .floor()
          .clamp(2, 7)
          .toInt();
      final itemWidth =
          (constraints.maxWidth - (columns - 1) * spacing) / columns;
      final captionHeight =
          6 + textScaler.scale(14) * 1.2 + textScaler.scale(12) * 1.2;
      final itemHeight = itemWidth * 1.5 + captionHeight;
      return GridView.builder(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        itemCount: items.length,
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: columns,
          crossAxisSpacing: spacing,
          mainAxisSpacing: 14,
          childAspectRatio: itemWidth / itemHeight,
        ),
        itemBuilder: (context, index) => _posterGridItem(server, items[index]),
      );
    },
  );

  Widget _posterGridItem(Server server, MediaItem item) => CupertinoMediaMenu(
    server: server,
    item: item,
    resume: _section == _CupertinoWatchingSection.continueWatching,
    onChanged: () => _refreshAfterAction(server),
    onOtherPlatformLongPress: () => _showItemActions(server, item),
    child: cupertino.CupertinoButton(
      padding: EdgeInsets.zero,
      alignment: Alignment.topLeft,
      onPressed: () => _open(server, item),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Stack(
              fit: StackFit.expand,
              children: [
                CoveCupertinoMediaImage(server: server, item: item),
                if (_section != _CupertinoWatchingSection.following &&
                    item.hasResume &&
                    (item.runtimeTicks ?? 0) > 0)
                  Align(
                    alignment: Alignment.bottomCenter,
                    child: LinearProgressIndicator(
                      minHeight: 3,
                      value: _watchingProgress(item),
                      color: cupertino.CupertinoColors.systemBlue,
                      backgroundColor: const Color(0x55000000),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 6),
          Text(
            item.seriesName ?? item.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: CoveCupertinoLayout.usesAndroidStyle(context)
                ? CoveCupertinoTypography.sectionTitle(context)
                : TextStyle(
                    color: cupertino.CupertinoColors.label.resolveFrom(context),
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
          ),
          Text(
            item.seriesName == null ? _itemMeta(item) : item.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: CoveCupertinoLayout.usesAndroidStyle(context)
                ? CoveCupertinoTypography.metadata(context)
                : TextStyle(
                    color: cupertino.CupertinoColors.secondaryLabel
                        .resolveFrom(context),
                    fontSize: 12,
                  ),
          ),
        ],
      ),
    ),
  );

  String _itemMeta(MediaItem item) =>
      [if (item.year != null) '${item.year}', item.type].join(' · ');

  Widget _landscapeRow(
    Server server,
    MediaItem item, {
    bool featured = false,
  }) => CupertinoMediaMenu(
    server: server,
    item: item,
    resume: _section == _CupertinoWatchingSection.continueWatching,
    onChanged: () => _refreshAfterAction(server),
    child: _WatchingLandscapeRow(
      featured: featured,
      onLongPress: CoveCupertinoLayout.usesAndroidStyle(context)
          ? null : () => _showItemActions(server, item),
      server: server,
      item: item,
      showResumePosition: _section == _CupertinoWatchingSection.continueWatching,
      onOpen: () => _open(server, item),
    ),
  );

  void _refreshAfterAction(Server server) {
    if (!mounted) return;
    _startSourceLoad(_CupertinoWatchingSection.continueWatching, server);
    _startSourceLoad(_CupertinoWatchingSection.favorites, server);
    final abort = _requestAbort;
    if (_section == _CupertinoWatchingSection.statistics && abort != null) {
      setState(() {
        _statistics = _loadStatistics(List<Server>.of(widget.session.servers), abort.future);
        _statisticsDirty = false;
      });
    }
  }

  Future<void> _showItemActions(Server server, MediaItem item) async {
    final action = await showCoveAdaptiveSheet<_WatchingItemAction>(
      context,
      barrierLabel: '关闭媒体操作',
      builder: (sheetContext) => CoveModalSheetContent(
        title: item.seriesName ?? item.name,
        subtitle: item.seriesName == null ? null : item.name,
        showDragHandle: true,
        contentPadding: const EdgeInsets.fromLTRB(16, 0, 16, 18),
        content: Column(
          children: [
            if (_section != _CupertinoWatchingSection.continueWatching)
              _actionRow(
                sheetContext,
                icon: item.isFavorite
                    ? cupertino.CupertinoIcons.heart_slash
                    : cupertino.CupertinoIcons.heart,
                label: item.isFavorite ? '取消收藏' : '收藏',
                last: false,
                onPressed: () =>
                    Navigator.pop(sheetContext, _WatchingItemAction.favorite),
              ),
            if (_section != _CupertinoWatchingSection.continueWatching)
              _actionRow(
                sheetContext,
                icon: item.isPlayed
                    ? cupertino.CupertinoIcons.arrow_counterclockwise
                    : cupertino.CupertinoIcons.check_mark_circled,
                label: item.isPlayed ? '标为未看' : '标为已看',
                first: false,
                onPressed: () =>
                    Navigator.pop(sheetContext, _WatchingItemAction.played),
              ),
            if (_section == _CupertinoWatchingSection.continueWatching)
              _actionRow(
                sheetContext,
                icon: cupertino.CupertinoIcons.clear_circled,
                label: '移出继续观看',
                destructive: true,
                onPressed: () => Navigator.pop(
                  sheetContext,
                  _WatchingItemAction.removeResume,
                ),
              ),
          ],
        ),
      ),
    );
    if (!mounted || action == null) return;
    await _applyItemAction(server, item, action);
  }

  Widget _actionRow(
    BuildContext context, {
    bool first = true,
    bool last = true,
    required IconData icon,
    required String label,
    required VoidCallback onPressed,
    bool destructive = false,
  }) {
    final color = destructive
        ? cupertino.CupertinoColors.systemRed.resolveFrom(context)
        : cupertino.CupertinoColors.label.resolveFrom(context);
    return CoveCupertinoGroupedRow(
      first: first,
      last: last,
      child: cupertino.CupertinoButton(
        minimumSize: const Size(double.infinity, 50),
        padding: const EdgeInsets.symmetric(horizontal: 14),
        onPressed: onPressed,
        child: Row(
          children: [
            Icon(icon, size: 21, color: color),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                label,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: CoveCupertinoLayout.usesAndroidStyle(context)
                    ? CoveTextStyle.subheadline
                          .of(context, emphasized: true)
                          .copyWith(color: color)
                    : TextStyle(
                        color: color,
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _applyItemAction(
    Server server,
    MediaItem item,
    _WatchingItemAction action,
  ) async {
    try {
      final message = switch (action) {
        _WatchingItemAction.favorite => item.isFavorite ? '已取消收藏' : '已收藏',
        _WatchingItemAction.played => item.isPlayed ? '已标为未看' : '已标为已看',
        _WatchingItemAction.removeResume => '已移出继续观看',
      };
      switch (action) {
        case _WatchingItemAction.favorite:
          await _repository.setFavorite(server, item.id, !item.isFavorite);
        case _WatchingItemAction.played:
          await _repository.setPlayed(server, item.id, !item.isPlayed);
        case _WatchingItemAction.removeResume:
          await _repository.hideFromResume(server, item.id);
      }
      if (!mounted) return;
      showCoveFeedback(
        context,
        message,
        severity: CoveFeedbackSeverity.success,
      );
      _refreshAfterAction(server);
    } on MediaServerException catch (error) {
      if (!mounted) return;
      showCoveFeedback(
        context,
        error.message,
        severity: CoveFeedbackSeverity.error,
      );
    } on Object {
      if (!mounted) return;
      showCoveFeedback(
        context,
        '操作失败，请稍后重试',
        severity: CoveFeedbackSeverity.error,
      );
    }
  }
}

class _WatchingLandscapeRow extends StatelessWidget {
  const _WatchingLandscapeRow({
    this.featured = false,
    required this.server,
    required this.item,
    required this.showResumePosition,
    required this.onOpen,
    this.showLastPlayed = false,
    this.onLongPress,
  });

  final bool featured;
  final Server server;
  final MediaItem item;
  final bool showResumePosition;
  final bool showLastPlayed;
  final VoidCallback onOpen;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final series = item.seriesName?.trim();
    final title = series == null || series.isEmpty ? item.name : series;
    if (featured) {
      return GestureDetector(
        onLongPress: onLongPress,
        child: cupertino.CupertinoButton(
          padding: const EdgeInsets.only(bottom: 20),
          onPressed: onOpen,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: MediaQuery.sizeOf(context).height * .38,
                ),
                child: AspectRatio(
                  aspectRatio: CoveCupertinoTokens.landscapeAspectRatio,
                  child: _artwork(context),
                ),
              ),
              const SizedBox(height: 10),
              Text(
                title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: CoveCupertinoTypography.sectionTitle(context),
              ),
              const SizedBox(height: 4),
              _metadata(context),
            ],
          ),
        ),
      );
    }
    final summary = [
      if (series != null &&
          series.isNotEmpty &&
          item.name.trim().isNotEmpty &&
          item.name.trim() != series)
        item.name.trim(),
      if ((!showResumePosition || !CoveCupertinoLayout.usesAndroidStyle(context)) &&
          item.overview?.trim().isNotEmpty == true)
        item.overview!.trim(),
    ].join(' · ');
    return LayoutBuilder(
      builder: (context, constraints) {
        final imageWidth = (constraints.maxWidth * .38)
            .clamp(0.0, CoveCupertinoTokens.landscapeCardWidth)
            .toDouble();
        return Padding(
          padding: const EdgeInsets.only(bottom: 16),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onLongPress: onLongPress,
            child: cupertino.CupertinoButton(
              minimumSize: Size.zero,
              padding: EdgeInsets.zero,
              alignment: Alignment.topLeft,
              onPressed: onOpen,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: imageWidth,
                    height:
                        imageWidth / CoveCupertinoTokens.landscapeAspectRatio,
                    child: _artwork(context),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: CoveCupertinoLayout.usesAndroidStyle(context)
                              ? CoveTextStyle.subheadline
                                    .of(context, emphasized: true)
                                    .copyWith(
                                      color: CoveCupertinoColors.primaryText(
                                        context,
                                      ),
                                    )
                              : TextStyle(
                                  color: cupertino.CupertinoColors.label
                                      .resolveFrom(context),
                                  fontSize: 16,
                                  fontWeight: FontWeight.w700,
                                  height: 1.2,
                                ),
                        ),
                        const SizedBox(height: 4),
                        _metadata(context),
                        if (summary.isNotEmpty) ...[
                          const SizedBox(height: 5),
                          Text(
                            summary,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: CoveCupertinoLayout.usesAndroidStyle(context)
                                ? CoveCupertinoTypography.metadata(context)
                                : TextStyle(
                                    fontSize: 12,
                                    height: 1.3,
                                    color: cupertino.CupertinoColors
                                        .secondaryLabel.resolveFrom(context),
                                  ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _metadata(BuildContext context) {
    final spans = <InlineSpan>[];
    void addText(String value) {
      if (spans.isNotEmpty) spans.add(const TextSpan(text: ' · '));
      spans.add(TextSpan(text: value));
    }

    final episode = _watchingEpisodeLabel(item);
    if (episode != null) addText(episode);
    final position = item.resumeTicks ?? 0;
    final remaining = (item.runtimeTicks ?? 0) - position;
    if (showResumePosition && position > 0 && remaining > 0 &&
        CoveCupertinoLayout.usesAndroidStyle(context)) {
      addText(context.l10n.format('剩余 {minutes} 分钟', {
        'minutes': (remaining / 600000000).ceil(),
      }));
      return Text.rich(
        TextSpan(children: spans),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: CoveCupertinoTypography.metadata(context),
      );
    }
    if (showLastPlayed && item.lastPlayedAt != null) {
      addText(_watchingHistoryDateLabel(item.lastPlayedAt));
    }
    if (item.year != null) addText('${item.year}');
    if (item.rating != null && item.rating! > 0) {
      spans.add(const TextSpan(text: ' · '));
      spans.add(
        WidgetSpan(
          alignment: PlaceholderAlignment.middle,
          child: Icon(
            cupertino.CupertinoIcons.star_fill,
            size: 12,
            color: cupertino.CupertinoColors.systemOrange.resolveFrom(context),
          ),
        ),
      );
      spans.add(TextSpan(text: ' ${item.rating!.toStringAsFixed(1)}'));
    }
    final duration = _watchingDurationLabel(item.runtimeTicks);
    if (duration.isNotEmpty) {
      spans.add(const TextSpan(text: ' · '));
      spans.add(
        WidgetSpan(
          alignment: PlaceholderAlignment.middle,
          child: Icon(
            cupertino.CupertinoIcons.clock,
            size: 12,
            color: cupertino.CupertinoColors.secondaryLabel.resolveFrom(
              context,
            ),
          ),
        ),
      );
      spans.add(TextSpan(text: ' $duration'));
    }
    return Text.rich(
      TextSpan(children: spans),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: CoveCupertinoLayout.usesAndroidStyle(context)
          ? CoveTextStyle.caption1.of(context).copyWith(
              color: CoveCupertinoColors.primaryText(context),
            )
          : TextStyle(
              color: cupertino.CupertinoColors.label.resolveFrom(context),
              fontSize: 12,
              fontWeight: FontWeight.w500,
              height: 1.2,
            ),
    );
  }

  Widget _artwork(BuildContext context) {
    final positionTicks = item.resumeTicks ?? 0;
    final showPosition = showResumePosition && positionTicks > 0;
    final hasDuration = (item.runtimeTicks ?? 0) > 0;
    final position = _watchingPositionLabel(positionTicks);
    return ClipRSuperellipse(
      borderRadius: BorderRadius.circular(CoveCupertinoTokens.thumbnailRadius),
      child: Stack(
        fit: StackFit.expand,
        children: [
          CoveCupertinoMediaImage(
            server: server,
            item: item,
            landscape: true,
            borderRadius: BorderRadius.zero,
          ),
          if (showPosition) ...[
            const Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              height: 38,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Color(0x00000000), Color(0xAA000000)],
                  ),
                ),
              ),
            ),
            PositionedDirectional(
              end: 8,
              bottom: hasDuration ? 13 : 7,
              child: Semantics(
                label: '上次播放位置 $position',
                child: ExcludeSemantics(
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        cupertino.CupertinoIcons.play_fill,
                        size: 10,
                        color: cupertino.CupertinoColors.white,
                      ),
                      const SizedBox(width: 3),
                      Text(
                        position,
                        style: CoveCupertinoLayout.usesAndroidStyle(context)
                            ? CoveTextStyle.caption2
                                  .of(context, emphasized: true)
                                  .copyWith(
                                    color: cupertino.CupertinoColors.white,
                                    height: 1,
                                  )
                            : const TextStyle(
                                color: cupertino.CupertinoColors.white,
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                height: 1,
                              ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            if (hasDuration)
              Positioned(
                left: 8,
                right: 8,
                bottom: 6,
                child: ClipRSuperellipse(
                  borderRadius: BorderRadius.circular(2),
                  child: LinearProgressIndicator(
                    minHeight: 3,
                    value: _watchingProgress(item),
                    color: cupertino.CupertinoColors.white,
                    backgroundColor: const Color(0x66000000),
                  ),
                ),
              ),
          ],
        ],
      ),
    );
  }
}

class _WatchingHistoryEntry {
  const _WatchingHistoryEntry({required this.server, required this.item});

  final Server server;
  final MediaItem item;
}

enum _WatchingHistoryTypeFilter { all, movies, series }

class _WatchingHistoryBrowsePage extends StatefulWidget {
  const _WatchingHistoryBrowsePage({
    required this.entries,
    required this.failedSources,
  });

  final List<_WatchingHistoryEntry> entries;
  final List<String> failedSources;

  @override
  State<_WatchingHistoryBrowsePage> createState() =>
      _WatchingHistoryBrowsePageState();
}

class _WatchingHistoryBrowsePageState
    extends State<_WatchingHistoryBrowsePage> {
  var _type = _WatchingHistoryTypeFilter.all;
  String? _serverId;

  List<_WatchingHistoryEntry> get _filteredEntries => widget.entries
      .where(
        (entry) =>
            (_serverId == null || entry.server.id == _serverId) &&
            switch (_type) {
              _WatchingHistoryTypeFilter.all => true,
              _WatchingHistoryTypeFilter.movies => entry.item.type == 'Movie',
              _WatchingHistoryTypeFilter.series =>
                entry.item.type == 'Series' || entry.item.type == 'Episode',
            },
      )
      .toList(growable: false);

  List<Server> get _servers {
    final values = <String, Server>{};
    for (final entry in widget.entries) {
      values[entry.server.id] = entry.server;
    }
    return values.values.toList(growable: false);
  }

  Future<void> _selectType(BuildContext anchorContext) async {
    final selected = await showCoveCupertinoPicker<_WatchingHistoryTypeFilter>(
      context,
      title: '筛选内容类型',
      options: const {
        _WatchingHistoryTypeFilter.all: '全部内容',
        _WatchingHistoryTypeFilter.movies: '电影',
        _WatchingHistoryTypeFilter.series: '剧集',
      },
      selected: _type,
      anchorContext: anchorContext,
    );
    if (!mounted || selected == null) return;
    setState(() => _type = selected);
  }

  Future<void> _selectServer(BuildContext anchorContext) async {
    final options = <String, String>{'': '全部服务器'};
    for (final server in _servers) {
      options[server.id] = server.displayName;
    }
    final selected = await showCoveCupertinoPicker<String>(
      context,
      title: '筛选服务器',
      options: options,
      selected: _serverId ?? '',
      anchorContext: anchorContext,
    );
    if (!mounted || selected == null) return;
    setState(() => _serverId = selected.isEmpty ? null : selected);
  }

  String get _typeLabel => switch (_type) {
    _WatchingHistoryTypeFilter.all => '全部内容',
    _WatchingHistoryTypeFilter.movies => '电影',
    _WatchingHistoryTypeFilter.series => '剧集',
  };

  String get _serverLabel => _serverId == null
      ? '全部服务器'
      : _servers
                .where((server) => server.id == _serverId)
                .firstOrNull
                ?.displayName ??
            '全部服务器';

  @override
  Widget build(BuildContext context) {
    final entries = _filteredEntries;
    return cupertino.CupertinoPageScaffold(
      backgroundColor: CoveCupertinoColors.background(context),
      child: Stack(
        fit: StackFit.expand,
        children: [
          const CoveCupertinoBackdrop(),
          CustomScrollView(
            physics: const BouncingScrollPhysics(),
            slivers: [
              SliverToBoxAdapter(child: _header(context)),
              SliverToBoxAdapter(child: _filters(context, entries.length)),
              if (widget.failedSources.isNotEmpty)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: CoveCupertinoTokens.pageHorizontalInset,
                    ),
                    child: CoveCupertinoStatus(
                      message:
                          '部分来源记录加载失败，请返回统计重试：${widget.failedSources.join('、')}',
                    ),
                  ),
                ),
              if (entries.isEmpty)
                const SliverToBoxAdapter(
                  child: CoveCupertinoStatus(message: '没有符合筛选条件的观看记录'),
                )
              else
                SliverPadding(
                  padding: EdgeInsets.fromLTRB(
                    CoveCupertinoTokens.pageHorizontalInset,
                    8,
                    CoveCupertinoTokens.pageHorizontalInset,
                    CoveCupertinoTokens.pageBottomInset +
                        MediaQuery.paddingOf(context).bottom,
                  ),
                  sliver: SliverLayoutBuilder(
                    builder: (context, constraints) {
                      const spacing = 10.0;
                      final columns =
                          ((constraints.crossAxisExtent + spacing) /
                                  (108 + spacing))
                              .floor()
                              .clamp(3, 7);
                      final width =
                          (constraints.crossAxisExtent -
                              (columns - 1) * spacing) /
                          columns;
                      final height =
                          width / CoveCupertinoTokens.posterAspectRatio +
                          MediaQuery.textScalerOf(context).scale(20) * 2 +
                          12;
                      return SliverGrid.builder(
                        itemCount: entries.length,
                        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: columns,
                          crossAxisSpacing: spacing,
                          mainAxisSpacing: 16,
                          childAspectRatio: width / height,
                        ),
                        itemBuilder: (context, index) {
                          final entry = entries[index];
                          return _WatchingHistoryCard(
                            entry: entry,
                            width: width,
                            onOpen: () => Navigator.of(context).pushNamed(
                              AppRoutes.detail,
                              arguments: ServerMediaItemArguments(
                                server: entry.server,
                                item: entry.item,
                              ),
                            ),
                          );
                        },
                      );
                    },
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _header(BuildContext context) => SafeArea(
    bottom: false,
    child: Padding(
      padding: const EdgeInsets.fromLTRB(
        CoveCupertinoTokens.pageHorizontalInset,
        CoveCupertinoTokens.pageTopInset,
        CoveCupertinoTokens.pageHorizontalInset,
        8,
      ),
      child: SizedBox(
        height: CoveCupertinoTypography.navigationBarHeight(context),
        child: Stack(
          alignment: Alignment.center,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 56),
              child: Text(
                '最近观看',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: CoveCupertinoTypography.navigationTitle(context),
              ),
            ),
            Align(
              alignment: Alignment.centerLeft,
              child: CoveCupertinoGlassIconButton(
                icon: cupertino.CupertinoIcons.back,
                label: '返回',
                onPressed: () => Navigator.pop(context),
              ),
            ),
          ],
        ),
      ),
    ),
  );

  Widget _filters(BuildContext context, int count) => Padding(
    padding: const EdgeInsets.fromLTRB(
      CoveCupertinoTokens.pageHorizontalInset,
      8,
      CoveCupertinoTokens.pageHorizontalInset,
      10,
    ),
    child: Wrap(
      spacing: 8,
      runSpacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        CoveCupertinoMenuAnchor(
          enabled: CoveCupertinoLayout.usesAndroidStyle(context),
          onPointerOpen: _selectType,
          builder: (anchorContext) => _filterButton(
            context,
            icon: cupertino.CupertinoIcons.line_horizontal_3_decrease,
            label: _typeLabel,
            onPressed: () => _selectType(anchorContext),
          ),
        ),
        CoveCupertinoMenuAnchor(
          enabled: CoveCupertinoLayout.usesAndroidStyle(context),
          onPointerOpen: _servers.length <= 3 ? _selectServer : null,
          builder: (anchorContext) => _filterButton(
            context,
            icon: cupertino.CupertinoIcons.cloud,
            label: _serverLabel,
            onPressed: () => _selectServer(anchorContext),
          ),
        ),
        Text('$count 条', style: CoveCupertinoTypography.metadata(context)),
      ],
    ),
  );

  Widget _filterButton(
    BuildContext context, {
    required IconData icon,
    required String label,
    required VoidCallback onPressed,
  }) => cupertino.CupertinoButton(
    minimumSize: const Size(0, 36),
    padding: const EdgeInsets.symmetric(horizontal: 11),
    color: cupertino.CupertinoColors.tertiarySystemFill.resolveFrom(context),
    borderRadius: BorderRadius.circular(18),
    onPressed: onPressed,
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 16),
        const SizedBox(width: 6),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 120),
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: CoveCupertinoLayout.usesAndroidStyle(context)
                ? CoveCupertinoTypography.sectionTitle(context)
                : CoveCupertinoTypography.body(context).copyWith(fontSize: 13),
          ),
        ),
        const SizedBox(width: 4),
        const Icon(cupertino.CupertinoIcons.chevron_down, size: 12),
      ],
    ),
  );
}

class _WatchingHistoryCard extends StatelessWidget {
  const _WatchingHistoryCard({
    required this.entry,
    required this.width,
    required this.onOpen,
  });

  final _WatchingHistoryEntry entry;
  final double width;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: width,
    child: cupertino.CupertinoButton(
      minimumSize: Size.zero,
      pressedOpacity: .72,
      alignment: Alignment.topLeft,
      padding: EdgeInsets.zero,
      onPressed: onOpen,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AspectRatio(
            aspectRatio: CoveCupertinoTokens.posterAspectRatio,
            child: CoveCupertinoMediaImage(
              server: entry.server,
              item: entry.item,
            ),
          ),
          const SizedBox(height: 7),
          Text(
            entry.item.seriesName ?? entry.item.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: CoveCupertinoLayout.usesAndroidStyle(context)
                ? CoveCupertinoTypography.sectionTitle(context)
                : CoveCupertinoTypography.body(context).copyWith(fontSize: 14),
          ),
          const SizedBox(height: 2),
          Text(
            _watchingHistoryMetadata(entry.item),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: CoveCupertinoTypography.metadata(context),
          ),
        ],
      ),
    ),
  );
}

double _watchingProgress(MediaItem item) {
  final duration = item.runtimeTicks ?? 0;
  if (duration <= 0) return 0;
  return ((item.resumeTicks ?? 0) / duration).clamp(0.0, 1.0);
}

String _watchingPositionLabel(int ticks) {
  final seconds = ticks > 0 ? ticks ~/ 10000000 : 0;
  final hours = seconds ~/ 3600;
  final minutes = (seconds ~/ 60) % 60;
  final remainder = (seconds % 60).toString().padLeft(2, '0');
  return hours > 0
      ? '$hours:${minutes.toString().padLeft(2, '0')}:$remainder'
      : '$minutes:$remainder';
}

String _watchingDurationLabel(int? ticks) {
  if (ticks == null || ticks <= 0) return '';
  final seconds = ticks ~/ 10000000;
  if (seconds < 60) return seconds == 0 ? '<1s' : '${seconds}s';
  final minutes = seconds ~/ 60;
  final hours = minutes ~/ 60;
  final remainder = minutes % 60;
  if (hours == 0) return '${minutes}m';
  return remainder == 0 ? '${hours}h' : '${hours}h ${remainder}m';
}

String? _watchingEpisodeLabel(MediaItem item) {
  final episode = item.indexNumber;
  if (item.type != 'Episode' || episode == null) return null;
  final season = item.parentIndexNumber;
  return '${season == null ? '' : 'S${season.toString().padLeft(2, '0')}'}E${episode.toString().padLeft(2, '0')}';
}

String _watchingHistoryMetadata(MediaItem item) {
  final dateLabel = item.lastPlayedAt == null && (item.resumeTicks ?? 0) > 0
      ? '继续观看'
      : _watchingHistoryDateLabel(item.lastPlayedAt);
  return [?_watchingEpisodeLabel(item), dateLabel].join(' · ');
}

String _watchingHistoryDateLabel(DateTime? value) {
  if (value == null) return '时间未知';
  final local = value.toLocal();
  return '${local.month}月${local.day}日 ${local.hour.toString().padLeft(2, '0')}:${local.minute.toString().padLeft(2, '0')}';
}
