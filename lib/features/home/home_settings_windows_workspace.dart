part of 'home_page.dart';

class _WindowsWorkspaceCategory {
  const _WindowsWorkspaceCategory({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.icon,
  });

  final String id;
  final String title;
  final String subtitle;
  final IconData icon;
}

extension _SettingsTabWindowsWorkspace on _SettingsTabState {
  static const _categories = <_WindowsWorkspaceCategory>[
    _WindowsWorkspaceCategory(
      id: 'favorites',
      title: '主页',
      subtitle: '常用设置',
      icon: Icons.home_outlined,
    ),
    _WindowsWorkspaceCategory(
      id: 'appearance',
      title: '外观与布局',
      subtitle: '主题色彩、字号与桌面排版',
      icon: Icons.palette_outlined,
    ),
    _WindowsWorkspaceCategory(
      id: 'library',
      title: '媒体库',
      subtitle: '首页展示、海报角标与缓存清理',
      icon: Icons.photo_library_outlined,
    ),
    _WindowsWorkspaceCategory(
      id: 'player',
      title: '播放器',
      subtitle: 'MDK / MPV 内核、画面与解码参数',
      icon: Icons.play_circle_outline_rounded,
    ),
    _WindowsWorkspaceCategory(
      id: 'interaction',
      title: '交互与快捷键',
      subtitle: '指针手势与桌面物理键帽快捷键',
      icon: Icons.keyboard_outlined,
    ),
    _WindowsWorkspaceCategory(
      id: 'danmaku',
      title: '弹幕与字幕',
      subtitle: '弹幕源、热力曲线与字幕样式',
      icon: Icons.comment_outlined,
    ),
    _WindowsWorkspaceCategory(
      id: 'backup',
      title: '备份与同步',
      subtitle: 'WebDAV 配置备份与播放状态同步',
      icon: Icons.cloud_sync_outlined,
    ),
    _WindowsWorkspaceCategory(
      id: 'about',
      title: '关于此应用',
      subtitle: '版本信息、日志诊断与故障排查',
      icon: Icons.info_outline_rounded,
    ),
  ];

  String _resolveWindowsWorkspaceCategoryId(String groupId) => switch (groupId) {
    'general' => 'appearance',
    'favorites' ||
    'appearance' ||
    'library' ||
    'player' ||
    'interaction' ||
    'danmaku' ||
    'backup' ||
    'about' => groupId,
    _ => 'favorites',
  };

  Widget _buildWindowsSettingsWorkspace(BuildContext context) {
    return CoveWindowsFluentTheme(
      child: Builder(
        builder: (context) {
          final fluentTheme = fluent.FluentTheme.of(context);
          final brightness = fluentTheme.brightness;
          final pageBg = CoveWindowsFluentTokens.pageBackground(brightness);
          final cardSurface = CoveWindowsFluentTokens.contentSurface(
            brightness,
          );
          final borderColor = CoveWindowsFluentTokens.cardBorderColor(
            brightness,
          );
          final selectedId = _resolveWindowsWorkspaceCategoryId(
            _selectedWindowsSettingsGroup,
          );
          final activeCategory = _categories.firstWhere(
            (cat) => cat.id == selectedId,
            orElse: () => _categories.first,
          );
          final canPop = Navigator.of(context).canPop();

          return ColoredBox(
            color: pageBg,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 4, 24, 10),
                  child: Row(
                    children: [
                      if (canPop) ...[
                        fluent.IconButton(
                          onPressed: () => Navigator.of(context).maybePop(),
                          icon: const Icon(Icons.arrow_back_rounded, size: 16),
                        ),
                        const SizedBox(width: 8),
                      ],
                      Text(
                        context.l10n.text(activeCategory.title),
                        key: const ValueKey('windows-settings-title'),
                        style: fluentTheme.typography.titleLarge?.copyWith(
                          fontSize: 22,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const Spacer(),
                      Semantics(
                        button: true,
                        label: context.l10n.text('搜索设置'),
                        child: fluent.Tooltip(
                          message: context.l10n.text('搜索设置'),
                          child: fluent.Button(
                            key: const ValueKey('windows-settings-search'),
                            onPressed: () => _showSettingsSearch(context),
                            child: Row(mainAxisSize: MainAxisSize.min, children: [
                              const Icon(Icons.search_rounded, size: 16),
                              const SizedBox(width: 8),
                              Text(context.l10n.text('搜索设置')),
                            ]),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final narrow = constraints.maxWidth < 760;
                      if (narrow) {
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            SizedBox(
                              key: const ValueKey(
                                'windows-settings-category-strip',
                              ),
                              height: 44,
                              child: ListView(
                                scrollDirection: Axis.horizontal,
                                padding: const EdgeInsets.fromLTRB(
                                  18,
                                  0,
                                  18,
                                  8,
                                ),
                                children: [
                                  for (final cat in _categories)
                                    Padding(
                                      padding: const EdgeInsetsDirectional.only(
                                        end: 6,
                                      ),
                                      child: _WindowsWorkspaceCategoryButton(
                                        key: ValueKey(
                                          'windows-settings-category-${cat.id}',
                                        ),
                                        category: cat,
                                        selected: selectedId == cat.id,
                                        compactHorizontal: true,
                                        onPressed: () =>
                                            _scrollToWindowsSettingsGroup(
                                              cat.id,
                                            ),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                            Expanded(
                              child: Scrollbar(
                                controller: _windowsSettingsScrollController,
                                child: SingleChildScrollView(
                                  key: const ValueKey(
                                    'windows-settings-content',
                                  ),
                                  controller: _windowsSettingsScrollController,
                                  padding: const EdgeInsets.fromLTRB(
                                    18,
                                    8,
                                    18,
                                    36,
                                  ),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: _buildWindowsWorkspaceBody(
                                      context,
                                      selectedId,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        );
                      }

                      final floatingCardNav = Align(
                        alignment: Alignment.topLeft,
                        child: Container(
                          key: const ValueKey(
                            'windows-settings-category-strip',
                          ),
                          width: 204,
                          margin: const EdgeInsets.fromLTRB(20, 4, 0, 20),
                          padding: const EdgeInsets.all(6),
                          decoration: BoxDecoration(
                            color: cardSurface,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: borderColor),
                          ),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              for (final cat in _categories)
                                _WindowsWorkspaceCategoryButton(
                                  key: ValueKey(
                                    'windows-settings-category-${cat.id}',
                                  ),
                                  category: cat,
                                  selected: selectedId == cat.id,
                                  onPressed: () =>
                                      _scrollToWindowsSettingsGroup(cat.id),
                                ),
                            ],
                          ),
                        ),
                      );

                      final body = Expanded(
                        child: Scrollbar(
                          controller: _windowsSettingsScrollController,
                          child: SingleChildScrollView(
                            key: const ValueKey('windows-settings-content'),
                            controller: _windowsSettingsScrollController,
                            padding: const EdgeInsets.fromLTRB(22, 4, 24, 40),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: _buildWindowsWorkspaceBody(
                                context,
                                selectedId,
                              ),
                            ),
                          ),
                        ),
                      );

                      return Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [floatingCardNav, body],
                      );
                    },
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  List<Widget> _buildWindowsWorkspaceBody(
    BuildContext context,
    String categoryId,
  ) => switch (categoryId) {
    'favorites' => [_buildWindowsFavoritesHome(context)],
    'appearance' => [
      _wrapWindowsHighlightTarget(
        context,
        _SettingsDestination.appearance,
        _buildWideDestinationContent(context, _SettingsDestination.appearance),
      ),
      const SizedBox(height: 16),
      _wrapWindowsHighlightTarget(
        context,
        _SettingsDestination.layout,
        _buildWideDestinationContent(context, _SettingsDestination.layout),
      ),
    ],
    'library' => [
      _wrapWindowsHighlightTarget(
        context,
        _SettingsDestination.library,
        _buildWideDestinationContent(context, _SettingsDestination.library),
      ),
    ],
    'player' => [
      _wrapWindowsHighlightTarget(
        context,
        _SettingsDestination.player,
        _buildWideDestinationContent(context, _SettingsDestination.player),
      ),
      const SizedBox(height: 16),
      _wrapWindowsHighlightTarget(
        context,
        _SettingsDestination.experiments,
        _buildWideDestinationContent(context, _SettingsDestination.experiments),
      ),
    ],
    'interaction' => [
      const _WindowsShortcutKeycapSection(),
      const SizedBox(height: 20),
      _wrapWindowsHighlightTarget(
        context,
        _SettingsDestination.interaction,
        _buildWideDestinationContent(
          context,
          _SettingsDestination.interaction,
        ),
      ),
    ],
    'danmaku' => [
      _wrapWindowsHighlightTarget(
        context,
        _SettingsDestination.danmaku,
        _buildWideDestinationContent(context, _SettingsDestination.danmaku),
      ),
      const SizedBox(height: 16),
      CoveSettingsSection(
        title: context.l10n.text('音频与字幕'),
        children: _trackTiles(context),
      ),
    ],
    'backup' => [
      _wrapWindowsHighlightTarget(
        context,
        _SettingsDestination.backup,
        _buildWideDestinationContent(context, _SettingsDestination.backup),
      ),
      const SizedBox(height: 16),
      _wrapWindowsHighlightTarget(
        context,
        _SettingsDestination.sync,
        _buildWideDestinationContent(context, _SettingsDestination.sync),
      ),
    ],
    'about' => [
      _wrapWindowsHighlightTarget(
        context,
        _SettingsDestination.about,
        _buildWideDestinationContent(context, _SettingsDestination.about),
      ),
    ],
    _ => [_buildWindowsFavoritesHome(context)],
  };

  Widget _buildWindowsFavoritesHome(BuildContext context) {
    final l10n = context.l10n;
    final themeLabel = switch (preferences.themeMode) {
      ThemeMode.system => l10n.text('跟随系统'),
      ThemeMode.light => l10n.text('浅色'),
      ThemeMode.dark => l10n.text('深色'),
    };
    final engineLabel = switch (preferences.playerEngine) {
      PlayerEnginePreference.automatic => l10n.text('自动'),
      PlayerEnginePreference.mdk => 'MDK',
      PlayerEnginePreference.mpv => 'MPV',
      PlayerEnginePreference.exoPlayer => 'ExoPlayer',
    };

    final cards = <Widget>[
      _WindowsFavoriteSettingCard(
        key: const ValueKey('windows-favorite-theme'),
        icon: Icons.dark_mode_outlined,
        title: l10n.text('外观模式'),
        description: l10n.text('在影院深色、浅色与系统模式间快速切换'),
        action: _FavoriteCycleButton(
          label: themeLabel,
          onPressed: () {
            final next = switch (preferences.themeMode) {
              ThemeMode.system => ThemeMode.dark,
              ThemeMode.dark => ThemeMode.light,
              ThemeMode.light => ThemeMode.system,
            };
            unawaited(preferences.setThemeMode(next));
          },
        ),
        onOpenCategory: () => _scrollToWindowsSettingsGroup('appearance'),
      ),
      _WindowsFavoriteSettingCard(
        key: const ValueKey('windows-favorite-engine'),
        icon: Icons.memory_rounded,
        title: l10n.text('播放内核'),
        description: l10n.text('选择默认桌面硬解引擎（MDK 或 MPV）'),
        action: _FavoriteCycleButton(
          label: engineLabel,
          onPressed: () {
            final next = switch (preferences.playerEngine) {
              PlayerEnginePreference.automatic => PlayerEnginePreference.mdk,
              PlayerEnginePreference.mdk => PlayerEnginePreference.mpv,
              _ => PlayerEnginePreference.automatic,
            };
            unawaited(preferences.setPlayerEngine(next));
          },
        ),
        onOpenCategory: () => _scrollToWindowsSettingsGroup('player'),
      ),
      _WindowsFavoriteSettingCard(
        key: const ValueKey('windows-favorite-autoplay'),
        icon: Icons.skip_next_rounded,
        title: l10n.text('自动连播下一集'),
        description: l10n.text('当前集播放完毕后自动无缝衔接下一集'),
        action: fluent.ToggleSwitch(
          checked: preferences.autoPlayNext,
          onChanged: preferences.setAutoPlayNext,
        ),
        onOpenCategory: () => _scrollToWindowsSettingsGroup('player'),
      ),
      _WindowsFavoriteSettingCard(
        key: const ValueKey('windows-favorite-danmaku'),
        icon: Icons.comment_outlined,
        title: l10n.text('默认开启弹幕'),
        description: l10n.text('起播时自动匹配并显示实时弹幕轨道'),
        action: fluent.ToggleSwitch(
          checked: preferences.danmakuEnabled,
          onChanged: preferences.setDanmakuEnabled,
        ),
        onOpenCategory: () => _scrollToWindowsSettingsGroup('danmaku'),
      ),
      _WindowsFavoriteSettingCard(
        key: const ValueKey('windows-favorite-spotlight'),
        icon: Icons.view_carousel_outlined,
        title: l10n.text('首页 Spotlight 推荐'),
        description: l10n.text('展示全宽影院轮播海报与右下预览岛'),
        action: fluent.ToggleSwitch(
          checked: preferences.showFeaturedCarousel,
          onChanged: preferences.setShowFeaturedCarousel,
        ),
        onOpenCategory: () => _scrollToWindowsSettingsGroup('library'),
      ),
      _WindowsFavoriteSettingCard(
        key: const ValueKey('windows-favorite-shortcuts'),
        icon: Icons.keyboard_alt_outlined,
        title: l10n.text('快捷键速查'),
        description: l10n.text('查看桌面播放控制、倍速与搜索键位映射'),
        action: fluent.Button(
          onPressed: () => _scrollToWindowsSettingsGroup('interaction'),
          child: Text(l10n.text('查看')),
        ),
        onOpenCategory: () => _scrollToWindowsSettingsGroup('interaction'),
      ),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Text(
            l10n.text('常用设置'),
            style: fluent.FluentTheme.of(context).typography.bodyStrong?.copyWith(
              fontSize: 14.5,
            ),
          ),
        ),
        LayoutBuilder(
          builder: (context, constraints) {
            final twoColumns = constraints.maxWidth >= 560;
            if (!twoColumns) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final card in cards) ...[
                    card,
                    const SizedBox(height: 12),
                  ],
                ],
              );
            }
            final cardWidth = (constraints.maxWidth - 12) / 2;
            return Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                for (final card in cards)
                  SizedBox(width: cardWidth, child: card),
              ],
            );
          },
        ),
        const SizedBox(height: 22),
        CoveSettingsSection(
          title: l10n.text('缓存与快速跳转'),
          children: [
            const _ImageCacheTile(),
            const _MediaDataCacheTile(),
            CoveSettingsTile(
              icon: Icons.bug_report_outlined,
              title: l10n.text('日志与崩溃诊断'),
              subtitle: l10n.text('前往诊断中心查看播放日志与崩溃报告'),
              onTap: () => _scrollToWindowsSettingsGroup('about'),
            ),
          ],
        ),
      ],
    );
  }
}

class _WindowsWorkspaceCategoryButton extends StatefulWidget {
  const _WindowsWorkspaceCategoryButton({
    super.key,
    required this.category,
    required this.selected,
    required this.onPressed,
    this.compactHorizontal = false,
  });

  final _WindowsWorkspaceCategory category;
  final bool selected;
  final VoidCallback onPressed;
  final bool compactHorizontal;

  @override
  State<_WindowsWorkspaceCategoryButton> createState() =>
      _WindowsWorkspaceCategoryButtonState();
}

class _WindowsWorkspaceCategoryButtonState
    extends State<_WindowsWorkspaceCategoryButton> {
  var _hovered = false;

  @override
  Widget build(BuildContext context) {
    final fluentTheme = fluent.FluentTheme.of(context);
    final brightness = fluentTheme.brightness;
    final indicator = CoveWindowsFluentTokens.selectedIndicatorColor(
      brightness,
    );
    final bg = widget.selected
        ? CoveWindowsFluentTokens.selectedPillSurface(brightness)
        : _hovered
        ? (brightness == Brightness.dark
              ? Colors.white.withValues(alpha: 0.05)
              : Colors.black.withValues(alpha: 0.04))
        : Colors.transparent;
    final fg = widget.selected
        ? fluentTheme.resources.textFillColorPrimary
        : _hovered
        ? fluentTheme.resources.textFillColorPrimary
        : fluentTheme.resources.textFillColorSecondary;

    return Semantics(
      button: true,
      selected: widget.selected,
      label: context.l10n.text(widget.category.title),
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onPressed,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 140),
            height: widget.compactHorizontal ? 32 : 35,
            margin: widget.compactHorizontal
                ? EdgeInsets.zero
                : const EdgeInsets.symmetric(vertical: 1.5),
            padding: EdgeInsets.symmetric(
              horizontal: widget.compactHorizontal ? 12 : 8,
            ),
            decoration: BoxDecoration(
              color: bg,
              borderRadius: BorderRadius.circular(
                CoveWindowsFluentTokens.controlRadius,
              ),
            ),
            child: Row(
              mainAxisSize: widget.compactHorizontal
                  ? MainAxisSize.min
                  : MainAxisSize.max,
              children: [
                if (!widget.compactHorizontal) ...[
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    curve: Curves.easeOutCubic,
                    width: 3,
                    height: widget.selected ? 16 : 0,
                    decoration: BoxDecoration(
                      color: indicator,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                  SizedBox(width: widget.selected ? 8 : 9),
                ],
                Icon(widget.category.icon, size: 16, color: fg),
                const SizedBox(width: 9),
                if (widget.compactHorizontal)
                  Text(
                    context.l10n.text(widget.category.title),
                    style: fluentTheme.typography.body?.copyWith(
                      fontSize: 13,
                      fontWeight: widget.selected
                          ? FontWeight.w600
                          : FontWeight.w400,
                      color: fg,
                    ),
                  )
                else
                  Expanded(
                    child: Text(
                      context.l10n.text(widget.category.title),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: fluentTheme.typography.body?.copyWith(
                        fontSize: 13.5,
                        fontWeight: widget.selected
                            ? FontWeight.w600
                            : FontWeight.w400,
                        color: fg,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _WindowsFavoriteSettingCard extends StatefulWidget {
  const _WindowsFavoriteSettingCard({
    super.key,
    required this.icon,
    required this.title,
    required this.description,
    required this.action,
    required this.onOpenCategory,
  });

  final IconData icon;
  final String title;
  final String description;
  final Widget action;
  final VoidCallback onOpenCategory;

  @override
  State<_WindowsFavoriteSettingCard> createState() =>
      _WindowsFavoriteSettingCardState();
}

class _WindowsFavoriteSettingCardState
    extends State<_WindowsFavoriteSettingCard> {
  var _hovered = false;

  @override
  Widget build(BuildContext context) {
    final fluentTheme = fluent.FluentTheme.of(context);
    final brightness = fluentTheme.brightness;
    final isDark = brightness == Brightness.dark;

    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 140),
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
        decoration: BoxDecoration(
          color: _hovered
              ? (isDark ? const Color(0xFF313131) : const Color(0xFFFFFFFF))
              : (isDark ? const Color(0xFF2B2B2B) : const Color(0xFFFDFDFD)),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: CoveWindowsFluentTokens.cardBorderColor(brightness),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: widget.onOpenCategory,
              child: Row(
                children: [
                  Icon(
                    widget.icon,
                    size: 17,
                    color: fluentTheme.resources.textFillColorPrimary,
                  ),
                  const SizedBox(width: 9),
                  Expanded(
                    child: Text(
                      widget.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: fluentTheme.typography.bodyStrong?.copyWith(
                        fontSize: 14,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: Text(
                    widget.description,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: fluentTheme.typography.caption?.copyWith(
                      fontSize: 12,
                      color: fluentTheme.resources.textFillColorSecondary,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                widget.action,
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _FavoriteCycleButton extends StatelessWidget {
  const _FavoriteCycleButton({required this.label, required this.onPressed});

  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => fluent.Button(
    onPressed: onPressed,
    child: Text(
      label,
      style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
    ),
  );
}

class _WindowsShortcutKeycapSection extends StatelessWidget {
  const _WindowsShortcutKeycapSection();

  List<String> _splitKeys(String keysLabel) => [
    for (final part in keysLabel.split('/'))
      if (part.trim().isNotEmpty) part.trim(),
  ];

  @override
  Widget build(BuildContext context) {
    final fluentTheme = fluent.FluentTheme.of(context);
    final brightness = fluentTheme.brightness;
    final l10n = context.l10n;
    final entries = <(String label, List<String> keys)>[
      (l10n.text('全局搜索'), const ['Ctrl', 'K']),
      for (final shortcut in playerShortcuts)
        (l10n.text(shortcut.label), _splitKeys(shortcut.keysLabel)),
    ];

    return Container(
      key: const ValueKey('windows-settings-shortcuts-keycaps'),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: CoveWindowsFluentTokens.contentSurface(brightness),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: CoveWindowsFluentTokens.subtleBorder(brightness),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.keyboard_command_key_rounded,
                size: 18,
                color: fluentTheme.accentColor.defaultBrushFor(brightness),
              ),
              const SizedBox(width: 8),
              Text(
                l10n.text('桌面快捷键映射'),
                style: fluentTheme.typography.subtitle?.copyWith(fontSize: 16),
              ),
            ],
          ),
          const SizedBox(height: 14),
          LayoutBuilder(
            builder: (context, constraints) {
              final columns = constraints.maxWidth >= 600 ? 2 : 1;
              final itemWidth = columns == 1
                  ? constraints.maxWidth
                  : (constraints.maxWidth - 20) / 2;
              return Wrap(
                spacing: 20,
                runSpacing: 10,
                children: [
                  for (final entry in entries)
                    SizedBox(
                      width: itemWidth,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                entry.$1,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: fluentTheme.typography.body?.copyWith(
                                  fontSize: 13,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Wrap(
                              spacing: 4,
                              runSpacing: 4,
                              children: [
                                for (final keyLabel in entry.$2)
                                  _KeycapChip(label: keyLabel),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

class _KeycapChip extends StatelessWidget {
  const _KeycapChip({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final brightness = Theme.of(context).brightness;
    final isDark = brightness == Brightness.dark;
    return Container(
      constraints: const BoxConstraints(minWidth: 28),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: CoveWindowsFluentTokens.keycapSurface(brightness),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(
          color: CoveWindowsFluentTokens.keycapBorder(brightness),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.55 : 0.14),
            offset: const Offset(0, 2),
            blurRadius: 0,
          ),
        ],
      ),
      child: Text(
        label,
        textAlign: TextAlign.center,
        style: TextStyle(
          fontSize: 11.5,
          fontWeight: FontWeight.w700,
          fontFamily: coveWindowsFontFamily,
          color: fluent.FluentTheme.of(context).resources.textFillColorPrimary,
        ),
      ),
    );
  }
}
