part of '../../main_windows_fixture.dart';

class _FixtureMediaSourcePage extends StatelessWidget {
  const _FixtureMediaSourcePage({required this.source});

  final String source;

  @override
  Widget build(BuildContext context) {
    final local = source == 'local';
    return CovePageScaffold(
      title: local ? '本地媒体' : '远程媒体',
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                local ? Icons.folder_open_outlined : Icons.cloud_outlined,
                size: 52,
                color: fluent.FluentTheme.of(context).accentColor,
              ),
              const SizedBox(height: 16),
              Text(
                local ? '尚未选择本地媒体文件夹' : '还没有远程媒体连接',
                style: fluent.FluentTheme.of(context).typography.subtitle,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FixtureSearchPage extends StatefulWidget {
  const _FixtureSearchPage({
    required this.state,
    this.initialQuery = '',
    this.scopeLabel = '全部服务器',
  });

  final WindowsUiFixtureState state;
  final String initialQuery;
  final String scopeLabel;

  @override
  State<_FixtureSearchPage> createState() => _FixtureSearchPageState();
}

class _FixtureSearchPageState extends State<_FixtureSearchPage> {
  late final _controller = TextEditingController(text: widget.initialQuery);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final query = _controller.text.trim();
    return _FixtureScrollPage(
      title: '搜索${widget.scopeLabel}',
      state: widget.state,
      actions: [_FixtureConnectionPill(state: widget.state)],
      children: [
        CoveTextField(
          key: const ValueKey('fixture-search-field'),
          controller: _controller,
          prefix: const Icon(Icons.search_rounded),
          placeholder: '搜索电影、剧集或单集',
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 12),
        const _FixtureSegmentedTabs(),
        if (query.isEmpty)
          const _FixtureEmptyState(
            icon: Icons.search_rounded,
            title: '搜索所有已连接的服务器',
            message: '输入标题后显示脱敏的本地示例结果。',
          )
        else
          _FixtureSection(
            title: '“$query”的本地示例结果',
            child: _FixtureRail(
              items: windowsUiFixtureMedia,
              showServerBadge: true,
            ),
          ),
      ],
    );
  }
}

class _FixtureHomePage extends StatelessWidget {
  const _FixtureHomePage({required this.server, required this.state});

  final Server server;
  final WindowsUiFixtureState state;

  @override
  Widget build(BuildContext context) {
    final sections = <Widget>[
      if (state != WindowsUiFixtureState.online)
        _FixtureStatusBanner(state: state, server: server),
      _FixtureSection(
        title: '继续观看',
        child: _FixtureRail(items: windowsUiFixtureMedia),
      ),
      _FixtureSection(
        title: '媒体库',
        child: Row(
          children: [
            Expanded(
              child: _FixtureStatCard(label: '电影', value: '128'),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _FixtureStatCard(label: '剧集', value: '42'),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _FixtureStatCard(label: '最近添加', value: '16'),
            ),
          ],
        ),
      ),
    ];
    return _FixtureScrollPage(
      title: '首页',
      state: state,
      actions: [
        _FixtureConnectionPill(state: state),
        CoveIconButton(
          onPressed: () {},
          icon: const Icon(Icons.refresh_rounded, size: 18),
          tooltip: '刷新首页',
        ),
      ],
      children: [
        _FixtureHero(server: server, state: state),
        ...sections,
      ],
    );
  }
}

class _FixtureFavoritesPage extends StatelessWidget {
  const _FixtureFavoritesPage({required this.server, required this.state});

  final Server server;
  final WindowsUiFixtureState state;

  @override
  Widget build(BuildContext context) {
    final empty = state == WindowsUiFixtureState.emptyFavorites;
    final items = server.id == windowsUiFixtureServers.first.id
        ? windowsUiFixtureMedia.reversed.toList()
        : windowsUiFixtureMedia.skip(1).take(3).toList();
    return _FixtureScrollPage(
      title: '${server.displayName} · 我的收藏',
      state: state,
      actions: [
        _FixtureConnectionPill(state: state),
        const SizedBox(width: 8),
        CoveIconButton(
          onPressed: () {},
          icon: const Icon(Icons.refresh_rounded, size: 18),
          tooltip: '刷新收藏',
        ),
      ],
      children: [
        if (state != WindowsUiFixtureState.online &&
            state != WindowsUiFixtureState.emptyFavorites)
          _FixtureStatusBanner(state: state, server: server),
        if (empty)
          const _FixtureEmptyState(
            icon: Icons.favorite_border,
            title: '还没有收藏',
            message: '收藏的电影和剧集会显示在这里。',
          )
        else
          _FixtureSection(
            title: '收藏媒体',
            child: _FixtureRail(items: items),
          ),
      ],
    );
  }
}

class _FixtureAggregatePage extends StatelessWidget {
  const _FixtureAggregatePage({required this.state});

  final WindowsUiFixtureState state;

  @override
  Widget build(BuildContext context) => _FixtureScrollPage(
    title: '聚合视界',
    state: state,
    actions: [
      _FixtureConnectionPill(state: state),
      const SizedBox(width: 8),
      CoveIconButton(
        onPressed: () {},
        icon: const Icon(Icons.refresh_rounded, size: 18),
        tooltip: '刷新聚合内容',
      ),
    ],
    children: [
      if (state != WindowsUiFixtureState.online &&
          state != WindowsUiFixtureState.emptyFavorites)
        _FixtureStatusBanner(state: state),
      const _FixtureSegmentedTabs(),
      _FixtureSection(
        title: '跨服务器继续观看',
        child: _FixtureRail(
          items: windowsUiFixtureMedia,
          showServerBadge: true,
        ),
      ),
      _FixtureSection(
        title: '按服务器浏览',
        child: Row(
          children: [
            Expanded(
              child: _FixtureServerSummary(
                name: windowsUiFixtureServers[0].displayName,
                status: '在线 · 128 部电影',
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _FixtureServerSummary(
                name: windowsUiFixtureServers[1].displayName,
                status: state == WindowsUiFixtureState.offline
                    ? '离线 · 可重试'
                    : '在线 · 42 部剧集',
              ),
            ),
          ],
        ),
      ),
    ],
  );
}

class _FixtureLibraryPage extends StatelessWidget {
  const _FixtureLibraryPage({required this.server, required this.state});

  final Server server;
  final WindowsUiFixtureState state;

  @override
  Widget build(BuildContext context) => _FixtureScrollPage(
    title: '电影媒体库',
    state: state,
    actions: [
      _FixtureConnectionPill(state: state),
      const SizedBox(width: 8),
      CoveIconButton(
        onPressed: () {},
        icon: const Icon(Icons.refresh_rounded, size: 18),
        tooltip: '刷新媒体库',
      ),
    ],
    children: [
      if (state != WindowsUiFixtureState.online)
        _FixtureStatusBanner(state: state, server: server),
      Padding(
        padding: const EdgeInsets.only(bottom: 16),
        child: Row(
          children: [
            Expanded(
              child: Text(
                '128 项 · 类型：全部 · 排序：新增日期（降序）',
                style: fluent.FluentTheme.of(context).typography.caption,
              ),
            ),
            fluent.Button(onPressed: () {}, child: const Text('类型：全部')),
            const SizedBox(width: 8),
            fluent.Button(onPressed: () {}, child: const Text('新增日期')),
          ],
        ),
      ),
      LayoutBuilder(
        builder: (context, constraints) {
          final columns = (constraints.maxWidth / 210).floor().clamp(2, 6);
          final itemWidth =
              (constraints.maxWidth - (columns - 1) * 12) / columns;
          return Wrap(
            spacing: 12,
            runSpacing: 16,
            children: [
              for (var index = 0; index < 12; index++)
                SizedBox(
                  width: itemWidth,
                  child: _FixtureMediaCard(
                    item:
                        windowsUiFixtureMedia[index %
                            windowsUiFixtureMedia.length],
                    index: index,
                  ),
                ),
            ],
          );
        },
      ),
    ],
  );
}

class _FixtureDetailPage extends StatelessWidget {
  const _FixtureDetailPage({required this.server, required this.state});

  final Server server;
  final WindowsUiFixtureState state;

  @override
  Widget build(BuildContext context) {
    final item = windowsUiFixtureMedia.last;
    return ColoredBox(
      color: CoveWindowsFluentTokens.pageBackground(
        Theme.of(context).brightness,
      ),
      child: CustomScrollView(
        key: const ValueKey('fixture-detail-scroll'),
        slivers: [
          SliverToBoxAdapter(
            child: _FixtureFluentDetailHero(
              server: server,
              item: item,
              state: state,
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(32, 22, 32, 40),
            sliver: SliverToBoxAdapter(
              child: Align(
                alignment: Alignment.topCenter,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1120),
                  child: Column(
                    children: [
                      if (state != WindowsUiFixtureState.online)
                        _FixtureStatusBanner(state: state, server: server),
                      _FixtureSection(
                        title: '分集',
                        child: Row(
                          children: [
                            for (var index = 0; index < 2; index++) ...[
                              Expanded(
                                child: AspectRatio(
                                  aspectRatio: 16 / 7,
                                  child: ClipRSuperellipse(
                                    borderRadius: BorderRadius.circular(6),
                                    child: Stack(
                                      fit: StackFit.expand,
                                      children: [
                                        CustomPaint(
                                          painter: _FixtureArtworkPainter(
                                            index,
                                          ),
                                        ),
                                        Align(
                                          alignment: Alignment.bottomLeft,
                                          child: Padding(
                                            padding: const EdgeInsets.all(12),
                                            child: Text(
                                              'S1:E${index + 1} · 海岸归途',
                                              style: const TextStyle(
                                                color: Colors.white,
                                                fontWeight: FontWeight.w600,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                              if (index == 0) const SizedBox(width: 12),
                            ],
                          ],
                        ),
                      ),
                      _FixtureSection(
                        title: '演职人员',
                        child: Row(
                          children: const [
                            Expanded(
                              child: _FixtureStatCard(label: '导演', value: '林海'),
                            ),
                            SizedBox(width: 12),
                            Expanded(
                              child: _FixtureStatCard(label: '主演', value: '周屿'),
                            ),
                            SizedBox(width: 12),
                            Expanded(
                              child: _FixtureStatCard(label: '配音', value: '沈岚'),
                            ),
                          ],
                        ),
                      ),
                      _FixtureSection(
                        title: '剧情简介',
                        child: Text(
                          '这是一个用于验证 Windows 详情页连续滚动、长文本行宽和下半页节奏的脱敏简介。媒体源、音轨和字幕已经在首屏完成选择，下方只承载浏览信息。',
                          style: Theme.of(context).textTheme.bodyMedium,
                        ),
                      ),
                      _FixtureSection(
                        title: '艺术图',
                        child: SizedBox(
                          width: 360,
                          child: AspectRatio(
                            aspectRatio: 16 / 9,
                            child: ClipRSuperellipse(
                              borderRadius: BorderRadius.circular(6),
                              child: CustomPaint(
                                painter: const _FixtureArtworkPainter(3),
                              ),
                            ),
                          ),
                        ),
                      ),
                      _FixtureSection(
                        title: '更多类似',
                        child: _FixtureRail(items: windowsUiFixtureMedia),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _FixtureFluentDetailHero extends StatelessWidget {
  const _FixtureFluentDetailHero({
    required this.server,
    required this.item,
    required this.state,
  });

  final Server server;
  final MediaItem item;
  final WindowsUiFixtureState state;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final imageFailure = state == WindowsUiFixtureState.imageFailure;
    final secondary = fluent.FluentTheme.of(
      context,
    ).resources.textFillColorSecondary;
    return SizedBox(
      key: const ValueKey('fixture-detail-hero'),
      height: 520,
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (imageFailure)
            ColoredBox(
              color: theme.colorScheme.surfaceContainerHighest,
              child: Icon(
                Icons.image_not_supported_outlined,
                size: 52,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            )
          else
            CustomPaint(painter: const _FixtureArtworkPainter(3)),
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                stops: const [0, .38, .7],
                colors: [
                  Colors.black.withValues(alpha: .14),
                  Colors.black.withValues(alpha: .48),
                  CoveWindowsFluentTokens.pageBackground(
                    theme.brightness,
                  ).withValues(alpha: .99),
                ],
              ),
            ),
          ),
          PositionedDirectional(
            start: 20,
            top: 12,
            child: fluent.IconButton(
              icon: const Icon(Icons.arrow_back_rounded),
              onPressed: () {},
            ),
          ),
          PositionedDirectional(
            end: 20,
            top: 12,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Tooltip(
                  message: '收藏',
                  child: fluent.IconButton(
                    icon: Icon(Icons.favorite_border_rounded),
                    onPressed: null,
                  ),
                ),
                const SizedBox(width: 6),
                const Tooltip(
                  message: '标记已看',
                  child: fluent.IconButton(
                    icon: Icon(Icons.check_circle_outline_rounded),
                    onPressed: null,
                  ),
                ),
                const SizedBox(width: 6),
                const Tooltip(
                  message: '更多操作',
                  child: fluent.IconButton(
                    icon: Icon(Icons.more_horiz_rounded),
                    onPressed: null,
                  ),
                ),
              ],
            ),
          ),
          PositionedDirectional(
            start: 32,
            end: 32,
            bottom: 22,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: fluent.FluentTheme.of(context).typography.titleLarge,
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 12,
                  runSpacing: 6,
                  children: [
                    const Text('★ 8.7'),
                    const Text('TV-14'),
                    Text('${item.year ?? 2024}'),
                    const Text('1 小时 58 分钟'),
                    const Text('剧情 · 悬疑 · 公路'),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  '工作室 · Cove Fixture Studio · ${server.displayName}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: fluent.FluentTheme.of(
                    context,
                  ).typography.caption?.copyWith(color: secondary),
                ),
                const SizedBox(height: 8),
                Text(
                  '一段跨越海岸与城市的旅程，在夜色降临前寻找最后的归途。',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: fluent.FluentTheme.of(
                    context,
                  ).typography.body?.copyWith(color: secondary),
                ),
                const SizedBox(height: 16),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    fluent.SplitButton(
                      key: const ValueKey('fixture-detail-source-split'),
                      onInvoked: () {},
                      flyout: fluent.MenuFlyout(
                        items: [
                          fluent.MenuFlyoutItem(
                            text: const Text('1080p HEVC'),
                            selected: true,
                            onPressed: () {},
                          ),
                          fluent.MenuFlyoutItem(
                            text: const Text('4K HDR'),
                            onPressed: () {},
                          ),
                        ],
                      ),
                      child: SizedBox(
                        width: 196,
                        height: 52,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          child: Row(
                            children: [
                              const Icon(Icons.play_arrow_rounded, size: 19),
                              const SizedBox(width: 9),
                              Expanded(
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      '继续播放',
                                      style: fluent.FluentTheme.of(
                                        context,
                                      ).typography.bodyStrong,
                                    ),
                                    Text(
                                      '1080p HEVC',
                                      style: fluent.FluentTheme.of(context)
                                          .typography
                                          .caption
                                          ?.copyWith(color: secondary),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    _FixtureDetailChoice(
                      icon: Icons.headphones_rounded,
                      label: '日语 5.1',
                      detail: '音轨',
                      secondary: secondary,
                    ),
                    _FixtureDetailChoice(
                      icon: Icons.closed_caption_outlined,
                      label: '简体中文',
                      detail: '字幕',
                      secondary: secondary,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _FixtureDetailChoice extends StatelessWidget {
  const _FixtureDetailChoice({
    required this.icon,
    required this.label,
    required this.detail,
    required this.secondary,
  });

  final IconData icon;
  final String label;
  final String detail;
  final Color secondary;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 208,
    height: 52,
    child: fluent.Button(
      onPressed: () {},
      child: Row(
        children: [
          Icon(icon, size: 18),
          const SizedBox(width: 9),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
                Text(
                  detail,
                  style: fluent.FluentTheme.of(
                    context,
                  ).typography.caption?.copyWith(color: secondary),
                ),
              ],
            ),
          ),
          const Icon(Icons.keyboard_arrow_down_rounded, size: 16),
        ],
      ),
    ),
  );
}
