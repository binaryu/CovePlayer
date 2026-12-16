part of '../../main_windows_fixture.dart';

class _FixtureServerRoutesDialog extends StatefulWidget {
  const _FixtureServerRoutesDialog({required this.server});

  final Server server;

  @override
  State<_FixtureServerRoutesDialog> createState() =>
      _FixtureServerRoutesDialogState();
}

class _FixtureServerRoutesDialogState
    extends State<_FixtureServerRoutesDialog> {
  var _selectedRoute = 0;
  var _testing = false;

  static const _routes = [
    (
      name: '主线路',
      url: 'https://primary.fixture.invalid',
      latency: '62 ms',
      available: true,
    ),
    (
      name: '家庭网络',
      url: 'https://home.fixture.invalid/emby',
      latency: '88 ms',
      available: true,
    ),
    (
      name: '备用线路',
      url: 'https://backup.fixture.invalid',
      latency: '不可用',
      available: false,
    ),
  ];

  Future<void> _testAll() async {
    setState(() => _testing = true);
    await Future<void>.delayed(const Duration(milliseconds: 180));
    if (mounted) setState(() => _testing = false);
  }

  @override
  Widget build(BuildContext context) {
    final height = (MediaQuery.sizeOf(context).height - 190)
        .clamp(320.0, 500.0)
        .toDouble();
    return CoveDialog(
      constraints: const BoxConstraints(maxWidth: 700, maxHeight: 700),
      title: const Text('服务器线路'),
      content: SizedBox(
        width: 640,
        height: height,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '当前线路',
                        style: Theme.of(context).textTheme.labelMedium,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        _routes[_selectedRoute].name,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                    ],
                  ),
                ),
                CoveButton(
                  tone: CoveButtonTone.outlined,
                  onPressed: _testing ? null : _testAll,
                  icon: const Icon(Icons.network_ping_rounded, size: 18),
                  child: Text(_testing ? '正在测试...' : '测试全部'),
                ),
                const SizedBox(width: 8),
                CoveButton(
                  tone: CoveButtonTone.filled,
                  onPressed: () {},
                  icon: const Icon(Icons.add_rounded, size: 18),
                  child: const Text('添加线路'),
                ),
              ],
            ),
            const SizedBox(height: 10),
            const Divider(height: 1),
            const SizedBox(height: 10),
            Expanded(
              child: ListView.separated(
                itemCount: _routes.length,
                separatorBuilder: (_, _) => const SizedBox(height: 8),
                itemBuilder: (context, index) {
                  final route = _routes[index];
                  final selected = index == _selectedRoute;
                  return CoveCard(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    child: Row(
                      children: [
                        Icon(
                          selected
                              ? Icons.check_circle_rounded
                              : Icons.route_outlined,
                          size: 20,
                          color: selected
                              ? Theme.of(context).colorScheme.primary
                              : null,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Flexible(
                                    child: Text(
                                      route.name,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: Theme.of(
                                        context,
                                      ).textTheme.titleSmall,
                                    ),
                                  ),
                                  if (selected) ...[
                                    const SizedBox(width: 8),
                                    Text(
                                      '当前线路',
                                      style: Theme.of(context)
                                          .textTheme
                                          .labelSmall
                                          ?.copyWith(
                                            color: Theme.of(
                                              context,
                                            ).colorScheme.primary,
                                          ),
                                    ),
                                  ],
                                ],
                              ),
                              const SizedBox(height: 3),
                              Text(
                                '${route.url} · ${route.latency}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context).textTheme.bodySmall
                                    ?.copyWith(
                                      color: route.available
                                          ? const Color(0xFF107C10)
                                          : Theme.of(context).colorScheme.error,
                                    ),
                              ),
                            ],
                          ),
                        ),
                        if (!selected)
                          CoveButton(
                            tone: CoveButtonTone.outlined,
                            onPressed: route.available
                                ? () => setState(() => _selectedRoute = index)
                                : null,
                            child: const Text('切换'),
                          ),
                        const SizedBox(width: 4),
                        CoveMenuButton(
                          actions: [
                            CoveMenuAction(
                              label: '编辑',
                              icon: Icons.edit_outlined,
                              onPressed: () {},
                            ),
                            if (!selected)
                              CoveMenuAction(
                                label: '删除',
                                icon: Icons.delete_outline_rounded,
                                destructive: true,
                                onPressed: () {},
                              ),
                          ],
                          builder: (context, onPressed, isOpen) =>
                              CoveIconButton(
                                onPressed: onPressed,
                                tooltip: '更多选项',
                                icon: const Icon(
                                  Icons.more_vert_rounded,
                                  size: 18,
                                ),
                              ),
                        ),
                        const Icon(Icons.drag_indicator_rounded, size: 18),
                      ],
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
      actions: [
        CoveDialogAction(label: '关闭', onPressed: () => Navigator.pop(context)),
      ],
    );
  }
}

class _FixtureServerIconDialog extends StatefulWidget {
  const _FixtureServerIconDialog({required this.server});

  final Server server;

  @override
  State<_FixtureServerIconDialog> createState() =>
      _FixtureServerIconDialogState();
}

class _FixtureServerIconDialogState extends State<_FixtureServerIconDialog> {
  final _searchController = TextEditingController();
  var _selectedSource = 0;
  var _selectedIcon = 0;

  static const _icons = [
    (
      name: 'Emby',
      icon: Icons.play_circle_fill_rounded,
      color: Color(0xFF52B54B),
    ),
    (name: 'Jellyfin', icon: Icons.blur_on_rounded, color: Color(0xFF8B5CF6)),
    (name: '家庭影院', icon: Icons.home_rounded, color: Color(0xFF0078D4)),
    (name: '电影', icon: Icons.movie_rounded, color: Color(0xFFC239B3)),
    (name: '剧集', icon: Icons.tv_rounded, color: Color(0xFF00B7C3)),
    (name: '动画', icon: Icons.auto_awesome_rounded, color: Color(0xFFFF8C00)),
    (name: '纪录片', icon: Icons.public_rounded, color: Color(0xFF498205)),
    (name: '音乐', icon: Icons.music_note_rounded, color: Color(0xFFE81123)),
    (
      name: '体育',
      icon: Icons.sports_basketball_rounded,
      color: Color(0xFFCA5010),
    ),
    (name: '收藏库', icon: Icons.favorite_rounded, color: Color(0xFFE3008C)),
    (name: '私人库', icon: Icons.lock_rounded, color: Color(0xFF5C2D91)),
    (name: '共享库', icon: Icons.group_rounded, color: Color(0xFF008272)),
  ];

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final height = (MediaQuery.sizeOf(context).height - 190)
        .clamp(340.0, 560.0)
        .toDouble();
    final query = _searchController.text.trim().toLowerCase();
    final visibleIcons = <({Color color, IconData icon, String name})>[
      for (final icon in _icons)
        if (query.isEmpty || icon.name.toLowerCase().contains(query)) icon,
    ];
    return CoveDialog(
      constraints: const BoxConstraints(maxWidth: 780, maxHeight: 720),
      title: const Text('选择服务器图标'),
      content: SizedBox(
        width: 720,
        height: height,
        child: Column(
          children: [
            Row(
              children: [
                Expanded(
                  child: fluent.ComboBox<int>(
                    value: _selectedSource,
                    isExpanded: true,
                    items: const [
                      fluent.ComboBoxItem(value: 0, child: Text('默认图标')),
                      fluent.ComboBoxItem(value: 1, child: Text('本地图标源')),
                      fluent.ComboBoxItem(value: 2, child: Text('自定义图标源')),
                    ],
                    onChanged: (value) {
                      if (value != null) {
                        setState(() => _selectedSource = value);
                      }
                    },
                  ),
                ),
                const SizedBox(width: 10),
                CoveButton(
                  tone: CoveButtonTone.outlined,
                  onPressed: () {},
                  icon: const Icon(Icons.add_link_rounded, size: 18),
                  child: const Text('添加图标源'),
                ),
              ],
            ),
            const SizedBox(height: 10),
            CoveTextField(
              controller: _searchController,
              placeholder: '搜索图标',
              prefix: const Icon(Icons.search_rounded, size: 18),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final columns = (constraints.maxWidth / 112).floor().clamp(
                    4,
                    6,
                  );
                  return GridView.builder(
                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: columns,
                      mainAxisSpacing: 8,
                      crossAxisSpacing: 8,
                      childAspectRatio: 1.05,
                    ),
                    itemCount: visibleIcons.length,
                    itemBuilder: (context, index) {
                      final icon = visibleIcons[index];
                      final sourceIndex = _icons.indexOf(icon);
                      final selected = sourceIndex == _selectedIcon;
                      final content = Stack(
                        children: [
                          Center(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(icon.icon, size: 38, color: icon.color),
                                const SizedBox(height: 8),
                                Text(
                                  icon.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ],
                            ),
                          ),
                          if (selected)
                            const Positioned(
                              top: 4,
                              right: 4,
                              child: Icon(Icons.check_circle_rounded, size: 18),
                            ),
                        ],
                      );
                      return selected
                          ? fluent.FilledButton(
                              onPressed: () =>
                                  setState(() => _selectedIcon = sourceIndex),
                              child: content,
                            )
                          : fluent.Button(
                              onPressed: () =>
                                  setState(() => _selectedIcon = sourceIndex),
                              child: content,
                            );
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
      actions: [
        CoveDialogAction(label: '取消', onPressed: () => Navigator.pop(context)),
        CoveDialogAction(
          label: '确认',
          tone: CoveButtonTone.filled,
          onPressed: () => Navigator.pop(context),
        ),
      ],
    );
  }
}
