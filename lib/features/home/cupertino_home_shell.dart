import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart' show Theme;
import 'package:flutter/material.dart' as material;
import 'package:flutter/services.dart';

import '../../app/cove_cupertino_design.dart';
import '../../app/router.dart';
import '../../app/cove_localizations.dart';
import '../../app/cove_motion.dart';
import '../../core/storage/app_preferences.dart';
import '../../ui/apple_navigation_dock.dart';
import '../../ui/apple_material.dart';
import '../../ui/apple_theme.dart';
import '../../ui/typography.dart';
import '../library/media_image_request.dart';
import '../library/media_item.dart';
import '../library/remote_media_connection.dart';
import '../servers/server.dart';
import '../servers/session_controller.dart';
import 'apple_home_scene.dart';
import 'apple_home_layout.dart';
import 'apple_home_source_control.dart';
import 'home_artwork_palette.dart';
import 'cupertino_home_components.dart';
import 'carousel_exclusion.dart';
import 'cupertino_home_page_coordinator.dart';
import 'cupertino_home_page_management.dart'
    show CupertinoServerPageIcon, CupertinoHomePageIconArtwork;
import 'cupertino_custom_home_page.dart';
import 'cupertino_library_controller.dart';
import 'cupertino_public_home.dart';
import 'cupertino_resources_page.dart';
import 'cupertino_search_coordinator.dart';
import 'watching_page.dart';

class CupertinoHomeShell extends StatefulWidget {
  const CupertinoHomeShell({
    super.key,
    required this.session,
    required this.preferences,
    required this.settings,
    required this.onAdd,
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
    required this.initialTab,
    required this.onTabChanged,
  });
  final SessionController session;
  final AppPreferences preferences;
  final Widget settings;
  final VoidCallback onAdd;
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
  final int initialTab;
  final ValueChanged<int> onTabChanged;

  @override
  State<CupertinoHomeShell> createState() => _CupertinoHomeShellState();
}

class _CupertinoHomeShellState extends State<CupertinoHomeShell> {
  late final _data = CupertinoLibraryController(widget.session);
  late final _heroController = AppleHomeCarouselController(
    onAdvance: _advanceHero,
  );
  final _backdropKey = BackdropKey();
  late int _selectedIndex =
      widget.initialTab == 0 && widget.preferences.autoOpenLastLibraryOnStartup
      ? 2
      : widget.initialTab;
  late final Set<int> _visitedTabs = {_selectedIndex};
  var _heroIndex = 0;
  late String _lastCarouselExclusionRules =
      widget.preferences.carouselExclusionRules;
  final Map<String, ({Color lower, Color? upper, ImageProvider provider})>
  _appleHeroColors = {};
  final Set<String> _appleHeroColorRequests = {};
  final _dockCollapsed = ValueNotifier(false);
  final _homeArtwork = ValueNotifier(const CoveCupertinoArtwork(null, null));
  final _dockBackdrop = ValueNotifier<(String, bool)?>(null);
  final _homeSceneRevision = ValueNotifier(0);
  final _homeScrollControllers = <String, ScrollController>{};
  Object? _lastHomeArtworkIdentity;
  Object? _lastDefaultArtworkSignature;

  CupertinoHomePageSelection? get _pageSelection =>
      widget.preferences.cupertinoHomePageSelection;

  CupertinoHomePageConfiguration? get _activeCustomPage =>
      _pageSelection?.type == CupertinoHomePageSelectionType.custom
      ? widget.preferences.cupertinoHomePages
            .where((page) => page.id == _pageSelection?.id)
            .firstOrNull
      : null;

  CupertinoHomePageConfiguration? get _activeSourcePage {
    final server = _data.server;
    return server == null
        ? null
        : widget.preferences.cupertinoSourceHomePages[server.id];
  }

  String get _activeHomePageKey {
    final customPage = _activeCustomPage;
    if (customPage != null) return 'custom:${customPage.id}';
    final serverId = _data.server?.id;
    return serverId == null ? 'public' : 'server:$serverId';
  }

  ScrollController get _homeScrollController => _homeScrollControllers
      .putIfAbsent(_activeHomePageKey, ScrollController.new);

  Object get _homeArtworkIdentity => (
    _activeCustomPage,
    _activeSourcePage,
    _data.server?.id,
    _data.server?.url,
    _data.server?.userId,
    widget.session.isLoading,
    widget.preferences.showFeaturedCarousel,
    widget.preferences.cupertinoBackgroundStyle,
    Theme.of(context).brightness,
  );

  void _updateHomeArtwork(ImageProvider? image, Color? color) {
    final current = _homeArtwork.value;
    if (current.image == image && current.color == color) return;
    _homeArtwork.value = CoveCupertinoArtwork(image, color);
  }

  void _scheduleHomeArtworkReset(Object identity) {
    if (_lastHomeArtworkIdentity == identity) return;
    _lastHomeArtworkIdentity = identity;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _homeArtworkIdentity != identity) return;
      if (!widget.session.isLoading &&
          widget.preferences.showFeaturedCarousel &&
          _activeCustomPage == null &&
          _activeSourcePage == null &&
          _data.server != null) {
        final featured = _appleFeaturedItems();
        if (featured.isNotEmpty) {
          final item = featured[_heroIndex.clamp(0, featured.length - 1)];
          final colors = _appleHeroColors[_appleHeroPaletteKey(context, item)];
          if (colors != null) {
            _updateHomeArtwork(colors.provider, _appleHomeBackground(context));
            return;
          }
        }
      }
      _updateHomeArtwork(null, null);
    });
  }

  void _scheduleDefaultArtworkSync(
    String? key,
    ({Color lower, Color? upper, ImageProvider provider})? colors,
    Color background,
  ) {
    final identity = _homeArtworkIdentity;
    final signature = (identity, key, colors?.provider, background);
    if (_lastDefaultArtworkSignature == signature) return;
    _lastDefaultArtworkSignature = signature;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted ||
          _homeArtworkIdentity != identity ||
          _activeCustomPage != null ||
          _activeSourcePage != null ||
          _data.server == null) {
        return;
      }
      final featured = _appleFeaturedItems();
      final currentKey =
          !widget.preferences.showFeaturedCarousel || featured.isEmpty
          ? null
          : _appleHeroPaletteKey(
              context,
              featured[_heroIndex.clamp(0, featured.length - 1)],
            );
      if (key != currentKey) return;
      if (colors == null) {
        _updateHomeArtwork(null, null);
      } else {
        _updateHomeArtwork(colors.provider, background);
      }
    });
  }

  @override
  void initState() {
    super.initState();
    widget.preferences.addListener(_onCarouselRulesChanged);
    unawaited(_restoreSelectedSource());
  }

  void _advanceHero() {
    final items = _appleFeaturedItems();
    if (_selectedIndex != 0 ||
        !CoveMotion.shouldAnimate(context) ||
        CoveMotionScope.preferenceOf(context) ==
            AppMotionPreference.reduced ||
        items.length < 2 ||
        !_heroController.hasClients) {
      return;
    }
    final next = (_heroIndex + 1) % items.length;
    _heroController.animateToPage(
      next,
      duration: const Duration(milliseconds: 520),
      curve: Curves.easeInOutCubic,
    );
  }

  Future<void> _restoreSelectedSource() async {
    final selection = _pageSelection;
    if (selection?.type != CupertinoHomePageSelectionType.server) return;
    final server = widget.session.servers
        .where((entry) => entry.id == selection?.id)
        .firstOrNull;
    if (server == null || server.id == _data.server?.id) return;
    await widget.session.select(server);
    if (!mounted) return;
    _data.select(server);
  }

  @override
  void dispose() {
    widget.preferences.removeListener(_onCarouselRulesChanged);
    _heroController.dispose();
    _dockCollapsed.dispose();
    _homeArtwork.dispose();
    _dockBackdrop.dispose();
    _homeSceneRevision.dispose();
    for (final controller in _homeScrollControllers.values) {
      controller.dispose();
    }
    _data.dispose();
    super.dispose();
  }

  void _onCarouselRulesChanged() {
    final rules = widget.preferences.carouselExclusionRules;
    if (_lastCarouselExclusionRules == rules) return;
    _lastCarouselExclusionRules = rules;
    _heroIndex = 0;
    if (_heroController.hasClients) _heroController.jumpToPage(0);
  }

  void _open(MediaItem item, {bool play = false, Rect? origin}) {
    final server = _data.server!;
    _openFor(server, item, play: play, origin: origin);
  }

  void _openFor(
    Server server,
    MediaItem item, {
    bool play = false,
    Rect? origin,
  }) {
    Navigator.of(context).pushNamed(
      AppRoutes.detail,
      arguments: ServerMediaItemArguments(
        server: server,
        item: item,
        autoplay: play,
        originRect: origin,
      ),
    );
  }

  Future<void> _openResource(Server server) async {
    await widget.session.select(server);
    if (!mounted) return;
    _data.select(server);
    await widget.preferences.setCupertinoHomePageSelection(
      CupertinoHomePageSelection(
        type: CupertinoHomePageSelectionType.server,
        id: server.id,
      ),
    );
    if (!mounted) return;
    _selectTab(0);
  }

  void _selectTab(int index) {
    if (index == _selectedIndex) return;
    setState(() {
      _selectedIndex = index;
      _visitedTabs.add(index);
    });
    widget.onTabChanged(index);
  }

  Future<void> _showPageManager() async {
    final activation = await coordinateCupertinoHomePages(
      context,
      preferences: widget.preferences,
      session: widget.session,
      data: _data,
    );
    if (!mounted || activation == null) return;
    setState(() {});
  }

  void _openSearch() => openCupertinoSearch(
    context,
    session: widget.session,
    preferences: widget.preferences,
    backgroundColor: _homeSearchBackground(context),
  );

  bool _onHomeScroll(ScrollNotification notification) {
    if (notification.depth != 0 ||
        notification.metrics.axis != Axis.vertical ||
        _selectedIndex != 0) {
      return false;
    }
    final started = notification is ScrollStartNotification;
    if (started) AppleMaterialDiagnostics.beginScrollWindow(context);
    final behavior = widget.preferences.cupertinoBottomBarBehavior;
    final wasCollapsed = _dockCollapsed.value;
    if (behavior != CupertinoBottomBarBehavior.alwaysVisible) {
      if (notification.metrics.pixels <= 0 && _dockCollapsed.value) {
        _dockCollapsed.value = false;
      } else if (notification is ScrollUpdateNotification &&
          notification.dragDetails != null) {
        final delta = notification.scrollDelta ?? 0;
        if (!_dockCollapsed.value &&
            delta > 0 &&
            notification.metrics.pixels > 18) {
          _dockCollapsed.value = true;
        } else if (_dockCollapsed.value && delta < 0) {
          _dockCollapsed.value = false;
        }
      }
    }
    if (started || wasCollapsed != _dockCollapsed.value) {
      final collapsed = _dockCollapsed.value;
      final pixels = notification.metrics.pixels;
      final backgroundStyle = widget.preferences.cupertinoBackgroundStyle.name;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        AppleMaterialDiagnostics.publishHomeScroll(
          behavior: behavior.name,
          backgroundStyle: backgroundStyle,
          collapsed: collapsed,
          pixels: pixels,
          trigger: started ? 'scroll_start' : 'shape_change',
        );
      });
    }
    return false;
  }

  @override
  Widget build(BuildContext context) => AnnotatedRegion<SystemUiOverlayStyle>(
    value:
        (Theme.of(context).brightness == Brightness.light
                ? SystemUiOverlayStyle.dark
                : SystemUiOverlayStyle.light)
            .copyWith(statusBarColor: const Color(0x00000000)),
    child: material.BackdropGroup(
      backdropKey: _backdropKey,
      child: _buildShell(context),
    ),
  );

  Widget _buildShell(BuildContext context) => CupertinoTheme(
    data: CupertinoThemeData(
      brightness: Theme.of(context).brightness,
      primaryColor: CoveCupertinoLayout.usesAndroidStyle(context)
          ? Theme.of(context).colorScheme.primary
          : CupertinoColors.systemBlue,
      primaryContrastingColor: CoveCupertinoLayout.usesAndroidStyle(context)
          ? Theme.of(context).colorScheme.onPrimary
          : null,
    ),
    child: Builder(
      builder: (context) => AnimatedBuilder(
        animation: widget.preferences,
        builder: (context, _) => ColoredBox(
          color: CoveCupertinoColors.baseBackground(context),
          child: CoveCupertinoGeneralScope(
            preferences: widget.preferences,
            notifier: null,
            child: Stack(
              fit: StackFit.expand,
              children: [
                Padding(
                  padding: EdgeInsets.only(
                    top:
                        CoveCupertinoLayout.topNavigation(context) &&
                            _selectedIndex != 0
                        ? 56
                        : 0,
                  ),
                  child: IndexedStack(
                    index: _selectedIndex,
                    children: [
                      TickerMode(
                        enabled: _selectedIndex == 0,
                        child: CoveCupertinoGeneralScope(
                          preferences: widget.preferences,
                          notifier: _homeArtwork,
                          child: AnimatedBuilder(
                            animation: _data.structureListenable,
                            builder: (context, _) {
                              final artworkIdentity = _homeArtworkIdentity;
                              _scheduleHomeArtworkReset(artworkIdentity);
                              return AnimatedSwitcher(
                                duration: CoveMotion.duration(
                                  context,
                                  standard: CoveCupertinoTokens.stateDuration,
                                  reduced: const Duration(milliseconds: 80),
                                ),
                                switchInCurve: Curves.easeOutCubic,
                                switchOutCurve: Curves.easeOutCubic,
                                transitionBuilder: (child, animation) =>
                                    FadeTransition(
                                      opacity: animation,
                                      child: child,
                                    ),
                                child: KeyedSubtree(
                                  key: ValueKey(_activeHomePageKey),
                                  child: CoveCupertinoArtworkOwner(
                                    isCurrent: () =>
                                        mounted &&
                                        _homeArtworkIdentity ==
                                            artworkIdentity &&
                                        (ModalRoute.of(this.context)
                                                ?.isCurrent ??
                                            true),
                                    child:
                                        NotificationListener<
                                          ScrollNotification
                                        >(
                                          onNotification: _onHomeScroll,
                                          child:
                                              NotificationListener<
                                                AppleHomeDockBackdropNotification
                                              >(
                                                onNotification: (notification) {
                                                  _dockBackdrop.value = (
                                                    _activeHomePageKey,
                                                    notification.onMedia,
                                                  );
                                                  return true;
                                                },
                                                child: _home(context),
                                              ),
                                        ),
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                      ),
                      if (_visitedTabs.contains(1))
                        TickerMode(
                          enabled: _selectedIndex == 1,
                          child: CupertinoWatchingPage(
                            key: ValueKey(
                              widget.session.servers
                                  .map(
                                    (server) => '${server.id}/${server.userId}',
                                  )
                                  .join('|'),
                            ),
                            session: widget.session,
                            trakt: widget.preferences.trakt,
                            preferences: widget.preferences,
                          ),
                        )
                      else
                        const SizedBox.shrink(),
                      if (_visitedTabs.contains(2))
                        TickerMode(
                          enabled: _selectedIndex == 2,
                          child: CupertinoResourcesPage(
                            session: widget.session,
                            preferences: widget.preferences,
                            onOpen: _openResource,
                            onAddServer: widget.onAddServer,
                            onBatchImport: widget.onBatchImport,
                            onAddLocal: widget.onAddLocal,
                            onLocal: widget.onLocal,
                            onRemote: widget.onRemote,
                            onEditServer: widget.onEditServer,
                            onChangeServerIcon: widget.onChangeServerIcon,
                            onShowServerStatistics:
                                widget.onShowServerStatistics,
                            onServerRoutes: widget.onServerRoutes,
                            onChangeServerPassword:
                                widget.onChangeServerPassword,
                            onReauthenticate: widget.onReauthenticate,
                            onNote: widget.onNote,
                            onFolder: widget.onFolder,
                            onPrivate: widget.onPrivate,
                            onDeleteServer: widget.onDeleteServer,
                          ),
                        )
                      else
                        const SizedBox.shrink(),
                      if (_visitedTabs.contains(3))
                        TickerMode(
                          enabled: _selectedIndex == 3,
                          child: widget.settings,
                        )
                      else
                        const SizedBox.shrink(),
                    ],
                  ),
                ),
                if (CoveCupertinoLayout.topNavigation(context))
                  CoveCupertinoTabletNavigation(
                    index: _selectedIndex,
                    onSearch: _openSearch,
                    onChanged: (index) {
                      _selectTab(index);
                    },
                  )
                else
                  AnimatedBuilder(
                    animation: Listenable.merge([
                      _dockCollapsed,
                      _dockBackdrop,
                      _data.structureListenable,
                    ]),
                    builder: (context, _) => AppleNavigationDock(
                      index: _selectedIndex,
                      onMedia:
                          _selectedIndex == 0 &&
                          AppleHomeCanvas.usesPhoneLayout(context) &&
                          !widget.session.isLoading &&
                          _dockBackdrop.value == (_activeHomePageKey, true),
                      collapsed:
                          _selectedIndex == 0 &&
                          _dockCollapsed.value &&
                          widget.preferences.cupertinoBottomBarBehavior ==
                              CupertinoBottomBarBehavior.collapse,
                      hidden:
                          _selectedIndex == 0 &&
                          _dockCollapsed.value &&
                          widget.preferences.cupertinoBottomBarBehavior ==
                              CupertinoBottomBarBehavior.hide,
                      onExpand: () => _dockCollapsed.value = false,
                      onSearch: _openSearch,
                      onChanged: _selectTab,
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    ),
  );

  Widget _sourcePill(BuildContext context) {
    final custom = _activeCustomPage;
    final server = _data.server;
    final label = custom?.name ?? server?.displayName ?? '公开推荐';
    final leading = custom != null
        ? CupertinoHomePageIconArtwork(
            icon: custom.icon,
            artwork: custom.iconArtwork,
            image: custom.iconImage,
            size: 28,
          )
        : server == null
        ? null
        : CupertinoServerPageIcon(server: server, size: 28);
    if (!AppleHomeCanvas.usesPhoneLayout(context) ||
        (_data.sources.isEmpty &&
            widget.preferences.cupertinoHomePages.isEmpty)) {
      return AppleHomeSourceControl(
        label: label,
        onPressed: _showPageManager,
        leading: leading,
      );
    }
    return Builder(
      builder: (anchorContext) => AppleHomeSourceControl(
        label: label,
        leading: leading,
        onPressed: () async {
          final action = await showCoveCupertinoAnchoredMenu<VoidCallback>(
            anchorContext,
            anchorContext: anchorContext,
            barrierLabel: anchorContext.l10n.text('关闭选项'),
            onMedia: AppleHomeSourceBackdrop.of(anchorContext),
            items: [
              for (final page in widget.preferences.cupertinoHomePages)
                CoveCupertinoAnchoredMenuItem(
                  value: () async {
                    await widget.preferences.setCupertinoHomePageSelection(
                      CupertinoHomePageSelection(
                        type: CupertinoHomePageSelectionType.custom,
                        id: page.id,
                      ),
                    );
                    if (mounted) setState(() {});
                  },
                  label: page.name,
                  selected: page.id == custom?.id,
                  leading: CupertinoHomePageIconArtwork(
                    icon: page.icon,
                    artwork: page.iconArtwork,
                    image: page.iconImage,
                    size: 24,
                  ),
                ),
              for (final source in _data.sources)
                CoveCupertinoAnchoredMenuItem(
                  value: () => unawaited(_selectAppleHomeSource(source)),
                  label: source.displayName,
                  selected: custom == null && source.id == server?.id,
                  leading: CupertinoServerPageIcon(server: source, size: 24),
                ),
              CoveCupertinoAnchoredMenuItem(
                value: _showPageManager,
                label: anchorContext.l10n.text('管理首页'),
                icon: CupertinoIcons.slider_horizontal_3,
                separatorBefore: true,
              ),
            ],
          );
          if (mounted) action?.call();
        },
      ),
    );
  }

  List<MediaItem> _appleFeaturedItems() {
    final snapshot = _data.sections[CupertinoMediaSection.featured];
    if (snapshot?.hasData != true) return const [];
    final filtered = filterCarouselItems(
      snapshot!.data!,
      widget.preferences.carouselExclusionRules,
    );
    return [
      ...filtered.where((item) => item.backdropImageTag != null),
      ...filtered.where((item) => item.backdropImageTag == null),
    ].take(6).toList(growable: false);
  }

  String _appleHeroPaletteKey(BuildContext context, MediaItem item) {
    final (:backdrop, :poster) = appleServerHeroImages(
      context,
      _data.server!,
      item,
    );
    final request = AppleHomeCanvas.usesPortraitPhoneLayout(context)
        ? poster ?? backdrop
        : backdrop;
    return homeArtworkPaletteKey(
      requestCacheKey: request.cacheKey,
      brightness: Theme.of(context).brightness,
      backgroundStyle: widget.preferences.cupertinoBackgroundStyle.name,
    );
  }

  Color _homeSearchBackground(BuildContext context) {
    final usesAppleServerHome =
        _selectedIndex == 0 &&
        !widget.session.isLoading &&
        widget.session.servers.isNotEmpty &&
        _data.server != null &&
        _activeCustomPage == null &&
        _activeSourcePage == null;
    return usesAppleServerHome
        ? _appleHomeBackground(context)
        : _selectedIndex == 0 &&
              widget.preferences.cupertinoBackgroundStyle ==
                  CupertinoBackgroundStyle.dynamicColor
        ? _homeArtwork.value.color ??
              CoveCupertinoColors.baseBackground(context)
        : CoveCupertinoColors.baseBackground(context);
  }

  Color _appleHomeBackground(BuildContext context) {
    final base = Theme.of(context).colorScheme.surface;
    if (!widget.preferences.showFeaturedCarousel ||
        widget.preferences.cupertinoBackgroundStyle ==
            CupertinoBackgroundStyle.defaultColor) {
      return base;
    }
    final featured = _appleFeaturedItems();
    if (featured.isEmpty) return base;
    final index = _heroIndex.clamp(0, featured.length - 1);
    final edge =
        _appleHeroColors[_appleHeroPaletteKey(context, featured[index])]?.lower;
    if (edge == null) return base;
    return homeArtworkSurfaceColor(base, edge, Theme.of(context).brightness);
  }

  Future<void> _extractAppleHeroEdgeColor(
    BuildContext context,
    MediaItem item,
    MediaImageRequest request,
    ImageProvider provider,
  ) async {
    final key = homeArtworkPaletteKey(
      requestCacheKey: request.cacheKey,
      brightness: Theme.of(context).brightness,
      backgroundStyle: widget.preferences.cupertinoBackgroundStyle.name,
    );
    if (_appleHeroColors.containsKey(key) ||
        !_appleHeroColorRequests.add(key)) {
      return;
    }
    try {
      final colors = await homeArtworkColors(provider);
      if (!mounted) return;
      _appleHeroColors[key] = (
        lower: colors.lower,
        upper: colors.upper,
        provider: provider,
      );
      if (_appleHeroColors.length > 48) {
        _appleHeroColors.remove(_appleHeroColors.keys.first);
      }
      final featured = _appleFeaturedItems();
      if (_activeCustomPage == null &&
          _activeSourcePage == null &&
          featured.isNotEmpty &&
          _heroIndex < featured.length &&
          _appleHeroPaletteKey(this.context, featured[_heroIndex]) == key) {
        final surface = _appleHomeBackground(this.context);
        _homeSceneRevision.value++;
        if (ModalRoute.of(this.context)?.isCurrent ?? true) {
          _updateHomeArtwork(provider, surface);
        }
      }
    } on Object {
      if (!mounted) return;
      final current = _appleFeaturedItems();
      if (current.isEmpty ||
          _appleHeroPaletteKey(
                this.context,
                current[_heroIndex.clamp(0, current.length - 1)],
              ) !=
              key) {
        return;
      }
      AppleHomeArtworkDiagnostics.record(
        phase: HomeArtworkPhase.paletteUnavailable,
        role: 'featuredHero',
        requestIdentity: request.cacheKey,
        requestUri: request.uri,
        hasBackdropTag: item.backdropImageTag?.trim().isNotEmpty == true,
        hasPrimaryTag: item.primaryImageTag?.trim().isNotEmpty == true,
        hasLogoTag: item.logoImageTag?.trim().isNotEmpty == true,
      );
      // Keep the current theme surface when sampling cannot complete.
    } finally {
      _appleHeroColorRequests.remove(key);
    }
  }

  Future<void> _selectAppleHomeSource(Server server) async {
    if (_activeCustomPage == null && server.id == _data.server?.id) return;
    await widget.session.select(server);
    if (!mounted) return;
    _data.select(server);
    await widget.preferences.setCupertinoHomePageSelection(
      CupertinoHomePageSelection(
        type: CupertinoHomePageSelectionType.server,
        id: server.id,
      ),
    );
    if (!mounted) return;
    setState(() => _heroIndex = 0);
    if (_heroController.hasClients) _heroController.jumpToPage(0);
  }

  void _onAppleHeroPageChanged(int index) {
    if (_heroIndex == index) return;
    _heroIndex = index;
    _homeSceneRevision.value++;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted ||
          _data.server == null ||
          _activeCustomPage != null ||
          _activeSourcePage != null ||
          !(ModalRoute.of(context)?.isCurrent ?? true)) {
        return;
      }
      final featured = _appleFeaturedItems();
      if (_heroIndex >= featured.length) return;
      final colors =
          _appleHeroColors[_appleHeroPaletteKey(context, featured[_heroIndex])];
      if (colors != null) {
        _updateHomeArtwork(colors.provider, _appleHomeBackground(context));
      }
    });
  }

  Widget _appleDefaultServerHome(BuildContext context) {
    final sectionSignals = [
      _data.sectionListenable(CupertinoMediaSection.featured),
      _data.sectionListenable(CupertinoMediaSection.resume),
      _data.sectionListenable(CupertinoMediaSection.latest),
      _data.sectionListenable(CupertinoMediaSection.libraries),
      _data.summaryListenable,
      _homeSceneRevision,
      widget.preferences,
    ];
    return AppleMaterialTheme(
      child: AnimatedBuilder(
        animation: Listenable.merge(sectionSignals),
        builder: (context, _) {
          final server = _data.server;
          if (server == null) return const SizedBox.shrink();
          final rawLibraries =
              _data.sections[CupertinoMediaSection.libraries]?.data ??
              const <MediaItem>[];
          final libraries = server.arrangeLibraries(
            rawLibraries,
            (library) => library.id,
          );
          return AnimatedBuilder(
            animation: Listenable.merge(
              libraries.map((library) => _data.libraryListenable(library.id)),
            ),
            builder: (context, _) {
              final libraryPages = <String, AsyncSnapshot<MediaItemPage>>{
                for (final library in libraries)
                  library.id: ?_data.libraryPages[library.id],
              };
              final summaryController = _data.summary;
              final summary = summaryController?.data;
              final featured = _appleFeaturedItems();
              final background = _appleHomeBackground(context);
              final activeHero = featured.isEmpty
                  ? null
                  : featured[_heroIndex.clamp(0, featured.length - 1)];
              final heroKey =
                  activeHero == null || !widget.preferences.showFeaturedCarousel
                  ? null
                  : _appleHeroPaletteKey(context, activeHero);
              final heroColors = heroKey == null
                  ? null
                  : _appleHeroColors[heroKey];
              final immersiveHeroBackground =
                  heroKey != null &&
                      AppleHomeCanvas.usesPortraitPhoneLayout(context)
                  ? widget.preferences.cupertinoBackgroundStyle ==
                            CupertinoBackgroundStyle.dynamicColor
                        ? background
                        : homeImmersiveHeroColor(heroColors?.lower)
                  : null;
              _scheduleDefaultArtworkSync(heroKey, heroColors, background);
              return AppleHomeScene(
                server: server,
                sources: widget.session.servers,
                featured: featured,
                showFeaturedCarousel: widget.preferences.showFeaturedCarousel,
                resume:
                    _data.sections[CupertinoMediaSection.resume]?.data ??
                    const <MediaItem>[],
                latest:
                    _data.sections[CupertinoMediaSection.latest]?.data ??
                    const <MediaItem>[],
                libraries: libraries,
                libraryPages: libraryPages,
                refreshFailures: _data.refreshErrors.keys.toSet(),
                libraryRefreshFailures: _data.libraryRefreshErrors.keys.toSet(),
                showStatistics: widget.preferences.showServerStatistics,
                statistics: summary == null
                    ? const []
                    : [
                        ('电影', summary.movies),
                        ('剧集', summary.series),
                        ('集数', summary.episodes),
                      ],
                statisticsLoading:
                    summary == null &&
                    (summaryController == null || summaryController.isLoading),
                statisticsFailed:
                    summaryController?.error != null && summary == null,
                featuredState:
                    _data.sections[CupertinoMediaSection.featured] ??
                    const AsyncSnapshot<List<MediaItem>>.waiting(),
                resumeState:
                    _data.sections[CupertinoMediaSection.resume] ??
                    const AsyncSnapshot<List<MediaItem>>.waiting(),
                latestState:
                    _data.sections[CupertinoMediaSection.latest] ??
                    const AsyncSnapshot<List<MediaItem>>.waiting(),
                librariesState:
                    _data.sections[CupertinoMediaSection.libraries] ??
                    const AsyncSnapshot<List<MediaItem>>.waiting(),
                scrollController: _homeScrollController,
                heroController: _heroController,
                activeHeroIndex: _heroIndex,
                backgroundColor: background,
                immersiveHeroBackground: immersiveHeroBackground,
                artworkBackground:
                    widget.preferences.showFeaturedCarousel &&
                        widget.preferences.cupertinoBackgroundStyle ==
                            CupertinoBackgroundStyle.artwork
                    ? heroColors?.provider
                    : null,
                statusBarBackground: widget.preferences.showFeaturedCarousel
                    ? immersiveHeroBackground ?? heroColors?.upper ?? background
                    : background,
                onOpen: _open,
                onOpenLibrary: (library) =>
                    _openLibraryPage(context, server, library),
                onHeroImageProvider: (item, request, provider) => unawaited(
                  _extractAppleHeroEdgeColor(context, item, request, provider),
                ),
                onHeroPageChanged: _onAppleHeroPageChanged,
                onSelectSource: (source) =>
                    unawaited(_selectAppleHomeSource(source)),
                onManageHome: () => unawaited(_showPageManager()),
                phoneSourceControl: AppleHomeCanvas.usesPhoneLayout(context)
                    ? _sourcePill(context)
                    : null,
                onRefresh: _data.refresh,
                onRetrySection: (section) => unawaited(_data.load(section)),
                onRetryLibrary: (library) =>
                    unawaited(_data.reloadLibrary(library)),
                onRetryStatistics: () {
                  final summary = _data.summary;
                  if (summary != null) unawaited(summary.refresh());
                },
              );
            },
          );
        },
      ),
    );
  }

  Widget _home(BuildContext context) {
    if (widget.session.isLoading) {
      return const AppleMaterialTheme(child: AppleHomeLoadingScene());
    }
    final customPage = _activeCustomPage;
    if (customPage != null) return _customHome(context, customPage);
    if (widget.session.servers.isEmpty) {
      return CupertinoPublicHome(
        preferences: widget.preferences,
        session: widget.session,
        onAdd: widget.onAdd,
        onLocal: widget.onLocal,
        scrollController: _homeScrollController,
        sourceControl: _sourcePill(context),
      );
    }
    if (_data.server == null) {
      return AppleMaterialTheme(
        child: AppleHomeUnselectedSourceScene(
          onOpenSources: () => _selectTab(2),
        ),
      );
    }
    final sourcePage = _activeSourcePage;
    if (sourcePage != null) {
      return _customHome(context, sourcePage, sourcePage: true);
    }
    return _appleDefaultServerHome(context);
  }

  Widget _customHome(
    BuildContext context,
    CupertinoHomePageConfiguration page, {
    bool sourcePage = false,
  }) => CupertinoCustomHomePage(
    scrollController: _homeScrollController,
    page: page,
    session: widget.session,
    tmdbToken: widget.preferences.tmdbReadAccessToken,
    preferences: widget.preferences,
    defaultServerId: _data.server?.id,
    sourcePage: sourcePage,
    sourceFooter: sourcePage ? _homeFooter(context) : null,
    sourceControl: _sourcePill(context),
    onOpen: (server, item) => _openFor(server, item),
    onOpenLibrary: (server, library) =>
        _libraryOpener(context, server)(library),
  );

  Widget _homeFooter(BuildContext context) => AnimatedBuilder(
    animation: _data.summaryListenable,
    builder: (context, _) => _homeFooterContent(context),
  );

  Widget _homeFooterContent(BuildContext context) {
    final summary = _data.summary;
    final counts = summary?.data;
    return Column(
      children: [
        if (widget.preferences.showServerStatistics) ...[
          if (counts != null)
            Row(
              children: [
                for (final entry in [
                  ('电影', counts.movies),
                  ('剧集', counts.series),
                  ('集数', counts.episodes),
                ])
                  Expanded(
                    child: Column(
                      children: [
                        Text(
                          context.l10n.text(entry.$1),
                          style: CoveCupertinoTypography.metadata(context),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '${entry.$2}',
                          style: CoveTextStyle.title3
                              .of(context, emphasized: true)
                              .copyWith(
                                color: CoveCupertinoColors.primaryText(context),
                                fontFeatures: const [FontFeature.tabularFigures()],
                              ),
                        ),
                      ],
                    ),
                  ),
              ],
            )
          else if (summary?.isLoading == true)
            const SizedBox.square(
              dimension: 18,
              child: material.CircularProgressIndicator.adaptive(
                strokeWidth: 2,
              ),
            )
          else
            AppleHomeStatus(
              message: '暂时无法读取媒体库统计',
              onRetry: summary == null
                  ? null
                  : () => unawaited(summary.refresh()),
            ),
          const SizedBox(height: 56),
        ],
        material.TextButton.icon(
          onPressed: _showPageManager,
          icon: const Icon(material.Icons.edit_outlined, size: 18),
          label: Text(context.l10n.text('编辑页面')),
        ),
      ],
    );
  }
}

void _openLibraryPage(BuildContext context, Server server, MediaItem library) {
  Navigator.of(context).pushNamed(
    AppRoutes.library,
    arguments: ServerLibraryArguments(server: server, library: library),
  );
}

ValueChanged<MediaItem> _libraryOpener(BuildContext context, Server server) =>
    (library) => _openLibraryPage(context, server, library);
