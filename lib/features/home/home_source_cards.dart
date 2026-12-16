part of 'home_page.dart';

enum _ServerMenuAction {
  reauthenticate,
  routes,
  icon,
  note,
  folder,
  private,
  password,
  edit,
  delete,
}

enum _WindowsServerMenuAction {
  edit,
  icon,
  configuration,
  statistics,
  routes,
  reauthenticate,
  copyAddress,
  note,
  folder,
  private,
  password,
  moveUp,
  moveDown,
  delete,
}

class _ResourceServerCard extends StatefulWidget {
  const _ResourceServerCard({
    super.key,
    required this.server,
    required this.listLayout,
    required this.showUserName,
    required this.showLastOpened,
    required this.showStatistics,
    required this.reachability,
    required this.onTap,
    required this.onAction,
  });

  final Server server;
  final bool listLayout;
  final bool showUserName;
  final bool showLastOpened;
  final bool showStatistics;
  final bool? reachability;
  final VoidCallback onTap;
  final ValueChanged<_ServerMenuAction> onAction;

  @override
  State<_ResourceServerCard> createState() => _ResourceServerCardState();
}

class _ReorderableServerCard extends StatefulWidget {
  const _ReorderableServerCard({
    super.key,
    required this.server,
    required this.listLayout,
    required this.onReorder,
    required this.onShowMenu,
    required this.onDismissMenu,
    required this.child,
  });

  final Server server;
  final bool listLayout;
  final Future<void> Function(String sourceId, String targetId) onReorder;
  final ValueChanged<Offset?> onShowMenu;
  final VoidCallback onDismissMenu;
  final Widget child;

  @override
  State<_ReorderableServerCard> createState() => _ReorderableServerCardState();
}

class _ReorderableServerCardState extends State<_ReorderableServerCard>
    with SingleTickerProviderStateMixin {
  static const _menuDelay = Duration(milliseconds: 160);
  static const _dragActivationDistance = 8.0;

  late final AnimationController _pressController = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 180),
    reverseDuration: const Duration(milliseconds: 320),
  );
  final ValueNotifier<bool> _dragMovedNotifier = ValueNotifier(false);
  Timer? _menuTimer;
  Offset? _pressPosition;
  var _pointerActive = false;
  var _dragActive = false;
  var _dragMoved = false;
  var _dragDistance = 0.0;
  var _menuPending = false;

  @override
  void dispose() {
    _menuTimer?.cancel();
    _dragMovedNotifier.dispose();
    _pressController.dispose();
    super.dispose();
  }

  void _setPressPosition(Offset position) {
    if (_pressPosition == position) return;
    setState(() => _pressPosition = position);
  }

  void _setPressed(bool value) {
    final reduced =
        !CoveMotion.shouldAnimate(context) ||
        CoveMotionScope.preferenceOf(context) == AppMotionPreference.reduced;
    if (reduced) {
      _pressController.value = value ? 1 : 0;
    } else if (value) {
      _pressController.forward();
    } else {
      _pressController.reverse();
    }
  }

  void _onPointerDown(PointerDownEvent event) {
    _pointerActive = true;
    _setPressPosition(event.localPosition);
    _setPressed(true);
  }

  void _onPointerMove(PointerMoveEvent event) {
    if (_pointerActive) _setPressPosition(event.localPosition);
  }

  void _onPointerEnd(PointerEvent _) {
    _pointerActive = false;
    _setPressed(false);
  }

  double get _pressProgress =>
      _pressController.value.clamp(0.0, 1.0).toDouble();

  Widget _pressedChild() => AnimatedBuilder(
    animation: _pressController,
    builder: (context, child) =>
        Transform.scale(scale: 1 - .012 * _pressProgress, child: child),
    child: widget.child,
  );

  void _onDragStarted() {
    _menuTimer?.cancel();
    _setPressed(true);
    _dragActive = true;
    _dragMoved = false;
    _dragDistance = 0;
    _menuPending = false;
    _dragMovedNotifier.value = false;
    _menuTimer = Timer(_menuDelay, () {
      if (!mounted || !_dragActive || _dragMoved) return;
      // The drag overlay must be removed before MenuAnchor changes the
      // anchored subtree. Opening it while the drag is active can deactivate
      // the same element twice in Flutter's inactive-element list.
      _menuPending = true;
    });
  }

  void _onDragUpdate(DragUpdateDetails details) {
    if (!_dragActive || _dragMoved) return;
    _dragDistance += details.delta.distance;
    if (_dragDistance < _dragActivationDistance) return;
    _menuTimer?.cancel();
    _menuTimer = null;
    _dragMoved = true;
    _menuPending = false;
    _dragMovedNotifier.value = true;
    setState(() {});
    widget.onDismissMenu();
  }

  void _onDragEnd(DraggableDetails _) {
    final showMenu = _menuPending && !_dragMoved;
    _menuTimer?.cancel();
    _menuTimer = null;
    _setPressed(false);
    _dragActive = false;
    _dragMoved = false;
    _dragDistance = 0;
    _menuPending = false;
    _dragMovedNotifier.value = false;
    if (mounted) setState(() {});
    if (showMenu && mounted) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) widget.onShowMenu(_pressPosition);
      });
    }
  }

  Widget _feedback(BuildContext context, double cardWidth) {
    final width = cardWidth.isFinite && cardWidth > 0
        ? cardWidth
        : widget.listLayout
        ? 320.0
        : 220.0;
    final content = SizedBox(
      width: width,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            _ServerAvatar(server: widget.server, size: 36),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    widget.server.displayName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.titleMedium
                        ?.copyWith(fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    widget.server.routeName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.labelMedium,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
    return AnimatedBuilder(
      animation: _pressController,
      builder: (context, child) {
        final surface = Material(
          color: Theme.of(context).colorScheme.surfaceContainerHigh,
          elevation: 4,
          borderRadius: CoveDesign.contentSurfaceBorderRadius,
          child: child!,
        );
        return Transform.scale(
          scale: 1 - .012 * _pressProgress,
          child: Material(
            color: Colors.transparent,
            elevation: 1,
            shadowColor: Colors.black.withValues(alpha: .12),
            borderRadius: CoveDesign.contentSurfaceBorderRadius,
            clipBehavior: Clip.antiAlias,
            child: surface,
          ),
        );
      },
      child: content,
    );
  }

  @override
  Widget build(BuildContext context) => Listener(
    behavior: HitTestBehavior.opaque,
    onPointerDown: _onPointerDown,
    onPointerMove: _onPointerMove,
    onPointerUp: _onPointerEnd,
    onPointerCancel: _onPointerEnd,
    child: LayoutBuilder(
      builder: (context, constraints) => DragTarget<String>(
        onWillAcceptWithDetails: (details) => details.data != widget.server.id,
        onAcceptWithDetails: (details) =>
            unawaited(widget.onReorder(details.data, widget.server.id)),
        builder: (context, candidates, rejected) {
          final isTarget = candidates.isNotEmpty;
          return Stack(
            fit: StackFit.passthrough,
            children: [
              LongPressDraggable<String>(
                data: widget.server.id,
                maxSimultaneousDrags: 1,
                hapticFeedbackOnStart: true,
                onDragStarted: _onDragStarted,
                onDragUpdate: _onDragUpdate,
                onDragEnd: _onDragEnd,
                feedback: ValueListenableBuilder<bool>(
                  valueListenable: _dragMovedNotifier,
                  builder: (context, moved, child) => AnimatedOpacity(
                    opacity: moved ? 1 : 0,
                    duration: const Duration(milliseconds: 140),
                    curve: Curves.easeOut,
                    child: AnimatedScale(
                      scale: moved ? 1 : .94,
                      duration: const Duration(milliseconds: 140),
                      curve: Curves.easeOutCubic,
                      child: child,
                    ),
                  ),
                  child: _feedback(context, constraints.maxWidth),
                ),
                child: ValueListenableBuilder<bool>(
                  valueListenable: _dragMovedNotifier,
                  builder: (context, moved, child) =>
                      Opacity(opacity: moved ? .35 : 1, child: child),
                  child: _pressedChild(),
                ),
              ),
              if (isTarget)
                Positioned.fill(
                  child: IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        border: Border.all(
                          color: Theme.of(context).colorScheme.primary,
                          width: 2,
                        ),
                        borderRadius: BorderRadius.circular(16),
                      ),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    ),
  );
}

class _ResourceServerCardState extends State<_ResourceServerCard> {
  late final MediaServerRepository _repository;
  late ServerLibrarySummaryController _summary;
  Duration? _latency;
  CoveMenuOpener? _openMenu;
  var _menuIsOpen = false;
  var _focused = false;
  var _hovered = false;

  @override
  void initState() {
    super.initState();
    _repository = MediaServerRepository();
    _summary = _summaryFor(widget.server)..load();
  }

  @override
  void didUpdateWidget(covariant _ResourceServerCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_hasChangedConnection(oldWidget.server, widget.server)) return;
    _latency = null;
    _summary.dispose();
    _summary = _summaryFor(widget.server)..load();
  }

  ServerLibrarySummaryController _summaryFor(Server server) =>
      ServerLibrarySummaryController(
        server,
        () => _fetchSummary(server),
        abortableFetch: (abortTrigger) =>
            _fetchSummary(server, abortTrigger: abortTrigger),
      );

  Future<ServerLibrarySummary> _fetchSummary(
    Server server, {
    Future<void>? abortTrigger,
  }) async {
    final stopwatch = Stopwatch()..start();
    try {
      return await _repository.librarySummary(
        server,
        abortTrigger: abortTrigger,
      );
    } finally {
      stopwatch.stop();
      if (mounted && _isCurrentConnection(server)) {
        setState(() => _latency = stopwatch.elapsed);
      }
    }
  }

  bool _isCurrentConnection(Server server) =>
      widget.server.id == server.id &&
      !_hasChangedConnection(server, widget.server);

  bool _hasChangedConnection(Server previous, Server current) =>
      previous.kind != current.kind ||
      previous.url != current.url ||
      previous.token != current.token ||
      previous.userId != current.userId ||
      previous.deviceId != current.deviceId;

  Future<void> refreshSummary() {
    if (mounted) setState(() => _latency = null);
    return _summary.refresh();
  }

  void showMenu([Offset? position]) {
    final openMenu = _openMenu;
    if (openMenu == null || _menuIsOpen) return;
    _menuIsOpen = true;
    openMenu(position: position);
  }

  void dismissMenu() {
    final openMenu = _openMenu;
    if (openMenu == null || !_menuIsOpen) return;
    _menuIsOpen = false;
    openMenu();
  }

  @override
  void dispose() {
    _repository.dispose();
    _summary.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _summary,
    builder: (context, _) {
      final summary = _summary.data;
      final scheme = Theme.of(context).colorScheme;
      return CoveMenuButton(
        focusTrigger: false,
        actions: _serverMenuActions(context, widget.server, widget.onAction),
        minimumWidth: 220,
        builder: (context, openMenu, isOpen) {
          _openMenu = openMenu;
          _menuIsOpen = isOpen;
          final card = AnimatedContainer(
            duration: const Duration(milliseconds: 140),
            curve: Curves.easeOut,
            decoration: BoxDecoration(
              color: _focused
                  ? scheme.primary.withValues(alpha: .08)
                  : (_hovered
                        ? scheme.onSurface.withValues(alpha: .045)
                        : null),
              borderRadius: CoveDesign.contentSurfaceBorderRadius,
            ),
            foregroundDecoration: _focused
                ? BoxDecoration(
                    color: scheme.primary.withValues(alpha: .08),
                    borderRadius: CoveDesign.contentSurfaceBorderRadius,
                  )
                : null,
            child: CoveCard(
              padding: EdgeInsets.zero,
              child: InkWell(
                onTap: widget.onTap,
                // The outer reorder wrapper owns long press and resolves it to
                // either the menu or sorting after movement.
                onLongPress: null,
                onSecondaryTapDown: supportsDesktopPointerInteractions
                    ? (details) => showMenu(details.localPosition)
                    : null,
                onFocusChange: (focused) {
                  if (mounted && _focused != focused) {
                    setState(() => _focused = focused);
                  }
                },
                onHover: (hovered) {
                  if (mounted && _hovered != hovered) {
                    setState(() => _hovered = hovered);
                  }
                },
                borderRadius: CoveDesign.contentSurfaceBorderRadius,
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: widget.listLayout
                      ? _buildListCard(context, summary, scheme)
                      : _buildGridCard(context, summary, scheme),
                ),
              ),
            ),
          );
          return coveTvControl(
            context,
            onActivate: widget.onTap,
            borderRadius: CoveDesign.contentSurfaceBorderRadius,
            child: card,
          );
        },
      );
    },
  );

  Widget _buildGridCard(
    BuildContext context,
    ServerLibrarySummary? summary,
    ColorScheme scheme,
  ) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Row(
        children: [
          Stack(
            clipBehavior: Clip.none,
            children: [
              _ServerAvatar(server: widget.server, size: 36),
              PositionedDirectional(
                end: -2,
                bottom: -2,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: scheme.surfaceContainerHigh,
                    shape: BoxShape.circle,
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(2),
                    child: _serverStatus(summary, scheme),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _serverTitle(context),
                if (widget.showUserName) ...[
                  const SizedBox(height: 3),
                  Text(
                    widget.server.userName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
                if (widget.server.note.trim().isNotEmpty) ...[
                  const SizedBox(height: 3),
                  _serverNote(context),
                ],
              ],
            ),
          ),
        ],
      ),
      const SizedBox(height: 6),
      _footer(context),
      if (widget.showStatistics && summary != null) ...[
        const SizedBox(height: 6),
        _statistics(summary),
      ],
    ],
  );

  Widget _buildListCard(
    BuildContext context,
    ServerLibrarySummary? summary,
    ColorScheme scheme,
  ) => Row(
    children: [
      _ServerAvatar(server: widget.server),
      const SizedBox(width: 14),
      Expanded(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _serverTitle(context),
            if (widget.server.note.trim().isNotEmpty) ...[
              const SizedBox(height: 3),
              _serverNote(context),
            ],
            if (widget.showUserName) ...[
              const SizedBox(height: 3),
              Text(
                widget.server.userName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.labelMedium,
              ),
            ],
            const SizedBox(height: 6),
            _footer(context),
            if (widget.showStatistics && summary != null) ...[
              const SizedBox(height: 6),
              _statistics(summary),
            ],
          ],
        ),
      ),
      _serverStatus(summary, scheme),
      if (widget.listLayout && supportsDesktopPointerInteractions)
        AnimatedOpacity(
          opacity: _hovered || _focused ? 1 : 0,
          duration: const Duration(milliseconds: 140),
          child: _menu(),
        ),
    ],
  );

  Widget _serverTitle(BuildContext context) => Row(
    children: [
      Expanded(
        child: Text(
          widget.server.displayName,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: Theme.of(context).textTheme.titleSmall
              ?.copyWith(fontWeight: FontWeight.w600),
        ),
      ),
      if (widget.server.isPrivate)
        const Padding(
          padding: EdgeInsets.only(left: 6),
          child: Icon(Icons.lock_rounded, size: 16),
        ),
    ],
  );

  Widget _serverNote(BuildContext context) => Text(
    widget.server.note.trim(),
    maxLines: 1,
    overflow: TextOverflow.ellipsis,
    style: Theme.of(context).textTheme.labelMedium
        ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
  );

  Widget _statistics(ServerLibrarySummary? summary) => DefaultTextStyle.merge(
    style: Theme.of(context).textTheme.labelMedium
        ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
    child: Row(
      children: [
        Expanded(
          child: Align(
            alignment: AlignmentDirectional.centerStart,
            child: _CountLabel(
              icon: Icons.movie_outlined,
              value: summary?.movies,
            ),
          ),
        ),
        Expanded(
          child: Align(
            alignment: AlignmentDirectional.centerEnd,
            child: _CountLabel(
              icon: Icons.live_tv_outlined,
              value: summary?.series,
            ),
          ),
        ),
      ],
    ),
  );

  Widget _footer(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final speedStyle = Theme.of(context).textTheme.labelMedium?.copyWith(
      color: _latency == null ? scheme.onSurfaceVariant : scheme.tertiary,
      fontWeight: FontWeight.w600,
    );
    final detailStyle = Theme.of(context).textTheme.labelMedium
        ?.copyWith(color: scheme.onSurfaceVariant);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(_latencyLabel(context), style: speedStyle),
        if (widget.showLastOpened) ...[
          const SizedBox(width: 8),
          Text('·', style: detailStyle),
          const SizedBox(width: 8),
          Text(
            _lastOpenedLabel(context, widget.server.lastOpenedAt),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: detailStyle,
          ),
        ],
      ],
    );
  }

  String _latencyLabel(BuildContext context) {
    final latency = _latency;
    if (latency == null) {
      return (_summary.isLoading || _summary.isRefreshing)
          ? context.l10n.text('测速中')
          : '—';
    }
    final milliseconds = latency.inMilliseconds;
    if (milliseconds < 1000) return '${milliseconds}ms';
    return '${(milliseconds / 1000).toStringAsFixed(1)}s';
  }

  Widget _serverStatus(ServerLibrarySummary? summary, ColorScheme scheme) {
    final isResolved = widget.reachability != null || summary?.isReachable == true;
    final isOffline = widget.reachability == false;
    return Icon(
      isResolved ? Icons.circle : Icons.more_horiz,
      color: isOffline
          ? scheme.error
          : isResolved
          ? Colors.green
          : scheme.onSurfaceVariant,
      size: isResolved ? 12 : 20,
    );
  }

  Widget _menu() => CoveIconButton(
    tooltip: '服务器操作',
    onPressed: () => showMenu(),
    icon: const Icon(Icons.more_vert_rounded),
  );
}

class _LocalMediaSourceCard extends StatelessWidget {
  const _LocalMediaSourceCard({
    required this.root,
    required this.listLayout,
    required this.onTap,
    required this.onRemove,
  });

  final String root;
  final bool listLayout;
  final VoidCallback onTap;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final rootLabel = _localMediaRootLabel(root);
    return CoveInteractiveSurface(
      onTap: onTap,
      onLongPress: onRemove,
      onSecondaryTap: supportsDesktopPointerInteractions ? onRemove : null,
      semanticLabel: rootLabel == null
          ? context.l10n.text('本地媒体')
          : '${context.l10n.text('本地媒体')}, $rootLabel',
      child: CoveCard(
        padding: EdgeInsets.zero,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: listLayout ? _buildList(context) : _buildGrid(context),
        ),
      ),
    );
  }

  Widget _buildGrid(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Row(
        children: [
          _icon(context),
          const Spacer(),
          const Icon(Icons.folder_open_rounded, size: 20),
        ],
      ),
      const SizedBox(height: 10),
      _title(context),
      if (_localMediaRootLabel(root) case final label?) ...[
        const SizedBox(height: 3),
        _rootLabel(context, label),
      ],
    ],
  );

  Widget _buildList(BuildContext context) => Row(
    children: [
      _icon(context),
      const SizedBox(width: 14),
      Expanded(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _title(context),
            if (_localMediaRootLabel(root) case final label?) ...[
              const SizedBox(height: 3),
              _rootLabel(context, label),
            ],
          ],
        ),
      ),
      const Icon(Icons.chevron_right_rounded),
    ],
  );

  Widget _icon(BuildContext context) => CircleAvatar(
    radius: 24,
    backgroundColor: Theme.of(context).colorScheme.secondaryContainer,
    child: Icon(
      Icons.folder_rounded,
      color: Theme.of(context).colorScheme.onSecondaryContainer,
    ),
  );

  Widget _title(BuildContext context) => Text(
    context.l10n.text('本地媒体'),
    maxLines: 1,
    overflow: TextOverflow.ellipsis,
    style: Theme.of(context).textTheme.titleMedium
        ?.copyWith(fontWeight: FontWeight.w800),
  );

  Widget _rootLabel(BuildContext context, String label) => Text(
    label,
    maxLines: 1,
    overflow: TextOverflow.ellipsis,
    style: Theme.of(context).textTheme.labelMedium
        ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
  );
}

class _RemoteMediaSourceCard extends StatelessWidget {
  const _RemoteMediaSourceCard({
    required this.connections,
    required this.listLayout,
    required this.onTap,
  });

  final List<RemoteMediaConnection> connections;
  final bool listLayout;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => CoveInteractiveSurface(
    onTap: onTap,
    semanticLabel: context.l10n.format('{name}, {count}', {
      'name': context.l10n.text('远程媒体'),
      'count': context.l10n.format('{count} 个连接', {
        'count': '${connections.length}',
      }),
    }),
    child: CoveCard(
      padding: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: listLayout
            ? Row(
                children: [
                  _icon(context),
                  const SizedBox(width: 14),
                  Expanded(child: _labels(context)),
                  const Icon(Icons.chevron_right_rounded),
                ],
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      _icon(context),
                      const Spacer(),
                      const Icon(Icons.cloud_outlined, size: 20),
                    ],
                  ),
                  const SizedBox(height: 8),
                  _labels(context),
                ],
              ),
      ),
    ),
  );

  Widget _icon(BuildContext context) => CircleAvatar(
    radius: 24,
    backgroundColor: Theme.of(context).colorScheme.tertiaryContainer,
    child: Icon(
      Icons.cloud_rounded,
      color: Theme.of(context).colorScheme.onTertiaryContainer,
    ),
  );

  Widget _labels(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        context.l10n.text('远程媒体'),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: Theme.of(context).textTheme.titleMedium
            ?.copyWith(fontWeight: FontWeight.w800),
      ),
      const SizedBox(height: 3),
      Text(
        context.l10n.format('{count} 个连接', {'count': '${connections.length}'}),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: Theme.of(context).textTheme.labelMedium
            ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
      ),
    ],
  );
}

String? _localMediaRootLabel(String root) {
  final normalized = root.replaceAll(RegExp(r'[\\/]+$'), '');
  if (normalized.startsWith('content://')) return null;
  final separator = normalized.lastIndexOf(RegExp(r'[\\/]'));
  return separator < 0 ? normalized : normalized.substring(separator + 1);
}

List<CoveMenuAction> _windowsServerMenuActions(
  BuildContext context,
  Server server, {
  required bool canMoveUp,
  required bool canMoveDown,
  required ValueChanged<_WindowsServerMenuAction> onAction,
}) {
  CoveMenuAction action({
    required _WindowsServerMenuAction value,
    required IconData icon,
    required String label,
    bool enabled = true,
    bool destructive = false,
    bool separatorBefore = false,
  }) => CoveMenuAction(
    icon: icon,
    label: label,
    onPressed: enabled ? () => onAction(value) : null,
    destructive: destructive,
    separatorBefore: separatorBefore,
  );

  return [
    action(
      value: _WindowsServerMenuAction.edit,
      icon: Icons.edit_rounded,
      label: context.l10n.text('编辑服务器'),
    ),
    action(
      value: _WindowsServerMenuAction.icon,
      icon: Icons.image_outlined,
      label: context.l10n.text('更换图标'),
    ),
    action(
      value: _WindowsServerMenuAction.configuration,
      icon: Icons.tune_rounded,
      label: context.l10n.text('服务器配置'),
      separatorBefore: true,
    ),
    action(
      value: _WindowsServerMenuAction.statistics,
      icon: Icons.query_stats_rounded,
      label: context.l10n.text('媒体库信息'),
    ),
    action(
      value: _WindowsServerMenuAction.routes,
      icon: Icons.route_outlined,
      label: context.l10n.text('管理服务器线路'),
      enabled: server.kind == ServerKind.emby,
    ),
    action(
      value: _WindowsServerMenuAction.reauthenticate,
      icon: Icons.refresh_rounded,
      label: context.l10n.text('重新登录'),
      separatorBefore: true,
    ),
    action(
      value: _WindowsServerMenuAction.copyAddress,
      icon: Icons.copy_rounded,
      label: context.l10n.text('复制服务器地址'),
    ),
    action(
      value: _WindowsServerMenuAction.note,
      icon: Icons.edit_note_rounded,
      label: context.l10n.text('修改备注'),
      separatorBefore: true,
    ),
    action(
      value: _WindowsServerMenuAction.folder,
      icon: Icons.folder_rounded,
      label: context.l10n.text('设置文件夹'),
    ),
    action(
      value: _WindowsServerMenuAction.private,
      icon: server.isPrivate
          ? Icons.lock_open_rounded
          : Icons.lock_outline_rounded,
      label: context.l10n.text(server.isPrivate ? '取消私密' : '设为私密'),
    ),
    action(
      value: _WindowsServerMenuAction.password,
      icon: Icons.password_rounded,
      label: context.l10n.text('修改密码'),
      enabled: server.kind == ServerKind.emby,
    ),
    action(
      value: _WindowsServerMenuAction.moveUp,
      icon: Icons.arrow_upward_rounded,
      label: context.l10n.text('上移'),
      enabled: canMoveUp,
      separatorBefore: true,
    ),
    action(
      value: _WindowsServerMenuAction.moveDown,
      icon: Icons.arrow_downward_rounded,
      label: context.l10n.text('下移'),
      enabled: canMoveDown,
    ),
    action(
      value: _WindowsServerMenuAction.delete,
      icon: Icons.delete_outline_rounded,
      label: context.l10n.text('删除'),
      destructive: true,
      separatorBefore: true,
    ),
  ];
}

List<CoveMenuAction> _serverMenuActions(
  BuildContext context,
  Server server,
  ValueChanged<_ServerMenuAction> onAction,
) {
  CoveMenuAction action({
    required _ServerMenuAction value,
    required IconData icon,
    required String label,
    bool enabled = true,
    bool destructive = false,
  }) => CoveMenuAction(
    icon: icon,
    label: label,
    onPressed: enabled ? () => onAction(value) : null,
    destructive: destructive,
  );

  return [
    action(
      value: _ServerMenuAction.reauthenticate,
      icon: Icons.refresh_rounded,
      label: context.l10n.text('重新登录'),
    ),
    action(
      value: _ServerMenuAction.routes,
      icon: Icons.router_rounded,
      label: context.l10n.text('服务器线路'),
      enabled: server.kind == ServerKind.emby,
    ),
    action(
      value: _ServerMenuAction.icon,
      icon: Icons.emoji_emotions_outlined,
      label: context.l10n.text('修改图标'),
    ),
    action(
      value: _ServerMenuAction.note,
      icon: Icons.edit_note_rounded,
      label: context.l10n.text('修改备注'),
    ),
    action(
      value: _ServerMenuAction.folder,
      icon: Icons.folder_rounded,
      label: context.l10n.text('设置文件夹'),
    ),
    action(
      value: _ServerMenuAction.private,
      icon: server.isPrivate
          ? Icons.lock_open_rounded
          : Icons.lock_outline_rounded,
      label: context.l10n.text(server.isPrivate ? '取消私密' : '设为私密'),
    ),
    action(
      value: _ServerMenuAction.password,
      icon: Icons.password_rounded,
      label: context.l10n.text('修改密码'),
      enabled: server.kind == ServerKind.emby,
    ),
    action(
      value: _ServerMenuAction.edit,
      icon: Icons.edit_rounded,
      label: context.l10n.text('编辑'),
    ),
    action(
      value: _ServerMenuAction.delete,
      icon: Icons.delete_outline_rounded,
      label: context.l10n.text('删除'),
      destructive: true,
    ),
  ];
}

class _CountLabel extends StatelessWidget {
  const _CountLabel({required this.icon, required this.value});
  final IconData icon;
  final int? value;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Icon(icon, size: 15),
      const SizedBox(width: 4),
      Text(value == null ? '—' : '$value'),
    ],
  );
}

class _ServerAvatar extends StatelessWidget {
  const _ServerAvatar({required this.server, this.size = 48});
  final Server server;
  final double size;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final icon = server.icon;
    final radius = size / 2;
    return CircleAvatar(
      radius: radius,
      backgroundColor: theme.colorScheme.surfaceContainerHighest,
      foregroundColor: theme.colorScheme.onSurfaceVariant,
      child: icon == null || icon.isEmpty
          ? _defaultServerIcon(server)
          : icon.startsWith('asset:')
          ? ClipOval(
              child: Image.asset(
                icon.substring('asset:'.length),
                fit: BoxFit.cover,
                width: radius * 2,
                height: radius * 2,
              ),
            )
          : ClipOval(
              child: CachedNetworkImage(
                imageUrl: icon,
                httpHeaders: ServerIconCache.headersFor(server, icon),
                cacheKey: ServerIconCache.keyFor(icon),
                cacheManager: CoveImageCacheManager.instance,
                fit: BoxFit.cover,
                width: radius * 2,
                height: radius * 2,
                errorWidget: (_, _, _) => _defaultServerIcon(server),
              ),
            ),
    );
  }

  Widget _defaultServerIcon(Server server) => Image.asset(
    server.kind == ServerKind.emby
        ? 'assets/images/servers/emby.png'
        : 'assets/images/servers/jellyfin.png',
    fit: BoxFit.cover,
    width: size,
    height: size,
  );
}

String _lastOpenedLabel(BuildContext context, DateTime? value) {
  if (value == null) return context.l10n.text('从未访问');
  final days = DateTime.now().difference(value).inDays;
  if (days <= 0) return context.l10n.text('今天');
  if (days == 1) return context.l10n.text('昨天');
  return context.l10n.format('{days} 天前', {'days': days});
}

class _EmptyServers extends StatelessWidget {
  const _EmptyServers({required this.onAdd});
  final VoidCallback? onAdd;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: CoveDesign.space32,
        vertical: 48,
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const _EmptyMediaLibraryIllustration(),
            const SizedBox(height: CoveDesign.space24),
            Text(
              context.l10n.text('连接你的媒体库'),
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleLarge,
            ),
            if (onAdd != null) ...[
              const SizedBox(height: CoveDesign.space24),
              SizedBox(
                width: 184,
                child: CoveButton(
                  onPressed: onAdd,
                  padding: const EdgeInsets.symmetric(
                    horizontal: CoveDesign.space24,
                    vertical: CoveDesign.space16,
                  ),
                  child: Text(context.l10n.text('添加媒体源')),
                ),
              ),
            ],
          ],
        ),
      ),
    ),
  );
}

class _EmptyMediaLibraryIllustration extends StatelessWidget {
  const _EmptyMediaLibraryIllustration();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      image: true,
      label: context.l10n.text('连接你的媒体库'),
      child: ExcludeSemantics(
        child: SizedBox(
          width: 144,
          height: 112,
          child: Stack(
            alignment: Alignment.center,
            children: [
              Positioned(
                left: 18,
                bottom: 0,
                child: Icon(
                  Icons.inventory_2_outlined,
                  size: 96,
                  color: scheme.onSurfaceVariant.withValues(alpha: 0.34),
                ),
              ),
              Positioned(
                right: 14,
                top: 2,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: scheme.primaryContainer,
                    shape: BoxShape.circle,
                  ),
                  child: SizedBox.square(
                    dimension: 40,
                    child: Icon(
                      Icons.play_arrow_rounded,
                      size: 25,
                      color: scheme.onPrimaryContainer,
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
