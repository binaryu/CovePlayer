import 'dart:async';
import 'dart:ui' show lerpDouble;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:fluent_ui/fluent_ui.dart' as fluent;
import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show ScrollDirection;
import 'package:flutter/services.dart';

import '../../app/cove_localizations.dart';
import '../../app/cove_artwork_toolbar.dart';
import '../../app/cove_design_system.dart';
import '../../app/cove_feedback.dart';
import '../../app/cove_fluent.dart';
import '../../app/cove_interactive.dart';
import '../../app/device_layout.dart';
import '../../app/cove_modal.dart';
import '../../app/cove_motion.dart';
import '../../app/artwork_average_color.dart';
import '../../app/cove_navigation.dart';
import '../../app/display_layout.dart';
import '../../app/platform_interactions.dart';
import '../../core/cache/cove_image_cache_manager.dart';
import '../../app/router.dart';
import '../../core/storage/app_preferences.dart';
import '../library/media_image_request.dart';
import '../library/media_item.dart';
import '../library/media_server_repository.dart';
import '../library/media_swr_controller.dart';
import '../library/search_page.dart';
import '../servers/server.dart';
import '../servers/server_icon_cache.dart';
import '../servers/server_configuration_page.dart';
import '../servers/session_controller.dart';
import 'apple_home_scene.dart' show AppleHomeTitleArtwork;
import 'library_section.dart';
import 'carousel_exclusion.dart';
import 'media_rail.dart';
import 'watching_page.dart';

part 'server_home_favorites.dart';
part 'server_home_featured.dart';
part 'server_home_featured_media.dart';

bool _isAndroidPhoneHomeLayout(BuildContext context) {
  final mediaQuery = MediaQuery.of(context);
  return defaultTargetPlatform == TargetPlatform.android &&
      mediaQuery.orientation == Orientation.portrait &&
      mediaQuery.size.shortestSide < 600 &&
      !DeviceLayout.isTv(context);
}

SystemUiOverlayStyle _immersiveHeroSystemUiStyle({
  required bool lightSurface,
}) => SystemUiOverlayStyle(
  statusBarColor: Colors.transparent,
  statusBarIconBrightness: lightSurface ? Brightness.dark : Brightness.light,
  statusBarBrightness: lightSurface ? Brightness.light : Brightness.dark,
  systemNavigationBarColor: Colors.transparent,
  systemNavigationBarDividerColor: Colors.transparent,
  systemNavigationBarIconBrightness: lightSurface
      ? Brightness.dark
      : Brightness.light,
);

class ServerHomePage extends StatefulWidget {
  const ServerHomePage({
    super.key,
    required this.server,
    required this.preferences,
    required this.sessionController,
    this.embedWindowsNavigation = false,
  });
  final Server server;
  final AppPreferences preferences;
  final SessionController sessionController;
  final bool embedWindowsNavigation;

  @override
  State<ServerHomePage> createState() => _ServerHomePageState();
}

class _ServerHomePageState extends State<ServerHomePage> {
  var _tab = 0;
  var _searchQuery = '';
  var _navigationVisible = true;
  var _homeScrolled = false;
  Color? _heroArtworkColor;
  var _heroArtworkReady = false;
  late Server _server;
  final _windowsContentNavigatorKey = GlobalKey<NavigatorState>();

  @override
  void initState() {
    super.initState();
    _server = widget.server;
    widget.sessionController.addListener(_syncCurrentServer);
    if (defaultTargetPlatform == TargetPlatform.android) {
      unawaited(SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge));
    }
  }

  @override
  void dispose() {
    widget.sessionController.removeListener(_syncCurrentServer);
    super.dispose();
  }

  void _syncCurrentServer() {
    final active = widget.sessionController.activeServer;
    if (active == null || active.id != _server.id || !mounted) return;
    // SessionController also notifies for reachability and bookkeeping
    // changes. Those notifications do not replace the media source and must
    // not clear the already rendered hero surface.
    if (identical(active, _server)) return;
    setState(() {
      _server = active;
    });
  }

  void _setHeroArtworkColor(Color? color) {
    // Keep the previous surface while the next artwork is loading. Clearing
    // it here makes the whole scaffold flash between the theme and artwork
    // colors during a page change or a session refresh.
    if (!mounted || _tab != 0) {
      return;
    }
    if (color == null) {
      if (!_heroArtworkReady) return;
      setState(() => _heroArtworkReady = false);
      return;
    }
    if (_heroArtworkReady && _heroArtworkColor == color) return;
    setState(() {
      _heroArtworkColor = color;
      _heroArtworkReady = true;
    });
  }

  bool _handleNavigationScroll(ScrollNotification notification) {
    if (notification.depth != 0 || notification.metrics.axis != Axis.vertical) {
      return false;
    }
    final homeScrolled = _tab == 0 && notification.metrics.pixels > 24;
    if (homeScrolled != _homeScrolled) {
      setState(() => _homeScrolled = homeScrolled);
    }
    if (notification is! UserScrollNotification) return false;
    if (!widget.preferences.autoHideBottomNavigation) {
      if (!_navigationVisible) setState(() => _navigationVisible = true);
      return false;
    }
    final visible = switch (notification.direction) {
      ScrollDirection.forward => true,
      ScrollDirection.reverse => false,
      ScrollDirection.idle => _navigationVisible,
    };
    if (visible != _navigationVisible) {
      setState(() => _navigationVisible = visible);
    }
    return false;
  }

  void _selectTab(int value) {
    _popWindowsContentRoute();
    setState(() {
      _tab = value;
      if (value != 2) _searchQuery = '';
      _navigationVisible = true;
      _homeScrolled = false;
      if (value != 0) {
        _heroArtworkColor = null;
        _heroArtworkReady = false;
      }
    });
  }

  void _openSearch(String query) {
    _popWindowsContentRoute();
    setState(() {
      _tab = 2;
      _searchQuery = query;
      _navigationVisible = true;
      _homeScrolled = false;
      _heroArtworkColor = null;
      _heroArtworkReady = false;
    });
  }

  void _popWindowsContentRoute() {
    final navigator = widget.embedWindowsNavigation
        ? Navigator.of(context)
        : _windowsContentNavigatorKey.currentState;
    if (!isWindowsDesktop || navigator?.canPop() != true) return;
    navigator!.popUntil(
      (route) => route.settings.name == '_windows-shell-stage',
    );
  }

  NavigatorState _contentNavigator(BuildContext context) =>
      isWindowsDesktop && !widget.embedWindowsNavigation
      ? _windowsContentNavigatorKey.currentState ?? Navigator.of(context)
      : Navigator.of(context);

  Future<void> _selectServer() async {
    final server = await showCoveAdaptiveSheet<Server>(
      context,
      builder: (context) => _ServerPicker(
        servers: widget.sessionController.servers,
        selected: _server,
        reachability: widget.sessionController.serverReachability,
      ),
      snapBuilder: (context, controller) => _ServerPicker(
        servers: widget.sessionController.servers,
        selected: _server,
        reachability: widget.sessionController.serverReachability,
        scrollController: controller,
      ),
    );
    if (server == null || server.id == _server.id) return;
    await widget.sessionController.select(server);
    if (mounted) {
      setState(() {
        _server = server;
        _heroArtworkColor = null;
        _heroArtworkReady = false;
        _homeScrolled = false;
      });
    }
  }

  void _open(MediaItem item, {bool autoplay = false}) =>
      _contentNavigator(context).pushNamed(
        AppRoutes.detail,
        arguments: ServerMediaItemArguments(
          server: _server,
          item: item,
          autoplay: autoplay,
        ),
      );

  Future<void> _openWatching(WatchingSection section) =>
      _contentNavigator(context).push(
        CoveRoute<void>(
          preference: widget.preferences.motionPreference,
          pageTransition: widget.preferences.pageTransition,
          builder: (_) =>
              WatchingPage(server: _server, initialSection: section),
        ),
      );

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.preferences,
      builder: (context, _) {
        final pages = [
          _ServerHomeContent(
            key: ValueKey(_server.id),
            server: _server,
            onOpen: _open,
            onQuickPlay: (item) => _open(item, autoplay: true),
            onOpenWatching: _openWatching,
            onHeroArtworkColorChanged: _setHeroArtworkColor,
            showFeaturedCarousel: widget.preferences.showFeaturedCarousel,
            carouselExclusionRules: widget.preferences.carouselExclusionRules,
          ),
          FavoritesPage(
            key: ValueKey('favorites-${_server.id}'),
            server: _server,
          ),
          SearchPage(
            key: ValueKey('search-${_server.id}'),
            server: _server,
            embedded: true,
            active: _tab == 2,
            initialQuery: _searchQuery,
          ),
        ];
        final sidebar = DeviceLayout.useSidebar(
          context,
          widget.preferences.navigationMode,
        );
        final compactMaterialSearch =
            !sidebar &&
            _tab == 2 &&
            CoveDesignSystemScope.of(context) == CoveInterfaceStyle.material3;
        final immersiveHero =
            _isAndroidPhoneHomeLayout(context) &&
            _tab == 0 &&
            widget.preferences.showFeaturedCarousel;
        final showHeroAppBar = immersiveHero && !_homeScrolled;
        final heroSurfaceColor = immersiveHero ? _heroArtworkColor : null;
        final scheme = Theme.of(context).colorScheme;
        final immersiveForeground = _heroArtworkReady
            ? Colors.white
            : scheme.onSurface;
        final immersiveSystemUi = _immersiveHeroSystemUiStyle(
          lightSurface: !_heroArtworkReady && scheme.brightness == Brightness.light,
        );
        final compactSystemUi = _immersiveHeroSystemUiStyle(
          lightSurface: Theme.of(context).brightness == Brightness.light,
        );
        final floating =
            !sidebar &&
            widget.preferences.bottomNavigationStyle ==
                AppBottomNavigationStyle.floating;
        final destinations = [
          CoveNavigationDestination(
            icon: Icons.home_outlined,
            selectedIcon: Icons.home,
            label: context.l10n.text('首页'),
          ),
          CoveNavigationDestination(
            icon: Icons.star_outline,
            selectedIcon: Icons.star,
            label: context.l10n.text('收藏'),
          ),
          CoveNavigationDestination(
            icon: Icons.search,
            selectedIcon: Icons.search,
            label: context.l10n.text('搜索'),
          ),
        ];
        final stage = CoveTabStage(selectedIndex: _tab, children: pages);
        final navigationBottomInset =
            CoveFloatingNavigationInsets.bottomPaddingFor(
              context,
              style: widget.preferences.bottomNavigationStyle,
              destinations: destinations,
            );
        if (isWindowsDesktop) {
          if (widget.embedWindowsNavigation) {
            return CoveWindowsFluentTheme(child: stage);
          }
          return SafeArea(
            child: CoveWindowsNavigationView(
              selectedIndex: _tab,
              onSelected: _selectTab,
              destinations: destinations,
              title: 'CovePlayer',
              onSearch: _openSearch,
              searchPlaceholder: context.l10n.format('搜索 {server}', {
                'server': _server.displayName,
              }),
              leading: const Icon(Icons.play_circle_fill, size: 36),
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(24, 16, 24, 8),
                    child: Row(
                      children: [
                        Expanded(
                          child: CoveButton(
                            tone: CoveButtonTone.outlined,
                            onPressed: _selectServer,
                            icon: const Icon(Icons.keyboard_arrow_down_rounded),
                            child: Text(
                              _server.displayName,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        CoveIconButton(
                          onPressed: () =>
                              _contentNavigator(context)
                                  .pushNamed(AppRoutes.appSettings),
                          icon: const Icon(Icons.settings_rounded),
                          tooltip: context.l10n.text('播放器设置'),
                        ),
                        CoveIconButton(
                          onPressed: () => _contentNavigator(context).push(
                            CoveRoute<void>(
                              preference: widget.preferences.motionPreference,
                              pageTransition: widget.preferences.pageTransition,
                              builder: (_) => ServerConfigurationPage(
                                server: _server,
                                sessionController: widget.sessionController,
                                preferences: widget.preferences,
                              ),
                            ),
                          ),
                          icon: Image.asset(
                            _server.kind == ServerKind.emby
                                ? 'assets/images/servers/emby.png'
                                : 'assets/images/servers/jellyfin.png',
                            width: 22,
                            height: 22,
                          ),
                          tooltip: context.l10n.text('服务器配置'),
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: NotificationListener<ScrollNotification>(
                      onNotification: _handleNavigationScroll,
                      child: CoveWindowsContentNavigator(
                        navigatorKey: _windowsContentNavigatorKey,
                        child: stage,
                        onGenerateRoute: (settings) =>
                            AppRoutes.onGenerateRoute(
                              settings,
                              widget.sessionController,
                              widget.preferences,
                              nestedWindows: true,
                            ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        }
        if (CoveDesignSystemScope.of(context) == CoveInterfaceStyle.cupertino) {
          return CovePageScaffold(
            title: _server.displayName,
            actions: [
              CoveIconButton(
                onPressed: () =>
                    Navigator.of(context).pushNamed(AppRoutes.appSettings),
                icon: const Icon(Icons.settings_rounded),
                tooltip: context.l10n.text('播放器设置'),
              ),
              CoveIconButton(
                onPressed: () => Navigator.of(context).push(
                  CoveRoute<void>(
                    preference: widget.preferences.motionPreference,
                    pageTransition: widget.preferences.pageTransition,
                    builder: (_) => ServerConfigurationPage(
                      server: _server,
                      sessionController: widget.sessionController,
                      preferences: widget.preferences,
                    ),
                  ),
                ),
                icon: Image.asset(
                  _server.kind == ServerKind.emby
                      ? 'assets/images/servers/emby.png'
                      : 'assets/images/servers/jellyfin.png',
                  width: 22,
                  height: 22,
                ),
                tooltip: context.l10n.text('服务器配置'),
              ),
            ],
            body: Material(
              color: Colors.transparent,
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 12, 20, 8),
                    child: Row(
                      children: [
                        Expanded(
                          child: CoveButton(
                            tone: CoveButtonTone.outlined,
                            onPressed: _selectServer,
                            icon: const Icon(Icons.keyboard_arrow_down_rounded),
                            child: Text(
                              _server.displayName,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: CoveSegmentedControl<int>(
                            value: _tab,
                            expanded: true,
                            items: [
                              CoveSegmentedItem(
                                value: 0,
                                label: context.l10n.text('首页'),
                              ),
                              CoveSegmentedItem(
                                value: 1,
                                label: context.l10n.text('收藏'),
                              ),
                              CoveSegmentedItem(
                                value: 2,
                                label: context.l10n.text('搜索'),
                              ),
                            ],
                            onChanged: _selectTab,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Expanded(child: stage),
                ],
              ),
            ),
          );
        }
        final scaffold = Scaffold(
          backgroundColor: heroSurfaceColor,
          extendBody: floating,
          extendBodyBehindAppBar: immersiveHero,
          appBar: compactMaterialSearch
              ? null
              : AppBar(
                  backgroundColor: showHeroAppBar
                      ? Colors.transparent
                      : immersiveHero
                      ? Theme.of(context).colorScheme.surface
                      : null,
                  elevation: immersiveHero ? 0 : null,
                  scrolledUnderElevation: immersiveHero ? 0 : null,
                  surfaceTintColor: immersiveHero ? Colors.transparent : null,
                  foregroundColor: showHeroAppBar ? immersiveForeground : null,
                  flexibleSpace: showHeroAppBar
                      ? Stack(
                          clipBehavior: Clip.none,
                          children: [
                            Positioned(
                              top: 0,
                              left: 0,
                              right: 0,
                              child: CoveArtworkToolbarBackdrop(
                                artworkReady: _heroArtworkReady,
                              ),
                            ),
                          ],
                        )
                      : null,
                  systemOverlayStyle: immersiveHero
                      ? showHeroAppBar
                            ? immersiveSystemUi
                            : compactSystemUi
                      : null,
                  title: TextButton.icon(
                    onPressed: _selectServer,
                    style: showHeroAppBar
                        ? TextButton.styleFrom(foregroundColor: immersiveForeground)
                        : null,
                    iconAlignment: IconAlignment.end,
                    icon: const Icon(Icons.keyboard_arrow_down_rounded),
                    label: Text(
                      _server.displayName,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        color: showHeroAppBar ? immersiveForeground : null,
                      ),
                    ),
                  ),
                  actions: [
                    IconButton(
                      onPressed: () =>
                          Navigator.of(context)
                              .pushNamed(AppRoutes.appSettings),
                      icon: const Icon(Icons.settings_rounded),
                      tooltip: context.l10n.text('播放器设置'),
                    ),
                    IconButton(
                      onPressed: () => Navigator.of(context).push(
                        CoveRoute<void>(
                          preference: widget.preferences.motionPreference,
                          pageTransition: widget.preferences.pageTransition,
                          builder: (_) => ServerConfigurationPage(
                            server: _server,
                            sessionController: widget.sessionController,
                            preferences: widget.preferences,
                          ),
                        ),
                      ),
                      icon: Image.asset(
                        _server.kind == ServerKind.emby
                            ? 'assets/images/servers/emby.png'
                            : 'assets/images/servers/jellyfin.png',
                        width: 22,
                        height: 22,
                      ),
                      tooltip: context.l10n.text('服务器配置'),
                    ),
                    const SizedBox(width: 8),
                  ],
                ),
          body: AnimatedContainer(
            duration: const Duration(milliseconds: 360),
            color: heroSurfaceColor,
            child: NotificationListener<ScrollNotification>(
              onNotification: _handleNavigationScroll,
              child: CoveFloatingNavigationInsets(
                bottom: sidebar ? 0 : navigationBottomInset,
                child: sidebar
                    ? Row(
                        children: [
                          CoveNavigationRail(
                            selectedIndex: _tab,
                            onSelected: _selectTab,
                            destinations: destinations,
                          ),
                          const VerticalDivider(width: 1),
                          Expanded(child: stage),
                        ],
                      )
                    : SafeArea(
                        top: compactMaterialSearch,
                        bottom: false,
                        child: SizedBox.expand(child: stage),
                      ),
              ),
            ),
          ),
          // Paint may continue behind the transparent floating slot while the
          // inherited trailing inset keeps final content above the pill.
          bottomNavigationBar: sidebar
              ? null
              : CoveNavigationBar(
                  selectedIndex: _tab,
                  onSelected: _selectTab,
                  style: widget.preferences.bottomNavigationStyle,
                  destinations: destinations,
                  surfaceColor: heroSurfaceColor,
                  visible:
                      !floating ||
                      !widget.preferences.autoHideBottomNavigation ||
                      _navigationVisible,
                ),
        );
        return immersiveHero
            ? AnnotatedRegion<SystemUiOverlayStyle>(
                value: showHeroAppBar ? immersiveSystemUi : compactSystemUi,
                child: scaffold,
              )
            : scaffold;
      },
    );
  }
}

class _ServerPicker extends StatelessWidget {
  const _ServerPicker({
    required this.servers,
    required this.selected,
    required this.reachability,
    this.scrollController,
  });

  final List<Server> servers;
  final Server selected;
  final bool? Function(Server server) reachability;
  final ScrollController? scrollController;

  String _subtitle(BuildContext context, Server server) {
    final kind = server.kind == ServerKind.emby ? 'Emby' : 'Jellyfin';
    final status = switch (reachability(server)) {
      true => context.l10n.text('在线'),
      false => context.l10n.text('离线'),
      null => context.l10n.text('检测中'),
    };
    return [
      kind,
      if (server.userName.trim().isNotEmpty) server.userName.trim(),
      if (server.routeName.trim().isNotEmpty) server.routeName.trim(),
      status,
    ].join(' · ');
  }

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: BoxConstraints(
      maxHeight: scrollController == null ? 520 : double.infinity,
    ),
    child: ListView(
      controller: scrollController,
      shrinkWrap: true,
      physics: scrollController == null
          ? null
          : const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 16),
      children: [
        CoveModalHeader(
          title: context.l10n.text('切换服务器'),
          subtitle: context.l10n.text('选择当前浏览的资源库'),
          showDragHandle: MediaQuery.sizeOf(context).width < 720,
        ),
        for (final server in servers)
          CoveInteractiveSurface(
            autofocus: server.id == selected.id,
            onTap: () => Navigator.pop(context, server),
            semanticLabel:
                '${server.displayName}, ${_subtitle(context, server)}',
            child: ListTile(
              leading: _ServerPickerAvatar(server: server),
              title: Text(
                server.displayName,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              subtitle: Text(
                _subtitle(context, server),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              trailing: server.id == selected.id
                  ? Icon(
                      Icons.check_rounded,
                      color: Theme.of(context).colorScheme.primary,
                    )
                  : null,
              selected: server.id == selected.id,
            ),
          ),
      ],
    ),
  );
}

class _ServerPickerAvatar extends StatelessWidget {
  const _ServerPickerAvatar({required this.server});

  final Server server;

  @override
  Widget build(BuildContext context) {
    final icon = server.icon;
    final fallback = Image.asset(
      server.kind == ServerKind.emby
          ? 'assets/images/servers/emby.png'
          : 'assets/images/servers/jellyfin.png',
      width: 36,
      height: 36,
      fit: BoxFit.cover,
    );
    if (icon == null || icon.isEmpty) return fallback;
    if (icon.startsWith('asset:')) {
      return ClipRSuperellipse(
        borderRadius: BorderRadius.circular(10),
        child: Image.asset(
          icon.substring('asset:'.length),
          width: 36,
          height: 36,
          fit: BoxFit.cover,
          errorBuilder: (_, _, _) => fallback,
        ),
      );
    }
    return ClipRSuperellipse(
      borderRadius: BorderRadius.circular(10),
      child: CachedNetworkImage(
        imageUrl: icon,
        httpHeaders: ServerIconCache.headersFor(server, icon),
        cacheKey: ServerIconCache.keyFor(icon),
        cacheManager: CoveImageCacheManager.instance,
        width: 36,
        height: 36,
        fit: BoxFit.cover,
        errorWidget: (_, _, _) => fallback,
      ),
    );
  }
}

class _ServerHomeContent extends StatefulWidget {
  const _ServerHomeContent({
    super.key,
    required this.server,
    required this.onOpen,
    this.onQuickPlay,
    required this.onOpenWatching,
    required this.onHeroArtworkColorChanged,
    required this.showFeaturedCarousel,
    required this.carouselExclusionRules,
  });

  final Server server;
  final ValueChanged<MediaItem> onOpen;
  final ValueChanged<MediaItem>? onQuickPlay;
  final ValueChanged<WatchingSection> onOpenWatching;
  final ValueChanged<Color?> onHeroArtworkColorChanged;
  final bool showFeaturedCarousel;
  final String carouselExclusionRules;
  @override
  State<_ServerHomeContent> createState() => _ServerHomeContentState();
}

class _ServerHomeContentState extends State<_ServerHomeContent> {
  final _repository = MediaServerRepository();
  late final MediaSwrController<List<MediaItem>> _resume;
  late final MediaSwrController<List<MediaItem>> _nextUp;
  late final MediaSwrController<List<MediaItem>> _latest;
  late final MediaSwrController<List<MediaItem>> _recommended;
  late final MediaSwrController<List<MediaItem>> _collections;
  Color? _windowsAmbientColor;

  @override
  void initState() {
    super.initState();
    _resume = _itemsController('home/resume', _repository.resumeItems);
    _nextUp = _itemsController('home/next-up', _repository.nextUpItems);
    _latest = _itemsController('home/latest', _repository.latestItems);
    _recommended = _itemsController(
      'home/recommended',
      _repository.recommendedItems,
    );
    _collections = _itemsController(
      'home/collections',
      _repository.collections,
    );
    _resume.load();
    _nextUp.load();
    _latest.load();
    if (widget.showFeaturedCarousel) _recommended.load();
    _collections.load();
  }

  @override
  void didUpdateWidget(covariant _ServerHomeContent oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!oldWidget.showFeaturedCarousel && widget.showFeaturedCarousel) {
      _recommended.load();
    }
  }

  MediaSwrController<List<MediaItem>> _itemsController(
    String resourceKey,
    Future<List<MediaItem>> Function(
      Server server, {
      Future<void>? abortTrigger,
    })
    fetch,
  ) => MediaSwrController(
    widget.server,
    resourceKey,
    () => fetch(widget.server),
    (items) => {'items': items.map((item) => item.toSnapshotJson()).toList()},
    (payload) => (payload['items'] as List<dynamic>? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(MediaItem.fromSnapshotJson)
        .toList(),
    abortableFetch: (abortTrigger) =>
        fetch(widget.server, abortTrigger: abortTrigger),
  );

  @override
  void dispose() {
    _repository.dispose();
    _resume.dispose();
    _nextUp.dispose();
    _latest.dispose();
    _recommended.dispose();
    _collections.dispose();
    super.dispose();
  }

  Future<void> _hideFromResume(MediaItem item) async {
    try {
      await _repository.hideFromResume(widget.server, item.id);
      await _resume.update(
        (items) => items.where((entry) => entry.id != item.id).toList(),
      );
      if (mounted) {
        showCoveFeedback(context, context.l10n.text('已从继续观看中移除'));
      }
    } on MediaServerException catch (error) {
      if (mounted) {
        showCoveFeedback(
          context,
          context.l10n.text(error.message),
          severity: CoveFeedbackSeverity.error,
        );
      }
    }
  }

  Future<void> _refreshAll() => Future.wait([
    _resume.refresh(),
    _nextUp.refresh(),
    _latest.refresh(),
    if (widget.showFeaturedCarousel) _recommended.refresh(),
    _collections.refresh(),
  ]);

  @override
  Widget build(BuildContext context) {
    if (isWindowsDesktop) return _buildFluentWindowsHome(context);
    return _buildStandardHome(context);
  }

  Widget _buildStandardHome(BuildContext context) => RefreshIndicator(
    onRefresh: _refreshAll,
    child: CustomScrollView(
      physics: const AlwaysScrollableScrollPhysics(),
      slivers: [
        SliverToBoxAdapter(
          child: widget.showFeaturedCarousel
              ? AnimatedBuilder(
                  animation: _recommended,
                  builder: (context, _) {
                    final items = filterCarouselItems(
                      _recommended.data ?? const <MediaItem>[],
                      widget.carouselExclusionRules,
                    );
                    return items.isEmpty
                        ? const SizedBox.shrink()
                        : _FeaturedCarousel(
                            server: widget.server,
                            items: items,
                            onTap: widget.onOpen,
                            onArtworkColorChanged:
                                widget.onHeroArtworkColorChanged,
                          );
                  },
                )
              : const SizedBox.shrink(),
        ),
        SliverToBoxAdapter(
          child: MediaRailSection(
            title: context.l10n.text('继续观看'),
            server: widget.server,
            controller: _resume,
            onOpen: widget.onOpen,
            onLongPress: _hideFromResume,
            onViewAll: () => widget.onOpenWatching(WatchingSection.history),
            showProgress: true,
            hideWhenEmpty: true,
            landscape:
                isWindowsDesktop ||
                defaultTargetPlatform == TargetPlatform.android,
          ),
        ),
        SliverToBoxAdapter(
          child: MediaRailSection(
            title: context.l10n.text('下一集'),
            server: widget.server,
            controller: _nextUp,
            onOpen: widget.onOpen,
            onViewAll: () => widget.onOpenWatching(WatchingSection.nextUp),
            hideWhenEmpty: true,
            landscape: isWindowsDesktop,
          ),
        ),
        SliverToBoxAdapter(child: LibrarySections(server: widget.server)),
        SliverToBoxAdapter(
          child: MediaRailSection(
            title: context.l10n.text('播放列表与合集'),
            server: widget.server,
            controller: _collections,
            onOpen: widget.onOpen,
            hideWhenEmpty: true,
          ),
        ),
        SliverToBoxAdapter(
          child: MediaRailSection(
            title: context.l10n.text('最近添加'),
            server: widget.server,
            controller: _latest,
            onOpen: widget.onOpen,
          ),
        ),
        SliverToBoxAdapter(
          child: SizedBox(
            height: 32 + CoveFloatingNavigationInsets.bottomOf(context),
          ),
        ),
      ],
    ),
  );

  Widget _buildFluentWindowsHome(BuildContext context) {
    final brightness = Theme.of(context).brightness;
    final isDark = brightness == Brightness.dark;
    final pageBg = CoveWindowsFluentTokens.pageBackground(brightness);
    final gutter = MediaQuery.sizeOf(context).width < 1100
        ? CoveWindowsFluentTokens.compactPageGutter
        : CoveWindowsFluentTokens.pageGutter;
    final ambientColor = _windowsAmbientColor;

    return ColoredBox(
      color: pageBg,
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (ambientColor != null)
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              height: 400,
              child: IgnorePointer(
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 420),
                  curve: Curves.easeOutCubic,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        ambientColor.withValues(alpha: isDark ? 0.16 : 0.09),
                        pageBg.withValues(alpha: 0),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          CustomScrollView(
            physics: const ClampingScrollPhysics(),
            slivers: [
              if (widget.showFeaturedCarousel)
                SliverToBoxAdapter(
                  child: AnimatedBuilder(
                    animation: _recommended,
                    builder: (context, _) {
                      final items = filterCarouselItems(
                        _recommended.data ?? const <MediaItem>[],
                        widget.carouselExclusionRules,
                      );
                      if (items.isEmpty) {
                        return _recommended.isLoading
                            ? _FluentFeaturedSkeleton(gutter: gutter)
                            : const SizedBox(height: 12);
                      }
                      return _FeaturedCarousel(
                        server: widget.server,
                        items: items,
                        onTap: widget.onOpen,
                        onQuickPlay: widget.onQuickPlay,
                        onArtworkColorChanged: (color) {
                          if (mounted && color != _windowsAmbientColor) {
                            setState(() => _windowsAmbientColor = color);
                          }
                          widget.onHeroArtworkColorChanged(color);
                        },
                        fluentWindows: true,
                      );
                    },
                  ),
                )
              else
                const SliverToBoxAdapter(child: SizedBox(height: 12)),
              SliverToBoxAdapter(
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(
                      maxWidth: CoveWindowsFluentTokens.pageMaxWidth,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        MediaRailSection(
                          title: context.l10n.text('继续观看'),
                          server: widget.server,
                          controller: _resume,
                          onOpen: widget.onOpen,
                          onQuickPlay: widget.onQuickPlay,
                          onLongPress: _hideFromResume,
                          onViewAll: () =>
                              widget.onOpenWatching(WatchingSection.history),
                          showProgress: true,
                          hideWhenEmpty: true,
                          landscape: true,
                          horizontalPadding: gutter,
                        ),
                        MediaRailSection(
                          title: context.l10n.text('下一集'),
                          server: widget.server,
                          controller: _nextUp,
                          onOpen: widget.onOpen,
                          onQuickPlay: widget.onQuickPlay,
                          onViewAll: () =>
                              widget.onOpenWatching(WatchingSection.nextUp),
                          hideWhenEmpty: true,
                          landscape: true,
                          horizontalPadding: gutter,
                        ),
                        LibrarySections(
                          server: widget.server,
                          publishWindowsLibraries: true,
                          horizontalPadding: gutter,
                        ),
                        MediaRailSection(
                          title: context.l10n.text('播放列表与合集'),
                          server: widget.server,
                          controller: _collections,
                          onOpen: widget.onOpen,
                          hideWhenEmpty: true,
                          horizontalPadding: gutter,
                        ),
                        MediaRailSection(
                          title: context.l10n.text('最近添加'),
                          server: widget.server,
                          controller: _latest,
                          onOpen: widget.onOpen,
                          horizontalPadding: gutter,
                        ),
                        const SizedBox(height: 36),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
