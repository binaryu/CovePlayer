import 'package:canvas_danmaku/canvas_danmaku.dart' as canvas_danmaku;
import 'package:flutter/material.dart';

import 'danmaku_models.dart';
import 'danmaku_render_policy.dart';
import 'danmaku_session.dart';

/// Cove's playback-clock adapter for canvas_danmaku.
///
/// The canvas library owns animation and track allocation; this widget owns
/// when comments enter the canvas. It never handles pointer events so the
/// player's controls and touch gestures remain authoritative.
class CoveDanmakuOverlay extends StatefulWidget {
  const CoveDanmakuOverlay({
    super.key,
    required this.comments,
    required this.position,
    required this.playing,
    this.speed = 1,
    this.duration = 8,
    this.enabled = true,
    this.fontSize = 18,
    this.area = 0.82,
    this.verticalPosition = 0,
    this.showTop = true,
    this.showBottom = true,
    this.showScroll = true,
    this.maxRows = 0,
    this.scrollMaxRows = 0,
    this.topMaxRows = 0,
    this.bottomMaxRows = 0,
    this.convertToSimplified = false,
    this.opacity = .96,
    this.bold = false,
    this.strokeWidth = 1.5,
    this.shadow = 0,
    this.allowBlackBars = true,
    this.videoAspectRatio,
    this.viewportHeight,
    this.overlayTop = 0,
    this.lineHeight = 1.6,
    this.avoidOverlap = true,
    this.mergeDuplicates = false,
    this.filterRules = const [],
    this.timeOffsetMilliseconds = 0,
  });

  final List<DanmakuComment> comments;
  final Duration position;
  final bool playing;
  final double speed;
  final double duration;
  final bool enabled;
  final double fontSize;
  final double area;
  final double verticalPosition;
  final bool showTop;
  final bool showBottom;
  final bool showScroll;
  final int maxRows;
  final int scrollMaxRows;
  final int topMaxRows;
  final int bottomMaxRows;
  final bool convertToSimplified;
  final double opacity;
  final bool bold;
  final double strokeWidth;
  final double shadow;
  final bool allowBlackBars;
  final double? videoAspectRatio;
  final double? viewportHeight;
  final double overlayTop;
  final double lineHeight;
  final bool avoidOverlap;
  final bool mergeDuplicates;
  final List<DanmakuFilterRule> filterRules;
  final int timeOffsetMilliseconds;

  @override
  State<CoveDanmakuOverlay> createState() => _CoveDanmakuOverlayState();
}

class _CoveDanmakuOverlayState extends State<CoveDanmakuOverlay> {
  late DanmakuSession _session;
  canvas_danmaku.DanmakuController<Object?>? _controller;
  Duration? _lastPosition;
  late double _speed;
  double _canvasWidth = 0;

  @override
  void initState() {
    super.initState();
    _session = DanmakuSession(_renderedComments);
    _speed = _normalSpeed(widget.speed);
  }

  @override
  void didUpdateWidget(covariant CoveDanmakuOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    final timelineChanged =
        oldWidget.timeOffsetMilliseconds != widget.timeOffsetMilliseconds;
    final contentChanged =
        !_sameComments(oldWidget.comments, widget.comments) ||
        oldWidget.mergeDuplicates != widget.mergeDuplicates ||
        oldWidget.convertToSimplified != widget.convertToSimplified ||
        !_sameRules(oldWidget.filterRules, widget.filterRules);
    if (timelineChanged) {
      _session = DanmakuSession(_renderedComments);
      _lastPosition = null;
      _controller?.clear();
    } else if (contentChanged) {
      _session = DanmakuSession(_renderedComments)..reset(widget.position);
    }
    final speed = _normalSpeed(widget.speed);
    if (speed != _speed) {
      _speed = speed;
    }
    if (_renderOptionsChanged(oldWidget)) {
      _controller?.updateOption(_option);
    }
    _syncClock();
  }

  bool _renderOptionsChanged(CoveDanmakuOverlay oldWidget) =>
      oldWidget.fontSize != widget.fontSize ||
      oldWidget.area != widget.area ||
      oldWidget.maxRows != widget.maxRows ||
      oldWidget.scrollMaxRows != widget.scrollMaxRows ||
      oldWidget.topMaxRows != widget.topMaxRows ||
      oldWidget.bottomMaxRows != widget.bottomMaxRows ||
      oldWidget.duration != widget.duration ||
      oldWidget.showTop != widget.showTop ||
      oldWidget.showBottom != widget.showBottom ||
      oldWidget.showScroll != widget.showScroll ||
      oldWidget.bold != widget.bold ||
      oldWidget.strokeWidth != widget.strokeWidth ||
      oldWidget.shadow != widget.shadow ||
      oldWidget.lineHeight != widget.lineHeight ||
      oldWidget.avoidOverlap != widget.avoidOverlap ||
      _normalSpeed(oldWidget.speed) != _speed;

  @override
  void dispose() {
    _controller?.clear();
    super.dispose();
  }

  double _normalSpeed(double speed) => speed.isFinite && speed > 0 ? speed : 1;

  List<DanmakuComment> get _renderedComments => DanmakuRenderPolicy.apply(
    widget.comments,
    timeOffsetMilliseconds: widget.timeOffsetMilliseconds,
    mergeDuplicates: widget.mergeDuplicates,
    convertToSimplified: widget.convertToSimplified,
    filterRules: widget.filterRules,
  );

  canvas_danmaku.DanmakuOption get _option => canvas_danmaku.DanmakuOption(
    fontSize: widget.fontSize.clamp(10, 48).toDouble(),
    fontWeight: widget.bold ? 6 : 4,
    area: 1,
    duration: widget.duration.clamp(4, 20).toDouble() / _speed,
    staticDuration:
        (widget.duration * .625).clamp(2.5, 12.5).toDouble() / _speed,
    hideTop: !widget.showTop,
    hideBottom: !widget.showBottom,
    hideScroll: !widget.showScroll,
    hideSpecial: true,
    strokeWidth: widget.strokeWidth,
    shadow: widget.shadow,
    lineHeight: widget.lineHeight,
    massiveMode: !widget.avoidOverlap,
    safeArea: _usesFullScreenSafeArea,
    static2Scroll: false,
  );

  double get _effectiveArea => widget.area.clamp(.2, 1).toDouble();

  bool get _usesFullScreenSafeArea =>
      _effectiveArea == 1 && widget.maxRows <= 0;

  bool _sameComments(List<DanmakuComment> left, List<DanmakuComment> right) {
    if (identical(left, right)) return true;
    if (left.length != right.length) return false;
    for (var index = 0; index < left.length; index++) {
      if (left[index] != right[index]) return false;
    }
    return true;
  }

  bool _sameRules(List<DanmakuFilterRule> left, List<DanmakuFilterRule> right) {
    if (left.length != right.length) return false;
    for (var index = 0; index < left.length; index++) {
      final first = left[index];
      final second = right[index];
      if (first.type != second.type || first.pattern != second.pattern) {
        return false;
      }
    }
    return true;
  }

  void _onController(canvas_danmaku.DanmakuController<Object?> controller) {
    _controller = controller;
    controller.updateOption(_option);
    _syncClock();
  }

  void _syncClock() {
    final controller = _controller;
    if (controller == null || !widget.enabled || widget.comments.isEmpty) {
      return;
    }
    final current = widget.position;
    final previous = _lastPosition;
    final jumped =
        previous == null ||
        current < previous ||
        (current - previous).abs() > const Duration(seconds: 2);
    if (jumped) {
      controller.clear();
      _repopulateAt(current);
    } else {
      _feedUntil(current);
    }
    _lastPosition = current;
    if (widget.playing) {
      controller.resume();
    } else {
      controller.pause();
    }
  }

  void _feedUntil(Duration position) {
    _session.consumeUntil(position, (comment) => _addComment(comment));
  }

  void _repopulateAt(Duration position) {
    final scrollLifetime = Duration(
      milliseconds: (_option.duration * 1000).round(),
    );
    final staticLifetime = Duration(
      milliseconds: (_option.staticDuration * 1000).round(),
    );
    final replayWindow = scrollLifetime > staticLifetime
        ? scrollLifetime
        : staticLifetime;
    final replayStart = position > replayWindow
        ? position - replayWindow
        : Duration.zero;
    _session.reset(replayStart);
    _session.consumeUntil(position + const Duration(milliseconds: 120), (
      comment,
    ) {
      final age = position > comment.start
          ? position - comment.start
          : Duration.zero;
      final lifetime = comment.type == DanmakuItemType.scroll
          ? scrollLifetime
          : staticLifetime;
      if (age < lifetime) _addComment(comment, elapsed: age);
    });
  }

  void _addComment(DanmakuComment comment, {Duration elapsed = Duration.zero}) {
    final controller = _controller;
    if (controller == null || comment.type == DanmakuItemType.special) return;
    final type = switch (comment.type) {
      DanmakuItemType.top => canvas_danmaku.DanmakuItemType.top,
      DanmakuItemType.bottom => canvas_danmaku.DanmakuItemType.bottom,
      _ => canvas_danmaku.DanmakuItemType.scroll,
    };
    final renderToken = Object();
    final accepted = controller.addDanmaku(
      canvas_danmaku.DanmakuContentItem<Object?>(
        comment.text,
        color: comment.color,
        type: type,
        extra: renderToken,
        count: comment.count,
        gradient: comment.gradient == null
            ? null
            : canvas_danmaku.DanmakuLinearGradient(
                angle: comment.gradient!.angle,
                stops: comment.gradient!.stops
                    .map(
                      (stop) => canvas_danmaku.DanmakuGradientStop(
                        position: stop.position,
                        color: stop.color,
                      ),
                    )
                    .toList(growable: false),
              ),
      ),
    );
    if (!accepted || _removeOutsideRowLimit(controller, type, renderToken)) {
      return;
    }
    if (elapsed > Duration.zero) {
      _restoreElapsedPosition(
        controller,
        renderToken,
        type: type,
        elapsed: elapsed,
      );
    }
  }

  bool _removeOutsideRowLimit(
    canvas_danmaku.DanmakuController<Object?> controller,
    canvas_danmaku.DanmakuItemType type,
    Object token,
  ) {
    final limit = switch (type) {
      canvas_danmaku.DanmakuItemType.scroll => widget.scrollMaxRows,
      canvas_danmaku.DanmakuItemType.top => widget.topMaxRows,
      canvas_danmaku.DanmakuItemType.bottom => widget.bottomMaxRows,
      canvas_danmaku.DanmakuItemType.special => 0,
    };
    if (limit <= 0) return false;
    if (type == canvas_danmaku.DanmakuItemType.scroll) {
      for (var index = 0; index < controller.scrollDanmaku.length; index++) {
        final track = controller.scrollDanmaku[index];
        final itemIndex = track.indexWhere(
          (item) => identical(item.content.extra, token),
        );
        if (itemIndex < 0) continue;
        if (index < limit) return false;
        track.removeAt(itemIndex).dispose();
        controller.updateOption(controller.option);
        return true;
      }
      return false;
    }
    for (var index = 0; index < controller.staticDanmaku.length; index++) {
      final item = controller.staticDanmaku[index];
      if (item == null || !identical(item.content.extra, token)) continue;
      final allowed = type == canvas_danmaku.DanmakuItemType.top
          ? index < limit
          : index >= controller.trackCount - limit;
      if (allowed) return false;
      item.dispose();
      controller.staticDanmaku[index] = null;
      controller.updateOption(controller.option);
      return true;
    }
    return false;
  }

  void _restoreElapsedPosition(
    canvas_danmaku.DanmakuController<Object?> controller,
    Object token, {
    required canvas_danmaku.DanmakuItemType type,
    required Duration elapsed,
    int attempts = 2,
  }) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !identical(controller, _controller)) return;
      final items = type == canvas_danmaku.DanmakuItemType.scroll
          ? controller.scrollDanmaku.expand((track) => track)
          : controller.staticDanmaku.whereType();
      final matches = items.where(
        (item) => identical(item.content.extra, token),
      );
      if (matches.isEmpty) return;
      final item = matches.first;
      if (item.drawTick == null || item.width <= 0) {
        if (attempts > 0) {
          _restoreElapsedPosition(
            controller,
            token,
            type: type,
            elapsed: elapsed,
            attempts: attempts - 1,
          );
        }
        return;
      }
      if (type == canvas_danmaku.DanmakuItemType.scroll) {
        final lifetimeMs = _option.duration * 1000;
        final progress = (elapsed.inMilliseconds / lifetimeMs).clamp(0.0, 1.0);
        item.xPosition = _canvasWidth - progress * (_canvasWidth + item.width);
      } else {
        item.drawTick = item.drawTick! - elapsed.inMilliseconds;
      }
      controller.updateOption(controller.option);
    });
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.enabled || widget.comments.isEmpty) {
      return const SizedBox.expand();
    }
    return IgnorePointer(
      child: Opacity(
        opacity: widget.opacity.clamp(0, 1).toDouble(),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final size = Size(constraints.maxWidth, constraints.maxHeight);
            if (size.isEmpty) return const SizedBox.expand();
            var region = Offset.zero & size;
            final aspect = widget.videoAspectRatio;
            final viewportHeight = widget.viewportHeight;
            if (!widget.allowBlackBars &&
                aspect != null &&
                aspect > 0 &&
                viewportHeight != null &&
                viewportHeight > 0) {
              final pictureWidth = size.width < viewportHeight * aspect
                  ? size.width
                  : viewportHeight * aspect;
              final pictureHeight = pictureWidth / aspect;
              final picture = Rect.fromLTWH(
                (size.width - pictureWidth) / 2,
                (viewportHeight - pictureHeight) / 2 - widget.overlayTop,
                pictureWidth,
                pictureHeight,
              );
              region = region.intersect(picture);
            }
            if (region.isEmpty) return const SizedBox.expand();
            _canvasWidth = region.width;
            final verticalOffset =
                region.height * widget.verticalPosition.clamp(0, .2).toDouble();
            final renderHeight = danmakuOverlayHeight(
              availableHeight: region.height - verticalOffset,
              area: _effectiveArea,
              fontSize: widget.fontSize,
              maxRows: 0,
              lineHeight: widget.lineHeight,
              strokeWidth: widget.strokeWidth,
            );
            return Stack(
              children: [
                Positioned(
                  left: region.left,
                  top: region.top + verticalOffset,
                  width: region.width,
                  height: renderHeight,
                  child: RepaintBoundary(
                    child: canvas_danmaku.DanmakuScreen<Object?>(
                      size: Size(region.width, renderHeight),
                      option: _option,
                      createdController: _onController,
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
}

/// Returns the actual canvas height used to limit all danmaku track types.
double danmakuOverlayHeight({
  required double availableHeight,
  required double area,
  required double fontSize,
  required int maxRows,
  double lineHeight = 1.6,
  double strokeWidth = 1.5,
}) {
  final boundedHeight = availableHeight.isFinite && availableHeight > 0
      ? availableHeight
      : 1.0;
  final areaHeight = boundedHeight * area.clamp(.2, 1).toDouble();
  if (maxRows <= 0) return areaHeight;
  final rowHeight = fontSize.clamp(10, 48) * lineHeight + strokeWidth;
  return (maxRows * rowHeight).clamp(1.0, areaHeight).toDouble();
}
