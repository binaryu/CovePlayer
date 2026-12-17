import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show defaultTargetPlatform, kIsWeb;
import 'package:flutter/scheduler.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';

import '../app/cove_cupertino_scope.dart';
import '../app/device_capabilities.dart';
import '../core/diagnostics/runtime_diagnostic_log.dart';
import '../core/storage/app_preferences.dart';

enum AppleMaterialPath {
  solid,
  frosted,
  frostedLiquidFallback,
  lightweightGlass,
  opticalCompositor,
}

abstract final class AppleMaterialDiagnostics {
  // Build-only trial controls: no user preference keys or source versions change.
  static const trial = String.fromEnvironment('COVE_APPLE_MATERIAL_TRIAL');
  static const traceFrames = bool.fromEnvironment('COVE_APPLE_PERF_TRACE');
  static final ValueNotifier<Map<String, AppleMaterialPath>> paths =
      ValueNotifier(const <String, AppleMaterialPath>{});
  // 独立于日志分类/增强开关的有界当前快照，不含服务器或媒体身份。
  static final ValueNotifier<Map<String, Map<String, Object?>>> snapshots =
      ValueNotifier(const <String, Map<String, Object?>>{});
  static final Map<String, String> _published = {};
  static bool _tracing = false;
  static int _window = 0;
  // 普通 Release 也可临时取证，不持久化或替用户改材质偏好。
  static final ValueNotifier<bool> frameTracing = ValueNotifier(traceFrames);
  static Timer? _traceExpiry;

  static void setFrameTracing(bool enabled) {
    _traceExpiry?.cancel();
    frameTracing.value = enabled;
    if (enabled) {
      _traceExpiry = Timer(const Duration(minutes: 15), () {
        frameTracing.value = false;
      });
    }
  }

  static void publishHomeScroll({
    required String behavior,
    required String backgroundStyle,
    required bool collapsed,
    required double pixels,
    required String trigger,
  }) {
    final fields = <String, Object?>{
      'bottom_bar_behavior': behavior,
      'background_style': backgroundStyle,
      'collapsed_requested': collapsed,
      'visible_shape': behavior == 'alwaysVisible' || !collapsed
          ? 'expanded'
          : behavior == 'hide'
          ? 'hidden'
          : 'two_orbs',
      'scroll_pixels': pixels,
      'trigger': trigger,
    };
    snapshots.value = Map.unmodifiable({
      ...snapshots.value,
      'home-scroll': Map<String, Object?>.unmodifiable(fields),
    });
    RuntimeDiagnosticLog.instance.record(
      level: RuntimeDiagnosticLevel.info,
      category: RuntimeDiagnosticCategory.platform,
      event: 'apple_home_scroll',
      fields: fields,
    );
  }

  static void publish(
    String role,
    AppleMaterialPath path,
    String reason,
    Rect? rect, {
    required String requestedMaterial,
    required double pixelRatio,
    required bool shaderAssetsReady,
    required bool shaderAssetsFailed,
    required bool shaderFilterSupported,
    required bool premiumRenderNodePresent,
  }) {
    final signature =
        '$path|$reason|$rect|$pixelRatio|$requestedMaterial|'
        '$shaderAssetsReady|$shaderAssetsFailed|$premiumRenderNodePresent';
    if (_published[role] == signature) return;
    _published[role] = signature;
    paths.value = Map.unmodifiable({...paths.value, role: path});
    final optical = path == AppleMaterialPath.opticalCompositor;
    final fields = <String, Object?>{
      'role': role,
      'path': path.name,
      'reason': reason,
      'trial': trial.isEmpty ? 'none' : trial,
      'requested_material': requestedMaterial,
      'active_backend': optical
          ? (premiumRenderNodePresent
                ? 'premium_renderer_present'
                : 'premium_widget_pending')
          : path == AppleMaterialPath.lightweightGlass
          ? 'standard_shader'
          : path == AppleMaterialPath.solid
          ? 'solid'
          : 'backdrop_blur',
      'premium_branch_selected': optical,
      'premium_render_node_present': premiumRenderNodePresent,
      'shader_filter_supported': shaderFilterSupported,
      'shader_assets_loaded': shaderAssetsReady,
      'shader_assets_failed': shaderAssetsFailed,
      'source': optical ? 'engineBackdrop' : 'none',
      'rect_logical': rect == null
          ? 'unavailable'
          : '${rect.left.toStringAsFixed(1)},${rect.top.toStringAsFixed(1)},'
                '${rect.width.toStringAsFixed(1)},${rect.height.toStringAsFixed(1)}',
      'pixel_ratio': pixelRatio,
      'coordinate_space': 'flutter_view_global_logical',
      'dart_capture_count': 0,
      'dart_capture_generation': 'not_applicable',
      'engine_generation': optical ? 'unknown_not_exposed' : 'not_applicable',
      'child_order': optical ? 'above_backdrop' : 'normal',
      'optical_effect_verified': false,
      'acceptance': 'not_validated',
    };
    snapshots.value = Map.unmodifiable({
      ...snapshots.value,
      role: Map<String, Object?>.unmodifiable(fields),
    });
    RuntimeDiagnosticLog.instance.record(
      level: RuntimeDiagnosticLevel.info,
      category: RuntimeDiagnosticCategory.platform,
      event: 'apple_material_path',
      fields: fields,
    );
  }

  /// Explicitly instrumented 10-second windows begin on a real scroll start.
  /// The exported values are observations, never an automatic performance pass.
  static void beginScrollWindow(BuildContext context) {
    if (!frameTracing.value || _tracing) return;
    _tracing = true;
    final window = ++_window;
    final view = View.of(context);
    final hz = view.display.refreshRate;
    final rates = <double>{hz};
    final observedPaths = <String>{};
    final budget = hz > 0 ? 1000 / hz : null;
    final path = paths.value['navigation-dock']?.name ?? 'unknown';
    observedPaths.add(path);
    final frames = <ui.FrameTiming>[];
    void receive(List<ui.FrameTiming> values) {
      rates.add(view.display.refreshRate);
      observedPaths.add(paths.value['navigation-dock']?.name ?? 'unknown');
      if (frames.length < 4096) {
        frames.addAll(values.take(4096 - frames.length));
      }
    }

    SchedulerBinding.instance.addTimingsCallback(receive);
    RuntimeDiagnosticLog.instance.record(
      level: RuntimeDiagnosticLevel.info,
      category: RuntimeDiagnosticCategory.platform,
      event: 'apple_frame_window_start',
      fields: {'window': window, 'path': path, 'refresh_hz': hz, 'seconds': 10},
    );
    Timer(const Duration(seconds: 10), () {
      SchedulerBinding.instance.removeTimingsCallback(receive);
      _tracing = false;
      rates.add(view.display.refreshRate);
      observedPaths.add(paths.value['navigation-dock']?.name ?? 'unknown');
      final stableRate = rates.length == 1 && hz > 0;
      final builds =
          frames.map((f) => f.buildDuration.inMicroseconds / 1000).toList()
            ..sort();
      final rasters =
          frames.map((f) => f.rasterDuration.inMicroseconds / 1000).toList()
            ..sort();
      double? percentile(List<double> values, double p) => values.isEmpty
          ? null
          : values[((values.length * p).ceil() - 1).clamp(
              0,
              values.length - 1,
            )];
      RuntimeDiagnosticLog.instance.record(
        level: RuntimeDiagnosticLevel.info,
        category: RuntimeDiagnosticCategory.platform,
        event: 'apple_frame_window',
        fields: {
          'window': window,
          'path': path,
          'path_end': paths.value['navigation-dock']?.name ?? 'unknown',
          'mixed_material': observedPaths.length > 1,
          'frames': frames.length,
          'frame_limit_reached': frames.length >= 4096,
          'refresh_hz': hz,
          'refresh_hz_samples': rates.join(','),
          'refresh_rate_changed': !stableRate,
          'refresh_rate_source': 'flutter_display_callback_samples',
          'renderer': 'unknown_not_exposed',
          'physical_width': view.physicalSize.width,
          'physical_height': view.physicalSize.height,
          'pixel_ratio': view.devicePixelRatio,
          'budget_ms': stableRate ? budget : null,
          'budget_status': stableRate
              ? 'sampled_rate_requires_device_confirmation'
              : 'unstable_or_unknown_rate',
          'build_p50_ms': percentile(builds, .50),
          'build_p95_ms': percentile(builds, .95),
          'build_p99_ms': percentile(builds, .99),
          'raster_p50_ms': percentile(rasters, .50),
          'raster_p95_ms': percentile(rasters, .95),
          'raster_p99_ms': percentile(rasters, .99),
          'build_over_budget': !stableRate || budget == null
              ? null
              : builds.where((v) => v > budget).length,
          'raster_over_budget': !stableRate || budget == null
              ? null
              : rasters.where((v) => v > budget).length,
          'baseline_comparison': 'not_evaluated',
        },
      );
    });
  }
}

class AppleMaterialDroplet {
  const AppleMaterialDroplet({required this.rect, required this.blend});

  final Rect rect;
  final double blend;
}

class AppleMaterialSurface extends StatefulWidget {
  const AppleMaterialSurface({
    super.key,
    required this.role,
    required this.child,
    required this.borderRadius,
    required this.fillColor,
    required this.borderColor,
    this.forceSolid = false,
    this.allowLiquid = true,
    this.elevated = false,
    this.allowLargeCorners = false,
    this.blur = 12,
    this.droplet,
    this.brightness,
  });

  final String role;
  final Widget child;
  final BorderRadius borderRadius;
  final Color fillColor;
  final Color borderColor;
  final bool forceSolid;
  final bool allowLiquid;
  final bool elevated;
  final bool allowLargeCorners;
  final double blur;
  final AppleMaterialDroplet? droplet;
  final Brightness? brightness;

  @override
  State<AppleMaterialSurface> createState() => _AppleMaterialSurfaceState();
}

class _AppleMaterialSurfaceState extends State<AppleMaterialSurface> {
  static Future<bool>? _premiumLoad;
  bool _premiumReady = false;
  bool _premiumFailed = false;
  bool _premiumLoading = false;
  AppPreferences? _preferences;
  CupertinoGlassStyle? _lastGlassStyle;
  CupertinoGlassIntensity? _lastGlassIntensity;
  Timer? _postflightTimer;
  AppleMaterialPath? _diagnosticPath;
  int _postflightAttempts = 0;

  bool get _supported =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS) &&
      ui.ImageFilter.isShaderFilterSupported;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final preferences = CoveCupertinoGeneralScope.maybeOf(context);
    if (!identical(_preferences, preferences)) {
      _preferences?.removeListener(_onPreferencesChanged);
      _preferences = preferences;
      _lastGlassStyle = preferences?.cupertinoGlassStyle;
      _lastGlassIntensity = preferences?.cupertinoGlassIntensity;
      _preferences?.addListener(_onPreferencesChanged);
    }
    _startPremiumIfNeeded();
  }

  @override
  void didUpdateWidget(covariant AppleMaterialSurface oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.allowLiquid != widget.allowLiquid ||
        oldWidget.droplet != widget.droplet) {
      _startPremiumIfNeeded();
    }
  }

  void _onPreferencesChanged() {
    final style = _preferences?.cupertinoGlassStyle;
    final intensity = _preferences?.cupertinoGlassIntensity;
    if (style == _lastGlassStyle && intensity == _lastGlassIntensity) return;
    _lastGlassStyle = style;
    _lastGlassIntensity = intensity;
    _startPremiumIfNeeded();
    if (mounted) setState(() {});
  }

  bool get _needsPremium =>
      _preferences?.cupertinoGlassIntensity ==
          CupertinoGlassIntensity.extreme ||
      (widget.droplet != null && !widget.droplet!.rect.isEmpty);

  void _startPremiumIfNeeded() {
    if (!widget.allowLiquid ||
        !_needsPremium ||
        !_supported ||
        _premiumReady ||
        _premiumFailed ||
        _premiumLoading ||
        _preferences?.cupertinoGlassStyle != CupertinoGlassStyle.liquid) {
      return;
    }
    _premiumLoading = true;
    unawaited(_preparePremium());
  }

  @override
  void dispose() {
    _preferences?.removeListener(_onPreferencesChanged);
    _postflightTimer?.cancel();
    super.dispose();
  }

  bool _containsPremiumNode(RenderObject root) {
    // Diagnostic-only for the pinned MIT renderer; never used to enable glass.
    if (root.runtimeType.toString() == 'RenderLiquidGlassLayer') return true;
    var found = false;
    root.visitChildren((child) {
      if (!found) found = _containsPremiumNode(child);
    });
    return found;
  }

  void _publishPath(AppleMaterialPath path, String reason, String requested) {
    // 旧浮层共用角色名，不能相互覆盖单实例快照。
    if (!mounted ||
        _diagnosticPath != path ||
        widget.role == 'cupertino-floating') {
      return;
    }
    final root = context.findRenderObject();
    final rect = root is RenderBox && root.attached && root.hasSize
        ? root.localToGlobal(Offset.zero) & root.size
        : null;
    final premiumNode =
        path == AppleMaterialPath.opticalCompositor &&
        root != null &&
        _containsPremiumNode(root);
    AppleMaterialDiagnostics.publish(
      widget.role,
      path,
      reason,
      rect,
      requestedMaterial: requested,
      pixelRatio: MediaQuery.devicePixelRatioOf(context),
      shaderAssetsReady: _premiumReady,
      shaderAssetsFailed: _premiumFailed,
      shaderFilterSupported: _supported,
      premiumRenderNodePresent: premiumNode,
    );
    if (path == AppleMaterialPath.opticalCompositor &&
        !premiumNode &&
        _postflightAttempts < 3) {
      _postflightAttempts++;
      _postflightTimer?.cancel();
      _postflightTimer = Timer(
        const Duration(milliseconds: 250),
        () => _publishPath(path, reason, requested),
      );
    }
  }

  Future<void> _preparePremium() async {
    final ready = await (_premiumLoad ??= _loadPremiumAssets());
    if (!mounted) return;
    setState(() {
      _premiumLoading = false;
      _premiumReady = ready;
      _premiumFailed = !ready;
    });
  }

  static Future<bool> _loadPremiumAssets() async {
    try {
      // MIT liquid_glass_widgets renderer/engine attribution remains in its
      // package. Load the real premium programs; do not trust swallowed warmup.
      await Future.wait([
        ui.FragmentProgram.fromAsset(
          'packages/liquid_glass_widgets/shaders/liquid_glass_render.frag',
        ),
        ui.FragmentProgram.fromAsset(
          'packages/liquid_glass_widgets/shaders/liquid_glass_geometry_blended.frag',
        ),
      ]);
      return true;
    } on Object catch (error) {
      RuntimeDiagnosticLog.instance.record(
        level: RuntimeDiagnosticLevel.warning,
        category: RuntimeDiagnosticCategory.platform,
        event: 'apple_glass_shader_unavailable',
        fields: {'error_type': error.runtimeType},
      );
      return false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final noGlass =
        _preferences?.cupertinoGlassStyle == CupertinoGlassStyle.none;
    final extreme =
        _preferences?.cupertinoGlassIntensity ==
        CupertinoGlassIntensity.extreme;
    final requestedLiquid =
        widget.allowLiquid &&
        _preferences?.cupertinoGlassStyle == CupertinoGlassStyle.liquid;
    final trial = widget.role == 'navigation-dock'
        ? AppleMaterialDiagnostics.trial
        : '';
    final reduceEffects =
        widget.forceSolid ||
        DeviceCapabilities.prefersReducedEffects ||
        MediaQuery.highContrastOf(context) ||
        GlassAccessibilityData.of(context).reduceTransparency;
    final optical =
        requestedLiquid &&
        _supported &&
        coveCupertinoGlassShadersReady &&
        (!_needsPremium || _premiumReady) &&
        !reduceEffects &&
        trial != 'solid' &&
        trial != 'frosted';
    final path = noGlass || reduceEffects || trial == 'solid'
        ? AppleMaterialPath.solid
        : optical
        ? (_needsPremium
              ? AppleMaterialPath.opticalCompositor
              : AppleMaterialPath.lightweightGlass)
        : trial == 'frosted' || !requestedLiquid
        ? AppleMaterialPath.frosted
        : AppleMaterialPath.frostedLiquidFallback;
    final reason = noGlass
        ? 'none_preference'
        : reduceEffects
        ? 'accessibility_or_force_solid'
        : trial == 'solid' || trial == 'frosted'
        ? 'explicit_build_trial'
        : optical
        ? (_needsPremium ? 'premium_engine_backdrop' : 'standard_shader')
        : requestedLiquid
        ? (!_supported
              ? 'shader_filter_unsupported'
              : !coveCupertinoGlassShadersReady
              ? 'glass_initialization_failed'
              : _premiumFailed
              ? 'premium_asset_load_failed'
              : 'premium_assets_pending')
        : 'frosted_preference';
    if (_diagnosticPath != path) {
      _diagnosticPath = path;
      _postflightAttempts = 0;
      _postflightTimer?.cancel();
    }
    final requested = noGlass
        ? 'none'
        : requestedLiquid
        ? 'liquid'
        : 'frosted';
    if (widget.role != 'cupertino-floating') {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _publishPath(path, reason, requested);
      });
    }

    final droplet = widget.droplet;
    if (droplet != null && !droplet.rect.isEmpty) {
      return _buildDropletSurface(
        droplet,
        path,
        optical,
        extreme,
        widget.elevated && !reduceEffects && !optical,
      );
    }

    final dark =
        (widget.brightness ?? Theme.of(context).brightness) == Brightness.dark;
    final allowTranslucentSolid =
        widget.role == 'navigation-dock' || widget.role == 'home-source';
    final frosted =
        path == AppleMaterialPath.frosted ||
        path == AppleMaterialPath.frostedLiquidFallback;
    final content = DecoratedBox(
      decoration: BoxDecoration(
        color: path == AppleMaterialPath.solid
            ? widget.fillColor.withValues(
                alpha: allowTranslucentSolid
                    ? math.max(widget.fillColor.a, 0.86)
                    : 1.0,
              )
            : optical
            ? widget.fillColor.withValues(alpha: widget.fillColor.a * .34)
            : widget.fillColor,
        gradient: frosted
            ? LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: dark
                    ? const [Color(0x1FFFFFFF), Color(0x05FFFFFF)]
                    : const [Color(0x36FFFFFF), Color(0x08FFFFFF)],
              )
            : null,
        borderRadius: widget.borderRadius,
        border: Border.all(
          color: widget.borderColor,
          width: path == AppleMaterialPath.solid ? 0.5 : 0.75,
        ),
      ),
      child: widget.child,
    );
    Widget surface;
    if (optical) {
      surface = AdaptiveGlass(
        quality: extreme ? GlassQuality.premium : GlassQuality.standard,
        useOwnLayer: extreme,
        allowElevation: false,
        isInteractive: true,
        shape: LiquidRoundedSuperellipse(
          borderRadius: widget.allowLargeCorners
              ? widget.borderRadius.topLeft.x
              : widget.borderRadius.topLeft.x.clamp(0.0, 32.0),
        ),
        settings: LiquidGlassSettings(
          glassColor: widget.fillColor.withValues(alpha: .16),
          blur: widget.blur.clamp(4.0, 16.0) * (extreme ? .75 : .5),
          thickness: extreme ? 28 : 18,
          refractiveIndex: extreme ? 1.24 : 1.12,
          lightIntensity: extreme ? .4 : .2,
          saturation: extreme ? 1.12 : 1.04,
          chromaticAberration: extreme ? .015 : .004,
          shadowElevation: widget.elevated ? .35 : 0,
        ),
        clipBehavior: Clip.antiAlias,
        child: content,
      );
    } else {
      surface = ClipRSuperellipse(
        borderRadius: widget.borderRadius,
        child: path == AppleMaterialPath.solid
            ? content
            : BackdropFilter.grouped(
                filter: ui.ImageFilter.blur(
                  sigmaX: widget.blur,
                  sigmaY: widget.blur,
                  tileMode: TileMode.clamp,
                ),
                child: content,
              ),
      );
    }
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: widget.borderRadius,
        boxShadow: widget.elevated && !reduceEffects && !optical
            ? const [
                BoxShadow(
                  color: Color(0x18000000),
                  blurRadius: 18,
                  offset: Offset(0, 6),
                ),
              ]
            : const [],
      ),
      child: surface,
    );
  }

  Widget _buildDropletSurface(
    AppleMaterialDroplet droplet,
    AppleMaterialPath path,
    bool optical,
    bool extreme,
    bool shadow,
  ) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final rect = droplet.rect;
        final margin = droplet.blend * .25;
        final insets = EdgeInsets.fromLTRB(
          math.max(0, margin - rect.left),
          math.max(0, margin - rect.top),
          math.max(0, rect.right + margin - constraints.maxWidth),
          math.max(0, rect.bottom + margin - constraints.maxHeight),
        );
        final clipper = _AppleMaterialDropletClipper(
          droplet: rect.shift(Offset(insets.left, insets.top)),
          blend: droplet.blend,
          cornerRadius: widget.borderRadius.topLeft.x,
          insets: insets,
        );
        final fillColor = path == AppleMaterialPath.solid
            ? widget.fillColor.withValues(alpha: 1)
            : widget.fillColor;
        final Widget background;
        if (optical) {
          background = Stack(
            fit: StackFit.expand,
            children: [
              LiquidGlassLayer(
                settings: LiquidGlassSettings(
                  glassColor: widget.fillColor.withValues(alpha: .16),
                  blur: widget.blur.clamp(4.0, 16.0) * (extreme ? .75 : .5),
                  thickness: extreme ? 28 : 18,
                  refractiveIndex: extreme ? 1.24 : 1.12,
                  lightIntensity: extreme ? .4 : .2,
                  saturation: extreme ? 1.12 : 1.04,
                  chromaticAberration: extreme ? .015 : .004,
                  shadowElevation: widget.elevated ? .35 : 0,
                ),
                child: LiquidGlassBlendGroup(
                  blend: droplet.blend.clamp(.01, 28),
                  child: Stack(
                    children: [
                      Positioned(
                        left: insets.left,
                        top: insets.top,
                        right: insets.right,
                        bottom: insets.bottom,
                        child: AdaptiveGlass.grouped(
                          quality: GlassQuality.premium,
                          shape: LiquidRoundedSuperellipse(
                            borderRadius: widget.borderRadius.topLeft.x,
                          ),
                          child: const SizedBox.expand(),
                        ),
                      ),
                      Positioned(
                        left: clipper.droplet.left,
                        top: clipper.droplet.top,
                        width: clipper.droplet.width,
                        height: clipper.droplet.height,
                        child: AdaptiveGlass.grouped(
                          quality: GlassQuality.premium,
                          shape: LiquidRoundedSuperellipse(
                            borderRadius: clipper.droplet.shortestSide / 2,
                          ),
                          child: const SizedBox.expand(),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              ClipPath(
                clipper: clipper,
                child: ColoredBox(
                  color: widget.fillColor.withValues(
                    alpha: widget.fillColor.a * .55,
                  ),
                ),
              ),
            ],
          );
        } else {
          background = ClipPath(
            clipper: clipper,
            child: path == AppleMaterialPath.solid
                ? ColoredBox(color: fillColor)
                : BackdropFilter.grouped(
                    filter: ui.ImageFilter.blur(
                      sigmaX: widget.blur,
                      sigmaY: widget.blur,
                      tileMode: TileMode.clamp,
                    ),
                    child: ColoredBox(color: fillColor),
                  ),
          );
        }
        return Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned(
              left: -insets.left,
              top: -insets.top,
              right: -insets.right,
              bottom: -insets.bottom,
              child: IgnorePointer(
                child: CustomPaint(
                  painter: shadow
                      ? _AppleMaterialDropletPainter(clipper, shadow: true)
                      : null,
                  foregroundPainter: _AppleMaterialDropletPainter(
                    clipper,
                    borderColor: widget.borderColor,
                  ),
                  child: background,
                ),
              ),
            ),
            ClipRSuperellipse(
              borderRadius: widget.borderRadius,
              child: widget.child,
            ),
          ],
        );
      },
    );
  }
}

class _AppleMaterialDropletClipper extends CustomClipper<Path> {
  _AppleMaterialDropletClipper({
    required this.droplet,
    required this.blend,
    required this.cornerRadius,
    required this.insets,
  });

  final Rect droplet;
  final double blend;
  final double cornerRadius;
  final EdgeInsets insets;
  Size? _cachedSize;
  Path? _cachedPath;
  bool _singleOutline = false;

  @override
  Path getClip(Size size) {
    if (_cachedSize == size) return _cachedPath!;
    _cachedSize = size;
    return _cachedPath = _outline(size);
  }

  Path _outline(Size size) {
    final menu = Rect.fromLTRB(
      insets.left,
      insets.top,
      size.width - insets.right,
      size.height - insets.bottom,
    );
    final menuPath = Path()
      ..addRSuperellipse(
        RSuperellipse.fromRectAndRadius(menu, Radius.circular(cornerRadius)),
      );
    final dropPath = Path()
      ..addRSuperellipse(
        RSuperellipse.fromRectAndRadius(
          droplet,
          Radius.circular(droplet.shortestSide / 2),
        ),
      );
    bool containsRect(Path path, Rect rect) =>
        path.contains(rect.topLeft) &&
        path.contains(rect.topRight) &&
        path.contains(rect.bottomLeft) &&
        path.contains(rect.bottomRight);

    if (containsRect(menuPath, droplet.inflate(blend))) {
      _singleOutline = true;
      return menuPath;
    }
    if (containsRect(dropPath, menu.inflate(blend))) {
      _singleOutline = true;
      return dropPath;
    }
    _singleOutline = false;
    final outline = Path()
      ..addPath(menuPath, Offset.zero)
      ..addPath(dropPath, Offset.zero);
    if (blend <= 0 || menu.isEmpty || droplet.isEmpty) return outline;

    final region = menu.inflate(blend).intersect(droplet.inflate(blend));
    if (region.isEmpty) return outline;
    final columns = math.max(1, (region.width / 2).ceil());
    final rows = math.max(1, (region.height / 2).ceil());
    final dx = region.width / columns;
    final dy = region.height / rows;
    double field(Offset point) {
      final a = _distance(menu, cornerRadius, point);
      final b = _distance(droplet, droplet.shortestSide / 2, point);
      final overlap = math.max(0.0, blend - (a - b).abs());
      return math.min(a, b) - overlap * overlap / (4 * blend);
    }

    void triangle(List<Offset> points, List<double> values) {
      final polygon = <Offset>[];
      for (var index = 0; index < 3; index++) {
        final next = (index + 1) % 3;
        final inside = values[index] <= 0;
        final nextInside = values[next] <= 0;
        if (inside) polygon.add(points[index]);
        if (inside != nextInside) {
          final t = values[index] / (values[index] - values[next]);
          polygon.add(Offset.lerp(points[index], points[next], t)!);
        }
      }
      if (polygon.length >= 3) outline.addPolygon(polygon, true);
    }

    var upper = List<double>.generate(
      columns + 1,
      (x) => field(Offset(region.left + x * dx, region.top)),
    );
    for (var y = 0; y < rows; y++) {
      final top = region.top + y * dy;
      final bottom = top + dy;
      final lower = List<double>.generate(
        columns + 1,
        (x) => field(Offset(region.left + x * dx, bottom)),
      );
      for (var x = 0; x < columns; x++) {
        final left = region.left + x * dx;
        final right = left + dx;
        final values = [upper[x], upper[x + 1], lower[x + 1], lower[x]];
        if (values.every((value) => value > 0)) continue;
        if (values.every((value) => value <= 0)) {
          outline.addRect(Rect.fromLTRB(left, top, right, bottom));
        } else {
          final points = [
            Offset(left, top),
            Offset(right, top),
            Offset(right, bottom),
            Offset(left, bottom),
          ];
          triangle([points[0], points[1], points[2]], [values[0], values[1], values[2]]);
          triangle([points[0], points[2], points[3]], [values[0], values[2], values[3]]);
        }
      }
      upper = lower;
    }
    return outline;
  }

  double _distance(Rect rect, double radius, Offset point) {
    final round = math.min(radius, rect.shortestSide / 2);
    final x = (point.dx - rect.center.dx).abs() - rect.width / 2 + round;
    final y = (point.dy - rect.center.dy).abs() - rect.height / 2 + round;
    final outside = Offset(math.max(x, 0), math.max(y, 0)).distance;
    return outside + math.min(math.max(x, y), 0) - round;
  }

  @override
  bool shouldReclip(_AppleMaterialDropletClipper oldClipper) =>
      droplet != oldClipper.droplet ||
      blend != oldClipper.blend ||
      cornerRadius != oldClipper.cornerRadius ||
      insets != oldClipper.insets;
}

class _AppleMaterialDropletPainter extends CustomPainter {
  const _AppleMaterialDropletPainter(
    this.clipper, {
    this.shadow = false,
    this.borderColor = const Color(0x00000000),
  });

  final _AppleMaterialDropletClipper clipper;
  final bool shadow;
  final Color borderColor;

  @override
  void paint(Canvas canvas, Size size) {
    final path = clipper.getClip(size);
    if (shadow) {
      canvas.save();
      canvas.translate(0, 7);
      canvas.drawPath(
        path,
        const BoxShadow(color: Color(0x26000000), blurRadius: 20).toPaint(),
      );
      canvas.restore();
    } else if (clipper._singleOutline) {
      canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1
          ..color = borderColor,
      );
    }
  }

  @override
  bool shouldRepaint(_AppleMaterialDropletPainter oldDelegate) =>
      clipper.shouldReclip(oldDelegate.clipper) ||
      shadow != oldDelegate.shadow ||
      borderColor != oldDelegate.borderColor;
}
