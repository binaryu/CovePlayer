import 'dart:async';

import 'package:fluent_ui/fluent_ui.dart' as fluent;
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import 'cove_cupertino_design.dart';
import 'cove_design_system.dart';
import 'cove_fluent.dart';
import 'platform_interactions.dart';

enum CoveFeedbackSeverity { info, success, warning, error }

class CoveFeedbackAction {
  const CoveFeedbackAction({required this.label, required this.onPressed});

  final String label;
  final VoidCallback onPressed;
}

/// Allows a route to dismiss feedback it created without clearing other pages'
/// feedback.
class CoveFeedbackHandle {
  const CoveFeedbackHandle._(this._dismiss);

  final VoidCallback _dismiss;

  void dismiss() => _dismiss();
}

/// Shows feedback through the platform's shared presentation primitive.
/// Windows uses an InfoBar so transient feedback remains desktop-like.
CoveFeedbackHandle showCoveFeedback(
  BuildContext context,
  String message, {
  CoveFeedbackSeverity severity = CoveFeedbackSeverity.info,
  CoveFeedbackAction? action,
  Duration duration = const Duration(seconds: 4),
  ScaffoldMessengerState? scaffoldMessenger,
}) {
  if (!isWindowsDesktop &&
      CoveDesignSystemScope.of(context) != CoveInterfaceStyle.cupertino) {
    var dismissed = false;
    late final ScaffoldFeatureController<SnackBar, SnackBarClosedReason>
    controller;
    void dismiss() {
      if (dismissed) return;
      dismissed = true;
      controller.close();
    }

    controller = (scaffoldMessenger ?? ScaffoldMessenger.of(context))
        .showSnackBar(
          SnackBar(
            content: Text(message),
            duration: duration,
            // Flutter otherwise makes every SnackBar with an action persistent.
            persist: false,
            action: action == null
                ? null
                : SnackBarAction(
                    label: action.label,
                    onPressed: action.onPressed,
                  ),
          ),
        );
    unawaited(controller.closed.then<void>((_) => dismissed = true));
    return CoveFeedbackHandle._(dismiss);
  }

  final overlay = Overlay.of(context, rootOverlay: true);
  final isCupertino = !isWindowsDesktop;
  if (isCupertino && CoveCupertinoLayout.usesAndroidStyle(context)) {
    return _queueAndroidCupertinoFeedback(
      overlay,
      message,
      severity: severity,
      action: action,
      duration: duration,
    );
  }
  if (isCupertino) {
    _activeCupertinoFeedback?.dismiss();
  } else {
    _activeWindowsFeedback?.dismiss();
  }
  late final OverlayEntry entry;
  late final CoveFeedbackHandle handle;
  var dismissed = false;
  void dismiss() {
    if (dismissed) return;
    dismissed = true;
    entry.remove();
    if (isCupertino && identical(_activeCupertinoFeedback, handle)) {
      _activeCupertinoFeedback = null;
    } else if (identical(_activeWindowsFeedback, handle)) {
      _activeWindowsFeedback = null;
    }
  }

  handle = CoveFeedbackHandle._(dismiss);
  final inheritedTheme = Theme.of(context);

  entry = OverlayEntry(
    builder: (_) => Theme(
      data: inheritedTheme,
      child: Positioned(
        // Windows pages reserve a custom title bar above the root overlay.
        top: isCupertino ? 0 : 48,
        left: 0,
        right: 0,
        child: SafeArea(
          child: Padding(
            padding: isCupertino
                ? const EdgeInsets.fromLTRB(16, 12, 16, 0)
                : const EdgeInsets.fromLTRB(16, 8, 16, 16),
            child: Semantics(
              liveRegion: true,
              child: isCupertino
                  ? Align(
                      alignment: Alignment.topCenter,
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 420),
                        child: _CupertinoFeedbackBanner(
                          message: message,
                          severity: severity,
                          action: action,
                          dismiss: dismiss,
                        ),
                      ),
                    )
                  : ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 420),
                      child: CoveWindowsFluentTheme(
                        child: fluent.InfoBar(
                          title: Text(message),
                          severity: switch (severity) {
                            CoveFeedbackSeverity.info =>
                              fluent.InfoBarSeverity.info,
                            CoveFeedbackSeverity.success =>
                              fluent.InfoBarSeverity.success,
                            CoveFeedbackSeverity.warning =>
                              fluent.InfoBarSeverity.warning,
                            CoveFeedbackSeverity.error =>
                              fluent.InfoBarSeverity.error,
                          },
                          action: action == null
                              ? null
                              : fluent.Button(
                                  onPressed: () {
                                    dismiss();
                                    action.onPressed();
                                  },
                                  child: Text(action.label),
                                ),
                          onClose: dismiss,
                        ),
                      ),
                    ),
            ),
          ),
        ),
      ),
    ),
  );
  if (isCupertino) {
    _activeCupertinoFeedback = handle;
  } else {
    _activeWindowsFeedback = handle;
  }
  overlay.insert(entry);
  Timer(duration, dismiss);
  return handle;
}

CoveFeedbackHandle? _activeWindowsFeedback;
CoveFeedbackHandle? _activeCupertinoFeedback;

class _QueuedCupertinoFeedback {
  _QueuedCupertinoFeedback({
    required this.overlay,
    required this.message,
    required this.severity,
    required this.action,
    required this.duration,
  });

  final OverlayState overlay;
  final String message;
  final CoveFeedbackSeverity severity;
  final CoveFeedbackAction? action;
  Duration duration;
  final owners = <Object>{};
  OverlayEntry? entry;
  Timer? timer;
  bool finished = false;
}

final _pendingCupertinoFeedback = <_QueuedCupertinoFeedback>[];
_QueuedCupertinoFeedback? _shownCupertinoFeedback;

CoveFeedbackHandle _queueAndroidCupertinoFeedback(
  OverlayState overlay,
  String message, {
  required CoveFeedbackSeverity severity,
  required CoveFeedbackAction? action,
  required Duration duration,
}) {
  _QueuedCupertinoFeedback? feedback;
  if (action == null) {
    for (final candidate in [
      ?_shownCupertinoFeedback,
      ..._pendingCupertinoFeedback,
    ]) {
      if (candidate.action == null &&
          identical(candidate.overlay, overlay) &&
          candidate.message == message &&
          candidate.severity == severity) {
        feedback = candidate;
        break;
      }
    }
  }
  feedback ??= _QueuedCupertinoFeedback(
    overlay: overlay,
    message: message,
    severity: severity,
    action: action,
    duration: duration,
  );
  final owner = Object();
  feedback.owners.add(owner);
  feedback.duration = duration;
  if (identical(feedback, _shownCupertinoFeedback)) {
    feedback.timer?.cancel();
    feedback.timer = Timer(duration, () => _finishCupertinoFeedback(feedback!));
  } else if (!_pendingCupertinoFeedback.contains(feedback)) {
    _pendingCupertinoFeedback.add(feedback);
    _showNextCupertinoFeedback();
  }
  return CoveFeedbackHandle._(() {
    if (feedback!.finished) return;
    feedback.owners.remove(owner);
    if (feedback.owners.isEmpty) _finishCupertinoFeedback(feedback);
  });
}

void _showNextCupertinoFeedback() {
  if (_shownCupertinoFeedback != null || _pendingCupertinoFeedback.isEmpty) {
    return;
  }
  final errorIndex = _pendingCupertinoFeedback.indexWhere(
    (feedback) => feedback.severity == CoveFeedbackSeverity.error,
  );
  final feedback = _pendingCupertinoFeedback.removeAt(
    errorIndex < 0 ? 0 : errorIndex,
  );
  _shownCupertinoFeedback = feedback;
  final entry = OverlayEntry(
    builder: (context) => Positioned(
      top: 0,
      left: 0,
      right: 0,
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
          child: Semantics(
            liveRegion: true,
            child: Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: _CupertinoFeedbackBanner(
                  message: feedback.message,
                  severity: feedback.severity,
                  action: feedback.action,
                  dismiss: () => _finishCupertinoFeedback(feedback),
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  feedback.entry = entry;
  feedback.overlay.insert(entry);
  feedback.timer = Timer(
    feedback.duration,
    () => _finishCupertinoFeedback(feedback),
  );
}

void _finishCupertinoFeedback(_QueuedCupertinoFeedback feedback) {
  if (feedback.finished) return;
  feedback.finished = true;
  feedback.timer?.cancel();
  _pendingCupertinoFeedback.remove(feedback);
  if (identical(_shownCupertinoFeedback, feedback)) {
    feedback.entry?.remove();
    _shownCupertinoFeedback = null;
    _showNextCupertinoFeedback();
  }
}

class _CupertinoFeedbackBanner extends StatelessWidget {
  const _CupertinoFeedbackBanner({
    required this.message,
    required this.severity,
    required this.action,
    required this.dismiss,
  });

  final String message;
  final CoveFeedbackSeverity severity;
  final CoveFeedbackAction? action;
  final VoidCallback dismiss;

  @override
  Widget build(BuildContext context) {
    final accent = switch (severity) {
      CoveFeedbackSeverity.success => const CupertinoDynamicColor.withBrightness(
        color: Color(0xFF237F45),
        darkColor: Color(0xFF82DA9C),
      ),
      CoveFeedbackSeverity.error => const CupertinoDynamicColor.withBrightness(
        color: Color(0xFFC9342C),
        darkColor: Color(0xFFFF8E86),
      ),
      CoveFeedbackSeverity.warning => const CupertinoDynamicColor.withBrightness(
        color: Color(0xFF985607),
        darkColor: Color(0xFFF0C179),
      ),
      CoveFeedbackSeverity.info => const CupertinoDynamicColor.withBrightness(
        color: Color(0xFF1968AE),
        darkColor: Color(0xFF86BDF3),
      ),
    }.resolveFrom(context);
    final background = switch (severity) {
      CoveFeedbackSeverity.success => const CupertinoDynamicColor.withBrightness(
        color: Color(0xFFE2F4E9),
        darkColor: Color(0xFF1D3526),
      ),
      CoveFeedbackSeverity.error => const CupertinoDynamicColor.withBrightness(
        color: Color(0xFFF9DFDF),
        darkColor: Color(0xFF3E2425),
      ),
      CoveFeedbackSeverity.warning => const CupertinoDynamicColor.withBrightness(
        color: Color(0xFFFFF0D9),
        darkColor: Color(0xFF3C2E1B),
      ),
      CoveFeedbackSeverity.info => const CupertinoDynamicColor.withBrightness(
        color: Color(0xFFE5F1FC),
        darkColor: Color(0xFF192F43),
      ),
    }.resolveFrom(context);

    return DecoratedBox(
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(12),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  message,
                  style: CupertinoTheme.of(context).textTheme.textStyle
                      .copyWith(
                        color: accent,
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        letterSpacing: 0,
                      ),
                ),
              ),
              if (action != null)
                CupertinoButton(
                  minimumSize: Size.zero,
                  padding: const EdgeInsets.only(left: 12),
                  onPressed: () {
                    dismiss();
                    action!.onPressed();
                  },
                  child: Text(
                    action!.label,
                    style: TextStyle(
                      color: accent,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0,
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
