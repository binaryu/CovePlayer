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

class SearchPage extends StatelessWidget {
  const SearchPage({
    super.key,
    required this.server,
    this.servers = const [],
    this.embedded = false,
    this.active = true,
    this.initialQuery = '',
    this.repository,
  });

  final Server server;
  final List<Server> servers;
  final bool embedded;
  final bool active;
  final String initialQuery;
  final MediaServerRepository? repository;

  @override
  Widget build(BuildContext context) {
    final content = SearchContent(
      server: server,
      servers: servers,
      searchHistoryEnabled: AppDisplayLayoutScope.searchHistoryEnabledOf(
        context,
      ),
      autofocus: !embedded || active,
      initialQuery: initialQuery,
      repository: repository,
      onCancel: embedded ? null : () => Navigator.maybePop(context),
    );
    if (embedded) return content;
    final interfaceStyle = CoveDesignSystemScope.of(context);
    final title = interfaceStyle == CoveInterfaceStyle.fluent
        ? context.l10n.format('搜索 {server}', {'server': server.displayName})
        : context.l10n.text('搜索');
    if (interfaceStyle == CoveInterfaceStyle.cupertino) return content;
    if (interfaceStyle == CoveInterfaceStyle.fluent) {
      return CovePageScaffold(title: title, body: content);
    }
    return Scaffold(
      appBar: AppBar(title: Text(context.l10n.text('搜索'))),
      body: content,
    );
  }
}

class SearchContent extends StatefulWidget {
  const SearchContent({
    super.key,
    required this.server,
    this.servers = const [],
    required this.searchHistoryEnabled,
    this.autofocus = true,
    this.initialQuery = '',
    this.repository,
    this.onCancel,
  });

  final Server server;
  final List<Server> servers;
  final bool searchHistoryEnabled;
  final bool autofocus;
  final String initialQuery;
  final MediaServerRepository? repository;
  final VoidCallback? onCancel;

  @override
  State<SearchContent> createState() => _SearchContentState();
}

class _SearchContentState extends State<SearchContent> {
  late final MediaServerRepository _repository =
      widget.repository ?? MediaServerRepository();
  late final bool _ownsRepository = widget.repository == null;
  final _historyStore = SearchHistoryStore();
  final _query = TextEditingController();
  final _focusNode = FocusNode();
  Timer? _debounce;
  Completer<void>? _searchAbort;
  Map<Server, List<MediaItem>?>? _batches;

  List<({Server server, MediaItem item})> get _results => [
    for (final batch in _batches!.entries)
      for (final item in batch.value ?? const <MediaItem>[])
        (server: batch.key, item: item),
  ];
  List<String> _history = const [];
  var _type = _SearchType.all;
  var _allServersScope = false;

  List<Server> get _availableServers {
    final seen = <String>{widget.server.id};
    return [
      widget.server,
      for (final candidate in widget.servers)
        if (seen.add(candidate.id)) candidate,
    ];
  }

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
  void didUpdateWidget(covariant SearchContent oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.autofocus && !oldWidget.autofocus) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _focusNode.requestFocus();
      });
    }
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
    _query.removeListener(_onQueryControllerChanged);
    _query.dispose();
    _focusNode.dispose();
    if (_ownsRepository) _repository.dispose();
    super.dispose();
  }

  Future<void> _loadHistory() async {
    try {
      final history = await _historyStore.read(widget.server.id);
      if (mounted) setState(() => _history = history);
    } on Object {
      // Search history is optional; an unavailable secure store must not
      // prevent the search page from opening.
    }
  }

  var _lastObservedQuery = '';

  void _onQueryControllerChanged() => _handleQueryChanged(_query.text);

  void _onQueryChanged(String value) => _handleQueryChanged(value);

  void _handleQueryChanged(String value) {
    if (_lastObservedQuery == value) return;
    _lastObservedQuery = value;
    _debounce?.cancel();
    _cancelSearch();
    final term = value.trim();
    setState(() => _batches = null);
    if (term.isEmpty) {
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 350), _search);
  }

  Future<void> _search({
    bool recordHistory = false,
    bool retryFailed = false,
  }) async {
    final term = _query.text.trim();
    if (term.isEmpty) return;
    _debounce?.cancel();
    _cancelSearch();
    final searchAbort = Completer<void>();
    _searchAbort = searchAbort;
    final available = _availableServers;
    final searchAll = _allServersScope && available.length > 1;
    final batches = <Server, List<MediaItem>?>{
      if (retryFailed)
        ...?_batches
      else
        for (final server in searchAll ? available : [widget.server])
          server: null,
    };
    setState(() {
      if (!retryFailed) _batches = null;
    });
    if (recordHistory && widget.searchHistoryEnabled) {
      unawaited(_recordHistory(term));
    }
    final targets = batches.keys
        .where((server) => batches[server] == null)
        .toList();
    await Future.wait(
      targets.map((server) async {
        try {
          batches[server] = await _repository.search(
            server,
            term,
            includeItemTypes: _includeItemTypes,
            abortTrigger: searchAbort.future,
          );
        } on Object {
          batches[server] = null;
        }
      }),
    );
    if (!mounted || _searchAbort != searchAbort) return;
    setState(() {
      _searchAbort = null;
      _batches = batches;
    });
  }

  Future<void> _recordHistory(String term) async {
    try {
      final history = await _historyStore.add(widget.server.id, term);
      if (mounted && _query.text.trim() == term) {
        setState(() => _history = history);
      }
    } on Object {
      // Search remains available when local history storage is unavailable.
    }
  }

  Widget? _failureNotice(BuildContext context) {
    final failed = _batches?.entries.where((batch) => batch.value == null);
    if (failed == null || failed.isEmpty) return null;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(
        children: [
          Expanded(
            child: Text(
              context.l10n.format('搜索失败：{servers}', {
                'servers': failed
                    .map((batch) => batch.key.displayName)
                    .join('、'),
              }),
            ),
          ),
          CoveButton(
            onPressed: _searchAbort == null
                ? () => _search(retryFailed: true)
                : null,
            child: Text(
              context.l10n.text(_searchAbort == null ? '重试' : '正在搜索'),
            ),
          ),
        ],
      ),
    );
  }

  void _cancelSearch() {
    final searchAbort = _searchAbort;
    if (searchAbort != null && !searchAbort.isCompleted) searchAbort.complete();
    _searchAbort = null;
  }

  String get _includeItemTypes => switch (_type) {
    _SearchType.all =>
      'Movie,Series,Episode,Video,MusicVideo,Audio,BoxSet,Playlist,MusicAlbum',
    _SearchType.movies => 'Movie',
    _SearchType.series => 'Series',
    _SearchType.episodes => 'Episode',
    _SearchType.videoAudio => 'Video,MusicVideo,Audio',
    _SearchType.collections => 'BoxSet,Playlist,MusicAlbum',
  };

  void _selectType(_SearchType type) {
    if (_type == type) return;
    setState(() => _type = type);
    _search();
  }

  void _setAllServersScope(bool value) {
    if (_allServersScope == value) return;
    setState(() => _allServersScope = value);
    _search();
  }

  void _useHistory(String term) {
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
        .toList();
  }

  Future<void> _clearHistory() async {
    try {
      await _historyStore.clear(widget.server.id);
      if (mounted) setState(() => _history = const []);
    } on Object {
      // Keep the current in-memory history when secure storage is unavailable.
    }
  }

  @override
  Widget build(BuildContext context) {
    final hasQuery = _query.text.trim().isNotEmpty;
    final suggestions = _suggestions;
    if (CoveDesignSystemScope.of(context) == CoveInterfaceStyle.cupertino) {
      return _buildCupertino(context, hasQuery);
    }
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 12, 8),
          child: CoveSearchField(
            controller: _query,
            focusNode: _focusNode,
            autofocus: widget.autofocus,
            hintText: context.l10n.text('搜索电影、剧集或单集'),
            onChanged: _onQueryChanged,
            onSubmitted: (_) => _search(recordHistory: true),
            onCancel: widget.onCancel,
            showCancel: widget.onCancel != null,
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 12, 8),
          child: Row(
            children: [
              Expanded(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: CoveSegmentedControl<_SearchType>(
                    value: switch (_type) {
                      _SearchType.movies => _SearchType.movies,
                      _SearchType.series => _SearchType.series,
                      _ => _SearchType.all,
                    },
                    items: [
                      CoveSegmentedItem(
                        value: _SearchType.all,
                        label: context.l10n.text('全部'),
                      ),
                      CoveSegmentedItem(
                        value: _SearchType.movies,
                        label: context.l10n.text('电影'),
                      ),
                      CoveSegmentedItem(
                        value: _SearchType.series,
                        label: context.l10n.text('剧集'),
                      ),
                    ],
                    onChanged: _selectType,
                  ),
                ),
              ),
              if (_availableServers.length > 1) ...[
                const SizedBox(width: 8),
                CoveSegmentedControl<bool>(
                  key: ValueKey(
                    _allServersScope
                        ? 'desktop-search-scope-all'
                        : 'desktop-search-scope-current',
                  ),
                  value: _allServersScope,
                  items: [
                    CoveSegmentedItem(
                      value: false,
                      label: context.l10n.text('当前服务器'),
                    ),
                    CoveSegmentedItem(
                      value: true,
                      label: context.l10n.format('全部服务器 ({count})', {
                        'count': '${_availableServers.length}',
                      }),
                    ),
                  ],
                  onChanged: _setAllServersScope,
                ),
              ],
              const SizedBox(width: 8),
              PopupMenuButton<_SearchType>(
                tooltip: context.l10n.text('更多筛选'),
                icon: Icon(
                  Icons.filter_list_rounded,
                  color: switch (_type) {
                    _SearchType.episodes ||
                    _SearchType.videoAudio ||
                    _SearchType.collections => Theme.of(
                      context,
                    ).colorScheme.primary,
                    _ => null,
                  },
                ),
                onSelected: _selectType,
                itemBuilder: (context) => [
                  PopupMenuItem(
                    value: _SearchType.episodes,
                    child: Text(context.l10n.text('单集')),
                  ),
                  PopupMenuItem(
                    value: _SearchType.videoAudio,
                    child: Text(context.l10n.text('视频与音频')),
                  ),
                  PopupMenuItem(
                    value: _SearchType.collections,
                    child: Text(context.l10n.text('合集与音乐')),
                  ),
                ],
              ),
            ],
          ),
        ),
        if (suggestions.isNotEmpty)
          SearchSuggestions(suggestions: suggestions, onSelected: _useHistory),
        ?_failureNotice(context),
        Expanded(
          child: _batches == null
              ? hasQuery
                    ? MediaContentState(
                        icon: Icons.search,
                        message: context.l10n.text('正在搜索'),
                        loading: true,
                      )
                    : _SearchPrompt(
                        history: widget.searchHistoryEnabled
                            ? _history
                            : const [],
                        onUseHistory: _useHistory,
                        onClearHistory: _clearHistory,
                      )
              : Builder(
                  builder: (context) {
                    final results = _results;
                    if (results.isEmpty) {
                      if (_batches!.containsValue(null)) {
                        return const SizedBox.shrink();
                      }
                      return MediaContentState(
                        icon: Icons.search_off_outlined,
                        message: context.l10n.text('没有匹配结果'),
                      );
                    }
                    return LayoutBuilder(
                      builder: (context, constraints) {
                        final layout = AppDisplayLayoutScope.of(context);
                        final useList = constraints.maxWidth < 600;
                        if (useList) {
                          return ListView.separated(
                            padding: EdgeInsets.fromLTRB(
                              20,
                              8,
                              20,
                              32 +
                                  CoveFloatingNavigationInsets.bottomOf(
                                    context,
                                  ),
                            ),
                            itemCount: results.length,
                            separatorBuilder: (_, _) =>
                                const SizedBox(height: 8),
                            itemBuilder: (context, index) {
                              final entry = results[index];
                              return MediaListTile(
                                server: entry.server,
                                item: entry.item,
                                showProgress: entry.item.hasResume,
                                showTechnicalTags:
                                    AppDisplayLayoutScope.showSearchTechnicalTagsOf(
                                      context,
                                    ),
                                onTap: () => Navigator.of(context).pushNamed(
                                  AppRoutes.detail,
                                  arguments: ServerMediaItemArguments(
                                    server: entry.server,
                                    item: entry.item,
                                  ),
                                ),
                              );
                            },
                          );
                        }
                        final columns = layout.gridColumnsFor(
                          constraints.maxWidth,
                        );
                        final itemWidth =
                            (constraints.maxWidth -
                                (columns - 1) * layout.gridCrossAxisSpacing) /
                            columns;
                        return GridView.builder(
                          padding: EdgeInsets.fromLTRB(
                            20,
                            16,
                            20,
                            32 + CoveFloatingNavigationInsets.bottomOf(context),
                          ),
                          itemCount: results.length,
                          gridDelegate:
                              SliverGridDelegateWithFixedCrossAxisCount(
                                crossAxisCount: columns,
                                mainAxisSpacing: layout.gridMainAxisSpacing,
                                crossAxisSpacing: layout.gridCrossAxisSpacing,
                                childAspectRatio:
                                    mediaPosterCardAspectRatioForWidth(
                                      context,
                                      itemWidth,
                                    ),
                              ),
                          itemBuilder: (context, index) {
                            final entry = results[index];
                            return MediaPosterCard(
                              server: entry.server,
                              item: entry.item,
                              showProgress: entry.item.hasResume,
                              showTechnicalTags:
                                  AppDisplayLayoutScope.showSearchTechnicalTagsOf(
                                    context,
                                  ),
                              onTap: () => Navigator.of(context).pushNamed(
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
                    );
                  },
                ),
        ),
      ],
    );
  }

  Widget _buildCupertino(BuildContext context, bool hasQuery) {
    final extraTypeLabel = switch (_type) {
      _SearchType.episodes => '单集',
      _SearchType.videoAudio => '视频与音频',
      _SearchType.collections => '合集与音乐',
      _ => null,
    };
    return CoveCupertinoSearchFrame(
      title: '搜索',
      controller: _query,
      placeholder: '搜索此媒体库',
      autofocus: widget.autofocus,
      focusNode: _focusNode,
      onChanged: _onQueryChanged,
      onSubmitted: (_) {
        _debounce?.cancel();
        _search(recordHistory: true);
      },
      leading: widget.onCancel == null
          ? null
          : CoveCupertinoGlassIconButton(
              icon: cupertino.CupertinoIcons.back,
              label: context.l10n.text('返回'),
              onPressed: widget.onCancel,
            ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          CoveCupertinoSearchTypeSelector<_SearchType>(
            value: _type,
            options: {
              _SearchType.all: context.l10n.text('全部'),
              _SearchType.movies: context.l10n.text('电影'),
              _SearchType.series: context.l10n.text('剧集'),
            },
            moreLabel: extraTypeLabel,
            onMore: _showCupertinoFilter,
            onChanged: _selectType,
          ),
          CoveCupertinoSearchSuggestions(
            suggestions: _suggestions,
            onSelected: _useHistory,
          ),
          ?_failureNotice(context),
          Expanded(child: _cupertinoResults(context, hasQuery)),
        ],
      ),
    );
  }

  Future<void> _showCupertinoFilter() async {
    final type = await showCoveCupertinoPicker<_SearchType>(
      context,
      title: '内容类型',
      options: {
        _SearchType.all: context.l10n.text('全部'),
        _SearchType.movies: context.l10n.text('电影'),
        _SearchType.series: context.l10n.text('剧集'),
        _SearchType.episodes: context.l10n.text('单集'),
        _SearchType.videoAudio: context.l10n.text('视频与音频'),
        _SearchType.collections: context.l10n.text('合集与音乐'),
      },
      selected: _type,
    );
    if (type != null && mounted) _selectType(type);
  }

  Widget _cupertinoResults(BuildContext context, bool hasQuery) {
    if (_batches == null) {
      if (hasQuery) return _cupertinoLoading();
      final history = widget.searchHistoryEnabled ? _history : const <String>[];
      if (history.isEmpty) {
        return const CoveCupertinoSearchEmptyState(message: '输入关键词开始搜索');
      }
      return CoveCupertinoSearchHistoryList(
        history: history,
        onSelected: _useHistory,
        onClear: _clearHistory,
      );
    }
    final entries = _results;
    if (entries.isEmpty) {
      if (_batches!.containsValue(null)) return const SizedBox.shrink();
      return const CoveCupertinoStatus(message: '没有匹配结果');
    }
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(
        CoveCupertinoTokens.compactPageInset,
        4,
        CoveCupertinoTokens.compactPageInset,
        16,
      ),
      physics: const cupertino.BouncingScrollPhysics(),
      itemCount: entries.length + 1,
      separatorBuilder: (context, index) => index == 0
          ? const SizedBox.shrink()
          : Container(
              height: .5,
              color: cupertino.CupertinoColors.separator.resolveFrom(context),
            ),
      itemBuilder: (context, index) {
        if (index == 0) {
          return CoveCupertinoSearchSectionHeader(
            leading: CoveCupertinoServerIcon(server: widget.server, size: 24),
            title: _allServersScope
                ? context.l10n.text('全部服务器')
                : widget.server.displayName,
            count: entries.length,
          );
        }
        final entry = entries[index - 1];
        return CoveCupertinoSearchMediaRow(
          image: CoveCupertinoMediaImage(
            server: entry.server,
            item: entry.item,
            landscape: true,
            borderRadius: BorderRadius.circular(
              CoveCupertinoTokens.thumbnailRadius,
            ),
          ),
          title: entry.item.title,
          metadata: CoveCupertinoSearchMediaCard.metadataOf(
            entry.item,
            showTechnicalTags: AppDisplayLayoutScope.showSearchTechnicalTagsOf(
              context,
            ),
          ),
          rating: entry.item.rating,
          progress: CoveCupertinoSearchMediaCard.progressOf(entry.item),
          onTap: () => Navigator.of(context).pushNamed(
            AppRoutes.detail,
            arguments: ServerMediaItemArguments(
              server: entry.server,
              item: entry.item,
            ),
          ),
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
        title: '正在搜索',
        subtitle: '',
        loading: true,
      ),
    ],
  );
}

enum _SearchType { all, movies, series, episodes, videoAudio, collections }

class SearchSuggestions extends StatelessWidget {
  const SearchSuggestions({
    super.key,
    required this.suggestions,
    required this.onSelected,
  });

  final List<String> suggestions;
  final ValueChanged<String> onSelected;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          context.l10n.text('搜索建议'),
          style: Theme.of(context).textTheme.labelLarge,
        ),
        const SizedBox(height: 4),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final term in suggestions)
              CoveActionChip(
                icon: const Icon(Icons.history, size: 18),
                label: term,
                onPressed: () => onSelected(term),
              ),
          ],
        ),
      ],
    ),
  );
}

class _SearchPrompt extends StatelessWidget {
  const _SearchPrompt({
    required this.history,
    required this.onUseHistory,
    required this.onClearHistory,
  });

  final List<String> history;
  final ValueChanged<String> onUseHistory;
  final VoidCallback onClearHistory;

  @override
  Widget build(BuildContext context) {
    if (history.isEmpty) {
      return const SizedBox.shrink();
    }
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                context.l10n.text('搜索历史'),
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            CoveIconButton(
              onPressed: onClearHistory,
              icon: const Icon(Icons.delete_outline),
              tooltip: context.l10n.text('清除搜索历史'),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final term in history)
              CoveActionChip(
                icon: const Icon(Icons.history, size: 18),
                label: term,
                onPressed: () => onUseHistory(term),
              ),
          ],
        ),
      ],
    );
  }
}
