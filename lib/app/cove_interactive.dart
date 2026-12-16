import 'package:flutter/material.dart';

import 'cove_design.dart';
import 'cove_tv_focus.dart';
import 'platform_interactions.dart';

/// A compact interactive surface for content rows and source cards.
///
/// Platform backends keep their native feedback while sharing focus and hover
/// geometry.
class CoveInteractiveSurface extends StatefulWidget {
  const CoveInteractiveSurface({
    super.key,
    required this.child,
    this.onTap,
    this.onLongPress,
    this.onSecondaryTap,
    this.semanticLabel,
    this.borderRadius = CoveDesign.contentSurfaceBorderRadius,
    this.autofocus = false,
    this.onFocusChange,
  });

  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final VoidCallback? onSecondaryTap;
  final String? semanticLabel;
  final BorderRadius borderRadius;
  final bool autofocus;
  final ValueChanged<bool>? onFocusChange;

  @override
  State<CoveInteractiveSurface> createState() => _CoveInteractiveSurfaceState();
}

class _CoveInteractiveSurfaceState extends State<CoveInteractiveSurface> {
  var _keyboardFocused = false;
  var _hovered = false;

  bool get _interactive =>
      widget.onTap != null ||
      widget.onLongPress != null ||
      widget.onSecondaryTap != null;

  void _setKeyboardFocused(bool value) {
    if (_keyboardFocused == value || !mounted) return;
    setState(() => _keyboardFocused = value);
    widget.onFocusChange?.call(value);
  }

  void _setHovered(bool value) {
    if (_hovered == value || !mounted) return;
    setState(() => _hovered = value);
  }

  Widget _semantic(Widget child) => widget.semanticLabel == null
      ? child
      : Semantics(
          container: true,
          button: _interactive,
          enabled: _interactive,
          label: widget.semanticLabel,
          onTap: widget.onTap,
          child: child,
        );

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final windowsFluent = isWindowsDesktop;
    final highlighted = _keyboardFocused || _hovered;
    final content = AnimatedContainer(
      duration: const Duration(milliseconds: 140),
      curve: Curves.easeOut,
      decoration: BoxDecoration(
        color: _keyboardFocused && windowsFluent
            ? scheme.primary.withValues(alpha: .08)
            : _hovered
            ? scheme.onSurface.withValues(alpha: .045)
            : null,
        borderRadius: widget.borderRadius,
        border: windowsFluent
            ? null
            : _keyboardFocused
            ? Border.all(color: scheme.primary, width: 1.5)
            : highlighted
            ? Border.all(color: scheme.outlineVariant, width: 1)
            : null,
      ),
      foregroundDecoration: windowsFluent && _keyboardFocused
          ? BoxDecoration(
              color: scheme.primary.withValues(alpha: .08),
              borderRadius: widget.borderRadius,
            )
          : null,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: widget.borderRadius,
          canRequestFocus: false,
          focusColor: Colors.transparent,
          hoverColor: Colors.transparent,
          overlayColor: WidgetStateProperty.resolveWith(
            (states) => states.contains(WidgetState.pressed)
                ? scheme.onSurface.withValues(alpha: .10)
                : null,
          ),
          onTap: widget.onTap,
          onLongPress: widget.onLongPress,
          onSecondaryTap: widget.onSecondaryTap,
          child: widget.child,
        ),
      ),
    );
    return _semantic(
      FocusableActionDetector(
        enabled: _interactive,
        autofocus: widget.autofocus,
        shortcuts: coveActivationShortcuts,
        actions: <Type, Action<Intent>>{
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) {
              widget.onTap?.call();
              return null;
            },
          ),
        },
        onShowFocusHighlight: _setKeyboardFocused,
        mouseCursor: _interactive
            ? SystemMouseCursors.click
            : SystemMouseCursors.basic,
        child: MouseRegion(
          onEnter: (_) => _setHovered(true),
          onExit: (_) => _setHovered(false),
          child: content,
        ),
      ),
    );
  }
}
