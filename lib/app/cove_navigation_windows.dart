part of 'cove_navigation.dart';

/// Keeps a Windows page inside the desktop shell while allowing its content
/// to use the existing Navigator 1.0 push/pop APIs. The stage is held by the
/// initial route so child pages resolve their nearest Navigator to this
/// content stack instead of the application root.
class CoveWindowsContentNavigator extends StatefulWidget {
  const CoveWindowsContentNavigator({
    super.key,
    required this.child,
    required this.onGenerateRoute,
    this.navigatorKey,
    this.observers = const <NavigatorObserver>[],
  });

  final Widget child;
  final RouteFactory onGenerateRoute;
  final GlobalKey<NavigatorState>? navigatorKey;
  final List<NavigatorObserver> observers;

  @override
  State<CoveWindowsContentNavigator> createState() =>
      _CoveWindowsContentNavigatorState();
}

class _CoveWindowsContentNavigatorState
    extends State<CoveWindowsContentNavigator> {
  late final ValueNotifier<Widget> _stage;

  @override
  void initState() {
    super.initState();
    _stage = ValueNotifier<Widget>(widget.child);
  }

  @override
  void didUpdateWidget(covariant CoveWindowsContentNavigator oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.child != widget.child) _stage.value = widget.child;
  }

  @override
  void dispose() {
    _stage.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Navigator(
    key: widget.navigatorKey,
    observers: widget.observers,
    onGenerateRoute: widget.onGenerateRoute,
    onGenerateInitialRoutes: (_, _) => [
      PageRouteBuilder<void>(
        settings: const RouteSettings(name: '_windows-shell-stage'),
        transitionDuration: Duration.zero,
        reverseTransitionDuration: Duration.zero,
        pageBuilder: (context, animation, secondaryAnimation) =>
            ValueListenableBuilder<Widget>(
              valueListenable: _stage,
              builder: (context, child, _) => child,
            ),
      ),
    ],
  );
}

/// Seamless WinUI 3 desktop shell modeled after RodelPlayer (小幻影视).
///
/// Uses a full-height left navigation pane separated from the content stage by
/// a single 1px vertical hairline — with no horizontal title-bar divider line,
/// a signature category switcher card inside the pane, divider-free groups,
/// and a borderless floating content header.
class CoveWindowsNavigationView extends StatefulWidget {
  const CoveWindowsNavigationView({
    super.key,
    required this.selectedIndex,
    required this.onSelected,
    required this.destinations,
    required this.child,
    this.title = 'CovePlayer',
    this.leading,
    this.onSearch,
    this.searchPlaceholder,
    this.servers = const [],
    this.serverSectionLabel,
    this.serverSectionDestinations = const [],
    this.mediaCategory,
    this.onMediaCategoryChanged,
    this.mediaSourceSectionLabel,
    this.mediaSourceDestinations = const [],
    this.onlineMediaActions = const [],
    this.fileServiceActions = const [],
    this.footerDestination,
    this.canNavigateBack,
    this.onNavigateBack,
    this.ambientColor,
    this.hideHeaderActions = false,
    this.commandActions = const [],
  });

  final int? selectedIndex;
  final ValueChanged<int> onSelected;
  final List<CoveNavigationDestination> destinations;
  final Widget child;
  final String title;
  final Widget? leading;
  final ValueChanged<String>? onSearch;
  final String? searchPlaceholder;
  final List<CoveWindowsServerDestination> servers;
  final String? serverSectionLabel;
  final List<CoveWindowsServerSectionDestination> serverSectionDestinations;
  final CoveWindowsMediaCategory? mediaCategory;
  final ValueChanged<CoveWindowsMediaCategory>? onMediaCategoryChanged;
  final String? mediaSourceSectionLabel;
  final List<CoveWindowsMediaSourceDestination> mediaSourceDestinations;
  final List<CoveMenuAction> onlineMediaActions;
  final List<CoveMenuAction> fileServiceActions;
  final CoveNavigationDestination? footerDestination;
  final ValueListenable<bool>? canNavigateBack;
  final VoidCallback? onNavigateBack;
  final Color? ambientColor;
  final bool hideHeaderActions;
  final List<CoveWindowsCommandAction> commandActions;

  @override
  State<CoveWindowsNavigationView> createState() =>
      _CoveWindowsNavigationViewState();
}

class _CoveWindowsNavigationViewState extends State<CoveWindowsNavigationView> {
  bool? _manualPaneExpanded;
  final _searchFocusNode = FocusNode(debugLabel: 'Windows title-bar search');

  @override
  void dispose() {
    _searchFocusNode.dispose();
    super.dispose();
  }

  void _openCommandPalette() {
    final l10n = CoveLocalizations.maybeOf(context);
    final commands = <CoveWindowsCommandAction>[
      for (final section in widget.serverSectionDestinations)
        CoveWindowsCommandAction(
          id: 'section-${section.id}',
          label: section.label,
          subtitle: widget.serverSectionLabel,
          icon: section.icon,
          onSelected: section.onSelected,
        ),
      for (var i = 0; i < widget.destinations.length; i++)
        CoveWindowsCommandAction(
          id: 'dest-$i',
          label: widget.destinations[i].label,
          subtitle: l10n?.text('导航页面') ?? '导航页面',
          icon: widget.destinations[i].icon,
          onSelected: () => widget.onSelected(i),
        ),
      for (final server in widget.servers)
        CoveWindowsCommandAction(
          id: 'server-${server.id}',
          label: '${l10n?.text('切换服务器') ?? '切换服务器'}: ${server.label}',
          subtitle: server.subtitle,
          icon: Icons.dns_rounded,
          onSelected: server.onSelected,
        ),
      ...widget.commandActions,
    ];
    unawaited(
      showCoveWindowsCommandPalette(
        context,
        commands: commands,
        onSearch: widget.onSearch,
        searchPlaceholder: widget.searchPlaceholder,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    assert(isWindowsDesktop);
    final width = MediaQuery.widthOf(context);
    final paneExpanded = _manualPaneExpanded ?? width >= 1100;
    return CoveWindowsFluentTheme(
      child: Builder(
        builder: (context) {
          final brightness = Theme.of(context).brightness;
          final pageBg = CoveWindowsFluentTokens.pageBackground(brightness);
          final paneBg = CoveWindowsFluentTokens.paneBackground(brightness);
          final borderColor = CoveWindowsFluentTokens.border(brightness);
          final ambient = widget.ambientColor;

          final mainDestinations = widget.footerDestination == null
              ? widget.destinations
              : widget.destinations.sublist(0, widget.destinations.length - 1);
          final footer = widget.footerDestination;
          final hasCategorySelector =
              widget.mediaCategory != null &&
              widget.onMediaCategoryChanged != null;
          final showsOnlineMedia =
              !hasCategorySelector ||
              widget.mediaCategory == CoveWindowsMediaCategory.online;
          final activeServer = widget.servers
              .where((server) => server.selected)
              .firstOrNull;
          final isFooterSelected =
              footer != null &&
              widget.selectedIndex == widget.destinations.length - 1;

          return CallbackShortcuts(
            bindings: {
              const SingleActivator(LogicalKeyboardKey.keyK, control: true):
                  _openCommandPalette,
            },
            child: Focus(
              autofocus: true,
              skipTraversal: true,
              child: Material(
                color: pageBg,
                child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _CoveWindowsCinemaSidebar(
                    title: widget.title,
                    leading: widget.leading,
                    expanded: paneExpanded,
                    onTogglePane: () =>
                        setState(() => _manualPaneExpanded = !paneExpanded),
                    backgroundColor: paneBg,
                    borderColor: borderColor,
                    mediaCategory: widget.mediaCategory,
                    onMediaCategoryChanged: widget.onMediaCategoryChanged,
                    showsOnlineMedia: showsOnlineMedia,
                    mainDestinations: mainDestinations,
                    selectedMainIndex: isFooterSelected
                        ? null
                        : showsOnlineMedia
                        ? widget.selectedIndex
                        : null,
                    onSelectMain: widget.onSelected,
                    serverSectionLabel: widget.serverSectionLabel,
                    serverSectionDestinations:
                        widget.serverSectionDestinations,
                    servers: widget.servers,
                    onlineMediaActions: widget.onlineMediaActions,
                    mediaSourceSectionLabel: widget.mediaSourceSectionLabel,
                    mediaSourceDestinations: widget.mediaSourceDestinations,
                    fileServiceActions: widget.fileServiceActions,
                    footerDestination: footer,
                    footerSelected: isFooterSelected,
                    onSelectFooter: footer == null
                        ? null
                        : () => widget.onSelected(
                            widget.destinations.length - 1,
                          ),
                  ),
                  Expanded(
                    child: ClipRect(
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          ColoredBox(color: pageBg),
                          if (brightness == Brightness.dark && ambient != null)
                            Positioned(
                              top: 0,
                              left: 0,
                              right: 0,
                              height: 300,
                              child: IgnorePointer(
                                child: AnimatedContainer(
                                  duration: const Duration(milliseconds: 420),
                                  curve: Curves.easeOutCubic,
                                  decoration: BoxDecoration(
                                    gradient: LinearGradient(
                                      begin: Alignment.topCenter,
                                      end: Alignment.bottomCenter,
                                      colors: [
                                        ambient.withValues(alpha: 0.08),
                                        pageBg.withValues(alpha: 0),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              _CoveWindowsContentHeader(
                                title: widget.title,
                                leading: widget.leading,
                                canNavigateBack: widget.canNavigateBack,
                                onNavigateBack: widget.onNavigateBack,
                                mediaCategory: widget.mediaCategory,
                                onMediaCategoryChanged:
                                    widget.onMediaCategoryChanged,
                                servers: widget.servers,
                                activeServer: activeServer,
                                onlineMediaActions: widget.onlineMediaActions,
                                fileServiceActions: widget.fileServiceActions,
                                onSearch: widget.hideHeaderActions || isFooterSelected
                                    ? null
                                    : widget.onSearch,
                                hideSwitcher:
                                    widget.hideHeaderActions || isFooterSelected,
                                searchPlaceholder: widget.searchPlaceholder,
                                searchFocusNode: _searchFocusNode,
                                onOpenCommandPalette: _openCommandPalette,
                              ),
                              Expanded(child: widget.child),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
            ),
          );
        },
      ),
    );
  }
}

class _CoveWindowsCinemaSidebar extends StatefulWidget {
  const _CoveWindowsCinemaSidebar({
    required this.title,
    this.leading,
    required this.expanded,
    required this.onTogglePane,
    required this.backgroundColor,
    required this.borderColor,
    this.mediaCategory,
    this.onMediaCategoryChanged,
    required this.showsOnlineMedia,
    required this.mainDestinations,
    required this.selectedMainIndex,
    required this.onSelectMain,
    required this.serverSectionLabel,
    required this.serverSectionDestinations,
    required this.servers,
    required this.onlineMediaActions,
    required this.mediaSourceSectionLabel,
    required this.mediaSourceDestinations,
    required this.fileServiceActions,
    required this.footerDestination,
    required this.footerSelected,
    required this.onSelectFooter,
  });

  final String title;
  final Widget? leading;
  final bool expanded;
  final VoidCallback onTogglePane;
  final Color backgroundColor;
  final Color borderColor;
  final CoveWindowsMediaCategory? mediaCategory;
  final ValueChanged<CoveWindowsMediaCategory>? onMediaCategoryChanged;
  final bool showsOnlineMedia;
  final List<CoveNavigationDestination> mainDestinations;
  final int? selectedMainIndex;
  final ValueChanged<int> onSelectMain;
  final String? serverSectionLabel;
  final List<CoveWindowsServerSectionDestination> serverSectionDestinations;
  final List<CoveWindowsServerDestination> servers;
  final List<CoveMenuAction> onlineMediaActions;
  final String? mediaSourceSectionLabel;
  final List<CoveWindowsMediaSourceDestination> mediaSourceDestinations;
  final List<CoveMenuAction> fileServiceActions;
  final CoveNavigationDestination? footerDestination;
  final bool footerSelected;
  final VoidCallback? onSelectFooter;

  @override
  State<_CoveWindowsCinemaSidebar> createState() =>
      _CoveWindowsCinemaSidebarState();
}

class _CoveWindowsCinemaSidebarState extends State<_CoveWindowsCinemaSidebar> {
  var _serverSectionExpanded = true;

  @override
  Widget build(BuildContext context) {
    final compact = !widget.expanded;
    final l10n = CoveLocalizations.maybeOf(context);
    final serverGroupTitle =
        widget.serverSectionLabel ?? l10n?.text('当前媒体库') ?? '当前媒体库';
    final fileGroupTitle =
        widget.mediaSourceSectionLabel ?? l10n?.text('文件与存储') ?? '文件与存储';
    final serversGroupTitle = l10n?.text('服务列表') ?? '服务列表';
    final hasCategoryCard =
        !compact &&
        widget.mediaCategory != null &&
        widget.onMediaCategoryChanged != null;

    return AnimatedContainer(
      key: const ValueKey('windows-cinema-sidebar'),
      duration: const Duration(milliseconds: 200),
      curve: Curves.easeOutCubic,
      width: widget.expanded
          ? CoveWindowsFluentTokens.paneOpenWidth
          : CoveWindowsFluentTokens.paneCompactWidth,
      decoration: BoxDecoration(
        color: widget.backgroundColor,
        border: Border(right: BorderSide(color: widget.borderColor)),
      ),
      child: Column(
        children: [
          _SidebarTopBrandBar(
            title: widget.title,
            leading: widget.leading,
            expanded: widget.expanded,
            onTogglePane: widget.onTogglePane,
          ),
          if (hasCategoryCard)
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 2, 8, 8),
              child: _SidebarCategoryCard(
                mediaCategory: widget.mediaCategory!,
                onMediaCategoryChanged: widget.onMediaCategoryChanged!,
              ),
            ),
          Expanded(
            child: ListView(
              padding: EdgeInsets.symmetric(
                horizontal: compact ? 6 : 8,
                vertical: 2,
              ),
              children: [
                if (widget.showsOnlineMedia) ...[
                  for (var i = 0; i < widget.mainDestinations.length; i++)
                    _CinemaSidebarNavTile(
                      icon: widget.selectedMainIndex == i
                          ? widget.mainDestinations[i].selectedIcon
                          : widget.mainDestinations[i].icon,
                      label: widget.mainDestinations[i].label,
                      selected: widget.selectedMainIndex == i,
                      compact: compact,
                      onPressed: () => widget.onSelectMain(i),
                    ),
                  if (widget.serverSectionDestinations.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    if (!compact)
                      _SidebarGroupHeader(
                        title: serverGroupTitle,
                        trailing: _SidebarMiniIconButton(
                          tooltip: _serverSectionExpanded
                              ? (l10n?.text('折叠') ?? '折叠')
                              : (l10n?.text('展开') ?? '展开'),
                          icon: _serverSectionExpanded
                              ? Icons.keyboard_arrow_up_rounded
                              : Icons.keyboard_arrow_down_rounded,
                          onPressed: () => setState(
                            () =>
                                _serverSectionExpanded = !_serverSectionExpanded,
                          ),
                        ),
                      ),
                    if (_serverSectionExpanded || compact)
                      for (final section in widget.serverSectionDestinations)
                        _CinemaSidebarNavTile(
                          key: ValueKey('windows-server-section-${section.id}'),
                          icon: section.icon,
                          label: section.label,
                          selected: section.selected,
                          compact: compact,
                          onPressed: section.onSelected,
                        ),
                  ],
                  if (widget.servers.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    if (!compact)
                      _SidebarGroupHeader(
                        title: serversGroupTitle,
                        trailing: widget.onlineMediaActions.isEmpty
                            ? null
                            : _SidebarActionsButton(
                                tooltip: l10n?.text('添加或管理服务') ?? '添加或管理服务',
                                icon: Icons.add_rounded,
                                actions: widget.onlineMediaActions,
                              ),
                      ),
                    for (final server in widget.servers)
                      DragTarget<CoveWindowsServerDestination>(
                        key: ValueKey(server.id),
                        onWillAcceptWithDetails: (details) =>
                            server.onMoveBeforeOrAfter != null &&
                            details.data.id != server.id,
                        onAcceptWithDetails: (details) =>
                            server.onMoveBeforeOrAfter!(details.data.id),
                        builder: (context, hovering, rejected) => Draggable<CoveWindowsServerDestination>(
                          data: server,
                          maxSimultaneousDrags: server.onMoveBeforeOrAfter == null ? 0 : 1,
                          feedback: Material(
                            elevation: 5,
                            borderRadius: BorderRadius.circular(8),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                              child: Text(server.label),
                            ),
                          ),
                          child: _CinemaSidebarServerTile(
                            server: server,
                            compact: compact,
                            active: server.selected || hovering.isNotEmpty,
                          ),
                        ),
                      ),
                  ],
                ] else if (widget.mediaSourceDestinations.isNotEmpty) ...[
                  if (!compact)
                    _SidebarGroupHeader(
                      title: fileGroupTitle,
                      trailing: widget.fileServiceActions.isEmpty
                          ? null
                          : _SidebarActionsButton(
                              tooltip: l10n?.text('新增文件来源') ?? '新增文件来源',
                              icon: Icons.add_rounded,
                              actions: widget.fileServiceActions,
                            ),
                    ),
                  for (final source in widget.mediaSourceDestinations)
                    _CinemaSidebarNavTile(
                      key: ValueKey('windows-media-source-${source.id}'),
                      icon: source.icon,
                      label: source.label,
                      selected: source.selected,
                      compact: compact,
                      onPressed: source.onSelected,
                    ),
                ],
              ],
            ),
          ),
          if (widget.footerDestination != null && widget.onSelectFooter != null)
            Padding(
              padding: EdgeInsets.fromLTRB(
                compact ? 6 : 8,
                4,
                compact ? 6 : 8,
                10,
              ),
              child: _CinemaSidebarNavTile(
                key: const ValueKey('windows-sidebar-footer-settings'),
                icon: widget.footerSelected
                    ? widget.footerDestination!.selectedIcon
                    : widget.footerDestination!.icon,
                label: widget.footerDestination!.label,
                selected: widget.footerSelected,
                compact: compact,
                onPressed: widget.onSelectFooter!,
              ),
            ),
        ],
      ),
    );
  }
}

class _SidebarTopBrandBar extends StatelessWidget {
  const _SidebarTopBrandBar({
    required this.title,
    this.leading,
    required this.expanded,
    required this.onTogglePane,
  });

  final String title;
  final Widget? leading;
  final bool expanded;
  final VoidCallback onTogglePane;

  @override
  Widget build(BuildContext context) {
    final l10n = CoveLocalizations.maybeOf(context);
    final fluentTheme = fluent.FluentTheme.of(context);
    final toggleButton = SizedBox.square(
      dimension: 32,
      child: fluent.Tooltip(
        message: l10n?.text(expanded ? '收起侧栏' : '展开侧栏') ?? '切换侧栏',
        child: fluent.IconButton(
          key: const ValueKey('windows-navigation-pane-toggle'),
          iconButtonMode: fluent.IconButtonMode.small,
          onPressed: onTogglePane,
          icon: Icon(
            expanded ? Icons.menu_open_rounded : Icons.menu_rounded,
            size: 17,
            color: fluentTheme.resources.textFillColorSecondary,
          ),
        ),
      ),
    );

    if (!expanded) {
      return SizedBox(
        height: CoveWindowsFluentTokens.titleBarHeight,
        child: Center(child: toggleButton),
      );
    }

    return SizedBox(
      height: CoveWindowsFluentTokens.titleBarHeight,
      child: Row(
        children: [
          Expanded(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onDoubleTap: CoveWindowsWindowControls.toggleMaximize,
              onPanStart: (_) => CoveWindowsWindowControls.startDrag(),
              child: Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(14, 0, 8, 0),
                child: Row(
                  children: [
                    if (leading != null) ...[
                      SizedBox.square(dimension: 22, child: leading),
                      const SizedBox(width: 8),
                    ],
                    Flexible(
                      child: Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: fluentTheme.typography.bodyStrong?.copyWith(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          toggleButton,
          const SizedBox(width: 8),
        ],
      ),
    );
  }
}

class _SidebarCategoryCard extends StatefulWidget {
  const _SidebarCategoryCard({
    required this.mediaCategory,
    required this.onMediaCategoryChanged,
  });

  final CoveWindowsMediaCategory mediaCategory;
  final ValueChanged<CoveWindowsMediaCategory> onMediaCategoryChanged;

  @override
  State<_SidebarCategoryCard> createState() => _SidebarCategoryCardState();
}

class _SidebarCategoryCardState extends State<_SidebarCategoryCard> {
  final _flyoutController = fluent.FlyoutController();
  var _hovered = false;

  @override
  void dispose() {
    _flyoutController.dispose();
    super.dispose();
  }

  void _openFlyout() {
    if (_flyoutController.isOpen) {
      _flyoutController.close();
      return;
    }
    unawaited(
      _flyoutController.showFlyout<void>(
        barrierColor: Colors.transparent,
        builder: (_) => CoveWindowsFluentTheme(
          child: Builder(
            builder: (context) {
              final l10n = CoveLocalizations.maybeOf(context);
              final brightness = fluent.FluentTheme.of(context).brightness;
              final isOnline =
                  widget.mediaCategory == CoveWindowsMediaCategory.online;
              return fluent.FlyoutContent(
                constraints: const BoxConstraints(minWidth: 238, maxWidth: 256),
                padding: const EdgeInsets.all(6),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _CategoryFlyoutOption(
                      icon: Icons.ondemand_video_rounded,
                      iconBg: brightness == Brightness.dark
                          ? const Color(0xFF3B281E)
                          : const Color(0xFFFFEFE6),
                      iconColor: const Color(0xFFE06324),
                      title: l10n?.text('在线媒体') ?? '在线媒体',
                      subtitle: l10n?.text('媒体服务器与在线视频平台') ?? '媒体服务器与在线视频平台',
                      selected: isOnline,
                      onTap: () {
                        _flyoutController.close();
                        widget.onMediaCategoryChanged(
                          CoveWindowsMediaCategory.online,
                        );
                      },
                    ),
                    const SizedBox(height: 4),
                    _CategoryFlyoutOption(
                      icon: Icons.folder_rounded,
                      iconBg: brightness == Brightness.dark
                          ? const Color(0xFF1E2C3E)
                          : const Color(0xFFE8F1FF),
                      iconColor: const Color(0xFF2B7CE9),
                      title: l10n?.text('文件服务') ?? '文件服务',
                      subtitle: l10n?.text('本地文件与网络存储') ?? '本地文件与网络存储',
                      selected: !isOnline,
                      onTap: () {
                        _flyoutController.close();
                        widget.onMediaCategoryChanged(
                          CoveWindowsMediaCategory.files,
                        );
                      },
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final fluentTheme = fluent.FluentTheme.of(context);
    final brightness = fluentTheme.brightness;
    final isDark = brightness == Brightness.dark;
    final l10n = CoveLocalizations.maybeOf(context);
    final isOnline = widget.mediaCategory == CoveWindowsMediaCategory.online;

    final iconBg = isOnline
        ? (isDark ? const Color(0xFF3B281E) : const Color(0xFFFFEFE6))
        : (isDark ? const Color(0xFF1E2C3E) : const Color(0xFFE8F1FF));
    final iconFg = isOnline
        ? const Color(0xFFE06324)
        : const Color(0xFF2B7CE9);
    final title = isOnline
        ? (l10n?.text('在线媒体') ?? '在线媒体')
        : (l10n?.text('文件服务') ?? '文件服务');
    final subtitle = isOnline
        ? (l10n?.text('媒体服务器与在线视频平台') ?? '媒体服务器与在线视频平台')
        : (l10n?.text('本地文件与网络存储') ?? '本地文件与网络存储');

    return fluent.FlyoutTarget(
      controller: _flyoutController,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          key: const ValueKey('windows-sidebar-category-card'),
          behavior: HitTestBehavior.opaque,
          onTap: _openFlyout,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 140),
            height: 54,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            decoration: BoxDecoration(
              color: _hovered || _flyoutController.isOpen
                  ? (isDark ? const Color(0xFF323232) : const Color(0xFFFFFFFF))
                  : (isDark
                        ? const Color(0xFF282828)
                        : const Color(0xFFFBFBFB)),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: CoveWindowsFluentTokens.cardBorderColor(brightness),
              ),
              boxShadow: isDark
                  ? null
                  : [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.03),
                        blurRadius: 4,
                        offset: const Offset(0, 1),
                      ),
                    ],
            ),
            child: Row(
              children: [
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: iconBg,
                    borderRadius: BorderRadius.circular(7),
                  ),
                  child: Icon(
                    isOnline ? Icons.ondemand_video_rounded : Icons.folder_rounded,
                    size: 18,
                    color: iconFg,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: fluentTheme.typography.bodyStrong?.copyWith(
                          fontSize: 13.5,
                        ),
                      ),
                      Text(
                        subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: fluentTheme.typography.caption?.copyWith(
                          fontSize: 11,
                          color: fluentTheme.resources.textFillColorTertiary,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 4),
                Icon(
                  Icons.unfold_more_rounded,
                  size: 16,
                  color: fluentTheme.resources.textFillColorSecondary,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _CategoryFlyoutOption extends StatefulWidget {
  const _CategoryFlyoutOption({
    required this.icon,
    required this.iconBg,
    required this.iconColor,
    required this.title,
    required this.subtitle,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final Color iconBg;
  final Color iconColor;
  final String title;
  final String subtitle;
  final bool selected;
  final VoidCallback onTap;

  @override
  State<_CategoryFlyoutOption> createState() => _CategoryFlyoutOptionState();
}

class _CategoryFlyoutOptionState extends State<_CategoryFlyoutOption> {
  var _hovered = false;

  @override
  Widget build(BuildContext context) {
    final fluentTheme = fluent.FluentTheme.of(context);
    final brightness = fluentTheme.brightness;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
          decoration: BoxDecoration(
            color: widget.selected
                ? CoveWindowsFluentTokens.selectedPillSurface(brightness)
                : _hovered
                ? CoveWindowsFluentTokens.elevatedHoverSurface(brightness)
                      .withValues(alpha: 0.65)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(6),
          ),
          child: Row(
            children: [
              Container(
                width: 30,
                height: 30,
                decoration: BoxDecoration(
                  color: widget.iconBg,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Icon(widget.icon, size: 16, color: widget.iconColor),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.title,
                      style: fluentTheme.typography.bodyStrong?.copyWith(
                        fontSize: 13,
                      ),
                    ),
                    Text(
                      widget.subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: fluentTheme.typography.caption?.copyWith(
                        fontSize: 11,
                        color: fluentTheme.resources.textFillColorTertiary,
                      ),
                    ),
                  ],
                ),
              ),
              if (widget.selected)
                Icon(
                  Icons.check_rounded,
                  size: 16,
                  color: CoveWindowsFluentTokens.selectedIndicatorColor(
                    brightness,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SidebarGroupHeader extends StatelessWidget {
  const _SidebarGroupHeader({required this.title, this.trailing});

  final String title;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final fluentTheme = fluent.FluentTheme.of(context);
    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(12, 2, 4, 4),
      child: SizedBox(
        height: 26,
        child: Row(
          children: [
            Expanded(
              child: Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: fluentTheme.typography.caption?.copyWith(
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  color: fluentTheme.resources.textFillColorSecondary,
                ),
              ),
            ),
            ?trailing,
          ],
        ),
      ),
    );
  }
}

class _SidebarMiniIconButton extends StatelessWidget {
  const _SidebarMiniIconButton({
    required this.tooltip,
    required this.icon,
    required this.onPressed,
  });

  final String tooltip;
  final IconData icon;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final fluentTheme = fluent.FluentTheme.of(context);
    return SizedBox.square(
      dimension: 26,
      child: fluent.Tooltip(
        message: tooltip,
        child: fluent.IconButton(
          iconButtonMode: fluent.IconButtonMode.small,
          onPressed: onPressed,
          icon: Icon(
            icon,
            size: 15,
            color: fluentTheme.resources.textFillColorSecondary,
          ),
        ),
      ),
    );
  }
}

class _SidebarActionsButton extends StatelessWidget {
  const _SidebarActionsButton({
    required this.tooltip,
    required this.icon,
    required this.actions,
  });

  final String tooltip;
  final IconData icon;
  final List<CoveMenuAction> actions;

  @override
  Widget build(BuildContext context) {
    final fluentTheme = fluent.FluentTheme.of(context);
    return CoveMenuButton(
      actions: actions,
      minimumWidth: 210,
      builder: (context, onPressed, _) => SizedBox.square(
        dimension: 26,
        child: fluent.Tooltip(
          message: tooltip,
          child: fluent.IconButton(
            iconButtonMode: fluent.IconButtonMode.small,
            onPressed: onPressed,
            icon: Icon(
              icon,
              size: 15,
              color: fluentTheme.resources.textFillColorSecondary,
            ),
          ),
        ),
      ),
    );
  }
}

class _CinemaSidebarNavTile extends StatefulWidget {
  const _CinemaSidebarNavTile({
    super.key,
    required this.icon,
    required this.label,
    required this.selected,
    required this.compact,
    required this.onPressed,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final bool compact;
  final VoidCallback onPressed;

  @override
  State<_CinemaSidebarNavTile> createState() => _CinemaSidebarNavTileState();
}

class _CinemaSidebarNavTileState extends State<_CinemaSidebarNavTile> {
  var _hovered = false;

  @override
  Widget build(BuildContext context) {
    final fluentTheme = fluent.FluentTheme.of(context);
    final brightness = fluentTheme.brightness;
    final indicatorColor = CoveWindowsFluentTokens.selectedIndicatorColor(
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

    final row = MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onPressed,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 140),
          curve: Curves.easeOutCubic,
          height: 35,
          margin: const EdgeInsets.symmetric(vertical: 1.5),
          padding: EdgeInsets.symmetric(horizontal: widget.compact ? 0 : 8),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(
              CoveWindowsFluentTokens.controlRadius,
            ),
          ),
          child: widget.compact
              ? Stack(
                  alignment: Alignment.center,
                  children: [
                    PositionedDirectional(
                      start: 2,
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 180),
                        curve: Curves.easeOutCubic,
                        width: 3,
                        height: widget.selected ? 16 : 0,
                        decoration: BoxDecoration(
                          color: indicatorColor,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                    Icon(widget.icon, size: 17, color: fg),
                  ],
                )
              : Row(
                  children: [
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 180),
                      curve: Curves.easeOutCubic,
                      width: 3,
                      height: widget.selected ? 16 : 0,
                      decoration: BoxDecoration(
                        color: indicatorColor,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                    SizedBox(width: widget.selected ? 8 : 9),
                    Icon(widget.icon, size: 16.5, color: fg),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        widget.label,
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
    );

    if (widget.compact) {
      return fluent.Tooltip(
        message: widget.label,
        child: Semantics(
          button: true,
          selected: widget.selected,
          label: widget.label,
          child: row,
        ),
      );
    }
    return Semantics(
      button: true,
      selected: widget.selected,
      label: widget.label,
      child: row,
    );
  }
}

class _CinemaSidebarServerTile extends StatefulWidget {
  const _CinemaSidebarServerTile({
    required this.server,
    required this.compact,
    required this.active,
  });

  final CoveWindowsServerDestination server;
  final bool compact;
  final bool active;

  @override
  State<_CinemaSidebarServerTile> createState() =>
      _CinemaSidebarServerTileState();
}

class _CinemaSidebarServerTileState extends State<_CinemaSidebarServerTile> {
  var _hovered = false;

  @override
  Widget build(BuildContext context) {
    final server = widget.server;
    final fluentTheme = fluent.FluentTheme.of(context);
    final brightness = fluentTheme.brightness;
    final indicatorColor = CoveWindowsFluentTokens.selectedIndicatorColor(
      brightness,
    );
    final bg = widget.active
        ? CoveWindowsFluentTokens.selectedPillSurface(brightness)
        : _hovered
        ? (brightness == Brightness.dark
              ? Colors.white.withValues(alpha: 0.05)
              : Colors.black.withValues(alpha: 0.04))
        : Colors.transparent;

    Widget content = MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        key: ValueKey('windows-server-${server.id}'),
        behavior: HitTestBehavior.opaque,
        onTap: server.onSelected,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 140),
          height: 35,
          margin: const EdgeInsets.symmetric(vertical: 1.5),
          padding: EdgeInsets.symmetric(horizontal: widget.compact ? 0 : 8),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(
              CoveWindowsFluentTokens.controlRadius,
            ),
          ),
          child: widget.compact
              ? Center(
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      SizedBox.square(
                        dimension: 20,
                        child:
                            server.icon ??
                            const Icon(Icons.dns_rounded, size: 17),
                      ),
                      if (server.reachable == false)
                        const Positioned(
                          right: -3,
                          bottom: -3,
                          child: Icon(
                            Icons.link_off_rounded,
                            size: 11,
                            color: Color(0xFFD9383A),
                          ),
                        ),
                    ],
                  ),
                )
              : Row(
                  children: [
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 180),
                      curve: Curves.easeOutCubic,
                      width: 3,
                      height: widget.active ? 16 : 0,
                      decoration: BoxDecoration(
                        color: indicatorColor,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                    SizedBox(width: widget.active ? 7 : 8),
                    SizedBox.square(
                      dimension: 18,
                      child:
                          server.icon ??
                          const Icon(Icons.dns_rounded, size: 16),
                    ),
                    const SizedBox(width: 9),
                    Expanded(
                      child: Text(
                        server.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: fluentTheme.typography.body?.copyWith(
                          fontSize: 13,
                          fontWeight: widget.active
                              ? FontWeight.w600
                              : FontWeight.w400,
                          color: widget.active
                              ? fluentTheme.resources.textFillColorPrimary
                              : fluentTheme.resources.textFillColorSecondary,
                        ),
                      ),
                    ),
                    if (server.reachable == false)
                      const Padding(
                        padding: EdgeInsetsDirectional.only(start: 6),
                        child: Icon(
                          Icons.link_off_rounded,
                          size: 14,
                          color: Color(0xFFD9383A),
                        ),
                      ),
                    if (_hovered && server.menuActions.isNotEmpty)
                      Padding(
                        padding: const EdgeInsetsDirectional.only(start: 2),
                        child: CoveMenuButton(
                          actions: server.menuActions,
                          minimumWidth: 220,
                          builder: (context, onPressed, _) => fluent.IconButton(
                            iconButtonMode: fluent.IconButtonMode.small,
                            onPressed: onPressed,
                            icon: const Icon(Icons.more_horiz_rounded, size: 16),
                          ),
                        ),
                      ),
                  ],
                ),
        ),
      ),
    );

    content = fluent.Tooltip(
      message: server.tooltip ?? server.label,
      child: content,
    );
    if (server.menuActions.isNotEmpty) {
      content = CoveWindowsContextFlyout(
        items: [
          for (final action in server.menuActions)
            CoveWindowsMenuItem(
              label: action.label,
              icon: action.icon,
              selected: action.selected,
              destructive: action.destructive,
              separatorBefore: action.separatorBefore,
              onPressed: action.onPressed,
            ),
        ],
        child: content,
      );
    }
    return content;
  }
}

/// Borderless top header inside the content stage — matches RodelPlayer's
/// floating Active Service card, crisp centered search input, and native
/// window captions on the exact page canvas without any horizontal rule.
class _CoveWindowsContentHeader extends StatelessWidget {
  const _CoveWindowsContentHeader({
    required this.title,
    this.leading,
    this.canNavigateBack,
    this.onNavigateBack,
    this.mediaCategory,
    this.onMediaCategoryChanged,
    this.servers = const [],
    this.activeServer,
    this.onlineMediaActions = const [],
    this.fileServiceActions = const [],
    this.onSearch,
    this.hideSwitcher = false,
    this.searchPlaceholder,
    required this.searchFocusNode,
    this.onOpenCommandPalette,
  });

  final String title;
  final Widget? leading;
  final ValueListenable<bool>? canNavigateBack;
  final VoidCallback? onNavigateBack;
  final CoveWindowsMediaCategory? mediaCategory;
  final ValueChanged<CoveWindowsMediaCategory>? onMediaCategoryChanged;
  final List<CoveWindowsServerDestination> servers;
  final CoveWindowsServerDestination? activeServer;
  final List<CoveMenuAction> onlineMediaActions;
  final List<CoveMenuAction> fileServiceActions;
  final ValueChanged<String>? onSearch;
  final bool hideSwitcher;
  final String? searchPlaceholder;
  final FocusNode searchFocusNode;
  final VoidCallback? onOpenCommandPalette;

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.widthOf(context);
    final l10n = CoveLocalizations.maybeOf(context);
    final showSearch = onSearch != null && width >= 620;
    final searchWidth = width < 860
        ? 230.0
        : width < 1120
        ? 300.0
        : CoveWindowsFluentTokens.searchWidth;
    final hasSwitcherContent =
        !hideSwitcher &&
        (servers.isNotEmpty ||
            (mediaCategory != null && onMediaCategoryChanged != null) ||
            onlineMediaActions.isNotEmpty ||
            fileServiceActions.isNotEmpty);

    return SizedBox(
      height: CoveWindowsFluentTokens.titleBarHeight,
      child: Row(
        children: [
          const SizedBox(width: 12),
          if (canNavigateBack != null && onNavigateBack != null)
            ValueListenableBuilder<bool>(
              valueListenable: canNavigateBack!,
              builder: (context, canPop, _) => AnimatedSize(
                duration: const Duration(milliseconds: 160),
                curve: Curves.easeOutCubic,
                child: canPop
                    ? Padding(
                        padding: const EdgeInsetsDirectional.only(end: 6),
                        child: CoveWindowsWindowButton(
                          key: const ValueKey('windows-title-bar-back'),
                          icon: Icons.arrow_back_rounded,
                          iconSize: 16,
                          label: l10n?.text('返回上一页') ?? '返回',
                          onPressed: onNavigateBack!,
                          height: 34,
                        ),
                      )
                    : const SizedBox.shrink(),
              ),
            ),
          if (hasSwitcherContent)
            Flexible(
              flex: 0,
              child: _ActiveServiceTitlePill(
                title: title,
                leading: leading,
                mediaCategory: mediaCategory,
                onMediaCategoryChanged: onMediaCategoryChanged,
                servers: servers,
                activeServer: activeServer,
                onlineMediaActions: onlineMediaActions,
                fileServiceActions: fileServiceActions,
                compactLabel: width < 480,
              ),
            ),
          Expanded(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onDoubleTap: CoveWindowsWindowControls.toggleMaximize,
              onPanStart: (_) => CoveWindowsWindowControls.startDrag(),
              child: const SizedBox.expand(),
            ),
          ),
          if (showSearch)
            SizedBox(
              width: searchWidth,
              height: CoveWindowsFluentTokens.controlHeight,
              child: _CoveWindowsTitleBarSearch(
                onSearch: onSearch!,
                placeholder:
                    searchPlaceholder ?? l10n?.text('搜索媒体') ?? '搜索媒体',
                focusNode: searchFocusNode,
                onOpenCommandPalette: onOpenCommandPalette,
              ),
            ),
          Expanded(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onDoubleTap: CoveWindowsWindowControls.toggleMaximize,
              onPanStart: (_) => CoveWindowsWindowControls.startDrag(),
              child: const SizedBox.expand(),
            ),
          ),
          if (CoveWindowsWindowControls.supportsCustomCaptionButtons) ...[
            CoveWindowsWindowButton(
              icon: Icons.remove_rounded,
              label: l10n?.text('最小化') ?? '最小化',
              onPressed: CoveWindowsWindowControls.minimize,
            ),
            ValueListenableBuilder<bool>(
              valueListenable: CoveWindowsWindowControls.maximizedState,
              builder: (context, maximized, _) => CoveWindowsWindowButton(
                icon: maximized
                    ? Icons.filter_none_rounded
                    : Icons.crop_square_rounded,
                iconSize: maximized ? 12 : 14,
                label: l10n?.text(maximized ? '还原' : '最大化') ?? '最大化',
                onPressed: CoveWindowsWindowControls.toggleMaximize,
              ),
            ),
            CoveWindowsWindowButton(
              icon: Icons.close_rounded,
              iconSize: 16,
              label: l10n?.text('关闭') ?? '关闭',
              onPressed: CoveWindowsWindowControls.close,
              destructive: true,
            ),
          ] else ...[
            if (!showSearch && onOpenCommandPalette != null)
              CoveWindowsWindowButton(
                key: const ValueKey('linux-command-palette-button'),
                icon: Icons.search_rounded,
                iconSize: 17,
                label: l10n?.text('快速搜索 (Ctrl+K)') ?? '快速搜索 (Ctrl+K)',
                onPressed: onOpenCommandPalette!,
              ),
            ValueListenableBuilder<bool>(
              valueListenable: CoveWindowsWindowControls.fullscreenState,
              builder: (context, fullscreen, _) => CoveWindowsWindowButton(
                key: const ValueKey('linux-fullscreen-button'),
                icon: fullscreen
                    ? Icons.fullscreen_exit_rounded
                    : Icons.fullscreen_rounded,
                iconSize: 18,
                label:
                    l10n?.text(fullscreen ? '退出全屏 (F11)' : '全屏 (F11)') ??
                    (fullscreen ? '退出全屏 (F11)' : '全屏 (F11)'),
                onPressed: () => unawaited(
                  CoveWindowsWindowControls.setFullscreen(!fullscreen),
                ),
              ),
            ),
            const SizedBox(width: 6),
          ],
        ],
      ),
    );
  }
}

/// Top-bar Active Service / Server switcher card modeled after RodelPlayer.
class _ActiveServiceTitlePill extends StatefulWidget {
  const _ActiveServiceTitlePill({
    required this.title,
    this.leading,
    this.mediaCategory,
    this.onMediaCategoryChanged,
    required this.servers,
    required this.activeServer,
    required this.onlineMediaActions,
    required this.fileServiceActions,
    this.compactLabel = false,
  });

  final String title;
  final Widget? leading;
  final CoveWindowsMediaCategory? mediaCategory;
  final ValueChanged<CoveWindowsMediaCategory>? onMediaCategoryChanged;
  final List<CoveWindowsServerDestination> servers;
  final CoveWindowsServerDestination? activeServer;
  final List<CoveMenuAction> onlineMediaActions;
  final List<CoveMenuAction> fileServiceActions;
  final bool compactLabel;

  @override
  State<_ActiveServiceTitlePill> createState() =>
      _ActiveServiceTitlePillState();
}

class _ActiveServiceTitlePillState extends State<_ActiveServiceTitlePill> {
  final _flyoutController = fluent.FlyoutController();
  var _hovered = false;

  @override
  void dispose() {
    _flyoutController.dispose();
    super.dispose();
  }

  void _openFlyout() {
    if (_flyoutController.isOpen) {
      _flyoutController.close();
      return;
    }
    unawaited(
      _flyoutController.showFlyout<void>(
        barrierColor: Colors.transparent,
        builder: (flyoutContext) => CoveWindowsFluentTheme(
          child: Builder(
            builder: (context) => _ServiceSwitcherFlyoutContent(
              mediaCategory: widget.mediaCategory,
              onMediaCategoryChanged: (cat) {
                _flyoutController.close();
                widget.onMediaCategoryChanged?.call(cat);
              },
              servers: widget.servers,
              onlineMediaActions: widget.onlineMediaActions,
              fileServiceActions: widget.fileServiceActions,
              onClose: _flyoutController.close,
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final fluentTheme = fluent.FluentTheme.of(context);
    final brightness = fluentTheme.brightness;
    final l10n = CoveLocalizations.maybeOf(context);
    final isFiles = widget.mediaCategory == CoveWindowsMediaCategory.files;
    final server = widget.activeServer;

    final String pillLabel = isFiles
        ? (l10n?.text('文件服务') ?? '文件服务')
        : server?.label ?? widget.title;
    final Widget pillLeading = isFiles
        ? const Icon(Icons.folder_rounded, size: 16, color: Color(0xFF2B7CE9))
        : server?.icon != null
        ? SizedBox.square(dimension: 17, child: server!.icon)
        : widget.leading != null
        ? SizedBox.square(dimension: 18, child: widget.leading)
        : const Icon(Icons.play_circle_filled_rounded, size: 17);

    return fluent.FlyoutTarget(
      controller: _flyoutController,
      child: fluent.Tooltip(
        message: l10n?.text('切换媒体源与服务') ?? '切换媒体源与服务',
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          onEnter: (_) => setState(() => _hovered = true),
          onExit: (_) => setState(() => _hovered = false),
          child: GestureDetector(
            key: const ValueKey('windows-active-server-pill'),
            onTap: _openFlyout,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 140),
              height: 30,
              constraints: const BoxConstraints(maxWidth: 220),
              padding: const EdgeInsets.symmetric(horizontal: 10),
              decoration: BoxDecoration(
                color: _hovered || _flyoutController.isOpen
                    ? CoveWindowsFluentTokens.elevatedHoverSurface(brightness)
                    : CoveWindowsFluentTokens.contentSurface(brightness),
                borderRadius: BorderRadius.circular(
                  CoveWindowsFluentTokens.controlRadius,
                ),
                border: Border.all(
                  color: CoveWindowsFluentTokens.border(brightness),
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  pillLeading,
                  if (!widget.compactLabel) ...[
                    const SizedBox(width: 7),
                    Flexible(
                      child: Text(
                        pillLabel,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: fluentTheme.typography.bodyStrong?.copyWith(
                          fontSize: 12.5,
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(width: 6),
                  Icon(
                    Icons.keyboard_arrow_down_rounded,
                    size: 16,
                    color: fluentTheme.resources.textFillColorSecondary,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ServiceSwitcherFlyoutContent extends StatelessWidget {
  const _ServiceSwitcherFlyoutContent({
    required this.mediaCategory,
    required this.onMediaCategoryChanged,
    required this.servers,
    required this.onlineMediaActions,
    required this.fileServiceActions,
    required this.onClose,
  });

  final CoveWindowsMediaCategory? mediaCategory;
  final ValueChanged<CoveWindowsMediaCategory>? onMediaCategoryChanged;
  final List<CoveWindowsServerDestination> servers;
  final List<CoveMenuAction> onlineMediaActions;
  final List<CoveMenuAction> fileServiceActions;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final fluentTheme = fluent.FluentTheme.of(context);
    final brightness = fluentTheme.brightness;
    final l10n = CoveLocalizations.maybeOf(context);
    final isOnline = mediaCategory != CoveWindowsMediaCategory.files;
    final accent = fluentTheme.accentColor.defaultBrushFor(brightness);
    final actions = isOnline ? onlineMediaActions : fileServiceActions;

    return fluent.FlyoutContent(
      constraints: const BoxConstraints(
        minWidth: 316,
        maxWidth: 320,
        maxHeight: 460,
      ),
      padding: const EdgeInsets.all(12),
      child: SingleChildScrollView(
        child: SizedBox(
          width: 292,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
            if (mediaCategory != null && onMediaCategoryChanged != null) ...[
              Container(
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(
                  color: CoveWindowsFluentTokens.pageBackground(brightness),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: CoveWindowsFluentTokens.subtleBorder(brightness),
                  ),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: _SwitcherSegmentButton(
                        key: const ValueKey('windows-media-category-online'),
                        icon: Icons.ondemand_video_outlined,
                        label: l10n?.text('在线媒体') ?? '在线媒体',
                        selected: isOnline,
                        accent: accent,
                        onTap: () => onMediaCategoryChanged!(
                          CoveWindowsMediaCategory.online,
                        ),
                      ),
                    ),
                    const SizedBox(width: 4),
                    Expanded(
                      child: _SwitcherSegmentButton(
                        key: const ValueKey('windows-media-category-files'),
                        icon: Icons.folder_outlined,
                        label: l10n?.text('文件服务') ?? '文件服务',
                        selected: !isOnline,
                        accent: accent,
                        onTap: () => onMediaCategoryChanged!(
                          CoveWindowsMediaCategory.files,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
            ],
            if (servers.isNotEmpty) ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 2, 4, 6),
                child: Text(
                  l10n?.text('已连接服务器') ?? '已连接服务器',
                  style: fluentTheme.typography.caption?.copyWith(
                    color: fluentTheme.resources.textFillColorTertiary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              for (final server in servers)
                fluent.HoverButton(
                  onPressed: () {
                    onClose();
                    server.onSelected();
                  },
                  builder: (context, states) => Container(
                    margin: const EdgeInsets.symmetric(vertical: 2),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: server.selected
                          ? accent.withValues(alpha: 0.14)
                          : states.isHovered
                          ? CoveWindowsFluentTokens.elevatedHoverSurface(
                              brightness,
                            )
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Row(
                      children: [
                        SizedBox.square(
                          dimension: 22,
                          child:
                              server.icon ??
                              const Icon(Icons.dns_rounded, size: 18),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                server.label,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: fluentTheme.typography.bodyStrong
                                    ?.copyWith(fontSize: 13),
                              ),
                              if (server.subtitle != null)
                                Text(
                                  server.subtitle!,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: fluentTheme.typography.caption
                                      ?.copyWith(
                                        color: fluentTheme
                                            .resources
                                            .textFillColorSecondary,
                                      ),
                                ),
                            ],
                          ),
                        ),
                        if (server.reachable != null)
                          Container(
                            width: 7,
                            height: 7,
                            margin: const EdgeInsetsDirectional.only(end: 6),
                            decoration: BoxDecoration(
                              color: server.reachable == true
                                  ? const Color(0xFF3FD26A)
                                  : const Color(0xFFEF5350),
                              shape: BoxShape.circle,
                            ),
                          ),
                        if (server.selected)
                          Icon(Icons.check_rounded, size: 16, color: accent),
                      ],
                    ),
                  ),
                ),
            ],
            if (actions.isNotEmpty) ...[
              const SizedBox(height: 8),
              Divider(
                height: 1,
                color: CoveWindowsFluentTokens.subtleBorder(brightness),
              ),
              const SizedBox(height: 8),
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 0, 4, 4),
                child: Text(
                  isOnline
                      ? (l10n?.text('添加或管理') ?? '添加或管理')
                      : (l10n?.text('新增文件来源') ?? '新增文件来源'),
                  style: fluentTheme.typography.caption?.copyWith(
                    color: fluentTheme.resources.textFillColorTertiary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final action in actions)
                    fluent.Button(
                      onPressed: () {
                        onClose();
                        action.onPressed?.call();
                      },
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (action.icon != null) ...[
                            Icon(action.icon, size: 14),
                            const SizedBox(width: 6),
                          ],
                          Text(
                            action.label,
                            style: const TextStyle(fontSize: 12),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ],
          ],
          ),
        ),
      ),
    );
  }
}

class _SwitcherSegmentButton extends StatelessWidget {
  const _SwitcherSegmentButton({
    super.key,
    required this.icon,
    required this.label,
    required this.selected,
    required this.accent,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final Color accent;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final fluentTheme = fluent.FluentTheme.of(context);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 8),
        decoration: BoxDecoration(
          color: selected
              ? accent.withValues(alpha: 0.16)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(7),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              icon,
              size: 15,
              color: selected
                  ? accent
                  : fluentTheme.resources.textFillColorSecondary,
            ),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: fluentTheme.typography.caption?.copyWith(
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                  color: selected
                      ? fluentTheme.resources.textFillColorPrimary
                      : fluentTheme.resources.textFillColorSecondary,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CoveWindowsTitleBarSearch extends StatefulWidget {
  const _CoveWindowsTitleBarSearch({
    required this.onSearch,
    required this.placeholder,
    required this.focusNode,
    this.onOpenCommandPalette,
  });

  final ValueChanged<String> onSearch;
  final String placeholder;
  final FocusNode focusNode;
  final VoidCallback? onOpenCommandPalette;

  @override
  State<_CoveWindowsTitleBarSearch> createState() =>
      _CoveWindowsTitleBarSearchState();
}

class _CoveWindowsTitleBarSearchState
    extends State<_CoveWindowsTitleBarSearch> {
  final _controller = TextEditingController();

  @override
  void initState() {
    super.initState();
    widget.focusNode.addListener(_onChanged);
    _controller.addListener(_onChanged);
  }

  @override
  void didUpdateWidget(covariant _CoveWindowsTitleBarSearch oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.focusNode != widget.focusNode) {
      oldWidget.focusNode.removeListener(_onChanged);
      widget.focusNode.addListener(_onChanged);
    }
  }

  void _onChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    widget.focusNode.removeListener(_onChanged);
    _controller.removeListener(_onChanged);
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final brightness = Theme.of(context).brightness;
    final focused = widget.focusNode.hasFocus;
    final empty = _controller.text.isEmpty;
    final l10n = CoveLocalizations.maybeOf(context);
    return fluent.TextBox(
      key: const ValueKey('windows-title-bar-search-field'),
      controller: _controller,
      focusNode: widget.focusNode,
      prefix: Padding(
        padding: const EdgeInsetsDirectional.only(start: 10),
        child: Icon(
          Icons.search_rounded,
          size: 15.5,
          color: fluent.FluentTheme.of(context)
              .resources
              .textFillColorSecondary,
        ),
      ),
      suffix: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (empty && !focused && widget.onOpenCommandPalette != null)
            MouseRegion(
              cursor: SystemMouseCursors.click,
              child: GestureDetector(
                key: const ValueKey('windows-title-bar-command-trigger'),
                onTap: widget.onOpenCommandPalette,
                child: Container(
                  margin: const EdgeInsetsDirectional.only(end: 2),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 5,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: CoveWindowsFluentTokens.keycapSurface(brightness),
                    borderRadius: BorderRadius.circular(4),
                    border: Border.all(
                      color: CoveWindowsFluentTokens.keycapBorder(brightness),
                    ),
                  ),
                  child: Text(
                    'Ctrl K',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w600,
                      color: fluent.FluentTheme.of(
                        context,
                      ).resources.textFillColorSecondary,
                    ),
                  ),
                ),
              ),
            ),
          if (!empty)
            fluent.IconButton(
              iconButtonMode: fluent.IconButtonMode.small,
              onPressed: () {
                _controller.clear();
                widget.focusNode.requestFocus();
              },
              icon: Icon(Icons.close_rounded, size: 14, semanticLabel: l10n?.text('清空')),
            ),
          AnimatedOpacity(
            opacity: empty ? 0.38 : 1.0,
            duration: const Duration(milliseconds: 140),
            child: fluent.Tooltip(
              message: l10n?.text('搜索') ?? '搜索',
              child: fluent.IconButton(
                key: const ValueKey('windows-title-bar-search-submit'),
                iconButtonMode: fluent.IconButtonMode.small,
                onPressed: () => widget.onSearch(_controller.text),
                icon: const Icon(Icons.arrow_forward_rounded, size: 14),
              ),
            ),
          ),
        ],
      ),
      decoration: WidgetStatePropertyAll(
        BoxDecoration(
          color: CoveWindowsFluentTokens.contentSurface(brightness),
          borderRadius: BorderRadius.circular(
            CoveWindowsFluentTokens.controlRadius,
          ),
          border: Border.all(
            color: focused
                ? CoveWindowsFluentTokens.selectedIndicatorColor(brightness)
                : CoveWindowsFluentTokens.border(brightness),
          ),
        ),
      ),
      foregroundDecoration: const WidgetStatePropertyAll(BoxDecoration()),
      unfocusedColor: Colors.transparent,
      highlightColor: Colors.transparent,
      placeholder: widget.placeholder,
      textInputAction: TextInputAction.search,
      onSubmitted: widget.onSearch,
    );
  }
}
