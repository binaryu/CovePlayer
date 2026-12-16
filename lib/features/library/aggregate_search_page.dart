import 'dart:async';

import 'package:flutter/cupertino.dart' as cupertino;
import 'package:flutter/material.dart';

import '../../app/cove_cupertino_design.dart';
import '../../app/cove_design_system.dart';
import '../../app/cove_localizations.dart';
import '../../app/cove_navigation.dart';
import '../../app/display_layout.dart';
import '../../app/router.dart';
import '../../core/storage/search_history_store.dart';
import '../home/cupertino_home_components.dart';
import '../home/cupertino_search_components.dart';
import '../home/media_rail.dart';
import '../servers/server.dart';
import 'media_item.dart';
import 'media_server_repository.dart';
import 'search_page.dart';

class AggregateSearchPage extends StatefulWidget {
  const AggregateSearchPage({
    super.key,
    required this.servers,
    this.initialQuery = '',
    this.searchHistoryEnabled = true,
  });

  final List<Server> servers;
  final String initialQuery;
  final bool searchHistoryEnabled;

  @override
  State<AggregateSearchPage> createState() => _AggregateSearchPageState();
}

class _AggregateSearchPageState extends State<AggregateSearchPage> {
  final _repository = MediaServerRepository();
  final _historyStore = SearchHistoryStore();
  final _query = TextEditingController();
  Timer? _debounce;
  Completer<void>? _searchAbort;
  Future<AggregateSearchResult>? _results;
  final _selectedTypes = <_SearchType>{_SearchType.movies, _SearchType.series};
  List<String> _history = const [];
  String? _serverId;

  List<Server> get _scopedServers => _serverId == null
      ? widget.servers
      : widget.servers
            .where((server) => server.id == _serverId)
            .toList(growable: false);

  @override
  void initState() {
    super.initState();
    final initialQuery = widget.initialQuery.trim();
    if (initialQuery.isNotEmpty) _query.text = initialQuery;
    _query.addListener(_onQueryControllerChanged);
    if (widget.searchHistoryEnabled) _loadHistory();
    if (initialQuery.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _search();
      });
    }
  }

  @override
  void didUpdateWidget(covariant AggregateSearchPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    final oldServerIds = oldWidget.servers.map((server) => server.id).join('|');
    final serverIds = widget.servers.map((server) => server.id).join('|');
    if (oldServerIds != serverIds) unawaited(_loadHistory());
    final initialQuery = widget.initialQuery.trim();
    if (initialQuery == oldWidget.initialQuery.trim() ||
        initialQuery == _query.text.trim()) {
      return;
    }
    _query.value = TextEditingValue(
      text: initialQuery,
      selection: TextSelection.collapsed(offset: initialQuery.length),
    );
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _cancelSearch();
    _query
      ..removeListener(_onQueryControllerChanged)
      ..dispose();
    _repository.dispose();
    super.dispose();
  }

  var _lastObservedQuery = '';

  void _onQueryControllerChanged() => _handleQueryChanged(_query.text);

  void _onQueryChanged(String value) => _handleQueryChanged(value);

  void _handleQueryChanged(String value) {
    if (_lastObservedQuery == value) return;
    _lastObservedQuery = value;
    _debounce?.cancel();
    _cancelSearch();
    // Remove the previous future immediately. A cancelled request can still
    // complete on a later event loop turn and must never remain visible while
    // the user is entering a new query.
    setState(() => _results = null);
    if (value.trim().isEmpty) {
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 350), _search);
  }

  String get _includeItemTypes => [
    for (final type in _SearchType.values)
      if (_selectedTypes.contains(type)) type.includeItemTypes,
  ].join(',');

  void _search({bool recordHistory = false}) {
    final term = _query.text.trim();
    if (term.isEmpty) return;
    final includeItemTypes = _includeItemTypes;
    _cancelSearch();
    final searchAbort = Completer<void>();
    _searchAbort = searchAbort;
    setState(
      () => _results = _searchAll(
        term,
        includeItemTypes,
        abortTrigger: searchAbort.future,
      ),
    );
    if (recordHistory && widget.searchHistoryEnabled) {
      unawaited(_recordHistory(term));
    }
  }

  Future<AggregateSearchResult> _searchAll(
    String term,
    String includeItemTypes, {
    required Future<void> abortTrigger,
  }) async {
    final outcomes = await Future.wait(
      _scopedServers.map((server) async {
        try {
          final items = await _repository.search(
            server,
            term,
            includeItemTypes: includeItemTypes,
            abortTrigger: abortTrigger,
          );
          return AggregateSearchServerResult.success(server, items);
        } on Object {
          return AggregateSearchServerResult.unavailable(server);
        }
      }),
    );
    return AggregateSearchResult.fromServerResults(outcomes);
  }

  void _toggleType(_SearchType type) {
    final selected = _selectedTypes.contains(type);
    if (selected && _selectedTypes.length == 1) return;
    setState(() {
      if (selected) {
        _selectedTypes.remove(type);
      } else {
        _selectedTypes.add(type);
      }
    });
    if (_query.text.trim().isNotEmpty) _search();
  }

  void _selectServer(String? serverId) {
    if (_serverId == serverId) return;
    setState(() => _serverId = serverId);
    unawaited(_loadHistory());
    if (_query.text.trim().isNotEmpty) _search();
  }

  Future<void> _loadHistory() async {
    final scopeKey = _serverScopeKey;
    final histories = await Future.wait(
      _scopedServers.map((server) async {
        try {
          return await _historyStore.read(server.id);
        } on Object {
          return const <String>[];
        }
      }),
    );
    if (!mounted || scopeKey != _serverScopeKey) return;
    setState(
      () => _history = _mergeHistory(histories.expand((items) => items)),
    );
  }

  Future<void> _recordHistory(String term) async {
    final scopeKey = _serverScopeKey;
    final servers = List<Server>.of(_scopedServers);
    final histories = await Future.wait(
      servers.map((server) async {
        try {
          return await _historyStore.add(server.id, term);
        } on Object {
          return const <String>[];
        }
      }),
    );
    if (!mounted || scopeKey != _serverScopeKey || _query.text.trim() != term) {
      return;
    }
    setState(
      () => _history = _mergeHistory(histories.expand((items) => items)),
    );
  }

  String get _serverScopeKey =>
      _scopedServers.map((server) => server.id).join('|');

  List<String> _mergeHistory(Iterable<String> values) {
    final seen = <String>{};
    final merged = <String>[];
    for (final value in values) {
      final term = value.trim();
      if (term.isEmpty || !seen.add(term.toLowerCase())) continue;
      merged.add(term);
      if (merged.length == 12) break;
    }
    return List.unmodifiable(merged);
  }

  void _useSuggestion(String term) {
    _query
      ..text = term
      ..selection = TextSelection.collapsed(offset: term.length);
    _debounce?.cancel();
    _search(recordHistory: true);
  }

  List<String> get _suggestions {
    if (!widget.searchHistoryEnabled) return const [];
    final query = _query.text.trim().toLowerCase();
    if (query.isEmpty) return const [];
    return _history
        .where((term) => term.toLowerCase().contains(query))
        .where((term) => term.toLowerCase() != query)
        .take(5)
        .toList(growable: false);
  }

  void _open(Server server, MediaItem item) {
    Navigator.of(context).pushNamed(
      AppRoutes.detail,
      arguments: ServerMediaItemArguments(server: server, item: item),
    );
  }

  void _cancelSearch() {
    final searchAbort = _searchAbort;
    if (searchAbort != null && !searchAbort.isCompleted) searchAbort.complete();
    _searchAbort = null;
  }

  @override
  Widget build(BuildContext context) {
    final interfaceStyle = CoveDesignSystemScope.of(context);
    if (interfaceStyle == CoveInterfaceStyle.cupertino) {
      return _buildCupertino(context);
    }
    final body = Column(
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(20, 12, 12, 8),
          child: CoveSearchField(
            controller: _query,
            autofocus: true,
            hintText: context.l10n.text('搜索全部服务器'),
            onChanged: _onQueryChanged,
            onSubmitted: (_) => _search(recordHistory: true),
            onCancel: () => Navigator.maybePop(context),
            showCancel: true,
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (
                  var index = 0;
                  index < _SearchType.values.length;
                  index++
                ) ...[
                  if (index > 0) const SizedBox(width: 8),
                  CoveSelectionChip(
                    label: _searchTypeLabel(context, _SearchType.values[index]),
                    selected: _selectedTypes.contains(
                      _SearchType.values[index],
                    ),
                    onPressed: () => _toggleType(_SearchType.values[index]),
                  ),
                ],
              ],
            ),
          ),
        ),
        if (widget.servers.length > 1)
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 0, 8, 4),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  _AggregateSearchScopeTab(
                    label: context.l10n.text('全部'),
                    selected: _serverId == null,
                    onPressed: () => _selectServer(null),
                  ),
                  for (final server in widget.servers)
                    _AggregateSearchScopeTab(
                      label: server.displayName,
                      selected: server.id == _serverId,
                      onPressed: () => _selectServer(server.id),
                    ),
                ],
              ),
            ),
          ),
        if (_suggestions.isNotEmpty)
          SearchSuggestions(
            suggestions: _suggestions,
            onSelected: _useSuggestion,
          ),
        Expanded(
          child: _results == null
              ? _query.text.trim().isNotEmpty
                    ? MediaContentState(
                        icon: Icons.search,
                        message: context.l10n.text('正在搜索全部服务器'),
                        loading: true,
                      )
                    : MediaContentState(
                        icon: Icons.travel_explore,
                        message: context.l10n.text('搜索所有已连接的服务器'),
                      )
              : FutureBuilder<AggregateSearchResult>(
                  future: _results,
                  builder: (context, snapshot) {
                    if (snapshot.connectionState != ConnectionState.done) {
                      return MediaContentState(
                        icon: Icons.search,
                        message: context.l10n.text('正在搜索全部服务器'),
                        loading: true,
                      );
                    }
                    if (snapshot.hasError) {
                      return MediaContentState(
                        icon: Icons.cloud_off_outlined,
                        message: context.l10n.text('搜索失败'),
                        onRetry: _search,
                      );
                    }
                    final results = snapshot.data;
                    if (results == null || results.entries.isEmpty) {
                      return MediaContentState(
                        icon: results?.allServersUnavailable == true
                            ? Icons.cloud_off_outlined
                            : Icons.search_off_outlined,
                        message: context.l10n.text(
                          results?.allServersUnavailable == true
                              ? '所有服务器暂时无法搜索'
                              : results?.hasUnavailableServers == true
                              ? '部分服务器暂时无法搜索'
                              : '没有匹配结果',
                        ),
                        onRetry: results?.hasUnavailableServers == true
                            ? _search
                            : null,
                      );
                    }
                    final groups = results._groups;
                    return ListView(
                      padding: EdgeInsets.only(
                        top: results.hasUnavailableServers ? 4 : 0,
                        bottom:
                            32 + CoveFloatingNavigationInsets.bottomOf(context),
                      ),
                      children: [
                        if (results.hasUnavailableServers)
                          _AggregateSearchUnavailableNotice(
                            count: results.unavailableServers.length,
                            onRetry: _search,
                          ),
                        for (final group in groups) ...[
                          _AggregateSearchGroupHeading(
                            server: group.server,
                            onTap: _serverId == null
                                ? () => _selectServer(group.server.id)
                                : null,
                          ),
                          MediaRail(
                            title: '',
                            server: group.server,
                            items: group.items,
                            onOpen: (item) => _open(group.server, item),
                            showProgress: false,
                            showMediaType: false,
                            showTechnicalTags:
                                AppDisplayLayoutScope.showSearchTechnicalTagsOf(
                                  context,
                                ),
                            showRemainingTime: false,
                            centerText: true,
                            showHeader: false,
                          ),
                          const SizedBox(height: 12),
                        ],
                      ],
                    );
                  },
                ),
        ),
      ],
    );
    if (interfaceStyle == CoveInterfaceStyle.fluent ||
        interfaceStyle == CoveInterfaceStyle.cupertino) {
      return CovePageScaffold(title: context.l10n.text('搜索全部服务器'), body: body);
    }
    return Scaffold(
      appBar: AppBar(title: Text(context.l10n.text('搜索全部服务器'))),
      body: body,
    );
  }

  Widget _buildCupertino(BuildContext context) => CoveCupertinoSearchFrame(
    title: '搜索',
    controller: _query,
    placeholder: '搜索全部服务器',
    onChanged: _onQueryChanged,
    onSubmitted: (_) {
      _debounce?.cancel();
      _search(recordHistory: true);
    },
    leading: CoveCupertinoGlassIconButton(
      icon: cupertino.CupertinoIcons.back,
      label: context.l10n.text('返回'),
      onPressed: () => Navigator.maybePop(context),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _cupertinoTypeChoices(context),
        _cupertinoScopeChoices(context),
        CoveCupertinoSearchSuggestions(
          suggestions: _suggestions,
          onSelected: _useSuggestion,
        ),
        Expanded(child: _cupertinoResults(context)),
      ],
    ),
  );

  Widget _cupertinoTypeChoices(BuildContext context) => SizedBox(
    height: (MediaQuery.textScalerOf(context).scale(13) * 1.3 + 20)
        .clamp(48.0, double.infinity)
        .toDouble(),
    child: ListView.separated(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(
        horizontal: CoveCupertinoTokens.compactPageInset,
      ),
      itemCount: _SearchType.values.length,
      separatorBuilder: (_, _) => const SizedBox(width: 6),
      itemBuilder: (context, index) {
        final type = _SearchType.values[index];
        return _cupertinoChoice(
          context,
          label: _searchTypeLabel(context, type),
          selected: _selectedTypes.contains(type),
          onPressed: () {
            if (_selectedTypes.contains(type) && _selectedTypes.length == 1) {
              return;
            }
            _debounce?.cancel();
            _toggleType(type);
          },
        );
      },
    ),
  );

  Widget _cupertinoScopeChoices(BuildContext context) {
    if (widget.servers.isEmpty) return const SizedBox.shrink();
    if (widget.servers.length == 1) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(
          CoveCupertinoTokens.compactPageInset,
          4,
          CoveCupertinoTokens.compactPageInset,
          10,
        ),
        child: Row(
          children: [
            CoveCupertinoServerIcon(server: widget.servers.single, size: 20),
            const SizedBox(width: 7),
            Expanded(
              child: Text(
                widget.servers.single.displayName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: CoveCupertinoTypography.metadata(context),
              ),
            ),
          ],
        ),
      );
    }
    return SizedBox(
      height: (MediaQuery.textScalerOf(context).scale(13) * 1.3 + 20)
          .clamp(48.0, double.infinity)
          .toDouble(),
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(
          horizontal: CoveCupertinoTokens.compactPageInset,
        ),
        children: [
          _cupertinoChoice(
            context,
            label: context.l10n.text('全部服务器'),
            selected: _serverId == null,
            onPressed: () {
              if (_serverId == null) return;
              _debounce?.cancel();
              _selectServer(null);
            },
          ),
          for (final server in widget.servers) ...[
            const SizedBox(width: 6),
            _cupertinoChoice(
              context,
              label: server.displayName,
              selected: _serverId == server.id,
              onPressed: () {
                if (_serverId == server.id) return;
                _debounce?.cancel();
                _selectServer(server.id);
              },
            ),
          ],
        ],
      ),
    );
  }

  Widget _cupertinoChoice(
    BuildContext context, {
    required String label,
    required bool selected,
    required VoidCallback onPressed,
  }) => Semantics(
    button: true,
    selected: selected,
    child: cupertino.CupertinoButton(
      minimumSize: const Size(0, 40),
      padding: const EdgeInsets.symmetric(horizontal: 12),
      color: selected
          ? cupertino.CupertinoColors.tertiarySystemFill.resolveFrom(context)
          : const Color(0x00000000),
      borderRadius: BorderRadius.circular(16),
      onPressed: onPressed,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 180),
        child: Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: CoveCupertinoTypography.body(context).copyWith(
            fontSize: 13,
            color: selected
                ? cupertino.CupertinoColors.label.resolveFrom(context)
                : cupertino.CupertinoColors.secondaryLabel.resolveFrom(context),
          ),
        ),
      ),
    ),
  );

  Future<void> _clearCupertinoHistory() async {
    final scopeKey = _serverScopeKey;
    final servers = List<Server>.of(_scopedServers);
    try {
      await Future.wait(servers.map((server) => _historyStore.clear(server.id)));
      if (mounted && scopeKey == _serverScopeKey) {
        setState(() => _history = const []);
      }
    } on Object {
      // A partial failure must not be presented as a successful clear.
      if (mounted) await _loadHistory();
    }
  }

  Widget _cupertinoResults(BuildContext context) {
    if (_scopedServers.isEmpty) {
      return const CoveCupertinoSearchEmptyState(message: '没有可搜索的媒体来源');
    }
    final results = _results;
    if (results == null) {
      if (_query.text.trim().isNotEmpty) return _cupertinoLoading();
      final history = widget.searchHistoryEnabled ? _history : const <String>[];
      if (history.isEmpty) {
        return const CoveCupertinoSearchEmptyState(message: '输入关键词开始搜索');
      }
      return CoveCupertinoSearchHistoryList(
        history: history,
        onSelected: _useSuggestion,
        onClear: _clearCupertinoHistory,
      );
    }
    return FutureBuilder<AggregateSearchResult>(
      future: results,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return _cupertinoLoading();
        }
        if (snapshot.hasError) {
          return CoveCupertinoStatus(message: '搜索失败', onRetry: _search);
        }
        final result = snapshot.data;
        if (result == null || result.entries.isEmpty) {
          return CoveCupertinoStatus(
            message: result?.allServersUnavailable == true
                ? '所有服务器暂时无法搜索'
                : result?.hasUnavailableServers == true
                ? '部分服务器暂时无法搜索'
                : '没有匹配结果',
            onRetry: result?.hasUnavailableServers == true ? _search : null,
          );
        }
        return CustomScrollView(
          physics: const cupertino.BouncingScrollPhysics(),
          slivers: [
            if (result.hasUnavailableServers)
              SliverToBoxAdapter(
                child: CoveCupertinoStatus(
                  message: context.l10n.format('有 {count} 个服务器暂时无法搜索', {
                    'count': result.unavailableServers.length,
                  }),
                  onRetry: _search,
                ),
              ),
            for (final group in result._groups) ...[
              SliverPadding(
                padding: const EdgeInsets.symmetric(
                  horizontal: CoveCupertinoTokens.compactPageInset,
                ),
                sliver: SliverToBoxAdapter(
                  child: CoveCupertinoSearchSectionHeader(
                    leading: CoveCupertinoServerIcon(server: group.server, size: 24),
                    title: group.server.displayName,
                    count: group.items.length,
                    actionLabel: '仅此服务器',
                    onViewAll: _serverId == null
                        ? () => _selectServer(group.server.id)
                        : null,
                  ),
                ),
              ),
              SliverPadding(
                padding: const EdgeInsets.symmetric(
                  horizontal: CoveCupertinoTokens.compactPageInset,
                ),
                sliver: SliverList.builder(
                  itemCount: group.items.length,
                  itemBuilder: (context, index) {
                    final item = group.items[index];
                    return Column(
                      children: [
                        if (index > 0)
                          Container(
                            height: .5,
                            color: cupertino.CupertinoColors.separator
                                .resolveFrom(context),
                          ),
                        CoveCupertinoSearchMediaRow(
                          image: CoveCupertinoMediaImage(
                            server: group.server,
                            item: item,
                            landscape: true,
                            borderRadius: BorderRadius.circular(
                              CoveCupertinoTokens.thumbnailRadius,
                            ),
                          ),
                          title: item.title,
                          metadata: CoveCupertinoSearchMediaCard.metadataOf(
                            item,
                            showTechnicalTags:
                                AppDisplayLayoutScope.showSearchTechnicalTagsOf(
                                  context,
                                ),
                          ),
                          rating: item.rating,
                          progress: CoveCupertinoSearchMediaCard.progressOf(item),
                          onTap: () => _open(group.server, item),
                        ),
                      ],
                    );
                  },
                ),
              ),
            ],
            const SliverToBoxAdapter(child: SizedBox(height: 16)),
          ],
        );
      },
    );
  }

  Widget _cupertinoLoading() => ListView(
    padding: const EdgeInsets.symmetric(
      horizontal: CoveCupertinoTokens.compactPageInset,
    ),
    children: const [
      CoveCupertinoSearchStatusCard(
        title: '正在搜索全部服务器',
        subtitle: '',
        loading: true,
      ),
    ],
  );
}

enum _SearchType { movies, series, episodes, videoAudio, collections }

extension on _SearchType {
  String get includeItemTypes => switch (this) {
    _SearchType.movies => 'Movie',
    _SearchType.series => 'Series',
    _SearchType.episodes => 'Episode',
    _SearchType.videoAudio => 'Video,MusicVideo,Audio',
    _SearchType.collections => 'BoxSet,Playlist,MusicAlbum',
  };
}

String _searchTypeLabel(BuildContext context, _SearchType type) =>
    switch (type) {
      _SearchType.movies => context.l10n.text('电影'),
      _SearchType.series => context.l10n.text('剧集'),
      _SearchType.episodes => context.l10n.text('单集'),
      _SearchType.videoAudio => context.l10n.text('视频与音频'),
      _SearchType.collections => context.l10n.text('合集与音乐'),
    };

class _AggregateSearchScopeTab extends StatelessWidget {
  const _AggregateSearchScopeTab({
    required this.label,
    required this.selected,
    required this.onPressed,
  });

  final String label;
  final bool selected;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = selected
        ? theme.colorScheme.primary
        : theme.colorScheme.onSurfaceVariant;
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: InkWell(
        onTap: onPressed,
        borderRadius: BorderRadius.circular(8),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleMedium?.copyWith(
                  color: color,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 6),
              AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                width: 28,
                height: 3,
                decoration: BoxDecoration(
                  color: selected
                      ? theme.colorScheme.primary
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class AggregateSearchEntry {
  const AggregateSearchEntry(this.server, this.item);
  final Server server;
  final MediaItem item;
}

class AggregateSearchServerResult {
  const AggregateSearchServerResult.success(this.server, this.items)
    : isAvailable = true;

  const AggregateSearchServerResult.unavailable(this.server)
    : items = const [],
      isAvailable = false;

  final Server server;
  final List<MediaItem> items;
  final bool isAvailable;
}

class AggregateSearchResult {
  const AggregateSearchResult({
    required this.entries,
    required this.unavailableServers,
    required this.serverCount,
  });

  factory AggregateSearchResult.fromServerResults(
    Iterable<AggregateSearchServerResult> results,
  ) {
    final entries = <AggregateSearchEntry>[];
    final unavailableServers = <Server>[];
    var serverCount = 0;
    for (final result in results) {
      serverCount++;
      if (!result.isAvailable) {
        unavailableServers.add(result.server);
        continue;
      }
      entries.addAll(
        result.items.map((item) => AggregateSearchEntry(result.server, item)),
      );
    }
    return AggregateSearchResult(
      entries: List.unmodifiable(entries),
      unavailableServers: List.unmodifiable(unavailableServers),
      serverCount: serverCount,
    );
  }

  final List<AggregateSearchEntry> entries;
  final List<Server> unavailableServers;
  final int serverCount;

  bool get hasUnavailableServers => unavailableServers.isNotEmpty;

  bool get allServersUnavailable =>
      serverCount > 0 && unavailableServers.length == serverCount;

  List<_AggregateSearchGroup> get _groups {
    final grouped = <String, List<MediaItem>>{};
    final servers = <String, Server>{};
    for (final entry in entries) {
      grouped.putIfAbsent(entry.server.id, () => []).add(entry.item);
      servers[entry.server.id] = entry.server;
    }
    return [
      for (final entry in grouped.entries)
        _AggregateSearchGroup(
          server: servers[entry.key]!,
          items: List.unmodifiable(entry.value),
        ),
    ];
  }
}

class _AggregateSearchGroup {
  const _AggregateSearchGroup({required this.server, required this.items});

  final Server server;
  final List<MediaItem> items;
}

class _AggregateSearchGroupHeading extends StatelessWidget {
  const _AggregateSearchGroupHeading({required this.server, this.onTap});

  final Server server;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 18, 20, 8),
    child: Semantics(
      button: onTap != null,
      label: server.displayName,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 2),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                child: Text(
                  server.displayName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.headlineSmall
                      ?.copyWith(fontSize: 20, fontWeight: FontWeight.w700),
                ),
              ),
              if (onTap != null) ...[
                const SizedBox(width: 2),
                const Icon(Icons.chevron_right_rounded, size: 28),
              ],
            ],
          ),
        ),
      ),
    ),
  );
}

class _AggregateSearchUnavailableNotice extends StatelessWidget {
  const _AggregateSearchUnavailableNotice({
    required this.count,
    required this.onRetry,
  });

  final int count;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 8, 12, 0),
    child: Row(
      children: [
        Icon(
          Icons.cloud_off_outlined,
          size: 18,
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            context.l10n.format('有 {count} 个服务器暂时无法搜索', {'count': count}),
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ),
        CoveIconButton(
          onPressed: onRetry,
          icon: const Icon(Icons.refresh_rounded),
          tooltip: context.l10n.text('重试'),
        ),
      ],
    ),
  );
}
