part of 'server_home_page.dart';

class FavoritesPage extends StatefulWidget {
  const FavoritesPage({super.key, required this.server});
  final Server server;
  @override
  State<FavoritesPage> createState() => _FavoritesPageState();
}

class _FavoritesPageState extends State<FavoritesPage> {
  final _repository = MediaServerRepository();
  late Future<List<MediaItem>> _items;
  var _type = _FavoritesType.all;
  var _sort = _FavoritesSort.name;
  var _layout = _FavoritesLayout.grid;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  @override
  void dispose() {
    _repository.dispose();
    super.dispose();
  }

  String get _includeItemTypes => switch (_type) {
    _FavoritesType.all => 'Movie,Series',
    _FavoritesType.movies => 'Movie',
    _FavoritesType.series => 'Series',
  };

  String get _sortBy => switch (_sort) {
    _FavoritesSort.name => 'SortName',
    _FavoritesSort.added => 'DateCreated',
  };

  bool get _descending => _sort == _FavoritesSort.added;

  void _reload() {
    _items = _repository.favorites(
      widget.server,
      includeItemTypes: _includeItemTypes,
      sortBy: _sortBy,
      descending: _descending,
    );
  }

  void _selectType(_FavoritesType type) {
    if (_type == type) return;
    setState(() {
      _type = type;
      _reload();
    });
  }

  void _selectSort(_FavoritesSort sort) {
    if (_sort == sort) return;
    setState(() {
      _sort = sort;
      _reload();
    });
  }

  void _open(MediaItem item) {
    Navigator.of(context).pushNamed(
      AppRoutes.detail,
      arguments: ServerMediaItemArguments(server: widget.server, item: item),
    );
  }

  Future<void> _removeFavorite(MediaItem item) async {
    try {
      await _repository.setFavorite(widget.server, item.id, false);
      if (!mounted) return;
      setState(_reload);
      showCoveFeedback(context, context.l10n.text('已取消收藏'));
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
          CoveWindowsMenuItem(
            label: context.l10n.text('查看详情'),
            icon: Icons.info_outline_rounded,
            onPressed: () => _open(item),
          ),
          CoveWindowsMenuItem(
            label: context.l10n.text('取消收藏'),
            icon: Icons.favorite_border_rounded,
            onPressed: () => unawaited(_removeFavorite(item)),
          ),
        ],
        child: child,
      );

  @override
  Widget build(BuildContext context) {
    final fluentWindows = isWindowsDesktop;
    final horizontalPadding =
        fluentWindows && MediaQuery.widthOf(context) >= 1100
        ? CoveWindowsFluentTokens.pageGutter
        : 20.0;
    final content = FutureBuilder<List<MediaItem>>(
      future: _items,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return MediaContentState(
            icon: Icons.favorite_border,
            message: context.l10n.text('正在加载收藏'),
            loading: true,
          );
        }
        if (snapshot.hasError) {
          return MediaContentState(
            icon: Icons.cloud_off_outlined,
            message: context.l10n.text('无法加载收藏'),
            onRetry: () => setState(_reload),
          );
        }
        final items = snapshot.data!;
        final layout = AppDisplayLayoutScope.of(context);
        return Column(
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(
                horizontalPadding,
                fluentWindows ? 4 : 12,
                horizontalPadding,
                4,
              ),
              child: Row(
                children: [
                  Expanded(
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: CoveSegmentedControl<_FavoritesType>(
                        value: _type,
                        items: [
                          CoveSegmentedItem(
                            value: _FavoritesType.all,
                            label: context.l10n.text('全部'),
                          ),
                          CoveSegmentedItem(
                            value: _FavoritesType.movies,
                            label: context.l10n.text('电影'),
                          ),
                          CoveSegmentedItem(
                            value: _FavoritesType.series,
                            label: context.l10n.text('剧集'),
                          ),
                        ],
                        onChanged: _selectType,
                      ),
                    ),
                  ),
                  if (fluentWindows) ...[
                    const SizedBox(width: 12),
                    Text(
                      '${context.l10n.text('排序')}：${_favoritesSortLabel(context, _sort)}',
                      style: fluent.FluentTheme.of(context).typography.caption,
                    ),
                    const SizedBox(width: 4),
                  ],
                  if (CoveDesignSystemScope.of(context) !=
                      CoveInterfaceStyle.material3)
                    CoveMenuButton(
                      actions: [
                        for (final sort in _FavoritesSort.values)
                          CoveMenuAction(
                            label: _favoritesSortLabel(context, sort),
                            selected: _sort == sort,
                            onPressed: () => _selectSort(sort),
                          ),
                      ],
                      builder: (context, onPressed, isOpen) => CoveIconButton(
                        onPressed: onPressed,
                        icon: const Icon(Icons.sort_rounded),
                        tooltip: context.l10n.text('排序'),
                      ),
                    )
                  else
                    CoveMenuButton(
                      minimumWidth: 176,
                      actions: [
                        for (final sort in _FavoritesSort.values)
                          CoveMenuAction(
                            label: _favoritesSortLabel(context, sort),
                            selected: _sort == sort,
                            onPressed: () => _selectSort(sort),
                          ),
                      ],
                      builder: (context, onPressed, isOpen) => CoveIconButton(
                        onPressed: () => onPressed(),
                        icon: const Icon(Icons.sort_rounded),
                        tooltip: context.l10n.text('排序'),
                      ),
                    ),
                  CoveIconButton(
                    onPressed: () => setState(() {
                      _layout = _layout == _FavoritesLayout.grid
                          ? _FavoritesLayout.list
                          : _FavoritesLayout.grid;
                    }),
                    icon: Icon(
                      _layout == _FavoritesLayout.grid
                          ? Icons.view_list_rounded
                          : Icons.grid_view_rounded,
                    ),
                    tooltip: context.l10n.text(
                      _layout == _FavoritesLayout.grid ? '切换为列表' : '切换为网格',
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: items.isEmpty
                  ? MediaContentState(
                      icon: Icons.favorite_border,
                      message: context.l10n.text(
                        _type == _FavoritesType.all ? '还没有收藏内容' : '当前筛选没有收藏内容',
                      ),
                    )
                  : LayoutBuilder(
                      builder: (context, constraints) =>
                          _layout == _FavoritesLayout.grid
                          ? GridView.builder(
                              padding: EdgeInsets.fromLTRB(
                                horizontalPadding,
                                12,
                                horizontalPadding,
                                24 +
                                    CoveFloatingNavigationInsets.bottomOf(
                                      context,
                                    ),
                              ),
                              itemCount: items.length,
                              gridDelegate: (() {
                                final columns = layout.gridColumnsFor(
                                  constraints.maxWidth,
                                );
                                final itemWidth =
                                    (constraints.maxWidth -
                                        (columns - 1) *
                                            layout.gridCrossAxisSpacing) /
                                    columns;
                                return SliverGridDelegateWithFixedCrossAxisCount(
                                  crossAxisCount: columns,
                                  mainAxisSpacing: layout.gridMainAxisSpacing,
                                  crossAxisSpacing: layout.gridCrossAxisSpacing,
                                  childAspectRatio:
                                      mediaPosterCardAspectRatioForWidth(
                                        context,
                                        itemWidth,
                                      ),
                                );
                              })(),
                              itemBuilder: (context, index) => _withContextMenu(
                                items[index],
                                MediaPosterCard(
                                  server: widget.server,
                                  item: items[index],
                                  showProgress: items[index].hasResume,
                                  showFocus:
                                      isWindowsDesktop ||
                                      DeviceLayout.isTv(context),
                                  onTap: () => _open(items[index]),
                                ),
                              ),
                            )
                          : ListView.separated(
                              padding: EdgeInsets.fromLTRB(
                                horizontalPadding,
                                12,
                                horizontalPadding,
                                24 +
                                    CoveFloatingNavigationInsets.bottomOf(
                                      context,
                                    ),
                              ),
                              itemCount: items.length,
                              separatorBuilder: (_, _) =>
                                  const SizedBox(height: 8),
                              itemBuilder: (context, index) => _withContextMenu(
                                items[index],
                                MediaListTile(
                                  server: widget.server,
                                  item: items[index],
                                  showProgress: items[index].hasResume,
                                  onTap: () => _open(items[index]),
                                ),
                              ),
                            ),
                    ),
            ),
          ],
        );
      },
    );
    if (fluentWindows) {
      final brightness = Theme.of(context).brightness;
      return ColoredBox(
        color: CoveWindowsFluentTokens.pageBackground(brightness),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              maxWidth: CoveWindowsFluentTokens.pageMaxWidth,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: EdgeInsets.fromLTRB(
                    horizontalPadding,
                    14,
                    horizontalPadding,
                    8,
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          context.l10n.text('收藏'),
                          style: fluent.FluentTheme.of(context)
                              .typography
                              .titleLarge,
                        ),
                      ),
                      CoveIconButton(
                        onPressed: () => setState(_reload),
                        icon: const Icon(Icons.refresh_rounded, size: 18),
                        tooltip: context.l10n.text('刷新收藏'),
                      ),
                    ],
                  ),
                ),
                Expanded(child: content),
              ],
            ),
          ),
        ),
      );
    }
    return content;
  }
}

enum _FavoritesType { all, movies, series }

enum _FavoritesSort { name, added }

enum _FavoritesLayout { grid, list }

String _favoritesSortLabel(BuildContext context, _FavoritesSort sort) =>
    context.l10n.text(switch (sort) {
      _FavoritesSort.name => '名称',
      _FavoritesSort.added => '最近添加',
    });
