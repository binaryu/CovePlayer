import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../../app/cove_cupertino_design.dart';
import '../../app/cove_design_system.dart';
import '../../app/cove_interactive.dart';
import '../../app/cove_localizations.dart';
import '../../app/cove_feedback.dart';
import '../../app/cove_modal.dart';
import '../../app/platform_interactions.dart';
import '../../core/cache/cove_image_cache_manager.dart';
import '../../ui/cove_cupertino_switch.dart';
import 'emby_domain_routes_repository.dart';
import 'server.dart';
import 'server_icon_cache.dart';
import 'session_controller.dart';

class ServerRoutesPage extends StatefulWidget {
  const ServerRoutesPage({
    super.key,
    required this.server,
    required this.sessionController,
    this.repository,
    this.dialog = false,
    this.sheet = false,
    this.draftMode = false,
  });

  final Server server;
  final SessionController sessionController;
  final EmbyDomainRoutesRepository? repository;
  final bool dialog;
  final bool sheet;
  final bool draftMode;

  @override
  State<ServerRoutesPage> createState() => _ServerRoutesPageState();
}

class _ServerRoutesPageState extends State<ServerRoutesPage> {
  late final EmbyDomainRoutesRepository _repository;
  late final bool _ownsRepository;
  late Future<List<EmbyDomainRoute>> _routes;
  late List<EmbyDomainRoute> _discoveredRoutes;
  late Server _server;
  late List<ServerRoutePreference> _manualRoutes;
  late List<String> _routeOrder;
  late List<String> _verifiedRouteUrls;
  late List<String> _hiddenRouteUrls;
  final _probes = <String, EmbyRouteProbe>{};
  final _testingUrls = <String>{};
  var _discovering = false;
  var _discoveryGeneration = 0;
  String? _changingUrl;

  @override
  void initState() {
    super.initState();
    _repository = widget.repository ?? EmbyDomainRoutesRepository();
    _ownsRepository = widget.repository == null;
    _server = widget.server;
    _manualRoutes = List.of(_server.manualRoutes);
    _routeOrder = List.of(_server.routeOrder);
    _verifiedRouteUrls = List.of(_server.verifiedRouteUrls);
    _hiddenRouteUrls = List.of(_server.hiddenRouteUrls);
    _discoveredRoutes = _repository.cachedRoutes(_server);
    _discovering = !_repository.hasCachedRoutes(_server);
    _routes = _discoverRoutes(_server);
  }

  @override
  void dispose() {
    if (_ownsRepository) _repository.dispose();
    super.dispose();
  }

  Future<List<EmbyDomainRoute>> _discoverRoutes(Server server) async {
    final generation = ++_discoveryGeneration;
    final routes = await _repository.fetch(server);
    if (mounted && generation == _discoveryGeneration) {
      setState(() {
        _discoveredRoutes = routes;
        _discovering = false;
      });
    }
    return routes;
  }

  Future<void> _addManualRoute() async {
    final route = await _showManualRouteEditor();
    if (!mounted || route == null) return;
    setState(() {
      _manualRoutes.removeWhere((item) => _sameRoute(item.url, route.url));
      _manualRoutes.add(
        ServerRoutePreference(name: route.name, url: route.url),
      );
      _hiddenRouteUrls.removeWhere((url) => _sameRoute(url, route.url));
      _routeOrder.removeWhere((url) => _sameRoute(url, route.url));
      _routeOrder.add(route.url);
    });
    await _persistRoutePreferences();
    await _test(route);
  }

  Future<EmbyDomainRoute?> _showManualRouteEditor({EmbyDomainRoute? initial}) {
    if (widget.sheet) {
      return showCoveAdaptiveSheet<EmbyDomainRoute>(
        context,
        builder: (_) => _ManualRouteDialog(
          server: _server,
          initial: initial,
          cupertinoSheet: true,
        ),
      );
    }
    return showCoveDialog<EmbyDomainRoute>(
      context,
      builder: (_) => _ManualRouteDialog(server: _server, initial: initial),
    );
  }

  Future<void> _test(EmbyDomainRoute route) async {
    if (_testingUrls.contains(route.url)) return;
    setState(() => _testingUrls.add(route.url));
    final probe = await _repository.probe(_server, route);
    if (!mounted) return;
    setState(() {
      _testingUrls.remove(route.url);
      _probes[route.url] = probe;
      _verifiedRouteUrls.removeWhere((url) => _sameRoute(url, route.url));
      if (probe.isVerified) _verifiedRouteUrls.add(route.url);
    });
    await _persistRoutePreferences();
  }

  Future<void> _select(EmbyDomainRoute route) async {
    if (widget.draftMode) {
      final updated = _server.copyWith(url: route.url, routeName: route.name);
      if (mounted) Navigator.of(context).pop(updated);
      return;
    }
    if (_sameRoute(route.url, _server.url) || _changingUrl != null) {
      return;
    }
    setState(() => _changingUrl = route.url);
    final verified = await _repository.canActivate(_server, route);
    if (!mounted) return;
    if (!verified) {
      setState(() => _changingUrl = null);
      showCoveFeedback(
        context,
        context.l10n.text(
          '\u65e0\u6cd5\u9a8c\u8bc1\u8be5\u670d\u52a1\u5668\u7ebf\u8def',
        ),
        severity: CoveFeedbackSeverity.error,
      );
      return;
    }

    try {
      final updated = await widget.sessionController.updateServerRoute(
        _server,
        url: route.url,
        routeName: route.name,
      );
      if (mounted) Navigator.of(context).pop(updated);
    } on Object {
      if (!mounted) return;
      setState(() => _changingUrl = null);
      showCoveFeedback(
        context,
        context.l10n.text(
          '\u65e0\u6cd5\u5207\u6362\u670d\u52a1\u5668\u7ebf\u8def',
        ),
        severity: CoveFeedbackSeverity.error,
      );
    }
  }

  Future<void> _testAll(List<EmbyDomainRoute> routes) async {
    if (_changingUrl != null || routes.isEmpty) return;
    await Future.wait(routes.map(_test));
  }

  Future<void> _editRoute(EmbyDomainRoute route) async {
    final updated = await _showManualRouteEditor(initial: route);
    if (!mounted || updated == null) return;
    final selected = _sameRoute(route.url, _server.url);
    final origin = _isOrigin(route);
    setState(() {
      _manualRoutes.removeWhere((item) => _sameRoute(item.url, route.url));
      _verifiedRouteUrls.removeWhere((url) => _sameRoute(url, route.url));
      _hiddenRouteUrls.add(route.url);
      _hiddenRouteUrls.removeWhere((url) => _sameRoute(url, updated.url));
      _manualRoutes.removeWhere((item) => _sameRoute(item.url, updated.url));
      _manualRoutes.add(
        ServerRoutePreference(name: updated.name, url: updated.url),
      );
      final index = _routeOrder.indexWhere((url) => _sameRoute(url, route.url));
      _routeOrder.removeWhere((url) => _sameRoute(url, route.url));
      if (index < 0 || index >= _routeOrder.length) {
        _routeOrder.add(updated.url);
      } else {
        _routeOrder.insert(index, updated.url);
      }
    });
    await _persistRoutePreferences();
    if (selected || origin) {
      final nextServer = await widget.sessionController.updateServerRoute(
        _server,
        url: updated.url,
        originUrl: origin ? updated.url : null,
        routeName: updated.name,
      );
      if (!mounted) return;
      setState(() {
        _server = nextServer;
        _discoveredRoutes = _repository.cachedRoutes(nextServer);
        _discovering = !_repository.hasCachedRoutes(nextServer);
        _routes = _discoverRoutes(nextServer);
      });
    }
    await _test(updated);
  }

  Future<void> _deleteRoute(EmbyDomainRoute route) async {
    if (_isOrigin(route) || _sameRoute(route.url, _server.url)) return;
    setState(() {
      final wasManual = _manualRoutes.any(
        (item) => _sameRoute(item.url, route.url),
      );
      _manualRoutes.removeWhere((item) => _sameRoute(item.url, route.url));
      _verifiedRouteUrls.removeWhere((url) => _sameRoute(url, route.url));
      if (!wasManual) _hiddenRouteUrls.add(route.url);
      _routeOrder.removeWhere((url) => _sameRoute(url, route.url));
      _probes.remove(route.url);
    });
    await _persistRoutePreferences();
  }

  Future<void> _persistRoutePreferences() async {
    if (widget.draftMode) {
      if (mounted) {
        setState(() {
          _server = _server.copyWith(
            routeOrder: _routeOrder,
            manualRoutes: _manualRoutes,
            verifiedRouteUrls: _verifiedRouteUrls,
            hiddenRouteUrls: _hiddenRouteUrls,
          );
        });
      }
      return;
    }
    final updated = await widget.sessionController.updateRoutePreferences(
      _server,
      routeOrder: _routeOrder,
      manualRoutes: _manualRoutes,
      verifiedRouteUrls: _verifiedRouteUrls,
      hiddenRouteUrls: _hiddenRouteUrls,
    );
    if (mounted) setState(() => _server = updated);
  }

  @override
  Widget build(BuildContext context) {
    final body = FutureBuilder<List<EmbyDomainRoute>>(
      future: _routes,
      initialData: _discoveredRoutes,
      builder: (context, snapshot) {
        final routes = _visibleRoutes(snapshot.data ?? const []);
        final list = ReorderableListView.builder(
          padding: widget.sheet
              ? const EdgeInsets.only(bottom: 16)
              : EdgeInsets.fromLTRB(
                  widget.dialog && isWindowsDesktop ? 0 : 12,
                  12,
                  widget.dialog && isWindowsDesktop ? 0 : 12,
                  widget.dialog && isWindowsDesktop ? 12 : 96,
                ),
          itemCount: routes.length,
          onReorderItem: (oldIndex, newIndex) async {
            final reordered = [...routes];
            final moved = reordered.removeAt(oldIndex);
            reordered.insert(newIndex, moved);
            setState(
              () => _routeOrder = [for (final route in reordered) route.url],
            );
            await _persistRoutePreferences();
          },
          itemBuilder: (context, index) {
            final route = routes[index];
            final selected = _sameRoute(route.url, _server.url);
            final changing = route.url == _changingUrl;
            if (widget.sheet) {
              return _cupertinoRouteTile(
                route,
                index: index,
                selected: selected,
                changing: changing,
              );
            }
            if (widget.dialog && isWindowsDesktop) {
              return _windowsRouteTile(
                route,
                index: index,
                selected: selected,
                changing: changing,
              );
            }
            return CoveInteractiveSurface(
              key: ValueKey(route.url),
              autofocus: selected,
              onTap: changing ? null : () => _select(route),
              semanticLabel: '${route.name}, ${route.url}',
              child: CoveCard(
                padding: EdgeInsets.zero,
                child: ListTile(
                  minTileHeight: 64,
                  enabled: !changing,
                  leading: Radio<String>(value: route.url),
                  title: Text(route.name),
                  subtitle: _RouteProbeLabel(
                    url: route.url,
                    testing: _testingUrls.contains(route.url),
                    probe: _probes[route.url],
                  ),
                  trailing: changing
                      ? const SizedBox(
                          width: 24,
                          height: 24,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : CoveMenuButton(
                          cupertinoPressToOpen: true,
                          actions: [
                            CoveMenuAction(
                              onPressed: () => _editRoute(route),
                              label: context.l10n.text('\u7f16\u8f91'),
                            ),
                            if (!selected && !_isOrigin(route))
                              CoveMenuAction(
                                onPressed: () => _deleteRoute(route),
                                label: context.l10n.text('\u5220\u9664'),
                                destructive: true,
                              ),
                          ],
                          builder: (context, onPressed, isOpen) =>
                              CoveIconButton(
                                onPressed: onPressed,
                                icon: const Icon(Icons.more_vert),
                                tooltip: context.l10n.text(
                                  '\u66f4\u591a\u9009\u9879',
                                ),
                              ),
                        ),
                ),
              ),
            );
          },
        );
        if (widget.sheet || widget.dialog && isWindowsDesktop) return list;
        return RadioGroup<String>(
          groupValue: _server.url,
          onChanged: (url) {
            if (url == null) return;
            final matches = routes.where((item) => _sameRoute(item.url, url));
            if (matches.isNotEmpty) _select(matches.first);
          },
          child: list,
        );
      },
    );
    Future<void> testAll() => _testAll(_visibleRoutes(_discoveredRoutes));

    if (widget.sheet) {
      return _buildCupertinoSheet(body: body, onTestAll: testAll);
    }

    if (widget.dialog && isWindowsDesktop) {
      final height = (MediaQuery.sizeOf(context).height - 190)
          .clamp(320.0, 520.0)
          .toDouble();
      return CoveDialog(
        constraints: const BoxConstraints(maxWidth: 700, maxHeight: 700),
        title: Text(context.l10n.text('\u670d\u52a1\u5668\u7ebf\u8def')),
        content: SizedBox(
          width: 640,
          height: height,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          context.l10n.text('\u5f53\u524d\u7ebf\u8def'),
                          style: Theme.of(context).textTheme.labelMedium,
                        ),
                        const SizedBox(height: 2),
                        Text(
                          _server.routeName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                      ],
                    ),
                  ),
                  CoveButton(
                    tone: CoveButtonTone.outlined,
                    onPressed: _changingUrl == null ? testAll : null,
                    icon: const Icon(Icons.network_ping_rounded, size: 18),
                    child: Text(context.l10n.text('\u6d4b\u8bd5\u5168\u90e8')),
                  ),
                  const SizedBox(width: 8),
                  CoveButton(
                    tone: CoveButtonTone.filled,
                    onPressed: _changingUrl == null ? _addManualRoute : null,
                    icon: const Icon(Icons.add_rounded, size: 18),
                    child: Text(context.l10n.text('\u6dfb\u52a0\u7ebf\u8def')),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              const Divider(height: 1),
              Expanded(child: body),
            ],
          ),
        ),
        actions: [
          CoveDialogAction(
            label: context.l10n.text('\u5173\u95ed'),
            onPressed: () => Navigator.pop(context),
          ),
        ],
      );
    }
    return CovePageScaffold(
      title: context.l10n.text('\u670d\u52a1\u5668\u7ebf\u8def'),
      actions: [
        CoveIconButton(
          onPressed: _changingUrl == null ? testAll : null,
          icon: const Icon(Icons.network_ping_rounded),
          tooltip: context.l10n.text('\u6d4b\u8bd5\u5168\u90e8\u7ebf\u8def'),
        ),
        const SizedBox(width: 8),
      ],
      onPrimaryAction: _changingUrl == null ? _addManualRoute : null,
      primaryActionTooltip: context.l10n.text(
        '\u624b\u52a8\u6dfb\u52a0\u7ebf\u8def',
      ),
      body: body,
    );
  }

  Widget _buildCupertinoSheet({
    required Widget body,
    required Future<void> Function() onTestAll,
  }) {
    final testing = _testingUrls.isNotEmpty;
    final height = (MediaQuery.sizeOf(context).height * .78)
        .clamp(480.0, 720.0)
        .toDouble();
    return DefaultTextStyle(
      style: CupertinoTheme.of(context).textTheme.textStyle
          .copyWith(decoration: TextDecoration.none),
      child: SizedBox(
        height: height,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                CoveCupertinoTokens.pageHorizontalInset,
                14,
                12,
                12,
              ),
              child: Row(
                children: [
                  _serverAvatar(CoveCupertinoTokens.controlSize),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _server.displayName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: CoveCupertinoTypography.sectionTitle(context),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          context.l10n.text('线路管理'),
                          style: CoveCupertinoTypography.status(context),
                        ),
                      ],
                    ),
                  ),
                  if (_discovering) ...[
                    const CupertinoActivityIndicator(radius: 9),
                    const SizedBox(width: 6),
                    Text(
                      context.l10n.text('发现线路中'),
                      style: CoveCupertinoTypography.metadata(context),
                    ),
                    const SizedBox(width: 8),
                  ] else if (testing) ...[
                    const CupertinoActivityIndicator(radius: 9),
                    const SizedBox(width: 8),
                  ],
                  Semantics(
                    button: true,
                    label: context.l10n.text('关闭'),
                    child: CupertinoButton(
                      minimumSize: const Size.square(
                        CoveCupertinoTokens.controlSize,
                      ),
                      padding: EdgeInsets.zero,
                      color: CoveCupertinoColors.groupedSurface(context),
                      borderRadius: BorderRadius.circular(
                        CoveCupertinoTokens.floatingControlRadius,
                      ),
                      onPressed: () => Navigator.of(context).pop(_server),
                      child: Icon(
                        CupertinoIcons.xmark,
                        size: CoveCupertinoTokens.controlIconSize,
                        color: CupertinoColors.secondaryLabel.resolveFrom(
                          context,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: CoveCupertinoTokens.pageHorizontalInset,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  CoveCupertinoGroupedSurface(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: CoveCupertinoTokens.groupContentInset,
                        vertical: 8,
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              context.l10n.text('自动故障转移'),
                              style: CoveCupertinoTypography.body(context),
                            ),
                          ),
                          if (CoveCupertinoLayout.usesAndroidStyle(context))
                            CoveCupertinoSwitch(
                              value: true,
                              onChanged: null,
                              label: context.l10n.text('自动故障转移'),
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
                  const SizedBox(height: 10),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      CupertinoButton(
                        minimumSize: const Size(0, 38),
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        color: CoveCupertinoColors.groupedSurface(context),
                        foregroundColor: CupertinoColors.label.resolveFrom(
                          context,
                        ),
                        borderRadius: BorderRadius.circular(
                          CoveCupertinoTokens.formFieldRadius,
                        ),
                        onPressed:
                            _changingUrl == null && !testing && !_discovering
                            ? onTestAll
                            : null,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (testing)
                              const CupertinoActivityIndicator(radius: 8)
                            else
                              const Icon(CupertinoIcons.speedometer, size: 18),
                            const SizedBox(width: 6),
                            Text(context.l10n.text(testing ? '测速中' : '测速')),
                          ],
                        ),
                      ),
                      CupertinoButton(
                        minimumSize: const Size(0, 38),
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        color: CoveCupertinoColors.groupedSurface(context),
                        foregroundColor: CupertinoColors.label.resolveFrom(
                          context,
                        ),
                        borderRadius: BorderRadius.circular(
                          CoveCupertinoTokens.formFieldRadius,
                        ),
                        onPressed: _changingUrl == null && !testing
                            ? _addManualRoute
                            : null,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(CupertinoIcons.add, size: 18),
                            const SizedBox(width: 6),
                            Text(context.l10n.text('添加线路')),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                ],
              ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: CoveCupertinoTokens.pageHorizontalInset,
                ),
                child: body,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _serverAvatar(double size) =>
      _CupertinoServerAvatar(server: _server, size: size);

  Widget _cupertinoRouteTile(
    EmbyDomainRoute route, {
    required int index,
    required bool selected,
    required bool changing,
  }) {
    final testing = _testingUrls.contains(route.url);
    final probe = _probes[route.url];
    final androidStyle = CoveCupertinoLayout.usesAndroidStyle(context);
    final scheme = Theme.of(context).colorScheme;
    return Builder(
      key: ValueKey(route.url),
      builder: (anchorContext) => Semantics(
        button: true,
        label: '${route.name}, ${route.url}',
        onLongPress: () =>
            _showCupertinoRouteActions(route, selected, anchorContext),
        child: GestureDetector(
          onLongPress: () =>
              _showCupertinoRouteActions(route, selected, anchorContext),
          child: Container(
            margin: const EdgeInsets.only(bottom: 8),
            decoration: BoxDecoration(
              color: CupertinoColors.secondarySystemGroupedBackground
                  .resolveFrom(context),
              borderRadius: BorderRadius.circular(
                CoveCupertinoTokens.groupRadius,
              ),
            ),
            child: CupertinoButton(
              padding: const EdgeInsets.fromLTRB(8, 9, 8, 9),
              borderRadius: BorderRadius.circular(
                CoveCupertinoTokens.groupRadius,
              ),
              onPressed: changing ? null : () => _select(route),
              child: Row(
                children: [
                  ReorderableDragStartListener(
                    index: index,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 3),
                      child: Icon(
                        CupertinoIcons.ellipsis_vertical,
                        size: 18,
                        color: CupertinoColors.tertiaryLabel.resolveFrom(
                          context,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Container(
                    width: 28,
                    height: 28,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: selected
                          ? androidStyle
                                ? scheme.primary
                                : CupertinoColors.systemGreen.resolveFrom(context)
                          : CupertinoColors.systemGrey6.resolveFrom(context),
                    ),
                    child: selected
                        ? Icon(
                            CupertinoIcons.check_mark,
                            size: 17,
                            color: androidStyle
                                ? scheme.onPrimary
                                : CupertinoColors.white,
                          )
                        : Center(
                            child: Container(
                              width: 6,
                              height: 6,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: CupertinoColors.systemGrey.resolveFrom(
                                  context,
                                ),
                              ),
                            ),
                          ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          route.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: CoveCupertinoTypography.body(context),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${context.l10n.text('直连')} · ${route.url}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: CoveCupertinoTypography.metadata(context),
                        ),
                      ],
                    ),
                  ),
                  if (changing)
                    const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 10),
                      child: CupertinoActivityIndicator(radius: 9),
                    )
                  else ...[
                    if (!testing && probe != null) ...[
                      Text(
                        probe.isVerified
                            ? '${probe.duration.inMilliseconds} ms'
                            : context.l10n.text('连接失败'),
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: probe.isVerified
                              ? CupertinoColors.systemGreen.resolveFrom(context)
                              : CupertinoColors.systemRed.resolveFrom(context),
                        ),
                      ),
                      const SizedBox(width: 6),
                    ],
                    CupertinoButton(
                      minimumSize: const Size.square(36),
                      padding: EdgeInsets.zero,
                      color: CupertinoColors.systemGrey6.resolveFrom(context),
                      borderRadius: BorderRadius.circular(18),
                      onPressed: testing ? null : () => _test(route),
                      child: testing
                          ? const CupertinoActivityIndicator(radius: 8)
                          : const Icon(CupertinoIcons.speedometer, size: 18),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _showCupertinoRouteActions(
    EmbyDomainRoute route,
    bool selected,
    BuildContext anchorContext,
  ) async {
    final action = await showCoveCupertinoAnchoredMenu<String>(
      context,
      anchorContext: anchorContext,
      barrierLabel: context.l10n.text('关闭线路操作'),
      items: [
        const CoveCupertinoAnchoredMenuItem(
          value: 'edit',
          icon: CupertinoIcons.pencil,
          label: '编辑线路',
        ),
        if (!selected && !_isOrigin(route))
          const CoveCupertinoAnchoredMenuItem(
            value: 'delete',
            icon: CupertinoIcons.trash,
            label: '删除线路',
            destructive: true,
          ),
      ],
    );
    if (!mounted) return;
    if (action == 'edit') await _editRoute(route);
    if (action == 'delete') await _deleteRoute(route);
  }

  Widget _windowsRouteTile(
    EmbyDomainRoute route, {
    required int index,
    required bool selected,
    required bool changing,
  }) => Padding(
    key: ValueKey(route.url),
    padding: const EdgeInsets.only(bottom: 4),
    child: CoveCard(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      child: Row(
        children: [
          Icon(
            selected ? Icons.check_circle_rounded : Icons.route_outlined,
            size: 20,
            color: selected ? Theme.of(context).colorScheme.primary : null,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        route.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.titleSmall,
                      ),
                    ),
                    if (selected) ...[
                      const SizedBox(width: 8),
                      Text(
                        context.l10n.text('\u5f53\u524d\u7ebf\u8def'),
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          color: Theme.of(context).colorScheme.primary,
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 2),
                _RouteProbeLabel(
                  url: route.url,
                  testing: _testingUrls.contains(route.url),
                  probe: _probes[route.url],
                ),
              ],
            ),
          ),
          if (changing)
            const SizedBox.square(
              dimension: 20,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          else if (!selected)
            CoveButton(
              tone: CoveButtonTone.outlined,
              onPressed: () => _select(route),
              child: Text(context.l10n.text('\u5207\u6362')),
            ),
          const SizedBox(width: 6),
          CoveMenuButton(
            actions: [
              CoveMenuAction(
                onPressed: () => _editRoute(route),
                label: context.l10n.text('\u7f16\u8f91'),
                icon: Icons.edit_outlined,
              ),
              if (!selected && !_isOrigin(route))
                CoveMenuAction(
                  onPressed: () => _deleteRoute(route),
                  label: context.l10n.text('\u5220\u9664'),
                  icon: Icons.delete_outline_rounded,
                  destructive: true,
                ),
            ],
            builder: (context, onPressed, isOpen) => CoveIconButton(
              onPressed: onPressed,
              icon: const Icon(Icons.more_vert_rounded, size: 18),
              tooltip: context.l10n.text('\u66f4\u591a\u9009\u9879'),
            ),
          ),
          ReorderableDragStartListener(
            index: index,
            child: const Padding(
              padding: EdgeInsets.only(left: 4),
              child: Icon(Icons.drag_indicator_rounded, size: 18),
            ),
          ),
        ],
      ),
    ),
  );

  List<EmbyDomainRoute> _visibleRoutes(List<EmbyDomainRoute> extensionRoutes) {
    final routes = <EmbyDomainRoute>[
      EmbyDomainRoute(
        name: context.l10n.text('\u4e3b\u7ebf\u8def'),
        url: _server.originUrl,
      ),
      for (final route in extensionRoutes)
        if (!_sameRoute(route.url, _server.originUrl) &&
            !_hiddenRouteUrls.any((url) => _sameRoute(url, route.url)))
          route,
      for (final route in _manualRoutes)
        if (!_sameRoute(route.url, _server.originUrl) &&
            !_hiddenRouteUrls.any((url) => _sameRoute(url, route.url)) &&
            !extensionRoutes.any((item) => _sameRoute(item.url, route.url)))
          EmbyDomainRoute(name: route.name, url: route.url),
    ];
    final order = <String, int>{
      for (var index = 0; index < _routeOrder.length; index++)
        _routeKey(_routeOrder[index]): index,
    };
    routes.sort((left, right) {
      final leftIndex = order[_routeKey(left.url)] ?? routes.length;
      final rightIndex = order[_routeKey(right.url)] ?? routes.length;
      return leftIndex == rightIndex ? 0 : leftIndex.compareTo(rightIndex);
    });
    return routes;
  }

  bool _isOrigin(EmbyDomainRoute route) =>
      _sameRoute(route.url, _server.originUrl);

  String _routeKey(String value) =>
      EmbyDomainRoutesRepository.normalizeRouteUrl(value) ?? value;

  bool _sameRoute(String first, String second) =>
      EmbyDomainRoutesRepository.normalizeRouteUrl(first) ==
      EmbyDomainRoutesRepository.normalizeRouteUrl(second);
}

class _CupertinoServerAvatar extends StatelessWidget {
  const _CupertinoServerAvatar({required this.server, required this.size});

  final Server server;
  final double size;

  @override
  Widget build(BuildContext context) {
    final icon = server.icon?.trim();
    final fallback = Padding(
      padding: EdgeInsets.all(size * .18),
      child: Image.asset(
        server.kind == ServerKind.emby
            ? 'assets/images/servers/emby.png'
            : 'assets/images/servers/jellyfin.png',
        fit: BoxFit.contain,
      ),
    );
    return ClipOval(
      child: ColoredBox(
        color: CupertinoColors.systemGrey5.resolveFrom(context),
        child: SizedBox.square(
          dimension: size,
          child: icon == null || icon.isEmpty
              ? fallback
              : icon.startsWith('asset:')
              ? Image.asset(
                  icon.substring('asset:'.length),
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) => fallback,
                )
              : CachedNetworkImage(
                  imageUrl: icon,
                  httpHeaders: ServerIconCache.headersFor(server, icon),
                  cacheKey: ServerIconCache.keyFor(icon),
                  cacheManager: CoveImageCacheManager.instance,
                  fit: BoxFit.cover,
                  placeholder: (_, _) => fallback,
                  errorWidget: (_, _, _) => fallback,
                ),
        ),
      ),
    );
  }
}

class _RouteProbeLabel extends StatelessWidget {
  const _RouteProbeLabel({
    required this.url,
    required this.testing,
    required this.probe,
  });

  final String url;
  final bool testing;
  final EmbyRouteProbe? probe;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    mainAxisSize: MainAxisSize.min,
    children: [
      Text(url, maxLines: 1, overflow: TextOverflow.ellipsis),
      if (testing)
        const Padding(
          padding: EdgeInsets.only(top: 4),
          child: SizedBox(
            width: 14,
            height: 14,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        )
      else if (probe != null)
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Text(
            probe!.isVerified
                ? 'Ping ${probe!.duration.inMilliseconds} ms'
                : context.l10n.text('不可用'),
            style: Theme.of(context).textTheme.labelMedium?.copyWith(
              color: probe!.isVerified
                  ? Colors.green.shade700
                  : Theme.of(context).colorScheme.error,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
    ],
  );
}

class _ManualRouteDialog extends StatefulWidget {
  const _ManualRouteDialog({
    required this.server,
    this.initial,
    this.cupertinoSheet = false,
  });

  final Server server;
  final EmbyDomainRoute? initial;
  final bool cupertinoSheet;

  @override
  State<_ManualRouteDialog> createState() => _ManualRouteDialogState();
}

class _ManualRouteDialogState extends State<_ManualRouteDialog> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _address = TextEditingController();
  final _port = TextEditingController();
  final _path = TextEditingController();
  var _scheme = 'https';

  @override
  void initState() {
    super.initState();
    final initial = widget.initial;
    if (initial == null) {
      final serverUri = Uri.tryParse(widget.server.originUrl);
      _scheme = serverUri?.scheme == 'http' ? 'http' : 'https';
      if (widget.cupertinoSheet) {
        _port.text = _scheme == 'https' ? '443' : '80';
      }
      return;
    }
    final uri = Uri.parse(initial.url);
    _scheme = uri.scheme == 'http' ? 'http' : 'https';
    _name.text = initial.name;
    _address.text = uri.host;
    _port.text = uri.hasPort ? '${uri.port}' : '';
    _path.text = uri.path.replaceFirst(RegExp(r'^/+'), '');
  }

  @override
  void dispose() {
    _name.dispose();
    _address.dispose();
    _port.dispose();
    _path.dispose();
    super.dispose();
  }

  void _submit() {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final route = EmbyDomainRoutesRepository.manualRoute(
      name: _name.text,
      address: widget.cupertinoSheet
          ? '$_scheme://${_address.text.trim()}'
          : _address.text,
      port: _port.text,
      path: _path.text,
    );
    if (route == null) {
      showCoveFeedback(
        context,
        context.l10n.text(
          '\u8bf7\u8f93\u5165\u6709\u6548\u7684\u670d\u52a1\u5668\u5730\u5740',
        ),
        severity: CoveFeedbackSeverity.warning,
      );
      return;
    }
    Navigator.of(context).pop(route);
  }

  @override
  Widget build(BuildContext context) {
    if (widget.cupertinoSheet) return _buildCupertinoSheet(context);
    return CoveDialog(
      title: Text(
        context.l10n.text(
          widget.initial == null
              ? '\u624b\u52a8\u6dfb\u52a0\u7ebf\u8def'
              : '\u7f16\u8f91\u7ebf\u8def',
        ),
      ),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              CoveTextFormField(
                controller: _name,
                label: context.l10n.text('\u7ebf\u8def\u540d\u79f0'),
                validator: (value) => value == null || value.trim().isEmpty
                    ? context.l10n.text(
                        '\u8bf7\u8f93\u5165\u7ebf\u8def\u540d\u79f0',
                      )
                    : null,
              ),
              const SizedBox(height: 14),
              CoveTextFormField(
                controller: _address,
                keyboardType: TextInputType.url,
                autocorrect: false,
                label: context.l10n.text('\u670d\u52a1\u5668\u5730\u5740'),
                placeholder: 'emby.example.com',
                validator: (value) => value == null || value.trim().isEmpty
                    ? context.l10n.text(
                        '\u8bf7\u8f93\u5165\u670d\u52a1\u5668\u5730\u5740',
                      )
                    : null,
              ),
              const SizedBox(height: 14),
              CoveTextFormField(
                controller: _port,
                keyboardType: TextInputType.number,
                label: context.l10n.text('\u7aef\u53e3'),
                placeholder: '443',
                validator: (value) {
                  if (value == null || value.trim().isEmpty) return null;
                  final port = int.tryParse(value.trim());
                  return port == null || port < 1 || port > 65535
                      ? context.l10n.text(
                          '\u8bf7\u8f93\u5165\u6709\u6548\u7aef\u53e3',
                        )
                      : null;
                },
              ),
              const SizedBox(height: 14),
              CoveTextFormField(
                controller: _path,
                autocorrect: false,
                label: context.l10n.text(
                  '\u8def\u5f84\uff08\u53ef\u9009\uff09',
                ),
                placeholder: 'emby',
              ),
            ],
          ),
        ),
      ),
      actions: [
        CoveDialogAction(
          onPressed: () => Navigator.of(context).pop(),
          label: context.l10n.text('\u53d6\u6d88'),
        ),
        CoveDialogAction(
          onPressed: _submit,
          label: context.l10n.text(
            widget.initial == null ? '\u6dfb\u52a0' : '\u4fdd\u5b58',
          ),
          tone: CoveButtonTone.filled,
        ),
      ],
    );
  }

  Widget _buildCupertinoSheet(BuildContext context) {
    // The adaptive sheet already follows the keyboard and constrains its child.
    final height = (MediaQuery.sizeOf(context).height * .78)
        .clamp(0.0, 720.0)
        .toDouble();
    final editing = widget.initial != null;
    void changeScheme(bool value) => setState(() {
      final oldDefault = _scheme == 'https' ? '443' : '80';
      _scheme = value ? 'https' : 'http';
      if (_port.text.isEmpty || _port.text == oldDefault) {
        _port.text = value ? '443' : '80';
      }
    });

    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 640),
      child: SizedBox(
        height: height,
        child: DefaultTextStyle(
          style: CupertinoTheme.of(context).textTheme.textStyle
              .copyWith(decoration: TextDecoration.none),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  CoveCupertinoTokens.pageHorizontalInset,
                  14,
                  12,
                  12,
                ),
                child: Row(
                  children: [
                    _CupertinoServerAvatar(
                      server: widget.server,
                      size: CoveCupertinoTokens.controlSize,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            context.l10n.text(editing ? '编辑线路' : '添加线路'),
                            style: CoveCupertinoTypography.sectionTitle(
                              context,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            widget.server.displayName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: CoveCupertinoTypography.status(context),
                          ),
                        ],
                      ),
                    ),
                    Semantics(
                      button: true,
                      label: context.l10n.text('关闭'),
                      child: CupertinoButton(
                        minimumSize: const Size.square(
                          CoveCupertinoTokens.controlSize,
                        ),
                        padding: EdgeInsets.zero,
                        color: CoveCupertinoColors.groupedSurface(context),
                        borderRadius: BorderRadius.circular(
                          CoveCupertinoTokens.floatingControlRadius,
                        ),
                        onPressed: () => Navigator.of(context).pop(),
                        child: Icon(
                          CupertinoIcons.xmark,
                          size: CoveCupertinoTokens.controlIconSize,
                          color: CupertinoColors.secondaryLabel.resolveFrom(
                            context,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: Form(
                  key: _formKey,
                  child: SingleChildScrollView(
                    physics: const BouncingScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(
                      CoveCupertinoTokens.pageHorizontalInset,
                      4,
                      CoveCupertinoTokens.pageHorizontalInset,
                      CoveCupertinoTokens.pageBottomInset,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        CoveCupertinoFormField(
                          label: context.l10n.text('线路名称'),
                          controller: _name,
                          placeholder: context.l10n.text('输入线路名称'),
                          validator: (value) =>
                              value == null || value.trim().isEmpty
                              ? context.l10n.text('请输入线路名称')
                              : null,
                        ),
                        const SizedBox(
                          height: CoveCupertinoTokens.formFieldSpacing,
                        ),
                        CoveCupertinoFormField(
                          label: context.l10n.text('服务器地址'),
                          controller: _address,
                          keyboardType: TextInputType.url,
                          autocorrect: false,
                          placeholder: 'emby.example.com',
                          validator: (value) =>
                              value == null || value.trim().isEmpty
                              ? context.l10n.text('请输入服务器地址')
                              : null,
                        ),
                        const SizedBox(
                          height: CoveCupertinoTokens.formFieldSpacing,
                        ),
                        CoveCupertinoFormField(
                          label: context.l10n.text('端口'),
                          controller: _port,
                          keyboardType: TextInputType.number,
                          placeholder: _scheme == 'https' ? '443' : '80',
                          validator: (value) {
                            if (value == null || value.trim().isEmpty) {
                              return null;
                            }
                            final port = int.tryParse(value.trim());
                            return port == null || port < 1 || port > 65535
                                ? context.l10n.text('请输入有效端口')
                                : null;
                          },
                        ),
                        const SizedBox(
                          height: CoveCupertinoTokens.formFieldSpacing,
                        ),
                        CoveCupertinoFormField(
                          label: context.l10n.text('路径（可选）'),
                          controller: _path,
                          autocorrect: false,
                          placeholder: 'emby',
                        ),
                        const SizedBox(height: 16),
                        Text(
                          context.l10n.text('配置'),
                          style: CoveCupertinoTypography.metadata(context),
                        ),
                        const SizedBox(height: 7),
                        CoveCupertinoGroupedSurface(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: CoveCupertinoTokens.groupContentInset,
                              vertical: 8,
                            ),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    context.l10n.text('使用 HTTPS'),
                                    style: CoveCupertinoTypography.body(
                                      context,
                                    ),
                                  ),
                                ),
                                if (CoveCupertinoLayout.usesAndroidStyle(context))
                                  CoveCupertinoSwitch(
                                    value: _scheme == 'https',
                                    onChanged: changeScheme,
                                    label: context.l10n.text('使用 HTTPS'),
                                  )
                                else
                                  CupertinoSwitch(
                                    value: _scheme == 'https',
                                    activeTrackColor:
                                        CoveCupertinoColors.controlAccent(
                                          context,
                                        ),
                                    onChanged: changeScheme,
                                  ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 16),
                        CupertinoButton(
                          color: CupertinoColors.label.resolveFrom(context),
                          onPressed: _submit,
                          child: Text(
                            context.l10n.text(editing ? '保存' : '添加'),
                            style: TextStyle(
                              color: CupertinoColors.systemBackground.resolveFrom(
                                context,
                              ),
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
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
}
