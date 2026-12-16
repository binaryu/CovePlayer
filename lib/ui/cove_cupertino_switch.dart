import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../app/cove_cupertino_scope.dart';
import '../app/cove_motion.dart';
import '../core/storage/app_preferences.dart';
import 'apple_material.dart';

class CoveCupertinoSwitch extends StatefulWidget {
  const CoveCupertinoSwitch({
    super.key,
    required this.value,
    required this.onChanged,
    this.label,
  });

  final bool value;
  final ValueChanged<bool>? onChanged;
  final String? label;

  @override
  State<CoveCupertinoSwitch> createState() => _CoveCupertinoSwitchState();
}

class _CoveCupertinoSwitchState extends State<CoveCupertinoSwitch>
    with TickerProviderStateMixin {
  late final AnimationController _position = AnimationController.unbounded(
    vsync: this,
    value: widget.value ? 1 : 0,
  );
  late final AnimationController _pressure = AnimationController(vsync: this);
  bool _dragging = false;
  Timer? _releaseTimer;

  @override
  void didUpdateWidget(CoveCupertinoSwitch oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.value != widget.value && !_dragging) {
      if (_pressure.isDismissed) {
        _press();
        _release(delayed: true);
      }
      _settle(widget.value);
    }
  }

  void _settle(bool value) {
    _position.animateTo(
      value ? 1 : 0,
      duration: CoveMotion.duration(
        context,
        standard: const Duration(milliseconds: 300),
        reduced: Duration.zero,
      ),
      curve: Curves.easeOutBack,
    );
  }

  void _press() {
    _releaseTimer?.cancel();
    _pressure.animateTo(
      1,
      duration: CoveMotion.duration(
        context,
        standard: const Duration(milliseconds: 150),
        reduced: Duration.zero,
      ),
      curve: Curves.easeOutCubic,
    );
  }

  void _release({bool delayed = false}) {
    _releaseTimer?.cancel();
    void release() {
      if (!mounted) return;
      _pressure.animateTo(
        0,
        duration: CoveMotion.duration(
          context,
          standard: const Duration(milliseconds: 150),
          reduced: Duration.zero,
        ),
        curve: Curves.easeOutCubic,
      );
    }

    if (delayed && CoveMotion.shouldAnimate(context)) {
      _releaseTimer = Timer(const Duration(milliseconds: 200), release);
    } else {
      release();
    }
  }

  void _change(bool value) {
    if (value != widget.value) widget.onChanged?.call(value);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !_dragging) _settle(widget.value);
    });
  }

  void _toggle() {
    _press();
    _change(!widget.value);
    _release(delayed: true);
  }

  @override
  void dispose() {
    _releaseTimer?.cancel();
    _position.dispose();
    _pressure.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onChanged != null;
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final liquid =
        CoveCupertinoGeneralScope.maybeOf(context)?.cupertinoGlassStyle ==
        CupertinoGlassStyle.liquid;
    return Semantics(
      label: widget.label,
      enabled: enabled,
      toggled: widget.value,
      onTap: enabled ? _toggle : null,
      child: FocusableActionDetector(
        enabled: enabled,
        actions: {
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) {
              _toggle();
              return null;
            },
          ),
        },
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          excludeFromSemantics: true,
          onHorizontalDragStart: enabled
              ? (_) {
                  _dragging = true;
                  _press();
                }
              : null,
          onHorizontalDragUpdate: enabled
              ? (details) {
                  final delta =
                      (rtl ? -details.delta.dx : details.delta.dx) / 20;
                  _position.value = (_position.value + delta).clamp(0, 1);
                }
              : null,
          onHorizontalDragEnd: enabled
              ? (_) {
                  _dragging = false;
                  _change(_position.value >= .5);
                  _release();
                }
              : null,
          onHorizontalDragCancel: enabled
              ? () {
                  _dragging = false;
                  _settle(widget.value);
                  _release();
                }
              : null,
          child: Material(
            type: MaterialType.transparency,
            child: InkResponse(
              excludeFromSemantics: true,
              canRequestFocus: false,
              splashFactory: NoSplash.splashFactory,
              overlayColor: const WidgetStatePropertyAll(Colors.transparent),
              onTapDown: enabled ? (_) => _press() : null,
              onTap: enabled
                  ? () {
                      _change(!widget.value);
                      _release(delayed: true);
                    }
                  : null,
              onTapCancel: enabled ? () => _release() : null,
              child: SizedBox(
                width: 59,
                height: 48,
                child: AnimatedBuilder(
                  animation: Listenable.merge([_position, _pressure]),
                  builder: (context, _) {
                    final dark = Theme.of(context).brightness == Brightness.dark;
                    final progress = _position.value.clamp(0.0, 1.0);
                    final pressure = _pressure.value;
                    final stretch = math.sin(math.pi * progress);
                    final thumbWidth = 27 + 9 * stretch + 12 * pressure;
                    final thumbHeight = 27 - 2 * stretch + 10 * pressure;
                    final activeTrack = dark
                        ? const Color(0xFF30D158)
                        : const Color(0xFF34C759);
                    final inactiveTrack = dark
                        ? const Color(0x52787880)
                        : const Color(0x29787880);
                    final thumbColor = enabled
                        ? Colors.white
                        : Color.lerp(
                            Colors.white.withValues(alpha: .72),
                            Colors.white,
                            progress,
                          )!;
                    return Stack(
                      alignment: Alignment.center,
                      clipBehavior: Clip.none,
                      children: [
                        Container(
                          width: 51,
                          height: 31,
                          decoration: BoxDecoration(
                            color: enabled
                                ? Color.lerp(
                                    inactiveTrack,
                                    activeTrack,
                                    progress,
                                  )!
                                : Color.lerp(
                                    inactiveTrack.withValues(alpha: .45),
                                    activeTrack.withValues(alpha: .45),
                                    progress,
                                  )!,
                            borderRadius: BorderRadius.circular(15.5),
                          ),
                        ),
                        Positioned(
                          left:
                              29.5 +
                              (rtl ? -1 : 1) * (_position.value - .5) * 20 -
                              25,
                          child: SizedBox(
                            width: 50,
                            height: 48,
                            child: Center(
                              child: Container(
                                width: thumbWidth,
                                height: thumbHeight,
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(
                                    thumbHeight / 2,
                                  ),
                                  boxShadow: enabled
                                      ? [
                                          BoxShadow(
                                            color: Colors.black.withValues(
                                              alpha: .18 + .08 * pressure,
                                            ),
                                            blurRadius: 4 + 4 * pressure,
                                            offset: const Offset(0, 1.5),
                                          ),
                                        ]
                                      : null,
                                ),
                                child: liquid && pressure > 0
                                    ? Stack(
                                        fit: StackFit.expand,
                                        children: [
                                          DecoratedBox(
                                            decoration: BoxDecoration(
                                              borderRadius:
                                                  BorderRadius.circular(
                                                    thumbHeight / 2,
                                                  ),
                                              color: thumbColor.withValues(
                                                alpha: 1 - pressure,
                                              ),
                                            ),
                                          ),
                                          Opacity(
                                            opacity: pressure,
                                            child: AppleMaterialSurface(
                                              role: 'switch-thumb',
                                              borderRadius:
                                                  BorderRadius.circular(
                                                    thumbHeight / 2,
                                                  ),
                                              fillColor: Colors.white
                                                  .withValues(alpha: .14),
                                              borderColor: Colors.white
                                                  .withValues(alpha: .3),
                                              blur: 4,
                                              child: const SizedBox.expand(),
                                            ),
                                          ),
                                        ],
                                      )
                                    : DecoratedBox(
                                        decoration: BoxDecoration(
                                          borderRadius: BorderRadius.circular(
                                            thumbHeight / 2,
                                          ),
                                          color: thumbColor,
                                        ),
                                      ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
