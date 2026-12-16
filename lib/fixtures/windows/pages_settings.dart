part of '../../main_windows_fixture.dart';

class _FixtureSettingsPage extends StatefulWidget {
  const _FixtureSettingsPage({required this.state, required this.onSearch});

  final WindowsUiFixtureState state;
  final VoidCallback onSearch;

  @override
  State<_FixtureSettingsPage> createState() => _FixtureSettingsPageState();
}

class _FixtureSettingsPageState extends State<_FixtureSettingsPage> {
  final _scrollController = ScrollController();
  final _groupKeys = <String, GlobalKey>{
    'appearance': GlobalKey(),
    'general': GlobalKey(),
    'player': GlobalKey(),
    'experimental': GlobalKey(),
    'about': GlobalKey(),
  };
  var _selectedGroup = 'appearance';

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_syncSelectedGroupFromScroll);
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  void _scrollToGroup(String groupId) {
    setState(() => _selectedGroup = groupId);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final target = _groupKeys[groupId]?.currentContext;
      if (target != null && mounted) {
        Scrollable.ensureVisible(
          target,
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOutCubic,
          alignment: 0,
        );
      }
    });
  }

  void _syncSelectedGroupFromScroll() {
    if (!_scrollController.hasClients) return;
    final position = _scrollController.position;
    var visibleGroup = 'appearance';
    if (position.extentAfter <= 1) {
      visibleGroup = 'about';
    } else {
      final viewport = position.context.notificationContext?.findRenderObject();
      if (viewport is! RenderBox) return;
      final viewportTop = viewport.localToGlobal(Offset.zero).dy;
      for (final groupId in const [
        'appearance',
        'general',
        'player',
        'experimental',
        'about',
      ]) {
        final group = _groupKeys[groupId]?.currentContext?.findRenderObject();
        if (group is RenderBox &&
            group.localToGlobal(Offset.zero).dy <= viewportTop + 24) {
          visibleGroup = groupId;
        }
      }
    }
    if (mounted && visibleGroup != _selectedGroup) {
      setState(() => _selectedGroup = visibleGroup);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = fluent.FluentTheme.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Column(
      children: [
        SizedBox(
          height: CoveWindowsFluentTokens.titleBarHeight,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Row(
              children: [
                Text('设置', style: theme.typography.subtitle),
                const Spacer(),
                SizedBox(
                  width: 320,
                  height: CoveWindowsFluentTokens.controlHeight,
                  child: GestureDetector(
                    key: const ValueKey('fixture-settings-fixed-search'),
                    behavior: HitTestBehavior.opaque,
                    onTap: widget.onSearch,
                    child: const AbsorbPointer(
                      child: fluent.TextBox(
                        readOnly: true,
                        prefix: Icon(Icons.search_rounded, size: 14),
                        placeholder: '搜索设置',
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        SizedBox(
          key: const ValueKey('fixture-settings-category-strip'),
          height: 44,
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Row(
              children: [
                for (final (id, label, icon) in const [
                  ('appearance', '外观', Icons.palette_outlined),
                  ('general', '通用', Icons.tune_outlined),
                  ('player', '播放器', Icons.play_circle_outline),
                  ('experimental', '实验性', Icons.science_outlined),
                  ('about', '关于', Icons.info_outline),
                ]) ...[
                  fluent.ToggleButton(
                    key: ValueKey('fixture-settings-category-$id'),
                    checked: _selectedGroup == id,
                    onChanged: (checked) {
                      if (checked) _scrollToGroup(id);
                    },
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(icon, size: 16),
                        const SizedBox(width: 7),
                        Text(label),
                      ],
                    ),
                  ),
                  const SizedBox(width: 6),
                ],
              ],
            ),
          ),
        ),
        const fluent.Divider(),
        Expanded(
          child: SingleChildScrollView(
            key: const ValueKey('fixture-settings-content'),
            controller: _scrollController,
            padding: const EdgeInsets.fromLTRB(24, 18, 24, 40),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (widget.state != WindowsUiFixtureState.online)
                  _FixtureStatusBanner(state: widget.state),
                _FixtureSettingsGroup(
                  key: _groupKeys['appearance'],
                  title: '外观',
                  children: [
                    _FixtureSettingRow(
                      icon: Icons.language_outlined,
                      title: '界面语言',
                      description: '选择应用显示语言',
                      value: '简体中文',
                      control: fluent.ComboBox<String>(
                        value: '简体中文',
                        items: const [
                          fluent.ComboBoxItem(
                            value: '简体中文',
                            child: Text('简体中文'),
                          ),
                          fluent.ComboBoxItem(
                            value: 'English',
                            child: Text('English'),
                          ),
                        ],
                        onChanged: (_) {},
                      ),
                    ),
                    _FixtureSettingRow(
                      icon: Icons.palette_outlined,
                      title: '主题模式',
                      description: '跟随系统或固定浅色、深色主题',
                      value: dark ? '深色' : '浅色',
                      control: fluent.ComboBox<String>(
                        value: dark ? '深色' : '浅色',
                        items: const [
                          fluent.ComboBoxItem(value: '浅色', child: Text('浅色')),
                          fluent.ComboBoxItem(value: '深色', child: Text('深色')),
                        ],
                        onChanged: (_) {},
                      ),
                    ),
                    _FixtureSettingRow(
                      icon: Icons.view_compact_outlined,
                      title: '列表密度',
                      description: '调整媒体网格和设置项的空间密度',
                      value: '紧凑',
                      control: fluent.ToggleSwitch(
                        checked: true,
                        onChanged: (_) {},
                      ),
                    ),
                  ],
                ),
                _FixtureSettingsGroup(
                  key: _groupKeys['general'],
                  title: '通用',
                  children: const [
                    _FixtureSettingRow(
                      icon: Icons.image_outlined,
                      title: '图片缓存',
                      description: '控制媒体图片质量与本地占用',
                      value: '2 GB',
                    ),
                    _FixtureSettingRow(
                      icon: Icons.privacy_tip_outlined,
                      title: '数据与隐私',
                      description: '管理诊断、凭据与本地数据',
                      value: '本机',
                    ),
                  ],
                ),
                _FixtureSettingsGroup(
                  key: _groupKeys['player'],
                  title: '播放器',
                  children: const [
                    _FixtureSettingRow(
                      icon: Icons.play_circle_outline,
                      title: '播放器内核',
                      description: 'Windows 使用 MediaKit / MPV',
                      value: 'MediaKit',
                    ),
                    _FixtureSettingRow(
                      icon: Icons.closed_caption_outlined,
                      title: '字幕与音轨',
                      description: '设置默认字幕、音轨和样式',
                      value: '自动',
                    ),
                  ],
                ),
                _FixtureSettingsGroup(
                  key: _groupKeys['experimental'],
                  title: '实验性',
                  children: const [
                    _FixtureSettingRow(
                      icon: Icons.memory_outlined,
                      title: 'MPV 高级设置',
                      description: '缓存、着色器与兼容选项',
                      value: '默认',
                    ),
                    _FixtureSettingRow(
                      icon: Icons.science_outlined,
                      title: '实验室',
                      description: '试验中的播放与界面功能',
                      value: '2 项',
                    ),
                  ],
                ),
                _FixtureSettingsGroup(
                  key: _groupKeys['about'],
                  title: '关于 CovePlayer',
                  children: const [
                    _FixtureSettingRow(
                      icon: Icons.bug_report_outlined,
                      title: '崩溃诊断',
                      description: '查看、导出和清理本地诊断报告',
                      value: '无报告',
                    ),
                    _FixtureSettingRow(
                      icon: Icons.info_outline,
                      title: '关于 CovePlayer',
                      description: '版本、开源组件与许可',
                      value: 'V0.1.1',
                    ),
                  ],
                ),
                Align(
                  alignment: Alignment.topCenter,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 1120),
                    child: SizedBox(
                      width: double.infinity,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Text(
                          'Fixture 状态：${widget.state.name}',
                          style: theme.typography.caption,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _FixtureSettingsSearchPage extends StatefulWidget {
  const _FixtureSettingsSearchPage({required this.state});

  final WindowsUiFixtureState state;

  @override
  State<_FixtureSettingsSearchPage> createState() =>
      _FixtureSettingsSearchPageState();
}

class _FixtureSettingsSearchPageState
    extends State<_FixtureSettingsSearchPage> {
  static const _settings = <String>['主题模式', '列表密度', '字幕样式', '图片缓存', '默认播放器'];
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final query = _controller.text.trim().toLowerCase();
    final settings = _settings
        .where(
          (setting) => query.isEmpty || setting.toLowerCase().contains(query),
        )
        .toList();
    return _FixtureScrollPage(
      title: '搜索设置',
      state: widget.state,
      children: [
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: CoveTextField(
            key: const ValueKey('fixture-settings-search-field'),
            controller: _controller,
            prefix: const Icon(Icons.search_rounded),
            placeholder: '主题、字幕、缓存…',
            onChanged: (_) => setState(() {}),
          ),
        ),
        const SizedBox(height: 12),
        if (settings.isEmpty)
          const _FixtureEmptyState(
            icon: Icons.search_off_rounded,
            title: '没有匹配的设置项',
            message: '尝试搜索主题、字幕、缓存或播放器。',
          )
        else
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: Column(
              children: [
                for (var index = 0; index < settings.length; index++) ...[
                  SizedBox(
                    width: double.infinity,
                    height: 36,
                    child: fluent.Button(
                      onPressed: () {},
                      child: Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: Text(settings[index]),
                      ),
                    ),
                  ),
                  if (index != settings.length - 1) const SizedBox(height: 6),
                ],
              ],
            ),
          ),
      ],
    );
  }
}
