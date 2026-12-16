part of 'cove_modal.dart';

class _CoveModalLayer extends StatelessWidget {
  const _CoveModalLayer({
    required this.presentation,
    required this.useBackdropBlur,
    required this.barrierDismissible,
    required this.child,
  });

  final CoveModalPresentation presentation;
  final bool useBackdropBlur;
  final bool barrierDismissible;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final shouldBlur =
        useBackdropBlur && !DeviceCapabilities.prefersReducedEffects;
    final modal = switch (presentation) {
      CoveModalPresentation.dialog => SafeArea(
        child: Align(
          alignment: Alignment.center,
          // Custom dialog bodies may contain TextField, SwitchListTile,
          // or Ink widgets without wrapping themselves in Dialog.
          child: Material(type: MaterialType.transparency, child: child),
        ),
      ),
      CoveModalPresentation.bottomSheet => _CoveSheetLayer(
        alignment: Alignment.bottomCenter,
        presentation: presentation,
        child: child,
      ),
      CoveModalPresentation.sideSheet => _CoveSheetLayer(
        alignment: Alignment.centerRight,
        presentation: presentation,
        child: child,
      ),
    };
    return Stack(
      children: [
        if (barrierDismissible)
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => Navigator.of(context).pop(),
            ),
          ),
        if (shouldBlur)
          Positioned.fill(
            child: IgnorePointer(
              child: ClipRect(
                child: BackdropFilter(
                  filter: ImageFilter.blur(sigmaX: 3, sigmaY: 3),
                  child: const ColoredBox(color: Colors.transparent),
                ),
              ),
            ),
          ),
        coveTvFocusGroup(context, modal),
      ],
    );
  }
}

class _CoveSheetLayer extends StatelessWidget {
  const _CoveSheetLayer({
    required this.alignment,
    required this.presentation,
    required this.child,
  });

  final Alignment alignment;
  final CoveModalPresentation presentation;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final isSideSheet = presentation == CoveModalPresentation.sideSheet;
    final scheme = Theme.of(context).colorScheme;
    final radius = isSideSheet
        ? BorderRadius.horizontal(
            left: Radius.circular(CoveDesign.bottomSheetRadius),
          )
        : CoveDesign.bottomSheetBorderRadius;
    return SafeArea(
      top: isSideSheet,
      child: Align(
        alignment: alignment,
        child: Padding(
          padding: isSideSheet
              ? const EdgeInsets.fromLTRB(12, 12, 0, 12)
              : EdgeInsets.zero,
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: isSideSheet ? 480 : double.infinity,
              maxHeight: MediaQuery.sizeOf(context).height * .84,
            ),
            child: isWindowsDesktop
                ? _CoveWindowsModalSurface(child: child)
                : Material(
                    color: scheme.surfaceContainerHigh,
                    surfaceTintColor: Colors.transparent,
                    clipBehavior: Clip.antiAlias,
                    shape: RoundedRectangleBorder(borderRadius: radius),
                    child: child,
                  ),
          ),
        ),
      ),
    );
  }
}

/// Adapts the project-wide AlertDialog call pattern to a native-looking
/// platform dialog without moving form and workflow code into a
/// platform-specific page implementation.
class CoveAdaptiveDialogContent extends StatelessWidget {
  const CoveAdaptiveDialogContent({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (child is Dialog) {
      final dialog = child as Dialog;
      return switch (CoveDesignSystemScope.of(context)) {
        CoveInterfaceStyle.fluent => CoveWindowsFluentTheme(
          child: fluent.ContentDialog(
            content: dialog.child,
            constraints:
                dialog.constraints ??
                const BoxConstraints(
                  maxWidth: CoveDesign.compactDialogMaxWidth,
                ),
          ),
        ),
        CoveInterfaceStyle.cupertino => CoveCupertinoLayout.usesAndroidStyle(context)
            ? CoveCupertinoModalSurface(
                child: Material(type: MaterialType.transparency, child: dialog.child),
              )
            : CupertinoPopupSurface(
                isSurfacePainted: true,
                child: Material(type: MaterialType.transparency, child: dialog.child),
              ),
        CoveInterfaceStyle.material3 => child,
      };
    }
    if (child is! AlertDialog) return child;
    final dialog = child as AlertDialog;
    return switch (CoveDesignSystemScope.of(context)) {
      CoveInterfaceStyle.fluent => CoveWindowsFluentTheme(
        child: fluent.ContentDialog(
          title: dialog.title,
          content: dialog.scrollable && dialog.content != null
              ? SingleChildScrollView(child: dialog.content)
              : dialog.content,
          constraints:
              dialog.constraints ??
              const BoxConstraints(maxWidth: CoveDesign.compactDialogMaxWidth),
          actions: dialog.actions
              ?.map(_coveWindowsDialogAction)
              .toList(growable: false),
        ),
      ),
      CoveInterfaceStyle.cupertino when CoveCupertinoLayout.usesAndroidStyle(context) =>
        CoveCupertinoAlert(
          title: dialog.title,
          content: dialog.content,
          constraints: dialog.constraints,
          actions: [
            for (final action in dialog.actions ?? const <Widget>[])
              if (action is ButtonStyleButton && action.child != null)
                CoveCupertinoAlertAction(
                  primary: action is FilledButton,
                  onPressed: action.onPressed,
                  child: action.child!,
                )
              else
                action,
          ],
        ),
      CoveInterfaceStyle.cupertino => CupertinoAlertDialog(
        title: dialog.title,
        content: dialog.content,
        actions:
            dialog.actions
                ?.map(_coveCupertinoDialogAction)
                .toList(growable: false) ??
            const [],
      ),
      CoveInterfaceStyle.material3 => child,
    };
  }
}

Widget _coveWindowsDialogAction(Widget action) {
  if ((action is FilledButton || action is ElevatedButton) &&
      action is ButtonStyleButton && action.child != null) {
    return fluent.FilledButton(
      autofocus: action.autofocus,
      focusNode: action.focusNode,
      onPressed: action.onPressed,
      child: action.child!,
    );
  }
  if (action is TextButton || action is OutlinedButton) {
    final button = action as ButtonStyleButton;
    if (button.child != null) {
      return fluent.Button(
        autofocus: button.autofocus,
        focusNode: button.focusNode,
        onPressed: button.onPressed,
        child: button.child!,
      );
    }
  }
  return action;
}

Widget _coveCupertinoDialogAction(Widget action) {
  if (action is ButtonStyleButton && action.child != null) {
    return CupertinoDialogAction(
      isDefaultAction: action is FilledButton,
      onPressed: action.onPressed,
      child: action.child!,
    );
  }
  return action;
}

class CoveModalHeader extends StatelessWidget {
  const CoveModalHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.showDragHandle = false,
    this.cupertinoTrailing,
  });

  final String title;
  final String? subtitle;
  final bool showDragHandle;
  final Widget? cupertinoTrailing;

  @override
  Widget build(BuildContext context) {
    final isCupertino =
        CoveDesignSystemScope.of(context) == CoveInterfaceStyle.cupertino;
    final scheme = Theme.of(context).colorScheme;
    if (isCupertino) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(16, 6, 12, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (showDragHandle)
              Align(
                alignment: Alignment.center,
                child: Container(
                  width: 34,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 8),
                  decoration: ShapeDecoration(
                    color: CupertinoColors.tertiaryLabel.resolveFrom(context),
                    shape: const StadiumBorder(),
                  ),
                ),
              ),
            ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 40),
              child: Stack(
                alignment: Alignment.center,
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 44),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                          style: CoveCupertinoTypography.navigationTitle(
                            context,
                          ),
                        ),
                        if (subtitle != null)
                          Text(
                            subtitle!,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.center,
                            style: CoveCupertinoTypography.metadata(context),
                          ),
                      ],
                    ),
                  ),
                  Align(
                    alignment: Alignment.centerRight,
                    heightFactor: 1,
                    child: cupertinoTrailing ?? Semantics(
                      button: true,
                      label: context.l10n.text('关闭'),
                      child: CupertinoButton(
                        minimumSize: const Size.square(40),
                        padding: EdgeInsets.zero,
                        onPressed: () => Navigator.of(context).pop(),
                        child: Icon(
                          CupertinoIcons.xmark,
                          size: 18,
                          color: CupertinoColors.secondaryLabel.resolveFrom(
                            context,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 10, 12, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (showDragHandle)
            Align(
              alignment: Alignment.center,
              child: Container(
                width: 30,
                height: 4,
                margin: const EdgeInsets.only(bottom: 12),
                decoration: ShapeDecoration(
                  color: scheme.onSurfaceVariant.withValues(alpha: .42),
                  shape: const StadiumBorder(),
                ),
              ),
            ),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: Theme.of(context).textTheme.titleLarge),
                    if (subtitle != null) ...[
                      const SizedBox(height: 4),
                      Text(
                        subtitle!,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ],
                ),
              ),
              CoveIconButton(
                tooltip: context.l10n.text('关闭'),
                onPressed: () => Navigator.of(context).pop(),
                icon: const Icon(Icons.close_rounded),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Gives adaptive panels a bounded scrolling body while keeping their header
/// and optional primary action reachable on constrained viewports.
class CoveModalSheetContent extends StatelessWidget {
  const CoveModalSheetContent({
    super.key,
    required this.title,
    required this.content,
    this.subtitle,
    this.footer,
    this.showDragHandle = false,
    this.scrollController,
    this.contentPadding = const EdgeInsets.fromLTRB(20, 0, 20, 0),
    this.footerPadding = const EdgeInsets.fromLTRB(20, 12, 20, 20),
  });

  final String title;
  final String? subtitle;
  final Widget content;
  final Widget? footer;
  final bool showDragHandle;
  final ScrollController? scrollController;
  final EdgeInsets contentPadding;
  final EdgeInsets footerPadding;

  @override
  Widget build(BuildContext context) => Semantics(
    scopesRoute: true,
    namesRoute: true,
    explicitChildNodes: true,
    label: title,
    child: LayoutBuilder(
      builder: (context, constraints) => ConstrainedBox(
        constraints: BoxConstraints(maxHeight: constraints.maxHeight),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (scrollController == null)
              CoveModalHeader(
                title: title,
                subtitle: subtitle,
                showDragHandle: showDragHandle,
              )
            else
              _CoveDraggableSheetHeader(
                controller: scrollController!,
                child: CoveModalHeader(
                  title: title,
                  subtitle: subtitle,
                  showDragHandle: showDragHandle,
                ),
              ),
            Flexible(
              child: ListView(
                controller: scrollController,
                shrinkWrap: true,
                primary: false,
                physics: scrollController == null
                    ? null
                    : const AlwaysScrollableScrollPhysics(),
                padding: contentPadding,
                children: [content],
              ),
            ),
            if (footer != null) Padding(padding: footerPadding, child: footer),
          ],
        ),
      ),
    ),
  );
}

class _CoveDraggableSheetHeader extends StatefulWidget {
  const _CoveDraggableSheetHeader({
    required this.controller,
    required this.child,
  });

  final ScrollController controller;
  final Widget child;

  @override
  State<_CoveDraggableSheetHeader> createState() =>
      _CoveDraggableSheetHeaderState();
}

class _CoveDraggableSheetHeaderState extends State<_CoveDraggableSheetHeader> {
  Drag? _drag;

  @override
  void dispose() {
    _drag?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => GestureDetector(
    behavior: HitTestBehavior.translucent,
    onVerticalDragStart: (details) {
      if (widget.controller.hasClients) {
        _drag = widget.controller.position.drag(details, () => _drag = null);
      }
    },
    onVerticalDragUpdate: (details) => _drag?.update(details),
    onVerticalDragEnd: (details) {
      _drag?.end(details);
      _drag = null;
    },
    onVerticalDragCancel: () {
      _drag?.cancel();
      _drag = null;
    },
    child: widget.child,
  );
}

class _CoveCompactDialogSurface extends StatelessWidget {
  const _CoveCompactDialogSurface({
    required this.semanticLabel,
    required this.child,
  });

  final String semanticLabel;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final style = CoveDesignSystemScope.of(context);
    final content = Semantics(
      scopesRoute: true,
      namesRoute: true,
      explicitChildNodes: true,
      label: semanticLabel,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: CoveDesign.compactDialogMaxWidth,
          maxHeight: MediaQuery.sizeOf(context).height * .72,
        ),
        child: child,
      ),
    );
    if (style == CoveInterfaceStyle.fluent) {
      return Padding(
        padding: CoveDesign.dialogInsetPadding,
        child: _CoveWindowsModalSurface(child: content),
      );
    }
    if (style == CoveInterfaceStyle.cupertino) {
      return Padding(
        padding: CoveDesign.dialogInsetPadding,
        child: CoveCupertinoLayout.usesAndroidStyle(context)
            ? CoveCupertinoModalSurface(child: content)
            : CupertinoPopupSurface(isSurfacePainted: true, child: content),
      );
    }
    return Dialog(
      insetPadding: CoveDesign.dialogInsetPadding,
      backgroundColor: scheme.surfaceContainerHigh,
      surfaceTintColor: Colors.transparent,
      elevation: 4,
      shape: CoveDesign.dialogShape,
      clipBehavior: Clip.antiAlias,
      child: content,
    );
  }
}

/// Keeps existing Material form fields usable while applying Fluent's compact
/// desktop surface treatment to Cove-owned modal containers.

class _CoveWindowsModalSurface extends StatelessWidget {
  const _CoveWindowsModalSurface({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return CoveWindowsFluentTheme(
      child: fluent.Card(
        padding: EdgeInsets.zero,
        borderRadius: BorderRadius.circular(4),
        child: Material(
          type: MaterialType.transparency,
          clipBehavior: Clip.antiAlias,
          child: child,
        ),
      ),
    );
  }
}
