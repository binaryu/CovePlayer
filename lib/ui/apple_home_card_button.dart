import 'package:flutter/cupertino.dart' as cupertino;
import 'package:flutter/material.dart';

import 'apple_theme.dart';

/// Migrates shared media-card actions only inside the new Home skin. Editor,
/// public legacy pages and other themes retain their existing button renderer.
class AppleScopedCardButton extends StatelessWidget {
  const AppleScopedCardButton({
    super.key,
    required this.onPressed,
    required this.child,
    this.minimumSize,
    this.padding = EdgeInsets.zero,
    this.alignment = Alignment.center,
    this.pressedOpacity = .76,
  });

  final VoidCallback? onPressed;
  final Widget child;
  final Size? minimumSize;
  final EdgeInsetsGeometry padding;
  final AlignmentGeometry alignment;
  final double pressedOpacity;

  @override
  Widget build(BuildContext context) {
    if (!AppleMediaTypographyScope.contains(context)) {
      return cupertino.CupertinoButton(
        onPressed: onPressed,
        minimumSize: minimumSize,
        padding: padding,
        alignment: alignment,
        pressedOpacity: pressedOpacity,
        child: child,
      );
    }
    return _MaterialCardButton(
      onPressed: onPressed,
      minimumSize: minimumSize ?? const Size(0, 44),
      padding: padding,
      alignment: alignment,
      pressedOpacity: pressedOpacity,
      child: child,
    );
  }
}

class _MaterialCardButton extends StatefulWidget {
  const _MaterialCardButton({
    required this.onPressed,
    required this.minimumSize,
    required this.padding,
    required this.alignment,
    required this.pressedOpacity,
    required this.child,
  });

  final VoidCallback? onPressed;
  final Size minimumSize;
  final EdgeInsetsGeometry padding;
  final AlignmentGeometry alignment;
  final double pressedOpacity;
  final Widget child;

  @override
  State<_MaterialCardButton> createState() => _MaterialCardButtonState();
}

class _MaterialCardButtonState extends State<_MaterialCardButton> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) => Material(
    color: Colors.transparent,
    child: InkWell(
      onTap: widget.onPressed,
      onHighlightChanged: (value) => setState(() => _pressed = value),
      splashFactory: NoSplash.splashFactory,
      borderRadius: BorderRadius.circular(12),
      child: AnimatedOpacity(
        opacity: _pressed ? widget.pressedOpacity : 1,
        duration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : const Duration(milliseconds: 70),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            minWidth: widget.minimumSize.width,
            minHeight: widget.minimumSize.height,
          ),
          child: Padding(
            padding: widget.padding,
            child: Align(alignment: widget.alignment, child: widget.child),
          ),
        ),
      ),
    ),
  );
}
