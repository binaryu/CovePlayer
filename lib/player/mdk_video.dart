import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import 'mdk_controller_stub.dart'
    if (dart.library.io) 'mdk_controller_io.dart'
    as implementation;
import 'native_video_controller.dart';
import '../core/storage/app_preferences.dart';
import 'playback_video_state.dart';
import 'player_engine.dart';
import 'subtitle_font_store.dart';
import 'subtitle_playback_policy.dart';

abstract class MdkVideoController implements NativeVideoController {
  factory MdkVideoController() => implementation.createMdkController();
  MdkVideoController.base();

  final textureId = ValueNotifier<int?>(null);
  final renderSize = ValueNotifier<Size?>(null);
  final snapshot = ValueNotifier<PlaybackVideoSnapshot?>(null);
  final tracks = ValueNotifier<PlaybackVideoTracks?>(null);
  final firstFrame = ValueNotifier<bool>(false);
  final subtitleText = ValueNotifier<String>('');

  bool get usesFlutterSubtitleOverlay;
  final errors = StreamController<String>.broadcast();
  final ended = StreamController<PlaybackUnexpectedEnd?>.broadcast();

  Future<void> open(
    PlayerSource source,
    Duration position,
    double speed,
    PlaybackPreferences preferences, {
    required double subtitleScale,
    required bool subtitleBold,
    required double subtitleBottomPadding,
    required Object owner,
    required bool ignoreInvalidCertificates,
    required Future<void> Function() beforePlay,
  });
  Future<void> release({Object? owner});
  void setSeekMode(SeekMode mode);
}

class MdkVideo extends StatefulWidget {
  const MdkVideo({
    super.key,
    required this.controller,
    required this.source,
    required this.startPosition,
    required this.speed,
    required this.resizeMode,
    required this.preferences,
    required this.subtitleScale,
    required this.subtitleBold,
    required this.subtitleBottomPadding,
    required this.ignoreInvalidCertificates,
    required this.beforePlay,
    required this.onSnapshot,
    required this.onTracks,
    required this.onFirstFrame,
    required this.onCompleted,
    required this.onUnexpectedEnd,
    required this.onError,
  });

  final MdkVideoController controller;
  final PlayerSource source;
  final Duration startPosition;
  final double speed;
  final String resizeMode;
  final PlaybackPreferences preferences;
  final double subtitleScale;
  final bool subtitleBold;
  final double subtitleBottomPadding;
  final bool ignoreInvalidCertificates;
  final Future<void> Function() beforePlay;
  final ValueChanged<PlaybackVideoSnapshot> onSnapshot;
  final ValueChanged<PlaybackVideoTracks> onTracks;
  final VoidCallback onFirstFrame;
  final VoidCallback onCompleted;
  final ValueChanged<PlaybackUnexpectedEnd> onUnexpectedEnd;
  final ValueChanged<String> onError;

  @override
  State<MdkVideo> createState() => _MdkVideoState();
}

class _MdkVideoState extends State<MdkVideo> {
  final Object _owner = Object();
  late final MdkVideoController _controller;
  final List<StreamSubscription<dynamic>> _subscriptions = [];
  var _customSubtitleFontLoaded = false;

  @override
  void initState() {
    super.initState();
    _controller = widget.controller;
    unawaited(_loadCustomSubtitleFont());
    _controller.snapshot.addListener(_onSnapshot);
    _controller.tracks.addListener(_onTracks);
    _controller.firstFrame.addListener(_onFirstFrame);
    _subscriptions.add(_controller.errors.stream.listen(widget.onError));
    _subscriptions.add(
      _controller.ended.stream.listen((end) {
        if (end == null) {
          widget.onCompleted();
        } else {
          widget.onUnexpectedEnd(end);
        }
      }),
    );
    unawaited(_open());
  }

  Future<void> _open() async {
    try {
      await _controller.open(
        widget.source,
        widget.startPosition,
        widget.speed,
        widget.preferences,
        subtitleScale: widget.subtitleScale,
        subtitleBold: widget.subtitleBold,
        subtitleBottomPadding: widget.subtitleBottomPadding,
        owner: _owner,
        ignoreInvalidCertificates: widget.ignoreInvalidCertificates,
        beforePlay: widget.beforePlay,
      );
    } on Object catch (error) {
      if (mounted) widget.onError(error.toString());
    }
  }

  void _onSnapshot() {
    final value = _controller.snapshot.value;
    if (mounted && value != null) widget.onSnapshot(value);
  }

  void _onTracks() {
    final value = _controller.tracks.value;
    if (mounted && value != null) widget.onTracks(value);
  }

  void _onFirstFrame() {
    if (mounted && _controller.firstFrame.value) widget.onFirstFrame();
  }

  Future<void> _loadCustomSubtitleFont() async {
    final path = widget.preferences.subtitleFontPath;
    final loaded = await SubtitleFontRuntime.load(path);
    if (!mounted || widget.preferences.subtitleFontPath != path) return;
    setState(() => _customSubtitleFontLoaded = loaded);
  }

  @override
  void didUpdateWidget(covariant MdkVideo oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.preferences.subtitleFontPath !=
        widget.preferences.subtitleFontPath) {
      unawaited(_loadCustomSubtitleFont());
    }
  }

  Color _subtitleColor() {
    final source = Color(widget.preferences.subtitleColor);
    final opacity = widget.preferences.subtitleOpacity
        .clamp(0.0, 1.0)
        .toDouble();
    return Color.fromARGB(
      (source.a * 255 * opacity).round().clamp(0, 255).toInt(),
      (source.r * 255).round().clamp(0, 255).toInt(),
      (source.g * 255).round().clamp(0, 255).toInt(),
      (source.b * 255).round().clamp(0, 255).toInt(),
    );
  }

  List<Shadow> _subtitleShadows() {
    final opacity = widget.preferences.subtitleOpacity
        .clamp(0.0, 1.0)
        .toDouble();
    final black = Color.fromARGB((255 * opacity).round(), 0, 0, 0);
    final outline = widget.preferences.subtitleOutlineSize
        .clamp(0.0, 8.0)
        .toDouble();
    final shadow = widget.preferences.subtitleShadowOffset
        .clamp(0.0, 8.0)
        .toDouble();
    return [
      if (outline > 0 || shadow > 0)
        Shadow(
          color: black,
          offset: Offset(0, shadow),
          blurRadius: outline / 2,
        ),
    ];
  }

  Widget _buildSubtitleOverlay(BuildContext context, String text) {
    if (!_controller.usesFlutterSubtitleOverlay || text.isEmpty) {
      return const SizedBox.shrink();
    }
    final size = MediaQuery.sizeOf(context);
    final textScaleFactor = math.sqrt(
      (size.width * size.height / (1920.0 * 1080.0)).clamp(0.0, 1.0).toDouble(),
    );
    return Positioned.fill(
      top: size.height * widget.preferences.subtitleTopPadding,
      child: IgnorePointer(
        child: Align(
          alignment: Alignment(0, 1 - 2 * widget.subtitleBottomPadding),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: Color(widget.preferences.subtitleBackgroundColor)
                    .withValues(
                      alpha: widget.preferences.subtitleBackgroundOpacity,
                    ),
                borderRadius: BorderRadius.circular(3),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                child: Text(
                  text,
                  textAlign: TextAlign.center,
                  textScaler: TextScaler.linear(textScaleFactor),
                  style: TextStyle(
                    color: _subtitleColor(),
                    fontFamily: _customSubtitleFontLoaded
                        ? SubtitleFontRuntime.family
                        : SubtitlePlaybackPolicy.fallbackFontFamily,
                    fontSize: 55 * widget.subtitleScale,
                    fontWeight: widget.subtitleBold ? FontWeight.bold : null,
                    height: 1.25,
                    shadows: _subtitleShadows(),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  void dispose() {
    _controller.snapshot.removeListener(_onSnapshot);
    _controller.tracks.removeListener(_onTracks);
    _controller.firstFrame.removeListener(_onFirstFrame);
    for (final subscription in _subscriptions) {
      unawaited(subscription.cancel());
    }
    unawaited(_controller.release(owner: _owner));
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<int?>(
    valueListenable: _controller.textureId,
    builder: (context, texture, _) {
      if (texture == null) return const SizedBox.expand();
      final size = _controller.renderSize.value ?? const Size(16, 9);
      return Stack(
        fit: StackFit.expand,
        children: [
          ClipRect(
            child: FittedBox(
              fit: switch (widget.resizeMode) {
                'fill' => BoxFit.cover,
                'original' => BoxFit.fitWidth,
                'stretch' => BoxFit.fill,
                _ => BoxFit.contain,
              },
              child: SizedBox(
                width: size.width,
                height: size.height,
                child: Texture(textureId: texture),
              ),
            ),
          ),
          if (_controller.usesFlutterSubtitleOverlay)
            ValueListenableBuilder<String>(
              valueListenable: _controller.subtitleText,
              builder: (context, text, _) =>
                  _buildSubtitleOverlay(context, text),
            ),
        ],
      );
    },
  );
}
