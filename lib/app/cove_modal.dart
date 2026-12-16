import 'dart:ui';

import 'package:fluent_ui/fluent_ui.dart' as fluent;
import 'package:flutter/cupertino.dart';
import 'package:flutter/gestures.dart' show Drag;
import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';

import 'cove_design.dart';
import 'cove_cupertino_design.dart';
import 'cove_design_system.dart';
import 'cove_fluent.dart';
import 'cove_localizations.dart';
import 'cove_motion.dart';
import 'cove_tv_focus.dart';
import 'device_capabilities.dart';
import 'platform_interactions.dart';
import '../ui/typography.dart';

part 'cove_modal_surfaces.dart';
part 'cove_modal_choices.dart';
part 'cove_modal_confirmation.dart';

enum CoveModalPresentation { dialog, bottomSheet, sideSheet }

/// The calling workflow, rather than the number of choices, decides whether
/// a choice uses a compact dialog or an adaptive contextual panel.
enum CoveChoicePresentation { dialog, adaptiveSheet }

Future<T?> showCoveDialog<T>(
  BuildContext context, {
  required WidgetBuilder builder,
  CoveInterfaceStyle? interfaceStyle,
  bool barrierDismissible = true,
  String? barrierLabel,
  bool useBackdropBlur = false,
}) => _showCoveModal<T>(
  context,
  presentation: CoveModalPresentation.dialog,
  builder: builder,
  interfaceStyle: interfaceStyle,
  barrierDismissible: barrierDismissible,
  barrierLabel: barrierLabel,
  useBackdropBlur: useBackdropBlur,
);

Future<T?> showCoveAdaptiveSheet<T>(
  BuildContext context, {
  required WidgetBuilder builder,
  bool cupertinoDarkSheet = false,
  CoveInterfaceStyle? interfaceStyle,
  Widget Function(BuildContext context, ScrollController controller)?
  snapBuilder,
  bool barrierDismissible = true,
  String? barrierLabel,
  bool useBackdropBlur = true,
}) {
  if ((interfaceStyle ?? CoveDesignSystemScope.of(context)) ==
      CoveInterfaceStyle.cupertino) {
    return _showCupertinoAdaptiveSheet<T>(
      context,
      darkSheet: cupertinoDarkSheet,
      builder: interfaceStyle == null
          ? builder
          : (_) => CoveDesignSystemScope(
              style: interfaceStyle,
              child: Builder(builder: builder),
            ),
      snapBuilder: snapBuilder == null || interfaceStyle == null
          ? snapBuilder
          : (_, controller) => CoveDesignSystemScope(
              style: interfaceStyle,
              child: Builder(
                builder: (context) => snapBuilder(context, controller),
              ),
            ),
      barrierDismissible: barrierDismissible,
    );
  }
  final isWide = MediaQuery.sizeOf(context).width >= 720;
  return _showCoveModal<T>(
    context,
    presentation: isWide
        ? CoveModalPresentation.sideSheet
        : CoveModalPresentation.bottomSheet,
    builder: builder,
    interfaceStyle: interfaceStyle,
    barrierDismissible: barrierDismissible,
    barrierLabel: barrierLabel,
    useBackdropBlur: useBackdropBlur,
  );
}

Future<T?> _showCupertinoAdaptiveSheet<T>(
  BuildContext context, {
  required WidgetBuilder builder,
  required bool darkSheet,
  Widget Function(BuildContext context, ScrollController controller)?
  snapBuilder,
  required bool barrierDismissible,
}) => showCupertinoModalPopup<T>(
  context: context,
  barrierDismissible: barrierDismissible,
  semanticsDismissible: barrierDismissible,
  builder: (sheetContext) {
    final size = MediaQuery.sizeOf(sheetContext);
    final tablet = CoveCupertinoLayout.isTablet(sheetContext);
    final insets = MediaQuery.viewInsetsOf(sheetContext);
    final padding = MediaQuery.paddingOf(sheetContext);
    final sheetWidth = tablet
        ? (size.width - 48).clamp(0.0, 640.0)
        : size.width;
    final useSnapSheet =
        snapBuilder != null &&
        !tablet &&
        CoveCupertinoLayout.usesAndroidStyle(sheetContext);
    final snapAvailableHeight = (size.height - insets.bottom - padding.top)
        .clamp(0.0, size.height)
        .toDouble();
    var snapClosing = false;
    var snapPointerDown = false;
    var snapExtent = 9 / 16;

    void closeSnappedSheet() {
      if (!barrierDismissible || snapExtent != 0 || snapClosing) return;
      snapClosing = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (sheetContext.mounted &&
            ModalRoute.of(sheetContext)?.isCurrent == true) {
          Navigator.of(sheetContext).pop();
        }
      });
    }
    final sheet = ScaffoldMessenger(
      child: Scaffold(
        resizeToAvoidBottomInset: false,
        backgroundColor: Colors.transparent,
        body: SafeArea(
          top: tablet,
          bottom: tablet,
          child: Stack(
            children: [
              if (barrierDismissible)
                Positioned.fill(
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => Navigator.of(sheetContext).pop(),
                  ),
                ),
              Align(
                alignment: tablet ? Alignment.center : Alignment.bottomCenter,
                child: Padding(
                  padding: EdgeInsets.only(bottom: insets.bottom),
                  child: SizedBox(
                    width: sheetWidth,
                    child: useSnapSheet
                        ? SizedBox(
                            height: snapAvailableHeight,
                            child: NotificationListener<
                              DraggableScrollableNotification
                            >(
                              onNotification: (notification) {
                                if (notification.depth == 0) {
                                  snapExtent = notification.extent;
                                  if (!snapPointerDown) closeSnappedSheet();
                                }
                                return false;
                              },
                              child: Listener(
                                onPointerDown: (_) => snapPointerDown = true,
                                onPointerUp: (_) {
                                  snapPointerDown = false;
                                  closeSnappedSheet();
                                },
                                onPointerCancel: (_) {
                                  snapPointerDown = false;
                                  closeSnappedSheet();
                                },
                                child: DraggableScrollableSheet(
                                expand: false,
                                initialChildSize: 9 / 16,
                                minChildSize: barrierDismissible ? 0 : 9 / 16,
                                maxChildSize: .9,
                                snap: true,
                                snapAnimationDuration: CoveMotion.shouldAnimate(context)
                                    ? CoveMotion.duration(
                                        context,
                                        standard: const Duration(milliseconds: 240),
                                        reduced: const Duration(milliseconds: 100),
                                      )
                                    : const Duration(milliseconds: 1),
                                snapSizes: barrierDismissible
                                    ? const [9 / 16]
                                    : null,
                                shouldCloseOnMinExtent: false,
                                builder: (context, controller) => LayoutBuilder(
                                  builder: (context, constraints) {
                                    final minHeight = snapAvailableHeight * 9 / 16;
                                    final surfaceHeight =
                                        constraints.maxHeight < minHeight
                                        ? minHeight
                                        : constraints.maxHeight;
                                    return ClipRect(
                                      child: OverflowBox(
                                        alignment: Alignment.topCenter,
                                        minHeight: surfaceHeight,
                                        maxHeight: surfaceHeight,
                                        child: CoveCupertinoModalSurface(
                                          borderRadius:
                                              const BorderRadius.vertical(
                                                top: Radius.circular(
                                                  CoveCupertinoTokens.modalRadius,
                                                ),
                                              ),
                                          child: SafeArea(
                                            top: false,
                                            child: Material(
                                              type: MaterialType.transparency,
                                              child: snapBuilder(
                                                context,
                                                controller,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                    );
                                  },
                                ),
                                ),
                              ),
                            ),
                          )
                        : ConstrainedBox(
                            constraints: BoxConstraints(
                              maxHeight:
                                  (size.height -
                                          insets.bottom -
                                          padding.top -
                                          padding.bottom -
                                          (tablet ? 48 : 0))
                                      .clamp(0.0, size.height * .84),
                            ),
                            child: CoveCupertinoModalSurface(
                              borderRadius: tablet
                                  ? BorderRadius.circular(
                                      CoveCupertinoTokens.modalRadius,
                                    )
                                  : const BorderRadius.vertical(
                                      top: Radius.circular(
                                        CoveCupertinoTokens.modalRadius,
                                      ),
                                    ),
                              child: SafeArea(
                                top: false,
                                child: Material(
                                  type: MaterialType.transparency,
                                  child: Builder(builder: builder),
                                ),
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
    if (!darkSheet || Theme.of(sheetContext).brightness == Brightness.dark) {
      return sheet;
    }
    return Theme(
      data: Theme.of(sheetContext).copyWith(
        brightness: Brightness.dark,
        colorScheme: const ColorScheme.dark(
          primary: Color(0xFF64B5FF),
          onPrimary: Color(0xFF001D36),
        ),
      ),
      child: CupertinoTheme(
        data: CupertinoTheme.of(sheetContext).copyWith(brightness: Brightness.dark),
        child: sheet,
      ),
    );
  },
);

Future<T?> _showCoveModal<T>(
  BuildContext context, {
  required CoveModalPresentation presentation,
  required WidgetBuilder builder,
  CoveInterfaceStyle? interfaceStyle,
  required bool barrierDismissible,
  String? barrierLabel,
  required bool useBackdropBlur,
}) async {
  final androidCupertinoDialog =
      CoveCupertinoLayout.usesAndroidStyle(context) &&
      (interfaceStyle ?? CoveDesignSystemScope.of(context)) ==
          CoveInterfaceStyle.cupertino &&
      presentation == CoveModalPresentation.dialog;
  final duration = CoveMotion.duration(
    context,
    standard: androidCupertinoDialog
        ? const Duration(milliseconds: 404)
        : const Duration(milliseconds: 260),
    reduced: const Duration(milliseconds: 150),
  );
  final result = await showGeneralDialog<T>(
    context: context,
    requestFocus: true,
    barrierDismissible: barrierDismissible,
    barrierLabel: barrierLabel ?? context.l10n.text('关闭'),
    barrierColor: Colors.black.withValues(alpha: .38),
    transitionDuration: duration,
    pageBuilder: (context, animation, secondaryAnimation) {
      final content = ScaffoldMessenger(
        child: Scaffold(
          backgroundColor: Colors.transparent,
          body: _CoveModalLayer(
            presentation: presentation,
            useBackdropBlur: useBackdropBlur,
            barrierDismissible: barrierDismissible,
            child: Builder(
              builder: (context) {
                final modalChild = builder(context);
                final style = CoveDesignSystemScope.of(context);
                return style == CoveInterfaceStyle.fluent ||
                        style == CoveInterfaceStyle.cupertino
                    ? CoveAdaptiveDialogContent(child: modalChild)
                    : modalChild;
              },
            ),
          ),
        ),
      );
      return interfaceStyle == null
          ? content
          : CoveDesignSystemScope(style: interfaceStyle, child: content);
    },
    transitionBuilder: (context, animation, secondaryAnimation, child) {
      if (!CoveMotion.shouldAnimate(context)) return child;
      if (androidCupertinoDialog &&
          duration == const Duration(milliseconds: 404)) {
        return _CoveAlertTransition(animation: animation, child: child);
      }
      final curve = CurvedAnimation(
        parent: animation,
        curve: Curves.easeOutCubic,
        reverseCurve: Curves.easeInCubic,
      );
      final transformed = switch (presentation) {
        CoveModalPresentation.dialog => ScaleTransition(
          scale: Tween<double>(
            begin: androidCupertinoDialog
                ? 1.1
                : .96,
            end: 1,
          ).animate(curve),
          child: child,
        ),
        CoveModalPresentation.bottomSheet => SlideTransition(
          position: Tween<Offset>(
            begin: const Offset(0, .08),
            end: Offset.zero,
          ).animate(curve),
          child: child,
        ),
        CoveModalPresentation.sideSheet => SlideTransition(
          position: Tween<Offset>(
            begin: const Offset(.08, 0),
            end: Offset.zero,
          ).animate(curve),
          child: child,
        ),
      };
      return FadeTransition(opacity: curve, child: transformed);
    },
  );
  // Route futures complete when pop is requested, while the reverse
  // transition can still be rendering widgets owned by the caller. Waiting
  // for that transition keeps controllers and other disposable state alive
  // until the modal is actually gone.
  if (duration > Duration.zero) await Future<void>.delayed(duration);
  return result;
}

final _coveAlertSpring = _CoveAlertSpring();

class _CoveAlertSpring extends Curve {
  final _simulation = SpringSimulation(
    SpringDescription.withDurationAndBounce(
      duration: const Duration(milliseconds: 275),
    ),
    0,
    1,
    0,
  );

  @override
  double transformInternal(double t) =>
      (_simulation.x(t * .404) / _simulation.x(.404)).clamp(0.0, 1.0);
}

class _CoveAlertTransition extends StatefulWidget {
  const _CoveAlertTransition({required this.animation, required this.child});

  final Animation<double> animation;
  final Widget child;

  @override
  State<_CoveAlertTransition> createState() => _CoveAlertTransitionState();
}

class _CoveAlertTransitionState extends State<_CoveAlertTransition> {
  late CurvedAnimation _progress;
  double? _exitScale;

  void _listen() {
    _progress = CurvedAnimation(
      parent: widget.animation,
      curve: _coveAlertSpring,
      reverseCurve: _coveAlertSpring.flipped,
    );
    widget.animation.addStatusListener(_onStatus);
  }

  void _onStatus(AnimationStatus status) {
    if (status == AnimationStatus.reverse) {
      _exitScale = lerpDouble(1.2, 1, _progress.value);
    } else if (status == AnimationStatus.forward) {
      _exitScale = null;
    }
  }

  @override
  void initState() {
    super.initState();
    _listen();
  }

  @override
  void didUpdateWidget(_CoveAlertTransition oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.animation != widget.animation) {
      oldWidget.animation.removeStatusListener(_onStatus);
      _progress.dispose();
      _exitScale = null;
      _listen();
    }
  }

  @override
  void dispose() {
    widget.animation.removeStatusListener(_onStatus);
    _progress.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _progress,
    child: widget.child,
    builder: (context, child) => Opacity(
      opacity: _progress.value.clamp(0.0, 1.0),
      child: Transform.scale(
        scale: _exitScale ?? lerpDouble(1.2, 1, _progress.value)!,
        child: child,
      ),
    ),
  );
}
