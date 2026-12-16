import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'device_layout.dart';

/// Confirmation keys emitted by Android TV remotes and common desktop
/// keyboards. Keep this list shared so custom controls do not disagree about
/// which key activates the currently focused item.
const coveActivationShortcuts = <ShortcutActivator, Intent>{
  SingleActivator(LogicalKeyboardKey.select): ActivateIntent(),
  SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
  SingleActivator(LogicalKeyboardKey.numpadEnter): ActivateIntent(),
  SingleActivator(LogicalKeyboardKey.space): ActivateIntent(),
};

bool isCoveActivationKey(KeyEvent event) =>
    event is KeyDownEvent &&
    (event.logicalKey == LogicalKeyboardKey.select ||
        event.logicalKey == LogicalKeyboardKey.enter ||
        event.logicalKey == LogicalKeyboardKey.numpadEnter ||
        event.logicalKey == LogicalKeyboardKey.space);

Widget coveTvControl(
  BuildContext context, {
  required Widget child,
  required VoidCallback? onActivate,
  VoidCallback? onFocus,
  bool autofocus = false,
  String groupId = 'page',
  String? focusId,
  BorderRadius borderRadius = const BorderRadius.all(Radius.circular(12)),
}) {
  if (!DeviceLayout.isTv(context) || onActivate == null) return child;
  return CoveTvFocusable(
    onActivate: onActivate,
    onFocus: onFocus,
    autofocus: autofocus,
    groupId: groupId,
    focusId: focusId,
    borderRadius: borderRadius,
    child: child,
  );
}

Widget coveTvFocusGroup(
  BuildContext context,
  Widget child, {
  String groupId = 'modal',
  String? initialFocusId,
}) {
  if (!DeviceLayout.isTv(context)) return child;
  return CoveTvFocusGroup(
    groupId: groupId,
    initialFocusId: initialFocusId,
    child: child,
  );
}

abstract final class CoveTvFocusMemory {
  static final Map<String, FocusNode> _nodes = {};
  static final Map<String, String> _lastFocusIds = {};

  static String _key(String groupId, String focusId) =>
      '$groupId\u0000$focusId';

  static void register(String groupId, String focusId, FocusNode node) {
    _nodes[_key(groupId, focusId)] = node;
  }

  static void unregister(String groupId, String focusId, FocusNode node) {
    final key = _key(groupId, focusId);
    if (identical(_nodes[key], node)) _nodes.remove(key);
  }

  static void remember(String groupId, String focusId) {
    _lastFocusIds[groupId] = focusId;
  }

  static bool restore(String groupId, {String? initialFocusId}) {
    final focusId = _lastFocusIds[groupId] ?? initialFocusId;
    if (focusId == null) return false;
    final node = _nodes[_key(groupId, focusId)];
    if (node == null || !node.canRequestFocus || node.context == null) {
      return false;
    }
    node.requestFocus();
    final context = node.context;
    if (context != null) {
      Scrollable.ensureVisible(
        context,
        duration: const Duration(milliseconds: 160),
        curve: Curves.easeOutCubic,
        alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
      );
    }
    return true;
  }
}

/// Keeps a modal's directional traversal inside the active panel and gives
/// it the first focusable child when the route did not declare one.
class CoveTvFocusGroup extends StatefulWidget {
  const CoveTvFocusGroup({
    super.key,
    required this.child,
    this.groupId = 'modal',
    this.initialFocusId,
  });

  final Widget child;
  final String groupId;
  final String? initialFocusId;

  @override
  State<CoveTvFocusGroup> createState() => _CoveTvFocusGroupState();
}

class _CoveTvFocusGroupState extends State<CoveTvFocusGroup>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _restoreFocus();
  }

  @override
  void didUpdateWidget(CoveTvFocusGroup oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.groupId != widget.groupId ||
        oldWidget.initialFocusId != widget.initialFocusId) {
      _restoreFocus();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _restoreFocus();
  }

  void _restoreFocus([int attempt = 0]) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (CoveTvFocusMemory.restore(
        widget.groupId,
        initialFocusId: widget.initialFocusId,
      )) {
        return;
      }
      final scope = FocusScope.of(context);
      if (attempt == 0 && scope.hasPrimaryFocus) scope.nextFocus();
      if (attempt < 5) _restoreFocus(attempt + 1);
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FocusTraversalGroup(
    policy: WidgetOrderTraversalPolicy(),
    child: widget.child,
  );
}

/// Gives a TV-focused item one activation path and one visible focus state.
///
/// Native Material controls remain useful for pointer input, but their focus
/// is excluded while this wrapper owns directional focus and confirmation.
class CoveTvFocusable extends StatefulWidget {
  const CoveTvFocusable({
    super.key,
    required this.child,
    required this.onActivate,
    this.autofocus = false,
    this.enabled = true,
    this.groupId = 'page',
    this.focusId,
    this.onFocus,
    this.borderRadius = const BorderRadius.all(Radius.circular(12)),
    this.excludeChildFocus = true,
  });

  final Widget child;
  final VoidCallback? onActivate;
  final bool autofocus;
  final bool enabled;
  final String groupId;
  final String? focusId;
  final VoidCallback? onFocus;
  final BorderRadius borderRadius;
  final bool excludeChildFocus;

  @override
  State<CoveTvFocusable> createState() => _CoveTvFocusableState();
}

class _CoveTvFocusableState extends State<CoveTvFocusable> {
  var _focused = false;
  late final FocusNode _focusNode;

  bool get _interactive => widget.enabled && widget.onActivate != null;

  @override
  void initState() {
    super.initState();
    _focusNode = FocusNode(debugLabel: widget.focusId);
    _register();
  }

  @override
  void didUpdateWidget(CoveTvFocusable oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.groupId != widget.groupId ||
        oldWidget.focusId != widget.focusId) {
      _unregister(oldWidget.groupId, oldWidget.focusId);
      _register();
    }
  }

  void _register() {
    final focusId = widget.focusId;
    if (focusId != null) {
      CoveTvFocusMemory.register(widget.groupId, focusId, _focusNode);
    }
  }

  void _unregister(String groupId, String? focusId) {
    if (focusId != null) {
      CoveTvFocusMemory.unregister(groupId, focusId, _focusNode);
    }
  }

  @override
  void dispose() {
    _unregister(widget.groupId, widget.focusId);
    _focusNode.dispose();
    super.dispose();
  }

  KeyEventResult _handleKey(FocusNode _, KeyEvent event) {
    if (!_interactive || !isCoveActivationKey(event)) {
      return KeyEventResult.ignored;
    }
    widget.onActivate!();
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final child = widget.excludeChildFocus
        ? ExcludeFocus(child: widget.child)
        : widget.child;
    return Focus(
      focusNode: _focusNode,
      canRequestFocus: _interactive,
      skipTraversal: !_interactive,
      autofocus: widget.autofocus && _interactive,
      onFocusChange: (focused) {
        if (focused) {
          final focusId = widget.focusId;
          if (focusId != null) {
            CoveTvFocusMemory.remember(widget.groupId, focusId);
          }
          widget.onFocus?.call();
          final focusContext = _focusNode.context;
          if (focusContext != null) {
            Scrollable.ensureVisible(
              focusContext,
              duration: const Duration(milliseconds: 140),
              curve: Curves.easeOutCubic,
              alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
            );
          }
        }
        if (mounted && _focused != focused) setState(() => _focused = focused);
      },
      onKeyEvent: _interactive ? _handleKey : null,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 120),
        curve: Curves.easeOut,
        decoration: _focused
            ? BoxDecoration(
                color: scheme.primary.withValues(alpha: .08),
                borderRadius: widget.borderRadius,
                border: Border.all(color: scheme.primary, width: 1.5),
              )
            : null,
        child: child,
      ),
    );
  }
}
