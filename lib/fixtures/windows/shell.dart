part of '../../main_windows_fixture.dart';

class _WindowsUiFixtureShell extends StatefulWidget {
  const _WindowsUiFixtureShell({this.page, this.state});

  final String? page;
  final WindowsUiFixtureState? state;

  @override
  State<_WindowsUiFixtureShell> createState() => _WindowsUiFixtureShellState();
}

class _WindowsUiFixtureShellState extends State<_WindowsUiFixtureShell> {
  late final WindowsUiFixtureState _state;
  late final String? _page;
  String? _submittedSearchQuery;
  bool _submittedSearchUsesServerScope = false;
  late bool _settingsSearchVisible;
  late int _selectedIndex;
  late int _selectedServerIndex;
  late CoveWindowsMediaCategory _mediaCategory;
  late String _selectedMediaSource;
  bool _startupDialogScheduled = false;
  late final _FixtureSessionController _fixtureSessionController;

  @override
  void initState() {
    super.initState();
    _state = widget.state ?? _parseState();
    _page = widget.page ?? Platform.environment['COVE_FIXTURE_PAGE'];
    _settingsSearchVisible = _page == 'settingsSearch';
    _selectedServerIndex = 0;
    _fixtureSessionController = _FixtureSessionController();
    _selectedIndex = switch (_page) {
      'favorites' => 1,
      'aggregate' || 'search' => 2,
      'settings' || 'settingsSearch' => 3,
      _ => 0,
    };
    _mediaCategory = switch (_page) {
      'localMedia' || 'remoteMedia' => CoveWindowsMediaCategory.files,
      _ => CoveWindowsMediaCategory.online,
    };
    _selectedMediaSource = switch (_page) {
      'remoteMedia' => 'remote',
      _ => 'local',
    };
  }

  @override
  void dispose() {
    _fixtureSessionController.dispose();
    super.dispose();
  }

  WindowsUiFixtureState _parseState() {
    final value = Platform.environment['COVE_FIXTURE_STATE'];
    return WindowsUiFixtureState.values.firstWhere(
      (state) => state.name == value,
      orElse: () => WindowsUiFixtureState.online,
    );
  }

  Server get _selectedServer => windowsUiFixtureServers[_selectedServerIndex];

  void _selectServer(int index) {
    if (index == _selectedServerIndex) return;
    setState(() {
      _selectedServerIndex = index;
      _selectedIndex = 0;
      _mediaCategory = CoveWindowsMediaCategory.online;
    });
  }

  void _selectMediaCategory(CoveWindowsMediaCategory category) {
    if (_mediaCategory == category) return;
    setState(() => _mediaCategory = category);
  }

  @override
  Widget build(BuildContext context) {
    _scheduleStartupDialog(context);
    final destinations = <CoveNavigationDestination>[
      const CoveNavigationDestination(
        icon: Icons.home_outlined,
        selectedIcon: Icons.home,
        label: '首页',
      ),
      const CoveNavigationDestination(
        icon: Icons.favorite_border,
        selectedIcon: Icons.favorite,
        label: '收藏',
      ),
      const CoveNavigationDestination(
        icon: Icons.travel_explore_outlined,
        selectedIcon: Icons.travel_explore,
        label: '聚合视界',
      ),
      const CoveNavigationDestination(
        icon: Icons.settings_outlined,
        selectedIcon: Icons.settings,
        label: '设置',
      ),
    ];
    final servers = [
      for (var index = 0; index < windowsUiFixtureServers.length; index++)
        _serverDestination(context, index),
    ];
    final child = _buildPage();
    final leading = ClipRSuperellipse(
      borderRadius: BorderRadius.circular(8),
      child: Image.asset(
        'assets/images/cove_logo.jpg',
        width: 34,
        height: 34,
        fit: BoxFit.cover,
      ),
    );
    final fluentDestinations = <CoveNavigationDestination>[
      destinations[2],
      destinations.last,
    ];
    final fluentSelectedIndex = switch (_selectedIndex) {
      2 => 0,
      3 => 1,
      _ => null,
    };
    return CoveWindowsNavigationView(
      selectedIndex: fluentSelectedIndex,
      onSelected: (index) => setState(() {
        _selectedIndex = index == 0 ? 2 : 3;
        _mediaCategory = CoveWindowsMediaCategory.online;
      }),
      destinations: fluentDestinations,
      title: 'CovePlayer',
      leading: leading,
      onSearch: _mediaCategory == CoveWindowsMediaCategory.online
          ? _showSearch
          : null,
      searchPlaceholder: _mediaCategory == CoveWindowsMediaCategory.online
          ? _selectedIndex <= 1
                ? '搜索 ${_selectedServer.displayName}'
                : '搜索全部服务器'
          : null,
      mediaCategory: _mediaCategory,
      onMediaCategoryChanged: _selectMediaCategory,
      servers: servers,
      serverSectionLabel: '${_selectedServer.displayName} 分区',
      serverSectionDestinations: [
        CoveWindowsServerSectionDestination(
          id: 'home',
          label: '首页',
          icon: Icons.home_outlined,
          selected:
              _mediaCategory == CoveWindowsMediaCategory.online &&
              _selectedIndex == 0,
          onSelected: () => setState(() {
            _selectedIndex = 0;
            _mediaCategory = CoveWindowsMediaCategory.online;
          }),
        ),
        CoveWindowsServerSectionDestination(
          id: 'favorites',
          label: '我的收藏',
          icon: Icons.favorite_border,
          selected:
              _mediaCategory == CoveWindowsMediaCategory.online &&
              _selectedIndex == 1,
          onSelected: () => setState(() {
            _selectedIndex = 1;
            _mediaCategory = CoveWindowsMediaCategory.online;
          }),
        ),
      ],
      mediaSourceSectionLabel: '服务列表',
      mediaSourceDestinations: [
        CoveWindowsMediaSourceDestination(
          id: 'local',
          label: '本地媒体',
          icon: Icons.folder_outlined,
          selected:
              _mediaCategory == CoveWindowsMediaCategory.files &&
              _selectedMediaSource == 'local',
          onSelected: () => setState(() {
            _mediaCategory = CoveWindowsMediaCategory.files;
            _selectedMediaSource = 'local';
          }),
        ),
        CoveWindowsMediaSourceDestination(
          id: 'remote',
          label: '远程媒体',
          icon: Icons.cloud_outlined,
          selected:
              _mediaCategory == CoveWindowsMediaCategory.files &&
              _selectedMediaSource == 'remote',
          onSelected: () => setState(() {
            _mediaCategory = CoveWindowsMediaCategory.files;
            _selectedMediaSource = 'remote';
          }),
        ),
      ],
      onlineMediaActions: [
        CoveMenuAction(
          label: 'Emby',
          icon: Icons.dns_outlined,
          onPressed: () => _showFixtureMessage(context, 'fixture 不会写入 Emby 配置'),
        ),
        CoveMenuAction(
          label: 'Jellyfin',
          icon: Icons.dns_outlined,
          onPressed: () =>
              _showFixtureMessage(context, 'fixture 不会写入 Jellyfin 配置'),
        ),
      ],
      fileServiceActions: [
        CoveMenuAction(
          label: '本地文件夹',
          icon: Icons.create_new_folder_outlined,
          onPressed: () => _showFixtureMessage(context, 'fixture 不会打开文件夹选择器'),
        ),
        CoveMenuAction(
          label: 'WebDAV',
          icon: Icons.cloud_outlined,
          onPressed: () =>
              _showFixtureMessage(context, 'fixture 不会写入 WebDAV 配置'),
        ),
        CoveMenuAction(
          label: 'SMB',
          icon: Icons.storage_outlined,
          onPressed: () => _showFixtureMessage(context, 'fixture 不会写入 SMB 配置'),
        ),
      ],
      footerDestination: fluentDestinations.last,
      child: child,
    );
  }

  CoveWindowsServerDestination _serverDestination(
    BuildContext context,
    int index,
  ) {
    final server = windowsUiFixtureServers[index];
    final isOffline = _state == WindowsUiFixtureState.offline && index == 1;
    final isLoading = _state == WindowsUiFixtureState.loading;
    return CoveWindowsServerDestination(
      id: server.id,
      label: server.displayName,
      subtitle: isLoading
          ? '检测中'
          : isOffline
          ? '离线'
          : '在线',
      tooltip: server.hostName,
      reachable: isLoading ? null : !isOffline,
      selected:
          _mediaCategory == CoveWindowsMediaCategory.online &&
          _selectedServerIndex == index,
      icon: Image.asset(
        server.kind == ServerKind.emby
            ? 'assets/images/servers/emby.png'
            : 'assets/images/servers/jellyfin.png',
        width: 20,
        height: 20,
      ),
      menuActions: [
        CoveMenuAction(
          label: '编辑服务器',
          icon: Icons.edit_outlined,
          onPressed: () => _showServerEditor(context, server),
        ),
        CoveMenuAction(
          label: '更换图标',
          icon: Icons.image_outlined,
          onPressed: () => _showServerIcons(context, server),
        ),
        CoveMenuAction(
          label: '服务器配置',
          icon: Icons.tune_rounded,
          onPressed: () => _showFixtureMessage(context, '已打开服务器配置'),
        ),
        CoveMenuAction(
          label: '媒体库信息',
          icon: Icons.bar_chart_rounded,
          onPressed: () => _showFixtureMessage(context, '已打开媒体库信息'),
        ),
        CoveMenuAction(
          label: '管理服务器线路',
          icon: Icons.route_outlined,
          onPressed: () => _showServerRoutes(context, server),
        ),
        CoveMenuAction(
          label: '重新登录',
          icon: Icons.refresh_rounded,
          separatorBefore: true,
          onPressed: () => _showFixtureMessage(context, '登录状态已刷新'),
        ),
        CoveMenuAction(
          label: '复制服务器地址',
          icon: Icons.copy_rounded,
          onPressed: () => _showFixtureMessage(context, '服务器地址已复制'),
        ),
        CoveMenuAction(
          label: '修改备注',
          icon: Icons.edit_note_rounded,
          separatorBefore: true,
          onPressed: () => _showFixtureMessage(context, 'fixture 备注已更新'),
        ),
        CoveMenuAction(
          label: '设为私密',
          icon: Icons.lock_outline_rounded,
          onPressed: () => _showFixtureMessage(context, 'fixture 私密状态已更新'),
        ),
        CoveMenuAction(
          label: '修改密码',
          icon: Icons.password_rounded,
          onPressed: () => _showFixtureMessage(context, 'fixture 不保存密码'),
        ),
        CoveMenuAction(
          label: '上移',
          icon: Icons.arrow_upward_rounded,
          separatorBefore: true,
          onPressed: index == 0
              ? null
              : () => _showFixtureMessage(context, 'fixture 顺序已更新'),
        ),
        CoveMenuAction(
          label: '下移',
          icon: Icons.arrow_downward_rounded,
          onPressed: index == windowsUiFixtureServers.length - 1
              ? null
              : () => _showFixtureMessage(context, 'fixture 顺序已更新'),
        ),
        CoveMenuAction(
          label: '删除服务器',
          icon: Icons.delete_outline,
          destructive: true,
          separatorBefore: true,
          onPressed: () => _showFixtureMessage(context, 'fixture 不会删除数据'),
        ),
      ],
      onSelected: () => _selectServer(index),
    );
  }

  Widget _buildPage() {
    if (_mediaCategory == CoveWindowsMediaCategory.files) {
      return _FixtureMediaSourcePage(source: _selectedMediaSource);
    }
    if (_submittedSearchQuery != null) {
      return _FixtureSearchPage(
        state: _state,
        initialQuery: _submittedSearchQuery!,
        scopeLabel: _submittedSearchUsesServerScope
            ? _selectedServer.displayName
            : '全部服务器',
      );
    }
    if (_settingsSearchVisible) {
      return _FixtureSettingsSearchPage(state: _state);
    }
    if (_page == 'search') {
      return _FixtureSearchPage(state: _state);
    }
    if (_page == 'detail') {
      return _FixtureDetailPage(server: _selectedServer, state: _state);
    }
    if (_page == 'library') {
      return _FixtureLibraryPage(server: _selectedServer, state: _state);
    }
    return IndexedStack(
      index: _selectedIndex,
      children: [
        _FixtureHomePage(server: _selectedServer, state: _state),
        _FixtureFavoritesPage(server: _selectedServer, state: _state),
        _FixtureAggregatePage(state: _state),
        _FixtureSettingsPage(
          state: _state,
          onSearch: () => setState(() => _settingsSearchVisible = true),
        ),
      ],
    );
  }

  void _showSearch(String query) => setState(() {
    _submittedSearchQuery = query.trim();
    _submittedSearchUsesServerScope = _selectedIndex <= 1;
  });

  void _scheduleStartupDialog(BuildContext context) {
    if (_startupDialogScheduled ||
        !const {'serverEdit', 'serverRoutes', 'serverIcons'}.contains(_page)) {
      return;
    }
    _startupDialogScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      switch (_page) {
        case 'serverEdit':
          unawaited(_showServerEditor(context, _selectedServer));
        case 'serverRoutes':
          unawaited(_showServerRoutes(context, _selectedServer));
        case 'serverIcons':
          unawaited(_showServerIcons(context, _selectedServer));
      }
    });
  }

  Future<void> _showServerEditor(BuildContext context, Server server) =>
      showCoveDialog<void>(
        context,
        builder: (_) => LoginPage(
          sessionController: _fixtureSessionController,
          windowsDialog: true,
          initialServer: server,
          initialSavedPassword: 'fixture-only-placeholder',
          savedPasswordLoaded: true,
        ),
      );

  Future<void> _showServerRoutes(BuildContext context, Server server) =>
      showCoveDialog<void>(
        context,
        builder: (_) => _FixtureServerRoutesDialog(server: server),
      );

  Future<void> _showServerIcons(BuildContext context, Server server) =>
      showCoveDialog<void>(
        context,
        builder: (_) => _FixtureServerIconDialog(server: server),
      );

  void _showFixtureMessage(BuildContext context, String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }
}

class _FixtureSessionController extends SessionController {
  _FixtureSessionController() : super(SessionStore(), ServerAuthenticator());

  @override
  Future<Server> testConnection({
    required ServerKind kind,
    required String serverUrl,
    required String username,
    required String password,
    Server? existing,
  }) async => windowsUiFixtureServers.first.copyWith(
    url: serverUrl,
    originUrl: serverUrl,
    userName: username,
  );

  @override
  Future<Server> updateCredentials(
    Server server, {
    required ServerKind kind,
    required String serverUrl,
    required String username,
    required String password,
  }) async =>
      server.copyWith(url: serverUrl, originUrl: serverUrl, userName: username);

  @override
  Future<void> updateServerName(Server server, String value) async {}
}
