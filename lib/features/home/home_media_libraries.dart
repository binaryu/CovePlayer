part of 'home_page.dart';

class _MediaLibraries extends StatefulWidget {
  const _MediaLibraries({
    required this.session,
    required this.preferences,
    required this.localMediaRevision,
    required this.onOpen,
    required this.onAdd,
    required this.onBatchImport,
    required this.onReauthenticate,
    required this.onRoutes,
    required this.onIcon,
    required this.onNote,
    required this.onFolder,
    required this.onPrivate,
    required this.onPassword,
    required this.onEdit,
    required this.onDelete,
    required this.onLocalMedia,
    required this.onRemoteMedia,
  });

  final SessionController session;
  final AppPreferences preferences;
  final int localMediaRevision;
  final Future<void> Function(Server) onOpen;
  final Future<void> Function() onAdd;
  final Future<void> Function() onBatchImport;
  final Future<void> Function(Server) onReauthenticate;
  final Future<void> Function(Server) onRoutes;
  final Future<void> Function(Server) onIcon;
  final Future<void> Function(Server) onNote;
  final Future<void> Function(Server) onFolder;
  final Future<void> Function(Server, bool) onPrivate;
  final Future<void> Function(Server) onPassword;
  final Future<void> Function(Server) onEdit;
  final Future<void> Function(Server) onDelete;
  final Future<void> Function() onLocalMedia;
  final Future<void> Function() onRemoteMedia;

  @override
  State<_MediaLibraries> createState() => _MediaLibrariesState();
}

class _MediaLibrariesState extends State<_MediaLibraries> {
  var _query = '';
  var _isSearching = false;
  late final TextEditingController _searchController;
  late final FocusNode _searchFocusNode;
  late final ScrollController _scrollController;
  final LocalMediaStateStore _localMediaStateStore = LocalMediaStateStore();
  final RemoteMediaConnectionStore _remoteMediaConnectionStore =
      RemoteMediaConnectionStore();
  final Map<String, GlobalKey<_ResourceServerCardState>> _summaryCardKeys = {};
  String? _localMediaRoot;
  List<RemoteMediaConnection> _remoteMediaConnections = const [];
  String? _selectedServerFolder;

  @override
  void initState() {
    super.initState();
    _searchController = TextEditingController();
    _searchFocusNode = FocusNode();
    _scrollController = ScrollController();
    unawaited(_loadLocalMediaRoot());
    unawaited(_loadRemoteMediaConnections());
  }

  @override
  void didUpdateWidget(covariant _MediaLibraries oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.localMediaRevision != widget.localMediaRevision) {
      unawaited(_loadLocalMediaRoot());
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    _searchFocusNode.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _openSearch() {
    setState(() {
      _isSearching = true;
      _searchController.text = _query;
      _searchController.selection = TextSelection.collapsed(
        offset: _searchController.text.length,
      );
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _searchFocusNode.requestFocus();
    });
  }

  void _closeSearch() {
    _searchFocusNode.unfocus();
    setState(() {
      _isSearching = false;
      _query = '';
      _searchController.clear();
    });
  }

  void _updateSearch(String value) {
    final query = value.trim();
    if (_query == query) return;
    setState(() => _query = query);
  }

  Future<void> _loadLocalMediaRoot() async {
    final root = await _localMediaStateStore.readLastRoot();
    if (mounted) setState(() => _localMediaRoot = root);
  }

  Future<void> _openLocalMedia() async {
    await widget.onLocalMedia();
    await _loadLocalMediaRoot();
  }

  Future<void> _removeLocalMedia() async {
    if (_localMediaRoot == null) return;
    final confirmed = await showCoveConfirmationDialog(
      context,
      title: context.l10n.text('移除本地文件夹'),
      message: context.l10n.text('只会从 CovePlayer 中移除这个入口，不会删除设备中的文件。'),
      confirmLabel: context.l10n.text('移除'),
      icon: Icons.folder_off_outlined,
    );
    if (!confirmed || !mounted) return;
    await _localMediaStateStore.clearLastRoot();
    if (!mounted) return;
    setState(() => _localMediaRoot = null);
    showCoveFeedback(
      context,
      context.l10n.text('已移除本地文件夹'),
      severity: CoveFeedbackSeverity.success,
    );
  }

  Future<void> _loadRemoteMediaConnections() async {
    final connections = await _remoteMediaConnectionStore.read();
    if (mounted) setState(() => _remoteMediaConnections = connections);
  }

  Future<void> _openRemoteMedia() async {
    await widget.onRemoteMedia();
    await _loadRemoteMediaConnections();
  }

  Future<void> _refreshServerSummaries() async {
    final cards = _summaryCardKeys.values
        .map((key) => key.currentState)
        .whereType<_ResourceServerCardState>();
    await Future.wait([for (final card in cards) card.refreshSummary()]);
  }

  Future<void> _reorderServer(String sourceId, String targetId) async {
    if (sourceId == targetId) return;
    await widget.session.reorderServers(sourceId: sourceId, targetId: targetId);
    if (mounted &&
        widget.preferences.serverListSort != ServerListSort.defaultOrder) {
      await widget.preferences.setServerListSort(ServerListSort.defaultOrder);
    }
  }

  Widget _platformLibraryHeader(
    BuildContext context,
    AppPreferences preferences,
  ) => SliverToBoxAdapter(
    child: Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 12, 8),
      child: Row(
        children: [
          Expanded(
            child: Text(
              context.l10n.text('媒体库'),
              style: Theme.of(context).textTheme.headlineSmall,
            ),
          ),
          if (!isWindowsDesktop)
            CoveIconButton(
              onPressed: () =>
                  Navigator.of(context).pushNamed(AppRoutes.downloads),
              icon: const Icon(Icons.download_rounded),
              tooltip: context.l10n.text('离线下载'),
            ),
          _LibraryOptionsButton(
            preferences: preferences,
            onAction: _applyLibraryMenuAction,
            onShowOptions: _showLibraryOptions,
          ),
        ],
      ),
    ),
  );

  Widget _platformSearchHeader(BuildContext context) => SliverToBoxAdapter(
    child: Padding(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
      child: Row(
        children: [
          CoveIconButton(
            onPressed: _closeSearch,
            icon: const Icon(Icons.arrow_back_rounded),
            tooltip: context.l10n.text('返回'),
          ),
          Expanded(
            child: CoveTextField(
              controller: _searchController,
              focusNode: _searchFocusNode,
              autofocus: false,
              onChanged: _updateSearch,
              placeholder: context.l10n.text('搜索媒体服务器'),
            ),
          ),
          if (_query.isNotEmpty)
            CoveIconButton(
              onPressed: () {
                _searchController.clear();
                _updateSearch('');
              },
              icon: const Icon(Icons.clear_rounded),
              tooltip: context.l10n.text('清除'),
            ),
        ],
      ),
    ),
  );

  Future<void> _showLibraryOptions() => showCoveAdaptiveSheet<void>(
    context,
    barrierLabel: context.l10n.text('关闭更多选项'),
    builder: (context) => _LibraryOptionsSheet(
      preferences: widget.preferences,
      onAction: _applyLibraryMenuAction,
    ),
    snapBuilder: (context, controller) => _LibraryOptionsSheet(
      preferences: widget.preferences,
      onAction: _applyLibraryMenuAction,
      scrollController: controller,
    ),
  );

  Future<void> _applyLibraryMenuAction(_LibraryMenuAction action) async {
    if (!mounted) return;
    switch (action) {
      case _LibraryMenuAction.search:
        _openSearch();
      case _LibraryMenuAction.sortDefault:
        await widget.preferences.setServerListSort(ServerListSort.defaultOrder);
      case _LibraryMenuAction.sortLastOpened:
        await widget.preferences.setServerListSort(ServerListSort.lastOpened);
      case _LibraryMenuAction.grid:
        await widget.preferences.setServerListLayout(ServerListLayout.grid);
      case _LibraryMenuAction.list:
        await widget.preferences.setServerListLayout(ServerListLayout.list);
      case _LibraryMenuAction.showUserName:
        await widget.preferences.setShowServerUserNames(
          !widget.preferences.showServerUserNames,
        );
      case _LibraryMenuAction.showLastOpened:
        await widget.preferences.setShowServerLastOpened(
          !widget.preferences.showServerLastOpened,
        );
      case _LibraryMenuAction.showPrivate:
        await widget.preferences.setShowPrivateServers(
          !widget.preferences.showPrivateServers,
        );
      case _LibraryMenuAction.showStatistics:
        await widget.preferences.setShowServerStatistics(
          !widget.preferences.showServerStatistics,
        );
      case _LibraryMenuAction.batchImport:
        widget.onBatchImport();
    }
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: Listenable.merge([widget.session, widget.preferences]),
    builder: (context, _) {
      final session = widget.session;
      final preferences = widget.preferences;
      final folderNames = preferences.serverFolderNames;
      final selectedFolder = folderNames.contains(_selectedServerFolder)
          ? _selectedServerFolder
          : null;
      if (session.isLoading) {
        return MediaContentState(
          icon: Icons.dns_outlined,
          message: context.l10n.text('正在加载媒体源'),
          loading: true,
        );
      }
      if (session.hasRestoreFailure && session.servers.isEmpty) {
        return SessionRestoreFailure(onRetry: session.restore);
      }
      final servers = session.servers
          .where(
            (server) => preferences.showPrivateServers || !server.isPrivate,
          )
          .where(
            (server) =>
                selectedFolder == null ||
                preferences.serverFolder(server.id) == selectedFolder,
          )
          .where((server) {
            final query = _query.toLowerCase();
            return query.isEmpty ||
                server.displayName.toLowerCase().contains(query) ||
                server.userName.toLowerCase().contains(query) ||
                server.hostName.toLowerCase().contains(query);
          })
          .toList(growable: false);
      final ordered = [...servers];
      if (preferences.serverListSort == ServerListSort.lastOpened) {
        ordered.sort((left, right) {
          final leftDate =
              left.lastOpenedAt ?? DateTime.fromMillisecondsSinceEpoch(0);
          final rightDate =
              right.lastOpenedAt ?? DateTime.fromMillisecondsSinceEpoch(0);
          return rightDate.compareTo(leftDate);
        });
      }
      final hasLocalMedia =
          !kIsWeb &&
          selectedFolder == null &&
          _localMediaRoot != null &&
          (_query.isEmpty ||
              context.l10n
                  .text('本地媒体')
                  .toLowerCase()
                  .contains(_query.toLowerCase()));
      final normalizedQuery = _query.toLowerCase();
      final hasRemoteMedia =
          selectedFolder == null &&
          _remoteMediaConnections.isNotEmpty &&
          (_query.isEmpty ||
              context.l10n
                  .text('远程媒体')
                  .toLowerCase()
                  .contains(normalizedQuery) ||
              _remoteMediaConnections.any(
                (connection) =>
                    connection.name.toLowerCase().contains(normalizedQuery) ||
                    connection.endpoint.toLowerCase().contains(normalizedQuery),
              ));
      final interfaceStyle = CoveDesignSystemScope.of(context);
      final usesPlatformHeader =
          interfaceStyle == CoveInterfaceStyle.fluent ||
          interfaceStyle == CoveInterfaceStyle.cupertino;
      final usesPlatformActionButton =
          interfaceStyle == CoveInterfaceStyle.fluent ||
          interfaceStyle == CoveInterfaceStyle.cupertino;
      final isEmpty =
          session.servers.isEmpty && !hasLocalMedia && !hasRemoteMedia;
      final sourceCount =
          ordered.length + (hasLocalMedia ? 1 : 0) + (hasRemoteMedia ? 1 : 0);

      Widget buildSourceCard(int index) {
        var leadingSourceCount = 0;
        if (hasLocalMedia && index == leadingSourceCount) {
          return _LocalMediaSourceCard(
            root: _localMediaRoot!,
            listLayout: preferences.serverListLayout == ServerListLayout.list,
            onTap: _openLocalMedia,
            onRemove: () => unawaited(_removeLocalMedia()),
          );
        }
        if (hasLocalMedia) leadingSourceCount++;
        if (hasRemoteMedia && index == leadingSourceCount) {
          return _RemoteMediaSourceCard(
            connections: _remoteMediaConnections,
            listLayout: preferences.serverListLayout == ServerListLayout.list,
            onTap: _openRemoteMedia,
          );
        }
        if (hasRemoteMedia) leadingSourceCount++;
        final server = ordered[index - leadingSourceCount];
        final cardKey = _summaryCardKeys.putIfAbsent(
          '${server.id}/${server.userId}',
          () => GlobalKey<_ResourceServerCardState>(),
        );
        final card = _ResourceServerCard(
          key: cardKey,
          server: server,
          listLayout: preferences.serverListLayout == ServerListLayout.list,
          showUserName: preferences.showServerUserNames,
          showLastOpened: preferences.showServerLastOpened,
          showStatistics: preferences.showServerStatistics,
          reachability: session.serverReachability(server),
          onTap: () => widget.onOpen(server),
          onAction: (action) => _serverAction(server, action),
        );
        return _ReorderableServerCard(
          key: ValueKey('server-reorder-${server.id}'),
          server: server,
          listLayout: preferences.serverListLayout == ServerListLayout.list,
          onReorder: _reorderServer,
          onShowMenu: (position) => cardKey.currentState?.showMenu(position),
          onDismissMenu: () => cardKey.currentState?.dismissMenu(),
          child: card,
        );
      }

      Widget buildSourceSliver() {
        if (preferences.serverListLayout == ServerListLayout.list) {
          return SliverList.builder(
            itemCount: sourceCount,
            itemBuilder: (context, index) => Padding(
              padding: EdgeInsets.only(
                bottom: index + 1 < sourceCount ? 12 : 0,
              ),
              child: buildSourceCard(index),
            ),
          );
        }
        final columnCount = DeviceLayout.serverGridColumns(context);
        final rowCount = (sourceCount + columnCount - 1) ~/ columnCount;

        double sourceCardExtent(int index) {
          var leadingSourceCount = 0;
          if (hasLocalMedia && index == leadingSourceCount) {
            return _localMediaCardExtent(
              context,
              hasRootLabel: _localMediaRootLabel(_localMediaRoot!) != null,
            );
          }
          if (hasLocalMedia) leadingSourceCount++;
          if (hasRemoteMedia && index == leadingSourceCount) {
            return _remoteMediaCardExtent(context);
          }
          if (hasRemoteMedia) leadingSourceCount++;
          return _serverCardExtent(
            context,
            preferences,
            hasNote: ordered[index - leadingSourceCount].note.trim().isNotEmpty,
          );
        }

        double rowCardExtent(int rowIndex) {
          var extent = 0.0;
          final firstIndex = rowIndex * columnCount;
          for (var columnIndex = 0; columnIndex < columnCount; columnIndex++) {
            final index = firstIndex + columnIndex;
            if (index >= sourceCount) break;
            extent = math.max(extent, sourceCardExtent(index));
          }
          return extent;
        }

        return SliverList.builder(
          itemCount: rowCount,
          itemBuilder: (context, rowIndex) {
            final cardExtent = rowCardExtent(rowIndex);
            return Padding(
              padding: EdgeInsets.only(
                bottom: rowIndex + 1 < rowCount ? 12 : 0,
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (
                    var columnIndex = 0;
                    columnIndex < columnCount;
                    columnIndex++
                  ) ...[
                    if (columnIndex > 0) const SizedBox(width: 12),
                    Expanded(
                      child: SizedBox(
                        height: cardExtent,
                        child: switch (rowIndex * columnCount + columnIndex) {
                          final index when index < sourceCount =>
                            buildSourceCard(index),
                          _ => const SizedBox.shrink(),
                        },
                      ),
                    ),
                  ],
                ],
              ),
            );
          },
        );
      }

      return Stack(
        children: [
          if (isEmpty)
            isWindowsDesktop
                ? DesktopWelcomeView(
                    onAddServer: () => unawaited(widget.onAdd()),
                    onLocalMedia: () => unawaited(widget.onLocalMedia()),
                    onRemoteMedia: () => unawaited(widget.onRemoteMedia()),
                  )
                : _EmptyServers(onAdd: widget.onAdd)
          else
            RefreshIndicator.adaptive(
              onRefresh: _refreshServerSummaries,
              triggerMode: RefreshIndicatorTriggerMode.anywhere,
              child: CustomScrollView(
                controller: _scrollController,
                physics: const AlwaysScrollableScrollPhysics(),
                slivers: [
                  if (!_isSearching)
                    usesPlatformHeader
                        ? _platformLibraryHeader(context, preferences)
                        : SliverAppBar.medium(
                            title: Text(context.l10n.text('媒体库')),
                            actions: [
                              if (!isWindowsDesktop)
                                CoveIconButton(
                                  onPressed: () =>
                                      Navigator.of(context)
                                          .pushNamed(AppRoutes.downloads),
                                  icon: const Icon(Icons.download_rounded),
                                  tooltip: context.l10n.text('离线下载'),
                                ),
                              _LibraryOptionsButton(
                                preferences: preferences,
                                onAction: _applyLibraryMenuAction,
                                onShowOptions: _showLibraryOptions,
                              ),
                              const SizedBox(width: 8),
                            ],
                          ),
                  if (_isSearching)
                    usesPlatformHeader
                        ? _platformSearchHeader(context)
                        : SliverAppBar.medium(
                            leading: IconButton(
                              onPressed: _closeSearch,
                              icon: const Icon(Icons.arrow_back_rounded),
                              tooltip: 'Back',
                            ),
                            title: CoveSearchField(
                              controller: _searchController,
                              focusNode: _searchFocusNode,
                              autofocus: false,
                              onChanged: _updateSearch,
                              hintText: context.l10n.text('搜索媒体服务器'),
                            ),
                            actions: [
                              if (_query.isNotEmpty)
                                IconButton(
                                  onPressed: () {
                                    _searchController.clear();
                                    _updateSearch('');
                                  },
                                  icon: const Icon(Icons.clear_rounded),
                                  tooltip: 'Clear',
                                ),
                              const SizedBox(width: 8),
                            ],
                          ),
                  if (_query.isNotEmpty && !_isSearching)
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                        child: CoveActionChip(
                          icon: const Icon(Icons.search_rounded, size: 18),
                          label: _query,
                          onPressed: () => setState(() => _query = ''),
                        ),
                      ),
                    ),
                  if (folderNames.isNotEmpty)
                    SliverPersistentHeader(
                      pinned: true,
                      delegate: _ServerFolderBarDelegate(
                        folders: folderNames,
                        selectedFolder: selectedFolder,
                        onSelected: (folder) => setState(() {
                          _selectedServerFolder = folder;
                          _scrollController.animateTo(
                            0,
                            duration: const Duration(milliseconds: 180),
                            curve: Curves.easeOut,
                          );
                        }),
                      ),
                    ),
                  if (ordered.isEmpty && !hasLocalMedia && !hasRemoteMedia)
                    SliverFillRemaining(
                      hasScrollBody: false,
                      child: MediaContentState(
                        icon: Icons.search_off_outlined,
                        message: context.l10n.text('没有匹配的服务器'),
                      ),
                    )
                  else
                    SliverPadding(
                      padding: EdgeInsets.fromLTRB(
                        20,
                        4,
                        20,
                        96 + CoveFloatingNavigationInsets.bottomOf(context),
                      ),
                      sliver: buildSourceSliver(),
                    ),
                ],
              ),
            ),
          if (!isWindowsDesktop && !isEmpty)
            Positioned(
              right: 20,
              bottom: 24 + CoveFloatingNavigationInsets.bottomOf(context),
              child: usesPlatformActionButton
                  ? CoveButton(
                      tone: CoveButtonTone.filled,
                      onPressed: widget.onAdd,
                      icon: const Icon(Icons.add_rounded),
                      child: Text(context.l10n.text('添加媒体源')),
                    )
                  : FloatingActionButton(
                      onPressed: widget.onAdd,
                      tooltip: context.l10n.text('添加媒体源'),
                      child: const Icon(Icons.add_rounded),
                    ),
            ),
        ],
      );
    },
  );

  Future<void> _serverAction(Server server, _ServerMenuAction action) async {
    switch (action) {
      case _ServerMenuAction.reauthenticate:
        await widget.onReauthenticate(server);
      case _ServerMenuAction.routes:
        await widget.onRoutes(server);
      case _ServerMenuAction.icon:
        await widget.onIcon(server);
      case _ServerMenuAction.note:
        await widget.onNote(server);
      case _ServerMenuAction.folder:
        await widget.onFolder(server);
      case _ServerMenuAction.private:
        await widget.onPrivate(server, !server.isPrivate);
      case _ServerMenuAction.password:
        await widget.onPassword(server);
      case _ServerMenuAction.edit:
        await widget.onEdit(server);
      case _ServerMenuAction.delete:
        await widget.onDelete(server);
    }
  }
}

double _serverCardExtent(
  BuildContext context,
  AppPreferences preferences, {
  required bool hasNote,
}) {
  final textTheme = Theme.of(context).textTheme;
  final titleHeight = _singleLineHeight(context, textTheme.titleSmall);
  final usernameHeight = preferences.showServerUserNames
      ? 3 + _singleLineHeight(context, textTheme.bodySmall)
      : 0.0;
  final noteHeight = hasNote
      ? 3 + _singleLineHeight(context, textTheme.labelMedium)
      : 0.0;
  final statisticsHeight = preferences.showServerStatistics
      ? 6 + _singleLineHeight(context, textTheme.labelMedium)
      : 0.0;
  final footerHeight = 6 + _singleLineHeight(context, textTheme.labelMedium);
  final headingHeight = titleHeight + usernameHeight + noteHeight;
  return 32 +
      (headingHeight < 36 ? 36.0 : headingHeight) +
      statisticsHeight +
      footerHeight;
}

double _localMediaCardExtent(
  BuildContext context, {
  required bool hasRootLabel,
}) {
  final textTheme = Theme.of(context).textTheme;
  return 32 +
      48 +
      10 +
      _singleLineHeight(context, textTheme.titleMedium) +
      (hasRootLabel
          ? 3 + _singleLineHeight(context, textTheme.labelMedium)
          : 0);
}

double _remoteMediaCardExtent(BuildContext context) {
  final textTheme = Theme.of(context).textTheme;
  return 32 +
      48 +
      8 +
      _singleLineHeight(context, textTheme.titleMedium) +
      3 +
      _singleLineHeight(context, textTheme.labelMedium);
}

double _singleLineHeight(BuildContext context, TextStyle? style) {
  final painter = TextPainter(
    text: TextSpan(text: 'Ag', style: style),
    textDirection: Directionality.of(context),
    textScaler: MediaQuery.textScalerOf(context),
    maxLines: 1,
  )..layout();
  return painter.height;
}
