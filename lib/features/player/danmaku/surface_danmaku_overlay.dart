import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../app/cove_feedback.dart';
import '../../../app/cove_localizations.dart';
import '../../../player/platform_channel_contract.dart';
import 'cove_danmaku_overlay.dart';
import 'danmaku_models.dart';
import 'danmaku_render_policy.dart';

/// Sends the playback clock and filtered comments to an Android SurfaceView.
/// No Flutter canvas is involved in this rendering path.
class SurfaceDanmakuOverlay extends StatefulWidget {
  const SurfaceDanmakuOverlay({
    super.key,
    required this.comments,
    required this.position,
    required this.playing,
    this.speed = 1,
    this.duration = 8,
    this.enabled = true,
    this.fontSize = 18,
    this.area = .82,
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
  State<SurfaceDanmakuOverlay> createState() => _SurfaceDanmakuOverlayState();
}

class _SurfaceDanmakuOverlayState extends State<SurfaceDanmakuOverlay> {
  MethodChannel? _channel;
  late List<DanmakuComment> _renderedComments = _filterComments();
  bool _sendComments = true;
  bool _reportedError = false;

  List<DanmakuComment> _filterComments() => DanmakuRenderPolicy.apply(
    widget.comments,
    timeOffsetMilliseconds: widget.timeOffsetMilliseconds,
    mergeDuplicates: widget.mergeDuplicates,
    convertToSimplified: widget.convertToSimplified,
    filterRules: widget.filterRules,
  );

  @override
  void didUpdateWidget(covariant SurfaceDanmakuOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_sameComments(oldWidget.comments, widget.comments) ||
        oldWidget.timeOffsetMilliseconds != widget.timeOffsetMilliseconds ||
        oldWidget.mergeDuplicates != widget.mergeDuplicates ||
        oldWidget.convertToSimplified != widget.convertToSimplified ||
        !_sameRules(oldWidget.filterRules, widget.filterRules)) {
      _renderedComments = _filterComments();
      _sendComments = true;
    }
    _sync();
  }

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
      if (left[index].type != right[index].type ||
          left[index].pattern != right[index].pattern) {
        return false;
      }
    }
    return true;
  }

  void _sync() {
    final channel = _channel;
    if (channel == null) return;
    final includeComments = _sendComments;
    _sendComments = false;
    unawaited(
      channel
          .invokeMethod<void>('update', {
            if (includeComments)
              'comments': _renderedComments
                  .map(
                    (comment) => {
                      'timeMs': comment.start.inMilliseconds,
                      'text': comment.text,
                      'type': comment.type.name,
                      'color': comment.color.toARGB32(),
                      'count': comment.count ?? 1,
                      if (comment.gradient case final gradient?)
                        'gradient': {
                          'angle': gradient.angle,
                          'stops': gradient.stops
                              .map(
                                (stop) => {
                                  'position': stop.position,
                                  'color': stop.color.toARGB32(),
                                },
                              )
                              .toList(),
                        },
                    },
                  )
                  .toList(),
            'positionMs': widget.position.inMilliseconds,
            'playing': widget.playing && widget.enabled,
            'speed': widget.speed,
            'duration': widget.duration,
            'fontSize': widget.fontSize,
            'opacity': widget.opacity,
            'bold': widget.bold,
            'strokeWidth': widget.strokeWidth,
            'shadow': widget.shadow,
            'lineHeight': widget.lineHeight,
            'avoidOverlap': widget.avoidOverlap,
            'showScroll': widget.showScroll,
            'showTop': widget.showTop,
            'showBottom': widget.showBottom,
            'scrollMaxRows': widget.scrollMaxRows,
            'topMaxRows': widget.topMaxRows,
            'bottomMaxRows': widget.bottomMaxRows,
          })
          .catchError((Object error) {
            if (mounted && !_reportedError) {
              _reportedError = true;
              showCoveFeedback(
                context,
                context.l10n.text('SurfaceView 弹幕渲染失败'),
              );
            }
          }),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.enabled || widget.comments.isEmpty) {
      _channel = null;
      return const SizedBox.expand();
    }
    return IgnorePointer(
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
            region = region.intersect(
              Rect.fromLTWH(
                (size.width - pictureWidth) / 2,
                (viewportHeight - pictureHeight) / 2 - widget.overlayTop,
                pictureWidth,
                pictureHeight,
              ),
            );
          }
          if (region.isEmpty) return const SizedBox.expand();
          final verticalOffset =
              region.height * widget.verticalPosition.clamp(0, .2).toDouble();
          final renderHeight = danmakuOverlayHeight(
            availableHeight: region.height - verticalOffset,
            area: widget.area,
            fontSize: widget.fontSize,
            maxRows: widget.maxRows,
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
                child: AndroidView(
                  viewType: CovePlatformChannels.danmakuSurfaceViewType,
                  onPlatformViewCreated: (id) {
                    _channel = MethodChannel(
                      '${CovePlatformChannels.danmakuSurfaceViewType}/$id',
                    );
                    _sendComments = true;
                    _sync();
                  },
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
