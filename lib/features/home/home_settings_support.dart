part of 'home_page.dart';

Widget _settingsSectionForPlatform(BuildContext context, Widget section) {
  if (CoveDesignSystemScope.of(context) != CoveInterfaceStyle.cupertino ||
      isWindowsDesktop ||
      DeviceLayout.isTv(context)) {
    return section;
  }
  return cupertinoSettingsSectionDensity(section);
}

extension _SettingsTabExperiments on _SettingsTabState {
  List<Widget> _experimentTiles(BuildContext context) => [
    CoveSettingsSwitchTile(
      icon: Icons.verified_user_outlined,
      title: context.l10n.text('忽略 SSL 证书错误'),
      subtitle: context.l10n.text('允许服务器、播放和 WebDAV 使用自签名证书'),
      value: preferences.ignoreInvalidCertificates,
      onChanged: preferences.setIgnoreInvalidCertificates,
    ),
    ...androidPlaybackPlatformSettings(context, preferences),
  ];
}

class _ImageCacheTile extends StatefulWidget {
  const _ImageCacheTile();

  @override
  State<_ImageCacheTile> createState() => _ImageCacheTileState();
}

class _ImageCacheTileState extends State<_ImageCacheTile> {
  late Future<int> _cacheSize = CoveImageCacheManager.instance.cacheSizeBytes();

  Future<void> _clear() async {
    final l10n = context.l10n;
    final clear = await showCoveDialog<bool>(
      context,
      builder: (context) => CoveDialog(
        title: Text(l10n.text('清除图片缓存')),
        content: Text(l10n.text('已缓存的封面和背景图会在下次浏览时重新下载。')),
        actions: [
          CoveDialogAction(
            label: l10n.text('取消'),
            onPressed: () => Navigator.of(context).pop(false),
          ),
          CoveDialogAction(
            label: l10n.text('清除'),
            tone: CoveButtonTone.filled,
            onPressed: () => Navigator.of(context).pop(true),
          ),
        ],
      ),
    );
    if (clear != true) return;
    await CoveImageCacheManager.instance.emptyCache();
    if (!mounted) return;
    final cacheSize = CoveImageCacheManager.instance.cacheSizeBytes();
    setState(() {
      _cacheSize = cacheSize;
    });
    showCoveFeedback(context, l10n.text('图片缓存已清除'));
  }

  @override
  Widget build(BuildContext context) {
    final isCupertino =
        CoveDesignSystemScope.of(context) == CoveInterfaceStyle.cupertino;
    return FutureBuilder<int>(
      future: _cacheSize,
      builder: (context, snapshot) => CoveSettingsTile(
        icon: Icons.photo_library_outlined,
        title: context.l10n.text(isCupertino ? '图片缓存' : '清除图片缓存'),
        subtitle: snapshot.hasData
            ? _cacheSizeLabel(snapshot.data!)
            : context.l10n.text('正在统计…'),
        trailing: isCupertino
            ? Text(
                context.l10n.text('清理'),
                style: CoveCupertinoTypography.settingsTitle(context).copyWith(
                  fontWeight: FontWeight.w500,
                  color: CupertinoColors.systemRed.resolveFrom(context),
                ),
              )
            : null,
        onTap: _clear,
      ),
    );
  }
}

class _MediaDataCacheTile extends StatefulWidget {
  const _MediaDataCacheTile();

  @override
  State<_MediaDataCacheTile> createState() => _MediaDataCacheTileState();
}

class _MediaDataCacheTileState extends State<_MediaDataCacheTile> {
  late Future<int> _cacheSize = MediaSnapshotStore().cacheSizeBytes();

  Future<void> _clear() async {
    final l10n = context.l10n;
    final clear = await showCoveDialog<bool>(
      context,
      builder: (context) => CoveDialog(
        title: Text(l10n.text('清除媒体数据缓存')),
        content: Text(l10n.text('已缓存的首页、媒体库和详情数据会在下次浏览时重新获取。')),
        actions: [
          CoveDialogAction(
            label: l10n.text('取消'),
            onPressed: () => Navigator.of(context).pop(false),
          ),
          CoveDialogAction(
            label: l10n.text('清除'),
            tone: CoveButtonTone.filled,
            onPressed: () => Navigator.of(context).pop(true),
          ),
        ],
      ),
    );
    if (clear != true) return;
    await MediaSnapshotStore().clear();
    if (!mounted) return;
    final cacheSize = MediaSnapshotStore().cacheSizeBytes();
    setState(() {
      _cacheSize = cacheSize;
    });
    showCoveFeedback(context, l10n.text('媒体数据缓存已清除'));
  }

  @override
  Widget build(BuildContext context) {
    final isCupertino =
        CoveDesignSystemScope.of(context) == CoveInterfaceStyle.cupertino;
    return FutureBuilder<int>(
      future: _cacheSize,
      builder: (context, snapshot) => CoveSettingsTile(
        icon: Icons.delete_sweep_outlined,
        title: context.l10n.text(isCupertino ? '媒体数据缓存' : '清除媒体数据缓存'),
        subtitle: snapshot.hasData
            ? _cacheSizeLabel(snapshot.data!)
            : context.l10n.text('正在统计…'),
        trailing: isCupertino
            ? Text(
                context.l10n.text('清理'),
                style: CoveCupertinoTypography.settingsTitle(context).copyWith(
                  fontWeight: FontWeight.w500,
                  color: CupertinoColors.systemRed.resolveFrom(context),
                ),
              )
            : null,
        onTap: _clear,
      ),
    );
  }
}

class _CupertinoCacheSummarySection extends StatefulWidget {
  const _CupertinoCacheSummarySection({super.key, this.onCleared});

  final VoidCallback? onCleared;

  @override
  State<_CupertinoCacheSummarySection> createState() =>
      _CupertinoCacheSummarySectionState();
}

class _CupertinoCacheSummarySectionState
    extends State<_CupertinoCacheSummarySection> {
  late Future<int> _totalSize = _loadTotal();

  Future<int> _loadTotal() async {
    final results = await Future.wait<int>([
      CoveImageCacheManager.instance.cacheSizeBytes(),
      MediaSnapshotStore().cacheSizeBytes(),
    ]);
    return results[0] + results[1];
  }

  Future<void> _clearAll() async {
    final l10n = context.l10n;
    final clear = await showCoveDialog<bool>(
      context,
      builder: (context) => CoveDialog(
        title: Text(l10n.text('一键清理缓存')),
        content: Text(l10n.text('将清除所有已缓存的图片与媒体数据，不会影响服务器配置与观看记录。')),
        actions: [
          CoveDialogAction(
            label: l10n.text('取消'),
            onPressed: () => Navigator.of(context).pop(false),
          ),
          CoveDialogAction(
            label: l10n.text('清理'),
            tone: CoveButtonTone.filled,
            onPressed: () => Navigator.of(context).pop(true),
          ),
        ],
      ),
    );
    if (clear != true) return;
    await Future.wait<void>([
      CoveImageCacheManager.instance.emptyCache(),
      MediaSnapshotStore().clear(),
    ]);
    if (!mounted) return;
    if (widget.onCleared case final onCleared?) {
      onCleared();
    } else {
      final totalSize = _loadTotal();
      setState(() {
        _totalSize = totalSize;
      });
    }
    showCoveFeedback(context, l10n.text('全部缓存已清理'));
  }

  @override
  Widget build(BuildContext context) {
    final destructive = CupertinoColors.systemRed.resolveFrom(context);
    return FutureBuilder<int>(
      future: _totalSize,
      builder: (context, snapshot) => CoveSettingsSection(
        children: [
          CoveSettingsTile(
            icon: Icons.pie_chart_outline_rounded,
            title: context.l10n.text('缓存大小'),
            trailing: Text(
              snapshot.hasData
                  ? _cacheSizeLabel(snapshot.data!)
                  : context.l10n.text('正在统计…'),
              style: CoveCupertinoTypography.settingsValue(context),
            ),
          ),
          Semantics(
            button: true,
            label: context.l10n.text('一键清理'),
            child: InkWell(
              onTap: _clearAll,
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 48),
                child: Center(
                  child: Text(
                    context.l10n.text('一键清理'),
                    style: CoveCupertinoTypography.settingsTitle(context)
                        .copyWith(
                          fontWeight: FontWeight.w600,
                          color: destructive,
                        ),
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

class _SettingsDetailPage extends StatelessWidget {
  const _SettingsDetailPage({required this.title, required this.tiles});

  final String title;
  final List<Widget> tiles;

  @override
  Widget build(BuildContext context) => CoveSettingsPage(
    title: title,
    children: [
      _settingsSectionForPlatform(context, CoveSettingsSection(children: tiles)),
    ],
  );
}

class _CenteredSettingsContent extends StatelessWidget {
  const _CenteredSettingsContent({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.topLeft,
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 760),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      ),
    ),
  );
}

enum _SettingsDestination {
  appearance,
  layout,
  library,
  player,
  playback,
  picture,
  interaction,
  tracks,
  danmaku,
  streaming,
  mpv,
  exoPlayer,
  experiments,
  data,
  backup,
  sync,
  lanRemote,
  diagnostics,
  about,
}

const _wideSettingsDestinations = <_SettingsDestination>[
  _SettingsDestination.appearance,
  _SettingsDestination.library,
  _SettingsDestination.backup,
  _SettingsDestination.sync,
  _SettingsDestination.lanRemote,
  _SettingsDestination.interaction,
  _SettingsDestination.player,
  _SettingsDestination.streaming,
  _SettingsDestination.danmaku,
  _SettingsDestination.experiments,
  _SettingsDestination.about,
];

String _settingsDestinationTitle(_SettingsDestination destination) =>
    switch (destination) {
      _SettingsDestination.appearance => '主题',
      _SettingsDestination.layout => '显示与布局',
      _SettingsDestination.library => '媒体库',
      _SettingsDestination.player => '播放器',
      _SettingsDestination.playback => '播放行为',
      _SettingsDestination.picture => '画面与方向',
      _SettingsDestination.interaction => '交互',
      _SettingsDestination.tracks => '音频与字幕',
      _SettingsDestination.danmaku => '弹幕',
      _SettingsDestination.streaming => '网络与缓冲',
      _SettingsDestination.mpv => 'MPV 设置',
      _SettingsDestination.exoPlayer => 'ExoPlayer 设置',
      _SettingsDestination.experiments => '实验性',
      _SettingsDestination.data => '数据与隐私',
      _SettingsDestination.backup => '备份与恢复',
      _SettingsDestination.sync => '同步',
      _SettingsDestination.lanRemote => '局域网遥控',
      _SettingsDestination.diagnostics => '诊断中心',
      _SettingsDestination.about => '关于',
    };

String _settingsSearchPath(
  CoveLocalizations l10n,
  _SettingsDestination destination,
) {
  final rootGroup = switch (destination) {
    _SettingsDestination.appearance ||
    _SettingsDestination.layout ||
    _SettingsDestination.library ||
    _SettingsDestination.experiments ||
    _SettingsDestination.lanRemote => '常规设置',
    _SettingsDestination.player ||
    _SettingsDestination.playback ||
    _SettingsDestination.picture ||
    _SettingsDestination.interaction ||
    _SettingsDestination.tracks ||
    _SettingsDestination.danmaku ||
    _SettingsDestination.streaming ||
    _SettingsDestination.mpv ||
    _SettingsDestination.exoPlayer => '播放设置',
    _SettingsDestination.data ||
    _SettingsDestination.backup ||
    _SettingsDestination.sync => '数据',
    _SettingsDestination.diagnostics || _SettingsDestination.about => '其他',
  };
  return '${l10n.text(rootGroup)} › ${l10n.text(_settingsDestinationTitle(destination))}';
}

String _windowsSettingsSearchPath(
  CoveLocalizations l10n,
  _SettingsDestination destination,
) {
  final rootGroup = switch (destination) {
    _SettingsDestination.appearance ||
    _SettingsDestination.layout ||
    _SettingsDestination.library ||
    _SettingsDestination.backup ||
    _SettingsDestination.sync ||
    _SettingsDestination.data ||
    _SettingsDestination.lanRemote => '通用',
    _SettingsDestination.interaction ||
    _SettingsDestination.player ||
    _SettingsDestination.playback ||
    _SettingsDestination.picture ||
    _SettingsDestination.tracks ||
    _SettingsDestination.streaming ||
    _SettingsDestination.mpv ||
    _SettingsDestination.exoPlayer ||
    _SettingsDestination.danmaku ||
    _SettingsDestination.experiments => '播放器',
    _SettingsDestination.diagnostics || _SettingsDestination.about => '关于',
  };
  return '${l10n.text(rootGroup)} › ${l10n.text(_settingsDestinationTitle(destination))}';
}

IconData _settingsDestinationIcon(_SettingsDestination destination) =>
    switch (destination) {
      _SettingsDestination.appearance => Icons.palette_outlined,
      _SettingsDestination.layout => Icons.format_size_outlined,
      _SettingsDestination.library => Icons.photo_library_outlined,
      _SettingsDestination.player => Icons.play_circle_outline,
      _SettingsDestination.playback => Icons.play_circle_outline,
      _SettingsDestination.picture => Icons.aspect_ratio_outlined,
      _SettingsDestination.interaction => Icons.touch_app_outlined,
      _SettingsDestination.tracks => Icons.subtitles_outlined,
      _SettingsDestination.danmaku => Icons.comment_outlined,
      _SettingsDestination.streaming => Icons.network_check_outlined,
      _SettingsDestination.mpv => Icons.movie_filter_outlined,
      _SettingsDestination.exoPlayer => Icons.smart_display_outlined,
      _SettingsDestination.experiments => Icons.science_outlined,
      _SettingsDestination.data => Icons.backup_outlined,
      _SettingsDestination.backup => Icons.backup_outlined,
      _SettingsDestination.sync => Icons.sync_alt_outlined,
      _SettingsDestination.lanRemote => Icons.phonelink_ring_outlined,
      _SettingsDestination.diagnostics => Icons.troubleshoot_outlined,
      _SettingsDestination.about => Icons.info_outline,
    };

bool _isFirstInGroup(_SettingsDestination destination) =>
    destination == _SettingsDestination.interaction ||
    destination == _SettingsDestination.about;

String _settingsGroupLabel(_SettingsDestination destination) =>
    switch (destination) {
      _SettingsDestination.interaction => '播放器',
      _SettingsDestination.about => '关于',
      _ => '',
    };

class _SettingsMasterItem extends StatelessWidget {
  const _SettingsMasterItem({
    required this.destination,
    required this.selected,
    required this.onTap,
  });

  final _SettingsDestination destination;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final label = context.l10n.text(_settingsDestinationTitle(destination));
    final foreground = selected
        ? scheme.onSecondaryContainer
        : scheme.onSurface;
    final secondary = selected
        ? scheme.onSecondaryContainer.withValues(alpha: .76)
        : scheme.onSurfaceVariant;
    final item = Padding(
      padding: const EdgeInsets.symmetric(vertical: 1),
      child: CoveInteractiveSurface(
        onTap: onTap,
        semanticLabel: label,
        borderRadius: BorderRadius.circular(8),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: selected ? scheme.secondaryContainer : Colors.transparent,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 10, 10),
            child: Row(
              children: [
                Icon(_settingsDestinationIcon(destination), color: secondary),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    label,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                      color: foreground,
                      fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    return coveTvControl(
      context,
      groupId: 'settings-master',
      focusId: destination.name,
      onFocus: selected ? null : onTap,
      onActivate: onTap,
      borderRadius: BorderRadius.circular(8),
      child: item,
    );
  }
}

class _SettingsSearchDialog extends StatefulWidget {
  const _SettingsSearchDialog();

  @override
  State<_SettingsSearchDialog> createState() => _SettingsSearchDialogState();
}

class _SettingsSearchDialogState extends State<_SettingsSearchDialog> {
  final _query = TextEditingController();

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final needle = _query.text.trim().toLowerCase();
    final isCupertino =
        CoveDesignSystemScope.of(context) == CoveInterfaceStyle.cupertino;
    final cupertinoSettings = !kIsWeb &&
        defaultTargetPlatform == TargetPlatform.android &&
        !DeviceLayout.isTv(context) &&
        isCupertino;
    final settings = _settingsSearchEntries
        .where(
          (setting) =>
              (!isWindowsDesktop || setting.supportedOnWindows) &&
              (!setting.androidOnly ||
                  (!kIsWeb && defaultTargetPlatform == TargetPlatform.android)) &&
              (!setting.cupertinoOnly || cupertinoSettings) &&
              (!setting.materialOnly || !isCupertino) &&
              setting.matches(l10n, needle),
        )
        .toList();
    return CoveDialog(
      title: Text(l10n.text('搜索设置')),
      content: SizedBox(
        width: 420,
        height: (MediaQuery.sizeOf(context).height * .62)
            .clamp(260.0, 560.0)
            .toDouble(),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            CoveTextField(
              controller: _query,
              autofocus: true,
              prefix: const Icon(Icons.search_rounded),
              placeholder: l10n.text('主题、字幕、缓存…'),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 10),
            Expanded(
              child: settings.isEmpty
                  ? Center(
                      child: Text(
                        l10n.text('没有匹配的设置项'),
                        style: Theme.of(context).textTheme.bodyMedium,
                      ),
                    )
                  : ListView.builder(
                      itemCount: settings.length,
                      itemBuilder: (context, index) {
                        final setting = settings[index];
                        return CoveSettingsTile(
                          key: ValueKey('settings-search-${setting.id}'),
                          icon: _settingsDestinationIcon(setting.destination),
                          title: l10n.text(setting.title),
                          subtitle: cupertinoSettings
                              ? switch (setting.id) {
                                  'http2' || 'impeller' || 'cupertino-bottom-bar' ||
                                  'auto-open-last-library' || 'ignore-invalid-certificates' =>
                                    l10n.text('常规设置 · 通用'),
                                  'carousel-exclusion' || 'search-history' ||
                                  'search-technical-tags' || 'image-quality' => l10n.text('常规设置 · 展示'),
                                  'media-data-cache' || 'image-cache-limit' ||
                                  'clear-image-cache' => l10n.text('数据 · 缓存'),
                                  'audio-language' => l10n.text('播放设置 · 音频'),
                                  _ => switch (setting.destination) {
                                      _SettingsDestination.layout => l10n.text('常规设置 · 展示'),
                                      _SettingsDestination.player ||
                                      _SettingsDestination.playback ||
                                      _SettingsDestination.picture ||
                                      _SettingsDestination.interaction => l10n.text('播放设置 · 播放'),
                                      _SettingsDestination.tracks => l10n.text('播放设置 · 字幕'),
                                      _SettingsDestination.streaming => l10n.text('常规设置 · 通用'),
                                      _SettingsDestination.data => l10n.text('数据 · 下载'),
                                      _ => _settingsSearchPath(l10n, setting.destination),
                                    },
                                }
                              : isWindowsDesktop
                              ? _windowsSettingsSearchPath(l10n, setting.destination)
                              : _settingsSearchPath(l10n, setting.destination),
                          onTap: () => Navigator.of(context).pop(setting),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
      actions: const [],
    );
  }
}

/// A stable local index of settings that can be reached from the search UI.
/// The index is deliberately declared rather than inferred from widgets so
/// translations and routes remain explicit as settings evolve.
class _SettingsSearchEntry {
  const _SettingsSearchEntry({
    required this.id,
    required this.destination,
    required this.title,
    this.keywords = const [],
    this.supportedOnWindows = true,
    this.androidOnly = false,
    this.cupertinoOnly = false,
    this.materialOnly = false,
  });

  final String id;
  final _SettingsDestination destination;
  final String title;
  final List<String> keywords;
  final bool supportedOnWindows;
  final bool androidOnly;
  final bool cupertinoOnly;
  final bool materialOnly;

  bool matches(CoveLocalizations l10n, String needle) {
    if (needle.isEmpty) return true;
    return [
      l10n.text(title),
      ...keywords,
    ].join(' ').toLowerCase().contains(needle);
  }
}

const _settingsSearchEntries = <_SettingsSearchEntry>[
  _SettingsSearchEntry(
    id: 'lan-remote',
    destination: _SettingsDestination.lanRemote,
    title: '局域网遥控',
    keywords: ['remote', 'pair', 'qr', '遥控', '配对', '二维码'],
  ),
  _SettingsSearchEntry(
    id: 'player-picture',
    destination: _SettingsDestination.picture,
    title: '画面与方向',
    keywords: ['picture', 'orientation', 'resize', '画面', '方向', '缩放'],
  ),
  _SettingsSearchEntry(
    id: 'player-interaction',
    destination: _SettingsDestination.interaction,
    title: '交互',
    keywords: ['gesture', 'seek', 'double tap', '手势', '定位', '双击'],
  ),
  _SettingsSearchEntry(
    id: 'player-network',
    destination: _SettingsDestination.streaming,
    title: '网络与缓冲',
    keywords: ['network', 'bitrate', 'buffer', '网络', '码率', '缓冲'],
  ),
  _SettingsSearchEntry(
    id: 'player-mpv',
    destination: _SettingsDestination.mpv,
    title: 'MPV 设置',
    keywords: ['mpv', 'anime4k', 'shader'],
  ),
  _SettingsSearchEntry(
    id: 'player-exoplayer',
    destination: _SettingsDestination.exoPlayer,
    title: 'ExoPlayer 设置',
    keywords: ['exoplayer', 'media3', 'android'],
    supportedOnWindows: false,
    androidOnly: true,
  ),
  _SettingsSearchEntry(
    id: 'player-experiments',
    destination: _SettingsDestination.experiments,
    title: '实验室',
    keywords: ['experiment', '实验'],
  ),
  _SettingsSearchEntry(
    id: 'http2',
    destination: _SettingsDestination.experiments,
    title: '启用 HTTP/2',
    keywords: ['http2', 'http/2', '网络'],
    androidOnly: true,
  ),
  _SettingsSearchEntry(
    id: 'impeller',
    destination: _SettingsDestination.experiments,
    title: 'Impeller 渲染引擎',
    keywords: ['impeller', 'rendering', '渲染'],
    androidOnly: true,
  ),
  _SettingsSearchEntry(
    id: 'theme-mode',
    destination: _SettingsDestination.appearance,
    title: '主题模式',
    keywords: ['theme', 'light', 'dark', 'system', '浅色', '深色'],
  ),
  _SettingsSearchEntry(
    id: 'accent-color',
    destination: _SettingsDestination.appearance,
    title: '应用强调色',
    keywords: ['accent', 'color', 'palette', '颜色', '色板'],
    supportedOnWindows: false,
    materialOnly: true,
  ),
  _SettingsSearchEntry(
    id: 'amoled',
    destination: _SettingsDestination.appearance,
    title: 'AMOLED 深色模式',
    keywords: ['amoled', 'black', 'oled', '纯黑'],
    supportedOnWindows: false,
    materialOnly: true,
  ),
  _SettingsSearchEntry(
    id: 'app-language',
    destination: _SettingsDestination.appearance,
    title: '界面语言',
    keywords: ['language', 'locale', 'english', '中文', '语言'],
  ),
  _SettingsSearchEntry(
    id: 'material-dynamic-color',
    destination: _SettingsDestination.appearance,
    title: '系统动态色（Monet）',
    keywords: ['monet', 'dynamic color', 'wallpaper', '动态色', '系统颜色', '壁纸'],
    supportedOnWindows: false,
    materialOnly: true,
  ),
  _SettingsSearchEntry(
    id: 'material-palette',
    destination: _SettingsDestination.appearance,
    title: '色彩风格',
    keywords: [
      'palette',
      'tonal spot',
      'fidelity',
      'vibrant',
      'color',
      '色板',
      '配色',
    ],
    supportedOnWindows: false,
    materialOnly: true,
  ),
  _SettingsSearchEntry(
    id: 'color-spec',
    destination: _SettingsDestination.appearance,
    title: '色彩标准',
    keywords: ['color spec', 'material 2021', 'material 2025', '标准', '对比度'],
    supportedOnWindows: false,
    materialOnly: true,
  ),
  _SettingsSearchEntry(
    id: 'font-scale',
    destination: _SettingsDestination.layout,
    title: '字体大小',
    keywords: ['font', 'text', '字体', '文字'],
  ),
  _SettingsSearchEntry(
    id: 'poster-size',
    destination: _SettingsDestination.layout,
    title: '海报大小',
    keywords: ['poster', 'cover', '海报', '封面'],
  ),
  _SettingsSearchEntry(
    id: 'list-density',
    destination: _SettingsDestination.layout,
    title: '列表密度',
    keywords: ['density', 'compact', '列表', '紧凑'],
  ),
  _SettingsSearchEntry(
    id: 'auto-open-last-library',
    destination: _SettingsDestination.library,
    title: '启动时自动打开上次的服务器首页',
    keywords: ['last library', 'startup', 'open library', '上次媒体库', '启动', '媒体库'],
  ),
  _SettingsSearchEntry(
    id: 'navigation-layout',
    destination: _SettingsDestination.layout,
    title: '导航布局',
    keywords: ['navigation', 'bottom bar', 'side rail', '底栏', '侧栏'],
    supportedOnWindows: false,
    materialOnly: true,
  ),
  _SettingsSearchEntry(
    id: 'bottom-navigation-style',
    destination: _SettingsDestination.layout,
    title: '底栏样式',
    keywords: ['floating', 'navigation', '悬浮', '底栏'],
    supportedOnWindows: false,
    materialOnly: true,
  ),
  _SettingsSearchEntry(
    id: 'auto-hide-bottom-dock',
    destination: _SettingsDestination.layout,
    title: '自动隐藏底栏',
    keywords: ['dock', 'auto hide', 'navigation', '自动隐藏', '底部', '底栏'],
    supportedOnWindows: false,
    materialOnly: true,
  ),
  _SettingsSearchEntry(
    id: 'cupertino-bottom-bar',
    destination: _SettingsDestination.layout,
    title: '底栏行为',
    keywords: ['bottom bar', 'navigation', '底栏', '滚动隐藏', '折叠'],
    androidOnly: true,
    cupertinoOnly: true,
  ),
  _SettingsSearchEntry(
    id: 'motion',
    destination: _SettingsDestination.layout,
    title: '页面动效',
    keywords: ['motion', 'animation', '动效', '动画'],
  ),
  _SettingsSearchEntry(
    id: 'image-quality',
    destination: _SettingsDestination.library,
    title: '图片质量',
    keywords: ['image', 'quality', '图片', '封面', '流量'],
  ),
  _SettingsSearchEntry(
    id: 'carousel-exclusion',
    destination: _SettingsDestination.library,
    title: '轮播排除类型与分级',
    keywords: ['carousel', '轮播', '排除'],
  ),
  _SettingsSearchEntry(
    id: 'search-history',
    destination: _SettingsDestination.library,
    title: '保存搜索历史',
    keywords: ['search', 'history', '搜索', '历史'],
  ),
  _SettingsSearchEntry(
    id: 'search-technical-tags',
    destination: _SettingsDestination.library,
    title: '搜索结果显示媒体技术标签',
    keywords: ['search', '标签', '搜索', '媒体'],
  ),
  _SettingsSearchEntry(
    id: 'media-data-cache',
    destination: _SettingsDestination.library,
    title: '媒体数据缓存',
    keywords: ['cache', '数据', '缓存'],
  ),
  _SettingsSearchEntry(
    id: 'image-cache-limit',
    destination: _SettingsDestination.library,
    title: '图片缓存上限',
    keywords: ['cache', 'storage', '缓存', '容量'],
  ),
  _SettingsSearchEntry(
    id: 'clear-image-cache',
    destination: _SettingsDestination.library,
    title: '清除图片缓存',
    keywords: ['clear', 'cache', '清理', '缓存'],
  ),
  _SettingsSearchEntry(
    id: 'auto-play-next',
    destination: _SettingsDestination.playback,
    title: '自动连播',
    keywords: ['autoplay', 'next', '连播', '下一集'],
  ),
  _SettingsSearchEntry(
    id: 'danmaku',
    destination: _SettingsDestination.danmaku,
    title: '弹幕',
    keywords: ['danmaku', 'comment', 'barrage', '弹幕', '评论'],
  ),
  _SettingsSearchEntry(
    id: 'danmaku-api',
    destination: _SettingsDestination.danmaku,
    title: '弹幕 API URL',
    keywords: ['danmu api', 'danmaku api', 'url', '弹幕', '接口', '地址'],
  ),
  _SettingsSearchEntry(
    id: 'auto-skip-intro',
    destination: _SettingsDestination.playback,
    title: '片头策略',
    keywords: ['intro', 'skip', '片头', '跳过', '自动跳过'],
  ),
  _SettingsSearchEntry(
    id: 'auto-skip-outro',
    destination: _SettingsDestination.playback,
    title: '片尾策略',
    keywords: ['outro', 'skip', '片尾', '跳过', '自动跳过'],
  ),
  _SettingsSearchEntry(
    id: 'default-speed',
    destination: _SettingsDestination.playback,
    title: '默认倍速',
    keywords: ['speed', 'playback speed', '倍速'],
  ),
  _SettingsSearchEntry(
    id: 'long-press-speed',
    destination: _SettingsDestination.interaction,
    title: '长按临时倍速',
    keywords: ['long press', 'speed', '长按', '倍速'],
  ),
  _SettingsSearchEntry(
    id: 'resize-mode',
    destination: _SettingsDestination.picture,
    title: '默认画面缩放',
    keywords: ['resize', 'aspect', 'zoom', '画面', '缩放'],
  ),
  _SettingsSearchEntry(
    id: 'seek-step',
    destination: _SettingsDestination.interaction,
    title: '双击快进/快退',
    keywords: ['seek', 'rewind', 'forward', '快进', '快退'],
  ),
  _SettingsSearchEntry(
    id: 'seek-mode',
    destination: _SettingsDestination.interaction,
    title: '拖动定位',
    keywords: ['seek', 'scrub', '定位', '拖动'],
  ),
  _SettingsSearchEntry(
    id: 'rewind-seconds',
    destination: _SettingsDestination.interaction,
    title: '快退秒数',
    keywords: ['seek', 'rewind', 'seconds', '控制栏', '快退'],
  ),
  _SettingsSearchEntry(
    id: 'forward-seconds',
    destination: _SettingsDestination.interaction,
    title: '快进秒数',
    keywords: ['seek', 'forward', 'seconds', '控制栏', '快进'],
  ),
  _SettingsSearchEntry(
    id: 'overlay-duration',
    destination: _SettingsDestination.interaction,
    title: '控制栏停留时间',
    keywords: ['controls', 'overlay', 'timeout', '控制栏'],
  ),
  _SettingsSearchEntry(
    id: 'audio-language',
    destination: _SettingsDestination.tracks,
    title: '默认音频语言',
    keywords: ['audio', 'track', 'language', '音频', '音轨', '语言'],
  ),
  _SettingsSearchEntry(
    id: 'subtitle-language',
    destination: _SettingsDestination.tracks,
    title: '默认字幕语言',
    keywords: ['subtitle', 'language', '字幕', '语言'],
  ),
  _SettingsSearchEntry(
    id: 'subtitle-size',
    destination: _SettingsDestination.tracks,
    title: '字幕大小',
    keywords: ['subtitle', 'font', '字幕', '大小'],
  ),
  _SettingsSearchEntry(
    id: 'subtitle-position',
    destination: _SettingsDestination.tracks,
    title: '字幕位置',
    keywords: ['subtitle', 'position', '字幕', '位置'],
  ),
  _SettingsSearchEntry(
    id: 'subtitle-color',
    destination: _SettingsDestination.tracks,
    title: '字幕颜色',
    keywords: ['subtitle', 'color', '字幕', '颜色'],
  ),
  _SettingsSearchEntry(
    id: 'subtitle-opacity',
    destination: _SettingsDestination.tracks,
    title: '字幕透明度',
    keywords: ['subtitle', 'opacity', 'alpha', '字幕', '透明度'],
  ),
  _SettingsSearchEntry(
    id: 'subtitle-outline',
    destination: _SettingsDestination.tracks,
    title: '字幕描边',
    keywords: ['subtitle', 'outline', 'border', '字幕', '描边'],
  ),
  _SettingsSearchEntry(
    id: 'subtitle-shadow',
    destination: _SettingsDestination.tracks,
    title: '字幕阴影',
    keywords: ['subtitle', 'shadow', '字幕', '阴影'],
  ),
  _SettingsSearchEntry(
    id: 'subtitle-delay',
    destination: _SettingsDestination.mpv,
    title: '字幕延迟',
    keywords: ['subtitle', 'delay', 'mpv', '字幕', '延迟'],
  ),
  _SettingsSearchEntry(
    id: 'player-engine',
    destination: _SettingsDestination.player,
    title: '播放内核',
    keywords: ['engine', 'mpv', 'mdk', 'exoplayer', '内核'],
  ),
  _SettingsSearchEntry(
    id: 'mpv-buffer-preset',
    destination: _SettingsDestination.mpv,
    title: 'MPV 缓冲预设',
    keywords: ['mpv', 'buffer', 'cache', '缓冲'],
  ),
  _SettingsSearchEntry(
    id: 'exo-buffer-preset',
    destination: _SettingsDestination.exoPlayer,
    title: 'ExoPlayer 缓冲预设',
    keywords: ['exoplayer', 'media3', 'buffer', 'cache', '缓冲'],
    supportedOnWindows: false,
    androidOnly: true,
  ),
  _SettingsSearchEntry(
    id: 'playback-version-preference',
    destination: _SettingsDestination.playback,
    title: '首选版本',
    keywords: [
      'version',
      'quality',
      'direct play',
      'media source',
      '版本',
      '质量',
      '直放',
    ],
  ),
  _SettingsSearchEntry(
    id: 'wifi-bitrate',
    destination: _SettingsDestination.streaming,
    title: 'Wi-Fi 最大码率',
    keywords: ['wifi', 'bitrate', 'network', '码率', '网络'],
  ),
  _SettingsSearchEntry(
    id: 'mobile-bitrate',
    destination: _SettingsDestination.streaming,
    title: '移动网络最大码率',
    keywords: ['mobile', 'cellular', 'bitrate', '网络', '码率'],
    supportedOnWindows: false,
  ),
  _SettingsSearchEntry(
    id: 'anime4k',
    destination: _SettingsDestination.mpv,
    title: 'Anime4K 画质',
    keywords: ['anime4k', 'shader', '画质'],
  ),
  _SettingsSearchEntry(
    id: 'downloads',
    destination: _SettingsDestination.data,
    title: '离线下载',
    keywords: ['offline', 'download', '离线', '下载'],
    supportedOnWindows: false,
  ),
  _SettingsSearchEntry(
    id: 'offline-download-network',
    destination: _SettingsDestination.data,
    title: '下载网络',
    keywords: ['wifi', 'wi-fi', 'network', 'mobile', '网络', '流量', '下载'],
    supportedOnWindows: false,
  ),
  _SettingsSearchEntry(
    id: 'offline-download-storage-reserve',
    destination: _SettingsDestination.data,
    title: '下载保留空间',
    keywords: ['storage', 'space', 'reserve', '空间', '存储', '下载'],
    supportedOnWindows: false,
  ),
  _SettingsSearchEntry(
    id: 'ignore-invalid-certificates',
    destination: _SettingsDestination.experiments,
    title: '忽略 SSL 证书错误',
    keywords: ['ssl', 'tls', 'certificate', 'https', 'webdav', '证书', '安全'],
  ),
  _SettingsSearchEntry(
    id: 'backup',
    destination: _SettingsDestination.backup,
    title: '备份与恢复',
    keywords: ['backup', 'restore', 'webdav', '备份', '恢复'],
  ),
  _SettingsSearchEntry(
    id: 'trakt-sync',
    destination: _SettingsDestination.sync,
    title: '同步',
    keywords: ['sync', 'trakt', '同步', '已看', '账户'],
  ),
  _SettingsSearchEntry(
    id: 'diagnostics-center',
    destination: _SettingsDestination.diagnostics,
    title: '诊断中心',
    keywords: [
      'debug',
      'crash',
      'diagnostics',
      'sentry',
      '日志',
      '崩溃',
      '闪退',
      '诊断',
    ],
  ),
  _SettingsSearchEntry(
    id: 'about',
    destination: _SettingsDestination.about,
    title: '关于',
    keywords: ['about', 'version', 'license', '关于', '版本', '许可'],
  ),
];

String _maxBitrateLabel(int value) => '$value Mbps';

String _cacheSizeLabel(int bytes) {
  if (bytes < 1024) return '$bytes B';
  if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
  return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
}

String _trackLanguageLabel(TrackLanguagePreference value) => switch (value) {
  TrackLanguagePreference.system => '跟随媒体/系统默认',
  TrackLanguagePreference.chinese => '中文',
  TrackLanguagePreference.english => '英语',
  TrackLanguagePreference.japanese => '日语',
  TrackLanguagePreference.korean => '韩语',
};

List<CoveSettingsChoice<SubtitleAssOverride>> _assOverrideChoices(
  BuildContext context,
) => [
  CoveSettingsChoice(
    value: SubtitleAssOverride.no,
    label: context.l10n.text('保留原样'),
  ),
  CoveSettingsChoice(
    value: SubtitleAssOverride.yes,
    label: context.l10n.text('应用用户样式'),
  ),
  CoveSettingsChoice(
    value: SubtitleAssOverride.scale,
    label: context.l10n.text('只覆盖字号'),
  ),
  CoveSettingsChoice(
    value: SubtitleAssOverride.force,
    label: context.l10n.text('强制用户样式'),
  ),
  CoveSettingsChoice(
    value: SubtitleAssOverride.strip,
    label: context.l10n.text('移除内嵌样式'),
  ),
];

String _subtitleDelayLabel(int value) =>
    value == 0 ? '0 ms' : '${value > 0 ? '+' : ''}$value ms';

String _subtitleColorLabel(int value) => switch (value) {
  0xFFFFFFFF => '白色',
  0xFFFFFF00 => '黄色',
  0xFF00FFFF => '青色',
  0xFF00FF00 => '绿色',
  0xFFFF80AB => '粉色',
  _ => '#${(value & 0x00FFFFFF).toRadixString(16).padLeft(6, '0')}',
};

String _defaultOrientationLabel(PlayerDefaultOrientation value) =>
    switch (value) {
      PlayerDefaultOrientation.landscape => '固定横屏',
      PlayerDefaultOrientation.sensorLandscape => '传感器横屏',
      PlayerDefaultOrientation.portrait => '固定竖屏',
      PlayerDefaultOrientation.sensorPortrait => '传感器竖屏',
      PlayerDefaultOrientation.sensor => '传感器方向',
      PlayerDefaultOrientation.video => '跟随视频方向',
    };
