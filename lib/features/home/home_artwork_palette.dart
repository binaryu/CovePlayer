import 'dart:async';
import 'dart:developer' as developer;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show immutable, ValueNotifier;
import 'package:flutter/material.dart' show Brightness, HSLColor;
import 'package:flutter/painting.dart';
import 'package:flutter/widgets.dart' show WidgetsBinding;

import '../../core/diagnostics/runtime_diagnostic_log.dart';

/// Versioned identity for a palette tied to the exact displayed Hero request.
/// The request cache key already scopes server/base/item/type/tag/height; these
/// extra inputs prevent reuse across theme and background-style changes.
String homeArtworkPaletteKey({
  required String requestCacheKey,
  required Brightness brightness,
  required String backgroundStyle,
}) => 'home-edge-v2|$requestCacheKey|${brightness.name}|$backgroundStyle';

/// 仅用于用户已选择的图片/动态色背景；保留主题明暗的文字对比。
Color homeArtworkSurfaceColor(Color base, Color edge, Brightness brightness) {
  final dark = brightness == Brightness.dark;
  final mixed = Color.lerp(base, edge, dark ? .32 : .58)!;
  final hsl = HSLColor.fromColor(mixed);
  return hsl
      .withSaturation(hsl.saturation.clamp(0.0, .25))
      .withLightness(hsl.lightness.clamp(dark ? .10 : .76, dark ? .22 : .88))
      .toColor();
}

Color homeImmersiveHeroColor(Color? edge) {
  if (edge == null) return const Color(0xFF1C1B20);
  final hsl = HSLColor.fromColor(edge);
  return hsl
      .withSaturation(hsl.saturation.clamp(0.0, .48))
      .withLightness(hsl.lightness.clamp(.09, .18))
      .toColor();
}

enum HomeArtworkPhase {
  waiting,
  waitingLong,
  rendered,
  imageError,
  textFallback,
  paletteUnavailable,
  noTag,
}

@immutable
class HomeArtworkDiagnostic {
  const HomeArtworkDiagnostic({
    required this.phase,
    required this.role,
    required this.imageKind,
    required this.requestedHeight,
    required this.hasBackdropTag,
    required this.hasPrimaryTag,
    required this.hasLogoTag,
    required this.elapsedMs,
  });

  final HomeArtworkPhase phase;
  final String role;
  final String imageKind;
  final int? requestedHeight;
  final bool hasBackdropTag;
  final bool hasPrimaryTag;
  final bool hasLogoTag;
  final int? elapsedMs;
}

/// Redacted runtime state for the current featured-art request. The request
/// cache key is used only in memory; URLs, IDs, names, tags and credentials are
/// deliberately absent from the observable value and log message.
abstract final class AppleHomeArtworkDiagnostics {
  static final ValueNotifier<HomeArtworkDiagnostic?> latest =
      ValueNotifier<HomeArtworkDiagnostic?>(null);
  static final Map<String, Stopwatch> _pending = {};
  static final Map<String, Timer> _longWaitTimers = {};
  static final Map<String, String> _activeRequests = {};
  static final Map<String, HomeArtworkPhase> _lastPhases = {};
  static bool _logoAbsentReported = false;

  static void clearRole(String role) {
    final previous = _activeRequests.remove(role);
    if (previous == null) return;
    _pending.remove(previous)?.stop();
    _longWaitTimers.remove(previous)?.cancel();
  }

  static void logoTagAbsent() {
    clearRole('logo');
    if (_logoAbsentReported) return;
    _logoAbsentReported = true;
    _publish(
      const HomeArtworkDiagnostic(
        phase: HomeArtworkPhase.noTag,
        role: 'logo',
        imageKind: 'none',
        requestedHeight: null,
        hasBackdropTag: false,
        hasPrimaryTag: false,
        hasLogoTag: false,
        elapsedMs: null,
      ),
    );
  }

  static void record({
    required HomeArtworkPhase phase,
    required String role,
    required String requestIdentity,
    required Uri requestUri,
    required bool hasBackdropTag,
    required bool hasPrimaryTag,
    required bool hasLogoTag,
  }) {
    if (role == 'logo') _logoAbsentReported = false;
    final previous = _activeRequests[role];
    if (previous != requestIdentity) {
      if (previous != null) {
        _pending.remove(previous)?.stop();
        _longWaitTimers.remove(previous)?.cancel();
      }
      _activeRequests[role] = requestIdentity;
      _lastPhases.remove(requestIdentity);
    }
    if (_lastPhases[requestIdentity] == phase) return;
    _lastPhases[requestIdentity] = phase;
    if (_lastPhases.length > 64) _lastPhases.remove(_lastPhases.keys.first);
    final imageKind = requestUri.pathSegments.contains('Logo')
        ? 'logo'
        : requestUri.pathSegments.contains('Backdrop')
        ? 'backdrop'
        : requestUri.pathSegments.contains('Primary')
        ? 'primary'
        : 'other';
    final height = int.tryParse(requestUri.queryParameters['maxHeight'] ?? '');
    if (phase == HomeArtworkPhase.waiting) {
      if (_pending.containsKey(requestIdentity)) return;
      if (_pending.length >= 12) {
        final oldest = _pending.keys.first;
        _pending.remove(oldest)?.stop();
        _longWaitTimers.remove(oldest)?.cancel();
      }
      final watch = Stopwatch()..start();
      _pending[requestIdentity] = watch;
      _publish(
        HomeArtworkDiagnostic(
          phase: phase,
          role: role,
          imageKind: imageKind,
          requestedHeight: height,
          hasBackdropTag: hasBackdropTag,
          hasPrimaryTag: hasPrimaryTag,
          hasLogoTag: hasLogoTag,
          elapsedMs: 0,
        ),
      );
      _longWaitTimers[requestIdentity] = Timer.periodic(
        const Duration(seconds: 3),
        (timer) {
          final pending = _pending[requestIdentity];
          if (pending == null) {
            timer.cancel();
            _longWaitTimers.remove(requestIdentity);
            return;
          }
          _publish(
            HomeArtworkDiagnostic(
              phase: HomeArtworkPhase.waitingLong,
              role: role,
              imageKind: imageKind,
              requestedHeight: height,
              hasBackdropTag: hasBackdropTag,
              hasPrimaryTag: hasPrimaryTag,
              hasLogoTag: hasLogoTag,
              elapsedMs: pending.elapsedMilliseconds,
            ),
          );
        },
      );
      return;
    }

    _longWaitTimers.remove(requestIdentity)?.cancel();
    final elapsed = _pending.remove(requestIdentity)?.elapsedMilliseconds;
    _publish(
      HomeArtworkDiagnostic(
        phase: phase,
        role: role,
        imageKind: imageKind,
        requestedHeight: height,
        hasBackdropTag: hasBackdropTag,
        hasPrimaryTag: hasPrimaryTag,
        hasLogoTag: hasLogoTag,
        elapsedMs: elapsed,
      ),
    );
  }

  static void _publish(HomeArtworkDiagnostic value) {
    latest.value = value;
    // Release builds expose this through the existing runtime diagnostics page;
    // logcat/VM-service availability is not a prerequisite for observing phases.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      RuntimeDiagnosticLog.instance.record(
        level: value.phase == HomeArtworkPhase.imageError
            ? RuntimeDiagnosticLevel.warning
            : RuntimeDiagnosticLevel.info,
        category: RuntimeDiagnosticCategory.library,
        event: 'apple_artwork_state',
        fields: {
          'role': value.role,
          'phase': value.phase.name,
          'kind': value.imageKind,
          'height': value.requestedHeight,
          'backdrop_tag_present': value.hasBackdropTag,
          'primary_tag_present': value.hasPrimaryTag,
          'logo_tag_present': value.hasLogoTag,
          'elapsed_ms': value.elapsedMs,
        },
      );
    });
    developer.log(
      'role=${value.role} phase=${value.phase.name} kind=${value.imageKind} '
      'height=${value.requestedHeight ?? 'unknown'} '
      'backdropTag=${value.hasBackdropTag} primaryTag=${value.hasPrimaryTag} '
      'logoTag=${value.hasLogoTag} elapsedMs=${value.elapsedMs ?? 'unknown'}',
      name: 'cove.apple.home.artwork',
    );
  }
}

/// 下缘用于页面过渡色，顶部可见区域用于选择状态栏图标的明暗。
Future<({Color lower, Color? upper})> homeArtworkColors(
  ImageProvider provider,
) async {
  final sample = ResizeImage.resizeIfNeeded(32, 32, provider);
  final stream = sample.resolve(ImageConfiguration.empty);
  final result = Completer<({Color lower, Color? upper})>();
  late final ImageStreamListener listener;
  listener = ImageStreamListener(
    (info, _) async {
      try {
        final data = await info.image.toByteData(
          format: ui.ImageByteFormat.rawRgba,
        );
        if (data == null) throw StateError('Hero edge pixels unavailable');
        final width = info.image.width;
        final height = info.image.height;
        final firstLowerRow = (height * .72).floor().clamp(0, height - 1);
        final lastUpperRow = (height * .15).ceil().clamp(1, height);
        final reds = <int>[];
        final greens = <int>[];
        final blues = <int>[];
        final upperReds = <int>[];
        final upperGreens = <int>[];
        final upperBlues = <int>[];
        for (var y = 0; y < height; y++) {
          if (y >= lastUpperRow && y < firstLowerRow) continue;
          for (var x = 0; x < width; x++) {
            final offset = (y * width + x) * 4;
            final alpha = data.getUint8(offset + 3);
            if (alpha < 64) continue;
            if (y >= firstLowerRow) {
              reds.add(data.getUint8(offset));
              greens.add(data.getUint8(offset + 1));
              blues.add(data.getUint8(offset + 2));
            }
            if (y < lastUpperRow && x >= width * .25 && x < width * .75) {
              upperReds.add(data.getUint8(offset));
              upperGreens.add(data.getUint8(offset + 1));
              upperBlues.add(data.getUint8(offset + 2));
            }
          }
        }
        if (reds.isEmpty) throw StateError('Hero edge has no visible pixels');
        reds.sort();
        greens.sort();
        blues.sort();
        upperReds.sort();
        upperGreens.sort();
        upperBlues.sort();
        final middle = reds.length ~/ 2;
        final upperMiddle = upperReds.length ~/ 2;
        if (!result.isCompleted) {
          result.complete((
            lower: Color.fromARGB(
              255,
              reds[middle],
              greens[middle],
              blues[middle],
            ),
            upper: upperReds.isEmpty
                ? null
                : Color.fromARGB(
                    255,
                    upperReds[upperMiddle],
                    upperGreens[upperMiddle],
                    upperBlues[upperMiddle],
                  ),
          ));
        }
      } on Object catch (error, stackTrace) {
        if (!result.isCompleted) result.completeError(error, stackTrace);
      }
    },
    onError: (error, stackTrace) {
      if (!result.isCompleted) result.completeError(error, stackTrace);
    },
  );
  stream.addListener(listener);
  try {
    return await result.future.timeout(const Duration(seconds: 5));
  } finally {
    stream.removeListener(listener);
  }
}
