import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/cupertino.dart' as cupertino;
import 'package:flutter/material.dart';

import '../../app/cove_cupertino_design.dart';
import '../../app/cove_design_system.dart';
import '../../app/cove_feedback.dart';
import '../../app/cove_fluent.dart';
import '../../app/cove_localizations.dart';
import '../../app/cove_modal.dart' as cove_modal;
import '../../app/cove_navigation.dart';
import '../../app/cove_motion.dart';
import '../../app/platform_interactions.dart';
import '../../app/device_layout.dart';
import '../../app/display_layout.dart';
import '../../app/router.dart';
import '../../core/cache/cove_image_cache_manager.dart';
import '../../core/storage/app_preferences.dart';
import '../../core/storage/library_display_preferences_store.dart';
import '../../ui/typography.dart';
import '../home/cupertino_home_components.dart';
import '../home/cupertino_search_components.dart';
import '../home/cupertino_search_page.dart';
import '../home/library_section.dart';
import '../home/media_rail.dart';
import '../servers/server.dart';
import '../servers/session_controller.dart';
import 'media_image_request.dart';
import 'cupertino_media_menu.dart';
import 'media_item.dart';
import 'media_server_repository.dart';

part 'library_page_cupertino.dart';

enum _LibraryType { all, movies, series }

enum _LibraryWatchState { all, unwatched, inProgress, watched, favorites }

enum _LibrarySort { name, added, year, rating }

enum _LibraryLayout { grid, list }

enum _LibraryCardOrientation { portrait, landscape }

enum _LibraryView { programs, genres, folders }

class LibraryPage extends StatefulWidget {
  const LibraryPage({
    super.key,
    required this.server,
    required this.library,
    this.repository,
    this.preferences,
    this.session,
  });

  final Server server;
  final MediaItem library;
  final MediaServerRepository? repository;
  final AppPreferences? preferences;
  final SessionController? session;

  @override
  State<LibraryPage> createState() => _LibraryPageState();
}

class _LibraryPageState extends State<LibraryPage> {
  late final MediaServerRepository _repository;
  late final bool _ownsRepository;
  final _displayPreferencesStore = LibraryDisplayPreferencesStore.shared;
  final _scrollController = ScrollController();
  MediaItemPage? _page;
  Object? _error;
  var _isLoading = true;
  var _isLoadingMore = false;
  var _type = _LibraryType.all;
  var _watchState = _LibraryWatchState.all;
  var _sort = _LibrarySort.name;
  bool _reverseSort = false;
  var _layout = _LibraryLayout.grid;
  var _cardOrientation = _LibraryCardOrientation.portrait;
  var _view = _LibraryView.programs;
  List<MediaItem> _programItems = const [];
  var _facets = const MediaLibraryFacets();
  var _facetsLoaded = false;
  Set<String> _genres = const {};
  Set<String> _studios = const {};
  int? _year;
  var _requestVersion = 0;
  var _displayPreferencesVersion = 0;
  Completer<void>? _requestAbort;

  @override
  void initState() {
    super.initState();
    _repository = widget.repository ?? MediaServerRepository();
    _ownsRepository = widget.repository == null;
    _scrollController.addListener(_onScroll);
    unawaited(_initialize());
  }

  Future<void> _initialize() async {
    final version = ++_displayPreferencesVersion;
    final serverId = widget.server.id;
    final libraryId = widget.library.id;
    LibraryDisplayPreferences saved;
    try {
      saved = await _displayPreferencesStore.read(serverId, libraryId);
    } on Object {
      saved = const LibraryDisplayPreferences();
    }
    if (!mounted || version != _displayPreferencesVersion) return;
    setState(() {
      _type = _libraryTypeFromValue(saved.type) ?? _type;
      _watchState =
          _libraryWatchStateFromValue(saved.watchState) ?? _watchState;
      _sort = _librarySortFromValue(saved.sort) ?? _sort;
      _reverseSort = saved.reverseSort && CoveCupertinoLayout.usesAndroidStyle(context) &&
          CoveDesignSystemScope.of(context) == CoveInterfaceStyle.cupertino;
      _layout = _libraryLayoutFromValue(saved.layout) ?? _layout;
      _cardOrientation =
          _libraryCardOrientationFromValue(saved.cardOrientation) ??
          _cardOrientation;
      _genres = saved.genres.toSet();
      _studios = saved.studios.toSet();
      _year = saved.year;
    });
    await _load(reset: true);
  }

  Future<void> _saveDisplayPreferences() => _displayPreferencesStore.write(
    widget.server.id,
    widget.library.id,
    type: _type.name,
    watchState: _watchState.name,
    sort: _sort.name,
    reverseSort: _reverseSort,
    layout: _layout.name,
    cardOrientation: _cardOrientation.name,
    genres: _genres,
    studios: _studios,
    year: _year,
  );

  void _selectCardOrientation(_LibraryCardOrientation orientation) {
    if (_cardOrientation == orientation) return;
    setState(() => _cardOrientation = orientation);
    unawaited(_saveDisplayPreferences());
  }

  Future<void> _selectSort(_LibrarySort sort, {bool toggle = false}) async {
    if (_sort == sort && !toggle) return;
    setState(() {
      _reverseSort = _sort == sort && !_reverseSort;
      _sort = sort;
    });
    unawaited(_saveDisplayPreferences());
    await _load(reset: true);
  }

  void _toggleLayout() {
    setState(() {
      _layout = _layout == _LibraryLayout.grid
          ? _LibraryLayout.list
          : _LibraryLayout.grid;
    });
    unawaited(_saveDisplayPreferences());
  }

  Future<void> _showSort() async {
    final sort = await cove_modal.showCoveChoiceDialog<_LibrarySort>(
      context,
      title: context.l10n.text('排序方式'),
      value: _sort,
      presentation: cove_modal.CoveChoicePresentation.adaptiveSheet,
      choices: [
        for (final value in _LibrarySort.values)
          cove_modal.CoveChoiceOption(
            value: value,
            label: _sortLabel(context, value),
          ),
      ],
    );
    if (sort != null && mounted) await _selectSort(sort);
  }

  void _openSearch() {
    final preferences = widget.preferences;
    final session = widget.session;
    if (CoveDesignSystemScope.of(context) == CoveInterfaceStyle.cupertino &&
        preferences != null &&
        session != null) {
      Navigator.of(context).push(
        cupertino.CupertinoPageRoute<void>(
          builder: (_) => CupertinoSearchPage(
            preferences: preferences,
            session: session,
            initialServerId: widget.server.id,
          ),
        ),
      );
      return;
    }
    Navigator.of(context).pushNamed(AppRoutes.search, arguments: widget.server);
  }

  void _onScroll() {
    if (_scrollController.position.extentAfter < 640) {
      _loadMore();
    }
  }

  String get _includeItemTypes => switch (_type) {
    _LibraryType.all => 'Movie,Series',
    _LibraryType.movies => 'Movie',
    _LibraryType.series => 'Series',
  };

  String? get _filters => switch (_watchState) {
    _LibraryWatchState.all => null,
    _LibraryWatchState.unwatched => 'IsUnplayed',
    _LibraryWatchState.inProgress => 'IsResumable',
    _LibraryWatchState.watched => 'IsPlayed',
    _LibraryWatchState.favorites => 'IsFavorite',
  };

  String get _sortBy => switch (_sort) {
    _LibrarySort.name => 'SortName',
    _LibrarySort.added => 'DateCreated',
    _LibrarySort.year => 'ProductionYear',
    _LibrarySort.rating => 'CommunityRating',
  };

  bool get _descending => (_sort != _LibrarySort.name) != _reverseSort;

  void _cancelActiveRequest() {
    final abort = _requestAbort;
    _requestAbort = null;
    if (abort != null && !abort.isCompleted) abort.complete();
  }

  Future<void> _load({required bool reset, bool preservePosition = false}) async {
    // A new filter or sort must supersede an in-flight next page. Otherwise a
    // stale page can be appended after the visible query has already changed.
    if (!reset && (_isLoadingMore || _isLoading)) return;
    final requestVersion = reset ? ++_requestVersion : _requestVersion;
    if (reset) {
      _cancelActiveRequest();
      _requestAbort = Completer<void>();
      if (!preservePosition && _scrollController.hasClients && _scrollController.offset > 0) {
        _scrollController.jumpTo(0);
      }
    }
    final abortTrigger = _requestAbort?.future;
    final startIndex = reset ? 0 : (_page?.items.length ?? 0);
    if (reset) {
      setState(() {
        _isLoading = true;
        _isLoadingMore = false;
        _error = null;
      });
    } else {
      setState(() => _isLoadingMore = true);
    }
    try {
      if (_view == _LibraryView.genres) {
        MediaLibraryFacets facets;
        try {
          facets = await _repository.libraryFacets(
            widget.server,
            widget.library.id,
            includeItemTypes: widget.library.isMusicLibrary
                ? 'MusicAlbum'
                : _includeItemTypes,
            abortTrigger: abortTrigger,
          );
        } on Object {
          final genres =
              _programItems
                  .expand((item) => item.genres)
                  .where((genre) => genre.trim().isNotEmpty)
                  .toSet()
                  .toList()
                ..sort();
          facets = MediaLibraryFacets(genres: genres);
        }
        if (!mounted || requestVersion != _requestVersion) return;
        setState(() {
          _facets = facets;
          _facetsLoaded = true;
          _page = const MediaItemPage(items: [], total: 0);
          _error = null;
        });
        return;
      }
      final requestedPage = await _repository.items(
        widget.server,
        widget.library.id,
        includeItemTypes: _view == _LibraryView.folders
            ? 'Folder'
            : widget.library.isMusicLibrary
            ? 'MusicAlbum'
            : _includeItemTypes,
        recursive: _view != _LibraryView.folders,
        sortBy: _sortBy,
        descending: _descending,
        filters: _filters,
        genres: _genres.toList(growable: false),
        studios: _studios.toList(growable: false),
        year: _year,
        startIndex: startIndex,
        limit: preservePosition ? math.max(60, _page?.items.length ?? 0) : 60,
        abortTrigger: abortTrigger,
      );
      final folderItems = requestedPage.items
          .where(_isLibraryFolder)
          .toList(growable: false);
      final next = _view == _LibraryView.folders
          ? MediaItemPage(
              items: folderItems,
              total: folderItems.length == requestedPage.items.length
                  ? requestedPage.total
                  : folderItems.length,
            )
          : requestedPage;
      if (!mounted || requestVersion != _requestVersion) return;
      if (isWindowsDesktop) {
        widget.session?.reportLibraryAccess(widget.server, authorized: true);
      }
      setState(() {
        _page = reset
            ? next
            : MediaItemPage(
                items: [...?_page?.items, ...next.items],
                total: next.total,
              );
        _error = null;
        if (_view == _LibraryView.programs) {
          _programItems = _page?.items ?? const [];
        }
      });
    } catch (error) {
      if (!mounted || requestVersion != _requestVersion) return;
      if (isWindowsDesktop && error is MediaServerException && error.statusCode == 401) {
        widget.session?.reportLibraryAccess(widget.server, authorized: false);
      }
      setState(() => _error = error);
    } finally {
      if (mounted && requestVersion == _requestVersion) {
        setState(() {
          _isLoading = false;
          _isLoadingMore = false;
        });
      }
    }
  }

  Future<void> _loadMore() async {
    final page = _page;
    if (page == null || page.items.length >= page.total || _isLoadingMore) {
      return;
    }
    await _load(reset: false);
  }

  Future<void> _reload() => _load(reset: true);

  Future<void> _showFilters() async {
    if (!_facetsLoaded) {
      final requestVersion = _requestVersion;
      try {
        final facets = await _repository.libraryFacets(
          widget.server,
          widget.library.id,
          includeItemTypes: widget.library.isMusicLibrary
              ? 'MusicAlbum'
              : _includeItemTypes,
          abortTrigger: _requestAbort?.future,
        );
        if (!mounted || requestVersion != _requestVersion) return;
        _facets = facets;
      } on Object {
        if (!mounted || requestVersion != _requestVersion) return;
        _facets = const MediaLibraryFacets();
      }
      _facetsLoaded = true;
    }
    if (!mounted) return;
    Widget filterSheet(ScrollController? scrollController) =>
        _LibraryFilterSheet(
          type: _type,
          watchState: _watchState,
          facets: _facets,
          genres: _genres,
          studios: _studios,
          year: _year,
          scrollController: scrollController,
        );
    final selected = await cove_modal
        .showCoveAdaptiveSheet<_LibraryFilterSelection>(
          context,
          builder: (context) => filterSheet(null),
          snapBuilder: (context, controller) => filterSheet(controller),
        );
    if (selected == null ||
        (selected.type == _type &&
            selected.watchState == _watchState &&
            selected.genres.length == _genres.length &&
            selected.genres.containsAll(_genres) &&
            selected.studios.length == _studios.length &&
            selected.studios.containsAll(_studios) &&
            selected.year == _year)) {
      return;
    }
    setState(() {
      final typeChanged = selected.type != _type;
      _type = selected.type;
      _watchState = selected.watchState;
      // Facets are scoped to the media type advertised to the server. Keep a
      // movie-only genre, studio, or year from silently filtering series.
      _genres = typeChanged ? const {} : selected.genres;
      _studios = typeChanged ? const {} : selected.studios;
      _year = typeChanged ? null : selected.year;
      if (typeChanged) {
        _facets = const MediaLibraryFacets();
        _facetsLoaded = false;
      }
    });
    unawaited(_saveDisplayPreferences());
    await _load(reset: true);
  }

  void _open(MediaItem item, {bool autoplay = false}) {
    if (_isLibraryFolder(item)) {
      Widget builder(BuildContext _) => LibraryPage(
        server: widget.server,
        library: item,
        preferences: widget.preferences,
        session: widget.session,
      );
      final route =
          CoveDesignSystemScope.of(context) == CoveInterfaceStyle.cupertino
          ? cupertino.CupertinoPageRoute<void>(builder: builder)
          : MaterialPageRoute<void>(builder: builder);
      Navigator.of(context).push(route);
      return;
    }
    Navigator.of(context).pushNamed(
      AppRoutes.detail,
      arguments: ServerMediaItemArguments(
        server: widget.server,
        item: item,
        autoplay: autoplay,
      ),
    );
  }

  bool _isLibraryFolder(MediaItem item) => item.type == 'Folder';

  void _selectView(_LibraryView view) {
    if (_view == view) return;
    setState(() {
      _view = view;
      _page = null;
      _error = null;
      _genres = const {};
    });
    _load(reset: true);
  }

  void _openGenre(String genre) {
    setState(() {
      _view = _LibraryView.programs;
      _genres = {genre};
      _page = null;
    });
    _load(reset: true);
  }

  Future<void> _toggleFavorite(MediaItem item) async {
    final favorite = !item.isFavorite;
    try {
      await _repository.setFavorite(widget.server, item.id, favorite);
      if (!mounted) return;
      showCoveFeedback(context, context.l10n.text(favorite ? '已收藏' : '已取消收藏'));
      await _load(reset: true);
    } on MediaServerException catch (error) {
      if (!mounted) return;
      showCoveFeedback(
        context,
        context.l10n.text(error.message),
        severity: CoveFeedbackSeverity.error,
      );
    }
  }

  Future<void> _togglePlayed(MediaItem item) async {
    final played = !item.isPlayed;
    try {
      await _repository.setPlayed(widget.server, item.id, played);
      if (!mounted) return;
      showCoveFeedback(
        context,
        context.l10n.text(played ? '已标记为已看' : '已标记为未看'),
      );
      await _load(reset: true);
    } on MediaServerException catch (error) {
      if (!mounted) return;
      showCoveFeedback(
        context,
        context.l10n.text(error.message),
        severity: CoveFeedbackSeverity.error,
      );
    }
  }

  Widget _withContextMenu(MediaItem item, Widget child) =>
      CoveWindowsContextFlyout(
        items: [
          if (item.isPlayable)
            CoveWindowsMenuItem(
              label: context.l10n.text('播放'),
              icon: Icons.play_arrow_rounded,
              onPressed: () => _open(item, autoplay: true),
            ),
          CoveWindowsMenuItem(
            label: context.l10n.text(item.isPlayed ? '标记为未看' : '标记为已看'),
            icon: item.isPlayed
                ? Icons.visibility_off_outlined
                : Icons.check_circle_outline_rounded,
            onPressed: () => unawaited(_togglePlayed(item)),
          ),
          CoveWindowsMenuItem(
            label: context.l10n.text(item.isFavorite ? '取消收藏' : '收藏'),
            icon: item.isFavorite
                ? Icons.favorite_border_rounded
                : Icons.favorite_rounded,
            onPressed: () => unawaited(_toggleFavorite(item)),
          ),
        ],
        child: child,
      );

  int get _activeFilterCount =>
      (_type == _LibraryType.all ? 0 : 1) +
      (_watchState == _LibraryWatchState.all ? 0 : 1) +
      _genres.length +
      _studios.length +
      (_year == null ? 0 : 1);

  int get _activeOptionCount =>
      _activeFilterCount + (_sort == _LibrarySort.name && !_reverseSort ? 0 : 1);

  List<String> _filterLabels(BuildContext context) => [
    if (_type != _LibraryType.all)
      context.l10n.text(switch (_type) {
        _LibraryType.all => '全部类型',
        _LibraryType.movies => '电影',
        _LibraryType.series => '剧集',
      }),
    if (_watchState != _LibraryWatchState.all)
      _watchStateLabel(context, _watchState),
    for (final genre in _genres) '${context.l10n.text('类型')} $genre',
    for (final studio in _studios) '${context.l10n.text('工作室')} $studio',
    if (_year != null) '${context.l10n.text('年份')} $_year',
    if (_sort != _LibrarySort.name || _reverseSort)
      '${context.l10n.text('排序')} ${_sortLabel(context, _sort)}${_reverseSort ? (_descending ? ' ↓' : ' ↑') : ''}',
  ];

  Future<void> _clearOptions() async {
    if (_activeOptionCount == 0) return;
    setState(() {
      _type = _LibraryType.all;
      _watchState = _LibraryWatchState.all;
      _sort = _LibrarySort.name;
      _reverseSort = false;
      _genres = const {};
      _studios = const {};
      _year = null;
      _facets = const MediaLibraryFacets();
      _facetsLoaded = false;
    });
    unawaited(_saveDisplayPreferences());
    await _load(reset: true);
  }

  @override
  void didUpdateWidget(covariant LibraryPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    final serverChanged =
        oldWidget.server.id != widget.server.id ||
        oldWidget.server.url != widget.server.url ||
        oldWidget.server.userId != widget.server.userId ||
        oldWidget.server.token != widget.server.token;
    final libraryChanged =
        oldWidget.library.id != widget.library.id ||
        oldWidget.library.type != widget.library.type;
    if (!serverChanged && !libraryChanged) return;
    _page = null;
    _error = null;
    _requestVersion += 1;
    _cancelActiveRequest();
    _displayPreferencesVersion += 1;
    _type = _LibraryType.all;
    _watchState = _LibraryWatchState.all;
    _sort = _LibrarySort.name;
    _reverseSort = false;
    _layout = _LibraryLayout.grid;
    _cardOrientation = _LibraryCardOrientation.portrait;
    _facets = const MediaLibraryFacets();
    _facetsLoaded = false;
    _view = _LibraryView.programs;
    _programItems = const [];
    _genres = const {};
    _studios = const {};
    _year = null;
    unawaited(_initialize());
  }

  @override
  void dispose() {
    _requestVersion += 1;
    _cancelActiveRequest();
    if (_ownsRepository) _repository.dispose();
    _scrollController
      ..removeListener(_onScroll)
      ..dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final interfaceStyle = CoveDesignSystemScope.of(context);
    final isCupertino = interfaceStyle == CoveInterfaceStyle.cupertino;
    final fluentWindows =
        isWindowsDesktop && interfaceStyle == CoveInterfaceStyle.fluent;
    final horizontalPadding = isCupertino
        ? 12.0
        : fluentWindows && MediaQuery.widthOf(context) >= 1100
        ? CoveWindowsFluentTokens.pageGutter
        : 20.0;
    final usesPlatformPage =
        interfaceStyle == CoveInterfaceStyle.fluent ||
        interfaceStyle == CoveInterfaceStyle.cupertino;
    final actions = [
      if (fluentWindows || _error != null)
        CoveIconButton(
          onPressed: () => _reload(),
          icon: const Icon(Icons.refresh_rounded),
          tooltip: context.l10n.text('刷新媒体库'),
        ),
      CoveIconButton(
        onPressed: _showSort,
        icon: const Icon(Icons.sort_rounded),
        tooltip: context.l10n.format('排序：{sort}', {
          'sort': _sortLabel(context, _sort),
        }),
      ),
      CoveIconButton(
        onPressed: _showFilters,
        icon: Badge(
          isLabelVisible: _activeFilterCount > 0,
          label: Text('$_activeFilterCount'),
          child: const Icon(Icons.tune_rounded),
        ),
        tooltip: _activeFilterCount == 0
            ? context.l10n.text('筛选')
            : context.l10n.format('筛选，已选 {count} 项', {
                'count': _activeFilterCount,
              }),
      ),
      CoveIconButton(
        onPressed: _toggleLayout,
        icon: Icon(
          _layout == _LibraryLayout.grid
              ? Icons.view_list_rounded
              : Icons.grid_view_rounded,
        ),
        tooltip: context.l10n.text(
          _layout == _LibraryLayout.grid ? '切换为列表' : '切换为网格',
        ),
      ),
      CoveIconButton(
        onPressed: _openSearch,
        icon: const Icon(Icons.search),
        tooltip: context.l10n.text('搜索'),
      ),
    ];
    final content = FocusTraversalGroup(
      policy: ReadingOrderTraversalPolicy(),
      child: Builder(
        builder: (context) {
          final page = _page;
          final items = page?.items ?? const <MediaItem>[];
          final scrollView = CustomScrollView(
            controller: _scrollController,
            physics: fluentWindows
                ? const ClampingScrollPhysics()
                : isCupertino
                ? const cupertino.BouncingScrollPhysics(
                    parent: AlwaysScrollableScrollPhysics(),
                  )
                : const AlwaysScrollableScrollPhysics(),
            slivers: [
              if (isCupertino)
                cupertino.CupertinoSliverRefreshControl(onRefresh: _reload),
              if (!usesPlatformPage)
                SliverAppBar.medium(
                  title: Text(widget.library.name),
                  actions: [...actions, const SizedBox(width: 8)],
                ),
              if (isCupertino) _refinedCupertinoHeaderSliver(context),
              if (isCupertino && page != null && _error != null && !_isLoading)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: EdgeInsets.symmetric(
                      horizontal: CoveCupertinoTokens.pageHorizontalInset,
                    ),
                    child: CoveCupertinoStatus(
                      message: _cupertinoLoadFailureMessage(),
                      onRetry: _reload,
                    ),
                  ),
                ),
              if (fluentWindows)
                SliverPersistentHeader(
                  pinned: true,
                  delegate: _WindowsLibraryStickyHeaderDelegate(
                    hasActiveChips: _activeOptionCount > 0,
                    builder: (context) => _WindowsLibraryStickyToolbar(
                      title: '${widget.server.displayName} / ${widget.library.name}',
                      view: _view,
                      onSelectView: _selectView,
                      total: page?.total,
                      isMusicLibrary: widget.library.isMusicLibrary,
                      type: _type,
                      onSelectType: (value) {
                        if (_type == value) return;
                        setState(() {
                          _type = value;
                          _genres = const {};
                          _studios = const {};
                          _year = null;
                          _facets = const MediaLibraryFacets();
                          _facetsLoaded = false;
                        });
                        unawaited(_saveDisplayPreferences());
                        unawaited(_load(reset: true));
                      },
                      watchState: _watchState,
                      onSelectWatchState: (value) {
                        if (_watchState == value) return;
                        setState(() => _watchState = value);
                        unawaited(_saveDisplayPreferences());
                        unawaited(_load(reset: true));
                      },
                      sort: _sort,
                      onSelectSort: (value) => unawaited(_selectSort(value)),
                      activeFilterCount: _activeFilterCount,
                      activeLabels: _filterLabels(context),
                      onOpenFilters: _showFilters,
                      onClearOptions: _clearOptions,
                      layout: _layout,
                      onToggleLayout: _toggleLayout,
                      onOpenSearch: _openSearch,
                      onRefresh: _reload,
                      horizontalPadding: horizontalPadding,
                    ),
                  ),
                ),
              if (!fluentWindows && _activeOptionCount > 0)
                SliverToBoxAdapter(
                  child: isCupertino
                      ? _refinedCupertinoFilterSummary(
                          context,
                          _filterLabels(context),
                        )
                      : _LibraryFilterSummary(
                          labels: _filterLabels(context),
                          onClear: _clearOptions,
                        ),
                ),
              if (isCupertino)
                _refinedCupertinoBodySliver(context, page, items)
              else if (_view == _LibraryView.genres &&
                  page != null &&
                  _facets.genres.isEmpty)
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: MediaContentState(
                    icon: Icons.category_outlined,
                    message: context.l10n.text('这个媒体库没有类型信息'),
                  ),
                )
              else if (_view == _LibraryView.genres && page != null)
                _cupertinoGenresSliver(context)
              else if (page == null && _isLoading)
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: MediaContentState(
                    icon: Icons.video_library_outlined,
                    message: context.l10n.text('正在加载媒体库'),
                    loading: true,
                  ),
                )
              else if ((fluentWindows, _error) case (true, MediaServerException(statusCode: 401)))
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.lock_outline_rounded, size: 30),
                        const SizedBox(height: 12),
                        Text(context.l10n.text('登录已过期，请重新登录')),
                        const SizedBox(height: 16),
                        CoveButton(
                          onPressed: () => WindowsLoginRequested(widget.server).dispatch(context),
                          child: Text(context.l10n.text('重新登录')),
                        ),
                      ],
                    ),
                  ),
                )
              else if (page == null && _error != null)
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: MediaContentState(
                    icon: Icons.cloud_off_outlined,
                    message: switch (_error) {
                      MediaServerException(:final message) => context.l10n.text(message),
                      FormatException() => context.l10n.text('服务器返回的数据格式异常'),
                      _ => context.l10n.text('无法加载媒体库'),
                    },
                    onRetry: _reload,
                  ),
                )
              else if (items.isEmpty)
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: MediaContentState(
                    icon: _view == _LibraryView.folders
                        ? Icons.folder_open_outlined
                        : _activeFilterCount > 0
                        ? Icons.filter_alt_off_outlined
                        : Icons.video_library_outlined,
                    message: context.l10n.text(
                      _view == _LibraryView.folders
                          ? '这个媒体库没有文件夹'
                          : _activeFilterCount > 0
                          ? '没有符合筛选条件的内容'
                          : '这个媒体库还没有内容',
                    ),
                  ),
                )
              else
                SliverPadding(
                  padding: EdgeInsets.fromLTRB(
                    horizontalPadding,
                    fluentWindows ? 4 : 8,
                    horizontalPadding,
                    32 + CoveFloatingNavigationInsets.bottomOf(context),
                  ),
                  sliver: SliverLayoutBuilder(
                    builder: (context, constraints) {
                      final layout = AppDisplayLayoutScope.of(context);
                      if (_layout == _LibraryLayout.list) {
                        final itemCount =
                            items.length + (_isLoadingMore ? 1 : 0);
                        return SliverList(
                          delegate: SliverChildBuilderDelegate((
                            context,
                            index,
                          ) {
                            if (index == items.length) {
                              return const Padding(
                                padding: EdgeInsets.symmetric(vertical: 20),
                                child: Center(
                                  child: CircularProgressIndicator(),
                                ),
                              );
                            }
                            return Padding(
                              padding: EdgeInsets.only(
                                bottom: index == items.length - 1 ? 0 : 8,
                              ),
                              child: _withContextMenu(
                                items[index],
                                MediaListTile(
                                  server: widget.server,
                                  item: items[index],
                                  showProgress: items[index].hasResume,
                                  onTap: () => _open(items[index]),
                                ),
                              ),
                            );
                          }, childCount: itemCount),
                        );
                      }
                      final columns = layout.gridColumnsFor(
                        constraints.crossAxisExtent,
                      );
                      final itemWidth =
                          (constraints.crossAxisExtent -
                              (columns - 1) * layout.gridCrossAxisSpacing) /
                          columns;
                      return SliverGrid.builder(
                        itemCount: items.length + (_isLoadingMore ? 1 : 0),
                        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: columns,
                          mainAxisSpacing: layout.gridMainAxisSpacing,
                          crossAxisSpacing: layout.gridCrossAxisSpacing,
                          childAspectRatio: mediaPosterCardAspectRatioForWidth(
                            context,
                            itemWidth,
                          ),
                        ),
                        itemBuilder: (context, index) {
                          if (index == items.length) {
                            return const Center(
                              child: CircularProgressIndicator(),
                            );
                          }
                          return _withContextMenu(
                            items[index],
                            MediaPosterCard(
                              server: widget.server,
                              item: items[index],
                              showProgress: items[index].hasResume,
                              showFocus:
                                  isWindowsDesktop ||
                                  DeviceLayout.isWideLayout(context),
                              onTap: () => _open(items[index]),
                              onQuickPlay: items[index].isPlayable
                                  ? () => _open(items[index], autoplay: true)
                                  : null,
                            ),
                          );
                        },
                      );
                    },
                  ),
                ),
            ],
          );
          if (fluentWindows) {
            return ColoredBox(
              color: CoveWindowsFluentTokens.pageBackground(
                Theme.of(context).brightness,
              ),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(
                    maxWidth: CoveWindowsFluentTokens.pageMaxWidth,
                  ),
                  child: SizedBox.expand(child: scrollView),
                ),
              ),
            );
          }
          if (isCupertino) return scrollView;
          return RefreshIndicator.adaptive(
            onRefresh: _reload,
            triggerMode: RefreshIndicatorTriggerMode.anywhere,
            child: scrollView,
          );
        },
      ),
    );
    if (!usesPlatformPage) return Scaffold(body: content);
    if (isCupertino) {
      return _cupertinoPage(content);
    }
    if (fluentWindows) {
      return CoveWindowsFluentTheme(
        child: Builder(
          builder: (context) => Material(
            color: CoveWindowsFluentTokens.pageBackground(
              Theme.of(context).brightness,
            ),
            child: content,
          ),
        ),
      );
    }
    return CovePageScaffold(
      title: widget.library.name,
      actions: actions,
      body: content,
    );
  }
}

// Kept in this file so the legacy Cupertino part and every non-Apple branch
// retain their existing behavior and callbacks.
extension _RefinedLibraryCupertino on _LibraryPageState {
  Widget _refinedCupertinoHeaderSliver(BuildContext context) {
    final compact = CoveCupertinoLayout.usesAndroidStyle(context);
    final page = _page;
    final int? count = page == null || _isLoading
        ? null
        : _view == _LibraryView.genres
        ? _facets.genres.length
        : page.total;
    return SliverToBoxAdapter(
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            CoveCupertinoTokens.pageHorizontalInset,
            CoveCupertinoTokens.pageTopInset,
            CoveCupertinoTokens.pageHorizontalInset,
            12,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  CoveCupertinoGlassIconButton(
                    icon: cupertino.CupertinoIcons.back,
                    label: context.l10n.text('返回'),
                    onPressed: () => Navigator.maybePop(context),
                  ),
                  if (compact)
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(widget.library.name, maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: CoveCupertinoTypography.navigationTitle(context)),
                            Text([widget.server.displayName, if (count != null) '$count'].join(' · '),
                              maxLines: 1, overflow: TextOverflow.ellipsis,
                              style: CoveCupertinoTypography.metadata(context)),
                          ],
                        ),
                      ),
                    )
                  else
                    const Spacer(),
                  if (page != null && (_isLoading || _error != null)) ...[
                    if (_isLoading)
                      const SizedBox.square(
                        dimension: CoveCupertinoTokens.controlSize,
                        child: Center(
                          child: cupertino.CupertinoActivityIndicator(radius: 8),
                        ),
                      )
                    else
                      _cupertinoHeaderButton(
                        context,
                        cupertino.CupertinoIcons.refresh,
                        context.l10n.text('刷新媒体库'),
                        _reload,
                      ),
                    const SizedBox(width: 8),
                  ],
                  CoveCupertinoFloatingSurface(
                    borderRadius: BorderRadius.circular(20),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _cupertinoHeaderButton(
                          context,
                          cupertino.CupertinoIcons.search,
                          context.l10n.text('搜索'),
                          _openSearch,
                        ),
                        _cupertinoSortMenu(context),
                      ],
                    ),
                  ),
                ],
              ),
              if (!compact) ...[
                const SizedBox(height: 16),
                Text(
                  widget.library.name,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: CoveCupertinoTypography.rootTitle(context),
              ),
              const SizedBox(height: 5),
              Row(
                children: [
                  CoveCupertinoServerIcon(server: widget.server, size: 18),
                  const SizedBox(width: 7),
                  Expanded(
                    child: Text(
                      widget.server.displayName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: CoveCupertinoTypography.metadata(context),
                    ),
                  ),
                  if (count != null) ...[
                    const SizedBox(width: 8),
                    Text(
                      '${context.l10n.text('共')} $count',
                      style: CoveCupertinoTypography.metadata(context),
                    ),
                  ],
                ],
              ),
              ],
              const SizedBox(height: 14),
              _cupertinoViewTabs(context),
            ],
          ),
        ),
      ),
    );
  }

  Widget _refinedCupertinoFilterSummary(
    BuildContext context,
    List<String> labels,
  ) => Padding(
    padding: const EdgeInsets.fromLTRB(
      CoveCupertinoTokens.pageHorizontalInset,
      0,
      CoveCupertinoTokens.pageHorizontalInset,
      2,
    ),
    child: Row(
      children: [
        Expanded(
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final label in labels)
                  Container(
                    margin: const EdgeInsets.only(right: 6),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 7,
                    ),
                    decoration: BoxDecoration(
                      color: cupertino.CupertinoColors.tertiarySystemFill
                          .resolveFrom(context),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Text(
                      label,
                      style: CoveCupertinoTypography.metadata(context).copyWith(
                        color: cupertino.CupertinoColors.label.resolveFrom(context),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
        Semantics(
          button: true,
          label: context.l10n.text('清除筛选与排序'),
          child: cupertino.CupertinoButton(
            minimumSize: const Size.square(40),
            padding: EdgeInsets.zero,
            onPressed: _clearOptions,
            child: Icon(
              cupertino.CupertinoIcons.xmark_circle_fill,
              size: 19,
              color: cupertino.CupertinoColors.secondaryLabel.resolveFrom(context),
            ),
          ),
        ),
      ],
    ),
  );

  Widget _refinedCupertinoBodySliver(
    BuildContext context,
    MediaItemPage? page,
    List<MediaItem> items,
  ) {
    if (_view == _LibraryView.genres &&
        page != null &&
        _facets.genres.isNotEmpty) {
      return _refinedCupertinoGenresSliver(context);
    }
    if (_view == _LibraryView.genres || page == null || items.isEmpty) {
      return _cupertinoBodySliver(context, page, items);
    }
    return _refinedCupertinoItemsSliver(context, items);
  }

  Widget _refinedCupertinoGenresSliver(BuildContext context) => SliverPadding(
    padding: EdgeInsets.fromLTRB(
      CoveCupertinoTokens.pageHorizontalInset,
      6,
      CoveCupertinoTokens.pageHorizontalInset,
      44 + CoveFloatingNavigationInsets.bottomOf(context),
    ),
    sliver: SliverLayoutBuilder(
      builder: (context, constraints) {
        final landscape = _cardOrientation == _LibraryCardOrientation.landscape;
        final textScaler = MediaQuery.textScalerOf(context);
        const spacing = CoveCupertinoTokens.posterCardSpacing;
        final minimumWidth =
            (landscape ? 152.0 : 100.0) * textScaler.scale(14) / 14;
        final columns = ((constraints.crossAxisExtent + spacing) /
                (minimumWidth + spacing))
            .floor()
            .clamp(1, landscape ? 5 : 7)
            .toInt();
        final width =
            (constraints.crossAxisExtent - (columns - 1) * spacing) / columns;
        final height = width / (landscape ? 16 / 9 : 2 / 3) +
            11 +
            textScaler.scale(14) * 1.2 * 2;
        return SliverGrid.builder(
          itemCount: _facets.genres.length,
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: columns,
            mainAxisSpacing: 16,
            crossAxisSpacing: spacing,
            childAspectRatio: width / height,
          ),
          itemBuilder: (context, index) {
            final genre = _facets.genres[index];
            final samples = _programItems
                .where((item) => item.genres.contains(genre))
                .take(4)
                .toList(growable: false);
            return cupertino.CupertinoButton(
              minimumSize: Size.zero,
              padding: EdgeInsets.zero,
              alignment: Alignment.topLeft,
              pressedOpacity: .72,
              onPressed: () => _openGenre(genre),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  AspectRatio(
                    aspectRatio: landscape ? 16 / 9 : 2 / 3,
                    child: ClipRSuperellipse(
                      borderRadius: BorderRadius.circular(
                        landscape
                            ? CoveCupertinoTokens.thumbnailRadius
                            : CoveCupertinoTokens.posterRadius,
                      ),
                      child: _cupertinoGenreMosaic(
                        context,
                        samples,
                        landscape: landscape,
                      ),
                    ),
                  ),
                  const SizedBox(height: 7),
                  Text(
                    genre,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: CoveCupertinoTypography.body(context).copyWith(
                      fontSize: 14,
                      height: 1.2,
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    ),
  );

  Widget _refinedCupertinoItemsSliver(
    BuildContext context,
    List<MediaItem> items,
  ) {
    final padding = EdgeInsets.fromLTRB(
      CoveCupertinoTokens.pageHorizontalInset,
      6,
      CoveCupertinoTokens.pageHorizontalInset,
      44 + CoveFloatingNavigationInsets.bottomOf(context),
    );
    if (_layout == _LibraryLayout.list) {
      return SliverPadding(
        padding: padding,
        sliver: SliverList.builder(
          itemCount: items.length + (_isLoadingMore ? 1 : 0),
          itemBuilder: (context, index) {
            if (index == items.length) {
              return const Padding(
                padding: EdgeInsets.all(20),
                child: Center(child: cupertino.CupertinoActivityIndicator()),
              );
            }
            final item = items[index];
            return Column(
              children: [
                _cupertinoItemMenu(item, _refinedCupertinoListTile(context, item)),
                if (index < items.length - 1)
                  Container(
                    height: .5,
                    color: cupertino.CupertinoColors.separator.resolveFrom(context),
                  ),
              ],
            );
          },
        ),
      );
    }
    return SliverPadding(
      padding: padding,
      sliver: SliverLayoutBuilder(
        builder: (context, constraints) {
          final landscape = _cardOrientation == _LibraryCardOrientation.landscape;
          final textScaler = MediaQuery.textScalerOf(context);
          final scale = textScaler.scale(14) / 14;
          const spacing = CoveCupertinoTokens.posterCardSpacing;
          final minimumWidth = (landscape ? 152.0 : 100.0) * scale;
          final columns = ((constraints.crossAxisExtent + spacing) /
                  (minimumWidth + spacing))
              .floor()
              .clamp(1, landscape ? 5 : 7)
              .toInt();
          final width = (constraints.crossAxisExtent - (columns - 1) * spacing) /
              columns;
          final captionHeight = 8 +
              textScaler.scale(15) * 1.25 * 2 +
              3 +
              textScaler.scale(12) * 16 / 12 +
              4;
          final height = width / (landscape ? 16 / 9 : 2 / 3) + captionHeight;
          return SliverGrid.builder(
            itemCount: items.length + (_isLoadingMore ? 1 : 0),
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: columns,
              mainAxisSpacing: 16,
              crossAxisSpacing: spacing,
              childAspectRatio: width / height,
            ),
            itemBuilder: (context, index) {
              if (index == items.length) {
                return const Center(child: cupertino.CupertinoActivityIndicator());
              }
              final item = items[index];
              return _cupertinoItemMenu(
                item,
                _refinedCupertinoPosterCard(context, item, landscape: landscape),
              );
            },
          );
        },
      ),
    );
  }

  Widget _cupertinoItemMenu(MediaItem item, Widget child) =>
      CupertinoMediaMenu(
        server: widget.server,
        item: item,
        onOpen: () => _open(item),
        onPlay: () => _open(item, autoplay: true),
        onChanged: () {
          if (mounted) {
            unawaited(_load(reset: true, preservePosition: true));
          }
        },
        child: _withContextMenu(item, child),
      );

  Widget _refinedCupertinoListTile(BuildContext context, MediaItem item) =>
      LayoutBuilder(
        builder: (context, constraints) {
          final landscape = _cardOrientation == _LibraryCardOrientation.landscape;
          final imageWidth = landscape
              ? (constraints.maxWidth * .36).clamp(72.0, 132.0).toDouble()
              : (constraints.maxWidth * .22).clamp(60.0, 78.0).toDouble();
          final overview = item.overview?.trim() ?? '';
          return cupertino.CupertinoButton(
            minimumSize: const Size(0, 44),
            padding: const EdgeInsets.symmetric(vertical: 9),
            pressedOpacity: .72,
            onPressed: () => _open(item),
            child: Row(
              children: [
                SizedBox(
                  width: imageWidth,
                  child: AspectRatio(
                    aspectRatio: landscape ? 16 / 9 : 2 / 3,
                    child: _refinedCupertinoArtwork(context, item, landscape),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: CoveCupertinoTypography.body(context),
                      ),
                      if (item.year != null || item.rating != null) ...[
                        const SizedBox(height: 5),
                        Wrap(
                          spacing: 7,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            if (item.year != null)
                              Text(
                                '${item.year}',
                                style: CoveCupertinoTypography.metadata(context),
                              ),
                            if (item.rating != null)
                              CoveCupertinoSearchRatingBadge(rating: item.rating!),
                          ],
                        ),
                      ],
                      if (item.genres.isNotEmpty) ...[
                        const SizedBox(height: 5),
                        Text(
                          item.genres.take(2).join(' · '),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: CoveCupertinoTypography.metadata(context),
                        ),
                      ],
                      if (overview.isNotEmpty) ...[
                        const SizedBox(height: 5),
                        Text(
                          overview,
                          maxLines: landscape ? 2 : 3,
                          overflow: TextOverflow.ellipsis,
                          style: CoveCupertinoTypography.metadata(context)
                              .copyWith(height: 1.3),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      );

  Widget _refinedCupertinoPosterCard(
    BuildContext context,
    MediaItem item, {
    required bool landscape,
  }) => cupertino.CupertinoButton(
    minimumSize: Size.zero,
    padding: EdgeInsets.zero,
    alignment: Alignment.topLeft,
    pressedOpacity: .72,
    onPressed: () => _open(item),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AspectRatio(
          aspectRatio: landscape ? 16 / 9 : 2 / 3,
          child: _refinedCupertinoArtwork(
            context,
            item,
            landscape,
            showRatingBadge: true,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          item.title,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: CoveTextStyle.subheadline.of(context, emphasized: true).copyWith(
            color: CoveCupertinoColors.primaryText(context),
            height: 1.25,
          ),
        ),
        if (item.year != null) ...[
          const SizedBox(height: 3),
          Text(
            '${item.year}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: CoveCupertinoTypography.metadata(context),
          ),
        ],
      ],
    ),
  );

  Widget _refinedCupertinoArtwork(
    BuildContext context,
    MediaItem item,
    bool landscape, {
    bool showRatingBadge = false,
  }) {
    final progress = CoveCupertinoSearchMediaCard.progressOf(item);
    final showCounts = AppDisplayLayoutScope.showSeriesEpisodeCountsOf(context);
    final count = item.isSeries && showCounts ? item.unplayedItemCount : null;
    final playedSeries =
        item.isSeries &&
        showCounts &&
        item.isPlayed &&
        (count == null || count == 0);
    final rating =
        showRatingBadge &&
            !landscape &&
            AppDisplayLayoutScope.showPosterRatingsOf(context)
        ? item.rating
        : null;
    return ClipRSuperellipse(
      borderRadius: BorderRadius.circular(
        landscape
            ? CoveCupertinoTokens.thumbnailRadius
            : CoveCupertinoTokens.posterRadius,
      ),
      child: Stack(
        fit: StackFit.expand,
        children: [
          _cupertinoMediaImage(context, item, landscape: landscape),
          if (progress != null && progress > 0)
            Align(
              alignment: Alignment.bottomLeft,
              child: FractionallySizedBox(
                widthFactor: progress,
                child: const ColoredBox(
                  color: cupertino.CupertinoColors.activeBlue,
                  child: SizedBox(height: 3),
                ),
              ),
            ),
          if (!landscape && count != null && count > 0)
            PositionedDirectional(
              top: 6,
              end: 6,
              child: _cupertinoGridBadge(
                context,
                label: '未看 $count 集',
                value: '$count',
              ),
            )
          else if (!landscape && playedSeries)
            PositionedDirectional(
              top: 6,
              end: 6,
              child: _cupertinoGridBadge(context, label: '已看', value: '✓'),
            ),
          if (rating != null)
            PositionedDirectional(
              bottom: 7,
              end: 6,
              child: _cupertinoGridBadge(
                context,
                label: '评分 ${rating.toStringAsFixed(1)}',
                value: rating.toStringAsFixed(1),
              ),
            ),
        ],
      ),
    );
  }
}

class _LibraryFilterSummary extends StatelessWidget {
  const _LibraryFilterSummary({required this.labels, required this.onClear});

  final List<String> labels;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final isCupertino =
        CoveDesignSystemScope.of(context) == CoveInterfaceStyle.cupertino;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 12, 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          const Icon(Icons.filter_alt_outlined, size: 17),
          const SizedBox(width: 8),
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final label in labels) ...[
                    if (isCupertino)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 7,
                        ),
                        decoration: BoxDecoration(
                          color: cupertino.CupertinoColors.activeBlue
                              .resolveFrom(context)
                              .withValues(alpha: .12),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Text(
                          label,
                          style: TextStyle(
                            color: cupertino.CupertinoColors.activeBlue
                                .resolveFrom(context),
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      )
                    else
                      CoveSelectionChip(
                        label: label,
                        selected: true,
                        onPressed: null,
                      ),
                    const SizedBox(width: 6),
                  ],
                ],
              ),
            ),
          ),
          CoveIconButton(
            onPressed: onClear,
            icon: const Icon(Icons.clear_all_rounded),
            tooltip: context.l10n.text('清除筛选'),
          ),
        ],
      ),
    );
  }
}

class _LibraryFilterSheet extends StatefulWidget {
  const _LibraryFilterSheet({
    required this.type,
    required this.watchState,
    required this.facets,
    required this.genres,
    required this.studios,
    required this.year,
    this.scrollController,
  });

  final _LibraryType type;
  final _LibraryWatchState watchState;
  final MediaLibraryFacets facets;
  final Set<String> genres;
  final Set<String> studios;
  final int? year;
  final ScrollController? scrollController;

  @override
  State<_LibraryFilterSheet> createState() => _LibraryFilterSheetState();
}

class _LibraryFilterSheetState extends State<_LibraryFilterSheet> {
  late var _type = widget.type;
  late var _watchState = widget.watchState;
  late final _genres = {...widget.genres};
  late final _studios = {...widget.studios};
  late var _year = widget.year;

  @override
  Widget build(BuildContext context) => cove_modal.CoveModalSheetContent(
    title: context.l10n.text('筛选'),
    showDragHandle: MediaQuery.sizeOf(context).width < 720,
    scrollController: widget.scrollController,
    content: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 8),
        Text(
          context.l10n.text('媒体类型'),
          style: Theme.of(context).textTheme.labelLarge,
        ),
        const SizedBox(height: 8),
        CoveSegmentedControl<_LibraryType>(
          value: _type,
          items: [
            CoveSegmentedItem(
              value: _LibraryType.all,
              label: context.l10n.text('全部'),
            ),
            CoveSegmentedItem(
              value: _LibraryType.movies,
              label: context.l10n.text('电影'),
            ),
            CoveSegmentedItem(
              value: _LibraryType.series,
              label: context.l10n.text('剧集'),
            ),
          ],
          onChanged: (value) => setState(() => _type = value),
        ),
        const SizedBox(height: 20),
        Text(
          context.l10n.text('观看状态'),
          style: Theme.of(context).textTheme.labelLarge,
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final state in _LibraryWatchState.values)
              CoveSelectionChip(
                label: _watchStateLabel(context, state),
                selected: _watchState == state,
                onPressed: () => setState(() => _watchState = state),
              ),
          ],
        ),
        if (widget.facets.genres.isNotEmpty) ...[
          const SizedBox(height: 20),
          Text(
            context.l10n.text('类型'),
            style: Theme.of(context).textTheme.labelLarge,
          ),
          const SizedBox(height: 8),
          _facetChoices(
            widget.facets.genres,
            _genres,
            (value) => setState(() => _toggle(_genres, value)),
          ),
        ],
        if (widget.facets.studios.isNotEmpty) ...[
          const SizedBox(height: 20),
          Text(
            context.l10n.text('工作室'),
            style: Theme.of(context).textTheme.labelLarge,
          ),
          const SizedBox(height: 8),
          _facetChoices(
            widget.facets.studios,
            _studios,
            (value) => setState(() => _toggle(_studios, value)),
          ),
        ],
        if (widget.facets.years.isNotEmpty) ...[
          const SizedBox(height: 20),
          CoveChoiceFormField<int?>(
            value: _year,
            label: context.l10n.text('上映年份'),
            items: [
              CoveChoiceItem(value: null, label: context.l10n.text('全部')),
              for (final year in widget.facets.years)
                CoveChoiceItem(value: year, label: '$year'),
            ],
            onChanged: (value) => setState(() => _year = value),
          ),
        ],
      ],
    ),
    footer: SizedBox(
      width: double.infinity,
      child: CoveButton(
        onPressed: () => Navigator.pop(
          context,
          _LibraryFilterSelection(
            type: _type,
            watchState: _watchState,
            genres: Set.unmodifiable(_genres),
            studios: Set.unmodifiable(_studios),
            year: _year,
          ),
        ),
        child: Text(context.l10n.text('应用')),
      ),
    ),
  );

  Widget _facetChoices(
    List<String> values,
    Set<String> selected,
    ValueChanged<String> onChanged,
  ) => Wrap(
    spacing: 8,
    runSpacing: 8,
    children: [
      for (final value in values)
        CoveSelectionChip(
          label: value,
          selected: selected.contains(value),
          onPressed: () => onChanged(value),
        ),
    ],
  );

  void _toggle(Set<String> values, String value) {
    if (!values.add(value)) values.remove(value);
  }
}

class _LibraryFilterSelection {
  const _LibraryFilterSelection({
    required this.type,
    required this.watchState,
    required this.genres,
    required this.studios,
    required this.year,
  });

  final _LibraryType type;
  final _LibraryWatchState watchState;
  final Set<String> genres;
  final Set<String> studios;
  final int? year;
}

String _watchStateLabel(BuildContext context, _LibraryWatchState state) =>
    context.l10n.text(switch (state) {
      _LibraryWatchState.all => '全部',
      _LibraryWatchState.unwatched => '未观看',
      _LibraryWatchState.inProgress => '继续观看',
      _LibraryWatchState.watched => '已观看',
      _LibraryWatchState.favorites => '已收藏',
    });

String _sortLabel(BuildContext context, _LibrarySort sort) =>
    context.l10n.text(switch (sort) {
      _LibrarySort.name => '名称',
      _LibrarySort.added => '最近添加',
      _LibrarySort.year => '上映年份',
      _LibrarySort.rating => '社区评分',
    });

_LibrarySort? _librarySortFromValue(String? value) => switch (value) {
  'name' => _LibrarySort.name,
  'added' => _LibrarySort.added,
  'year' => _LibrarySort.year,
  'rating' => _LibrarySort.rating,
  _ => null,
};

_LibraryType? _libraryTypeFromValue(String? value) => switch (value) {
  'all' => _LibraryType.all,
  'movies' => _LibraryType.movies,
  'series' => _LibraryType.series,
  _ => null,
};

_LibraryWatchState? _libraryWatchStateFromValue(String? value) =>
    switch (value) {
      'all' => _LibraryWatchState.all,
      'unwatched' => _LibraryWatchState.unwatched,
      'inProgress' => _LibraryWatchState.inProgress,
      'watched' => _LibraryWatchState.watched,
      'favorites' => _LibraryWatchState.favorites,
      _ => null,
    };

_LibraryLayout? _libraryLayoutFromValue(String? value) => switch (value) {
  'grid' => _LibraryLayout.grid,
  'list' => _LibraryLayout.list,
  _ => null,
};

class _WindowsLibraryStickyHeaderDelegate
    extends SliverPersistentHeaderDelegate {
  const _WindowsLibraryStickyHeaderDelegate({
    required this.hasActiveChips,
    required this.builder,
  });

  final bool hasActiveChips;
  final WidgetBuilder builder;

  @override
  double get minExtent => hasActiveChips ? 152 : 112;

  @override
  double get maxExtent => minExtent;

  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) => builder(context);

  @override
  bool shouldRebuild(covariant _WindowsLibraryStickyHeaderDelegate oldDelegate) =>
      true;
}

class _WindowsLibraryStickyToolbar extends StatelessWidget {
  const _WindowsLibraryStickyToolbar({
    required this.view,
    required this.onSelectView,
    required this.title,
    required this.total,
    required this.isMusicLibrary,
    required this.type,
    required this.onSelectType,
    required this.watchState,
    required this.onSelectWatchState,
    required this.sort,
    required this.onSelectSort,
    required this.activeFilterCount,
    required this.activeLabels,
    required this.onOpenFilters,
    required this.onClearOptions,
    required this.layout,
    required this.onToggleLayout,
    required this.onOpenSearch,
    required this.onRefresh,
    required this.horizontalPadding,
  });

  final _LibraryView view;
  final ValueChanged<_LibraryView> onSelectView;
  final String title;
  final int? total;
  final bool isMusicLibrary;
  final _LibraryType type;
  final ValueChanged<_LibraryType> onSelectType;
  final _LibraryWatchState watchState;
  final ValueChanged<_LibraryWatchState> onSelectWatchState;
  final _LibrarySort sort;
  final ValueChanged<_LibrarySort> onSelectSort;
  final int activeFilterCount;
  final List<String> activeLabels;
  final VoidCallback onOpenFilters;
  final VoidCallback onClearOptions;
  final _LibraryLayout layout;
  final VoidCallback onToggleLayout;
  final VoidCallback onOpenSearch;
  final VoidCallback onRefresh;
  final double horizontalPadding;

  @override
  Widget build(BuildContext context) {
    final brightness = Theme.of(context).brightness;
    final pageBg = CoveWindowsFluentTokens.pageBackground(brightness);
    final selectedBg = CoveWindowsFluentTokens.selectedPillSurface(brightness);
    final selectedFg = CoveWindowsFluentTokens.selectedIndicatorColor(
      brightness,
    );
    final l10n = context.l10n;
    final hasAnyFilter =
        type != _LibraryType.all ||
        watchState != _LibraryWatchState.all ||
        sort != _LibrarySort.name ||
        activeFilterCount > 0;

    return ClipRect(
      child: BackdropFilter(
        filter: ui.ImageFilter.blur(sigmaX: 14, sigmaY: 14),
        child: Container(
          key: const ValueKey('windows-library-sticky-bar'),
          decoration: BoxDecoration(
            color: pageBg.withValues(alpha: 0.86),
            border: Border(
              bottom: BorderSide(
                color: CoveWindowsFluentTokens.subtleBorder(brightness),
              ),
            ),
          ),
          padding: EdgeInsets.fromLTRB(
            horizontalPadding,
            8,
            horizontalPadding,
            8,
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Flexible(
                          child: Text(
                            title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.titleMedium
                                ?.copyWith(
                                  fontSize: 18,
                                  fontWeight: FontWeight.w600,
                                ),
                          ),
                        ),
                        if (total != null) ...[
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: CoveWindowsFluentTokens.chipSurface(
                                brightness,
                              ),
                              borderRadius: BorderRadius.circular(5),
                            ),
                            child: Text(
                              '$total',
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                                color: Theme.of(
                                  context,
                                ).colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  if (!isMusicLibrary) ...[
                    for (final entry in const [
                      (_LibraryView.programs, '影片'),
                      (_LibraryView.genres, '类型'),
                      (_LibraryView.folders, '文件夹'),
                    ]) ...[
                      _LibraryCapsulePill(
                        label: l10n.text(entry.$2),
                        selected: view == entry.$1,
                        accent: selectedFg,
                        selectedBg: selectedBg,
                        onTap: () => onSelectView(entry.$1),
                      ),
                      const SizedBox(width: 6),
                    ],
                  ],
                ],
              ),
              const SizedBox(height: 4),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(children: [
                  if (!isMusicLibrary && view == _LibraryView.programs) ...[
                    for (final entry in const [
                      (_LibraryType.all, '全部'),
                      (_LibraryType.movies, '电影'),
                      (_LibraryType.series, '剧集'),
                    ]) ...[
                      _LibraryCapsulePill(
                        key: ValueKey('windows-library-type-${entry.$1.name}'),
                        label: l10n.text(entry.$2),
                        selected: type == entry.$1,
                        accent: selectedFg,
                        selectedBg: selectedBg,
                        onTap: () => onSelectType(entry.$1),
                      ),
                      const SizedBox(width: 6),
                    ],
                    for (final state in const [_LibraryWatchState.inProgress, _LibraryWatchState.favorites]) ...[
                      _LibraryCapsulePill(
                        label: _watchStateLabel(context, state),
                        selected: watchState == state,
                        accent: selectedFg,
                        selectedBg: selectedBg,
                        onTap: () => onSelectWatchState(
                          watchState == state ? _LibraryWatchState.all : state,
                        ),
                      ),
                      const SizedBox(width: 6),
                    ],
                  ],
                  if (hasAnyFilter) ...[
                    _LibraryCapsulePill(
                      key: const ValueKey('windows-library-quick-reset'),
                      icon: Icons.restart_alt_rounded,
                      label: l10n.text('重置'),
                      selected: false,
                      accent: selectedFg,
                      selectedBg: selectedBg,
                      onTap: onClearOptions,
                    ),
                    const SizedBox(width: 6),
                  ],
              CoveMenuButton(
                minimumWidth: 160,
                actions: [
                  for (final state in _LibraryWatchState.values)
                    CoveMenuAction(
                      label: _watchStateLabel(context, state),
                      selected: watchState == state,
                      onPressed: () => onSelectWatchState(state),
                    ),
                ],
                builder: (context, open, _) => _LibraryCapsulePill(
                  key: const ValueKey('windows-library-watch-state-pill'),
                  icon: Icons.visibility_outlined,
                  label: _watchStateLabel(context, watchState),
                  selected: watchState != _LibraryWatchState.all,
                  trailingChevron: true,
                  accent: selectedFg,
                  selectedBg: selectedBg,
                  onTap: open,
                ),
              ),
              const SizedBox(width: 6),
              CoveMenuButton(
                minimumWidth: 160,
                actions: [
                  for (final item in _LibrarySort.values)
                    CoveMenuAction(
                      label: _sortLabel(context, item),
                      selected: sort == item,
                      onPressed: () => onSelectSort(item),
                    ),
                ],
                builder: (context, open, _) => _LibraryCapsulePill(
                  key: const ValueKey('windows-library-sort-pill'),
                  icon: Icons.sort_rounded,
                  label: _sortLabel(context, sort),
                  selected: sort != _LibrarySort.name,
                  trailingChevron: true,
                  accent: selectedFg,
                  selectedBg: selectedBg,
                  onTap: open,
                ),
              ),
              const SizedBox(width: 6),
              _LibraryCapsulePill(
                key: const ValueKey('windows-library-filter-pill'),
                icon: Icons.tune_rounded,
                label: activeFilterCount > 0
                    ? '${l10n.text('筛选')} ($activeFilterCount)'
                    : l10n.text('筛选'),
                selected: activeFilterCount > 0,
                accent: selectedFg,
                selectedBg: selectedBg,
                onTap: onOpenFilters,
              ),
              const SizedBox(width: 6),
              CoveIconButton(
                onPressed: onToggleLayout,
                icon: Icon(
                  layout == _LibraryLayout.grid
                      ? Icons.view_list_rounded
                      : Icons.grid_view_rounded,
                  size: 18,
                ),
                tooltip: l10n.text(
                  layout == _LibraryLayout.grid ? '切换为列表' : '切换为网格',
                ),
              ),
              CoveIconButton(
                onPressed: onOpenSearch,
                icon: const Icon(Icons.search_rounded, size: 18),
                tooltip: l10n.text('搜索'),
              ),
              CoveIconButton(
                onPressed: onRefresh,
                icon: const Icon(Icons.refresh_rounded, size: 18),
                tooltip: l10n.text('刷新媒体库'),
              ),
            ]),
          ),
          if (activeLabels.isNotEmpty) ...[
            const SizedBox(height: 6),
            Row(
              children: [
                Expanded(
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        for (final label in activeLabels)
                          Container(
                            margin: const EdgeInsetsDirectional.only(end: 6),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: selectedBg,
                              borderRadius: BorderRadius.circular(5),
                            ),
                            child: Text(
                              label,
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w500,
                                color: Theme.of(context).colorScheme.onSurface,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                _LibraryCapsulePill(
                  key: const ValueKey('windows-library-clear-filters'),
                  label: l10n.text('清除'),
                  selected: false,
                  accent: selectedFg,
                  selectedBg: selectedBg,
                  onTap: onClearOptions,
                ),
              ],
            ),
          ],
        ],
      ),
    ),
    ),
    );
  }
}

class _LibraryCapsulePill extends StatefulWidget {
  const _LibraryCapsulePill({
    super.key,
    this.icon,
    required this.label,
    required this.selected,
    required this.accent,
    required this.selectedBg,
    required this.onTap,
    this.trailingChevron = false,
  });

  final IconData? icon;
  final String label;
  final bool selected;
  final Color accent;
  final Color selectedBg;
  final VoidCallback onTap;
  final bool trailingChevron;

  @override
  State<_LibraryCapsulePill> createState() => _LibraryCapsulePillState();
}

class _LibraryCapsulePillState extends State<_LibraryCapsulePill> {
  var _hovered = false;

  @override
  Widget build(BuildContext context) {
    final brightness = Theme.of(context).brightness;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 140),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            color: widget.selected
                ? widget.selectedBg
                : _hovered
                ? CoveWindowsFluentTokens.elevatedHoverSurface(brightness)
                : CoveWindowsFluentTokens.contentSurface(brightness),
            borderRadius: BorderRadius.circular(
              CoveWindowsFluentTokens.controlRadius,
            ),
            border: Border.all(
              color: widget.selected
                  ? CoveWindowsFluentTokens.border(brightness)
                  : CoveWindowsFluentTokens.cardBorderColor(brightness),
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (widget.icon != null) ...[
                Icon(
                  widget.icon,
                  size: 14,
                  color: widget.selected
                      ? widget.accent
                      : Theme.of(context).colorScheme.onSurfaceVariant,
                ),
                const SizedBox(width: 5),
              ],
              Text(
                widget.label,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: widget.selected
                      ? FontWeight.w600
                      : FontWeight.w400,
                  color: Theme.of(context).colorScheme.onSurface,
                ),
              ),
              if (widget.trailingChevron) ...[
                const SizedBox(width: 3),
                Icon(
                  Icons.keyboard_arrow_down_rounded,
                  size: 14,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
