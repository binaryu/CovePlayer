part of 'local_media_page.dart';

extension _AndroidLocalBrowser on _LocalMediaPageState {
  Widget _buildAndroidBrowser(BuildContext context, MediaSource? source) {
    final l10n = context.l10n;
    final androidSource = source is AndroidDocumentTreeSource ? source : null;
    final selecting = _selection.isNotEmpty;
    final hasLocalBack = selecting || _searching || _parent != null;
    final cupertino =
        CoveDesignSystemScope.of(context) == CoveInterfaceStyle.cupertino;
    const scopes = [
      MediaBrowseScope.children,
      MediaBrowseScope.continueWatching,
      MediaBrowseScope.favorites,
      MediaBrowseScope.history,
    ];
    final title =
        _folderTitles[_parent] ??
        (_scope == MediaBrowseScope.children
            ? l10n.text('本地视频')
            : _scopeLabel(context, _scope));
    final showNavigation = source != null && !hasLocalBack;
    final showDock = showNavigation && cupertino;
    final destinations = [
      for (final scope in scopes)
        CoveNavigationDestination(
          label: scope == MediaBrowseScope.children
              ? l10n.text('浏览')
              : _scopeLabel(context, scope),
          icon: scope == MediaBrowseScope.children
              ? Icons.video_library_outlined
              : _scopeIcon(scope),
          selectedIcon: switch (scope) {
            MediaBrowseScope.children => Icons.video_library_rounded,
            MediaBrowseScope.continueWatching => Icons.play_circle_rounded,
            MediaBrowseScope.favorites => Icons.star_rounded,
            MediaBrowseScope.history => Icons.history_rounded,
          },
        ),
    ];
    final toolbarInk = cupertino
        ? CoveCupertinoColors.primaryText(context)
        : null;
    final actions = [
      if (_searching && !selecting && _query.isNotEmpty)
        CoveIconButton(
          tooltip: l10n.text('清除'),
          icon: Icon(
            Icons.clear,
            color: toolbarInk,
            semanticLabel: l10n.text('清除'),
          ),
          onPressed: () {
            _searchController.clear();
            _setQuery('');
          },
        ),
      if (!selecting && !_searching) ...[
        if (source != null && !showDock)
          CoveIconButton(
            tooltip: l10n.text('搜索本地媒体'),
            icon: Icon(
              Icons.search_rounded,
              color: toolbarInk,
              semanticLabel: l10n.text('搜索本地媒体'),
            ),
            onPressed: () => _setSearching(true),
          ),
        CoveIconButton(
          tooltip: l10n.text('本地播放列表'),
          icon: Icon(
            Icons.playlist_play_rounded,
            color: toolbarInk,
            semanticLabel: l10n.text('本地播放列表'),
          ),
          onPressed: _showPlaylists,
        ),
        _androidActions(androidSource, iconColor: toolbarInk),
      ],
    ];
    return PopScope<void>(
      canPop: !hasLocalBack,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && hasLocalBack) _goUpAndroid(androidSource);
      },
      child: CovePageScaffold(
        title: selecting
            ? l10n.format('已选择 {count} 项', {'count': _selection.length})
            : _searching
            ? l10n.text('搜索视频')
            : title,
        actions: [
          if (actions.isNotEmpty)
            Row(mainAxisSize: MainAxisSize.min, children: actions),
        ],
        body: Material(
          type: MaterialType.transparency,
          child: SafeArea(
            bottom: false,
            child: Stack(
              fit: StackFit.expand,
              children: [
                Column(
                  children: [
                    Expanded(
                      child: Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 1200),
                          child: source == null
                              ? _restoringRoot
                                    ? const Center(
                                        child: CircularProgressIndicator(),
                                      )
                                    : _buildAndroidStart(context)
                              : Column(
                                  children: [
                                    if (_searching && !selecting)
                                      Padding(
                                        padding: const EdgeInsets.fromLTRB(
                                          18,
                                          4,
                                          18,
                                          8,
                                        ),
                                        child: CoveSearchField(
                                          controller: _searchController,
                                          autofocus: true,
                                          hintText: l10n.text('搜索本地媒体'),
                                          onChanged: _setQuery,
                                        ),
                                      )
                                    else if (!hasLocalBack &&
                                        _scope == MediaBrowseScope.children)
                                      Align(
                                        alignment:
                                            AlignmentDirectional.centerStart,
                                        child: Padding(
                                          padding:
                                              const EdgeInsetsDirectional.fromSTEB(
                                                18,
                                                2,
                                                18,
                                                8,
                                              ),
                                          child: _viewMenu(androidSource),
                                        ),
                                      ),
                                    Expanded(child: _buildResults(source)),
                                  ],
                                ),
                        ),
                      ),
                    ),
                    if (selecting)
                      SafeArea(
                        top: false,
                        minimum: const EdgeInsets.fromLTRB(12, 8, 12, 8),
                        child: OverflowBar(
                          spacing: 8,
                          alignment: MainAxisAlignment.center,
                          children: [
                            CoveButton(
                              onPressed: _playSelection,
                              icon: const Icon(Icons.play_arrow_rounded),
                              child: Text(l10n.text('播放所选')),
                            ),
                            CoveButton(
                              tone: CoveButtonTone.outlined,
                              onPressed: _addSelectionToPlaylist,
                              icon: const Icon(Icons.playlist_add),
                              child: Text(l10n.text('添加到播放列表')),
                            ),
                          ],
                        ),
                      )
                    else if (showNavigation && !showDock)
                      CoveNavigationBar(
                        style: widget.preferences.bottomNavigationStyle,
                        destinations: destinations,
                        selectedIndex: scopes.indexOf(_scope),
                        onSelected: (i) => _setScope(scopes[i]),
                      ),
                  ],
                ),
                if (showDock)
                  AppleNavigationDock(
                    index: scopes.indexOf(_scope),
                    destinations: destinations,
                    collapsed: false,
                    hidden: false,
                    onExpand: () {},
                    onSearch: () => _setSearching(true),
                    onChanged: (i) => _setScope(scopes[i]),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _viewMenu(AndroidDocumentTreeSource? source) {
    final view = source?.mediaStoreView;
    return CoveMenuButton(
      builder: (context, open, _) => CoveActionChip(
        label: view == null
            ? context.l10n.text('授权文件夹')
            : _androidViewLabel(context, view),
        icon: const Icon(Icons.tune_rounded, size: 17),
        onPressed: open,
      ),
      actions: [
        for (final option in AndroidVideoView.values)
          CoveMenuAction(
            label: _androidViewLabel(context, option),
            selected: view == option,
            onPressed: () => _runAndroidAction(
              () => _setVideoIndex(view: option, requestAccess: view == null),
            ),
          ),
        CoveMenuAction(
          label: context.l10n.text('授权文件夹'),
          icon: Icons.folder_open_rounded,
          separatorBefore: true,
          selected: view == null,
          onPressed: () => _runAndroidAction(_pickRoot),
        ),
      ],
    );
  }

  Widget _buildAndroidGallery(MediaSource source) {
    // 文件夹排在视频前面，沿用数据源顺序和分页游标。
    final folders = _items.takeWhile((item) => item.isContainer).length;
    final feature =
        _scope == MediaBrowseScope.continueWatching &&
        _items.isNotEmpty &&
        !_searching;
    final firstGridItem = folders + (feature ? 1 : 0);
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = (constraints.maxWidth / 172).floor().clamp(1, 5);
        final rows = ((_items.length - firstGridItem) / columns).ceil();
        return CustomScrollView(
          key: PageStorageKey((
            source.descriptor.id,
            _parent,
            _scope,
            _query,
            source is AndroidDocumentTreeSource ? source.mediaStoreView : null,
          )),
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            const SliverToBoxAdapter(child: SizedBox(height: 6)),
            if (folders > 0)
              SliverPadding(
                padding: const EdgeInsets.symmetric(horizontal: 18),
                sliver: SliverList.builder(
                  itemCount: folders,
                  itemBuilder: (_, index) => Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: _galleryTile(source, _items[index]),
                  ),
                ),
              ),
            if (feature)
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(18, 0, 18, 20),
                sliver: SliverToBoxAdapter(
                  child: _galleryTile(source, _items[folders], featured: true),
                ),
              ),
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: 18),
              sliver: SliverList.builder(
                itemCount: rows,
                itemBuilder: (context, row) => Padding(
                  padding: const EdgeInsets.only(bottom: 16),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (var col = 0; col < columns; col++) ...[
                        if (col > 0) const SizedBox(width: 12),
                        Expanded(
                          child:
                              firstGridItem + row * columns + col <
                                  _items.length
                              ? _galleryTile(
                                  source,
                                  _items[firstGridItem + row * columns + col],
                                )
                              : const SizedBox.shrink(),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
            if (_items.length < _total)
              SliverToBoxAdapter(
                child: Center(
                  child: CoveButton(
                    tone: CoveButtonTone.text,
                    onPressed: _loadingMore ? null : () => _loadMore(source),
                    child: _loadingMore
                        ? const CircularProgressIndicator()
                        : Text(context.l10n.text('加载更多')),
                  ),
                ),
              ),
            SliverToBoxAdapter(
              child: SizedBox(
                height:
                    CoveDesignSystemScope.of(context) ==
                            CoveInterfaceStyle.cupertino &&
                        _selection.isEmpty &&
                        !_searching &&
                        _parent == null
                    ? CoveCupertinoTokens.rootNavigationClearance +
                          MediaQuery.viewPaddingOf(context).bottom
                    : 16,
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _galleryTile(
    MediaSource source,
    MediaResource item, {
    bool featured = false,
  }) {
    final androidSource = source is AndroidDocumentTreeSource ? source : null;
    final folder = item.isContainer
        ? androidSource?.indexedFolderOf(item.ref.resourceId)
        : null;

    final selecting = _selection.isNotEmpty;
    return _AndroidGalleryTile(
      key: ValueKey(item.ref),
      featured: featured,
      source: source,
      resource: item,
      selected: _selection.contains(item.ref),
      selecting: selecting,
      onTap: selecting
          ? item.isContainer
                ? null
                : () => _toggleSelection(item)
          : () => _openResource(item),
      onSelect: item.kind == MediaResourceKind.video && androidSource != null
          ? () => _toggleSelection(item)
          : null,
      onExclude: folder == null
          ? null
          : () => _runAndroidAction(() => _excludeFolder(folder, item.title)),
      onAddToPlaylist:
          androidSource != null && item.kind == MediaResourceKind.video
          ? () => _showPlaylists([item])
          : null,
      onToggleFavorite: () => _runAndroidAction(() => _toggleFavorite(item)),
      onTogglePlayed: !item.isContainer && source is MediaPlayedStateSource
          ? () => _togglePlayed(item)
          : null,
    );
  }

  Widget _buildAndroidStart(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final cupertino =
        CoveDesignSystemScope.of(context) == CoveInterfaceStyle.cupertino;
    final titleInk = cupertino
        ? CoveCupertinoColors.primaryText(context)
        : colors.onPrimaryContainer;
    final detailInk = cupertino
        ? CoveCupertinoColors.secondaryText(context)
        : colors.onPrimaryContainer;
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
      children: [
        Material(
          color: cupertino
              ? CoveCupertinoColors.groupedSurface(context)
              : colors.primaryContainer,
          borderRadius: BorderRadius.circular(24),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () =>
                _runAndroidAction(() => _setVideoIndex(requestAccess: true)),
            child: Stack(
              children: [
                PositionedDirectional(
                  end: -22,
                  top: -26,
                  child: Transform.rotate(
                    angle: -.16,
                    child: Icon(
                      Icons.local_movies_outlined,
                      size: 176,
                      color: detailInk.withValues(alpha: .10),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        Icons.video_library_outlined,
                        color: titleInk,
                        size: 32,
                      ),
                      const SizedBox(height: 30),
                      Text(
                        l10n.text('浏览系统视频库'),
                        style: theme.textTheme.headlineSmall?.copyWith(
                          color: titleInk,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              l10n.text('按视频或文件夹浏览'),
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: detailInk,
                              ),
                            ),
                          ),
                          Icon(Icons.arrow_forward_rounded, color: titleInk),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        if (_restoreFailure != null)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Text(
              l10n.text(_restoreFailure!),
              style: TextStyle(color: colors.error),
            ),
          ),
        const SizedBox(height: 20),
        for (final action in [
          (Icons.folder_open_rounded, '授权文件夹', _pickRoot),
          (Icons.file_open_outlined, '打开视频文件', _openAndroidFiles),
          (Icons.link_rounded, '播放链接', _openAndroidLink),
        ])
          ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 8),
            leading: Icon(
              action.$1,
              color: cupertino ? detailInk : colors.primary,
            ),
            title: Text(l10n.text(action.$2)),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: () => _runAndroidAction(action.$3),
          ),
      ],
    );
  }
}

String _androidViewLabel(BuildContext context, AndroidVideoView view) =>
    context.l10n.text(switch (view) {
      AndroidVideoView.folders => '按文件夹',
      AndroidVideoView.tree => '目录树',
      AndroidVideoView.videos => '全部视频',
    });

class _AndroidGalleryTile extends StatefulWidget {
  const _AndroidGalleryTile({
    super.key,
    required this.source,
    required this.resource,
    required this.featured,
    required this.selected,
    required this.selecting,
    required this.onTap,
    required this.onSelect,
    required this.onExclude,
    required this.onAddToPlaylist,
    required this.onToggleFavorite,
    required this.onTogglePlayed,
  });

  final MediaSource source;
  final MediaResource resource;
  final bool featured;
  final bool selected;
  final bool selecting;
  final VoidCallback? onTap;
  final VoidCallback? onSelect;
  final VoidCallback? onExclude;
  final VoidCallback? onAddToPlaylist;
  final VoidCallback onToggleFavorite;
  final VoidCallback? onTogglePlayed;

  @override
  State<_AndroidGalleryTile> createState() => _AndroidGalleryTileState();
}

class _AndroidGalleryTileState extends State<_AndroidGalleryTile> {
  Future<MediaImage?>? _thumbnail;

  @override
  void initState() {
    super.initState();
    _loadThumbnail();
  }

  @override
  void didUpdateWidget(covariant _AndroidGalleryTile oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.source != widget.source ||
        oldWidget.resource.ref != widget.resource.ref ||
        oldWidget.resource.title != widget.resource.title) {
      _loadThumbnail();
    }
  }

  void _loadThumbnail() {
    final resource = widget.resource;
    _thumbnail = resource.isContainer && _folderCount == null
        ? null
        : widget.source.imageFor(resource.ref, kind: MediaImageKind.primary);
  }

  int? get _folderCount {
    final source = widget.source;
    return source is AndroidDocumentTreeSource
        ? source.indexedVideoCount(widget.resource.ref.resourceId)
        : null;
  }

  @override
  Widget build(BuildContext context) {
    final resource = widget.resource;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final state = resource.userState;
    final cupertino =
        CoveDesignSystemScope.of(context) == CoveInterfaceStyle.cupertino;
    final count = _folderCount;
    final status = state.hasResume
        ? context.l10n.format('已播至 {time}', {
            'time': _localVideoTime(state.resumePosition),
          })
        : state.isPlayed
        ? context.l10n.text('已看')
        : null;
    final folder = resource.isContainer;
    final title = Text(
      resource.title,
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
      style:
          (widget.featured || folder
                  ? theme.textTheme.titleMedium
                  : theme.textTheme.titleSmall)
              ?.copyWith(fontWeight: FontWeight.w600),
    );
    return Semantics(
      selected: widget.selecting ? widget.selected : null,
      button: true,
      child: Material(
        color: cupertino && (widget.selected || folder)
            ? CoveCupertinoColors.groupedSurface(context)
            : widget.selected
            ? colors.secondaryContainer
            : folder
            ? colors.surfaceContainer
            : Colors.transparent,
        borderRadius: BorderRadius.circular(14),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: widget.onTap,
          onLongPress: widget.onSelect,
          child: folder
              ? Row(
                  children: [
                    SizedBox(width: 94, height: 76, child: _preview(context)),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            title,
                            if (count != null)
                              Text(
                                context.l10n.format('{count} 个视频', {
                                  'count': count,
                                }),
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: colors.onSurfaceVariant,
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                    if (!widget.selecting && widget.onExclude != null)
                      _actions(context)
                    else
                      const Padding(
                        padding: EdgeInsets.all(12),
                        child: Icon(Icons.chevron_right_rounded),
                      ),
                  ],
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: AspectRatio(
                        aspectRatio: widget.featured ? 2.1 : 16 / 10,
                        child: _preview(context),
                      ),
                    ),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsetsDirectional.fromSTEB(
                              4,
                              7,
                              0,
                              4,
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                title,
                                if (status != null)
                                  Text(
                                    status,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: theme.textTheme.labelSmall?.copyWith(
                                      color: colors.onSurfaceVariant,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                        if (!widget.selecting) _actions(context),
                      ],
                    ),
                  ],
                ),
        ),
      ),
    );
  }

  Widget _preview(BuildContext context) {
    final resource = widget.resource;
    final state = resource.userState;
    final colors = Theme.of(context).colorScheme;
    final cupertino =
        CoveDesignSystemScope.of(context) == CoveInterfaceStyle.cupertino;
    final duration = resource.duration;
    final progress =
        state.hasResume && duration != null && duration.inMilliseconds > 0
        ? (state.resumePosition.inMilliseconds / duration.inMilliseconds).clamp(
            0.0,
            1.0,
          )
        : null;
    final fallback = ColoredBox(
      color: colors.surfaceContainerHighest,
      child: Center(
        child: Icon(
          resource.isContainer
              ? Icons.folder_rounded
              : resource.kind == MediaResourceKind.audio
              ? Icons.headphones_rounded
              : Icons.movie_outlined,
          size: 32,
          color: colors.onSurfaceVariant,
        ),
      ),
    );
    return Stack(
      fit: StackFit.expand,
      children: [
        FutureBuilder<MediaImage?>(
          future: _thumbnail,
          builder: (_, snapshot) {
            final uri = snapshot.data?.uri;
            return uri == null || uri.scheme != 'file'
                ? fallback
                : Image.file(
                    File.fromUri(uri),
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) => fallback,
                  );
          },
        ),
        if (widget.featured)
          const Center(
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: Colors.black54,
                shape: BoxShape.circle,
              ),
              child: Padding(
                padding: EdgeInsets.all(10),
                child: Icon(
                  Icons.play_arrow_rounded,
                  color: Colors.white,
                  size: 32,
                ),
              ),
            ),
          ),
        if (widget.selecting && !resource.isContainer || state.isFavorite)
          PositionedDirectional(
            top: 6,
            start: 6,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: widget.selected ? colors.primary : Colors.black87,
                shape: BoxShape.circle,
              ),
              child: Padding(
                padding: const EdgeInsets.all(4),
                child: Icon(
                  widget.selecting
                      ? widget.selected
                            ? Icons.check_rounded
                            : Icons.circle_outlined
                      : Icons.star_rounded,
                  semanticLabel: widget.selecting
                      ? null
                      : context.l10n.text('已收藏'),
                  size: 16,
                  color: widget.selected ? colors.onPrimary : Colors.white,
                ),
              ),
            ),
          ),
        if (duration != null)
          PositionedDirectional(
            end: 6,
            bottom: 6,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: Colors.black87,
                borderRadius: BorderRadius.circular(5),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                child: Text(
                  _localVideoTime(duration),
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          ),
        if (progress != null)
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: LinearProgressIndicator(
              value: progress,
              minHeight: cupertino ? 3 : 4,
              color: cupertino ? Colors.white : null,
              backgroundColor: cupertino ? Colors.black54 : null,
            ),
          ),
      ],
    );
  }

  Widget _actions(BuildContext context) {
    final l10n = context.l10n;
    final state = widget.resource.userState;
    return CoveMenuButton(
      builder: (_, open, _) => CoveIconButton(
        tooltip: l10n.text('更多操作'),
        icon: Icon(
          Icons.more_vert_rounded,
          color:
              CoveDesignSystemScope.of(context) == CoveInterfaceStyle.cupertino
              ? CoveCupertinoColors.secondaryText(context)
              : null,
          semanticLabel: l10n.text('更多操作'),
        ),
        onPressed: open,
      ),
      actions: [
        if (widget.onExclude case final exclude?)
          CoveMenuAction(
            label: l10n.text('排除文件夹'),
            icon: Icons.folder_off_outlined,
            onPressed: exclude,
          ),
        if (widget.onSelect case final select?)
          CoveMenuAction(
            label: l10n.text('选择视频'),
            icon: Icons.check_circle_outline,
            onPressed: select,
          ),
        if (widget.onAddToPlaylist case final add?)
          CoveMenuAction(
            label: l10n.text('添加到播放列表'),
            icon: Icons.playlist_add,
            onPressed: add,
          ),
        if (!widget.resource.isContainer)
          CoveMenuAction(
            label: l10n.text(state.isFavorite ? '取消收藏' : '收藏'),
            icon: Icons.star_outline_rounded,
            onPressed: widget.onToggleFavorite,
          ),
        if (widget.onTogglePlayed case final toggle?)
          CoveMenuAction(
            label: l10n.text(state.isPlayed ? '标记为未看' : '标记为已看'),
            icon: Icons.visibility_outlined,
            onPressed: toggle,
          ),
      ],
    );
  }
}

String _localVideoTime(Duration value) {
  final minutes = value.inMinutes.remainder(60);
  final seconds = value.inSeconds.remainder(60).toString().padLeft(2, '0');
  if (value.inHours == 0) return '$minutes:$seconds';
  return '${value.inHours}:${minutes.toString().padLeft(2, '0')}:$seconds';
}
