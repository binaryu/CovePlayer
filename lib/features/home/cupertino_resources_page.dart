import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart' as material;

import '../../app/cove_cupertino_design.dart';
import '../../app/cove_feedback.dart';
import '../../app/cove_localizations.dart';
import '../../app/cove_modal.dart';
import '../../app/cove_motion.dart';
import '../../app/device_capabilities.dart';
import '../../core/cache/cove_image_cache_manager.dart';
import '../../core/storage/app_preferences.dart';
import '../../ui/apple_material.dart';
import '../../ui/cove_cupertino_switch.dart';
import '../../ui/shape.dart';
import '../../ui/typography.dart';
import '../library/local_media_state_store.dart';
import '../library/media_server_repository.dart';
import '../library/remote_media_connection.dart';
import '../library/remote_media_page.dart'
    show openRemoteMediaConnection, showRemoteConnectionEditor;
import '../servers/server.dart';
import '../servers/server_icon_cache.dart';
import '../servers/session_controller.dart';
import 'cupertino_home_components.dart';
import 'server_library_summary_controller.dart';

enum _ResourceLayout { grid, list, folder }

double _resourceTextScale(BuildContext context) {
  final scaler = MediaQuery.textScalerOf(context);
  return math.max(
    1.0,
    math.max(scaler.scale(11.5) / 11.5, scaler.scale(15) / 15),
  );
}

double _resourceServerListHeight(BuildContext context, Server server) =>
    (server.note.trim().isEmpty ? 84.0 : 102.0) * _resourceTextScale(context);

double _resourceFileListHeight(BuildContext context) =>
    78.0 * _resourceTextScale(context);

const _resourceServerGridMainSpacing = 12.0;
const _resourceServerGridCrossSpacing = 12.0;
const _resourceMenuWidth = 220.0;
const _resourceMenuRowHeight = 44.0;

double _resourceMenuWidthFor(BuildContext context) {
  final available = math.max(0.0, MediaQuery.sizeOf(context).width - 24);
  final desired =
      _resourceMenuWidth * math.min(_resourceTextScale(context), 1.4);
  return math.min(available, desired);
}

double _resourceMenuEstimatedHeight(BuildContext context, int rows) {
  final rowHeight = math.max(
    _resourceMenuRowHeight,
    MediaQuery.textScalerOf(context).scale(15) * 1.25 + 16,
  );
  return rows * rowHeight + 28;
}

enum _ResourceMenuAction {
  grid,
  list,
  folder,
  search,
  hideFolderFilter,
  statistics,
  lastOpened,
  hiddenSpace,
  batchImport,
}

enum _ServerMenuAction {
  reauthenticate,
  edit,
  routes,
  icon,
  statistics,
  configuration,
  private,
  delete,
}

enum _RemoteCardAction { open, edit, delete }

enum _ResourceSettingsAction {
  reauthenticate,
  password,
  note,
  folder,
  aggregation,
}

enum _ResourceAddAction { webDav, smb, emby, jellyfin, local }

class CupertinoResourcesPage extends StatefulWidget {
  const CupertinoResourcesPage({
    super.key,
    required this.session,
    required this.preferences,
    required this.onOpen,
    required this.onAddServer,
    required this.onBatchImport,
    required this.onAddLocal,
    required this.onLocal,
    required this.onRemote,
    required this.onEditServer,
    required this.onChangeServerIcon,
    required this.onShowServerStatistics,
    required this.onServerRoutes,
    required this.onChangeServerPassword,
    required this.onReauthenticate,
    required this.onNote,
    required this.onFolder,
    required this.onPrivate,
    required this.onDeleteServer,
  });

  final SessionController session;
  final AppPreferences preferences;
  final Future<void> Function(Server server) onOpen;
  final Future<void> Function(ServerKind kind) onAddServer;
  final Future<void> Function() onBatchImport;
  final Future<void> Function() onAddLocal;
  final Future<void> Function() onLocal;
  final Future<void> Function({RemoteMediaProtocol? addProtocol}) onRemote;
  final Future<void> Function(Server server) onEditServer;
  final Future<void> Function(Server server) onChangeServerIcon;
  final Future<void> Function(Server server) onShowServerStatistics;
  final Future<void> Function(Server server) onServerRoutes;
  final Future<void> Function(Server server) onChangeServerPassword;
  final Future<void> Function(Server server) onReauthenticate;
  final Future<void> Function(Server server) onNote;
  final Future<void> Function(Server server) onFolder;
  final Future<void> Function(Server server, bool value) onPrivate;
  final Future<void> Function(Server server) onDeleteServer;

  @override
  State<CupertinoResourcesPage> createState() => _CupertinoResourcesPageState();
}

class _CupertinoResourcesPageState extends State<CupertinoResourcesPage> {
  static const _unclassifiedFolder = '__unclassified__';
  static const _filesFolder = '__files__';

  var _refreshing = false;
  var _supplementaryLoading = true;
  Object? _supplementaryError;
  late _ResourceLayout _layout;
  String? _selectedFolderKey;
  String? _quickFolderKey;
  final _searchController = TextEditingController();
  late bool _searchVisible;
  final _serverSummaries = <String, _ResourceServerSummary>{};
  List<String>? _dragServerOrder;
  String? _draggingServerId;
  final _localMediaStateStore = LocalMediaStateStore();
  final _remoteMediaConnectionStore = RemoteMediaConnectionStore();
  String? _localMediaRoot;
  List<RemoteMediaConnection> _remoteMediaConnections = const [];

  @override
  void initState() {
    super.initState();
    _layout = widget.preferences.serverListLayout == ServerListLayout.list
        ? _ResourceLayout.list
        : _ResourceLayout.grid;
    _searchVisible = widget.preferences.showResourceSearch;
    _loadSupplementarySources();
  }

  @override
  void didUpdateWidget(covariant CupertinoResourcesPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    _removeStaleSummaries();
  }

  @override
  void dispose() {
    for (final summary in _serverSummaries.values) {
      summary.dispose();
    }
    _searchController.dispose();
    super.dispose();
  }

  void _removeStaleSummaries() {
    final servers = {
      for (final server in widget.session.servers) server.id: server,
    };
    _serverSummaries.removeWhere((id, summary) {
      final server = servers[id];
      if (server != null && summary.matches(server)) return false;
      summary.dispose();
      return true;
    });
  }

  Future<bool> _loadSupplementarySources({bool showLoading = true}) async {
    if (showLoading && mounted) {
      setState(() => _supplementaryLoading = true);
    }
    String? localRoot;
    List<RemoteMediaConnection>? remoteConnections;
    Object? error;
    var localLoaded = false;
    var remoteLoaded = false;
    try {
      localRoot = await _localMediaStateStore.readLastRoot();
      localLoaded = true;
    } on Object catch (caught) {
      error = caught;
    }
    try {
      remoteConnections = await _remoteMediaConnectionStore.read();
      remoteLoaded = true;
    } on Object catch (caught) {
      error ??= caught;
    }
    if (!mounted) return false;
    setState(() {
      if (localLoaded) _localMediaRoot = localRoot;
      if (remoteLoaded) _remoteMediaConnections = remoteConnections!;
      _supplementaryLoading = false;
      _supplementaryError = error;
    });
    return error == null;
  }

  Future<void> _openLocal() async {
    await widget.onLocal();
    await _loadSupplementarySources();
  }

  Future<void> _openRemoteConnection(RemoteMediaConnection connection) async {
    await openRemoteMediaConnection(
      context,
      connection: connection,
      preferences: widget.preferences,
    );
    await _loadSupplementarySources(showLoading: false);
  }

  Future<void> _editRemoteConnection({
    RemoteMediaProtocol? protocol,
    RemoteMediaConnection? connection,
  }) async {
    final targetProtocol = connection?.protocol ?? protocol!;
    final saved = await showRemoteConnectionEditor(
      context,
      protocol: targetProtocol,
      preferences: widget.preferences,
      initialValue: connection,
    );
    if (saved == null || !mounted) return;
    try {
      await _remoteMediaConnectionStore.upsert(saved);
      await _loadSupplementarySources(showLoading: false);
      if (mounted) {
        showCoveFeedback(
          context,
          context.l10n.text(connection == null ? '远程媒体已添加' : '远程媒体已更新'),
          severity: CoveFeedbackSeverity.success,
        );
      }
    } on Object {
      if (mounted) {
        showCoveFeedback(
          context,
          context.l10n.text('无法保存远程媒体连接'),
          severity: CoveFeedbackSeverity.error,
        );
      }
    }
  }

  Future<void> _removeRemoteConnection(RemoteMediaConnection connection) async {
    final confirmed = await showCoveConfirmationDialog(
      context,
      title: context.l10n.text('删除远程媒体'),
      message: context.l10n.format('确定删除 {name}？本地收藏和观看记录不会自动合并到其他连接。', {
        'name': connection.name,
      }),
      confirmLabel: context.l10n.text('删除'),
      icon: material.Icons.delete_outline_rounded,
    );
    if (!confirmed || !mounted) return;
    await _remoteMediaConnectionStore.remove(connection.id);
    await _loadSupplementarySources(showLoading: false);
  }

  void _beginServerDrag(String serverId) {
    setState(() {
      _draggingServerId = serverId;
      _dragServerOrder = [
        for (final server in widget.session.servers) server.id,
      ];
    });
  }

  void _previewServerReorder(String sourceId, String targetId) {
    final order = _dragServerOrder;
    if (_draggingServerId != sourceId || order == null) return;
    final sourceIndex = order.indexOf(sourceId);
    final targetIndex = order.indexOf(targetId);
    if (sourceIndex < 0 || targetIndex < 0 || sourceIndex == targetIndex) {
      return;
    }
    setState(() {
      final moved = order.removeAt(sourceIndex);
      order.insert(targetIndex, moved);
    });
  }

  void _cancelServerDrag() {
    if (_dragServerOrder == null && _draggingServerId == null) return;
    setState(() {
      _dragServerOrder = null;
      _draggingServerId = null;
    });
  }

  Future<void> _commitServerDrag() async {
    final order = _dragServerOrder;
    if (order == null) return;
    setState(() => _draggingServerId = null);
    try {
      await widget.session.setServerOrder(order);
    } on Object {
      if (mounted) {
        showCoveFeedback(
          context,
          '无法保存服务器顺序',
          severity: CoveFeedbackSeverity.error,
        );
      }
    } finally {
      if (mounted) setState(() => _dragServerOrder = null);
    }
  }

  Future<void> _refresh() async {
    if (_refreshing) return;
    setState(() => _refreshing = true);
    try {
      await Future.wait(
        List<Server>.of(widget.session.servers).map((server) async {
          try {
            await widget.session.refresh(server);
          } on Object {
            // 单个服务器刷新失败由卡片各自展示状态。
          }
        }),
      );
      await _loadSupplementarySources(showLoading: false);
    } finally {
      if (mounted) {
        _removeStaleSummaries();
        for (final summary in _serverSummaries.values) {
          summary.refresh();
        }
        setState(() => _refreshing = false);
      }
    }
  }

  Future<void> _showMenu(BuildContext anchorContext) async {
    final box = anchorContext.findRenderObject();
    if (box is! RenderBox || !box.hasSize) return;
    final anchor = box.localToGlobal(Offset.zero) & box.size;
    final reducedMotion =
        CoveMotionScope.preferenceOf(context) == AppMotionPreference.reduced;
    final selected = CoveCupertinoLayout.usesAndroidStyle(context)
        ? await showCoveCupertinoAnchoredMenu<_ResourceMenuAction>(
            context,
            anchorContext: anchorContext,
            barrierLabel: context.l10n.text('关闭资源选项'),
            items: [
              CoveCupertinoAnchoredMenuItem(
                value: _ResourceMenuAction.grid,
                icon: CupertinoIcons.square_grid_2x2,
                label: context.l10n.text('网格视图'),
                selected: _layout == _ResourceLayout.grid,
              ),
              CoveCupertinoAnchoredMenuItem(
                value: _ResourceMenuAction.list,
                icon: CupertinoIcons.list_bullet,
                label: context.l10n.text('列表视图'),
                selected: _layout == _ResourceLayout.list,
              ),
              CoveCupertinoAnchoredMenuItem(
                value: _ResourceMenuAction.folder,
                icon: CupertinoIcons.folder,
                label: context.l10n.text('标签夹视图'),
                selected: _layout == _ResourceLayout.folder,
              ),
              CoveCupertinoAnchoredMenuItem(
                value: _ResourceMenuAction.search,
                icon: CupertinoIcons.search,
                label: context.l10n.text('显示资源搜索'),
                selected: _searchVisible,
                separatorBefore: true,
              ),
              CoveCupertinoAnchoredMenuItem(
                value: _ResourceMenuAction.hideFolderFilter,
                icon: CupertinoIcons.eye_slash,
                label: context.l10n.text('隐藏标签夹筛选'),
                selected: widget.preferences.hideResourceFolderFilter,
              ),
              CoveCupertinoAnchoredMenuItem(
                value: _ResourceMenuAction.statistics,
                icon: CupertinoIcons.chart_bar,
                label: context.l10n.text('显示媒体统计'),
                selected: widget.preferences.showServerStatistics,
              ),
              CoveCupertinoAnchoredMenuItem(
                value: _ResourceMenuAction.lastOpened,
                icon: CupertinoIcons.clock,
                label: context.l10n.text('显示访问时间'),
                selected: widget.preferences.showServerLastOpened,
              ),
              CoveCupertinoAnchoredMenuItem(
                value: _ResourceMenuAction.hiddenSpace,
                icon: CupertinoIcons.lock,
                label: context.l10n.text('隐藏空间'),
                selected: widget.preferences.showPrivateServers,
                separatorBefore: true,
              ),
              CoveCupertinoAnchoredMenuItem(
                value: _ResourceMenuAction.batchImport,
                icon: CupertinoIcons.qrcode_viewfinder,
                label: context.l10n.text('批量添加服务器'),
              ),
            ],
          )
        : await showCoveCupertinoMenuRoute<_ResourceMenuAction>(
            context: context,
            anchorContext: anchorContext,
            barrierLabel: context.l10n.text('关闭资源选项'),
            barrierColor: const Color(0x1C000000),
            pageBuilder: (dialogContext, animation, sourceImage) {
              final size = MediaQuery.sizeOf(dialogContext);
              final padding = MediaQuery.paddingOf(dialogContext);
              final width = _resourceMenuWidthFor(dialogContext);
              final left = size.width - padding.right - 12 - width;
              final top = padding.top + 8;
              final maxHeight = math.max(
                0.0,
                size.height - padding.top - padding.bottom - 16,
              );
              return SafeArea(
                child: Stack(
                  children: [
                    Positioned(
                      top: 8,
                      right: 12,
                      width: width,
                      child: CoveCupertinoMenuTransition(
                        animation: animation,
                        origin: anchor.center - Offset(left, top),
                        anchorSize: anchor.size,
                        reducedMotion: reducedMotion,
                        sourceImage: sourceImage,
                        child: ConstrainedBox(
                          constraints: BoxConstraints(maxHeight: maxHeight),
                          child: _resourceMenu(dialogContext),
                        ),
                      ),
                    ),
                  ],
                ),
              );
            },
          );
    if (!mounted || selected == null) return;
    switch (selected) {
      case _ResourceMenuAction.grid:
        setState(() {
          _layout = _ResourceLayout.grid;
          _selectedFolderKey = null;
        });
        await widget.preferences.setServerListLayout(ServerListLayout.grid);
      case _ResourceMenuAction.list:
        setState(() {
          _layout = _ResourceLayout.list;
          _selectedFolderKey = null;
        });
        await widget.preferences.setServerListLayout(ServerListLayout.list);
      case _ResourceMenuAction.folder:
        setState(() {
          _layout = _ResourceLayout.folder;
          _selectedFolderKey = null;
          _quickFolderKey = null;
        });
      case _ResourceMenuAction.search:
        await _toggleResourceSearch();
      case _ResourceMenuAction.hideFolderFilter:
        final hidden = !widget.preferences.hideResourceFolderFilter;
        if (hidden) setState(() => _quickFolderKey = null);
        await widget.preferences.setHideResourceFolderFilter(hidden);
      case _ResourceMenuAction.statistics:
        await widget.preferences.setShowServerStatistics(
          !widget.preferences.showServerStatistics,
        );
      case _ResourceMenuAction.lastOpened:
        await widget.preferences.setShowServerLastOpened(
          !widget.preferences.showServerLastOpened,
        );
      case _ResourceMenuAction.hiddenSpace:
        await widget.preferences.setShowPrivateServers(
          !widget.preferences.showPrivateServers,
        );
      case _ResourceMenuAction.batchImport:
        await widget.onBatchImport();
    }
  }

  Future<void> _toggleResourceSearch() async {
    final visible = !_searchVisible;
    setState(() {
      _searchVisible = visible;
      if (!visible) _searchController.clear();
    });
    await widget.preferences.setShowResourceSearch(visible);
  }

  Widget _resourceMenuSurface(
    BuildContext context,
    Widget child, {
    bool sourcePicker = false,
  }) {
    final dark = CupertinoTheme.brightnessOf(context) == Brightness.dark;
    final glassMenu = sourcePicker || CoveCupertinoLayout.usesAndroidStyle(context);
    final color = glassMenu
        ? (dark ? const Color(0xB82C2D30) : const Color(0xBDF8F9F6))
        : (dark ? const Color(0xE82C2D30) : const Color(0xEAF8F9F6));
    return CoveCupertinoMenuSurface(
      radius: 22,
      builder: (context, radius, droplet, content) => DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: radius,
          boxShadow: DeviceCapabilities.prefersReducedEffects
              ? const []
              : const [
                  BoxShadow(
                    color: Color(0x14000000),
                    blurRadius: 16,
                    offset: Offset(0, 5),
                  ),
                ],
        ),
        child: AppleMaterialSurface(
          role: 'resource-menu',
          borderRadius: radius,
          allowLiquid: glassMenu,
          allowLargeCorners: true,
          fillColor: color,
          borderColor: dark ? const Color(0x24FFFFFF) : const Color(0x99FFFFFF),
          blur: 16,
          droplet: droplet,
          child: content,
        ),
      ),
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
        child: DefaultTextStyle(
          style: CupertinoTheme.of(context).textTheme.textStyle,
          child: child,
        ),
      ),
    );
  }

  Widget _menuSeparator(BuildContext context) => Container(
    height: .5,
    margin: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
    color: CupertinoColors.separator.resolveFrom(context).withValues(alpha: .3),
  );

  Widget _resourceMenu(BuildContext context) => _resourceMenuSurface(
    context,
    Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        _menuRow(
          context,
          action: _ResourceMenuAction.grid,
          icon: CupertinoIcons.square_grid_2x2,
          label: '网格视图',
          selected: _layout == _ResourceLayout.grid,
        ),
        _menuRow(
          context,
          action: _ResourceMenuAction.list,
          icon: CupertinoIcons.list_bullet,
          label: '列表视图',
          selected: _layout == _ResourceLayout.list,
        ),
        _menuRow(
          context,
          action: _ResourceMenuAction.folder,
          icon: CupertinoIcons.folder,
          label: '标签夹视图',
          selected: _layout == _ResourceLayout.folder,
        ),
        _menuSeparator(context),
        _menuRow(
          context,
          action: _ResourceMenuAction.search,
          icon: CupertinoIcons.search,
          label: '显示资源搜索',
          selected: _searchVisible,
        ),
        _menuRow(
          context,
          action: _ResourceMenuAction.hideFolderFilter,
          icon: CupertinoIcons.eye_slash,
          label: '隐藏标签夹筛选',
          selected: widget.preferences.hideResourceFolderFilter,
        ),
        _menuRow(
          context,
          action: _ResourceMenuAction.statistics,
          icon: CupertinoIcons.chart_bar,
          label: '显示媒体统计',
          selected: widget.preferences.showServerStatistics,
        ),
        _menuRow(
          context,
          action: _ResourceMenuAction.lastOpened,
          icon: CupertinoIcons.clock,
          label: '显示访问时间',
          selected: widget.preferences.showServerLastOpened,
        ),
        _menuSeparator(context),
        _menuRow(
          context,
          action: _ResourceMenuAction.hiddenSpace,
          icon: CupertinoIcons.lock,
          label: '隐藏空间',
          selected: widget.preferences.showPrivateServers,
        ),
        _menuRow(
          context,
          action: _ResourceMenuAction.batchImport,
          icon: CupertinoIcons.qrcode_viewfinder,
          label: '批量添加服务器',
          selected: false,
        ),
      ],
    ),
  );

  Widget _menuRow(
    BuildContext context, {
    required _ResourceMenuAction action,
    required IconData icon,
    required String label,
    required bool selected,
  }) => Semantics(
    selected: selected,
    child: CupertinoButton(
      minimumSize: const Size(0, _resourceMenuRowHeight),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
      alignment: Alignment.centerLeft,
      onPressed: () => Navigator.of(context).pop(action),
      child: Row(
        children: [
          Icon(
            icon,
            size: 18,
            color: CupertinoColors.label.resolveFrom(context),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              context.l10n.text(label),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: CoveCupertinoLayout.usesAndroidStyle(context)
                  ? CoveCupertinoTypography.settingsTitle(context)
                  : TextStyle(
                      fontSize: 15,
                      height: 1.2,
                      fontWeight: FontWeight.w500,
                      color: CupertinoColors.label.resolveFrom(context),
                    ),
            ),
          ),
          if (selected) ...[
            const SizedBox(width: 8),
            Icon(
              CupertinoIcons.check_mark_circled_solid,
              size: 18,
              color: CoveCupertinoLayout.usesAndroidStyle(context)
                  ? material.Theme.of(context).colorScheme.primary
                  : CupertinoColors.systemGreen.resolveFrom(context),
            ),
          ],
        ],
      ),
    ),
  );

  Future<void> _showRemoteConnectionMenu(
    RemoteMediaConnection connection,
    Rect anchor,
  ) async {
    final selected = await showCoveCupertinoAnchoredMenu<_RemoteCardAction>(
      context,
      anchorRect: anchor,
      barrierLabel: context.l10n.text('关闭远程连接选项'),
      items: [
        CoveCupertinoAnchoredMenuItem(
          value: _RemoteCardAction.open,
          icon: CupertinoIcons.folder_open,
          label: context.l10n.text('打开'),
        ),
        CoveCupertinoAnchoredMenuItem(
          value: _RemoteCardAction.edit,
          icon: CupertinoIcons.pencil,
          label: context.l10n.text('编辑'),
        ),
        CoveCupertinoAnchoredMenuItem(
          value: _RemoteCardAction.delete,
          icon: CupertinoIcons.trash,
          label: context.l10n.text('删除'),
          destructive: true,
          separatorBefore: true,
        ),
      ],
    );
    if (!mounted || selected == null) return;
    switch (selected) {
      case _RemoteCardAction.open:
        await _openRemoteConnection(connection);
      case _RemoteCardAction.edit:
        await _editRemoteConnection(connection: connection);
      case _RemoteCardAction.delete:
        await _removeRemoteConnection(connection);
    }
  }

  Future<void> _showServerMenu(Server server, Rect anchor) async {
    final reducedMotion =
        CoveMotionScope.preferenceOf(context) == AppMotionPreference.reduced;
    final menuWidth = _resourceMenuWidthFor(context);
    final size = MediaQuery.sizeOf(context);
    final padding = MediaQuery.paddingOf(context);
    final rowCount = server.kind == ServerKind.emby ? 7 : 6;
    final availableHeight = math.max(
      0.0,
      size.height - padding.top - padding.bottom - 16,
    );
    final menuHeight = math.min(
      availableHeight,
      _resourceMenuEstimatedHeight(context, rowCount),
    );
    final left = anchor.left
        .clamp(12.0, math.max(12.0, size.width - menuWidth - 12))
        .toDouble();
    final top = (anchor.top - 8)
        .clamp(
          padding.top + 8,
          math.max(
            padding.top + 8,
            size.height - padding.bottom - menuHeight - 8,
          ),
        )
        .toDouble();
    final selected = CoveCupertinoLayout.usesAndroidStyle(context)
        ? await showCoveCupertinoAnchoredMenu<_ServerMenuAction>(
            context,
            anchorRect: anchor,
            barrierLabel: context.l10n.text('关闭服务器选项'),
            items: [
              if (widget.session.loginExpired(server))
                CoveCupertinoAnchoredMenuItem(
                  value: _ServerMenuAction.reauthenticate,
                  icon: CupertinoIcons.arrow_clockwise,
                  label: context.l10n.text('重新登录'),
                ),
              CoveCupertinoAnchoredMenuItem(
                value: _ServerMenuAction.edit,
                icon: CupertinoIcons.pencil,
                label: context.l10n.text('编辑'),
              ),
              if (server.kind == ServerKind.emby)
                CoveCupertinoAnchoredMenuItem(
                  value: _ServerMenuAction.routes,
                  icon: CupertinoIcons.arrow_2_squarepath,
                  label: context.l10n.text('切换线路'),
                ),
              CoveCupertinoAnchoredMenuItem(
                value: _ServerMenuAction.icon,
                icon: CupertinoIcons.photo,
                label: context.l10n.text('更换图标'),
              ),
              CoveCupertinoAnchoredMenuItem(
                value: _ServerMenuAction.statistics,
                separatorBefore: true,
                icon: CupertinoIcons.chart_bar,
                label: context.l10n.text('资源统计'),
              ),
              CoveCupertinoAnchoredMenuItem(
                value: _ServerMenuAction.configuration,
                icon: CupertinoIcons.gear,
                label: context.l10n.text('资源设置'),
              ),
              CoveCupertinoAnchoredMenuItem(
                value: _ServerMenuAction.private,
                icon: server.isPrivate
                    ? CupertinoIcons.eye
                    : CupertinoIcons.eye_slash,
                label: context.l10n.text(server.isPrivate ? '取消隐藏' : '隐藏资源'),
              ),
              CoveCupertinoAnchoredMenuItem(
                value: _ServerMenuAction.delete,
                icon: CupertinoIcons.trash,
                label: context.l10n.text('删除'),
                destructive: true,
                separatorBefore: true,
              ),
            ],
          )
        : await showCoveCupertinoMenuRoute<_ServerMenuAction>(
            context: context,
            barrierLabel: context.l10n.text('关闭服务器选项'),
            barrierColor: const Color(0x1C000000),
            pageBuilder: (dialogContext, animation, _) => Stack(
              children: [
                Positioned(
                  left: left,
                  top: top,
                  width: menuWidth,
                  child: CoveCupertinoMenuTransition(
                    animation: animation,
                    origin: anchor.center - Offset(left, top),
                    anchorSize: anchor.size,
                    reducedMotion: reducedMotion,
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        maxHeight: math.max(
                          0.0,
                          size.height - padding.bottom - top - 8,
                        ),
                      ),
                      child: _serverMenu(dialogContext, server),
                    ),
                  ),
                ),
              ],
            ),
          );
    if (!mounted || selected == null) return;
    switch (selected) {
      case _ServerMenuAction.reauthenticate:
        await widget.onReauthenticate(server);
      case _ServerMenuAction.edit:
        await widget.onEditServer(server);
      case _ServerMenuAction.routes:
        await widget.onServerRoutes(server);
      case _ServerMenuAction.icon:
        await widget.onChangeServerIcon(server);
      case _ServerMenuAction.statistics:
        await widget.onShowServerStatistics(server);
      case _ServerMenuAction.configuration:
        await _showResourceSettings(server);
      case _ServerMenuAction.private:
        await widget.onPrivate(server, !server.isPrivate);
      case _ServerMenuAction.delete:
        await widget.onDeleteServer(server);
    }
  }

  Widget _serverMenu(BuildContext context, Server server) =>
      _resourceMenuSurface(
        context,
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (widget.session.loginExpired(server))
              _serverMenuRow(
                context,
                action: _ServerMenuAction.reauthenticate,
                icon: CupertinoIcons.arrow_clockwise,
                label: '重新登录',
              ),
            _serverMenuRow(
              context,
              action: _ServerMenuAction.edit,
              icon: CupertinoIcons.pencil,
              label: '编辑',
            ),
            if (server.kind == ServerKind.emby)
              _serverMenuRow(
                context,
                action: _ServerMenuAction.routes,
                icon: CupertinoIcons.arrow_2_squarepath,
                label: '切换线路',
              ),
            _serverMenuRow(
              context,
              action: _ServerMenuAction.icon,
              icon: CupertinoIcons.photo,
              label: '更换图标',
            ),
            _serverMenuRow(
              context,
              action: _ServerMenuAction.statistics,
              icon: CupertinoIcons.chart_bar_alt_fill,
              label: '资源统计',
            ),
            _serverMenuRow(
              context,
              action: _ServerMenuAction.configuration,
              icon: CupertinoIcons.gear,
              label: '资源设置',
            ),
            _serverMenuRow(
              context,
              action: _ServerMenuAction.private,
              icon: server.isPrivate
                  ? CupertinoIcons.eye
                  : CupertinoIcons.eye_slash,
              label: server.isPrivate ? '取消隐藏' : '隐藏资源',
            ),
            _menuSeparator(context),
            _serverMenuRow(
              context,
              action: _ServerMenuAction.delete,
              icon: CupertinoIcons.trash,
              label: '删除',
              destructive: true,
            ),
          ],
        ),
      );

  Widget _serverMenuRow(
    BuildContext context, {
    required _ServerMenuAction action,
    required IconData icon,
    required String label,
    bool destructive = false,
  }) {
    final color = destructive
        ? CupertinoColors.systemRed.resolveFrom(context)
        : CupertinoColors.label.resolveFrom(context);
    return CupertinoButton(
      minimumSize: const Size(0, _resourceMenuRowHeight),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
      alignment: Alignment.centerLeft,
      onPressed: () => Navigator.of(context).pop(action),
      child: Row(
        children: [
          Icon(icon, size: 18, color: color),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              context.l10n.text(label),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: CoveCupertinoLayout.usesAndroidStyle(context)
                  ? CoveCupertinoTypography.settingsTitle(
                      context,
                    ).copyWith(color: color)
                  : TextStyle(
                      fontSize: 15,
                      height: 1.2,
                      fontWeight: FontWeight.w500,
                      color: color,
                    ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _showResourceSettings(Server server) async {
    _ResourceSettingsAction? editing;
    var draft = '';
    final selected = await showCoveAdaptiveSheet<_ResourceSettingsAction>(
      context,
      builder: (sheetContext) => StatefulBuilder(
        builder: (context, update) {
          final action = editing;
          void back() => update(() => editing = null);
          void edit(_ResourceSettingsAction next) {
            if (!CoveCupertinoLayout.usesAndroidStyle(context)) {
              Navigator.pop(context, next);
              return;
            }
            draft = next == _ResourceSettingsAction.note
                ? server.note
                : widget.preferences.serverFolder(server.id) ?? '';
            update(() => editing = next);
          }

          final note = action == _ResourceSettingsAction.note;
          return PopScope<_ResourceSettingsAction>(
            canPop: action == null,
            onPopInvokedWithResult: (popped, result) {
              if (!popped && action != null) back();
            },
            child: action == null
                ? _resourceSettingsSheet(context, server, edit)
                : SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(16, 10, 16, 24),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            CupertinoButton(
                              padding: EdgeInsets.zero,
                              onPressed: back,
                              child: Icon(CupertinoIcons.chevron_back,
                                  semanticLabel: context.l10n.text('返回')),
                            ),
                            Expanded(
                              child: Text(
                                context.l10n.text(note ? '修改备注' : '设置服务器文件夹'),
                                textAlign: TextAlign.center,
                                style: CoveCupertinoTypography.navigationTitle(context),
                              ),
                            ),
                            CupertinoButton(
                              padding: EdgeInsets.zero,
                              onPressed: () => Navigator.pop(context, action),
                              child: Text(context.l10n.text('保存')),
                            ),
                          ],
                        ),
                        Text(
                          server.displayName,
                          textAlign: TextAlign.center,
                          style: CoveCupertinoTypography.settingsDescription(context),
                        ),
                        const SizedBox(height: 12),
                        CupertinoTextFormFieldRow(
                          style: CoveCupertinoTypography.settingsTitle(context),
                          initialValue: draft,
                          onChanged: (value) => draft = value,
                          maxLength: note ? 24 : 32,
                          autofocus: true,
                          padding: EdgeInsets.zero,
                          placeholder: context.l10n.text(note ? '备注' : '文件夹名称'),
                          decoration: BoxDecoration(
                            color: CupertinoColors.secondarySystemGroupedBackground.resolveFrom(context),
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        if (!note) ...[
                          const SizedBox(height: 8),
                          Text(context.l10n.text('留空即可移出文件夹'),
                              style: CoveCupertinoTypography.settingsDescription(context)),
                        ],
                      ],
                    ),
                  ),
          );
        },
      ),
    );
    if (!mounted || selected == null) return;
    switch (selected) {
      case _ResourceSettingsAction.reauthenticate:
        await widget.onReauthenticate(server);
      case _ResourceSettingsAction.password:
        await widget.onChangeServerPassword(server);
      case _ResourceSettingsAction.note:
        if (editing == null) {
          await widget.onNote(server);
        } else {
          await widget.session.updateMetadata(server, note: draft, routeName: server.routeName);
        }
      case _ResourceSettingsAction.folder:
        if (editing == null) {
          await widget.onFolder(server);
        } else {
          await widget.preferences.setServerFolder(server.id, draft);
        }
      case _ResourceSettingsAction.aggregation:
        await widget.session.setIncludeInAggregation(
          server,
          !server.includeInAggregation,
        );
    }
  }

  Widget _resourceSettingsSheet(
    BuildContext context,
    Server server,
    ValueChanged<_ResourceSettingsAction> edit,
  ) {
    final folder = widget.preferences.serverFolder(server.id) ?? '未分组';
    final isEmby = server.kind == ServerKind.emby;
    return SingleChildScrollView(
              physics: const BouncingScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      _resourceAvatar(context, server),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              server.displayName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.w700,
                                color: CupertinoColors.label.resolveFrom(
                                  context,
                                ),
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              '${server.routeName} · ${isEmby ? 'Emby' : 'Jellyfin'}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: CoveCupertinoTypography.metadata(context),
                            ),
                          ],
                        ),
                      ),
                      CupertinoButton(
                        minimumSize: const Size.square(36),
                        padding: EdgeInsets.zero,
                        color: CupertinoColors.secondarySystemGroupedBackground
                            .resolveFrom(context),
                        borderRadius: BorderRadius.circular(18),
                        onPressed: () => Navigator.of(context).pop(),
                        child: Icon(
                          CupertinoIcons.xmark,
                          size: 16,
                          color: CupertinoColors.secondaryLabel.resolveFrom(
                            context,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),
                  Row(
                    children: [
                      Expanded(
                        child: _bentoTile(
                          context,
                          icon: CupertinoIcons.arrow_clockwise,
                          label: '重新登录',
                          onTap: () => Navigator.of(
                            context,
                          ).pop(_ResourceSettingsAction.reauthenticate),
                        ),
                      ),
                      if (isEmby) ...[
                        const SizedBox(width: 10),
                        Expanded(
                          child: _bentoTile(
                            context,
                            icon: CupertinoIcons.lock,
                            label: '修改密码',
                            onTap: () => Navigator.of(
                              context,
                            ).pop(_ResourceSettingsAction.password),
                          ),
                        ),
                      ],
                      const SizedBox(width: 10),
                      Expanded(
                        child: _bentoTile(
                          context,
                          icon: CupertinoIcons.pencil,
                          label: '修改备注',
                          onTap: () => edit(_ResourceSettingsAction.note),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: _bentoTile(
                          context,
                          icon: CupertinoIcons.folder,
                          label: '分组 · $folder',
                          onTap: () => edit(_ResourceSettingsAction.folder),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _bentoTile(
                          context,
                          icon: server.includeInAggregation
                              ? CupertinoIcons.nosign
                              : CupertinoIcons.sparkles,
                          label: server.includeInAggregation ? '禁用聚合' : '启用聚合',
                          highlighted: !server.includeInAggregation,
                          onTap: () => Navigator.of(
                            context,
                          ).pop(_ResourceSettingsAction.aggregation),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  CoveCupertinoGroupedSurface(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 14, 12),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  context.l10n.text('STRM 直链播放'),
                                  style: CoveCupertinoTypography.body(context),
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  context.l10n.text('根据媒体来源自动检测直链地址'),
                                  style: CoveCupertinoTypography.metadata(
                                    context,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 12),
                          if (CoveCupertinoLayout.usesAndroidStyle(context))
                            CoveCupertinoSwitch(
                              value: true,
                              onChanged: null,
                              label: context.l10n.text('STRM 直链播放'),
                            )
                          else
                            CupertinoSwitch(
                              value: true,
                              activeTrackColor:
                                  CoveCupertinoColors.controlAccent(context),
                              onChanged: null,
                            ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
    );
  }

  Widget _bentoTile(
    BuildContext context, {
    required IconData icon,
    required String label,
    bool highlighted = false,
    required VoidCallback onTap,
  }) {
    final surface = CupertinoColors.secondarySystemGroupedBackground.resolveFrom(
      context,
    );
    final accent = CupertinoColors.systemBlue.resolveFrom(context);
    final labelColor = highlighted
        ? accent
        : CupertinoColors.label.resolveFrom(context);
    return CupertinoButton(
      padding: EdgeInsets.zero,
      onPressed: onTap,
      child: Container(
        constraints: const BoxConstraints(minHeight: 68),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
        decoration: ShapeDecoration(
          color: highlighted ? accent.withValues(alpha: .12) : surface.withValues(alpha: .64),
          shape: RoundedSuperellipseBorder(
            borderRadius: BorderRadius.circular(16),
          ),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 21, color: labelColor),
            const SizedBox(height: 7),
            Text(
              context.l10n.text(label),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: CoveTextStyle.footnote.of(context).copyWith(color: labelColor),
            ),
          ],
        ),
      ),
    );
  }

  Widget _resourceAvatar(BuildContext context, Server server) => ClipOval(
    child: SizedBox.square(
      dimension: 46,
      child: _resourceIcon(context, server),
    ),
  );

  Widget _resourceIcon(BuildContext context, Server server) {
    final icon = server.icon;
    if (icon == null || icon.isEmpty) {
      return ColoredBox(
        color: CupertinoColors.tertiarySystemFill.resolveFrom(context),
        child: Padding(
          padding: const EdgeInsets.all(9),
          child: Image.asset(
            server.kind == ServerKind.emby
                ? 'assets/images/servers/emby.png'
                : 'assets/images/servers/jellyfin.png',
            fit: BoxFit.contain,
          ),
        ),
      );
    }
    if (icon.startsWith('asset:')) {
      return Image.asset(icon.substring('asset:'.length), fit: BoxFit.cover);
    }
    return CachedNetworkImage(
      imageUrl: icon,
      httpHeaders: ServerIconCache.headersFor(server, icon),
      cacheKey: ServerIconCache.keyFor(icon),
      cacheManager: CoveImageCacheManager.instance,
      fit: BoxFit.cover,
    );
  }

  Future<void> _showAddPopover(BuildContext anchorContext) async {
    final box = anchorContext.findRenderObject();
    if (box is! RenderBox || !box.hasSize) return;
    final anchor = box.localToGlobal(Offset.zero) & box.size;
    final reducedMotion =
        CoveMotionScope.preferenceOf(context) == AppMotionPreference.reduced;
    final selected = await showCoveCupertinoMenuRoute<_ResourceAddAction>(
      context: context,
      anchorContext: anchorContext,
      barrierLabel: context.l10n.text('关闭添加资源'),
      barrierColor: const Color(0x1C000000),
      hideAnchor: false,
      pageBuilder: (dialogContext, animation, sourceImage) {
        final size = MediaQuery.sizeOf(dialogContext);
        final padding = MediaQuery.paddingOf(dialogContext);
        final width = math.min(214.0, size.width - 32);
        final top = (anchor.bottom + 8)
            .clamp(padding.top + 8, math.max(padding.top + 8, size.height - 320))
            .toDouble();
        final minLeft = padding.left + 16.0;
        final maxLeft = math.max(
          minLeft,
          size.width - padding.right - 16.0 - width,
        );
        final preferredLeft = anchor.center.dx < size.width * .5
            ? anchor.left
            : math.max(anchor.right - width, math.min(anchor.left, maxLeft));
        final left = preferredLeft.clamp(minLeft, maxLeft).toDouble();
        return Stack(
          children: [
            Positioned(
              top: top,
              left: left,
              width: width,
              child: CoveCupertinoMenuTransition(
                animation: animation,
                origin: anchor.center - Offset(left, top),
                anchorSize: anchor.size,
                reducedMotion: reducedMotion,
                sourceImage: sourceImage,
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    maxHeight: math.max(
                      0,
                      size.height - top - padding.bottom - 24,
                    ),
                  ),
                  child: _addPopover(dialogContext),
                ),
              ),
            ),
          ],
        );
      },
    );
    if (!mounted || selected == null) return;
    switch (selected) {
      case _ResourceAddAction.emby:
        await widget.onAddServer(ServerKind.emby);
      case _ResourceAddAction.jellyfin:
        await widget.onAddServer(ServerKind.jellyfin);
      case _ResourceAddAction.local:
        await widget.onAddLocal();
      case _ResourceAddAction.webDav:
        await _editRemoteConnection(protocol: RemoteMediaProtocol.webDav);
      case _ResourceAddAction.smb:
        await _editRemoteConnection(protocol: RemoteMediaProtocol.smb);
    }
    await _loadSupplementarySources(showLoading: false);
  }

  Widget _addPopover(BuildContext context) => _resourceMenuSurface(
    context,
    Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        _addPopoverRow(
          context,
          _ResourceAddAction.webDav,
          'WebDAV',
          _sourceFolderIcon(CupertinoColors.systemGreen),
        ),
        if (!kIsWeb)
          _addPopoverRow(
            context,
            _ResourceAddAction.smb,
            'SMB',
            _sourceFolderIcon(CupertinoColors.systemPink),
          ),
        if (!kIsWeb)
          _addPopoverRow(
            context,
            _ResourceAddAction.local,
            '本地文件',
            _sourceFolderIcon(CupertinoColors.systemBlue.resolveFrom(context)),
          ),
        _menuSeparator(context),
        _addPopoverRow(
          context,
          _ResourceAddAction.emby,
          'Emby',
          Image.asset('assets/images/servers/emby.png'),
        ),
        _addPopoverRow(
          context,
          _ResourceAddAction.jellyfin,
          'Jellyfin',
          Image.asset('assets/images/servers/jellyfin.png'),
        ),
      ],
    ),
    sourcePicker: true,
  );

  Widget _addPopoverRow(
    BuildContext context,
    _ResourceAddAction action,
    String title,
    Widget icon,
  ) => CupertinoButton(
    minimumSize: const Size(0, 46),
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
    alignment: Alignment.centerLeft,
    onPressed: () => Navigator.of(context).pop(action),
    child: Row(
      children: [
        SizedBox(width: 26, height: 26, child: icon),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            context.l10n.text(title),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: CoveCupertinoLayout.usesAndroidStyle(context)
                ? CoveCupertinoTypography.settingsTitle(context)
                : TextStyle(
                    fontSize: 15.5,
                    fontWeight: FontWeight.w500,
                    color: CupertinoColors.label.resolveFrom(context),
                  ),
          ),
        ),
      ],
    ),
  );

  Widget _resourceToolbar(BuildContext context) {
    Widget button(IconData icon, String label, VoidCallback action) => SizedBox.square(
      dimension: 44,
      child: Semantics(
        label: context.l10n.text(label),
        child: CupertinoButton(
          padding: EdgeInsets.zero,
          onPressed: action,
          child: Icon(icon, size: 21, color: CupertinoColors.label.resolveFrom(context)),
        ),
      ),
    );
    return CoveCupertinoFloatingSurface(
      borderRadius: BorderRadius.circular(24),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Builder(builder: (anchor) => button(CupertinoIcons.add, '添加资源', () => _showAddPopover(anchor))),
          if (_refreshing)
            const SizedBox.square(dimension: 44, child: CupertinoActivityIndicator())
          else
            button(CupertinoIcons.refresh, '刷新', _refresh),
          CoveCupertinoMenuAnchor(
            onPointerOpen: _showMenu,
            builder: (anchor) => button(CupertinoIcons.ellipsis, '资源选项', () => _showMenu(anchor)),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => material.Material(
    color: CoveCupertinoColors.background(context),
    child: Stack(
      fit: StackFit.expand,
      children: [
        CoveCupertinoBackdrop(
          color: _layout == _ResourceLayout.grid
              ? CupertinoColors.systemBackground.resolveFrom(context)
              : null,
        ),
        DefaultTextStyle(
          style: CupertinoTheme.of(context).textTheme.textStyle
              .copyWith(decoration: TextDecoration.none),
          child: material.RefreshIndicator(
            onRefresh: _refresh,
            child: CustomScrollView(
              physics: const BouncingScrollPhysics(
                parent: AlwaysScrollableScrollPhysics(),
              ),
              slivers: [
                SliverToBoxAdapter(
                  child: SafeArea(
                    bottom: false,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: CoveCupertinoTokens.pageHorizontalInset,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const SizedBox(height: 6),
                          Row(
                            children: [
                              Expanded(
                                child: _layout == _ResourceLayout.folder &&
                                        _selectedFolderKey != null
                                    ? _folderBreadcrumbHeader(context)
                                    : Text(
                                        context.l10n.text('资源库'),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: CoveCupertinoTypography.rootTitle(
                                          context,
                                        ),
                                      ),
                              ),
                              const SizedBox(width: 10),
                              if (CoveCupertinoLayout.usesAndroidStyle(context))
                                _resourceToolbar(context)
                              else ...[
                              CoveCupertinoMenuAnchor(
                                builder: (anchorContext) =>
                                    CoveCupertinoGlassIconButton(
                                      icon: CupertinoIcons.add,
                                      label: context.l10n.text('添加资源'),
                                      onPressed: () =>
                                          _showAddPopover(anchorContext),
                                    ),
                              ),
                              const SizedBox(width: 8),
                              CoveCupertinoMenuAnchor(
                                onPointerOpen:
                                    CoveCupertinoLayout.usesAndroidStyle(context)
                                    ? _showMenu
                                    : null,
                                builder: (anchorContext) =>
                                    CoveCupertinoGlassIconButton(
                                      icon: CupertinoIcons.ellipsis,
                                      label: context.l10n.text('资源选项'),
                                      onPressed: () => _showMenu(anchorContext),
                                    ),
                              ),
                              ],
                            ],
                          ),
                          if (_searchVisible) ...[
                            const SizedBox(height: 12),
                            CupertinoSearchTextField(
                              controller: _searchController,
                              placeholder: '搜索资源',
                              onChanged: (_) => setState(() {}),
                              onSuffixTap: () {
                                _searchController.clear();
                                setState(() {});
                              },
                            ),
                          ],
                          if (!widget.preferences.hideResourceFolderFilter &&
                              _layout != _ResourceLayout.folder &&
                              _folderEntries(applySearch: false).isNotEmpty) ...[
                            const SizedBox(height: 10),
                            _resourceFilters(context),
                          ],
                          const SizedBox(height: 14),
                        ],
                      ),
                    ),
                  ),
                ),
                SliverPadding(
                  padding: EdgeInsets.fromLTRB(
                    CoveCupertinoTokens.pageHorizontalInset,
                    0,
                    CoveCupertinoTokens.pageHorizontalInset,
                    CoveCupertinoTokens.rootNavigationClearance +
                        MediaQuery.paddingOf(context).bottom,
                  ),
                  sliver: _hasSources
                      ? _resourcesSliver()
                      : SliverToBoxAdapter(
                          child: _supplementaryLoading
                              ? _loading(context)
                              : _supplementaryError != null
                              ? CoveCupertinoStatus(
                                  message: '暂时无法读取媒体来源',
                                  onRetry: _loadSupplementarySources,
                                )
                              : _empty(context),
                        ),
                ),
              ],
            ),
          ),
        ),
      ],
    ),
  );

  Widget _folderBreadcrumbHeader(BuildContext context) => Row(
    children: [
      CupertinoButton(
        minimumSize: const Size(0, 36),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        color: CupertinoColors.tertiarySystemFill.resolveFrom(context),
        borderRadius: BorderRadius.circular(999),
        onPressed: () => setState(() => _selectedFolderKey = null),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              CupertinoIcons.chevron_back,
              size: 16,
              color: CupertinoColors.label.resolveFrom(context),
            ),
            const SizedBox(width: 4),
            Text(
              context.l10n.text('资源库'),
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w500,
                color: CupertinoColors.label.resolveFrom(context),
              ),
            ),
          ],
        ),
      ),
      const SizedBox(width: 10),
      Expanded(
        child: Text(
          _folderDisplayName(_selectedFolderKey!),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: CoveCupertinoTypography.navigationTitle(context).copyWith(
            fontSize: 24,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    ],
  );

  List<Server> get _visibleServers {
    final query = _searchQuery;
    final folderKey = _activeFolderKey;
    final servers = [
      for (final server in widget.session.servers)
        if ((widget.preferences.showPrivateServers || !server.isPrivate) &&
            (folderKey == null ||
                (folderKey != _filesFolder &&
                    _folderKeyFor(server) == folderKey)) &&
            (query.isEmpty || _serverMatches(server, query)))
          server,
    ];
    final order = _dragServerOrder;
    if (order == null) return servers;
    final positions = {
      for (var index = 0; index < order.length; index++) order[index]: index,
    };
    servers.sort(
      (left, right) => (positions[left.id] ?? positions.length).compareTo(
        positions[right.id] ?? positions.length,
      ),
    );
    return servers;
  }

  String _folderKeyFor(Server server) {
    final folder = widget.preferences.serverFolder(server.id)?.trim() ?? '';
    return folder.isEmpty ? _unclassifiedFolder : folder;
  }

  String? get _activeFolderKey {
    if (_layout == _ResourceLayout.folder) return _selectedFolderKey;
    final key = _quickFolderKey;
    if (widget.preferences.hideResourceFolderFilter || key == null) return null;
    if (key == _filesFolder) {
      return _localMediaRoot != null || _remoteMediaConnections.isNotEmpty
          ? key
          : null;
    }
    return widget.session.servers.any(
          (server) =>
              (widget.preferences.showPrivateServers || !server.isPrivate) &&
              _folderKeyFor(server) == key,
        )
        ? key
        : null;
  }

  Widget _resourceFilters(BuildContext context) {
    final folders = _folderEntries(applySearch: false);
    final total = folders.fold<int>(
      0,
      (count, entry) => count + entry.totalCount,
    );
    final selectedKey = _activeFolderKey;
    return SizedBox(
      height: 34,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        clipBehavior: Clip.none,
        child: Row(
          children: [
            _resourceFilterChip(
              context,
              label: context.l10n.text('全部'),
              count: total,
              selected: selectedKey == null,
              onPressed: () => setState(() => _quickFolderKey = null),
            ),
            for (final folder in folders) ...[
              const SizedBox(width: 8),
              _resourceFilterChip(
                context,
                label: folder.title,
                count: folder.totalCount,
                selected: selectedKey == folder.key,
                onPressed: () => setState(() => _quickFolderKey = folder.key),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _resourceFilterChip(
    BuildContext context, {
    required String label,
    required int count,
    required bool selected,
    required VoidCallback onPressed,
  }) {
    final labelColor = CupertinoColors.label.resolveFrom(context);
    return Semantics(
      button: true,
      selected: selected,
      label: '$label $count',
      child: CupertinoButton(
        minimumSize: const Size(0, 32),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
        color: selected
            ? labelColor.withValues(alpha: .13)
            : CupertinoColors.tertiarySystemFill.resolveFrom(context),
        borderRadius: BorderRadius.circular(999),
        onPressed: onPressed,
        child: Text(
          '$label $count',
          style: TextStyle(
            fontSize: 12.5,
            color: selected
                ? labelColor
                : CupertinoColors.secondaryLabel.resolveFrom(context),
            fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
          ),
        ),
      ),
    );
  }

  String get _searchQuery => _searchController.text.trim().toLowerCase();

  bool _serverMatches(Server server, String query) =>
      server.displayName.toLowerCase().contains(query) ||
      server.url.toLowerCase().contains(query) ||
      server.userName.toLowerCase().contains(query) ||
      server.note.toLowerCase().contains(query) ||
      server.routeName.toLowerCase().contains(query);

  bool get _localSourceVisible =>
      _localMediaRoot != null &&
      ((_layout != _ResourceLayout.folder && _activeFolderKey == null) ||
          _activeFolderKey == _filesFolder) &&
      (_searchQuery.isEmpty ||
          '本地文件 ${_localSourceLabel()}'.toLowerCase().contains(_searchQuery));

  List<RemoteMediaConnection> get _visibleRemoteConnections {
    final folderKey = _activeFolderKey;
    if (folderKey != _filesFolder &&
        (_layout == _ResourceLayout.folder || folderKey != null)) {
      return const [];
    }
    final query = _searchQuery;
    if (query.isEmpty) return _remoteMediaConnections;
    return [
      for (final conn in _remoteMediaConnections)
        if (conn.name.toLowerCase().contains(query) ||
            conn.endpoint.toLowerCase().contains(query) ||
            _protocolName(conn.protocol).toLowerCase().contains(query))
          conn,
    ];
  }

  bool get _hasSources {
    if (_layout == _ResourceLayout.folder && _selectedFolderKey == null) {
      return _folderEntries().isNotEmpty;
    }
    return _visibleServers.isNotEmpty ||
        _localSourceVisible ||
        _visibleRemoteConnections.isNotEmpty;
  }

  bool get _hasHiddenServers =>
      !widget.preferences.showPrivateServers &&
      widget.session.servers.any((server) => server.isPrivate);

  Widget _loading(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 88),
    child: Column(
      children: [
        const CupertinoActivityIndicator(radius: 13),
        const SizedBox(height: 14),
        Text('正在读取媒体来源', style: CoveCupertinoTypography.status(context)),
      ],
    ),
  );

  Widget _empty(BuildContext context) {
    final searching = _searchQuery.isNotEmpty;
    final hasActiveFilter = _activeFolderKey != null;
    final hasHiddenServers = !searching && !hasActiveFilter && _hasHiddenServers;
    final title = hasHiddenServers
        ? '私密服务器已隐藏'
        : searching
        ? '未找到匹配资源'
        : hasActiveFilter
        ? '没有匹配的来源'
        : '还没有媒体来源';
    final message = hasHiddenServers
        ? '进入隐藏空间即可查看'
        : searching
        ? '换个名称、地址或备注试试'
        : hasActiveFilter
        ? '更改筛选条件，或显示全部来源'
        : '添加服务器、本地文件或远程连接';
    return Padding(
      padding: const EdgeInsets.only(top: 72),
      child: Column(
        children: [
          Icon(
            hasHiddenServers
                ? CupertinoIcons.lock
                : searching
                ? CupertinoIcons.search
                : hasActiveFilter
                ? CupertinoIcons.line_horizontal_3_decrease
                : CupertinoIcons.rectangle_stack_badge_plus,
            size: 46,
            color: CupertinoColors.secondaryLabel.resolveFrom(context),
          ),
          const SizedBox(height: 18),
          Text(
            context.l10n.text(title),
            style: CoveCupertinoLayout.usesAndroidStyle(context)
                ? CoveCupertinoTypography.navigationTitle(context)
                : const TextStyle(fontSize: 21, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          Text(
            context.l10n.text(message),
            style: CoveCupertinoLayout.usesAndroidStyle(context)
                ? CoveCupertinoTypography.settingsValue(context)
                : TextStyle(
                    fontSize: 15,
                    color: CupertinoColors.secondaryLabel.resolveFrom(context),
                  ),
          ),
          const SizedBox(height: 22),
          Builder(
            builder: (anchorContext) => CupertinoButton(
              minimumSize: const Size(44, 44),
              padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 12),
              borderRadius: BorderRadius.circular(28),
              color: CupertinoColors.secondarySystemGroupedBackground.resolveFrom(context),
              onPressed: hasHiddenServers
                  ? () => unawaited(
                      widget.preferences.setShowPrivateServers(true),
                    )
                  : searching
                  ? () {
                      _searchController.clear();
                      setState(() {});
                    }
                  : hasActiveFilter
                  ? () => setState(() {
                      _selectedFolderKey = null;
                      _quickFolderKey = null;
                    })
                  : () => _showAddPopover(anchorContext),
              child: Text(
                hasHiddenServers
                    ? context.l10n.text('打开隐藏空间')
                    : searching
                    ? context.l10n.text('清除搜索')
                    : hasActiveFilter
                    ? context.l10n.text('显示全部')
                    : context.l10n.text('添加资源'),
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: CupertinoColors.label.resolveFrom(context),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  List<_ResourceFolderEntry> _folderEntries({bool applySearch = true}) {
    final grouped = <String, List<Server>>{};
    final query = applySearch ? _searchQuery : '';
    for (final server in widget.session.servers) {
      if (!widget.preferences.showPrivateServers && server.isPrivate) continue;
      if (query.isNotEmpty && !_serverMatches(server, query)) continue;
      final key = _folderKeyFor(server);
      grouped.putIfAbsent(key, () => []).add(server);
    }
    final keys = grouped.keys.toList()
      ..sort((a, b) {
        if (a == _unclassifiedFolder) return 1;
        if (b == _unclassifiedFolder) return -1;
        return a.compareTo(b);
      });
    final entries = [
      for (final key in keys)
        _ResourceFolderEntry(
          key: key,
          title: _folderDisplayName(key),
          servers: grouped[key]!,
          fileCount: 0,
        ),
    ];
    final fileCount =
        (_localMediaRoot != null ? 1 : 0) + _remoteMediaConnections.length;
    if (fileCount > 0 && (query.isEmpty || '文件与网盘'.contains(query))) {
      entries.add(
        _ResourceFolderEntry(
          key: _filesFolder,
          title: context.l10n.text('文件与网盘'),
          servers: const [],
          fileCount: fileCount,
        ),
      );
    }
    return entries;
  }

  String _folderDisplayName(String key) => switch (key) {
    _unclassifiedFolder => context.l10n.text('未分类'),
    _filesFolder => context.l10n.text('文件与网盘'),
    _ => key,
  };

  Widget _resourcesSliver() => SliverLayoutBuilder(
    builder: (context, constraints) =>
        _buildResourcesSliver(context, constraints.crossAxisExtent),
  );

  Widget _buildResourcesSliver(BuildContext context, double width) {
    final scale = _resourceTextScale(context);
    final minCardWidth = 150 * scale;
    final maxReadableColumns = math.max(
      1,
      ((width + _resourceServerGridCrossSpacing) /
              (minCardWidth + _resourceServerGridCrossSpacing))
          .floor(),
    );
    final preferredColumns = math.max(
      width >= minCardWidth * 2 + _resourceServerGridCrossSpacing ? 2 : 1,
      ((width + _resourceServerGridCrossSpacing) /
              (200 * scale + _resourceServerGridCrossSpacing))
          .floor(),
    );
    final columns = math.min(preferredColumns, maxReadableColumns).clamp(1, 8);

    if (_layout == _ResourceLayout.folder && _selectedFolderKey == null) {
      final folders = _folderEntries();
      return SliverGrid.builder(
        itemCount: folders.length,
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: columns,
          mainAxisSpacing: _resourceServerGridMainSpacing,
          crossAxisSpacing: _resourceServerGridCrossSpacing,
          mainAxisExtent: 122.0 * scale,
        ),
        itemBuilder: (context, index) => _FolderGroupCard(
          entry: folders[index],
          session: widget.session,
          onTap: () => setState(() => _selectedFolderKey = folders[index].key),
        ),
      );
    }

    final listMode = _layout == _ResourceLayout.list;
    final servers = _visibleServers;
    final remoteConnections = _visibleRemoteConnections;
    final hasLocal = _localSourceVisible;
    final fileCount = remoteConnections.length + (hasLocal ? 1 : 0);
    final gridHeight = 106.0 * scale;
    final gridStep = gridHeight + _resourceServerGridMainSpacing;
    final positions = <Offset>[];
    var listTop = 0.0;
    for (var index = 0; index < servers.length; index++) {
      positions.add(
        !listMode
            ? Offset(
                index % columns *
                    ((width + _resourceServerGridCrossSpacing) / columns),
                index ~/ columns * gridStep,
              )
            : Offset(0, listTop),
      );
      listTop += _resourceServerListHeight(context, servers[index]) + 12;
    }

    int? serverIndex(Key key) {
      final index = servers.indexWhere(
        (server) => key == ValueKey('resource-reorder-${server.id}'),
      );
      return index < 0 ? null : index;
    }

    Widget serverItem(BuildContext context, int index) {
      final grid = !listMode;
      final server = servers[index];
      return _CupertinoReorderableServerCard(
        key: ValueKey('resource-reorder-${server.id}'),
        server: server,
        grid: grid,
        gridHeight: gridHeight,
        position: positions[index],
        onDragStarted: () => _beginServerDrag(server.id),
        onMove: _previewServerReorder,
        onDrop: _commitServerDrag,
        onDragCanceled: _cancelServerDrag,
        onMore: (anchor) => _showServerMenu(server, anchor),
        child: _serverCard(server, grid),
      );
    }

    Widget fileItem(BuildContext context, int fileIndex) {
      if (fileIndex < remoteConnections.length) {
        final connection = remoteConnections[fileIndex];
        return _CupertinoFileSourceCard(
          grid: !listMode,
          icon: _protocolIcon(connection.protocol),
          tint: _protocolTint(connection.protocol),
          title: connection.name,
          detail: '${_protocolName(connection.protocol)} · ${_remoteSubtitle(connection)}',
          onOpen: () => _openRemoteConnection(connection),
          onMore: (anchor) => _showRemoteConnectionMenu(connection, anchor),
        );
      }
      return _CupertinoFileSourceCard(
        grid: !listMode,
        icon: CupertinoIcons.folder_fill,
        tint: CupertinoColors.systemBlue,
        title: '本地文件',
        detail: _localSourceLabel(),
        onOpen: _openLocal,
      );
    }

    return SliverMainAxisGroup(
      slivers: [
        if (servers.isNotEmpty && listMode)
          SliverList.builder(
            itemCount: servers.length * 2 - 1,
            findChildIndexCallback: (key) {
              final index = serverIndex(key);
              return index == null ? null : index * 2;
            },
            itemBuilder: (context, index) => index.isOdd
                ? const SizedBox(height: 12)
                : serverItem(context, index ~/ 2),
          )
        else if (!listMode)
          SliverGrid.builder(
            itemCount: servers.length + fileCount,
            findChildIndexCallback: serverIndex,
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: columns,
              mainAxisSpacing: _resourceServerGridMainSpacing,
              crossAxisSpacing: _resourceServerGridCrossSpacing,
              mainAxisExtent: gridHeight,
            ),
            itemBuilder: (context, index) => index < servers.length
                ? serverItem(context, index)
                : fileItem(context, index - servers.length),
          ),
        if (listMode && fileCount > 0 && servers.isNotEmpty)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(4, 22, 4, 10),
              child: Text(
                context.l10n.text(remoteConnections.isEmpty ? '文件' : '文件与网盘'),
                style: CupertinoTheme.of(context).textTheme.textStyle.copyWith(
                  fontSize: 18,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
        if (listMode && fileCount > 0)
          SliverList.separated(
            itemCount: fileCount,
            itemBuilder: fileItem,
            separatorBuilder: (_, _) => const SizedBox(height: 10),
          ),
      ],
    );
  }

  String _localSourceLabel() {
    final root = _localMediaRoot;
    if (root == null) return '选择设备文件夹';
    if (root.startsWith('content://')) return '已连接设备文件夹';
    final normalized = root.replaceAll(RegExp(r'[\\/]+$'), '');
    final separator = normalized.lastIndexOf(RegExp(r'[\\/]'));
    return separator < 0 ? normalized : normalized.substring(separator + 1);
  }

  String _protocolName(RemoteMediaProtocol protocol) => switch (protocol) {
    RemoteMediaProtocol.webDav => 'WebDAV',
    RemoteMediaProtocol.smb => 'SMB',
    _ => throw UnsupportedError(protocol.name),
  };

  IconData _protocolIcon(RemoteMediaProtocol protocol) => switch (protocol) {
    RemoteMediaProtocol.webDav => CupertinoIcons.globe,
    RemoteMediaProtocol.smb => CupertinoIcons.desktopcomputer,
    _ => throw UnsupportedError(protocol.name),
  };

  Color _protocolTint(RemoteMediaProtocol protocol) => switch (protocol) {
    RemoteMediaProtocol.webDav => CupertinoColors.systemGreen,
    RemoteMediaProtocol.smb => CupertinoColors.systemPink,
    _ => throw UnsupportedError(protocol.name),
  };

  String _remoteSubtitle(RemoteMediaConnection connection) =>
      switch (connection.protocol) {
        RemoteMediaProtocol.webDav => connection.endpoint,
        RemoteMediaProtocol.smb =>
          '${connection.endpoint}${connection.normalizedSmbRoot}',
        _ => throw UnsupportedError(connection.protocol.name),
      };

  Widget _serverCard(Server server, bool grid) => _CupertinoResourceCard(
    server: server,
    selected: widget.session.activeServer?.id == server.id,
    grid: grid,
    summary: _serverSummaries.putIfAbsent(
      server.id,
      () => _ResourceServerSummary(server),
    ),
    reachability: widget.session.serverReachability(server),
    loginExpired: widget.session.loginExpired(server),
    refreshing: _refreshing,
    showStatistics: widget.preferences.showServerStatistics,
    showLastOpened: widget.preferences.showServerLastOpened,
    onOpen: () => widget.onOpen(server),
    onMore: (anchor) => _showServerMenu(server, anchor),
  );
}

class _ResourceFolderEntry {
  const _ResourceFolderEntry({
    required this.key,
    required this.title,
    required this.servers,
    required this.fileCount,
  });

  final String key;
  final String title;
  final List<Server> servers;
  final int fileCount;

  int get totalCount => servers.length + fileCount;
}

class _FolderGroupCard extends StatelessWidget {
  const _FolderGroupCard({
    required this.entry,
    required this.session,
    required this.onTap,
  });

  final _ResourceFolderEntry entry;
  final SessionController session;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final surface = CupertinoColors.secondarySystemGroupedBackground.resolveFrom(
      context,
    );
    var onlineCount = 0;
    var offlineCount = 0;
    for (final server in entry.servers) {
      final reachable = session.serverReachability(server);
      if (reachable == false) {
        offlineCount++;
      } else if (reachable == true) {
        onlineCount++;
      }
    }
    final previewServers = entry.servers.take(4).toList();
    final extraCount = entry.servers.length - previewServers.length;

    return CupertinoButton(
      padding: EdgeInsets.zero,
      onPressed: onTap,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned(
            top: 0,
            left: 0,
            child: Container(
              width: 68,
              height: 18,
              decoration: BoxDecoration(
                color: surface,
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(10),
                ),
              ),
            ),
          ),
          Container(
            margin: const EdgeInsets.only(top: 7),
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
            decoration: ShapeDecoration(
              color: surface,
              shape: RoundedSuperellipseBorder(
                borderRadius: BorderRadius.circular(18),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        entry.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 15.5,
                          fontWeight: FontWeight.w600,
                          color: CupertinoColors.label.resolveFrom(context),
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: CupertinoColors.tertiarySystemFill.resolveFrom(
                          context,
                        ),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        '${entry.totalCount}',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: CupertinoColors.secondaryLabel.resolveFrom(
                            context,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                if (entry.servers.isNotEmpty)
                  Row(
                    children: [
                      if (onlineCount > 0) ...[
                        _statusCountPill(
                          context,
                          color: CupertinoColors.systemGreen,
                          icon: CupertinoIcons.check_mark_circled,
                          count: onlineCount,
                        ),
                        const SizedBox(width: 6),
                      ],
                      if (offlineCount > 0)
                        _statusCountPill(
                          context,
                          color: CupertinoColors.systemRed,
                          icon: CupertinoIcons.xmark_circle,
                          count: offlineCount,
                        ),
                    ],
                  )
                else
                  Text(
                    context.l10n.text('本地与远程挂载'),
                    style: CoveCupertinoTypography.metadata(context),
                  ),
                const Spacer(),
                if (previewServers.isNotEmpty)
                  SizedBox(
                    height: 30,
                    child: Stack(
                      children: [
                        for (var i = 0; i < previewServers.length; i++)
                          Positioned(
                            left: i * 21.0,
                            child: _miniAvatar(
                              context,
                              previewServers[i],
                              surface,
                            ),
                          ),
                        if (extraCount > 0)
                          Positioned(
                            left: previewServers.length * 21.0,
                            child: Container(
                              width: 28,
                              height: 28,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: CupertinoColors.tertiarySystemFill
                                    .resolveFrom(context),
                                shape: BoxShape.circle,
                                border: Border.all(color: surface, width: 1.5),
                              ),
                              child: Text(
                                '+$extraCount',
                                style: TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w600,
                                  color: CupertinoColors.secondaryLabel
                                      .resolveFrom(context),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  )
                else
                  Icon(
                    CupertinoIcons.folder_fill,
                    size: 24,
                    color: CupertinoColors.systemBlue.resolveFrom(context),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _statusCountPill(
    BuildContext context, {
    required Color color,
    required IconData icon,
    required int count,
  }) {
    final resolved = CupertinoDynamicColor.resolve(color, context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: resolved.withValues(alpha: .14),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: resolved),
          const SizedBox(width: 3),
          Text(
            '$count',
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              color: resolved,
            ),
          ),
        ],
      ),
    );
  }

  Widget _miniAvatar(BuildContext context, Server server, Color borderColor) {
    final icon = server.icon;
    Widget image;
    if (icon == null || icon.isEmpty) {
      image = Padding(
        padding: const EdgeInsets.all(5),
        child: Image.asset(
          server.kind == ServerKind.emby
              ? 'assets/images/servers/emby.png'
              : 'assets/images/servers/jellyfin.png',
          fit: BoxFit.contain,
        ),
      );
    } else if (icon.startsWith('asset:')) {
      image = Image.asset(icon.substring('asset:'.length), fit: BoxFit.cover);
    } else {
      image = CachedNetworkImage(
        imageUrl: icon,
        httpHeaders: ServerIconCache.headersFor(server, icon),
        cacheKey: ServerIconCache.keyFor(icon),
        cacheManager: CoveImageCacheManager.instance,
        fit: BoxFit.cover,
      );
    }
    return Container(
      width: 28,
      height: 28,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: CupertinoColors.systemBackground.resolveFrom(context),
        shape: BoxShape.circle,
        border: Border.all(color: borderColor, width: 1.5),
      ),
      child: image,
    );
  }
}

Widget _sourceFolderIcon(Color color, {double size = 26}) => SizedBox.square(
  dimension: size,
  child: Stack(
    alignment: Alignment.center,
    children: [
      Icon(CupertinoIcons.folder_fill, size: size, color: color),
      Positioned(
        left: size * .08,
        right: size * .08,
        bottom: size * .12,
        height: size * .46,
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(size * .14),
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color.lerp(color, CupertinoColors.white, .34)!, color],
            ),
          ),
        ),
      ),
    ],
  ),
);

class _CupertinoFileSourceCard extends StatelessWidget {
  const _CupertinoFileSourceCard({
    required this.grid,
    required this.icon,
    required this.tint,
    required this.title,
    required this.detail,
    required this.onOpen,
    this.onMore,
  });

  final bool grid;
  final IconData icon;
  final Color tint;
  final String title;
  final String detail;
  final VoidCallback onOpen;
  final Future<void> Function(Rect anchor)? onMore;

  @override
  Widget build(BuildContext context) {
    final surface = CupertinoColors.secondarySystemGroupedBackground
        .resolveFrom(context);
    final resolvedTint = CupertinoDynamicColor.resolve(tint, context);
    final radius = BorderRadius.circular(grid ? 16 : 20);
    final neutral = !grid && CoveCupertinoLayout.usesAndroidStyle(context);
    final base = grid ? CupertinoColors.systemGrey6.resolveFrom(context) : surface;
    return Semantics(
      button: true,
      label: '$title，$detail',
      child: Container(
        height: grid ? null : _resourceFileListHeight(context),
        decoration: ShapeDecoration(
          color: neutral ? surface : null,
          gradient: neutral
              ? null
              : LinearGradient(
                  begin: Alignment.bottomLeft,
                  end: Alignment.topRight,
                  colors: [base, Color.lerp(base, resolvedTint, .15)!],
                ),
          shape: RoundedSuperellipseBorder(borderRadius: radius),
        ),
        child: ClipRSuperellipse(
          borderRadius: radius,
          child: material.Material(
            color: const Color(0x00000000),
            child: material.InkWell(
              onTap: onOpen,
              child: grid
                  ? Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(child: _title(context, 14)),
                              const SizedBox(width: 4),
                              _icon(34, resolvedTint),
                            ],
                          ),
                          const Spacer(),
                          Row(
                            children: [
                              Expanded(child: _secondary(context, detail, 12)),
                              if (onMore != null) _moreButton(context),
                            ],
                          ),
                        ],
                      ),
                    )
                  : _listContent(context, resolvedTint),
            ),
          ),
        ),
      ),
    );
  }

  Widget _listContent(BuildContext context, Color resolvedTint) => Padding(
    padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
    child: Row(
      children: [
        _icon(38, resolvedTint),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _title(context, 16),
              const SizedBox(height: 3),
              _secondary(context, detail, 13),
            ],
          ),
        ),
        if (onMore != null)
          _moreButton(context)
        else
          Padding(
            padding: const EdgeInsets.only(right: 6),
            child: Icon(
              CupertinoIcons.chevron_forward,
              size: 16,
              color: CupertinoColors.tertiaryLabel.resolveFrom(context),
            ),
          ),
      ],
    ),
  );

  Widget _moreButton(BuildContext context) => Builder(
    builder: (anchorContext) => CupertinoButton(
      minimumSize: const Size.square(28),
      padding: EdgeInsets.zero,
      onPressed: () {
        final box = anchorContext.findRenderObject();
        if (box is RenderBox && box.hasSize) {
          unawaited(onMore!(box.localToGlobal(Offset.zero) & box.size));
        }
      },
      child: Icon(
        CupertinoIcons.ellipsis,
        size: 16,
        color: CupertinoColors.secondaryLabel.resolveFrom(context),
      ),
    ),
  );

  Widget _icon(double size, Color resolvedTint) {
    if (icon == CupertinoIcons.folder_fill) {
      return _sourceFolderIcon(resolvedTint, size: size);
    }
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: resolvedTint.withValues(alpha: .16),
        shape: BoxShape.circle,
      ),
      child: Icon(icon, color: resolvedTint, size: size * .52),
    );
  }

  Widget _title(BuildContext context, double fontSize) => Text(
    title,
    maxLines: 1,
    overflow: TextOverflow.ellipsis,
    style: TextStyle(
      fontSize: fontSize,
      height: 1.18,
      fontWeight: FontWeight.w600,
      color: CupertinoColors.label.resolveFrom(context),
    ),
  );

  Widget _secondary(BuildContext context, String value, double fontSize) =>
      Text(
        value,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontSize: fontSize,
          height: 1.2,
          color: CupertinoColors.secondaryLabel.resolveFrom(context),
        ),
      );
}

class _CupertinoReorderableServerCard extends StatefulWidget {
  const _CupertinoReorderableServerCard({
    super.key,
    required this.server,
    required this.grid,
    required this.gridHeight,
    required this.position,
    required this.onDragStarted,
    required this.onMove,
    required this.onDrop,
    required this.onDragCanceled,
    required this.onMore,
    required this.child,
  });

  final Server server;
  final bool grid;
  final double gridHeight;
  final Offset position;
  final VoidCallback onDragStarted;
  final void Function(String sourceId, String targetId) onMove;
  final Future<void> Function() onDrop;
  final VoidCallback onDragCanceled;
  final Future<void> Function(Rect anchor) onMore;
  final Widget child;

  @override
  State<_CupertinoReorderableServerCard> createState() =>
      _CupertinoReorderableServerCardState();
}

class _CupertinoReorderableServerCardState
    extends State<_CupertinoReorderableServerCard>
    with SingleTickerProviderStateMixin {
  var _dragging = false;
  late final AnimationController _move = AnimationController(vsync: this);
  Offset _startOffset = Offset.zero;
  double _dragDistance = 0;

  Offset get _offset =>
      _startOffset * (1 - Curves.easeOutCubic.transform(_move.value));

  @override
  void didUpdateWidget(covariant _CupertinoReorderableServerCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.position == widget.position) return;
    final duration = CoveMotion.duration(
      context,
      standard: CoveCupertinoTokens.stateDuration,
      reduced: Duration.zero,
    );
    if (_dragging ||
        oldWidget.grid != widget.grid ||
        duration == Duration.zero) {
      _startOffset = Offset.zero;
      _move.stop();
      return;
    }
    _startOffset = _offset + oldWidget.position - widget.position;
    _move.duration = duration;
    _move.forward(from: 0);
  }

  @override
  void dispose() {
    _move.dispose();
    super.dispose();
  }

  void _setDragging(bool value) {
    if (mounted && _dragging != value) setState(() => _dragging = value);
  }

  void _showMenu() {
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.hasSize) return;
    unawaited(widget.onMore(box.localToGlobal(Offset.zero) & box.size));
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) => DragTarget<String>(
      onWillAcceptWithDetails: (_) => true,
      onMove: (details) => widget.onMove(details.data, widget.server.id),
      builder: (context, candidates, rejected) => Semantics(
        hint: '按住拖动调整顺序',
        onLongPress: _showMenu,
        child: LongPressDraggable<String>(
          data: widget.server.id,
          maxSimultaneousDrags: 1,
          hapticFeedbackOnStart: true,
          onDragStarted: () {
            _dragDistance = 0;
            _setDragging(true);
            widget.onDragStarted();
          },
          onDragUpdate: (details) => _dragDistance += details.delta.distance,
          onDragEnd: (details) {
            _setDragging(false);
            if (details.wasAccepted && _dragDistance > 8) {
              unawaited(widget.onDrop());
            } else {
              widget.onDragCanceled();
              if (details.wasAccepted) _showMenu();
            }
          },
          feedback: IgnorePointer(
            child: SizedBox(
              width: constraints.maxWidth,
              height: widget.grid
                  ? widget.gridHeight
                  : _resourceServerListHeight(context, widget.server),
              child: widget.child,
            ),
          ),
          child: AnimatedBuilder(
            animation: _move,
            builder: (context, child) => Transform.translate(
              offset: _offset,
              transformHitTests: false,
              child: child,
            ),
            child: Opacity(opacity: _dragging ? 0 : 1, child: widget.child),
          ),
        ),
      ),
    ),
  );
}

class _ResourceServerSummary extends ChangeNotifier {
  _ResourceServerSummary(this.server) {
    _repository = MediaServerRepository();
    controller = ServerLibrarySummaryController(
      server,
      () => _fetch(),
      abortableFetch: (abortTrigger) => _fetch(abortTrigger: abortTrigger),
    );
    controller.addListener(notifyListeners);
    unawaited(controller.load());
  }

  final Server server;
  late final MediaServerRepository _repository;
  late final ServerLibrarySummaryController controller;
  Duration? duration;
  var _disposed = false;

  bool matches(Server other) =>
      server.kind == other.kind &&
      server.url == other.url &&
      server.token == other.token &&
      server.userId == other.userId &&
      server.deviceId == other.deviceId;

  Future<ServerLibrarySummary> _fetch({Future<void>? abortTrigger}) async {
    final stopwatch = Stopwatch()..start();
    var succeeded = false;
    try {
      final summary = await _repository.librarySummary(
        server,
        abortTrigger: abortTrigger,
      );
      succeeded = summary.isReachable;
      return summary;
    } finally {
      stopwatch.stop();
      if (!_disposed) {
        duration = succeeded ? stopwatch.elapsed : null;
        notifyListeners();
      }
    }
  }

  void refresh() {
    duration = null;
    unawaited(controller.refresh());
  }

  @override
  void dispose() {
    _disposed = true;
    controller.removeListener(notifyListeners);
    controller.dispose();
    _repository.dispose();
    super.dispose();
  }
}

class _CupertinoResourceCard extends StatefulWidget {
  const _CupertinoResourceCard({
    required this.server,
    required this.selected,
    required this.grid,
    required this.summary,
    required this.reachability,
    required this.loginExpired,
    required this.refreshing,
    required this.showStatistics,
    required this.showLastOpened,
    required this.onOpen,
    required this.onMore,
  });

  final Server server;
  final bool selected;
  final bool grid;
  final _ResourceServerSummary summary;
  final bool? reachability;
  final bool loginExpired;
  final bool refreshing;
  final bool showStatistics;
  final bool showLastOpened;
  final VoidCallback onOpen;
  final Future<void> Function(Rect anchor) onMore;

  @override
  State<_CupertinoResourceCard> createState() => _CupertinoResourceCardState();
}

class _CupertinoResourceCardState extends State<_CupertinoResourceCard> {
  static final Map<String, Color> _iconColorCache = {};

  late Color _iconColor = _initialIconColor(widget.server);

  @override
  void initState() {
    super.initState();
    unawaited(_loadIconColor());
  }

  @override
  void didUpdateWidget(covariant _CupertinoResourceCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.server.icon != widget.server.icon ||
        oldWidget.server.kind != widget.server.kind) {
      _iconColor = _initialIconColor(widget.server);
      unawaited(_loadIconColor());
    }
    if (widget.reachability == false && oldWidget.reachability != false) {
      widget.summary.duration = null;
    }
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: widget.summary,
    builder: (context, _) {
      final surface = CupertinoColors.secondarySystemGroupedBackground
          .resolveFrom(context);
      final brightness = CupertinoTheme.brightnessOf(context);
      final accent = _cardAccent(brightness);
      final neutral = !widget.grid && CoveCupertinoLayout.usesAndroidStyle(context);
      final base = widget.grid ? CupertinoColors.systemGrey6.resolveFrom(context) : surface;
      final baseSurface = neutral ? surface : Color.lerp(
        base,
        accent,
        brightness == Brightness.dark ? .08 : .015,
      )!;
      final tintedSurface = Color.lerp(
        base,
        accent,
        brightness == Brightness.dark ? .20 : .18,
      )!;
      final cardRadius = BorderRadius.circular(widget.grid ? 16 : 20);
      return AnimatedContainer(
        duration: CoveMotion.duration(
          context,
          standard: CoveCupertinoTokens.stateDuration,
          reduced: const Duration(milliseconds: 80),
        ),
        height: widget.grid
            ? null
            : _resourceServerListHeight(context, widget.server),
        decoration: ShapeDecoration(
          color: neutral ? surface : null,
          gradient: neutral
              ? null
              : LinearGradient(
                  begin: Alignment.bottomLeft,
                  end: Alignment.topRight,
                  colors: [baseSurface, tintedSurface],
                ),
          shape: CoveShape.of(cardRadius),
        ),
        child: Semantics(
          button: true,
          selected: widget.selected,
          label: _cardSemanticLabel(context),
          hint: '打开媒体库',
          onTap: widget.onOpen,
          child: ClipRSuperellipse(
            borderRadius: cardRadius,
            child: material.Material(
              color: const Color(0x00000000),
              child: material.InkWell(
                onTap: widget.onOpen,
                child: widget.grid
                    ? _gridContent(context)
                    : _listContent(context),
              ),
            ),
          ),
        ),
      );
    },
  );

  Widget _moreButton(BuildContext context) => Builder(
    builder: (anchorContext) => CupertinoButton(
      minimumSize: Size.square(CoveCupertinoLayout.usesAndroidStyle(context) ? 36 : 28),
      padding: EdgeInsets.zero,
      onPressed: () {
        final box = anchorContext.findRenderObject();
        if (box is RenderBox && box.hasSize) {
          unawaited(widget.onMore(box.localToGlobal(Offset.zero) & box.size));
        }
      },
      child: Icon(
        CupertinoIcons.ellipsis,
        size: 16,
        color: CupertinoColors.secondaryLabel.resolveFrom(context),
      ),
    ),
  );

  Widget _gridContent(BuildContext context) {
    final hasNote = widget.server.note.trim().isNotEmpty;
    return Padding(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _serverName(context, 14),
                    if (hasNote) ...[
                      const SizedBox(height: 3),
                      _note(context, 11.5),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 4),
              Builder(
                builder: (anchor) => CupertinoButton(
                  padding: EdgeInsets.zero,
                  minimumSize: const Size.square(36),
                  onPressed: () {
                    final box = anchor.findRenderObject() as RenderBox;
                    unawaited(widget.onMore(box.localToGlobal(Offset.zero) & box.size));
                  },
                  child: _serverAvatar(context, 34),
                ),
              ),
            ],
          ),
          const Spacer(),
          if (widget.showStatistics) ...[
            _statistics(context, grid: true),
            const SizedBox(height: 4),
          ],
          _metadataRow(context),
        ],
      ),
    );
  }

  Widget _listContent(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
    child: Row(
      children: [
        _serverAvatar(context, 40),
        const SizedBox(width: 11),
        Expanded(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _serverName(context, 16),
              const SizedBox(height: 3),
              _metadataRow(context),
              if (widget.server.note.trim().isNotEmpty) ...[
                const SizedBox(height: 2),
                _note(context, 12),
              ],
            ],
          ),
        ),
        if (widget.showStatistics) ...[
          const SizedBox(width: 8),
          SizedBox(width: 72, child: _statistics(context, grid: false)),
        ],
        const SizedBox(width: 2),
        _moreButton(context),
      ],
    ),
  );

  Widget _metadataRow(BuildContext context) {
    final latency = _latencyBadge();
    final opened = widget.showLastOpened
        ? _lastOpenedLabel(context, widget.server.lastOpenedAt)
        : null;
    final route = widget.server.routeName.trim();
    final customRoute = route.isNotEmpty && route != '主线路';
    if (widget.grid) {
      final style = TextStyle(
        fontSize: 11.5,
        height: 1.2,
        color: CupertinoColors.secondaryLabel.resolveFrom(context),
      );
      final showRoute = customRoute && widget.reachability != false &&
          !widget.loginExpired && !widget.refreshing;
      return Row(
        children: [
          Expanded(
            child: Text(
              showRoute ? route : latency?.$1 ?? route,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: showRoute ? style : style.copyWith(color: latency?.$2),
            ),
          ),
          if (opened != null)
            Text(opened, style: style),
        ],
      );
    }
    final parts = <String>[if (customRoute) route, ?opened];
    if (latency == null && parts.isEmpty) return const SizedBox.shrink();
    return Text.rich(
      TextSpan(children: [
        if (latency != null)
          TextSpan(text: latency.$1, style: TextStyle(color: latency.$2)),
        if (latency != null && parts.isNotEmpty) const TextSpan(text: ' · '),
        TextSpan(text: parts.join(' · ')),
      ]),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
        fontSize: 12,
        height: 1.2,
        fontFeatures: const [ui.FontFeature.tabularFigures()],
        color: CupertinoColors.secondaryLabel.resolveFrom(context),
      ),
    );
  }

  (String, Color)? _latencyBadge() {
    if (widget.refreshing) {
      return ('刷新中', CupertinoColors.secondaryLabel.resolveFrom(context));
    }
    final summary = widget.summary.controller;
    if (widget.loginExpired) {
      return ('需重新登录', CupertinoColors.systemRed.resolveFrom(context));
    }
    if (widget.reachability == false) {
      return ('连接不可用', CupertinoColors.systemRed.resolveFrom(context));
    }
    if (summary.error != null || summary.refreshError != null) {
      return ('统计暂不可用', CupertinoColors.secondaryLabel.resolveFrom(context));
    }
    final duration = widget.summary.duration;
    if (duration == null) {
      return summary.isLoading
          ? ('加载中', CupertinoColors.secondaryLabel.resolveFrom(context))
          : null;
    }
    final ms = duration.inMilliseconds;
    final label = ms < 1000
        ? '${ms}ms'
        : '${(ms / 1000).toStringAsFixed(1)}s';
    return (label, CupertinoColors.secondaryLabel.resolveFrom(context));
  }

  Widget _serverName(
    BuildContext context,
    double fontSize, {
    int maxLines = 1,
  }) => Text(
    widget.server.displayName,
    maxLines: maxLines,
    overflow: TextOverflow.ellipsis,
    style: TextStyle(
      fontSize: fontSize,
      height: 1.18,
      fontWeight: FontWeight.w600,
      color: CupertinoColors.label.resolveFrom(context),
    ),
  );

  Widget _note(BuildContext context, double fontSize) => Text(
    widget.server.note.trim(),
    maxLines: 1,
    overflow: TextOverflow.ellipsis,
    style: TextStyle(
      fontSize: fontSize,
      height: 1.2,
      color: CupertinoColors.secondaryLabel.resolveFrom(context),
    ),
  );

  Widget _statistics(BuildContext context, {required bool grid}) {
    final summary = widget.summary.controller.data;
    final color = CupertinoColors.secondaryLabel.resolveFrom(context);
    if (grid) {
      return FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerLeft,
        child: Text(
          '电影 ${summary?.movies ?? '--'}   剧集 ${summary?.series ?? '--'}',
          maxLines: 1,
          style: TextStyle(fontSize: 11.5, height: 1.2, color: color),
        ),
      );
    }
    const fontSize = 12.0;
    final movie = _count(
      CupertinoIcons.film,
      summary?.movies,
      color,
      fontSize,
      alignEnd: true,
    );
    final series = _count(
      CupertinoIcons.tv,
      summary?.series,
      color,
      fontSize,
      alignEnd: true,
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [movie, const SizedBox(height: 6), series],
    );
  }

  Widget _count(
    IconData icon,
    int? value,
    Color color,
    double fontSize, {
    bool alignEnd = false,
  }) => Row(
    mainAxisAlignment: alignEnd
        ? MainAxisAlignment.end
        : MainAxisAlignment.start,
    children: [
      Icon(icon, size: fontSize + 2.5, color: color),
      const SizedBox(width: 4),
      Flexible(
        child: FittedBox(
          fit: BoxFit.scaleDown,
          alignment: alignEnd ? Alignment.centerRight : Alignment.centerLeft,
          child: Text(
            value == null ? '--' : '$value',
            maxLines: 1,
            style: TextStyle(
              fontSize: fontSize,
              height: 1.2,
              fontFeatures: const [ui.FontFeature.tabularFigures()],
              color: color,
            ),
          ),
        ),
      ),
    ],
  );

  Widget _serverAvatar(BuildContext context, double size) => Stack(
    clipBehavior: Clip.none,
    children: [
      Container(
        width: size,
        height: size,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: _iconColor.withValues(alpha: .10),
          shape: BoxShape.circle,
        ),
        child: _serverIcon(size),
      ),
      if (widget.selected)
        Positioned(
          right: -4,
          bottom: -2,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: CupertinoColors.secondarySystemGroupedBackground.resolveFrom(context),
              shape: BoxShape.circle,
            ),
            child: Icon(
              CupertinoIcons.check_mark_circled_solid,
              color: CupertinoColors.systemBlue.resolveFrom(context),
              size: 18,
            ),
          ),
        ),
    ],
  );

  Widget _serverIcon(double size) {
    final icon = widget.server.icon;
    if (icon == null || icon.isEmpty) return _defaultServerIcon(size);
    if (icon.startsWith('asset:')) {
      return Image.asset(
        icon.substring('asset:'.length),
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => _defaultServerIcon(size),
      );
    }
    return CachedNetworkImage(
      imageUrl: icon,
      httpHeaders: ServerIconCache.headersFor(widget.server, icon),
      cacheKey: ServerIconCache.keyFor(icon),
      cacheManager: CoveImageCacheManager.instance,
      fit: BoxFit.cover,
      placeholder: (_, _) => _defaultServerIcon(size),
      errorWidget: (_, _, _) => _defaultServerIcon(size),
    );
  }

  Widget _defaultServerIcon(double size) => Padding(
    padding: EdgeInsets.all(size * .18),
    child: Image.asset(
      widget.server.kind == ServerKind.emby
          ? 'assets/images/servers/emby.png'
          : 'assets/images/servers/jellyfin.png',
      fit: BoxFit.contain,
    ),
  );

  Future<void> _loadIconColor() async {
    final key = _iconColorKey();
    if (key == _defaultIconAsset() || key == 'asset:${_defaultIconAsset()}') {
      return;
    }
    final cached = _iconColorCache[key];
    if (cached != null) {
      if (mounted && _iconColor != cached) setState(() => _iconColor = cached);
      return;
    }
    final provider = _iconProvider();
    final stream = provider.resolve(
      const ImageConfiguration(size: Size.square(64)),
    );
    final completer = Completer<ui.Image?>();
    late final ImageStreamListener listener;
    listener = ImageStreamListener(
      (info, _) {
        stream.removeListener(listener);
        if (!completer.isCompleted) completer.complete(info.image);
      },
      onError: (Object _, StackTrace? _) {
        stream.removeListener(listener);
        if (!completer.isCompleted) completer.complete(null);
      },
    );
    stream.addListener(listener);
    final image = await completer.future.timeout(
      const Duration(seconds: 5),
      onTimeout: () {
        stream.removeListener(listener);
        return null;
      },
    );
    if (image == null) {
      if (mounted && key == _iconColorKey()) {
        setState(() => _iconColor = _fallbackIconColor(widget.server.kind));
      }
      return;
    }
    final color = await _dominantIconColor(image);
    if (color == null) return;
    _iconColorCache[key] = color;
    if (mounted && key == _iconColorKey()) setState(() => _iconColor = color);
  }

  ImageProvider _iconProvider() {
    final icon = widget.server.icon;
    if (icon == null || icon.isEmpty) {
      return ResizeImage.resizeIfNeeded(
        64,
        64,
        AssetImage(_defaultIconAsset()),
      );
    }
    if (icon.startsWith('asset:')) {
      return ResizeImage.resizeIfNeeded(
        64,
        64,
        AssetImage(icon.substring('asset:'.length)),
      );
    }
    return CachedNetworkImageProvider(
      icon,
      maxWidth: 64,
      maxHeight: 64,
      headers: ServerIconCache.headersFor(widget.server, icon),
      cacheKey: ServerIconCache.keyFor(icon),
      cacheManager: CoveImageCacheManager.instance,
    );
  }

  String _iconColorKey() => widget.server.icon?.trim().isNotEmpty == true
      ? widget.server.icon!.trim()
      : _defaultIconAsset();

  String _defaultIconAsset() => widget.server.kind == ServerKind.emby
      ? 'assets/images/servers/emby.png'
      : 'assets/images/servers/jellyfin.png';

  Future<Color?> _dominantIconColor(ui.Image image) async {
    final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
    if (data == null) return null;
    const binCount = 24;
    final weights = List<double>.filled(binCount, 0);
    final red = List<double>.filled(binCount, 0);
    final green = List<double>.filled(binCount, 0);
    final blue = List<double>.filled(binCount, 0);
    var fallbackWeight = 0.0;
    var fallbackRed = 0.0;
    var fallbackGreen = 0.0;
    var fallbackBlue = 0.0;
    final bytes = data.buffer.asUint8List();
    final pixelStride = math
        .sqrt((image.width * image.height) / 4096)
        .floor()
        .clamp(1, 16)
        .toInt();
    for (var y = 0; y < image.height; y += pixelStride) {
      for (var x = 0; x < image.width; x += pixelStride) {
        final offset = (y * image.width + x) * 4;
        final alpha = bytes[offset + 3] / 255;
        if (alpha < .45) continue;
        final r = bytes[offset] / 255;
        final g = bytes[offset + 1] / 255;
        final b = bytes[offset + 2] / 255;
        final maximum = math.max(r, math.max(g, b));
        final minimum = math.min(r, math.min(g, b));
        final delta = maximum - minimum;
        final saturation = maximum == 0 ? 0.0 : delta / maximum;
        if (maximum > .12 && maximum < .98) {
          fallbackWeight += alpha;
          fallbackRed += r * alpha;
          fallbackGreen += g * alpha;
          fallbackBlue += b * alpha;
        }
        if (saturation < .18 || maximum < .18 || maximum > .97) continue;
        final pixelWeight = alpha * saturation * (.45 + maximum);
        final hue = switch (maximum) {
          _ when delta == 0 => 0.0,
          _ when maximum == r => ((g - b) / delta) % 6,
          _ when maximum == g => ((b - r) / delta) + 2,
          _ => ((r - g) / delta) + 4,
        };
        final normalizedHue = ((hue * 60) + 360) % 360;
        final bin = (normalizedHue / 360 * binCount).floor() % binCount;
        weights[bin] += pixelWeight;
        red[bin] += r * pixelWeight;
        green[bin] += g * pixelWeight;
        blue[bin] += b * pixelWeight;
      }
    }
    var strongest = 0;
    for (var index = 1; index < binCount; index++) {
      if (weights[index] > weights[strongest]) strongest = index;
    }
    if (weights[strongest] > 0) {
      return Color.fromARGB(
        255,
        (red[strongest] / weights[strongest] * 255).round(),
        (green[strongest] / weights[strongest] * 255).round(),
        (blue[strongest] / weights[strongest] * 255).round(),
      );
    }
    if (fallbackWeight == 0) return null;
    return Color.fromARGB(
      255,
      (fallbackRed / fallbackWeight * 255).round(),
      (fallbackGreen / fallbackWeight * 255).round(),
      (fallbackBlue / fallbackWeight * 255).round(),
    );
  }

  static Color _fallbackIconColor(ServerKind kind) => kind == ServerKind.emby
      ? const Color(0xFF52B54B)
      : const Color(0xFF7563C8);

  static Color _initialIconColor(Server server) {
    final icon = server.icon?.trim();
    final defaultIcon = server.kind == ServerKind.emby
        ? 'asset:assets/images/servers/emby.png'
        : 'asset:assets/images/servers/jellyfin.png';
    if (icon == null || icon.isEmpty || icon == defaultIcon) {
      return _fallbackIconColor(server.kind);
    }
    return const Color(0xFF8E8E93);
  }

  Color _cardAccent(Brightness brightness) {
    final hsl = HSLColor.fromColor(_iconColor);
    if (hsl.saturation < .12) return _iconColor;
    return hsl
        .withSaturation(hsl.saturation.clamp(.32, .70))
        .withLightness(brightness == Brightness.dark ? .52 : .64)
        .toColor();
  }

  String _cardSemanticLabel(BuildContext context) {
    final summary = widget.summary.controller.data;
    final opened = widget.server.lastOpenedAt == null
        ? _lastOpenedLabel(context, null)
        : '最近访问 ${_lastOpenedLabel(context, widget.server.lastOpenedAt)}';
    final counts = summary == null
        ? '电影和剧集统计暂无数据'
        : '电影 ${summary.movies}，剧集 ${summary.series}';
    final note = widget.server.note.trim();
    return '${widget.server.displayName}，${widget.server.routeName}，$opened，$counts'
        '${note.isEmpty ? '' : '，备注 $note'}';
  }
}

String _lastOpenedLabel(BuildContext context, DateTime? value) {
  if (value == null) return context.l10n.text('从未访问');
  final elapsed = DateTime.now().difference(value);
  if (elapsed.inMinutes < 1) return context.l10n.text('刚刚访问');
  if (elapsed.inHours < 1) {
    return context.l10n.format('{minutes} 分钟前', {'minutes': elapsed.inMinutes});
  }
  if (elapsed.inDays < 1) {
    return context.l10n.format('{hours} 小时前', {'hours': elapsed.inHours});
  }
  return context.l10n.format('{days} 天前', {'days': elapsed.inDays});
}
