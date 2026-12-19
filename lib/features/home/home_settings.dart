part of 'home_page.dart';

class _SettingsTab extends StatefulWidget {
  const _SettingsTab({
    required this.preferences,
    required this.sessionController,
  });
  final AppPreferences preferences;
  final SessionController sessionController;

  @override
  State<_SettingsTab> createState() => _SettingsTabState();
}

class _SettingsTabState extends State<_SettingsTab> {
  static const _wideSettingsBreakpoint = 920.0;

  var _selectedDestination = _SettingsDestination.appearance;
  final _windowsDestinationKeys = <_SettingsDestination, GlobalKey>{};
  final _windowsSettingsScrollController = ScrollController();
  final _externalMpvConfigStore = WindowsExternalMpvConfigStore.shared;
  var _selectedWindowsSettingsGroup = 'favorites';
  _SettingsDestination? _highlightedWindowsDestination;
  Timer? _windowsHighlightTimer;

  AppPreferences get preferences => widget.preferences;
  SessionController get sessionController => widget.sessionController;

  @override
  void initState() {
    super.initState();
    preferences.trakt.addListener(_refreshServiceStatus);
    preferences.simkl.addListener(_refreshServiceStatus);
    if (isWindowsDesktop) {
      _externalMpvConfigStore.addListener(_onExternalMpvConfigChanged);
      unawaited(_externalMpvConfigStore.restore().catchError((_) {}));
    }
  }

  @override
  void dispose() {
    preferences.trakt.removeListener(_refreshServiceStatus);
    preferences.simkl.removeListener(_refreshServiceStatus);
    _windowsHighlightTimer?.cancel();
    if (isWindowsDesktop) {
      _externalMpvConfigStore.removeListener(_onExternalMpvConfigChanged);
    }
    _windowsSettingsScrollController.dispose();
    super.dispose();
  }

  void _onExternalMpvConfigChanged() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: preferences,
    builder: (context, _) {
      if (isWindowsDesktop) return _buildWindowsSettings(context);
      if (!DeviceLayout.isTv(context) &&
          preferences.visualStyle == AppVisualStyle.cupertino) {
        return _buildCupertinoSettings(context);
      }
      return MediaQuery.sizeOf(context).width >= _wideSettingsBreakpoint
          ? _buildWideSettings(context)
          : _buildOverview(context);
    },
  );

  Widget _buildOverview(BuildContext context) {
    return Scrollbar(
      child: ListView(
        padding: EdgeInsets.only(
          top: CoveDesign.space16,
          bottom:
              CoveDesign.space32 +
              CoveFloatingNavigationInsets.bottomOf(context),
        ),
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: CoveDesign.space16),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    context.l10n.text('设置'),
                    style: Theme.of(context).textTheme.titleLarge
                        ?.copyWith(fontWeight: FontWeight.w700),
                  ),
                ),
                IconButton(
                  tooltip: context.l10n.text('搜索设置'),
                  icon: const Icon(Icons.search_rounded),
                  onPressed: () => _showSettingsSearch(context),
                ),
              ],
            ),
          ),
          const SizedBox(height: CoveDesign.space12),
          _CenteredSettingsContent(
            children: [
              CoveSettingsSection(
                title: context.l10n.text('通用'),
                children: [
                  CoveSettingsTile(
                    icon: Icons.palette_outlined,
                    title: context.l10n.text('主题'),
                    onTap: () => _openDestination(
                      context,
                      _SettingsDestination.appearance,
                    ),
                  ),
                  CoveSettingsTile(
                    icon: Icons.format_size_outlined,
                    title: context.l10n.text('显示与布局'),
                    onTap: () =>
                        _openDestination(context, _SettingsDestination.layout),
                  ),
                  CoveSettingsChoiceTile<AppLocalePreference>(
                    icon: Icons.language_outlined,
                    title: context.l10n.text('语言'),
                    value: preferences.appLocalePreference,
                    choices: [
                      for (final value in AppLocalePreference.values)
                        CoveSettingsChoice(
                          value: value,
                          label: context.l10n.localeLabel(value),
                        ),
                    ],
                    onSelected: preferences.setAppLocalePreference,
                  ),
                  CoveSettingsTile(
                    icon: Icons.photo_library_outlined,
                    title: context.l10n.text('媒体库'),
                    onTap: () =>
                        _openDestination(context, _SettingsDestination.library),
                  ),
                  CoveSettingsTile(
                    icon: Icons.backup_outlined,
                    title: context.l10n.text('备份与恢复'),
                    onTap: () =>
                        _openDestination(context, _SettingsDestination.backup),
                  ),
                  CoveSettingsTile(
                    icon: Icons.sync_alt_outlined,
                    title: context.l10n.text('同步'),
                    onTap: () =>
                        _openDestination(context, _SettingsDestination.sync),
                  ),
                ],
              ),
              CoveSettingsSection(
                title: context.l10n.text('播放器'),
                children: [
                  CoveSettingsTile(
                    icon: Icons.touch_app_outlined,
                    title: context.l10n.text('交互'),
                    onTap: () => _openDestination(
                      context,
                      _SettingsDestination.interaction,
                    ),
                  ),
                  CoveSettingsTile(
                    icon: Icons.play_circle_outline,
                    title: context.l10n.text('播放器'),
                    onTap: () => _openPlayerDirectory(context),
                  ),
                  CoveSettingsTile(
                    icon: Icons.comment_outlined,
                    title: context.l10n.text('弹幕'),
                    onTap: () =>
                        _openDestination(context, _SettingsDestination.danmaku),
                  ),
                  CoveSettingsTile(
                    icon: Icons.science_outlined,
                    title: context.l10n.text('实验性'),
                    onTap: () => _openDestination(
                      context,
                      _SettingsDestination.experiments,
                    ),
                  ),
                ],
              ),
              CoveSettingsSection(
                title: context.l10n.text('关于'),
                children: [
                  CoveSettingsTile(
                    icon: Icons.info_outline,
                    title: context.l10n.text('关于'),
                    onTap: () =>
                        _openDestination(context, _SettingsDestination.about),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildWideSettings(BuildContext context, {bool showHeader = true}) {
    final scheme = Theme.of(context).colorScheme;
    final content = Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          width: 332,
          child: ColoredBox(
            color: scheme.surfaceContainerLow.withValues(alpha: .42),
            child: Scrollbar(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 22, 12, 32),
                children: [
                  if (showHeader)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(8, 0, 4, 14),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              context.l10n.text('设置'),
                              style: Theme.of(context).textTheme.headlineSmall
                                  ?.copyWith(fontWeight: FontWeight.w800),
                            ),
                          ),
                          IconButton(
                            onPressed: () => _showSettingsSearch(context),
                            icon: const Icon(Icons.search_rounded),
                            tooltip: context.l10n.text('搜索设置'),
                          ),
                        ],
                      ),
                    ),
                  for (final destination in _wideSettingsDestinations)
                    if (!(isWindowsDesktop &&
                        destination == _SettingsDestination.data)) ...[
                      if (_isFirstInGroup(destination))
                        Padding(
                          padding: const EdgeInsets.fromLTRB(8, 14, 8, 4),
                          child: Text(
                            context.l10n.text(_settingsGroupLabel(destination)),
                            style: Theme.of(context).textTheme.labelMedium
                                ?.copyWith(color: scheme.onSurfaceVariant),
                          ),
                        ),
                      _SettingsMasterItem(
                        destination: destination,
                        selected: destination == _selectedDestination,
                        onTap: () => _openDestination(context, destination),
                      ),
                    ],
                ],
              ),
            ),
          ),
        ),
        VerticalDivider(
          width: 1,
          thickness: 1,
          color: scheme.outlineVariant.withValues(alpha: .7),
        ),
        Expanded(
          child: Scrollbar(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 22, 20, 40),
              children: [
                Text(
                  context.l10n.text(
                    _settingsDestinationTitle(_selectedDestination),
                  ),
                  style: Theme.of(context).textTheme.headlineSmall
                      ?.copyWith(fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 24),
                CoveSettingsIconScope.materialDetail(
                  context: context,
                  child: _buildWideDestinationContent(
                    context,
                    _selectedDestination,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
    return coveTvFocusGroup(
      context,
      content,
      groupId: 'settings-master',
      initialFocusId: _selectedDestination.name,
    );
  }

  Widget _buildWindowsSettings(BuildContext context) =>
      _buildWindowsSettingsWorkspace(context);

  void _flashWindowsDestination(_SettingsDestination destination) {
    _windowsHighlightTimer?.cancel();
    setState(() => _highlightedWindowsDestination = destination);
    _windowsHighlightTimer = Timer(const Duration(milliseconds: 1800), () {
      if (mounted && _highlightedWindowsDestination == destination) {
        setState(() => _highlightedWindowsDestination = null);
      }
    });
  }

  Widget _wrapWindowsHighlightTarget(
    BuildContext context,
    _SettingsDestination destination,
    Widget child,
  ) {
    final highlighted = _highlightedWindowsDestination == destination;
    final accent = fluent.FluentTheme.of(context).accentColor;
    return AnimatedContainer(
      key: _windowsDestinationKeys.putIfAbsent(destination, GlobalKey.new),
      duration: const Duration(milliseconds: 240),
      curve: Curves.easeOutCubic,
      decoration: BoxDecoration(
        color: highlighted
            ? accent.withValues(alpha: 0.09)
            : Colors.transparent,
        borderRadius: BorderRadius.circular(
          CoveWindowsFluentTokens.sectionRadius,
        ),
        border: highlighted
            ? Border.all(color: accent.withValues(alpha: 0.65), width: 1.5)
            : null,
      ),
      child: child,
    );
  }

  void _scrollToWindowsSettingsGroup(String groupId) {
    if (!mounted) return;
    final resolved = _resolveWindowsWorkspaceCategoryId(groupId);
    setState(() => _selectedWindowsSettingsGroup = resolved);
    if (_windowsSettingsScrollController.hasClients) {
      _windowsSettingsScrollController.jumpTo(0);
    }
  }

  Widget _buildWideDestinationContent(
    BuildContext context,
    _SettingsDestination destination,
  ) => switch (destination) {
    _SettingsDestination.appearance => AppearanceSettingsContent(
      preferences: preferences,
    ),
    _SettingsDestination.layout => DisplayPreferencesContent(
      preferences: preferences,
    ),
    _SettingsDestination.library => Column(
      children: _mediaLibrarySections(context),
    ),
    _SettingsDestination.player => Column(
      children: _playerDirectorySections(context),
    ),
    _SettingsDestination.playback => CoveSettingsSection(
      title: context.l10n.text('播放行为'),
      children: [
        ..._playbackBehaviorTiles(context),
      ],
    ),
    _SettingsDestination.picture => CoveSettingsSection(
      title: context.l10n.text('画面与方向'),
      children: _pictureTiles(context),
    ),
    _SettingsDestination.interaction => CoveSettingsSection(
      title: context.l10n.text('交互'),
      children: _interactionTiles(context),
    ),
    _SettingsDestination.tracks => CoveSettingsSection(
      title: context.l10n.text('音频与字幕'),
      children: _trackTiles(context),
    ),
    _SettingsDestination.danmaku => DanmakuSettingsContent(
      preferences: preferences,
    ),
    _SettingsDestination.streaming => CoveSettingsSection(
      title: context.l10n.text('网络与缓冲'),
      children: _networkTiles(context),
    ),
    _SettingsDestination.mpv => CoveSettingsSection(
      title: 'MPV 设置',
      children: _mpvTiles(context),
    ),
    _SettingsDestination.exoPlayer => CoveSettingsSection(
      title: 'ExoPlayer 设置',
      children: _exoPlayerTiles(context),
    ),
    _SettingsDestination.experiments => CoveSettingsSection(
      title: context.l10n.text('实验性'),
      children: _experimentTiles(context),
    ),
    _SettingsDestination.data => CoveSettingsSection(
      title: context.l10n.text('数据与隐私'),
      children: _dataTiles(context),
    ),
    _SettingsDestination.backup => CoveSettingsSection(
      title: context.l10n.text('备份与恢复'),
      children: _backupTiles(context),
    ),
    _SettingsDestination.sync => CoveSettingsSection(
      title: context.l10n.text('第三方服务与同步'),
      children: _syncTiles(context),
    ),
    _SettingsDestination.lanRemote => const LanRemoteSettingsContent(),
    _SettingsDestination.about => CoveSettingsSection(
      title: context.l10n.text('关于'),
      children: [..._aboutTiles(context), ..._diagnosticsTiles(context)],
    ),
    _SettingsDestination.diagnostics => CoveSettingsSection(
      title: context.l10n.text('诊断中心'),
      children: _diagnosticsTiles(context),
    ),
  };

  String _windowsSettingsGroupId(_SettingsDestination destination) =>
      switch (destination) {
        _SettingsDestination.appearance ||
        _SettingsDestination.layout => 'appearance',
        _SettingsDestination.library ||
        _SettingsDestination.data => 'library',
        _SettingsDestination.backup ||
        _SettingsDestination.sync ||
        _SettingsDestination.lanRemote => 'backup',
        _SettingsDestination.interaction => 'interaction',
        _SettingsDestination.danmaku || _SettingsDestination.tracks => 'danmaku',
        _SettingsDestination.player ||
        _SettingsDestination.playback ||
        _SettingsDestination.picture ||
        _SettingsDestination.streaming ||
        _SettingsDestination.mpv ||
        _SettingsDestination.exoPlayer ||
        _SettingsDestination.experiments => 'player',
        _SettingsDestination.diagnostics ||
        _SettingsDestination.about => 'about',
      };

  _SettingsDestination _windowsScrollTargetFor(
    _SettingsDestination destination,
  ) => switch (destination) {
    _SettingsDestination.playback => _SettingsDestination.player,
    _SettingsDestination.tracks => _SettingsDestination.danmaku,
    _SettingsDestination.diagnostics => _SettingsDestination.about,
    _ => destination,
  };

  bool _isWindowsInlineDestination(_SettingsDestination destination) =>
      switch (destination) {
        _SettingsDestination.appearance ||
        _SettingsDestination.layout ||
        _SettingsDestination.library ||
        _SettingsDestination.backup ||
        _SettingsDestination.sync ||
        _SettingsDestination.interaction ||
        _SettingsDestination.player ||
        _SettingsDestination.playback ||
        _SettingsDestination.danmaku ||
        _SettingsDestination.tracks ||
        _SettingsDestination.experiments ||
        _SettingsDestination.about ||
        _SettingsDestination.diagnostics => true,
        _SettingsDestination.picture ||
        _SettingsDestination.streaming ||
        _SettingsDestination.mpv ||
        _SettingsDestination.exoPlayer ||
        _SettingsDestination.data ||
        _SettingsDestination.lanRemote => false,
      };

  void _openDestination(
    BuildContext context,
    _SettingsDestination destination, {
    bool fromSearch = false,
  }) {
    if (isWindowsDesktop &&
        (_isWindowsInlineDestination(destination) || fromSearch)) {
      final groupId = _windowsSettingsGroupId(destination);
      final scrollTarget = _windowsScrollTargetFor(destination);
      setState(() {
        _selectedDestination = destination;
        _selectedWindowsSettingsGroup = groupId;
      });
      _flashWindowsDestination(scrollTarget);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final target = _windowsDestinationKeys[scrollTarget]?.currentContext;
        if (target != null) {
          Scrollable.ensureVisible(
            target,
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            alignment: 0.12,
          );
        }
      });
      if (_isWindowsInlineDestination(destination)) return;
    }
    if (!isWindowsDesktop &&
        MediaQuery.sizeOf(context).width >= _wideSettingsBreakpoint &&
        preferences.visualStyle != AppVisualStyle.cupertino) {
      setState(() => _selectedDestination = destination);
      return;
    }
    switch (destination) {
      case _SettingsDestination.appearance:
        Navigator.of(context).push(
          CoveRoute<void>(
            preference: preferences.motionPreference,
            pageTransition: preferences.pageTransition,
            builder: (_) => AppearanceSettingsPage(preferences: preferences),
          ),
        );
        break;
      case _SettingsDestination.layout:
        Navigator.of(context).push(
          CoveRoute<void>(
            preference: preferences.motionPreference,
            pageTransition: preferences.pageTransition,
            builder: (_) => DisplayPreferencesPage(preferences: preferences),
          ),
        );
        break;
      case _SettingsDestination.library:
        _openMediaLibrarySettings(context);
        break;
      case _SettingsDestination.player:
        _openPlayerDirectory(context);
        break;
      case _SettingsDestination.playback:
        _openDetail(
          context,
          title: context.l10n.text(_settingsDestinationTitle(destination)),
          tiles: (context) => [
            ..._playbackBehaviorTiles(context),
          ],
        );
        break;
      case _SettingsDestination.picture:
        _openDetail(
          context,
          title: context.l10n.text('画面与方向'),
          tiles: _pictureTiles,
        );
        break;
      case _SettingsDestination.interaction:
        _openDetail(
          context,
          title: context.l10n.text('交互'),
          tiles: _interactionTiles,
        );
        break;
      case _SettingsDestination.tracks:
        _openDetail(
          context,
          title: context.l10n.text('音频与字幕'),
          tiles: _trackTiles,
        );
        break;
      case _SettingsDestination.danmaku:
        Navigator.of(context).push(
          CoveRoute<void>(
            preference: preferences.motionPreference,
            pageTransition: preferences.pageTransition,
            builder: (_) => DanmakuSettingsPage(preferences: preferences),
          ),
        );
        break;
      case _SettingsDestination.streaming:
        _openDetail(
          context,
          title: context.l10n.text('网络与缓冲'),
          tiles: _networkTiles,
        );
        break;
      case _SettingsDestination.mpv:
        _openDetail(context, title: 'MPV 设置', tiles: _mpvTiles);
        break;
      case _SettingsDestination.exoPlayer:
        _openDetail(context, title: 'ExoPlayer 设置', tiles: _exoPlayerTiles);
        break;
      case _SettingsDestination.experiments:
        _openDetail(
          context,
          title: context.l10n.text('实验性'),
          tiles: _experimentTiles,
        );
        break;
      case _SettingsDestination.data:
        _openDetail(
          context,
          title: context.l10n.text('数据与隐私'),
          tiles: _dataTiles,
        );
        break;
      case _SettingsDestination.backup:
        Navigator.of(context).push(
          CoveRoute<void>(
            preference: preferences.motionPreference,
            pageTransition: preferences.pageTransition,
            builder: (_) => WebDavBackupPage(
              preferences: preferences,
              sessionController: sessionController,
            ),
          ),
        );
        break;
      case _SettingsDestination.sync:
        _openDetail(context, title: context.l10n.text('同步'), tiles: _syncTiles);
        break;
      case _SettingsDestination.lanRemote:
        Navigator.of(context).push(
          CoveRoute<void>(
            preference: preferences.motionPreference,
            pageTransition: preferences.pageTransition,
            builder: (_) => const LanRemotePage(),
          ),
        );
        break;
      case _SettingsDestination.about:
        Navigator.of(context).push(
          CoveRoute<void>(
            preference: preferences.motionPreference,
            pageTransition: preferences.pageTransition,
            builder: (_) => AboutPage(
              preferences: preferences,
              sessionController: sessionController,
            ),
          ),
        );
        break;
      case _SettingsDestination.diagnostics:
        Navigator.of(context).push(
          CoveRoute<void>(
            preference: preferences.motionPreference,
            pageTransition: preferences.pageTransition,
            builder: (_) =>
                DiagnosticsCenterPage(sessionController: sessionController),
          ),
        );
        break;
    }
  }

  Future<void> _showSettingsSearch(BuildContext context) async {
    final setting = await showCoveDialog<_SettingsSearchEntry>(
      context,
      builder: (_) => const _SettingsSearchDialog(),
    );
    if (!context.mounted || setting == null) return;
    final cupertino = !DeviceLayout.isTv(context) &&
        preferences.visualStyle == AppVisualStyle.cupertino;
    if (cupertino) {
      switch (setting.id) {
        case 'http2':
        case 'impeller':
        case 'cupertino-bottom-bar':
        case 'auto-open-last-library':
        case 'ignore-invalid-certificates':
          _openCupertinoGeneralSettings(context);
          return;
        case 'media-data-cache':
        case 'image-cache-limit':
        case 'clear-image-cache':
          _openCupertinoCacheSettings(context);
          return;
        case 'carousel-exclusion':
        case 'search-history':
        case 'search-technical-tags':
        case 'image-quality':
          _openCupertinoDisplaySettings(context);
          return;
        case 'audio-language':
          _openCupertinoAudioSettings(context);
          return;
      }
      switch (setting.destination) {
        case _SettingsDestination.layout:
          _openCupertinoDisplaySettings(context);
          return;
        case _SettingsDestination.player:
        case _SettingsDestination.playback:
        case _SettingsDestination.picture:
        case _SettingsDestination.interaction:
          _openCupertinoPlaybackSettings(context);
          return;
        case _SettingsDestination.tracks:
          _openCupertinoSubtitleSettings(context);
          return;
        case _SettingsDestination.streaming:
          _openCupertinoGeneralSettings(context);
          return;
        case _SettingsDestination.data:
          _openCupertinoDownloadSettings(context);
          return;
        default:
          break;
      }
    }
    _openDestination(context, setting.destination, fromSearch: true);
  }

  void _openDetail(
    BuildContext context, {
    required String title,
    required List<Widget> Function(BuildContext) tiles,
  }) {
    Navigator.of(context).push(
      CoveRoute<void>(
        preference: preferences.motionPreference,
        pageTransition: preferences.pageTransition,
        builder: (detailContext) => AnimatedBuilder(
          animation: preferences,
          builder: (_, _) =>
              _SettingsDetailPage(title: title, tiles: tiles(detailContext)),
        ),
      ),
    );
  }

  void _openPlayerDirectory(BuildContext context) {
    Navigator.of(context).push(
      CoveRoute<void>(
        preference: preferences.motionPreference,
        pageTransition: preferences.pageTransition,
        builder: (directoryContext) => AnimatedBuilder(
          animation: preferences,
          builder: (_, _) => CoveSettingsPage(
            title: directoryContext.l10n.text('播放器'),
            children: [
              for (final section in _playerDirectorySections(directoryContext))
                _settingsSectionForPlatform(directoryContext, section),
            ],
          ),
        ),
      ),
    );
  }

  void _openMediaLibrarySettings(BuildContext context) {
    Navigator.of(context).push(
      CoveRoute<void>(
        preference: preferences.motionPreference,
        pageTransition: preferences.pageTransition,
        builder: (settingsContext) => AnimatedBuilder(
          animation: preferences,
          builder: (_, _) => CoveSettingsPage(
            title: settingsContext.l10n.text('媒体库'),
            children: [
              for (final section in _mediaLibrarySections(settingsContext))
                _settingsSectionForPlatform(settingsContext, section),
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _mediaLibrarySections(BuildContext context) => [
    CoveSettingsSection(
      children: [
        CoveSettingsSwitchTile(
          icon: Icons.history_rounded,
          title: context.l10n.text('启动时自动打开上次的服务器首页'),
          value: preferences.autoOpenLastLibraryOnStartup,
          onChanged: preferences.setAutoOpenLastLibraryOnStartup,
        ),
        ..._libraryDisplayTiles(context),
        ..._mediaDisplayTiles(context),
        ..._mediaDataCacheTiles(context),
        if (!isWindowsDesktop) ..._dataTiles(context),
      ],
    ),
  ];

  List<Widget> _libraryDisplayTiles(BuildContext context) => [
    CoveSettingsSwitchTile(
      icon: Icons.view_carousel_outlined,
      title: context.l10n.text('首页轮播图'),
      value: preferences.showFeaturedCarousel,
      onChanged: preferences.setShowFeaturedCarousel,
    ),
    CoveSettingsTile(
      icon: Icons.filter_alt_outlined,
      title: context.l10n.text('轮播排除类型与分级'),
      subtitle: preferences.carouselExclusionRules.isEmpty
          ? context.l10n.text('未排除服务器媒体')
          : context.l10n.text('仅作用于服务器媒体轮播'),
      onTap: () => _editCarouselExclusionRules(context),
    ),
    CoveSettingsSwitchTile(
      icon: Icons.live_tv_outlined,
      title: context.l10n.text('显示未观看集数角标'),
      value: preferences.showSeriesEpisodeCounts,
      onChanged: preferences.setShowSeriesEpisodeCounts,
    ),
    CoveSettingsSwitchTile(
      icon: Icons.star_outline_rounded,
      title: context.l10n.text('显示评分角标'),
      value: preferences.showPosterRatings,
      onChanged: preferences.setShowPosterRatings,
    ),
    CoveSettingsSwitchTile(
      icon: Icons.photo_library_outlined,
      title: context.l10n.text('详情页艺术图'),
      value: preferences.showDetailArtwork,
      onChanged: preferences.setShowDetailArtwork,
    ),
    CoveSettingsSwitchTile(
      icon: Icons.manage_search_outlined,
      title: context.l10n.text('保存搜索历史'),
      value: preferences.searchHistoryEnabled,
      onChanged: preferences.setSearchHistoryEnabled,
    ),
    CoveSettingsSwitchTile(
      icon: Icons.video_settings_outlined,
      title: context.l10n.text('搜索结果显示媒体技术标签'),
      value: preferences.showSearchTechnicalTags,
      onChanged: preferences.setShowSearchTechnicalTags,
    ),
    CoveSettingsChoiceTile<int>(
      icon: Icons.view_stream_outlined,
      title: context.l10n.text('聚合页最大行数'),
      value: preferences.aggregateMaxRows,
      choices: [
        CoveSettingsChoice(value: 0, label: context.l10n.text('不限制')),
        for (final value in const [1, 2, 3, 5])
          CoveSettingsChoice(
            value: value,
            label: context.l10n.format('{count} 行', {'count': value}),
          ),
      ],
      onSelected: preferences.setAggregateMaxRows,
    ),
    CoveSettingsChoiceTile<PosterSize>(
      icon: Icons.photo_size_select_large_outlined,
      title: context.l10n.text('海报大小'),
      value: preferences.posterSize,
      choices: [
        for (final value in PosterSize.values)
          CoveSettingsChoice(
            value: value,
            label: context.l10n.text(switch (value) {
              PosterSize.small => '小',
              PosterSize.standard => '标准',
              PosterSize.large => '大',
            }),
          ),
      ],
      onSelected: preferences.setPosterSize,
    ),
    CoveSettingsChoiceTile<ListDensity>(
      icon: Icons.density_medium_outlined,
      title: context.l10n.text('列表密度'),
      value: preferences.listDensity,
      choices: [
        for (final value in ListDensity.values)
          CoveSettingsChoice(
            value: value,
            label: context.l10n.text(switch (value) {
              ListDensity.compact => '紧凑',
              ListDensity.standard => '标准',
              ListDensity.comfortable => '宽松',
            }),
          ),
      ],
      onSelected: preferences.setListDensity,
    ),
  ];

  List<Widget> _mediaDisplayTiles(BuildContext context) => [
    ..._imageDisplayTiles(context),
    ..._imageCacheTiles(context),
  ];

  List<Widget> _imageDisplayTiles(BuildContext context) => [
    CoveSettingsChoiceTile<ImageQuality>(
      icon: Icons.high_quality_outlined,
      title: context.l10n.text('图片质量'),
      value: preferences.imageQuality,
      choices: [
        CoveSettingsChoice(
          value: ImageQuality.dataSaver,
          label: context.l10n.text('节省流量'),
        ),
        CoveSettingsChoice(
          value: ImageQuality.standard,
          label: context.l10n.text('标准'),
        ),
        CoveSettingsChoice(
          value: ImageQuality.high,
          label: context.l10n.text('高质量'),
        ),
      ],
      onSelected: preferences.setImageQuality,
    ),
  ];

  List<Widget> _imageCacheTiles(BuildContext context) => [
    CoveSettingsChoiceTile<ImageCacheLimit>(
      icon: Icons.storage_outlined,
      title: context.l10n.text('图片缓存上限'),
      value: preferences.imageCacheLimit,
      choices: [
        CoveSettingsChoice(value: ImageCacheLimit.mb128, label: '128 MB'),
        CoveSettingsChoice(value: ImageCacheLimit.mb256, label: '256 MB'),
        CoveSettingsChoice(value: ImageCacheLimit.mb512, label: '512 MB'),
        CoveSettingsChoice(value: ImageCacheLimit.gb1, label: '1 GB'),
      ],
      onSelected: preferences.setImageCacheLimit,
    ),
    CoveSettingsChoiceTile<CacheExpiry>(
      icon: Icons.event_repeat_outlined,
      title: context.l10n.text('图片缓存有效期'),
      value: preferences.imageCacheExpiry,
      choices: _cacheExpiryChoices(context),
      onSelected: preferences.setImageCacheExpiry,
    ),
    const _ImageCacheTile(),
  ];

  List<Widget> _mediaDataCacheTiles(BuildContext context) => [
    CoveSettingsSwitchTile(
      icon: Icons.dns_outlined,
      title: context.l10n.text('媒体数据缓存'),
      subtitle: context.l10n.text('缓存首页、媒体库和详情数据以加快再次打开速度'),
      value: preferences.mediaDataCacheEnabled,
      onChanged: preferences.setMediaDataCacheEnabled,
    ),
    CoveSettingsChoiceTile<CacheExpiry>(
      icon: Icons.event_repeat_outlined,
      title: context.l10n.text('数据缓存有效期'),
      value: preferences.mediaDataCacheExpiry,
      choices: _cacheExpiryChoices(context),
      onSelected: preferences.setMediaDataCacheExpiry,
    ),
    const _MediaDataCacheTile(),
  ];

  List<CoveSettingsChoice<CacheExpiry>> _cacheExpiryChoices(
    BuildContext context,
  ) => [
    CoveSettingsChoice(
      value: CacheExpiry.days7,
      label: context.l10n.text('7 天'),
    ),
    CoveSettingsChoice(
      value: CacheExpiry.days30,
      label: context.l10n.text('30 天'),
    ),
    CoveSettingsChoice(
      value: CacheExpiry.days90,
      label: context.l10n.text('90 天'),
    ),
    CoveSettingsChoice(
      value: CacheExpiry.never,
      label: context.l10n.text('永不过期'),
    ),
  ];

  List<Widget> _playbackBehaviorTiles(BuildContext context) => [
    CoveSettingsSwitchTile(
      icon: Icons.video_file_outlined,
      title: context.l10n.text('记住视频源'),
      value: preferences.rememberVideoSource,
      onChanged: preferences.setRememberVideoSource,
    ),
    CoveSettingsSwitchTile(
      icon: Icons.high_quality_outlined,
      title: context.l10n.text('记住视频画质'),
      subtitle: context.l10n.text('记住手动选择的码率上限；自动跟随网络上限'),
      value: preferences.rememberVideoQuality,
      onChanged: preferences.setRememberVideoQuality,
    ),
    CoveSettingsSwitchTile(
      icon: Icons.skip_next_outlined,
      title: context.l10n.text('自动连播'),
      subtitle: context.l10n.text('当前集播放完成后自动播放下一集'),
      value: preferences.autoPlayNext,
      onChanged: preferences.setAutoPlayNext,
    ),
    CoveSettingsChoiceTile<SegmentSkipPolicy>(
      icon: Icons.skip_next_outlined,
      title: context.l10n.text('片头策略'),
      description: context.l10n.text('对服务器片段或匹配章节名称的片头生效'),
      value: preferences.introSkipPolicy,
      choices: _segmentSkipPolicyChoices(context),
      onSelected: preferences.setIntroSkipPolicy,
    ),
    CoveSettingsChoiceTile<SegmentSkipPolicy>(
      icon: Icons.skip_previous_outlined,
      title: context.l10n.text('片尾策略'),
      description: context.l10n.text('对服务器片段或匹配章节名称的片尾生效'),
      value: preferences.outroSkipPolicy,
      choices: _segmentSkipPolicyChoices(context),
      onSelected: preferences.setOutroSkipPolicy,
    ),
    CoveSettingsChoiceTile<double>(
      icon: Icons.speed_outlined,
      title: context.l10n.text('默认倍速'),
      value: preferences.defaultSpeed,
      choices: _speedChoices(),
      onSelected: preferences.setDefaultSpeed,
    ),
    CoveSettingsChoiceTile<SpeedCarryMode>(
      icon: Icons.repeat_outlined,
      title: context.l10n.text('倍速传递'),
      value: preferences.playerUiPreferences.speedCarryMode,
      choices: [
        CoveSettingsChoice(
          value: SpeedCarryMode.currentItem,
          label: context.l10n.text('每集重置'),
        ),
        CoveSettingsChoice(
          value: SpeedCarryMode.queue,
          label: context.l10n.text('本次播放队列'),
        ),
        CoveSettingsChoice(
          value: SpeedCarryMode.always,
          label: context.l10n.text('始终记住'),
        ),
      ],
      onSelected: (value) => preferences.setPlayerUiPreferences(
        preferences.playerUiPreferences.copyWith(speedCarryMode: value),
      ),
    ),
    CoveSettingsChoiceTile<PlaybackVersionPreference>(
      icon: Icons.video_settings_outlined,
      title: context.l10n.text('首选版本'),
      value: preferences.playbackVersionPreference,
      choices: _playbackVersionPreferenceChoices(context),
      onSelected: preferences.setPlaybackVersionPreference,
    ),
    CoveSettingsChoiceTile<LivePlaybackPreference>(
      icon: Icons.live_tv_outlined,
      title: context.l10n.text('直播播放策略'),
      value: preferences.livePlaybackPreference,
      choices: [
        CoveSettingsChoice(
          value: LivePlaybackPreference.automatic,
          label: context.l10n.text('自动协商'),
        ),
        CoveSettingsChoice(
          value: LivePlaybackPreference.preferDirect,
          label: context.l10n.text('优先直链'),
        ),
        CoveSettingsChoice(
          value: LivePlaybackPreference.preferTranscode,
          label: context.l10n.text('优先转码'),
        ),
      ],
      onSelected: preferences.setLivePlaybackPreference,
    ),
  ];

  List<CoveSettingsChoice<PlaybackVersionPreference>>
  _playbackVersionPreferenceChoices(BuildContext context) => [
    CoveSettingsChoice(
      value: PlaybackVersionPreference.automatic,
      label: context.l10n.text('自动推荐'),
    ),
    CoveSettingsChoice(
      value: PlaybackVersionPreference.highestQuality,
      label: context.l10n.text('优先最高质量'),
    ),
    CoveSettingsChoice(
      value: PlaybackVersionPreference.directPlay,
      label: context.l10n.text('优先直放'),
    ),
    CoveSettingsChoice(
      value: PlaybackVersionPreference.serverOrder,
      label: context.l10n.text('保持服务器顺序'),
    ),
  ];

  List<Widget> _pictureTiles(BuildContext context) => [
    CoveSettingsChoiceTile<String>(
      icon: Icons.aspect_ratio_outlined,
      title: context.l10n.text('默认画面缩放'),
      value: preferences.defaultResizeMode,
      choices: _resizeModeChoices(context),
      onSelected: preferences.setDefaultResizeMode,
    ),
    if (!isWindowsDesktop)
      CoveSettingsTile(
        icon: Icons.screen_rotation_outlined,
        title: context.l10n.text('默认方向'),
        subtitle: context.l10n.text(
          _defaultOrientationLabel(preferences.defaultOrientation),
        ),
        onTap: () => _showDefaultOrientationPicker(context, preferences),
      ),
    CoveSettingsTile(
      icon: Icons.restart_alt_outlined,
      title: context.l10n.text('重置媒体显示记忆'),
      subtitle: context.l10n.text(
        '清除所有媒体的画面缩放、画面比例和亮度记忆；保留字幕、音频和弹幕设置。',
      ),
      onTap: preferences.resetAllMediaDisplayPreferences,
    ),
  ];

  List<Widget> _interactionTiles(BuildContext context) {
    final ui = preferences.playerUiPreferences;
    return [
      if (!isWindowsDesktop)
        CoveSettingsSwitchTile(
          icon: Icons.picture_in_picture_alt_outlined,
          title: context.l10n.text('离开应用时自动进入画中画'),
          value: preferences.autoPictureInPicture,
          onChanged: preferences.setAutoPictureInPicture,
        ),
      CoveSettingsChoiceTile<BackgroundPlaybackBehavior>(
        icon: Icons.home_outlined,
        title: context.l10n.text('返回桌面时'),
        value: preferences.backgroundPlaybackBehavior,
        choices: [
          CoveSettingsChoice(
            value: BackgroundPlaybackBehavior.pause,
            label: context.l10n.text('暂停播放'),
          ),
          CoveSettingsChoice(
            value: BackgroundPlaybackBehavior.continuePlayback,
            label: context.l10n.text('继续播放'),
          ),
        ],
        onSelected: preferences.setBackgroundPlaybackBehavior,
      ),
      CoveSettingsSwitchTile(
        icon: Icons.touch_app_outlined,
        title: context.l10n.text('中心双击播放/暂停'),
        subtitle: context.l10n.text('双击画面中心切换播放状态'),
        value: preferences.centerDoubleTapEnabled,
        onChanged: preferences.setCenterDoubleTapEnabled,
      ),
      CoveSettingsSwitchTile(
        icon: Icons.fast_forward_outlined,
        title: context.l10n.text('两侧双击定位'),
        subtitle: context.l10n.text('双击画面左右两侧快进或快退'),
        value: preferences.sideDoubleTapSeekEnabled,
        onChanged: preferences.setSideDoubleTapSeekEnabled,
      ),
      CoveSettingsSwitchTile(
        icon: Icons.swipe_outlined,
        title: context.l10n.text('横向进度手势'),
        subtitle: context.l10n.text('横向拖动预览并定位进度'),
        value: preferences.horizontalSeekGestureEnabled,
        onChanged: preferences.setHorizontalSeekGestureEnabled,
      ),
      if (!isWindowsDesktop) ...[
        CoveSettingsSwitchTile(
          icon: Icons.brightness_6_outlined,
          title: context.l10n.text('亮度手势'),
          subtitle: context.l10n.text('画面左侧上下滑动调整亮度'),
          value: preferences.brightnessGestureEnabled,
          onChanged: preferences.setBrightnessGestureEnabled,
        ),
        CoveSettingsSwitchTile(
          icon: Icons.volume_up_outlined,
          title: context.l10n.text('音量手势'),
          subtitle: context.l10n.text('画面右侧上下滑动调整音量'),
          value: preferences.volumeGestureEnabled,
          onChanged: preferences.setVolumeGestureEnabled,
        ),
      ],
      CoveSettingsTile(
        icon: Icons.touch_app_outlined,
        title: context.l10n.text('双击快进/快退'),
        value: context.l10n.format('{seconds} 秒', {
          'seconds': preferences.seekStepSeconds,
        }),
        onTap: () async {
          final seconds = await showSeekStepPicker(
            context,
            title: context.l10n.text('双击快进/快退'),
            value: preferences.seekStepSeconds,
          );
          if (seconds != null) await preferences.setSeekStepSeconds(seconds);
        },
      ),
      CoveSettingsChoiceTile<SeekMode>(
        icon: Icons.ads_click_outlined,
        title: context.l10n.text('拖动定位'),
        value: preferences.seekMode,
        choices: _seekModeChoices(context),
        onSelected: preferences.setSeekMode,
      ),
      CoveSettingsSwitchTile(
        icon: Icons.touch_app_outlined,
        title: context.l10n.text('长按临时倍速'),
        subtitle: context.l10n.text('按住视频区域时临时加速'),
        value: preferences.longPressSpeedEnabled,
        onChanged: preferences.setLongPressSpeedEnabled,
      ),
      if (preferences.longPressSpeedEnabled)
        CoveSettingsChoiceTile<double>(
          icon: Icons.fast_forward_outlined,
          title: context.l10n.text('长按倍速'),
          value: preferences.longPressSpeed,
          choices: _longPressSpeedChoices(),
          onSelected: preferences.setLongPressSpeed,
        ),
      if (preferences.longPressSpeedEnabled) ...[
        CoveSettingsSwitchTile(
          icon: Icons.slow_motion_video_outlined,
          title: context.l10n.text('左侧长按慢放'),
          value: ui.leftLongPressSlowEnabled,
          onChanged: (value) => preferences.setPlayerUiPreferences(
            ui.copyWith(leftLongPressSlowEnabled: value),
          ),
        ),
        if (ui.leftLongPressSlowEnabled)
          CoveSettingsChoiceTile<double>(
            icon: Icons.speed_outlined,
            title: context.l10n.text('左侧长按倍率'),
            value: ui.leftLongPressSlowSpeed,
            choices: const [
              CoveSettingsChoice(value: .5, label: '0.5x'),
              CoveSettingsChoice(value: .75, label: '0.75x'),
            ],
            onSelected: (value) => preferences.setPlayerUiPreferences(
              ui.copyWith(leftLongPressSlowSpeed: value),
            ),
          ),
      ],
      CoveSettingsChoiceTile<int>(
        icon: Icons.timer_outlined,
        title: context.l10n.text('控制栏停留时间'),
        value: preferences.controlOverlayDurationSeconds,
        choices: _controlOverlayDurationChoices(context),
        onSelected: preferences.setControlOverlayDurationSeconds,
      ),
      CoveSettingsSwitchTile(
        icon: Icons.play_circle_outline_rounded,
        title: context.l10n.text('显示中央播放按钮'),
        value: ui.showCenterPlayButton,
        onChanged: (value) => preferences.setPlayerUiPreferences(
          ui.copyWith(showCenterPlayButton: value),
        ),
      ),
      CoveSettingsSwitchTile(
        icon: Icons.replay_rounded,
        title: context.l10n.text('显示快退和快进按钮'),
        value: ui.showSeekButtons,
        onChanged: (value) => preferences.setPlayerUiPreferences(
          ui.copyWith(showSeekButtons: value),
        ),
      ),
      CoveSettingsTile(
        icon: Icons.replay_10_rounded,
        title: context.l10n.text('快退秒数'),
        value: context.l10n.format('{seconds} 秒', {'seconds': ui.rewindSeconds}),
        onTap: () async {
          final seconds = await showSeekStepPicker(
            context,
            title: context.l10n.text('快退秒数'),
            value: preferences.playerUiPreferences.rewindSeconds,
          );
          if (seconds != null) {
            await preferences.setPlayerUiPreferences(
              preferences.playerUiPreferences.copyWith(rewindSeconds: seconds),
            );
          }
        },
      ),
      CoveSettingsTile(
        icon: Icons.forward_10_rounded,
        title: context.l10n.text('快进秒数'),
        value: context.l10n.format('{seconds} 秒', {'seconds': ui.forwardSeconds}),
        onTap: () async {
          final seconds = await showSeekStepPicker(
            context,
            title: context.l10n.text('快进秒数'),
            value: preferences.playerUiPreferences.forwardSeconds,
          );
          if (seconds != null) {
            await preferences.setPlayerUiPreferences(
              preferences.playerUiPreferences.copyWith(forwardSeconds: seconds),
            );
          }
        },
      ),
      if (preferences.longPressSpeedEnabled)
        CoveSettingsSwitchTile(
          icon: Icons.swap_horiz_rounded,
          title: context.l10n.text('长按滑动调整倍速'),
          value: ui.longPressSwipeSpeedEnabled,
          onChanged: (value) => preferences.setPlayerUiPreferences(
            ui.copyWith(longPressSwipeSpeedEnabled: value),
          ),
        ),
      CoveSettingsSwitchTile(
        icon: Icons.schedule_outlined,
        title: context.l10n.text('显示时间'),
        value: ui.showClock,
        onChanged: (value) =>
            preferences.setPlayerUiPreferences(ui.copyWith(showClock: value)),
      ),
      CoveSettingsSwitchTile(
        icon: Icons.network_check_outlined,
        title: context.l10n.text('显示缓冲速度'),
        value: ui.showNetworkSpeed,
        onChanged: (value) => preferences.setPlayerUiPreferences(
          ui.copyWith(showNetworkSpeed: value),
        ),
      ),
      CoveSettingsSwitchTile(
        icon: Icons.battery_std_outlined,
        title: context.l10n.text('显示电量'),
        value: ui.showBattery,
        onChanged: (value) =>
            preferences.setPlayerUiPreferences(ui.copyWith(showBattery: value)),
      ),
      CoveSettingsSwitchTile(
        icon: Icons.fullscreen_outlined,
        title: context.l10n.text('忽略安全区域'),
        value: ui.ignoreSafeArea,
        onChanged: (value) => preferences.setPlayerUiPreferences(
          ui.copyWith(ignoreSafeArea: value),
        ),
      ),
      CoveSettingsSwitchTile(
        icon: Icons.image_search_outlined,
        title: context.l10n.text('进度缩略图'),
        value: ui.showSeekThumbnail,
        onChanged: (value) => preferences.setPlayerUiPreferences(
          ui.copyWith(showSeekThumbnail: value),
        ),
      ),
      CoveSettingsChoiceTile<PlayerChapterDisplayMode>(
        icon: Icons.bookmarks_outlined,
        title: context.l10n.text('章节显示'),
        value: ui.chapterDisplayMode,
        choices: [
          CoveSettingsChoice(
            value: PlayerChapterDisplayMode.full,
            label: context.l10n.text('完整章节'),
          ),
          CoveSettingsChoice(
            value: PlayerChapterDisplayMode.markersOnly,
            label: context.l10n.text('仅时间轴标记'),
          ),
          CoveSettingsChoice(
            value: PlayerChapterDisplayMode.hidden,
            label: context.l10n.text('隐藏'),
          ),
        ],
        onSelected: (value) => preferences.setPlayerUiPreferences(
          ui.copyWith(chapterDisplayMode: value),
        ),
      ),
      if (!isWindowsDesktop)
        CoveSettingsSwitchTile(
          icon: Icons.refresh_rounded,
          title: context.l10n.text('强制最高刷新率'),
          value: ui.forceHighestRefreshRate,
          onChanged: (value) => preferences.setPlayerUiPreferences(
            ui.copyWith(forceHighestRefreshRate: value),
          ),
        ),
      if (isWindowsOnly) ...[
        CoveSettingsSwitchTile(
          icon: Icons.brightness_high_outlined,
          title: context.l10n.text('HDR 视频字幕提亮'),
          subtitle: context.l10n.text('仅 Windows MPV 的 gpu-next 渲染器生效'),
          value: ui.hdrSubtitleBrightnessEnabled,
          onChanged: (value) => preferences.setPlayerUiPreferences(
            ui.copyWith(hdrSubtitleBrightnessEnabled: value),
          ),
        ),
        if (ui.hdrSubtitleBrightnessEnabled)
          CoveSettingsChoiceTile<int>(
            icon: Icons.light_mode_outlined,
            title: context.l10n.text('HDR 字幕亮度'),
            value: ui.hdrSubtitlePeakNits,
            choices: const [
              CoveSettingsChoice(value: 203, label: '203 尼特'),
              CoveSettingsChoice(value: 300, label: '300 尼特'),
              CoveSettingsChoice(value: 400, label: '400 尼特'),
              CoveSettingsChoice(value: 600, label: '600 尼特'),
              CoveSettingsChoice(value: 1000, label: '1000 尼特'),
            ],
            onSelected: (value) => preferences.setPlayerUiPreferences(
              ui.copyWith(hdrSubtitlePeakNits: value),
            ),
          ),
      ],
    ];
  }

  List<Widget> _trackTiles(BuildContext context) => [
    ..._audioTiles(context),
    ..._subtitleTiles(context),
  ];

  Widget _trackLanguageTile(BuildContext context, {required bool audio}) =>
      CoveSettingsTile(
        icon: audio ? Icons.audiotrack_outlined : Icons.subtitles_outlined,
        title: context.l10n.text(audio ? '默认音频语言' : '默认字幕语言'),
        subtitle: context.l10n.text(
          _trackLanguageLabel(
            audio ? preferences.audioLanguage : preferences.subtitleLanguage,
          ),
        ),
        onTap: () => _showTrackLanguagePicker(context, preferences, audio: audio),
      );

  List<Widget> _audioTiles(BuildContext context) => [
    if (OfflineDownloads.isSupported)
      CoveSettingsTile(
        icon: Icons.library_music_outlined,
        title: context.l10n.text('边听边存'),
        description: context.l10n.text('仅 Media3 播放服务器音乐时保存完整歌曲'),
        value: preferences.musicCacheEnabled
            ? context.l10n.text('已开启')
            : context.l10n.text('已关闭'),
        onTap: () => Navigator.of(context).push(
          CoveRoute<void>(
            preference: preferences.motionPreference,
            pageTransition: preferences.pageTransition,
            builder: (_) => MusicCacheSettingsPage(preferences: preferences),
          ),
        ),
      ),
    if (!kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.android ||
            defaultTargetPlatform == TargetPlatform.windows))
      CoveSettingsTile(
        icon: Icons.graphic_eq_outlined,
        title: context.l10n.text('音乐音效'),
        description: context.l10n.text('仅 Media3 和 MPV 播放音乐时生效'),
        value:
            preferences.musicSoundPreferences.equalizerEnabled ||
                preferences.musicSoundPreferences.preampDb != 0 ||
                preferences.musicSoundPreferences.skipSilence ||
                preferences.musicSoundPreferences.bassBoost != 0 ||
                preferences.musicSoundPreferences.balance != 0 ||
                preferences.musicSoundPreferences.channelMode !=
                    MusicChannelMode.stereo ||
                preferences.musicSoundPreferences.spatialAudioEnabled
            ? context.l10n.text('已开启')
            : context.l10n.text('已关闭'),
        enabled: preferences.playerEngine != PlayerEnginePreference.mdk,
        onTap: () => Navigator.of(context).push(
          CoveRoute<void>(
            preference: preferences.motionPreference,
            pageTransition: preferences.pageTransition,
            builder: (_) => MusicSoundSettingsPage(preferences: preferences),
          ),
        ),
      ),
    CoveSettingsChoiceTile<MusicReplayGainMode>(
      icon: Icons.library_music_outlined,
      title: context.l10n.text('音乐 ReplayGain'),
      subtitle: context.l10n.text('仅 MPV 播放音频时使用文件内的响度标签'),
      value: preferences.musicReplayGainMode,
      choices: const [
        CoveSettingsChoice(value: MusicReplayGainMode.off, label: '关闭'),
        CoveSettingsChoice(value: MusicReplayGainMode.track, label: '按曲目'),
        CoveSettingsChoice(value: MusicReplayGainMode.album, label: '按专辑'),
      ],
      onSelected: preferences.setMusicReplayGainMode,
    ),
    CoveSettingsSwitchTile(
      icon: Icons.audiotrack_outlined,
      title: context.l10n.text('记住音轨'),
      value: preferences.rememberAudioTrack,
      onChanged: preferences.setRememberAudioTrack,
    ),
    CoveSettingsChoiceTile<VideoAudioMode>(
      icon: Icons.graphic_eq_outlined,
      title: context.l10n.text('视频音效（仅 MPV）'),
      subtitle: context.l10n.text('仅 MPV 生效；默认原始，不影响音乐音效'),
      value: preferences.playerUiPreferences.videoAudioMode,
      choices: [
        for (final mode in VideoAudioMode.values)
          CoveSettingsChoice(value: mode, label: context.l10n.text(mode.label)),
      ],
      onSelected: (value) => preferences.setPlayerUiPreferences(
        preferences.playerUiPreferences.copyWith(videoAudioMode: value),
      ),
    ),
    CoveSettingsChoiceTile<AudioOutputMode>(
      icon: Icons.speaker_outlined,
      title: context.l10n.text('音频输出'),
      value: preferences.audioOutputMode,
      choices: [
        CoveSettingsChoice(
          value: AudioOutputMode.automatic,
          label: context.l10n.text('自动'),
        ),
        CoveSettingsChoice(
          value: AudioOutputMode.stereo,
          label: context.l10n.text('立体声'),
        ),
      ],
      onSelected: preferences.setAudioOutputMode,
    ),
    _trackLanguageTile(context, audio: true),
  ];

  List<Widget> _subtitleTiles(BuildContext context) => [
    if (!kIsWeb)
      CoveSettingsTile(
        icon: Icons.search_rounded,
        title: '射手网字幕',
        subtitle: '配置独立在线字幕来源',
        onTap: () => Navigator.of(context).push(
          CoveRoute<void>(
            preference: preferences.motionPreference,
            pageTransition: preferences.pageTransition,
            builder: (_) => const AssrtSubtitleSettingsPage(),
          ),
        ),
      ),
    CoveSettingsSwitchTile(
      icon: Icons.subtitles_outlined,
      title: context.l10n.text('记住字幕'),
      value: preferences.rememberSubtitleTrack,
      onChanged: preferences.setRememberSubtitleTrack,
    ),
    _trackLanguageTile(context, audio: false),
    if (!kIsWeb)
      CoveSettingsChoiceTile<SubtitleChineseConversionPreference>(
        icon: Icons.translate_rounded,
        title: context.l10n.text('自动字幕简繁转换'),
        description: context.l10n.text('仅转换可读取的 UTF-8 文本字幕；图片和烧录字幕不支持。'),
        value: preferences.subtitleChineseConversion,
        choices: [
          CoveSettingsChoice(
            value: SubtitleChineseConversionPreference.off,
            label: context.l10n.text('关闭'),
          ),
          CoveSettingsChoice(
            value: SubtitleChineseConversionPreference.simplified,
            label: context.l10n.text('转换为简体'),
          ),
          CoveSettingsChoice(
            value: SubtitleChineseConversionPreference.traditional,
            label: context.l10n.text('转换为繁体'),
          ),
        ],
        onSelected: preferences.setSubtitleChineseConversion,
      ),
    CoveSettingsChoiceTile<TrackLanguagePreference>(
      icon: Icons.closed_caption_outlined,
      title: context.l10n.text('默认次字幕语言'),
      subtitle: context.l10n.text('仅 MPV 双字幕可用；已记住的手动选择优先'),
      value: preferences.secondarySubtitleLanguage,
      choices: [
        CoveSettingsChoice(
          value: TrackLanguagePreference.system,
          label: context.l10n.text('关闭'),
        ),
        for (final language in TrackLanguagePreference.values.skip(1))
          CoveSettingsChoice(
            value: language,
            label: context.l10n.text(_trackLanguageLabel(language)),
          ),
      ],
      onSelected: preferences.setSecondarySubtitleLanguage,
    ),
    CoveSettingsSliderTile(
      icon: Icons.format_size_outlined,
      title: context.l10n.text('字幕大小'),
      value: preferences.subtitleScale,
      min: .5,
      max: 2,
      divisions: 30,
      valueLabel: '${(preferences.subtitleScale * 100).round()}%',
      onChanged: preferences.setSubtitleScale,
    ),
    CoveSettingsTile(
      icon: Icons.font_download_outlined,
      title: context.l10n.text('自定义字幕字体'),
      value: preferences.subtitleFontFileName ?? context.l10n.text('内置字体'),
      onTap: () => _selectSubtitleFont(context),
    ),
    if (preferences.subtitleFontPath != null)
      CoveSettingsTile(
        icon: Icons.restore_outlined,
        title: context.l10n.text('恢复内置字幕字体'),
        onTap: preferences.clearSubtitleFont,
      ),
    CoveSettingsSliderTile(
      icon: Icons.vertical_align_bottom_outlined,
      title: context.l10n.text('字幕位置'),
      value: 1 - preferences.subtitleBottomPadding,
      min: 0,
      max: 1,
      divisions: 100,
      valueLabel: '${((1 - preferences.subtitleBottomPadding) * 100).round()}%',
      onChanged: (value) => preferences.setSubtitleBottomPadding(1 - value),
    ),
    CoveSettingsSliderTile(
      icon: Icons.vertical_align_top_outlined,
      title: context.l10n.text('字幕顶部边距'),
      value: preferences.subtitleTopPadding,
      min: 0,
      max: .3,
      divisions: 30,
      valueLabel: '${(preferences.subtitleTopPadding * 100).round()}%',
      onChanged: preferences.setSubtitleTopPadding,
    ),
    CoveSettingsTile(
      icon: Icons.color_lens_outlined,
      title: context.l10n.text('字幕颜色'),
      trailing: SizedBox(
        width: 116,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            Flexible(
              child: Text(
                _subtitleColorLabel(preferences.subtitleColor),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.end,
              ),
            ),
            const SizedBox(width: 8),
            DecoratedBox(
              decoration: ShapeDecoration(
                color: Color(preferences.subtitleColor),
                shape: CircleBorder(
                  side: BorderSide(
                    color: Theme.of(context).colorScheme.outlineVariant,
                  ),
                ),
              ),
              child: const SizedBox.square(dimension: 22),
            ),
          ],
        ),
      ),
      onTap: () => _showSubtitleColorPicker(context, preferences),
    ),
    CoveSettingsTile(
      icon: Icons.format_color_fill_outlined,
      title: context.l10n.text('字幕背景颜色'),
      trailing: DecoratedBox(
        decoration: BoxDecoration(
          color: Color(preferences.subtitleBackgroundColor),
          shape: BoxShape.circle,
          border: Border.all(
            color: Theme.of(context).colorScheme.outlineVariant,
          ),
        ),
        child: const SizedBox.square(dimension: 22),
      ),
      onTap: () => _showSubtitleBackgroundColorPicker(context, preferences),
    ),
    CoveSettingsSliderTile(
      icon: Icons.opacity_outlined,
      title: context.l10n.text('字幕背景透明度'),
      value: preferences.subtitleBackgroundOpacity,
      min: 0,
      max: 1,
      divisions: 20,
      valueLabel: '${(preferences.subtitleBackgroundOpacity * 100).round()}%',
      onChanged: preferences.setSubtitleBackgroundOpacity,
    ),
    CoveSettingsSliderTile(
      icon: Icons.opacity_outlined,
      title: context.l10n.text('字幕透明度'),
      value: preferences.subtitleOpacity,
      min: .2,
      max: 1,
      divisions: 80,
      valueLabel: '${(preferences.subtitleOpacity * 100).round()}%',
      onChanged: preferences.setSubtitleOpacity,
    ),
    CoveSettingsSliderTile(
      icon: Icons.border_style_outlined,
      title: context.l10n.text('字幕描边'),
      value: preferences.subtitleOutlineSize,
      min: 0,
      max: 8,
      divisions: 32,
      valueLabel: preferences.subtitleOutlineSize.toStringAsFixed(1),
      onChanged: preferences.setSubtitleOutlineSize,
    ),
    CoveSettingsSliderTile(
      icon: Icons.blur_on_outlined,
      title: context.l10n.text('字幕阴影'),
      value: preferences.subtitleShadowOffset,
      min: 0,
      max: 8,
      divisions: 32,
      valueLabel: preferences.subtitleShadowOffset.toStringAsFixed(1),
      onChanged: preferences.setSubtitleShadowOffset,
    ),
    CoveSettingsTile(
      icon: Icons.restart_alt_outlined,
      title: context.l10n.text('恢复字幕样式'),
      subtitle: context.l10n.text('恢复字幕字号、位置和基础样式，并立即应用到当前播放。'),
      onTap: preferences.resetSubtitleStyle,
    ),
  ];

  Future<void> _selectSubtitleFont(BuildContext context) async {
    try {
      final selected = await openFile(
        acceptedTypeGroups: const [
          XTypeGroup(label: '字体', extensions: ['ttf', 'otf']),
        ],
      );
      if (selected == null) return;
      final font = await const SubtitleFontStore().import(selected);
      await preferences.setSubtitleFont(
        path: font.path,
        family: font.family,
        fileName: font.fileName,
      );
      if (!context.mounted) return;
      showCoveFeedback(
        context,
        context.l10n.format('已应用字体：{name}', {'name': font.family}),
        severity: CoveFeedbackSeverity.success,
      );
    } on FormatException catch (error) {
      if (!context.mounted) return;
      showCoveFeedback(
        context,
        context.l10n.text(error.message),
        severity: CoveFeedbackSeverity.error,
      );
    } on Object {
      if (!context.mounted) return;
      showCoveFeedback(
        context,
        context.l10n.text('无法导入字幕字体'),
        severity: CoveFeedbackSeverity.error,
      );
    }
  }

  List<Widget> _networkTiles(BuildContext context) => [
    CoveSettingsTile(
      icon: Icons.wifi_outlined,
      title: context.l10n.text('Wi-Fi 最大码率'),
      subtitle: context.l10n.text(
        _maxBitrateLabel(preferences.wifiMaxBitrateMbps),
      ),
      onTap: () => _showMaxBitratePicker(context, preferences, wifi: true),
    ),
    if (!isWindowsDesktop)
      CoveSettingsTile(
        icon: Icons.network_cell_outlined,
        title: context.l10n.text('移动网络最大码率'),
        subtitle: context.l10n.text(
          _maxBitrateLabel(preferences.mobileMaxBitrateMbps),
        ),
        onTap: () => _showMaxBitratePicker(context, preferences, wifi: false),
      ),
    for (final service in CoveNetworkService.values)
      CoveSettingsTile(
        icon: _proxyServiceIcon(service),
        title: context.l10n.text(_proxyServiceLabel(service)),
        subtitle: _proxyRouteLabel(preferences.proxyRoute(service)),
        onTap: () => _editProxyRoute(context, service),
      ),
    if (!kIsWeb)
      CoveSettingsTile(
        icon: Icons.network_check_outlined,
        title: context.l10n.text('测试代理'),
        description: context.l10n.text('检查已保存代理能否访问指定地址'),
        onTap: () => _testProxyRoute(context),
      ),
  ];

  Future<void> _testProxyRoute(BuildContext context) async {
    final available = CoveNetworkService.values
        .where(
          (service) =>
              preferences.proxyRoute(service).mode == CoveProxyMode.http ||
              preferences.proxyRoute(service).mode == CoveProxyMode.socks5,
        )
        .toList();
    if (available.isEmpty) {
      showCoveFeedback(context, '请先为至少一项服务配置代理');
      return;
    }
    final service = await showCoveChoiceDialog<CoveNetworkService>(
      context,
      title: '选择要检查的路由',
      value: available.first,
      choices: [
        for (final item in available)
          CoveChoiceOption(
            value: item,
            label: _proxyServiceLabel(item),
            description: _proxyRouteLabel(preferences.proxyRoute(item)),
          ),
      ],
    );
    if (service == null || !context.mounted) return;
    final target = TextEditingController();
    try {
      final uri = await showCoveDialog<Uri>(
        context,
        builder: (dialogContext) => CoveDialog(
          title: const Text('测试目标'),
          content: CoveTextField(
            controller: target,
            label: 'HTTP(S) 地址',
            placeholder: 'https://example.com/',
          ),
          actions: [
            CoveDialogAction(
              label: '取消',
              onPressed: () => Navigator.pop(dialogContext),
            ),
            CoveDialogAction(
              label: '测试',
              tone: CoveButtonTone.filled,
              onPressed: () {
                final uri = Uri.tryParse(target.text.trim());
                if (uri == null ||
                    (uri.scheme != 'http' && uri.scheme != 'https') ||
                    uri.host.isEmpty ||
                    uri.userInfo.isNotEmpty) {
                  showCoveFeedback(
                    dialogContext,
                    '请输入不含账号密码的完整 HTTP(S) 地址',
                    severity: CoveFeedbackSeverity.warning,
                  );
                  return;
                }
                Navigator.pop(dialogContext, uri);
              },
            ),
          ],
        ),
      );
      if (uri == null || !context.mounted) return;
      final route = preferences.proxyRoute(service);
      if (route.shouldBypass(uri)) {
        showCoveFeedback(context, '此地址按当前规则直连，无法用于测试代理路由');
        return;
      }
      final client = CoveNetworkSecurity.createClient(service: service);
      try {
        final response = await client
            .send(http.Request('HEAD', uri)..followRedirects = false)
            .timeout(const Duration(seconds: 15));
        await response.stream.drain<void>().timeout(
          const Duration(seconds: 15),
        );
        if (!context.mounted) return;
        showCoveFeedback(
          context,
          response.statusCode == 407
              ? '代理认证失败（HTTP 407）'
              : '已通过配置路由收到 HTTP ${response.statusCode} 响应',
          severity: response.statusCode == 407
              ? CoveFeedbackSeverity.error
              : CoveFeedbackSeverity.success,
        );
      } on Object {
        if (context.mounted) {
          showCoveFeedback(
            context,
            '代理路由请求失败，请检查地址、端口、认证和网络',
            severity: CoveFeedbackSeverity.error,
          );
        }
      } finally {
        client.close();
      }
    } finally {
      target.dispose();
    }
  }

  String _proxyServiceLabel(CoveNetworkService service) => switch (service) {
    CoveNetworkService.mediaServer => '媒体服务器路由',
    CoveNetworkService.webDav => 'WebDAV 路由',
    CoveNetworkService.metadata => '元数据服务路由',
    CoveNetworkService.danmaku => '弹幕服务路由',
    CoveNetworkService.updates => '更新检查路由',
    CoveNetworkService.trakt => 'Trakt 路由',
    CoveNetworkService.simkl => 'Simkl 路由',
    CoveNetworkService.iconCatalog => '图标目录路由',
  };

  IconData _proxyServiceIcon(CoveNetworkService service) => switch (service) {
    CoveNetworkService.mediaServer => Icons.dns_outlined,
    CoveNetworkService.webDav => Icons.cloud_outlined,
    CoveNetworkService.metadata => Icons.manage_search_outlined,
    CoveNetworkService.danmaku => Icons.comment_outlined,
    CoveNetworkService.updates => Icons.system_update_alt_outlined,
    CoveNetworkService.trakt => Icons.sync_alt_outlined,
    CoveNetworkService.simkl => Icons.sync_alt_outlined,
    CoveNetworkService.iconCatalog => Icons.image_search_outlined,
  };

  String _proxyRouteLabel(CoveProxyRoute route) => switch (route.mode) {
    CoveProxyMode.direct => '直连',
    CoveProxyMode.system => '使用系统代理',
    CoveProxyMode.http => 'HTTP ${route.host}:${route.port}',
    CoveProxyMode.socks5 => 'SOCKS5 ${route.host}:${route.port}',
  };

  Future<void> _editProxyRoute(
    BuildContext context,
    CoveNetworkService service,
  ) async {
    final current = preferences.proxyRoute(service);
    var mode = current.mode;
    final host = TextEditingController(text: current.host);
    final port = TextEditingController(
      text: current.port > 0 ? '${current.port}' : '',
    );
    final username = TextEditingController(text: current.username);
    final password = TextEditingController(text: current.password);
    final domains = TextEditingController(
      text: current.proxyDomains.join(', '),
    );
    var bypassLan = current.bypassLan;
    final useCupertinoControls =
        !isWindowsDesktop &&
        !DeviceLayout.isTv(context) &&
        CoveDesignSystemScope.of(context) == CoveInterfaceStyle.cupertino;
    final route = await showCoveDialog<CoveProxyRoute>(
      context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => CoveDialog(
          title: Text(context.l10n.text(_proxyServiceLabel(service))),
          content: SizedBox(
            width: 480,
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.sizeOf(context).height * .62,
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (useCupertinoControls)
                      CoveSettingsChoiceTile<CoveProxyMode>(
                        icon: Icons.network_check_outlined,
                        title: context.l10n.text('路由方式'),
                        value: mode,
                        choices: [
                          CoveSettingsChoice(
                            value: CoveProxyMode.direct,
                            label: context.l10n.text('直连'),
                          ),
                          CoveSettingsChoice(
                            value: CoveProxyMode.system,
                            label: context.l10n.text('使用系统代理'),
                          ),
                          const CoveSettingsChoice(
                            value: CoveProxyMode.http,
                            label: 'HTTP 代理',
                          ),
                          if (!kIsWeb)
                            const CoveSettingsChoice(
                              value: CoveProxyMode.socks5,
                              label: 'SOCKS5 代理',
                            ),
                        ],
                        onSelected: (value) =>
                            setDialogState(() => mode = value),
                      )
                    else
                      DropdownButtonFormField<CoveProxyMode>(
                        initialValue: mode,
                        decoration: InputDecoration(
                          labelText: context.l10n.text('路由方式'),
                        ),
                        items: [
                          DropdownMenuItem(
                            value: CoveProxyMode.direct,
                            child: Text(context.l10n.text('直连')),
                          ),
                          DropdownMenuItem(
                            value: CoveProxyMode.system,
                            child: Text(context.l10n.text('使用系统代理')),
                          ),
                          const DropdownMenuItem(
                            value: CoveProxyMode.http,
                            child: Text('HTTP 代理'),
                          ),
                          if (!kIsWeb)
                            const DropdownMenuItem(
                              value: CoveProxyMode.socks5,
                              child: Text('SOCKS5 代理'),
                            ),
                        ],
                        onChanged: (value) {
                          if (value != null) {
                            setDialogState(() => mode = value);
                          }
                        },
                      ),
                    if (mode == CoveProxyMode.http ||
                        mode == CoveProxyMode.socks5) ...[
                      const SizedBox(height: 14),
                      CoveTextField(
                        controller: host,
                        placeholder: context.l10n.text('代理主机，例如 192.168.1.2'),
                      ),
                      const SizedBox(height: 10),
                      CoveTextField(
                        controller: port,
                        keyboardType: TextInputType.number,
                        placeholder: context.l10n.text('端口，例如 7890'),
                      ),
                      const SizedBox(height: 10),
                      CoveTextField(
                        controller: username,
                        placeholder: context.l10n.text('用户名（可选）'),
                      ),
                      const SizedBox(height: 10),
                      CoveTextField(
                        controller: password,
                        obscureText: true,
                        placeholder: context.l10n.text('密码（可选）'),
                      ),
                      const SizedBox(height: 10),
                      if (mode == CoveProxyMode.socks5)
                        Text(
                          context.l10n.text(
                            'SOCKS5 作用于应用网络请求；原生播放内核的视频流不经过此代理。',
                          ),
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                    ],
                    if (mode != CoveProxyMode.direct) ...[
                      if (useCupertinoControls)
                        CoveSettingsSwitchTile(
                          icon: Icons.network_check_outlined,
                          title: context.l10n.text('局域网地址直连'),
                          value: bypassLan,
                          onChanged: (value) =>
                              setDialogState(() => bypassLan = value),
                        )
                      else
                        SwitchListTile.adaptive(
                          contentPadding: EdgeInsets.zero,
                          title: Text(context.l10n.text('局域网地址直连')),
                          value: bypassLan,
                          onChanged: (value) =>
                              setDialogState(() => bypassLan = value),
                        ),
                      CoveTextField(
                        controller: domains,
                        label: context.l10n.text('仅这些域名走代理（可选）'),
                        placeholder: 'example.com, api.example.org',
                        helperText: context.l10n.text('逗号分隔；留空表示所有域名，包含子域名'),
                        maxLines: 2,
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
          actions: [
            CoveDialogAction(
              label: context.l10n.text('取消'),
              onPressed: () => Navigator.pop(dialogContext),
            ),
            CoveDialogAction(
              label: context.l10n.text('保存'),
              tone: CoveButtonTone.filled,
              onPressed: () {
                final parsedPort = int.tryParse(port.text.trim()) ?? 0;
                final proxyDomains = domains.text
                    .split(RegExp(r'[,\s]+'))
                    .where((domain) => domain.isNotEmpty)
                    .map((domain) => domain.toLowerCase())
                    .toSet()
                    .toList(growable: false);
                final value = CoveProxyRoute(
                  mode: mode,
                  host: host.text.trim(),
                  port: parsedPort,
                  username: username.text,
                  password: password.text,
                  bypassLan: bypassLan,
                  proxyDomains: proxyDomains,
                );
                if (!value.isConfigured) {
                  showCoveFeedback(
                    context,
                    context.l10n.text('请输入有效的代理主机、端口和域名'),
                    severity: CoveFeedbackSeverity.warning,
                  );
                  return;
                }
                Navigator.pop(dialogContext, value);
              },
            ),
          ],
        ),
      ),
    );
    host.dispose();
    port.dispose();
    username.dispose();
    password.dispose();
    domains.dispose();
    if (route == null) return;
    await preferences.setProxyRoute(service, route);
  }

  List<Widget> _mpvTiles(BuildContext context) => [
    CoveSettingsTile(
      icon: Icons.upload_file_outlined,
      title: context.l10n.text('导入 mpv.conf'),
      subtitle: preferences.mpvCustomConfiguration.isEmpty
          ? context.l10n.text('未导入自定义配置')
          : context.l10n.text('已保存；不兼容的旧配置将提示并跳过'),
      onTap: () => _importMpvConfiguration(context),
    ),
    CoveSettingsTile(
      icon: Icons.edit_note_outlined,
      title: context.l10n.text('编辑 mpv.conf'),
      subtitle: context.l10n.text('每行使用 option=value'),
      onTap: () => _editMpvConfiguration(context),
    ),
    CoveSettingsTile(
      icon: Icons.restore_outlined,
      title: context.l10n.text('恢复 MPV 默认设置'),
      trailing:
          CoveDesignSystemScope.of(context) == CoveInterfaceStyle.cupertino
          ? Text(
              context.l10n.text('重置'),
              style: CoveCupertinoTypography.settingsTitle(context).copyWith(
                fontWeight: FontWeight.w500,
                decoration: TextDecoration.none,
                color: CupertinoColors.systemRed.resolveFrom(context),
              ),
            )
          : null,
      onTap: () => _resetMpvAdvancedSettings(context),
    ),
    if (isWindowsOnly) ...[
      CoveSettingsTile(
        icon: Icons.folder_open_outlined,
        title: context.l10n.text('外部 mpv 可执行文件'),
        subtitle: _externalMpvConfigStore.isConfigured
            ? _externalMpvConfigStore.config.executablePath
            : context.l10n.text('未配置'),
        onTap: () => _selectExternalMpvExecutable(context),
      ),
      CoveSettingsTile(
        icon: Icons.tune_outlined,
        title: context.l10n.text('外部 mpv 参数'),
        subtitle: _externalMpvConfigStore.config.arguments.isEmpty
            ? context.l10n.text('未设置自定义参数')
            : context.l10n.format('{count} 项参数', {
                'count': _externalMpvConfigStore.config.arguments.length,
              }),
        onTap: () => _editExternalMpvArguments(context),
      ),
    ],
    CoveSettingsChoiceTile<DecoderPreference>(
      icon: Icons.memory_outlined,
      title: context.l10n.text('解码策略'),
      value: preferences.mpvDecoderPreference,
      choices: [
        CoveSettingsChoice(
          value: DecoderPreference.automatic,
          label: context.l10n.text('自动'),
        ),
        CoveSettingsChoice(
          value: DecoderPreference.preferHardware,
          label: context.l10n.text('硬件解码器'),
        ),
        CoveSettingsChoice(
          value: DecoderPreference.hardwareCopy,
          label: context.l10n.text('硬件解码器+'),
        ),
        CoveSettingsChoice(
          value: DecoderPreference.preferSoftware,
          label: context.l10n.text('软件解码器'),
        ),
      ],
      onSelected: preferences.setMpvDecoderPreference,
    ),
    CoveSettingsChoiceTile<BufferPreset>(
      icon: Icons.downloading_outlined,
      title: context.l10n.text('缓冲预设'),
      value: preferences.mpvBufferPreset,
      choices: _bufferPresetChoices(context),
      onSelected: preferences.setMpvBufferPreset,
    ),
    CoveSettingsChoiceTile<BufferTimeLimit>(
      icon: Icons.timer_outlined,
      title: context.l10n.text('缓冲时长上限'),
      value: preferences.mpvBufferTimeLimit,
      choices: _bufferTimeLimitChoices,
      onSelected: preferences.setMpvBufferTimeLimit,
    ),
    CoveSettingsChoiceTile<BufferByteLimit>(
      icon: Icons.storage_outlined,
      title: context.l10n.text('缓冲容量上限'),
      value: preferences.mpvBufferByteLimit,
      choices: _bufferByteLimitChoices,
      onSelected: preferences.setMpvBufferByteLimit,
    ),
    CoveSettingsChoiceTile<Anime4kMode>(
      icon: Icons.auto_fix_high_outlined,
      title: context.l10n.text('Anime4K 画质'),
      subtitle: context.l10n.text('MPV 启动或重开媒体时应用；保留当前渲染后端'),
      value: preferences.anime4kMode,
      choices: _anime4kChoices(context),
      onSelected: preferences.setAnime4kMode,
    ),
    if (isWindowsOnly)
      CoveSettingsSwitchTile(
        icon: Icons.auto_awesome_outlined,
        title: context.l10n.text('gpu-next 渲染'),
        subtitle: context.l10n.text('使用 libplacebo 新版 GPU 渲染路径'),
        value: preferences.mpvGpuNextEnabled,
        onChanged: preferences.setMpvGpuNextEnabled,
      ),
    if (isWindowsDesktop) ...[
      CoveSettingsChoiceTile<MpvHdrToneMapping>(
        icon: Icons.hdr_on_outlined,
        title: context.l10n.text('MPV HDR 色调映射'),
        subtitle: context.l10n.text('杜比视界自动修正开启时仍使用其专用设置'),
        value: preferences.playerUiPreferences.mpvHdrToneMapping,
        choices: const [
          CoveSettingsChoice(value: MpvHdrToneMapping.automatic, label: '自动'),
          CoveSettingsChoice(value: MpvHdrToneMapping.bt2390, label: 'BT.2390'),
          CoveSettingsChoice(value: MpvHdrToneMapping.spline, label: 'Spline'),
          CoveSettingsChoice(value: MpvHdrToneMapping.hable, label: 'Hable'),
        ],
        onSelected: (value) => preferences.setPlayerUiPreferences(
          preferences.playerUiPreferences.copyWith(mpvHdrToneMapping: value),
        ),
      ),
      CoveSettingsChoiceTile<int>(
        icon: Icons.brightness_high_outlined,
        title: context.l10n.text('MPV HDR 目标峰值'),
        subtitle: context.l10n.text('请按 HDR 显示设备能力设置；SDR 输出也可能受影响'),
        value: preferences.playerUiPreferences.mpvHdrTargetPeakNits,
        choices: const [
          CoveSettingsChoice(value: 0, label: '自动'),
          CoveSettingsChoice(value: 203, label: '203 尼特'),
          CoveSettingsChoice(value: 300, label: '300 尼特'),
          CoveSettingsChoice(value: 400, label: '400 尼特'),
          CoveSettingsChoice(value: 600, label: '600 尼特'),
          CoveSettingsChoice(value: 1000, label: '1000 尼特'),
        ],
        onSelected: (value) => preferences.setPlayerUiPreferences(
          preferences.playerUiPreferences.copyWith(mpvHdrTargetPeakNits: value),
        ),
      ),
    ],
    CoveSettingsSwitchTile(
      icon: Icons.speed_outlined,
      title: context.l10n.text('快速解码'),
      subtitle: context.l10n.text('降低软解负载，可能轻微影响画质'),
      value: preferences.mpvFastDecodeEnabled,
      onChanged: preferences.setMpvFastDecodeEnabled,
    ),
    CoveSettingsSwitchTile(
      icon: Icons.hdr_on_outlined,
      title: context.l10n.text('杜比视界自动修正'),
      subtitle: context.l10n.text('仅对已识别的 Dolby Vision 视频启用'),
      value: preferences.mpvDolbyVisionFixEnabled,
      onChanged: preferences.setMpvDolbyVisionFixEnabled,
    ),
    CoveSettingsSwitchTile(
      icon: Icons.aspect_ratio_outlined,
      title: context.l10n.text('图形字幕拉伸到屏幕'),
      subtitle: context.l10n.text('将 PGS 等图形字幕按显示区域缩放'),
      value: preferences.mpvStretchImageSubtitlesEnabled,
      onChanged: preferences.setMpvStretchImageSubtitlesEnabled,
    ),
    CoveSettingsSliderTile(
      icon: Icons.vertical_align_top_outlined,
      title: context.l10n.text('次字幕位置'),
      value: preferences.secondarySubtitlePosition.toDouble(),
      min: 0,
      max: 150,
      divisions: 150,
      valueLabel: '${preferences.secondarySubtitlePosition}%',
      onChanged: (value) =>
          preferences.setSecondarySubtitlePosition(value.round()),
    ),
    CoveSettingsChoiceTile<SubtitleAssOverride>(
      icon: Icons.closed_caption_outlined,
      title: context.l10n.text('ASS 主字幕样式覆盖'),
      value: preferences.primaryAssOverride,
      choices: _assOverrideChoices(context),
      onSelected: preferences.setPrimaryAssOverride,
    ),
    CoveSettingsChoiceTile<SubtitleAssOverride>(
      icon: Icons.subtitles_outlined,
      title: context.l10n.text('ASS 次字幕样式覆盖'),
      value: preferences.secondaryAssOverride,
      choices: _assOverrideChoices(context),
      onSelected: preferences.setSecondaryAssOverride,
    ),
    CoveSettingsSliderTile(
      icon: Icons.sync_alt_outlined,
      title: context.l10n.text('字幕延迟'),
      value: preferences.subtitleDelayMilliseconds.toDouble(),
      min: -10000,
      max: 10000,
      divisions: 400,
      valueLabel: _subtitleDelayLabel(preferences.subtitleDelayMilliseconds),
      onChanged: (value) =>
          preferences.setSubtitleDelayMilliseconds(value.round()),
    ),
  ];

  Future<void> _importMpvConfiguration(BuildContext context) async {
    try {
      final selected = await openFile(
        acceptedTypeGroups: const [
          XTypeGroup(label: 'mpv.conf', extensions: ['conf', 'txt']),
        ],
      );
      if (selected == null) return;
      final bytes = await selected.readAsBytes();
      if (bytes.length > 256 * 1024) {
        throw const FormatException('mpv.conf 不能超过 256 KB');
      }
      final text = utf8.decode(bytes, allowMalformed: false);
      await preferences.setMpvCustomConfiguration(text);
      if (context.mounted) {
        showCoveFeedback(
          context,
          context.l10n.text('mpv.conf 已导入'),
          severity: CoveFeedbackSeverity.success,
        );
      }
    } on Object catch (error) {
      if (context.mounted) {
        showCoveFeedback(
          context,
          context.l10n.format('无法导入 mpv.conf：{error}', {'error': '$error'}),
          severity: CoveFeedbackSeverity.error,
        );
      }
    }
  }

  Future<void> _editCarouselExclusionRules(BuildContext context) async {
    final input = TextEditingController(
      text: preferences.carouselExclusionRules,
    );
    try {
      final value = await showCoveDialog<String>(
        context,
        builder: (dialogContext) => CoveDialog(
          title: Text(context.l10n.text('轮播排除类型与分级')),
          content: SizedBox(
            width: 480,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  context.l10n.text(
                    '只影响服务器媒体轮播。与条目的任一类型或分级完整匹配时排除，不区分大小写；每行一条，也可用逗号分隔。',
                  ),
                ),
                const SizedBox(height: 12),
                CoveTextField(
                  controller: input,
                  minLines: 5,
                  maxLines: 10,
                  placeholder: 'Horror\nR',
                ),
              ],
            ),
          ),
          actions: [
            CoveDialogAction(
              label: context.l10n.text('取消'),
              onPressed: () => Navigator.pop(dialogContext),
            ),
            CoveDialogAction(
              label: context.l10n.text('应用'),
              tone: CoveButtonTone.filled,
              onPressed: () {
                if (input.text.trim().length > 1024) {
                  showCoveFeedback(
                    dialogContext,
                    '轮播排除规则最多 1024 个字符',
                    severity: CoveFeedbackSeverity.warning,
                  );
                  return;
                }
                Navigator.pop(dialogContext, input.text);
              },
            ),
          ],
        ),
      );
      if (value == null) return;
      await preferences.setCarouselExclusionRules(value);
    } on Object catch (error) {
      if (context.mounted) {
        showCoveFeedback(
          context,
          '$error',
          severity: CoveFeedbackSeverity.error,
        );
      }
    } finally {
      input.dispose();
    }
  }

  Future<void> _editMpvConfiguration(BuildContext context) async {
    final input = TextEditingController(
      text: preferences.mpvCustomConfiguration,
    );
    final value = await showCoveDialog<String>(
      context,
      builder: (dialogContext) => CoveDialog(
        title: Text(context.l10n.text('编辑 mpv.conf')),
        constraints: CoveDesignSystemScope.of(context) == CoveInterfaceStyle.fluent
            ? const BoxConstraints(maxWidth: 600)
            : null,
        content: SizedBox(
          width: 560,
          child: CoveTextField(
            controller: input,
            minLines: 10,
            maxLines: 18,
            placeholder: 'deband=yes\nscale=bilinear\n# 仅允许画质与同步参数',
          ),
        ),
        actions: [
          CoveDialogAction(
            label: context.l10n.text('取消'),
            onPressed: () => Navigator.pop(dialogContext),
          ),
          CoveDialogAction(
            label: context.l10n.text('保存'),
            tone: CoveButtonTone.filled,
            onPressed: () => Navigator.pop(dialogContext, input.text),
          ),
        ],
      ),
    );
    input.dispose();
    if (value == null) return;
    try {
      await preferences.setMpvCustomConfiguration(value);
    } on Object catch (error) {
      if (context.mounted) {
        showCoveFeedback(
          context,
          '$error',
          severity: CoveFeedbackSeverity.error,
        );
      }
    }
  }

  Future<void> _resetMpvAdvancedSettings(BuildContext context) async {
    await Future.wait([
      preferences.setMpvCustomConfiguration(''),
      preferences.setMpvGpuNextEnabled(false),
      preferences.setMpvFastDecodeEnabled(false),
      preferences.setMpvDolbyVisionFixEnabled(true),
      preferences.setMpvStretchImageSubtitlesEnabled(false),
      preferences.setMpvDecoderPreference(DecoderPreference.automatic),
      preferences.setMpvBufferPreset(BufferPreset.balanced),
      preferences.setMpvBufferTimeLimit(BufferTimeLimit.seconds60),
      preferences.setMpvBufferByteLimit(BufferByteLimit.mib64),
      preferences.setAnime4kMode(Anime4kMode.off),
      preferences.setSecondarySubtitlePosition(0),
      preferences.setPrimaryAssOverride(SubtitleAssOverride.no),
      preferences.setSecondaryAssOverride(SubtitleAssOverride.strip),
    ]);
    if (context.mounted) {
      showCoveFeedback(
        context,
        context.l10n.text('MPV 高级设置已恢复默认'),
        severity: CoveFeedbackSeverity.success,
      );
    }
  }

  Future<void> _selectExternalMpvExecutable(BuildContext context) async {
    try {
      final selected = await openFile(
        acceptedTypeGroups: const [
          XTypeGroup(label: 'mpv', extensions: ['exe', 'com']),
        ],
      );
      if (selected == null) return;
      await _externalMpvConfigStore.setExecutablePath(selected.path);
      if (context.mounted) {
        showCoveFeedback(
          context,
          context.l10n.text('外部 mpv 可执行文件已保存'),
          severity: CoveFeedbackSeverity.success,
        );
      }
    } on Object {
      if (context.mounted) {
        showCoveFeedback(
          context,
          context.l10n.text('无法保存外部 mpv 配置'),
          severity: CoveFeedbackSeverity.error,
        );
      }
    }
  }

  Future<void> _editExternalMpvArguments(BuildContext context) async {
    final input = TextEditingController(
      text: _externalMpvConfigStore.config.arguments.join('\n'),
    );
    final raw = await showCoveDialog<String>(
      context,
      builder: (dialogContext) => CoveDialog(
        title: Text(context.l10n.text('外部 mpv 参数')),
        constraints: CoveDesignSystemScope.of(context) == CoveInterfaceStyle.fluent
            ? const BoxConstraints(maxWidth: 560)
            : null,
        content: SizedBox(
          width: 520,
          child: CoveTextField(
            controller: input,
            minLines: 6,
            maxLines: 12,
            placeholder: '--profile=gpu-hq\n--volume=80',
          ),
        ),
        actions: [
          CoveDialogAction(
            label: context.l10n.text('取消'),
            onPressed: () => Navigator.pop(dialogContext),
          ),
          CoveDialogAction(
            label: context.l10n.text('保存'),
            tone: CoveButtonTone.filled,
            onPressed: () => Navigator.pop(dialogContext, input.text),
          ),
        ],
      ),
    );
    input.dispose();
    if (raw == null) return;
    try {
      await _externalMpvConfigStore.setArguments(raw.split(RegExp(r'\r?\n')));
      if (context.mounted) {
        showCoveFeedback(
          context,
          context.l10n.text('外部 mpv 参数已保存'),
          severity: CoveFeedbackSeverity.success,
        );
      }
    } on FormatException catch (error) {
      if (context.mounted) {
        showCoveFeedback(
          context,
          error.message,
          severity: CoveFeedbackSeverity.error,
        );
      }
    } on Object {
      if (context.mounted) {
        showCoveFeedback(
          context,
          context.l10n.text('无法保存外部 mpv 参数'),
          severity: CoveFeedbackSeverity.error,
        );
      }
    }
  }

  List<Widget> _exoPlayerTiles(BuildContext context) => [
    CoveSettingsSwitchTile(
      icon: Icons.notifications_active_outlined,
      title: context.l10n.text('Media Session'),
      subtitle: context.l10n.text('启用系统媒体通知、锁屏控制和后台播放服务'),
      value: preferences.mediaSessionEnabled,
      onChanged: preferences.setMediaSessionEnabled,
    ),
    CoveSettingsChoiceTile<DecoderPreference>(
      icon: Icons.memory_outlined,
      title: context.l10n.text('视频解码策略'),
      value: preferences.exoVideoDecoderPreference,
      choices: [
        CoveSettingsChoice(
          value: DecoderPreference.automatic,
          label: context.l10n.text('自动'),
        ),
        CoveSettingsChoice(
          value: DecoderPreference.preferHardware,
          label: context.l10n.text('硬件解码器'),
        ),
        CoveSettingsChoice(
          value: DecoderPreference.preferSoftware,
          label: context.l10n.text('软件解码器'),
        ),
      ],
      onSelected: preferences.setExoVideoDecoderPreference,
    ),
    CoveSettingsChoiceTile<DecoderPreference>(
      icon: Icons.audiotrack_outlined,
      title: context.l10n.text('音频解码策略'),
      value: preferences.exoAudioDecoderPreference,
      choices: [
        CoveSettingsChoice(
          value: DecoderPreference.automatic,
          label: context.l10n.text('自动'),
        ),
        CoveSettingsChoice(
          value: DecoderPreference.preferHardware,
          label: context.l10n.text('硬件解码器'),
        ),
        CoveSettingsChoice(
          value: DecoderPreference.preferSoftware,
          label: context.l10n.text('软件解码器'),
        ),
      ],
      onSelected: preferences.setExoAudioDecoderPreference,
    ),
    CoveSettingsChoiceTile<BufferPreset>(
      icon: Icons.downloading_outlined,
      title: context.l10n.text('缓冲预设'),
      value: preferences.exoBufferPreset,
      choices: _bufferPresetChoices(context),
      onSelected: preferences.setExoBufferPreset,
    ),
    CoveSettingsChoiceTile<int>(
      icon: Icons.hourglass_top_outlined,
      title: context.l10n.text('起播预加载时长'),
      value: preferences.exoStartupBufferSeconds,
      choices: const [
        CoveSettingsChoice(value: 0, label: '自动'),
        CoveSettingsChoice(value: 2, label: '2 秒'),
        CoveSettingsChoice(value: 5, label: '5 秒'),
        CoveSettingsChoice(value: 10, label: '10 秒'),
        CoveSettingsChoice(value: 15, label: '15 秒'),
      ],
      onSelected: preferences.setExoStartupBufferSeconds,
    ),
    CoveSettingsSwitchTile(
      icon: Icons.playlist_play_outlined,
      title: context.l10n.text('HLS 缓冲优先'),
      subtitle: context.l10n.text(
        '对 .m3u8 流优先按时长缓冲，目标不少于 30 秒（受时长上限约束）；可能增加流量',
      ),
      value: preferences.exoHlsPrefetchEnabled,
      onChanged: preferences.setExoHlsPrefetchEnabled,
    ),
    CoveSettingsChoiceTile<BufferTimeLimit>(
      icon: Icons.timer_outlined,
      title: context.l10n.text('缓冲时长上限'),
      value: preferences.exoBufferTimeLimit,
      choices: _bufferTimeLimitChoices,
      onSelected: preferences.setExoBufferTimeLimit,
    ),
    CoveSettingsChoiceTile<BufferByteLimit>(
      icon: Icons.storage_outlined,
      title: context.l10n.text('缓冲容量上限'),
      value: preferences.exoBufferByteLimit,
      choices: _bufferByteLimitChoices,
      onSelected: preferences.setExoBufferByteLimit,
    ),
    CoveSettingsSwitchTile(
      icon: Icons.skip_next_outlined,
      title: context.l10n.text('下一集预加载'),
      subtitle: context.l10n.text(
        preferences.exoStreamingCacheSize == StreamingCacheSize.off
            ? '需先开启磁盘缓存；已保存的预加载偏好会在下次播放时恢复'
            : preferences.exoClearCacheAfterPlayback
            ? '需关闭播放结束后清空磁盘缓存；已保存的预加载偏好会在下次播放时恢复'
            : '播放就绪后预读下一集的直放文件，最多 8 MB；缓存设置下次播放生效',
      ),
      enabled: preferences.exoStreamingCacheSize != StreamingCacheSize.off &&
          !preferences.exoClearCacheAfterPlayback,
      value: preferences.exoPreloadNextEpisode &&
          preferences.exoStreamingCacheSize != StreamingCacheSize.off &&
          !preferences.exoClearCacheAfterPlayback,
      onChanged: preferences.setExoPreloadNextEpisode,
    ),
    CoveSettingsChoiceTile<StreamingCacheSize>(
      icon: Icons.sd_storage_outlined,
      title: context.l10n.text('磁盘缓存大小'),
      value: preferences.exoStreamingCacheSize,
      choices: [
        CoveSettingsChoice(
          value: StreamingCacheSize.off,
          label: context.l10n.text('关闭'),
        ),
        const CoveSettingsChoice(
          value: StreamingCacheSize.mb256,
          label: '256 MB',
        ),
        const CoveSettingsChoice(
          value: StreamingCacheSize.mb512,
          label: '512 MB',
        ),
        const CoveSettingsChoice(value: StreamingCacheSize.gb1, label: '1 GB'),
        const CoveSettingsChoice(value: StreamingCacheSize.gb2, label: '2 GB'),
      ],
      onSelected: preferences.setExoStreamingCacheSize,
    ),
    CoveSettingsSwitchTile(
      icon: Icons.auto_delete_outlined,
      title: context.l10n.text('播放结束后清空磁盘缓存'),
      value: preferences.exoClearCacheAfterPlayback,
      onChanged: preferences.setExoClearCacheAfterPlayback,
    ),
    CoveSettingsTile(
      icon: Icons.delete_sweep_outlined,
      title: context.l10n.text('清空磁盘缓存'),
      subtitle: context.l10n.text('不会影响离线下载内容'),
      onTap: () async {
        try {
          await Media3Video.clearStreamingCache();
          if (context.mounted) {
            showCoveFeedback(context, context.l10n.text('磁盘缓存已清空'));
          }
        } on PlatformException catch (error) {
          if (context.mounted) {
            showCoveFeedback(
              context,
              context.l10n.text(
                error.code == 'cache_clear_busy'
                    ? '请先关闭播放器或等待当前清理完成'
                    : '清空磁盘缓存失败，请重试',
              ),
              severity: CoveFeedbackSeverity.warning,
            );
          }
        } on Object {
          if (context.mounted) {
            showCoveFeedback(
              context,
              context.l10n.text('清空磁盘缓存失败，请重试'),
              severity: CoveFeedbackSeverity.warning,
            );
          }
        }
      },
    ),
  ];

  static const _bufferTimeLimitChoices = [
    CoveSettingsChoice(value: BufferTimeLimit.seconds15, label: '15 s'),
    CoveSettingsChoice(value: BufferTimeLimit.seconds30, label: '30 s'),
    CoveSettingsChoice(value: BufferTimeLimit.seconds60, label: '60 s'),
    CoveSettingsChoice(value: BufferTimeLimit.seconds90, label: '90 s'),
  ];

  static const _bufferByteLimitChoices = [
    CoveSettingsChoice(value: BufferByteLimit.mib16, label: '16 MiB'),
    CoveSettingsChoice(value: BufferByteLimit.mib32, label: '32 MiB'),
    CoveSettingsChoice(value: BufferByteLimit.mib64, label: '64 MiB'),
    CoveSettingsChoice(value: BufferByteLimit.mib128, label: '128 MiB'),
  ];

  void _refreshServiceStatus() {
    if (mounted) setState(() {});
  }

  String get _traktStatus => preferences.trakt.connected ? '已登录' : preferences.trakt.config.hasTraktCredentials ? '未登录' : '未配置';
  String get _simklStatus => preferences.simkl.connected ? '已登录' : preferences.simkl.config.hasSimklClientId ? '未登录' : '未配置';
  String get _dandanStatus {
    if (preferences.customDanmuApiEndpoints.isNotEmpty) return '已配置';
    return preferences.hasBuiltInDandan ? '内置' : '未配置';
  }

  void _openDanmuServices(BuildContext context) {
    Navigator.of(context).push(CoveRoute<void>(
      preference: preferences.motionPreference,
      pageTransition: preferences.pageTransition,
      builder: (_) => DanmuApiEndpointsPage(preferences: preferences),
    ));
  }

  List<Widget> _syncTiles(BuildContext context) => [
    ..._calendarTiles(context),
    CoveSettingsTile(
      icon: Icons.translate_outlined,
      title: 'AI 字幕',
      subtitle: preferences.hasAiSubtitleApiKey ? '翻译服务已配置' : '翻译服务未配置',
      onTap: () => _openAiSubtitleSettings(context),
    ),
    CoveSettingsTile(
      icon: Icons.movie_filter_outlined,
      title: 'TMDB',
      subtitle: '资料服务密钥与连接',
      onTap: () => _openTmdbSettings(context),
    ),
    CoveSettingsTile(
      icon: Icons.sync_alt_outlined,
      title: context.l10n.text('Trakt 同步'),
      subtitle: _traktStatus,
      onTap: () => Navigator.of(context).pushNamed(AppRoutes.traktAccount),
    ),
    CoveSettingsTile(
      icon: Icons.sync_alt_outlined,
      title: 'Simkl 同步',
      subtitle: _simklStatus,
      onTap: () => Navigator.of(context).pushNamed(AppRoutes.simklAccount),
    ),
    CoveSettingsTile(
      icon: Icons.chat_bubble_outline,
      title: '弹弹Play',
      subtitle: _dandanStatus,
      onTap: () => _openDanmuServices(context),
    ),
    CoveSettingsTile(
      icon: Icons.phonelink_ring_outlined,
      title: context.l10n.text('局域网遥控'),
      subtitle: context.l10n.text('在同一网络中连接和控制播放器'),
      onTap: () => _openDestination(context, _SettingsDestination.lanRemote),
    ),
  ];

  void _openTmdbSettings(BuildContext context) {
    Navigator.of(context).push(
      CoveRoute<void>(
        preference: preferences.motionPreference,
        pageTransition: preferences.pageTransition,
        builder: (_) => TmdbSettingsPage(preferences: preferences),
      ),
    );
  }

  void _openAiSubtitleSettings(BuildContext context) {
    Navigator.of(context).push(
      CoveRoute<void>(
        preference: preferences.motionPreference,
        pageTransition: preferences.pageTransition,
        builder: (_) => AiSubtitleSettingsPage(preferences: preferences),
      ),
    );
  }

  List<Widget> _calendarTiles(BuildContext context) => [
    CoveSettingsSwitchTile(
      icon: Icons.animation_outlined,
      title: context.l10n.text('Bangumi 本周放送'),
      subtitle: context.l10n.text('有日期的分集进入时间线，其余节目保留周播清单'),
      value: preferences.calendarBangumiEnabled,
      onChanged: preferences.setCalendarBangumiEnabled,
    ),
    CoveSettingsTile(
      icon: Icons.alternate_email_outlined,
      title: context.l10n.text('Trakt 用户名（免登录）'),
      description: context.l10n.text('未连接 Trakt 时从公开在追列表获取剧集'),
      value: preferences.calendarPublicTraktUsername.isEmpty
          ? context.l10n.text('未设置')
          : preferences.calendarPublicTraktUsername,
      onTap: () => _editCalendarPublicTraktUsername(context),
    ),
    for (final source in CalendarServerSource.values)
      CoveSettingsSwitchTile(
        icon: switch (source) {
          CalendarServerSource.continueWatching => Icons.play_circle_outline,
          CalendarServerSource.recentHistory => Icons.history_outlined,
          CalendarServerSource.favorites => Icons.favorite_border,
        },
        title: context.l10n.text(switch (source) {
          CalendarServerSource.continueWatching => '继续观看的剧集',
          CalendarServerSource.recentHistory => '最近看过的剧集',
          CalendarServerSource.favorites => '收藏的剧集',
        }),
        value: preferences.calendarServerSources.contains(source),
        onChanged: (enabled) {
          final selected = {...preferences.calendarServerSources};
          if (enabled) {
            selected.add(source);
          } else {
            selected.remove(source);
          }
          preferences.setCalendarServerSources(selected);
        },
      ),
    CoveSettingsSwitchTile(
      icon: Icons.visibility_off_outlined,
      title: context.l10n.text('隐藏 Trakt 已看的剧集'),
      subtitle: context.l10n.text('按 Trakt 的分集观看记录筛选'),
      value: preferences.calendarHideWatched,
      onChanged: preferences.setCalendarHideWatched,
    ),
    CoveSettingsChoiceTile<int>(
      icon: Icons.history_outlined,
      title: context.l10n.text('追剧日历往前显示'),
      value: preferences.calendarPastDays,
      choices: const [
        CoveSettingsChoice(value: 0, label: '0 天'),
        CoveSettingsChoice(value: 7, label: '7 天'),
        CoveSettingsChoice(value: 14, label: '14 天'),
        CoveSettingsChoice(value: 30, label: '30 天'),
        CoveSettingsChoice(value: 60, label: '60 天'),
        CoveSettingsChoice(value: 90, label: '90 天'),
      ],
      onSelected: preferences.setCalendarPastDays,
    ),
    CoveSettingsChoiceTile<int>(
      icon: Icons.event_available_outlined,
      title: context.l10n.text('追剧日历往后显示'),
      value: preferences.calendarFutureDays,
      choices: const [
        CoveSettingsChoice(value: 7, label: '7 天'),
        CoveSettingsChoice(value: 14, label: '14 天'),
        CoveSettingsChoice(value: 30, label: '30 天'),
        CoveSettingsChoice(value: 60, label: '60 天'),
        CoveSettingsChoice(value: 90, label: '90 天'),
      ],
      onSelected: preferences.setCalendarFutureDays,
    ),
    CoveSettingsTile(
      icon: Icons.visibility_outlined,
      title: context.l10n.text('已隐藏的剧集'),
      description: context.l10n.format('{count} 部', {
        'count': preferences.calendarHiddenShows.length,
      }),
      enabled: preferences.calendarHiddenShows.isNotEmpty,
      onTap: () async {
        final hidden = preferences.calendarHiddenShows;
        final selected = await showCoveChoiceDialog<int>(
          context,
          title: '选择要恢复显示的剧集',
          value: hidden.keys.first,
          choices: [
            for (final entry in hidden.entries)
              CoveChoiceOption(value: entry.key, label: entry.value),
          ],
        );
        if (selected == null || !context.mounted) return;
        try {
          await preferences.showCalendarShow(selected);
        } on Object {
          if (context.mounted) {
            showCoveFeedback(
              context,
              '无法恢复剧集显示',
              severity: CoveFeedbackSeverity.error,
            );
          }
        }
      },
    ),
  ];

  Future<void> _editCalendarPublicTraktUsername(BuildContext context) async {
    final input = TextEditingController(
      text: preferences.calendarPublicTraktUsername,
    );
    final value = await showCoveDialog<String>(
      context,
      builder: (dialogContext) => CoveDialog(
        title: Text(context.l10n.text('Trakt 用户名（免登录）')),
        content: SizedBox(
          width: 420,
          child: CoveTextField(
            controller: input,
            placeholder: context.l10n.text('公开 Trakt 用户名，留空则关闭'),
          ),
        ),
        actions: [
          CoveDialogAction(
            label: context.l10n.text('取消'),
            onPressed: () => Navigator.pop(dialogContext),
          ),
          CoveDialogAction(
            label: context.l10n.text('保存'),
            tone: CoveButtonTone.filled,
            onPressed: () => Navigator.pop(dialogContext, input.text),
          ),
        ],
      ),
    );
    input.dispose();
    if (value == null) return;
    try {
      await preferences.setCalendarPublicTraktUsername(value);
    } on FormatException catch (error) {
      if (context.mounted) {
        showCoveFeedback(
          context,
          error.message,
          severity: CoveFeedbackSeverity.error,
        );
      }
    } on Object {
      if (context.mounted) {
        showCoveFeedback(
          context,
          context.l10n.text('无法保存 Trakt 用户名'),
          severity: CoveFeedbackSeverity.error,
        );
      }
    }
  }

  List<Widget> _dataTiles(BuildContext context) => [
    if (!isWindowsDesktop) ...[
      CoveSettingsChoiceTile<OfflineDownloadNetworkPolicy>(
        icon: Icons.wifi_outlined,
        title: context.l10n.text('下载网络'),
        value: preferences.offlineDownloadNetworkPolicy,
        choices: [
          CoveSettingsChoice(
            value: OfflineDownloadNetworkPolicy.wifiOnly,
            label: context.l10n.text('仅 Wi-Fi'),
          ),
          CoveSettingsChoice(
            value: OfflineDownloadNetworkPolicy.anyNetwork,
            label: context.l10n.text('任意网络'),
          ),
        ],
        onSelected: preferences.setOfflineDownloadNetworkPolicy,
      ),
      CoveSettingsChoiceTile<OfflineDownloadStorageReserve>(
        icon: Icons.sd_storage_outlined,
        title: context.l10n.text('下载保留空间'),
        value: preferences.offlineDownloadStorageReserve,
        choices: const [
          CoveSettingsChoice(
            value: OfflineDownloadStorageReserve.mb128,
            label: '128 MB',
          ),
          CoveSettingsChoice(
            value: OfflineDownloadStorageReserve.mb256,
            label: '256 MB',
          ),
          CoveSettingsChoice(
            value: OfflineDownloadStorageReserve.mb512,
            label: '512 MB',
          ),
          CoveSettingsChoice(
            value: OfflineDownloadStorageReserve.gb1,
            label: '1 GB',
          ),
          CoveSettingsChoice(
            value: OfflineDownloadStorageReserve.gb2,
            label: '2 GB',
          ),
          CoveSettingsChoice(
            value: OfflineDownloadStorageReserve.gb5,
            label: '5 GB',
          ),
          CoveSettingsChoice(
            value: OfflineDownloadStorageReserve.unlimited,
            label: 'Unlimited',
          ),
        ],
        onSelected: preferences.setOfflineDownloadStorageReserve,
      ),
      CoveSettingsTile(
        icon: Icons.download_outlined,
        title: context.l10n.text('离线下载'),
        subtitle: context.l10n.text('管理已下载和进行中的媒体'),
        onTap: () => Navigator.of(context).pushNamed(AppRoutes.downloads),
      ),
    ],
  ];

  List<Widget> _backupTiles(BuildContext context) => [
    CoveSettingsTile(
      icon: Icons.backup_outlined,
      title: context.l10n.text('备份与恢复'),
      subtitle: context.l10n.text('WebDAV 备份、恢复范围与会话授权'),
      onTap: () => Navigator.of(context).push(
        CoveRoute<void>(
          preference: preferences.motionPreference,
          pageTransition: preferences.pageTransition,
          builder: (_) => WebDavBackupPage(
            preferences: preferences,
            sessionController: sessionController,
          ),
        ),
      ),
    ),
  ];

  List<Widget> _aboutTiles(BuildContext context) => [
    CoveSettingsTile(
      icon: Icons.info_outline,
      title: context.l10n.text('关于 CovePlayer'),
      subtitle: context.l10n.text('版本、开源项目与应用说明'),
      onTap: () => Navigator.of(context).push(
        CoveRoute<void>(
          preference: preferences.motionPreference,
          pageTransition: preferences.pageTransition,
          builder: (_) => AboutPage(
            preferences: preferences,
            sessionController: sessionController,
          ),
        ),
      ),
    ),
  ];

  List<Widget> _diagnosticsTiles(BuildContext context) => [
    CoveSettingsTile(
      icon: Icons.troubleshoot_outlined,
      title: context.l10n.text('诊断中心'),
      subtitle: context.l10n.text('运行日志、播放问题与本地崩溃报告'),
      onTap: () => Navigator.of(context).push(
        CoveRoute<void>(
          preference: preferences.motionPreference,
          pageTransition: preferences.pageTransition,
          builder: (_) =>
              DiagnosticsCenterPage(sessionController: sessionController),
        ),
      ),
    ),
  ];
}
