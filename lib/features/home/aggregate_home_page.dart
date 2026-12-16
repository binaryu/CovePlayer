import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../app/cove_design_system.dart';
import '../../app/display_layout.dart';
import '../../app/device_layout.dart';
import '../../app/cove_fluent.dart';
import '../../app/cove_localizations.dart';
import '../../app/cove_motion.dart';
import '../../app/cove_navigation.dart';
import '../../app/platform_interactions.dart';
import '../../app/router.dart';
import '../library/aggregate_search_page.dart';
import '../library/media_item.dart';
import '../library/media_server_repository.dart';
import '../servers/server.dart';
import '../servers/session_controller.dart';
import '../servers/session_restore_failure.dart';
import 'library_section.dart';
import 'media_rail.dart';

class AggregateHomePage extends StatefulWidget {
  const AggregateHomePage({super.key, required this.sessionController});

  final SessionController sessionController;

  @override
  State<AggregateHomePage> createState() => _AggregateHomePageState();
}

class _AggregateHomePageState extends State<AggregateHomePage> {
  final _repository = MediaServerRepository();
  late _AggregateRequests _requests;
  Completer<void>? _requestAbort;
  var _section = _AggregateSection.continueWatching;
  String? _selectedServerId;

  @override
  void initState() {
    super.initState();
    widget.sessionController.addListener(_onSessionChanged);
    _loadAll();
  }

  void _onSessionChanged() {
    if (_requests.hasSameServers(_visibleServers)) return;
    setState(_loadAll);
  }

  List<Server> get _visibleServers => widget.sessionController.servers
      .where((server) => !server.isPrivate && server.includeInAggregation)
      .toList(growable: false);

  void _loadAll() {
    final previous = _requestAbort;
    if (previous != null && !previous.isCompleted) previous.complete();
    final requestAbort = Completer<void>();
    _requestAbort = requestAbort;
    _requests = _AggregateRequests.load(
      _visibleServers,
      _repository,
      abortTrigger: requestAbort.future,
    );
  }

  Future<void> _refresh() async {
    setState(_loadAll);
    await _requests.waitForCompletion();
  }

  void _open(Server server, MediaItem item, {bool autoplay = false}) {
    if (mounted) {
      Navigator.of(context).pushNamed(
        AppRoutes.detail,
        arguments: ServerMediaItemArguments(
          server: server,
          item: item,
          autoplay: autoplay,
        ),
      );
    }
  }

  void _retryFavorites(Server server) =>
      setState(() => _requests.retryFavorites(server, _repository));

  Widget _sectionPicker(BuildContext context, {double horizontalPadding = 20}) {
    final tabs = [
      (
        value: _AggregateSection.continueWatching,
        label: context.l10n.text('继续观看'),
        icon: Icons.play_circle_outline_rounded,
      ),
      (
        value: _AggregateSection.favorites,
        label: context.l10n.text('收藏'),
        icon: Icons.favorite_border_rounded,
      ),
      (
        value: _AggregateSection.libraries,
        label: context.l10n.text('媒体库'),
        icon: Icons.video_library_outlined,
      ),
    ];
    final fluentWindows =
        isWindowsDesktop &&
        CoveDesignSystemScope.of(context) == CoveInterfaceStyle.fluent;
    if (fluentWindows) {
      final brightness = Theme.of(context).brightness;
      final accent = Theme.of(context).colorScheme.primary;
      return Padding(
        padding: EdgeInsets.fromLTRB(horizontalPadding, 12, horizontalPadding, 10),
        child: Align(
          alignment: AlignmentDirectional.centerStart,
          child: Container(
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: CoveWindowsFluentTokens.contentSurface(brightness),
              borderRadius: BorderRadius.circular(
                CoveWindowsFluentTokens.pillRadius,
              ),
              border: Border.all(
                color: CoveWindowsFluentTokens.subtleBorder(brightness),
              ),
            ),
            child: Wrap(
              runSpacing: 4,
              children: [
                for (final tab in tabs)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 2),
                    child: Semantics(
                      button: true,
                      selected: _section == tab.value,
                      label: tab.label,
                      child: MouseRegion(
                        cursor: SystemMouseCursors.click,
                        child: GestureDetector(
                          key: ValueKey('windows-aggregate-tab-${tab.value.name}'),
                          onTap: () => setState(() => _section = tab.value),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 160),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 7,
                            ),
                            decoration: BoxDecoration(
                              color: _section == tab.value
                                  ? accent.withValues(alpha: 0.16)
                                  : Colors.transparent,
                              borderRadius: BorderRadius.circular(
                                CoveWindowsFluentTokens.pillRadius,
                              ),
                              border: _section == tab.value
                                  ? Border.all(
                                      color: accent.withValues(alpha: 0.45),
                                    )
                                  : null,
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  tab.icon,
                                  size: 16,
                                  color: _section == tab.value
                                      ? (brightness == Brightness.dark
                                            ? Colors.white
                                            : accent)
                                      : Theme.of(
                                          context,
                                        ).colorScheme.onSurfaceVariant,
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  tab.label,
                                  style: Theme.of(context).textTheme.bodyMedium
                                      ?.copyWith(
                                        fontSize: 13,
                                        fontWeight: _section == tab.value
                                            ? FontWeight.w600
                                            : FontWeight.w500,
                                        color: _section == tab.value
                                            ? Theme.of(
                                                context,
                                              ).colorScheme.onSurface
                                            : Theme.of(
                                                context,
                                              ).colorScheme.onSurfaceVariant,
                                      ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      );
    }
    return Padding(
      padding: EdgeInsets.fromLTRB(horizontalPadding, 0, horizontalPadding, 8),
      child: Row(
        children: [
          for (final tab in tabs)
            Expanded(
              child: Semantics(
                button: true,
                selected: _section == tab.value,
                label: tab.label,
                child: InkWell(
                  onTap: () => setState(() => _section = tab.value),
                  borderRadius: BorderRadius.circular(8),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Center(
                      child: IntrinsicWidth(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              tab.label,
                              style: Theme.of(context).textTheme.titleMedium
                                  ?.copyWith(
                                    color: _section == tab.value
                                        ? Theme.of(context).colorScheme.primary
                                        : Theme.of(context)
                                              .colorScheme
                                              .onSurfaceVariant,
                                    fontWeight: FontWeight.w600,
                                  ),
                            ),
                            const SizedBox(height: 8),
                            AnimatedContainer(
                              duration: const Duration(milliseconds: 180),
                              height: 3,
                              decoration: BoxDecoration(
                                color: _section == tab.value
                                    ? Theme.of(context).colorScheme.primary
                                    : Colors.transparent,
                                borderRadius: BorderRadius.circular(2),
                              ),
                            ),
                          ],
                        ),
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

  Widget _serverHeading(
    BuildContext context,
    Server server, {
    double horizontalPadding = 20,
  }) => Padding(
    padding: EdgeInsets.fromLTRB(horizontalPadding, 18, horizontalPadding, 8),
    child: Semantics(
      button: true,
      label: context.l10n.format('打开 {server}', {'server': server.displayName}),
      child: InkWell(
        onTap: () =>
            Navigator.of(context)
                .pushNamed(AppRoutes.serverHome, arguments: server),
        borderRadius: BorderRadius.circular(8),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 2),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                server.displayName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                  color: Theme.of(context).colorScheme.onSurface,
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(width: 2),
              Icon(
                Icons.chevron_right_rounded,
                size: 32,
                color: Theme.of(context).colorScheme.onSurface,
              ),
            ],
          ),
        ),
      ),
    ),
  );

  List<Widget> _continueChildren(
    BuildContext context,
    List<Server> servers, {
    double horizontalPadding = 20,
    bool compactFailure = false,
  }) => [
    for (final server in servers) ...[
      _serverHeading(context, server, horizontalPadding: horizontalPadding),
      MediaRailSection(
        key: ValueKey(server.id),
        title: '',
        server: server,
        future: _requests.resumeFor(server),
        onOpen: (item) => _open(server, item),
        onQuickPlay: (item) => _open(server, item, autoplay: true),
        onRetry: () =>
            setState(() => _requests.retryResume(server, _repository)),
        showHeader: false,
        compactFailure: compactFailure,
        showProgress: true,
        showMediaType: false,
        showRemainingTime: false,
        centerText: true,
        hideWhenEmpty: true,
        landscape: true,
        landscapeCardWidthScale: isWindowsDesktop ? 1.55 : 1.3,
        horizontalPadding: horizontalPadding,
      ),
    ],
  ];

  List<Widget> _favoriteChildren(
    BuildContext context,
    List<Server> servers, {
    double horizontalPadding = 20,
    bool compactFailure = false,
  }) => [
    for (final server in servers) ...[
      _serverHeading(context, server, horizontalPadding: horizontalPadding),
      MediaRailSection(
        key: ValueKey(server.id),
        title: context.l10n.text('收藏的剧'),
        server: server,
        future: _requests.favoritesFor(server),
        onOpen: (item) => _open(server, item),
        onRetry: () => _retryFavorites(server),
        hideWhenEmpty: true,
        compactFailure: compactFailure,
        landscape: false,
        horizontalPadding: horizontalPadding,
      ),
    ],
  ];

  List<Widget> _libraryChildren(
    BuildContext context,
    List<Server> servers, {
    double horizontalPadding = 20,
  }) => [
    for (final server in servers) ...[
      _serverHeading(context, server, horizontalPadding: horizontalPadding),
      LibrarySections(
        key: ValueKey(server.id),
        server: server,
        horizontalPadding: horizontalPadding,
        landscape: true,
        overviewOnly: true,
      ),
    ],
  ];

  @override
  void dispose() {
    widget.sessionController.removeListener(_onSessionChanged);
    final requestAbort = _requestAbort;
    if (requestAbort != null && !requestAbort.isCompleted) {
      requestAbort.complete();
    }
    _repository.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.sessionController,
      builder: (context, _) {
        final allServers = _visibleServers;
        final style = CoveDesignSystemScope.of(context);
        final androidMaterial =
            !kIsWeb &&
            defaultTargetPlatform == TargetPlatform.android &&
            style == CoveInterfaceStyle.material3 &&
            !DeviceLayout.isTv(context);
        final fluentWindows =
            isWindowsDesktop && style == CoveInterfaceStyle.fluent;
        final selectedServer = androidMaterial || fluentWindows
            ? allServers
                  .where((server) => server.id == _selectedServerId)
                  .firstOrNull
            : null;
        final maximumRows = AppDisplayLayoutScope.aggregateMaxRowsOf(context);
        final servers = selectedServer != null
            ? [selectedServer]
            : maximumRows == 0
            ? allServers
            : allServers.take(maximumRows).toList(growable: false);
        if (widget.sessionController.hasRestoreFailure &&
            widget.sessionController.servers.isEmpty) {
          return SessionRestoreFailure(
            onRetry: widget.sessionController.restore,
          );
        }
        if (servers.isEmpty) {
          return MediaContentState(
            icon: Icons.dashboard_outlined,
            message: context.l10n.text('没有可显示的聚合媒体'),
          );
        }
        final horizontalPadding =
            fluentWindows && MediaQuery.widthOf(context) >= 1100
            ? CoveWindowsFluentTokens.pageGutter
            : 20.0;
        final children = <Widget>[
          ...switch (_section) {
            _AggregateSection.continueWatching => _continueChildren(
              context,
              servers,
              horizontalPadding: horizontalPadding,
              compactFailure: androidMaterial,
            ),
            _AggregateSection.favorites => _favoriteChildren(
              context,
              servers,
              horizontalPadding: horizontalPadding,
              compactFailure: androidMaterial,
            ),
            _AggregateSection.libraries => _libraryChildren(
              context,
              servers,
              horizontalPadding: horizontalPadding,
            ),
          },
        ];
        final list = ListView(
          physics: fluentWindows
              ? const ClampingScrollPhysics()
              : const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.only(
            top: 0,
            bottom:
                (androidMaterial ? 24 : 32) +
                CoveFloatingNavigationInsets.bottomOf(context),
          ),
          children: children,
        );
        final picker = _sectionPicker(
          context,
          horizontalPadding: horizontalPadding,
        );
        final content = fluentWindows
            ? ColoredBox(
                color: CoveWindowsFluentTokens.pageBackground(
                  Theme.of(context).brightness,
                ),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(
                      maxWidth: CoveWindowsFluentTokens.pageMaxWidth,
                    ),
                    child: Column(
                      children: [
                        picker,
                        Expanded(child: list),
                      ],
                    ),
                  ),
                ),
              )
            : Column(
                children: [
                  picker,
                  Expanded(
                    child: RefreshIndicator(onRefresh: _refresh, child: list),
                  ),
                ],
              );
        final refreshAction = CoveIconButton(
          onPressed: () => _refresh(),
          icon: const Icon(Icons.refresh_rounded),
          tooltip: context.l10n.text('刷新聚合内容'),
        );
        final searchAction = CoveIconButton(
          onPressed: () => Navigator.of(context).push(
            CoveRoute<void>(
              preference: CoveMotionScope.preferenceOf(context),
              pageTransition: CoveMotionScope.pageTransitionOf(context),
              builder: (_) => AggregateSearchPage(
                servers: servers,
                searchHistoryEnabled:
                    AppDisplayLayoutScope.searchHistoryEnabledOf(context),
              ),
            ),
          ),
          icon: const Icon(Icons.search),
          tooltip: context.l10n.text('搜索聚合内容'),
        );
        if (style == CoveInterfaceStyle.fluent ||
            style == CoveInterfaceStyle.cupertino) {
          return CovePageScaffold(
            title: context.l10n.text('聚合视界'),
            actions: [
              if (fluentWindows && allServers.length > 1)
                CoveMenuButton(
                  actions: [
                    CoveMenuAction(
                      label: context.l10n.text('全部服务器'),
                      selected: selectedServer == null,
                      onPressed: () => setState(() => _selectedServerId = null),
                    ),
                    for (final server in allServers)
                      CoveMenuAction(
                        label: server.displayName,
                        selected: server.id == _selectedServerId,
                        onPressed: () => setState(() => _selectedServerId = server.id),
                      ),
                  ],
                  builder: (context, open, _) => CoveButton(
                    onPressed: open,
                    icon: const Icon(Icons.dns_outlined, size: 16),
                    child: Text(selectedServer?.displayName ?? context.l10n.text('全部服务器')),
                  ),
                ),
              if (fluentWindows) refreshAction,
              searchAction,
            ],
            body: content,
          );
        }
        return Scaffold(
          appBar: AppBar(
            title: Text(context.l10n.text('聚合视界')),
            actions: [
              if (androidMaterial && allServers.length > 1)
                PopupMenuButton<String>(
                  tooltip: context.l10n.text('筛选'),
                  icon: Icon(
                    Icons.filter_list_rounded,
                    color: selectedServer == null
                        ? null
                        : Theme.of(context).colorScheme.primary,
                  ),
                  onSelected: (id) =>
                      setState(() => _selectedServerId = id.isEmpty ? null : id),
                  itemBuilder: (context) => [
                    CheckedPopupMenuItem(
                      value: '',
                      checked: selectedServer == null,
                      child: Text(context.l10n.text('全部服务器')),
                    ),
                    for (final server in allServers)
                      CheckedPopupMenuItem(
                        value: server.id,
                        checked: server.id == selectedServer?.id,
                        child: Text(server.displayName),
                      ),
                  ],
                ),
              searchAction,
              const SizedBox(width: 8),
            ],
          ),
          body: content,
        );
      },
    );
  }
}

enum _AggregateSection { continueWatching, favorites, libraries }

class _AggregateRequests {
  _AggregateRequests._({
    required this.serverScopes,
    required this.abortTrigger,
    required this.resumeByServer,
    required this.favorites,
  });

  factory _AggregateRequests.load(
    List<Server> servers,
    MediaServerRepository repository, {
    required Future<void> abortTrigger,
  }) {
    final resumeByServer = {
      for (final server in servers)
        server.id: _observe(
          repository.resumeItems(server, abortTrigger: abortTrigger),
        ),
    };
    return _AggregateRequests._(
      serverScopes: [for (final server in servers) _serverScope(server)],
      abortTrigger: abortTrigger,
      resumeByServer: resumeByServer,
      favorites: {
        for (final server in servers)
          server.id: _observe(
            repository.favorites(server, abortTrigger: abortTrigger),
          ),
      },
    );
  }

  // FutureBuilder may be mounted only after a section becomes visible. Attach
  // an observer immediately so an offline rail is rendered as a retry state,
  // not as an unhandled Zone error.
  static Future<T> _observe<T>(Future<T> future) {
    future.then<void>((_) {}, onError: (Object _, StackTrace _) {});
    return future;
  }

  final List<String> serverScopes;
  final Future<void> abortTrigger;
  final Map<String, Future<List<MediaItem>>> resumeByServer;
  final Map<String, Future<List<MediaItem>>> favorites;

  bool hasSameServers(List<Server> servers) {
    if (serverScopes.length != servers.length) return false;
    for (var index = 0; index < serverScopes.length; index++) {
      if (serverScopes[index] != _serverScope(servers[index])) return false;
    }
    return true;
  }

  Future<List<MediaItem>> resumeFor(Server server) =>
      resumeByServer[server.id] ?? Future.value(const <MediaItem>[]);

  Future<List<MediaItem>> favoritesFor(Server server) =>
      favorites[server.id] ?? Future.value(const <MediaItem>[]);

  void retryFavorites(Server server, MediaServerRepository repository) {
    favorites[server.id] = _observe(
      repository.favorites(server, abortTrigger: abortTrigger),
    );
  }

  void retryResume(Server server, MediaServerRepository repository) {
    resumeByServer[server.id] = _observe(
      repository.resumeItems(server, abortTrigger: abortTrigger),
    );
  }

  static String _serverScope(Server server) => [
    server.id,
    server.url,
    server.originUrl,
    server.userId,
    server.token,
    server.deviceId,
  ].join('\u0000');

  Future<void> waitForCompletion() async {
    for (final future in [...resumeByServer.values, ...favorites.values]) {
      try {
        await future;
      } on Object {
        // Each rail renders its own retry state, so one offline server must not block refresh.
      }
    }
  }
}
