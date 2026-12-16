import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart' as material;
import 'package:url_launcher/url_launcher.dart';

import '../../app/cove_cupertino_design.dart';
import '../../app/cove_localizations.dart';
import '../../app/cove_modal.dart';
import '../../app/cove_motion.dart';
import '../../app/device_layout.dart';
import '../../app/display_layout.dart';
import '../../app/router.dart';
import '../../core/cache/cove_image_cache_manager.dart';
import '../../core/storage/app_preferences.dart';
import '../../core/storage/search_history_store.dart';
import '../../ui/apple_segmented_control.dart';
import '../../ui/typography.dart';
import '../library/media_image_request.dart';
import '../library/media_item.dart';
import '../library/media_server_repository.dart';
import '../library/cupertino_media_menu.dart';
import '../library/person_page.dart';
import '../library/tmdb_api.dart';
import '../servers/server.dart';
import '../servers/session_controller.dart';
import 'cupertino_home_components.dart';
import 'cupertino_public_detail.dart';
import 'cupertino_search_components.dart';

bool _useAndroidSearchPosters(BuildContext context) =>
    !kIsWeb &&
    defaultTargetPlatform == TargetPlatform.android &&
    !DeviceLayout.isTv(context);

class CupertinoSearchPage extends StatefulWidget {
  const CupertinoSearchPage({
    super.key,
    required this.preferences,
    required this.session,
    this.initialQuery = '',
    this.initialWidgetItem,
    this.initialServerId,
    this.backgroundColor,
  });

  final AppPreferences preferences;
  final SessionController session;
  final String initialQuery;
  final TmdbDiscoveryItem? initialWidgetItem;
  final String? initialServerId;
  final Color? backgroundColor;

  @override
  State<CupertinoSearchPage> createState() => _CupertinoSearchPageState();
}

class _CupertinoSearchPageState extends State<CupertinoSearchPage> {
  static const _historyKey = '__cupertino_search__';
  static const _previousHistoryKey = '__tmdb_public__';

  late final _client = TmdbClient(
    token: widget.preferences.tmdbReadAccessToken,
    preferences: widget.preferences,
  );
  final _repository = MediaServerRepository();
  final _historyStore = SearchHistoryStore();
  final _query = TextEditingController();
  Timer? _debounce;
  List<TmdbDiscoveryItem>? _mediaResults;
  List<TmdbPersonSearchItem>? _peopleResults;
  List<_ServerSearchResult> _serverResults = const [];
  List<_ServerPeopleSearchResult> _serverPeopleResults = const [];
  Object? _tmdbError;
  List<String> _history = const [];
  var _mode = _PublicSearchMode.titles;
  var _mediaType = CoveCupertinoSearchMediaType.all;
  var _searching = false;
  Object? _searchError;
  var _submittedQuery = '';
  var _searchRevision = 0;
  var _lastQuery = '';
  String? _tmdbConfiguration;
  late CoveCupertinoSearchScope _scope;
  late Set<String> _selectedSourceIds;
  static const _tmdbSource = '__tmdb_public__';

  List<Server> get _servers => List<Server>.of(widget.session.servers);
  bool get _hasPrivateSearchScope => _servers.isNotEmpty;
  bool get _hasPublicSearchScope => _client.isConfigured;
  Set<String> get _availableSourceIds => switch (_scope) {
    CoveCupertinoSearchScope.myMedia => {
      for (final server in _servers) server.id,
    },
    CoveCupertinoSearchScope.publicContent => {
      if (_client.isConfigured) _CupertinoSearchPageState._tmdbSource,
    },
  };
  Set<String> get _defaultSourceIds => _sourceIdsForScope(_scope);

  @override
  void initState() {
    super.initState();
    widget.preferences.addListener(_onTmdbPreferencesChanged);
    _tmdbConfiguration = _currentTmdbConfiguration;
    _scope = _servers.isEmpty
        ? CoveCupertinoSearchScope.publicContent
        : CoveCupertinoSearchScope.myMedia;
    final initialServerId = widget.initialServerId;
    _selectedSourceIds =
        initialServerId != null &&
            _servers.any((server) => server.id == initialServerId)
        ? {initialServerId}
        : _defaultSourceIds;
    if (widget.preferences.searchHistoryEnabled) {
      unawaited(_loadHistory());
    }
    final initial = widget.initialQuery.trim();
    if (initial.isNotEmpty) {
      _query.text = initial;
      _lastQuery = initial;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_search(widgetItem: widget.initialWidgetItem));
      });
    }
  }

  @override
  void dispose() {
    widget.preferences.removeListener(_onTmdbPreferencesChanged);
    _debounce?.cancel();
    _query.dispose();
    _client.dispose();
    _repository.dispose();
    super.dispose();
  }

  void _onTmdbPreferencesChanged() {
    final configuration = _currentTmdbConfiguration;
    if (_tmdbConfiguration == configuration) return;
    _tmdbConfiguration = configuration;
    if (_scope == CoveCupertinoSearchScope.publicContent &&
        !_hasPublicSearchScope &&
        _hasPrivateSearchScope) {
      setState(() {
        _scope = CoveCupertinoSearchScope.myMedia;
        _selectedSourceIds = _defaultSourceIds;
      });
    } else if (_scope == CoveCupertinoSearchScope.publicContent &&
        _hasPublicSearchScope &&
        _selectedSourceIds.isEmpty) {
      setState(() => _selectedSourceIds = _defaultSourceIds);
    }
    if (_query.text.trim().isNotEmpty) unawaited(_search(resetResults: true));
  }

  void _changed(String value) {
    if (_lastQuery == value) return;
    _lastQuery = value;
    _debounce?.cancel();
    _searchRevision++;
    setState(() {
      _searching = value.trim().isNotEmpty;
      if (_searching) return;
      _mediaResults = null;
      _peopleResults = null;
      _serverResults = const [];
      _serverPeopleResults = const [];
      _tmdbError = null;
      _searchError = null;
      _submittedQuery = '';
    });
    if (value.trim().isEmpty) return;
    _debounce = Timer(
      const Duration(milliseconds: 350),
      () => unawaited(_search()),
    );
  }

  Future<void> _search({
    TmdbDiscoveryItem? widgetItem,
    bool recordHistory = false,
    bool resetResults = false,
  }) async {
    _debounce?.cancel();
    final term = _query.text.trim();
    if (term.isEmpty) return;
    final revision = ++_searchRevision;
    final mode = _mode;
    final scope = _scope;
    final mediaType = _mediaType;
    final sourceIds = Set<String>.of(_selectedSourceIds);
    final includeTmdb =
        scope == CoveCupertinoSearchScope.publicContent &&
        sourceIds.contains(_tmdbSource);
    final selectedServers = scope == CoveCupertinoSearchScope.myMedia
        ? _servers
              .where((server) => sourceIds.contains(server.id))
              .toList(growable: false)
        : const <Server>[];
    setState(() {
      _searching = true;
      _searchError = null;
      if (resetResults) {
        _submittedQuery = '';
        _tmdbError = null;
        _mediaResults = null;
        _peopleResults = null;
        _serverResults = const [];
        _serverPeopleResults = const [];
      }
    });
    if (recordHistory && widget.preferences.searchHistoryEnabled) {
      unawaited(_recordHistory(term));
    }
    try {
      if (mode == _PublicSearchMode.titles) {
        final results = await Future.wait<Object>([
          if (includeTmdb)
            _client
                .search(term)
                .then<Object>(
                  (items) => items,
                  onError: (Object error) => error,
                ),
          Future.wait(
            selectedServers.map((server) async {
              try {
                final provider = widgetItem?.widgetProviderIds?.entries
                    .where((pair) => RegExp(r'^[1-9]\d*$').hasMatch(pair.value)).firstOrNull;
                if (provider != null && widgetItem != null) {
                  try {
                    final exact = await _repository.searchByProvider(server, provider,
                        !widgetItem.hasKnownMediaType ? 'Movie,Series' : widgetItem.isMovie ? 'Movie' : 'Series');
                    if (exact.isNotEmpty) return _ServerSearchResult(server, exact);
                  } on MediaServerException catch (error) {
                    if (!error.isUnsupportedRoute && error.statusCode != 400) rethrow;
                  }
                }
                final items = await _repository.search(
                  server,
                  term,
                  includeItemTypes: switch (mediaType) {
                    CoveCupertinoSearchMediaType.all => 'Movie,Series,Episode',
                    CoveCupertinoSearchMediaType.movies => 'Movie',
                    CoveCupertinoSearchMediaType.series => 'Series',
                    CoveCupertinoSearchMediaType.episodes => 'Episode',
                    CoveCupertinoSearchMediaType.videoAudio =>
                      'Video,MusicVideo,Audio',
                    CoveCupertinoSearchMediaType.collections =>
                      'BoxSet,Playlist,MusicAlbum',
                  },
                );
                return _ServerSearchResult(server, items);
              } on Object catch (error) {
                return _ServerSearchResult(server, const [], error);
              }
            }),
          ),
        ]);
        if (!_isCurrentSearch(
          revision,
          term,
          mode,
          scope,
          mediaType,
          sourceIds,
        )) {
          return;
        }
        setState(() {
          _searching = false;
          _submittedQuery = term;
          final tmdb = includeTmdb ? results.first : null;
          _tmdbError = tmdb is Object && tmdb is! List ? tmdb : null;
          final publicItems = tmdb is List<TmdbDiscoveryItem>
              ? tmdb
              : const <TmdbDiscoveryItem>[];
          _mediaResults = switch (mediaType) {
            CoveCupertinoSearchMediaType.all => publicItems,
            CoveCupertinoSearchMediaType.movies =>
              publicItems.where((item) => item.isMovie).toList(growable: false),
            CoveCupertinoSearchMediaType.series =>
              publicItems
                  .where((item) => !item.isMovie)
                  .toList(growable: false),
            CoveCupertinoSearchMediaType.episodes ||
            CoveCupertinoSearchMediaType.videoAudio ||
            CoveCupertinoSearchMediaType.collections =>
              const <TmdbDiscoveryItem>[],
          };
          _serverResults = results.last as List<_ServerSearchResult>;
        });
        if (mounted && widgetItem != null && term == widgetItem.title.trim() &&
            scope == CoveCupertinoSearchScope.myMedia && ModalRoute.of(context)?.isCurrent == true &&
            _serverResults.every((result) => result.items.length < 50)) {
          final ids = widgetItem.widgetProviderIds ?? const <String, String>{};
          final year = int.tryParse(widgetItem.date?.split('-').first ?? '');
          final matches = <(Server, MediaItem)>[];
          final titles = <(Server, MediaItem)>[];
          for (final result in _serverResults) {
            for (final item in result.items) {
              if (item.type != 'Movie' && !item.isSeries) continue;
              if (widgetItem.hasKnownMediaType && item.isSeries == widgetItem.isMovie) continue;
              final shared = item.providerIds.entries.where((pair) =>
                  pair.value.isNotEmpty && ids.containsKey(pair.key.toLowerCase()));
              if (shared.isNotEmpty) {
                if (shared.every((pair) => ids[pair.key.toLowerCase()] == pair.value) &&
                    (widgetItem.hasKnownMediaType || shared.any((pair) => pair.key.toLowerCase() != 'tmdb'))) {
                  matches.add((result.server, item));
                }
              } else if (item.name.trim().toLowerCase() == term.toLowerCase() &&
                  (year == null || year == item.year) &&
                  _serverResults.every((result) => result.error == null)) {
                titles.add((result.server, item));
              }
            }
          }
          final candidates = matches.isEmpty ? titles : matches;
          if (candidates.length == 1) Navigator.pop(context, candidates.single);
        }
      } else {
        final results = await Future.wait<Object>([
          if (includeTmdb)
            _client
                .searchPeople(term)
                .then<Object>(
                  (items) => items,
                  onError: (Object error) => error,
                ),
          Future.wait(
            selectedServers.map((server) async {
              try {
                final people = await _repository.searchPeople(server, term);
                return _ServerPeopleSearchResult(server, people);
              } on Object catch (error) {
                return _ServerPeopleSearchResult(server, const [], error);
              }
            }),
          ),
        ]);
        if (!_isCurrentSearch(
          revision,
          term,
          mode,
          scope,
          mediaType,
          sourceIds,
        )) {
          return;
        }
        setState(() {
          _searching = false;
          _submittedQuery = term;
          final tmdb = includeTmdb ? results.first : null;
          _tmdbError = tmdb is Object && tmdb is! List ? tmdb : null;
          _peopleResults = tmdb is List<TmdbPersonSearchItem> ? tmdb : const [];
          _serverPeopleResults =
              results.last as List<_ServerPeopleSearchResult>;
        });
      }
    } on Object catch (error) {
      if (!_isCurrentSearch(
        revision,
        term,
        mode,
        scope,
        mediaType,
        sourceIds,
      )) {
        return;
      }
      setState(() {
        _searching = false;
        _submittedQuery = term;
        _searchError = error;
        _mediaResults = null;
        _peopleResults = null;
        _serverResults = const [];
        _serverPeopleResults = const [];
      });
    }
  }

  Future<void> _loadHistory() async {
    final histories = await Future.wait([
      _historyStore.read(_historyKey).catchError((Object _) => <String>[]),
      _historyStore
          .read(_previousHistoryKey)
          .catchError((Object _) => <String>[]),
      ..._servers.map(
        (server) =>
            _historyStore.read(server.id).catchError((Object _) => <String>[]),
      ),
    ]);
    if (!mounted) return;
    final seen = <String>{};
    setState(
      () => _history = [
        for (final term in histories.expand((history) => history))
          if (seen.add(term.toLowerCase())) term,
      ].take(8).toList(),
    );
  }

  Future<void> _recordHistory(String term) async {
    try {
      final history = await _historyStore.add(_historyKey, term);
      if (mounted && _query.text.trim() == term) {
        setState(() => _history = history);
      }
    } on Object {
      // 搜索历史不可用时仍允许正常搜索。
    }
  }

  void _useHistory(String term) {
    _query
      ..text = term
      ..selection = TextSelection.collapsed(offset: term.length);
    _lastQuery = term;
    _debounce?.cancel();
    unawaited(_search(recordHistory: true));
  }

  Future<void> _clearHistory() async {
    try {
      await Future.wait([
        _historyStore.clear(_historyKey),
        _historyStore.clear(_previousHistoryKey),
        ..._servers.map((server) => _historyStore.clear(server.id)),
      ]);
      if (mounted) setState(() => _history = const []);
    } on Object {
      // 保留当前历史，避免把清除失败显示成成功。
    }
  }

  Future<void> _showSourcePicker() async {
    Widget sourcePicker(ScrollController? scrollController) =>
        _CupertinoSourcePicker(
          servers: _scope == CoveCupertinoSearchScope.myMedia
              ? _servers
              : const <Server>[],
          includeTmdb: _scope == CoveCupertinoSearchScope.publicContent,
          selectedSourceIds: _selectedSourceIds,
          defaultSourceIds: _defaultSourceIds,
          tmdbSourceId: _tmdbSource,
          scrollController: scrollController,
        );
    final selected = await showCoveAdaptiveSheet<Set<String>>(
      context,
      barrierLabel: context.l10n.text('关闭来源选择'),
      builder: (sheetContext) => sourcePicker(null),
      snapBuilder: (sheetContext, controller) => sourcePicker(controller),
    );
    if (!mounted || selected == null || _sameSources(selected)) return;
    setState(() => _selectedSourceIds = selected);
    if (_query.text.trim().isNotEmpty) unawaited(_search(resetResults: true));
  }

  void _switchMode(_PublicSearchMode mode) {
    if (_mode == mode) return;
    setState(() {
      _mode = mode;
    });
    if (_query.text.trim().isNotEmpty) unawaited(_search(resetResults: true));
  }

  void _switchScope(CoveCupertinoSearchScope scope) {
    if (scope == _scope) return;
    if (scope == CoveCupertinoSearchScope.myMedia && !_hasPrivateSearchScope) {
      return;
    }
    if (scope == CoveCupertinoSearchScope.publicContent &&
        !_hasPublicSearchScope) {
      return;
    }
    setState(() {
      _scope = scope;
      _selectedSourceIds = _sourceIdsForScope(scope);
      if (scope == CoveCupertinoSearchScope.publicContent &&
          _mediaType != CoveCupertinoSearchMediaType.all &&
          _mediaType != CoveCupertinoSearchMediaType.movies &&
          _mediaType != CoveCupertinoSearchMediaType.series) {
        _mediaType = CoveCupertinoSearchMediaType.all;
      }
      _mediaResults = null;
      _peopleResults = null;
      _serverResults = const [];
      _serverPeopleResults = const [];
      _tmdbError = null;
      _searchError = null;
      _searching = false;
      _submittedQuery = '';
    });
    if (_query.text.trim().isNotEmpty) unawaited(_search());
  }

  void _switchMediaType(CoveCupertinoSearchMediaType mediaType) {
    if (_mediaType == mediaType) return;
    setState(() => _mediaType = mediaType);
    if (_query.text.trim().isNotEmpty) unawaited(_search(resetResults: true));
  }

  Future<void> _showMoreMediaTypes() async {
    final type = await showCoveCupertinoPicker<CoveCupertinoSearchMediaType>(
      context,
      title: '内容类型',
      options: {
        CoveCupertinoSearchMediaType.all: context.l10n.text('全部'),
        CoveCupertinoSearchMediaType.movies: context.l10n.text('电影'),
        CoveCupertinoSearchMediaType.series: context.l10n.text('剧集'),
        CoveCupertinoSearchMediaType.episodes: context.l10n.text('单集'),
        CoveCupertinoSearchMediaType.videoAudio: context.l10n.text('视频与音频'),
        CoveCupertinoSearchMediaType.collections: context.l10n.text('合集与音乐'),
      },
      selected: _mediaType,
    );
    if (mounted && type != null && _scope == CoveCupertinoSearchScope.myMedia) {
      _switchMediaType(type);
    }
  }

  List<String> get _suggestions {
    if (!widget.preferences.searchHistoryEnabled) return const [];
    final term = _query.text.trim().toLowerCase();
    if (term.isEmpty) return const [];
    return _history
        .where((item) => item.toLowerCase().contains(term))
        .where((item) => item.toLowerCase() != term)
        .take(5)
        .toList(growable: false);
  }

  @override
  Widget build(BuildContext context) => CoveCupertinoSearchFrame(
    title: '搜索',
    controller: _query,
    placeholder: '搜索影片、剧集或演员',
    searchBarAtTop: _useAndroidSearchPosters(context),
    searching: _searching,
    beforeSearchBar: _useAndroidSearchPosters(context) &&
            _hasPrivateSearchScope && _hasPublicSearchScope
        ? CoveCupertinoSearchScopeSelector(
            hasMyMedia: _hasPrivateSearchScope,
            hasPublicContent: _hasPublicSearchScope,
            selected: _scope,
            onChanged: _switchScope,
            segmented: true,
          )
        : null,
    backgroundColor: widget.backgroundColor,
    onChanged: _changed,
    onSubmitted: (_) => unawaited(_search(recordHistory: true)),
    leading: CoveCupertinoGlassIconButton(
      icon: CupertinoIcons.back,
      label: '返回',
      onPressed: () => Navigator.maybePop(context),
    ),
    topActions: _scope == CoveCupertinoSearchScope.myMedia
        ? [
            CoveCupertinoGlassIconButton(
              icon: CupertinoIcons.slider_horizontal_3,
              label: '选择搜索来源',
              onPressed: _availableSourceIds.isEmpty ? null : _showSourcePicker,
            ),
          ]
        : const [],
    controls: _modeBar(context),
    child: _content(context),
  );

  Widget _modeBar(BuildContext context) => CoveCupertinoFloatingSurface(
    borderRadius: BorderRadius.circular(22),
    child: AppleSegmentedControl<_PublicSearchMode>(
      value: _mode,
      backgroundColor: const Color(0x00000000),
      options: {
        _PublicSearchMode.titles: context.l10n.text('影视'),
        _PublicSearchMode.people: context.l10n.text('演员'),
      },
      onChanged: _switchMode,
    ),
  );

  Widget _content(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      CoveCupertinoSearchFilters(
        hasMyMedia: _hasPrivateSearchScope,
        hasPublicContent: _hasPublicSearchScope,
        selectedScope: _scope,
        onScopeChanged: _switchScope,
        mediaType: _mediaType,
        onMediaTypeChanged: _switchMediaType,
        showMediaType: _mode == _PublicSearchMode.titles &&
            (_query.text.trim().isNotEmpty ||
                _mediaType != CoveCupertinoSearchMediaType.all),
        showScope: !_useAndroidSearchPosters(context),
        onMoreMediaTypes: _scope == CoveCupertinoSearchScope.myMedia
            ? _showMoreMediaTypes
            : null,
      ),
      CoveCupertinoSearchSuggestions(
        suggestions: _suggestions,
        onSelected: _useHistory,
      ),
      Expanded(child: _contentBody(context)),
    ],
  );

  Widget _contentBody(BuildContext context) {
    if (_availableSourceIds.isEmpty) {
      return const CoveCupertinoSearchEmptyState(
        message: '没有可搜索的媒体来源', icon: CupertinoIcons.square_stack_3d_up,
      );
    }
    if (_selectedSourceIds.isEmpty) {
      return Center(
        child: CupertinoButton(
          onPressed: _showSourcePicker,
          child: Text(context.l10n.text('请选择至少一个媒体来源')),
        ),
      );
    }
    final term = _query.text.trim();
    if (term.isEmpty) {
      final history = widget.preferences.searchHistoryEnabled
          ? _history
          : const <String>[];
      if (history.isEmpty) {
        return const CoveCupertinoSearchEmptyState(message: '输入关键词开始搜索');
      }
      return CoveCupertinoSearchHistoryList(
        history: history,
        onSelected: _useHistory,
        onClear: _clearHistory,
      );
    }
    final pending = _searching || _submittedQuery != term;
    if (pending) {
      final hasResults = _mode == _PublicSearchMode.titles
          ? (_mediaResults?.isNotEmpty ?? false) ||
              _serverResults.any((result) => result.items.isNotEmpty)
          : (_peopleResults?.isNotEmpty ?? false) ||
              _serverPeopleResults.any((result) => result.people.isNotEmpty);
      if (!hasResults) return const SizedBox.shrink();
    }
    return AbsorbPointer(
      absorbing: pending,
      child: ExcludeSemantics(
        excluding: pending,
        child: ExcludeFocus(
          excluding: pending,
          child: Opacity(
            opacity: pending ? .45 : 1,
            child: _results(context, _submittedQuery),
          ),
        ),
      ),
    );
  }

  Widget _results(BuildContext context, String term) {
    if (_searchError != null) {
      return CoveCupertinoStatus(
        message: '搜索失败',
        onRetry: () => unawaited(_search()),
      );
    }
    if (_mode == _PublicSearchMode.titles) {
      final items = _mediaResults ?? const <TmdbDiscoveryItem>[];
      final servers = _serverResults.where(
        (result) => result.items.isNotEmpty || result.error != null,
      );
      final failed =
          _tmdbError != null ||
          _serverResults.any((result) => result.error != null);
      if (items.isEmpty && servers.isEmpty) {
        final allFailed =
            failed &&
            (!_selectedSourceIds.contains(_tmdbSource) || _tmdbError != null) &&
            _serverResults.every((result) => result.error != null);
        return CoveCupertinoStatus(
          message: allFailed
              ? '搜索失败'
              : failed
              ? '部分来源搜索失败'
              : '没有匹配结果',
          onRetry: failed ? () => unawaited(_search()) : null,
        );
      }
      return _mediaResultsView(context, term, items, servers.toList(), failed);
    }
    final items = _peopleResults ?? const <TmdbPersonSearchItem>[];
    final servers = _serverPeopleResults
        .where((result) => result.people.isNotEmpty || result.error != null)
        .toList(growable: false);
    final failed =
        _tmdbError != null ||
        _serverPeopleResults.any((result) => result.error != null);
    if (items.isEmpty && servers.isEmpty) {
      final allFailed =
          failed &&
          (!_selectedSourceIds.contains(_tmdbSource) || _tmdbError != null) &&
          _serverPeopleResults.every((result) => result.error != null);
      return CoveCupertinoStatus(
        message: allFailed
            ? '搜索失败'
            : failed
            ? '部分来源搜索失败'
            : '没有匹配结果',
        onRetry: failed ? () => unawaited(_search()) : null,
      );
    }
    return _peopleResultsView(
      context,
      term,
      items,
      servers,
      failed,
    );
  }

  Widget _mediaResultsView(
    BuildContext context,
    String term,
    List<TmdbDiscoveryItem> items,
    List<_ServerSearchResult> servers,
    bool hasFailure,
  ) {
    final matches = <String, List<({Server server, MediaItem item})>>{};
    if (servers.length > 1) {
      for (final result in servers) {
        for (final item in result.items) {
          final type = item.type.toLowerCase();
          if (type != 'movie' && type != 'series') continue;
          final tmdb = int.tryParse(item.tmdbId ?? '', radix: 10);
          final imdb = item.imdbId?.toLowerCase() ?? '';
          final id = tmdb != null && tmdb > 0 ? 'tmdb:$tmdb'
              : RegExp(r'^tt[0-9]{7,}$').hasMatch(imdb) ? imdb : null;
          if (id == null) continue;
          matches.putIfAbsent('$type:$id', () => []).add((server: result.server, item: item));
        }
      }
    }
    final groups = matches.values.where((group) =>
        group.map((entry) => entry.server.id).toSet().length > 1).toList();
    final grouped = {for (final group in groups) for (final entry in group) entry.item};
    final remaining = [for (final result in servers)
      _ServerSearchResult(result.server, result.items.where((item) => !grouped.contains(item)).toList(), result.error),
    ];
    return ListView(
    padding: const EdgeInsets.fromLTRB(
      CoveCupertinoTokens.compactPageInset,
      0,
      CoveCupertinoTokens.compactPageInset,
      16,
    ),
    physics: const BouncingScrollPhysics(),
    children: [
      if (items.isNotEmpty) _publicMediaSearchSection(context, term, items),
      if (groups.isNotEmpty) ...[
        CoveCupertinoSearchSectionHeader(title: '多个来源', count: groups.length),
        _SearchPosterStrip(itemCount: groups.length, itemBuilder: (context, index, width) {
          final group = groups[index];
          final first = group.first;
          return _SearchPosterCard(
            width: width,
            image: CoveCupertinoMediaImage(server: first.server, item: first.item),
            title: first.item.name,
            metadata: '${group.map((entry) => entry.server.id).toSet().length} 个服务器',
            rating: first.item.rating,
            progress: null,
            onTap: () async {
              final selected = await showCoveChoiceDialog<int>(context,
                title: first.item.title, value: null,
                presentation: CoveChoicePresentation.adaptiveSheet,
                choices: [for (final entry in group.indexed) CoveChoiceOption(
                  value: entry.$1, label: entry.$2.server.displayName,
                  description: CoveCupertinoSearchMediaCard.metadataOf(entry.$2.item,
                      showTechnicalTags: widget.preferences.showSearchTechnicalTags),
                )],
              );
              if (!context.mounted || selected == null) return;
              final choice = group[selected];
              Navigator.of(context).pushNamed(AppRoutes.detail,
                arguments: ServerMediaItemArguments(server: choice.server, item: choice.item));
            },
          );
        }),
      ],
      for (final result in remaining)
        if (result.items.isNotEmpty || result.error != null)
          _serverMediaSearchSection(context, term, result),
      if (_tmdbError != null)
        CoveCupertinoStatus(
          message: '公开内容搜索失败',
          onRetry: () => unawaited(_search()),
        ),
      if (hasFailure && _tmdbError == null)
        CoveCupertinoStatus(
          message: '部分来源搜索失败',
          onRetry: () => unawaited(_search()),
        ),
    ],
  );

  }

  Widget _peopleResultsView(
    BuildContext context,
    String term,
    List<TmdbPersonSearchItem> items,
    List<_ServerPeopleSearchResult> servers,
    bool hasFailure,
  ) => ListView(
    padding: const EdgeInsets.fromLTRB(
      CoveCupertinoTokens.compactPageInset,
      0,
      CoveCupertinoTokens.compactPageInset,
      16,
    ),
    physics: const BouncingScrollPhysics(),
    children: [
      if (items.isNotEmpty) ...[
        CoveCupertinoSearchSectionHeader(
          leading: _publicSourceIcon(context, CupertinoIcons.person_2),
          title: 'TMDB',
          onViewAll: () => Navigator.of(context).push(
            CupertinoPageRoute<void>(
              builder: (_) => CupertinoPublicPeopleResultsPage(
                query: term,
                people: items,
                tmdbToken: widget.preferences.tmdbReadAccessToken,
                preferences: widget.preferences,
              ),
            ),
          ),
        ),
        if (DeviceLayout.isMediumOrWiderLayout(context))
          _CupertinoPublicPeopleGrid(
            people: items,
            tmdbToken: widget.preferences.tmdbReadAccessToken,
            preferences: widget.preferences,
          )
        else
          SizedBox(
            height:
                96 +
                MediaQuery.textScalerOf(context).scale(
                      CoveTextStyle.footnote.size,
                    ) *
                    CoveTextStyle.footnote.leading /
                    CoveTextStyle.footnote.size +
                MediaQuery.textScalerOf(context).scale(
                      CoveTextStyle.caption1.size,
                    ) *
                    CoveTextStyle.caption1.leading /
                    CoveTextStyle.caption1.size,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              clipBehavior: Clip.none,
              itemCount: items.length.clamp(0, 8).toInt(),
              separatorBuilder: (_, _) => const SizedBox(width: 14),
              itemBuilder: (context, index) => _CupertinoPublicPersonCard(
                person: items[index],
                preferences: widget.preferences,
                onTap: () => Navigator.of(context).push(
                  CupertinoPageRoute<void>(
                    builder: (_) => CupertinoPublicPersonDetail(
                      person: items[index],
                      tmdbToken: widget.preferences.tmdbReadAccessToken,
                      preferences: widget.preferences,
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
      for (final result in servers) ...[
        CoveCupertinoSearchSectionHeader(
          leading: CoveCupertinoServerIcon(server: result.server, size: 24),
          title: result.server.displayName,
          onViewAll: result.people.isEmpty
              ? null
              : () => Navigator.of(context).push(
                  CupertinoPageRoute<void>(
                    builder: (_) => CupertinoServerPeopleResultsPage(
                      server: result.server,
                      query: term,
                      people: result.people,
                      preferences: widget.preferences,
                    ),
                  ),
                ),
        ),
        if (result.people.isEmpty && result.error != null)
          CoveCupertinoStatus(
            message: '此来源暂时无法搜索',
            onRetry: () => unawaited(_search()),
          )
        else if (DeviceLayout.isMediumOrWiderLayout(context))
          _CupertinoServerPeopleGrid(
            server: result.server,
            people: result.people,
            preferences: widget.preferences,
          )
        else
          SizedBox(
            height:
                96 +
                MediaQuery.textScalerOf(context).scale(
                      CoveTextStyle.footnote.size,
                    ) *
                    CoveTextStyle.footnote.leading /
                    CoveTextStyle.footnote.size +
                MediaQuery.textScalerOf(context).scale(
                      CoveTextStyle.caption1.size,
                    ) *
                    CoveTextStyle.caption1.leading /
                    CoveTextStyle.caption1.size,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              clipBehavior: Clip.none,
              itemCount: result.people.length.clamp(0, 8).toInt(),
              separatorBuilder: (_, _) => const SizedBox(width: 14),
              itemBuilder: (context, index) {
                final person = result.people[index];
                return _CupertinoServerPersonCard(
                  server: result.server,
                  person: person,
                  onTap: () =>
                      _openServerPerson(context, result.server, person),
                );
              },
            ),
          ),
      ],
      if (_tmdbError != null)
        CoveCupertinoStatus(
          message: '公开内容搜索失败',
          onRetry: () => unawaited(_search()),
        ),
      if (hasFailure && _tmdbError == null)
        CoveCupertinoStatus(
          message: '部分来源搜索失败',
          onRetry: () => unawaited(_search()),
        ),
    ],
  );

  void _openServerPerson(
    BuildContext context,
    Server server,
    MediaPerson person,
  ) {
    if (!person.hasId) return;
    Navigator.of(context).push(
      CoveRoute<void>(
        settings: const RouteSettings(name: '/person'),
        preference: widget.preferences.motionPreference,
        pageTransition: widget.preferences.pageTransition,
        builder: (_) => PersonPage(
          server: server,
          person: person,
          repository: _repository,
          tmdbClient: _client,
          onOpen: (item) => Navigator.of(context).pushNamed(
            AppRoutes.detail,
            arguments: ServerMediaItemArguments(server: server, item: item),
          ),
        ),
      ),
    );
  }

  Widget _publicSourceIcon(BuildContext context, IconData icon) => DecoratedBox(
    decoration: BoxDecoration(
      color: CupertinoColors.tertiarySystemFill.resolveFrom(context),
      shape: BoxShape.circle,
    ),
    child: SizedBox.square(
      dimension: 24,
      child: Icon(
        icon,
        size: 14,
        color: CupertinoColors.secondaryLabel.resolveFrom(context),
      ),
    ),
  );
}

extension _CupertinoSearchPageStateHelpers on _CupertinoSearchPageState {
  String get _currentTmdbConfiguration =>
      '${widget.preferences.tmdbReadAccessToken}|'
      '${widget.preferences.tmdbApiBaseUrl}|'
      '${widget.preferences.tmdbLanguage}';

  Set<String> _sourceIdsForScope(CoveCupertinoSearchScope scope) =>
      switch (scope) {
        CoveCupertinoSearchScope.myMedia => {
          for (final server in _servers) server.id,
        },
        CoveCupertinoSearchScope.publicContent => {
          if (_client.isConfigured) _CupertinoSearchPageState._tmdbSource,
        },
      };

  bool _sameSources(Set<String> selected) =>
      selected.length == _selectedSourceIds.length &&
      _selectedSourceIds.containsAll(selected);

  bool _isCurrentSearch(
    int revision,
    String term,
    _PublicSearchMode mode,
    CoveCupertinoSearchScope scope,
    CoveCupertinoSearchMediaType mediaType,
    Set<String> sourceIds,
  ) =>
      mounted &&
      revision == _searchRevision &&
      term == _query.text.trim() &&
      mode == _mode &&
      scope == _scope &&
      mediaType == _mediaType &&
      sourceIds.length == _selectedSourceIds.length &&
      _selectedSourceIds.containsAll(sourceIds);

  Widget _publicMediaSearchSection(
    BuildContext context,
    String term,
    List<TmdbDiscoveryItem> items,
  ) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      CoveCupertinoSearchSectionHeader(
        leading: _publicSourceIcon(context, CupertinoIcons.globe),
        title: 'TMDB',
        onViewAll: () => Navigator.of(context).push(
          CupertinoPageRoute<void>(
            builder: (_) => CupertinoPublicSearchResultsPage(
              query: term,
              items: items,
              session: widget.session,
              tmdbToken: widget.preferences.tmdbReadAccessToken,
              preferences: widget.preferences,
            ),
          ),
        ),
      ),
      if (_useAndroidSearchPosters(context))
        _SearchPosterStrip(
          itemCount: items.length,
          itemBuilder: (context, index, width) => _publicSearchPoster(
            context,
            items[index],
            widget.session,
            widget.preferences.tmdbReadAccessToken,
            widget.preferences,
            width,
          ),
        )
      else
        ..._resultRows(context, [
          for (final item in items.take(8))
            CoveCupertinoSearchMediaRow(
              image: _publicLandscapeImage(context, item, widget.preferences),
              title: item.title,
              metadata: _publicMediaMetadata(item),
              rating: item.rating,
              onTap: () => Navigator.of(context).push(
                CupertinoPageRoute<void>(
                  builder: (_) => CupertinoPublicDetail(
                    item: item,
                    session: widget.session,
                    tmdbToken: widget.preferences.tmdbReadAccessToken,
                    preferences: widget.preferences,
                  ),
                ),
              ),
            ),
        ]),
    ],
  );

  Widget _serverMediaSearchSection(
    BuildContext context,
    String term,
    _ServerSearchResult result,
  ) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      CoveCupertinoSearchSectionHeader(
        leading: _useAndroidSearchPosters(context)
            ? null
            : CoveCupertinoServerIcon(server: result.server, size: 24),
        title: result.server.displayName,
        actionLabel: _useAndroidSearchPosters(context)
            ? result.items.length >= 50
                  ? '≥50'
                  : '${result.items.length}'
            : '查看全部',
        actionSemanticLabel: _useAndroidSearchPosters(context) ? '查看全部' : null,
        onViewAll: result.items.isEmpty
            ? null
            : () => Navigator.of(context).push(
                CupertinoPageRoute<void>(
                  builder: (_) => CupertinoServerSearchResultsPage(
                    server: result.server,
                    query: term,
                    items: result.items,
                  ),
                ),
              ),
      ),
      if (result.items.isEmpty && result.error != null)
        CoveCupertinoStatus(
          message: '此来源暂时无法搜索',
          onRetry: () => unawaited(_search()),
        )
      else if (_useAndroidSearchPosters(context))
        _SearchPosterStrip(
          itemCount: result.items.length,
          itemBuilder: (context, index, width) => _serverSearchPoster(
            context,
            result.server,
            result.items[index],
            result.items[index].name,
            widget.preferences.showSearchTechnicalTags,
            width,
            onChanged: () {
              if (mounted) unawaited(_search());
            },
          ),
        )
      else
        ..._resultRows(context, [
          for (final item in result.items.take(8))
            CoveCupertinoSearchMediaRow(
              image: CoveCupertinoMediaImage(
                server: result.server,
                item: item,
                landscape: true,
                borderRadius: BorderRadius.circular(
                  CoveCupertinoTokens.thumbnailRadius,
                ),
              ),
              title: item.name,
              metadata: CoveCupertinoSearchMediaCard.metadataOf(
                item,
                showTechnicalTags: widget.preferences.showSearchTechnicalTags,
              ),
              rating: item.rating,
              progress: CoveCupertinoSearchMediaCard.progressOf(item),
              onTap: () => Navigator.of(context).pushNamed(
                AppRoutes.detail,
                arguments: ServerMediaItemArguments(
                  server: result.server,
                  item: item,
                ),
              ),
            ),
        ]),
    ],
  );

  /// 行卡列表之间垫半透明 hairline,缩进到信息列起点,与 iOS 分组列表一致。
  List<Widget> _resultRows(BuildContext context, List<Widget> rows) => [
    for (var index = 0; index < rows.length; index++) ...[
      if (index > 0)
        LayoutBuilder(
          builder: (context, constraints) => Container(
            height: 0.5,
            margin: EdgeInsetsDirectional.only(
              start: (constraints.maxWidth * .36)
                      .clamp(72.0, CoveCupertinoSearchMediaRow.thumbnailWidth)
                      .toDouble() +
                  CoveCupertinoSearchMediaRow.contentGap,
            ),
            color: CupertinoColors.separator.resolveFrom(context),
          ),
        ),
      rows[index],
    ],
  ];

}

Widget _serverSearchPoster(
  BuildContext context,
  Server server,
  MediaItem item,
  String title,
  bool showTechnicalTags,
  double width, {
  VoidCallback? onChanged,
}) => CupertinoMediaMenu(
  server: server,
  item: item,
  onChanged: onChanged,
  child: _SearchPosterCard(
    width: width,
    image: CoveCupertinoMediaImage(server: server, item: item),
    title: title,
    metadata: CoveCupertinoSearchMediaCard.metadataOf(
      item,
      showTechnicalTags: showTechnicalTags,
    ),
    rating: AppDisplayLayoutScope.showPosterRatingsOf(context) ? null : item.rating,
    progress: CoveCupertinoSearchMediaCard.progressOf(item),
    onTap: () => Navigator.of(context).pushNamed(
      AppRoutes.detail,
      arguments: ServerMediaItemArguments(server: server, item: item),
    ),
  ),
);

Widget _publicSearchPoster(
  BuildContext context,
  TmdbDiscoveryItem item,
  SessionController session,
  String tmdbToken,
  AppPreferences? preferences,
  double width,
) {
  final path = item.posterPath?.trim().isNotEmpty == true
      ? item.posterPath
      : item.backdropPath;
  final url = tmdbImageUrl(path, size: 'w342', preferences: preferences);
  final placeholder = ColoredBox(
    color: CupertinoColors.tertiarySystemGroupedBackground.resolveFrom(context),
    child: Center(
      child: Icon(
        CupertinoIcons.film,
        size: 30,
        color: CupertinoColors.tertiaryLabel.resolveFrom(context),
      ),
    ),
  );
  return _SearchPosterCard(
    width: width,
    image: url == null
        ? placeholder
        : CachedNetworkImage(
            imageUrl: url,
            fit: BoxFit.cover,
            placeholder: (_, _) => placeholder,
            errorWidget: (_, _, _) => placeholder,
          ),
    title: item.title,
    metadata: _publicMediaMetadata(item),
    rating: item.rating,
    onTap: () => Navigator.of(context).push(
      CupertinoPageRoute<void>(
        builder: (_) => CupertinoPublicDetail(
          item: item,
          session: session,
          tmdbToken: tmdbToken,
          preferences: preferences,
        ),
      ),
    ),
  );
}

typedef _SearchPosterBuilder = Widget Function(
  BuildContext context,
  int index,
  double width,
);

class _SearchPosterStrip extends StatelessWidget {
  const _SearchPosterStrip({
    required this.itemCount,
    required this.itemBuilder,
  });

  final int itemCount;
  final _SearchPosterBuilder itemBuilder;

  @override
  Widget build(BuildContext context) {
    final textScaler = MediaQuery.textScalerOf(context);
    const titleStyle = CoveTextStyle.subheadline;
    const metadataStyle = CoveTextStyle.caption1;
    final width =
        CoveCupertinoTokens.posterCardWidth *
        (textScaler.scale(titleStyle.size) / titleStyle.size).clamp(1.0, 2.0);
    final height =
        width / CoveCupertinoTokens.posterAspectRatio +
        7 +
        textScaler.scale(titleStyle.size) *
            titleStyle.leading / titleStyle.size * 2 +
        3 +
        textScaler.scale(metadataStyle.size) *
            metadataStyle.leading / metadataStyle.size * 2;
    return SizedBox(
      height: height,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        physics: const BouncingScrollPhysics(),
        itemCount: itemCount,
        separatorBuilder: (_, _) =>
            const SizedBox(width: CoveCupertinoTokens.posterCardSpacing),
        itemBuilder: (context, index) => itemBuilder(context, index, width),
      ),
    );
  }
}

class _SearchPosterGrid extends StatelessWidget {
  const _SearchPosterGrid({required this.itemCount, required this.itemBuilder});

  final int itemCount;
  final _SearchPosterBuilder itemBuilder;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      const spacing = CoveCupertinoTokens.posterCardSpacing;
      const titleStyle = CoveTextStyle.subheadline;
      final scale = (MediaQuery.textScalerOf(context).scale(titleStyle.size) /
              titleStyle.size).clamp(
        1.0,
        2.0,
      );
      final columns =
          ((constraints.maxWidth + spacing) /
                  (CoveCupertinoTokens.posterCardWidth * scale + spacing))
              .floor()
              .clamp(1, 7);
      final width = (constraints.maxWidth - (columns - 1) * spacing) / columns;
      return Wrap(
        spacing: spacing,
        runSpacing: 16,
        children: [
          for (var index = 0; index < itemCount; index++)
            itemBuilder(context, index, width),
        ],
      );
    },
  );
}

class _SearchPosterCard extends StatelessWidget {
  const _SearchPosterCard({
    required this.width,
    required this.image,
    required this.title,
    required this.metadata,
    required this.onTap,
    this.rating,
    this.progress,
  });

  final double width;
  final Widget image;
  final String title;
  final String metadata;
  final VoidCallback onTap;
  final double? rating;
  final double? progress;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: width,
    child: CupertinoButton(
      minimumSize: Size.zero,
      padding: EdgeInsets.zero,
      alignment: Alignment.topLeft,
      pressedOpacity: .72,
      onPressed: onTap,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AspectRatio(
            aspectRatio: CoveCupertinoTokens.posterAspectRatio,
            child: ClipRSuperellipse(
              borderRadius: BorderRadius.circular(
                CoveCupertinoTokens.posterRadius,
              ),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  image,
                  if (rating != null)
                    PositionedDirectional(
                      end: 6,
                      bottom: 6,
                      child: CoveCupertinoSearchRatingBadge(rating: rating!),
                    ),
                  if (progress != null && progress! > 0)
                    Align(
                      alignment: Alignment.bottomLeft,
                      child: FractionallySizedBox(
                        widthFactor: progress!.clamp(0.0, 1.0),
                        child: ColoredBox(
                          color: CoveCupertinoColors.selectionAccent(context),
                          child: const SizedBox(height: 3),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 7),
          Text(
            title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: CoveTextStyle.subheadline.of(context, emphasized: true)
                .copyWith(color: CoveCupertinoColors.primaryText(context)),
          ),
          if (metadata.isNotEmpty) ...[
            const SizedBox(height: 3),
            Text(
              metadata,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: CoveTextStyle.caption1.of(context).copyWith(
                color: CoveCupertinoColors.secondaryText(context),
              ),
            ),
          ],
        ],
      ),
    ),
  );
}

Widget _publicLandscapeImage(
  BuildContext context,
  TmdbDiscoveryItem item,
  AppPreferences? preferences,
) {
  final placeholder = ColoredBox(
    color: CupertinoColors.tertiarySystemGroupedBackground.resolveFrom(context),
    child: Center(
      child: Icon(
        CupertinoIcons.film,
        size: 30,
        color: CupertinoColors.tertiaryLabel.resolveFrom(context),
      ),
    ),
  );
  final path = item.backdropPath?.trim().isNotEmpty == true
      ? item.backdropPath
      : item.posterPath;
  final url = tmdbImageUrl(path, size: 'w780', preferences: preferences);
  return ClipRSuperellipse(
    borderRadius: BorderRadius.circular(CoveCupertinoTokens.thumbnailRadius),
    child: url == null
        ? placeholder
        : CachedNetworkImage(
            imageUrl: url,
            fit: BoxFit.cover,
            placeholder: (_, _) => placeholder,
            errorWidget: (_, _, _) => placeholder,
          ),
  );
}

String _publicMediaMetadata(TmdbDiscoveryItem item) => [
  if (item.date?.trim().isNotEmpty == true) item.date!.split('-').first,
  item.isMovie ? '电影' : '剧集',
].join(' · ');

enum _PublicSearchMode { titles, people }

class _CupertinoSourcePicker extends StatefulWidget {
  const _CupertinoSourcePicker({
    required this.servers,
    required this.includeTmdb,
    required this.selectedSourceIds,
    required this.defaultSourceIds,
    required this.tmdbSourceId,
    this.scrollController,
  });

  final List<Server> servers;
  final bool includeTmdb;
  final Set<String> selectedSourceIds;
  final Set<String> defaultSourceIds;
  final String tmdbSourceId;
  final ScrollController? scrollController;

  @override
  State<_CupertinoSourcePicker> createState() => _CupertinoSourcePickerState();
}

class _CupertinoSourcePickerState extends State<_CupertinoSourcePicker> {
  late Set<String> _selected = Set<String>.of(widget.selectedSourceIds);

  Set<String> get _allSourceIds => {
    if (widget.includeTmdb) widget.tmdbSourceId,
    for (final server in widget.servers) server.id,
  };

  void _toggle(String sourceId) {
    setState(() {
      if (!_selected.add(sourceId)) _selected.remove(sourceId);
    });
  }

  @override
  Widget build(BuildContext context) => CoveModalSheetContent(
    title: context.l10n.text('来源'),
    showDragHandle: MediaQuery.sizeOf(context).width < 720,
    scrollController: widget.scrollController,
    contentPadding: const EdgeInsets.fromLTRB(16, 2, 16, 0),
    content: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                '${context.l10n.text('搜索来源')}  ${_selected.intersection(_allSourceIds).length}/${_allSourceIds.length}',
                style: CoveCupertinoTypography.status(context),
              ),
            ),
            CupertinoButton(
              minimumSize: const Size(0, 34),
              padding: const EdgeInsets.symmetric(horizontal: 8),
              onPressed: () => setState(() => _selected = _allSourceIds),
              child: Text(context.l10n.text('全选')),
            ),
            CupertinoButton(
              minimumSize: const Size(0, 34),
              padding: const EdgeInsets.symmetric(horizontal: 8),
              onPressed: () => setState(
                () => _selected = _allSourceIds.difference(_selected),
              ),
              child: Text(context.l10n.text('反选')),
            ),
          ],
        ),
        const SizedBox(height: 8),
        CoveCupertinoGroupedSurface(
          child: Column(
            children: [
              if (widget.includeTmdb) ...[
                _sourceRow(
                  context,
                  sourceId: widget.tmdbSourceId,
                  label: 'TMDB',
                  leading: _tmdbIcon(context),
                ),
                if (widget.servers.isNotEmpty) _sourceDivider(context),
              ],
              for (var index = 0; index < widget.servers.length; index++) ...[
                _sourceRow(
                  context,
                  sourceId: widget.servers[index].id,
                  label: widget.servers[index].displayName,
                  leading: CoveCupertinoServerIcon(server: widget.servers[index]),
                ),
                if (index < widget.servers.length - 1) _sourceDivider(context),
              ],
            ],
          ),
        ),
      ],
    ),
    footer: OverflowBar(
      spacing: 12,
      overflowSpacing: 8,
      alignment: MainAxisAlignment.spaceBetween,
      overflowAlignment: OverflowBarAlignment.end,
      children: [
        CupertinoButton(
          onPressed: () => setState(
            () => _selected = Set<String>.of(widget.defaultSourceIds),
          ),
          child: Text(context.l10n.text('重置为默认')),
        ),
        CupertinoButton.filled(
          onPressed: _selected.intersection(_allSourceIds).isEmpty
              ? null : () => Navigator.of(context).pop(_selected.intersection(_allSourceIds)),
          child: Text(context.l10n.text('完成')),
        ),
      ],
    ),
  );

  Widget _sourceRow(
    BuildContext context, {
    required String sourceId,
    required String label,
    required Widget leading,
  }) {
    final selected = _selected.contains(sourceId);
    return Semantics(
      checked: selected,
      button: true,
      label: label,
      onTap: () => _toggle(sourceId),
      child: CupertinoButton(
        minimumSize: const Size.fromHeight(56),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
        alignment: Alignment.centerLeft,
        onPressed: () => _toggle(sourceId),
        child: Row(
          children: [
            leading,
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: CoveCupertinoTypography.body(context),
              ),
            ),
            const SizedBox(width: 10),
            ExcludeSemantics(
              child: CupertinoCheckbox(
                value: selected,
                onChanged: (_) => _toggle(sourceId),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _sourceDivider(BuildContext context) => Container(
    height: .5,
    margin: const EdgeInsetsDirectional.only(start: 58),
    color: CupertinoColors.separator.resolveFrom(context),
  );

  Widget _tmdbIcon(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: CoveCupertinoColors.selectionAccent(context).withValues(alpha: .12),
      shape: BoxShape.circle,
    ),
    child: SizedBox.square(
      dimension: 32,
      child: Icon(
        CupertinoIcons.globe,
        size: 17,
        color: CoveCupertinoColors.selectionAccent(context),
      ),
    ),
  );
}

class _ServerSearchResult {
  const _ServerSearchResult(this.server, this.items, [this.error]);

  final Server server;
  final List<MediaItem> items;
  final Object? error;
}

class _ServerPeopleSearchResult {
  const _ServerPeopleSearchResult(this.server, this.people, [this.error]);

  final Server server;
  final List<MediaPerson> people;
  final Object? error;
}

class CupertinoServerSearchResultsPage extends StatelessWidget {
  const CupertinoServerSearchResultsPage({
    super.key,
    required this.server,
    required this.query,
    required this.items,
  });

  final Server server;
  final String query;
  final List<MediaItem> items;

  @override
  Widget build(BuildContext context) => CoveCupertinoPage(
    title: '搜索结果',
    role: CoveCupertinoPageRole.standard,
    header: _useAndroidSearchPosters(context)
        ? Row(
            children: [
              CoveCupertinoGlassIconButton(
                icon: CupertinoIcons.back,
                label: '返回',
                onPressed: () => Navigator.of(context).pop(),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  query,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: CoveCupertinoTypography.navigationTitle(context),
                ),
              ),
            ],
          )
        : null,
    children: [
      if (!_useAndroidSearchPosters(context))
        CoveCupertinoSearchStatusCard(
          title: server.displayName,
          subtitle: '搜索“$query” · ${items.length} 条结果',
          icon: CupertinoIcons.square_stack_3d_up,
        ),
      if (_useAndroidSearchPosters(context))
        _SearchPosterGrid(
          itemCount: items.length,
          itemBuilder: (context, index, width) => _serverSearchPoster(
            context,
            server,
            items[index],
            items[index].title,
            AppDisplayLayoutScope.showSearchTechnicalTagsOf(context),
            width,
          ),
        )
      else
        for (var index = 0; index < items.length; index++) ...[
          if (index > 0)
            Container(
              height: .5,
              color: CupertinoColors.separator.resolveFrom(context),
            ),
          CoveCupertinoSearchMediaRow(
            image: CoveCupertinoMediaImage(
              server: server,
              item: items[index],
              landscape: true,
              borderRadius: BorderRadius.circular(
                CoveCupertinoTokens.thumbnailRadius,
              ),
            ),
            title: items[index].title,
            metadata: CoveCupertinoSearchMediaCard.metadataOf(
              items[index],
              showTechnicalTags:
                  AppDisplayLayoutScope.showSearchTechnicalTagsOf(context),
            ),
            rating: items[index].rating,
            progress: CoveCupertinoSearchMediaCard.progressOf(items[index]),
            onTap: () => Navigator.of(context).pushNamed(
              AppRoutes.detail,
              arguments: ServerMediaItemArguments(
                server: server,
                item: items[index],
              ),
            ),
          ),
        ],
    ],
  );
}

class CupertinoPublicSearchResultsPage extends StatelessWidget {
  const CupertinoPublicSearchResultsPage({
    super.key,
    required this.query,
    required this.items,
    required this.session,
    required this.tmdbToken,
    this.preferences,
  });

  final String query;
  final List<TmdbDiscoveryItem> items;
  final SessionController session;
  final String tmdbToken;
  final AppPreferences? preferences;

  @override
  Widget build(BuildContext context) => CoveCupertinoPage(
    title: '搜索结果',
    role: CoveCupertinoPageRole.standard,
    children: [
      CoveCupertinoSearchStatusCard(
        title: 'TMDB',
        subtitle: '搜索“$query” · ${items.length} 条结果',
        icon: CupertinoIcons.globe,
      ),
      _CupertinoPublicMediaResults(
        items: items,
        session: session,
        tmdbToken: tmdbToken,
        preferences: preferences,
      ),
    ],
  );
}

class CupertinoPublicPeopleResultsPage extends StatelessWidget {
  const CupertinoPublicPeopleResultsPage({
    super.key,
    required this.query,
    required this.people,
    required this.tmdbToken,
    this.preferences,
  });

  final String query;
  final List<TmdbPersonSearchItem> people;
  final String tmdbToken;
  final AppPreferences? preferences;

  @override
  Widget build(BuildContext context) => CoveCupertinoPage(
    title: '演员结果',
    role: CoveCupertinoPageRole.standard,
    children: [
      CoveCupertinoSearchStatusCard(
        title: '演员',
        subtitle: '搜索“$query” · ${people.length} 条结果',
        icon: CupertinoIcons.person_2,
      ),
      _CupertinoPublicPeopleGrid(
        people: people,
        tmdbToken: tmdbToken,
        preferences: preferences,
      ),
    ],
  );
}

class CupertinoServerPeopleResultsPage extends StatelessWidget {
  const CupertinoServerPeopleResultsPage({
    super.key,
    required this.server,
    required this.query,
    required this.people,
    required this.preferences,
  });

  final Server server;
  final String query;
  final List<MediaPerson> people;
  final AppPreferences preferences;

  @override
  Widget build(BuildContext context) => CoveCupertinoPage(
    title: '演员结果',
    role: CoveCupertinoPageRole.standard,
    children: [
      CoveCupertinoSearchStatusCard(
        title: server.displayName,
        subtitle: '搜索“$query” · ${people.length} 条结果',
        icon: CupertinoIcons.person_2,
      ),
      _CupertinoServerPeopleGrid(
        server: server,
        people: people,
        preferences: preferences,
      ),
    ],
  );
}

class _CupertinoServerPeopleGrid extends StatelessWidget {
  const _CupertinoServerPeopleGrid({
    required this.server,
    required this.people,
    required this.preferences,
  });

  final Server server;
  final List<MediaPerson> people;
  final AppPreferences preferences;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      const spacing = 12.0;
      final textScaler = MediaQuery.textScalerOf(context);
      final scale = textScaler.scale(13) / 13;
      final columns = ((constraints.maxWidth + spacing) / (96 * scale))
          .floor()
          .clamp(scale > 1 ? 2 : 3, 7)
          .toInt();
      final width = (constraints.maxWidth - (columns - 1) * spacing) / columns;
      final imageSize = width.clamp(72, 112).toDouble();
      final height =
          imageSize +
          7 +
          textScaler.scale(CoveTextStyle.footnote.size) *
              CoveTextStyle.footnote.leading /
              CoveTextStyle.footnote.size +
          8;
      return GridView.builder(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        padding: EdgeInsets.zero,
        itemCount: people.length,
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: columns,
          crossAxisSpacing: spacing,
          mainAxisSpacing: 16,
          childAspectRatio: width / height,
        ),
        itemBuilder: (context, index) {
          final person = people[index];
          return _CupertinoServerPersonCard(
            server: server,
            person: person,
            width: width,
            imageSize: imageSize,
            onTap: () => _openPerson(context, person),
          );
        },
      );
    },
  );

  void _openPerson(BuildContext context, MediaPerson person) {
    if (!person.hasId) return;
    Navigator.of(context).push(
      CoveRoute<void>(
        settings: const RouteSettings(name: '/person'),
        preference: preferences.motionPreference,
        pageTransition: preferences.pageTransition,
        builder: (_) => PersonPage(
          server: server,
          person: person,
          onOpen: (item) => Navigator.of(context).pushNamed(
            AppRoutes.detail,
            arguments: ServerMediaItemArguments(server: server, item: item),
          ),
        ),
      ),
    );
  }
}

class _CupertinoServerPersonCard extends StatelessWidget {
  const _CupertinoServerPersonCard({
    required this.server,
    required this.person,
    required this.onTap,
    this.width = 88,
    this.imageSize = 78,
  });

  final Server server;
  final MediaPerson person;
  final VoidCallback onTap;
  final double width;
  final double imageSize;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: width,
    child: CupertinoButton(
      minimumSize: Size.zero,
      padding: EdgeInsets.zero,
      onPressed: onTap,
      child: Column(
        children: [
          _CupertinoServerPersonImage(
            server: server,
            person: person,
            size: imageSize,
          ),
          const SizedBox(height: 7),
          Text(
            person.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: CoveTextStyle.footnote.of(context, emphasized: true)
                .copyWith(color: CoveCupertinoColors.primaryText(context)),
          ),
        ],
      ),
    ),
  );
}

class _CupertinoServerPersonImage extends StatelessWidget {
  const _CupertinoServerPersonImage({
    required this.server,
    required this.person,
    required this.size,
  });

  final Server server;
  final MediaPerson person;
  final double size;

  @override
  Widget build(BuildContext context) {
    final placeholder = ColoredBox(
      color: CupertinoColors.tertiarySystemGroupedBackground.resolveFrom(
        context,
      ),
      child: Center(
        child: Icon(
          CupertinoIcons.person_fill,
          size: size * .36,
          color: CupertinoColors.tertiaryLabel.resolveFrom(context),
        ),
      ),
    );
    final id = person.id?.trim();
    final tag = person.primaryImageTag?.trim();
    final image = id == null || id.isEmpty || tag == null || tag.isEmpty
        ? placeholder
        : () {
            final request = MediaImageRequest.primaryForId(
              server,
              itemId: id,
              primaryImageTag: tag,
              imageBaseUrl: person.imageBaseUrl,
              role: MediaImageRole.poster,
              quality: ImageQuality.standard,
            );
            return CachedNetworkImage(
              imageUrl: request.uri.toString(),
              httpHeaders: request.headers,
              cacheKey: request.cacheKey,
              cacheManager: CoveImageCacheManager.instance,
              fit: BoxFit.cover,
              placeholder: (_, _) => placeholder,
              errorWidget: (_, _, _) => placeholder,
            );
          }();
    return ClipOval(
      child: SizedBox.square(dimension: size, child: image),
    );
  }
}

class _CupertinoPublicMediaResults extends StatelessWidget {
  const _CupertinoPublicMediaResults({
    required this.items,
    required this.session,
    required this.tmdbToken,
    this.preferences,
  });

  final List<TmdbDiscoveryItem> items;
  final SessionController session;
  final String tmdbToken;
  final AppPreferences? preferences;

  @override
  Widget build(BuildContext context) => _useAndroidSearchPosters(context)
      ? _SearchPosterGrid(
          itemCount: items.length,
          itemBuilder: (context, index, width) => _publicSearchPoster(
            context,
            items[index],
            session,
            tmdbToken,
            preferences,
            width,
          ),
        )
      : Column(
          children: [
            for (var index = 0; index < items.length; index++) ...[
              if (index > 0)
                Container(
                  height: .5,
                  color: CupertinoColors.separator.resolveFrom(context),
                ),
              CoveCupertinoSearchMediaRow(
                image: _publicLandscapeImage(
                  context,
                  items[index],
                  preferences,
                ),
                title: items[index].title,
                metadata: _publicMediaMetadata(items[index]),
                rating: items[index].rating,
                onTap: () => Navigator.of(context).push(
                  CupertinoPageRoute<void>(
                    builder: (_) => CupertinoPublicDetail(
                      item: items[index],
                      session: session,
                      tmdbToken: tmdbToken,
                      preferences: preferences,
                    ),
                  ),
                ),
              ),
            ],
          ],
        );
}

class _CupertinoPublicPersonCard extends StatelessWidget {
  const _CupertinoPublicPersonCard({
    required this.person,
    required this.onTap,
    this.preferences,
  });

  final TmdbPersonSearchItem person;
  final AppPreferences? preferences;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 88,
    child: CupertinoButton(
      minimumSize: Size.zero,
      padding: EdgeInsets.zero,
      onPressed: onTap,
      child: Column(
        children: [
          _CupertinoPersonImage(
            person: person,
            size: 78,
            preferences: preferences,
          ),
          const SizedBox(height: 7),
          Text(
            person.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: CoveTextStyle.footnote.of(context, emphasized: true)
                .copyWith(color: CoveCupertinoColors.primaryText(context)),
          ),
          if (person.knownFor.isNotEmpty)
            Text(
              '${context.l10n.text('作品')} · ${person.knownFor.first}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: CoveTextStyle.caption1.of(context).copyWith(
                color: CoveCupertinoColors.secondaryText(context),
              ),
            ),
        ],
      ),
    ),
  );
}

class _CupertinoPersonImage extends StatelessWidget {
  const _CupertinoPersonImage({
    required this.person,
    required this.size,
    this.preferences,
  });

  final TmdbPersonSearchItem person;
  final double size;
  final AppPreferences? preferences;

  @override
  Widget build(BuildContext context) {
    final placeholder = ColoredBox(
      color: CupertinoColors.tertiarySystemGroupedBackground.resolveFrom(
        context,
      ),
      child: Center(
        child: Icon(
          CupertinoIcons.person_fill,
          size: size * .36,
          color: CupertinoColors.tertiaryLabel.resolveFrom(context),
        ),
      ),
    );
    final url = tmdbImageUrl(
      person.profilePath,
      size: 'w185',
      preferences: preferences,
    );
    return ClipOval(
      child: SizedBox.square(
        dimension: size,
        child: url == null
            ? placeholder
            : CachedNetworkImage(
                imageUrl: url,
                fit: BoxFit.cover,
                placeholder: (_, _) => placeholder,
                errorWidget: (_, _, _) => placeholder,
              ),
      ),
    );
  }
}

class _CupertinoPublicPeopleGrid extends StatelessWidget {
  const _CupertinoPublicPeopleGrid({
    required this.people,
    required this.tmdbToken,
    this.preferences,
  });

  final List<TmdbPersonSearchItem> people;
  final String tmdbToken;
  final AppPreferences? preferences;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      const spacing = 12.0;
      final textScaler = MediaQuery.textScalerOf(context);
      final scale =
          textScaler.scale(CoveTextStyle.footnote.size) /
          CoveTextStyle.footnote.size;
      final columns = ((constraints.maxWidth + spacing) / (96 * scale))
          .floor()
          .clamp(scale > 1 ? 2 : 3, 7)
          .toInt();
      final width = (constraints.maxWidth - (columns - 1) * spacing) / columns;
      final imageSize = width.clamp(72, 112).toDouble();
      final height =
          imageSize +
          7 +
          textScaler.scale(CoveTextStyle.footnote.size) *
              CoveTextStyle.footnote.leading /
              CoveTextStyle.footnote.size +
          (people.any((person) => person.knownFor.isNotEmpty)
              ? textScaler.scale(CoveTextStyle.caption1.size) *
                    CoveTextStyle.caption1.leading /
                    CoveTextStyle.caption1.size
              : 0) +
          8;
      return GridView.builder(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        padding: EdgeInsets.zero,
        itemCount: people.length,
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: columns,
          crossAxisSpacing: spacing,
          mainAxisSpacing: 16,
          childAspectRatio: width / height,
        ),
        itemBuilder: (context, index) {
          final person = people[index];
          return _CupertinoPublicPersonGridCard(
            person: person,
            preferences: preferences,
            width: width,
            onTap: () => Navigator.of(context).push(
              CupertinoPageRoute<void>(
                builder: (_) => CupertinoPublicPersonDetail(
                  person: person,
                  tmdbToken: tmdbToken,
                  preferences: preferences,
                ),
              ),
            ),
          );
        },
      );
    },
  );
}

class _CupertinoPublicPersonGridCard extends StatelessWidget {
  const _CupertinoPublicPersonGridCard({
    required this.person,
    required this.width,
    required this.onTap,
    this.preferences,
  });

  final TmdbPersonSearchItem person;
  final AppPreferences? preferences;
  final double width;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => CupertinoButton(
    minimumSize: Size.zero,
    padding: EdgeInsets.zero,
    onPressed: onTap,
    child: Column(
      children: [
        _CupertinoPersonImage(
          person: person,
          size: width.clamp(72, 112),
          preferences: preferences,
        ),
        const SizedBox(height: 7),
        Text(
          person.name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          textAlign: TextAlign.center,
          style: CoveTextStyle.footnote.of(context, emphasized: true)
              .copyWith(color: CoveCupertinoColors.primaryText(context)),
        ),
        if (person.knownFor.isNotEmpty)
          Text(
            '${context.l10n.text('作品')} · ${person.knownFor.first}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: CoveTextStyle.caption1.of(context).copyWith(
              color: CoveCupertinoColors.secondaryText(context),
            ),
          ),
      ],
    ),
  );
}

class CupertinoPublicPersonDetail extends StatefulWidget {
  const CupertinoPublicPersonDetail({
    super.key,
    required this.person,
    this.tmdbToken = '',
    this.preferences,
    this.creditRole,
  });

  final TmdbPersonSearchItem person;
  final String tmdbToken;
  final AppPreferences? preferences;

  /// The person's role in the specific work that opened this page, if known.
  final String? creditRole;

  @override
  State<CupertinoPublicPersonDetail> createState() =>
      _CupertinoPublicPersonDetailState();
}

class _CupertinoPublicPersonDetailState
    extends State<CupertinoPublicPersonDetail> {
  late final TmdbClient _client = TmdbClient(
    token: widget.tmdbToken,
    preferences: widget.preferences,
  );
  late Future<TmdbPersonDetail?>? _detail = _loadDetail();
  var _showFullBiography = false;

  Future<TmdbPersonDetail?>? _loadDetail() => _client.isConfigured
      ? _client.person(
          MediaPerson(
            name: widget.person.name,
            providerIds: {'Tmdb': '${widget.person.id}'},
          ),
        )
      : null;

  void _retryDetail() => setState(() => _detail = _loadDetail());

  @override
  void dispose() {
    _client.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => CoveCupertinoPage(
    title: '演员资料',
    role: CoveCupertinoPageRole.standard,
    children: [
      FutureBuilder<TmdbPersonDetail?>(
        future: _detail,
        builder: (context, snapshot) {
          final value = snapshot.data;
          final biography = value?.biography?.trim() ?? '';
          final metadata = <String>[
            if (value?.knownForDepartment?.trim().isNotEmpty == true)
              value!.knownForDepartment!.trim(),
            if (value?.birthday?.trim().isNotEmpty == true)
              value!.birthday!.trim(),
            if (value?.placeOfBirth?.trim().isNotEmpty == true)
              value!.placeOfBirth!.trim(),
          ];
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 18),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    SizedBox.square(
                      dimension: 96,
                      child: _image(context, value?.profilePath),
                    ),
                    const SizedBox(width: 18),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            value?.name.trim().isNotEmpty == true
                                ? value!.name
                                : widget.person.name,
                            style: CoveCupertinoTypography.rootTitle(context),
                          ),
                          if (widget.creditRole?.trim().isNotEmpty == true) ...[
                            const SizedBox(height: 7),
                            Text(
                              '${context.l10n.text('饰')} ${widget.creditRole!.trim()}',
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: CoveCupertinoTypography.metadata(context),
                            ),
                          ],
                          if (metadata.isNotEmpty) ...[
                            const SizedBox(height: 7),
                            Text(
                              metadata.join(' · '),
                              style: CoveCupertinoTypography.metadata(context),
                            ),
                          ],
                          if (widget.person.knownFor.isNotEmpty) ...[
                            const SizedBox(height: 7),
                            Text(
                              '${context.l10n.text('代表作品')} · '
                              '${widget.person.knownFor.join('、')}',
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: CoveCupertinoTypography.metadata(context),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              if (_detail == null)
                const CoveCupertinoStatus(message: 'TMDB 未配置，无法加载作品资料')
              else if (snapshot.connectionState != ConnectionState.done)
                const CoveCupertinoSearchStatusCard(
                  title: '正在加载演员资料',
                  subtitle: '',
                  loading: true,
                )
              else if (snapshot.hasError)
                CoveCupertinoStatus(message: '无法加载演员资料', onRetry: _retryDetail)
              else if (value == null)
                const CoveCupertinoStatus(message: '暂无详细演员资料')
              else ...[
                if (biography.isNotEmpty) ...[
                  Text(
                    biography,
                    maxLines: _showFullBiography || biography.length <= 200
                        ? null
                        : 5,
                    overflow: _showFullBiography || biography.length <= 200
                        ? TextOverflow.visible
                        : TextOverflow.ellipsis,
                    style: CoveCupertinoTypography.status(context).copyWith(
                      height: 1.5,
                    ),
                  ),
                  if (biography.length > 200)
                    Align(
                      alignment: Alignment.centerLeft,
                      child: CupertinoButton(
                        minimumSize: const Size(44, 40),
                        padding: EdgeInsets.zero,
                        onPressed: () => setState(
                          () => _showFullBiography = !_showFullBiography,
                        ),
                        child: Text(
                          context.l10n.text(_showFullBiography ? '收起' : '展开'),
                          style: CoveCupertinoTypography.body(context),
                        ),
                      ),
                    ),
                  const SizedBox(height: 12),
                ],
                CoveCupertinoSearchSectionHeader(
                  leading: Icon(
                    CupertinoIcons.film,
                    size: 19,
                    color: CupertinoColors.secondaryLabel.resolveFrom(context),
                  ),
                  title: context.l10n.text('影视作品'),
                  count: value.credits.length,
                ),
                if (value.credits.isEmpty)
                  const CoveCupertinoStatus(message: '暂无影视作品')
                else
                  _CupertinoCreditGrid(
                    credits: value.credits,
                    preferences: widget.preferences,
                  ),
              ],
            ],
          );
        },
      ),
      const SizedBox(height: 8),
      Align(
        alignment: Alignment.centerLeft,
        child: CupertinoButton(
          padding: EdgeInsets.zero,
          onPressed: () async {
            final opened = await launchUrl(
              Uri.https('www.themoviedb.org', '/person/${widget.person.id}'),
              mode: LaunchMode.externalApplication,
            );
            if (!opened && context.mounted) {
              await showCoveDialog<void>(
                context,
                builder: (context) => material.AlertDialog(
                  title: const Text('无法打开外部链接'),
                  actions: [
                    material.FilledButton(
                      onPressed: () => Navigator.pop(context),
                      child: const Text('好'),
                    ),
                  ],
                ),
              );
            }
          },
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(context.l10n.text('在 TMDB 查看')),
              const SizedBox(width: 5),
              const Icon(CupertinoIcons.arrow_up_right, size: 14),
            ],
          ),
        ),
      ),
    ],
  );

  Widget _image(BuildContext context, String? detailPath) {
    final path = widget.person.profilePath?.trim().isNotEmpty == true
        ? widget.person.profilePath
        : detailPath;
    final url = tmdbImageUrl(path, preferences: widget.preferences);
    final placeholder = ColoredBox(
      color: CupertinoColors.tertiarySystemGroupedBackground.resolveFrom(
        context,
      ),
      child: Center(
        child: Icon(
          CupertinoIcons.person_fill,
          size: 38,
          color: CupertinoColors.tertiaryLabel.resolveFrom(context),
        ),
      ),
    );
    return ClipOval(
      child: url == null
          ? placeholder
          : CachedNetworkImage(
              imageUrl: url,
              fit: BoxFit.cover,
              placeholder: (_, _) => placeholder,
              errorWidget: (_, _, _) => placeholder,
            ),
    );
  }
}

class _CupertinoCreditGrid extends StatelessWidget {
  const _CupertinoCreditGrid({required this.credits, this.preferences});

  final List<TmdbCredit> credits;
  final AppPreferences? preferences;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      const spacing = CoveCupertinoTokens.posterCardSpacing;
      final textScaler = MediaQuery.textScalerOf(context);
      const titleStyle = CoveTextStyle.subheadline;
      const metadataStyle = CoveTextStyle.caption1;
      final scale = textScaler.scale(titleStyle.size) / titleStyle.size;
      final columns =
          ((constraints.maxWidth + spacing) /
                  (CoveCupertinoTokens.posterCardWidth * scale))
              .floor()
              .clamp(scale > 1 ? 2 : 3, 7)
              .toInt();
      final width = (constraints.maxWidth - (columns - 1) * spacing) / columns;
      final captionHeight =
          7 +
          textScaler.scale(titleStyle.size) *
              titleStyle.leading / titleStyle.size * 2 +
          3 +
          textScaler.scale(metadataStyle.size) *
              metadataStyle.leading / metadataStyle.size +
          12;
      final height = width / CoveCupertinoTokens.posterAspectRatio + captionHeight;
      return GridView.builder(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        padding: EdgeInsets.zero,
        itemCount: credits.length,
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: columns,
          crossAxisSpacing: spacing,
          mainAxisSpacing: 16,
          childAspectRatio: width / height,
        ),
        itemBuilder: (context, index) {
          final credit = credits[index];
          return _CupertinoCreditCard(credit: credit, preferences: preferences);
        },
      );
    },
  );
}

class _CupertinoCreditCard extends StatelessWidget {
  const _CupertinoCreditCard({required this.credit, this.preferences});

  final TmdbCredit credit;
  final AppPreferences? preferences;

  @override
  Widget build(BuildContext context) {
    final url = tmdbImageUrl(
      credit.posterPath,
      size: 'w342',
      preferences: preferences,
    );
    final placeholder = ColoredBox(
      color: CupertinoColors.tertiarySystemGroupedBackground.resolveFrom(context),
      child: Center(
        child: Icon(
          CupertinoIcons.film,
          color: CupertinoColors.tertiaryLabel.resolveFrom(context),
        ),
      ),
    );
    final metadata = <String>[
      if (credit.releaseDate?.trim().isNotEmpty == true)
        credit.releaseDate!.split('-').first,
      if (credit.character?.trim().isNotEmpty == true) credit.character!.trim(),
    ].join(' · ');
    return CupertinoButton(
      minimumSize: Size.zero,
      padding: EdgeInsets.zero,
      onPressed: () =>
          launchUrl(credit.url, mode: LaunchMode.externalApplication),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AspectRatio(
            aspectRatio: CoveCupertinoTokens.posterAspectRatio,
            child: ClipRSuperellipse(
              borderRadius: BorderRadius.circular(
                CoveCupertinoTokens.posterRadius,
              ),
              child: url == null
                  ? placeholder
                  : CachedNetworkImage(
                      imageUrl: url,
                      fit: BoxFit.cover,
                      placeholder: (_, _) => placeholder,
                      errorWidget: (_, _, _) => placeholder,
                    ),
            ),
          ),
          const SizedBox(height: 7),
          Text(
            credit.title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: CoveTextStyle.subheadline.of(context, emphasized: true)
                .copyWith(color: CoveCupertinoColors.primaryText(context)),
          ),
          if (metadata.isNotEmpty)
            Text(
              metadata,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: CoveTextStyle.caption1.of(context).copyWith(
                color: CoveCupertinoColors.secondaryText(context),
              ),
            ),
        ],
      ),
    );
  }
}
