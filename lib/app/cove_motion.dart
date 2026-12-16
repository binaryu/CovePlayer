import 'dart:math' as math;

import 'package:flutter/cupertino.dart' show CupertinoPageTransitionsBuilder, CupertinoPageRoute;
import 'package:flutter/material.dart';

import '../core/storage/app_preferences.dart';

/// Makes the persisted motion choices available to routes, navigation, and
/// modal components without coupling those widgets to [AppPreferences].
class CoveMotionScope extends InheritedWidget {
  const CoveMotionScope({
    super.key,
    required this.preference,
    required this.pageTransition,
    required super.child,
  });

  final AppMotionPreference preference;
  final AppPageTransition pageTransition;

  static AppMotionPreference preferenceOf(BuildContext context) =>
      context
          .dependOnInheritedWidgetOfExactType<CoveMotionScope>()
          ?.preference ??
      AppMotionPreference.standard;

  static AppPageTransition pageTransitionOf(BuildContext context) =>
      context
          .dependOnInheritedWidgetOfExactType<CoveMotionScope>()
          ?.pageTransition ??
      AppPageTransition.system;

  @override
  bool updateShouldNotify(CoveMotionScope oldWidget) =>
      preference != oldWidget.preference ||
      pageTransition != oldWidget.pageTransition;
}

abstract final class CoveMotion {
  static bool shouldAnimate(BuildContext context) =>
      !(MediaQuery.maybeOf(context)?.disableAnimations ?? false);

  static Duration duration(
    BuildContext context, {
    required Duration standard,
    required Duration reduced,
  }) {
    if (!shouldAnimate(context)) return Duration.zero;
    return switch (CoveMotionScope.preferenceOf(context)) {
      AppMotionPreference.reduced => reduced,
      AppMotionPreference.system || AppMotionPreference.standard => standard,
    };
  }

  static Duration routeDuration(
    AppMotionPreference preference,
    AppPageTransition transition,
  ) {
    if (transition == AppPageTransition.none) return Duration.zero;
    return switch (preference) {
      AppMotionPreference.reduced => const Duration(milliseconds: 160),
      AppMotionPreference.system ||
      AppMotionPreference.standard => const Duration(milliseconds: 260),
    };
  }
}

/// Shared implementation for [CoveRoute] and ordinary Material routes. It
/// deliberately owns the style selection so PageRouteBuilder routes do not
/// silently ignore the user's page-transition setting.
abstract final class CoveRouteTransitions {
  static Widget build({
    PageRoute<dynamic>? route,
    required BuildContext context,
    required Animation<double> animation,
    required Animation<double> secondaryAnimation,
    required Widget child,
    required AppMotionPreference preference,
    required AppPageTransition transition,
  }) {
    if (!CoveMotion.shouldAnimate(context) ||
        transition == AppPageTransition.none) {
      return child;
    }

    // Motion reduction is intentionally orthogonal to the chosen visual
    // style. It removes spatial/scale effects while preserving a short cue.
    if (preference == AppMotionPreference.reduced) {
      return _fade(
        animation: animation,
        secondaryAnimation: secondaryAnimation,
        child: child,
      );
    }

    if (transition == AppPageTransition.system &&
        CoveMotionScope.pageTransitionOf(context) == AppPageTransition.cupertino) {
      return _cupertino(
        route: route,
        context: context,
        animation: animation,
        secondaryAnimation: secondaryAnimation,
        child: child,
      );
    }
    return switch (transition) {
      AppPageTransition.system => _system(
        route: route,
        context: context,
        animation: animation,
        secondaryAnimation: secondaryAnimation,
        child: child,
      ),
      AppPageTransition.fade => _fade(
        animation: animation,
        secondaryAnimation: secondaryAnimation,
        child: child,
      ),
      AppPageTransition.fadeUpwards => _slide(
        animation: animation,
        secondaryAnimation: secondaryAnimation,
        child: child,
        begin: const Offset(0, .08),
        fade: true,
      ),
      AppPageTransition.slideRight => _slide(
        animation: animation,
        secondaryAnimation: secondaryAnimation,
        child: child,
        begin: const Offset(1, 0),
      ),
      AppPageTransition.slideLeft => _slide(
        animation: animation,
        secondaryAnimation: secondaryAnimation,
        child: child,
        begin: const Offset(-1, 0),
      ),
      AppPageTransition.slideUp => _slide(
        animation: animation,
        secondaryAnimation: secondaryAnimation,
        child: child,
        begin: const Offset(0, 1),
      ),
      AppPageTransition.slideDown => _slide(
        animation: animation,
        secondaryAnimation: secondaryAnimation,
        child: child,
        begin: const Offset(0, -1),
      ),
      AppPageTransition.slideRightFade => _slide(
        animation: animation,
        secondaryAnimation: secondaryAnimation,
        child: child,
        begin: const Offset(1, 0),
        fade: true,
      ),
      AppPageTransition.slideLeftFade => _slide(
        animation: animation,
        secondaryAnimation: secondaryAnimation,
        child: child,
        begin: const Offset(-1, 0),
        fade: true,
      ),
      AppPageTransition.zoom => _zoom(
        route: route,
        context: context,
        animation: animation,
        secondaryAnimation: secondaryAnimation,
        child: child,
      ),
      AppPageTransition.size => _size(
        animation: animation,
        secondaryAnimation: secondaryAnimation,
        child: child,
      ),
      AppPageTransition.cupertino => _cupertino(
        route: route,
        context: context,
        animation: animation,
        secondaryAnimation: secondaryAnimation,
        child: child,
      ),
      AppPageTransition.circularReveal => _circularReveal(
        animation: animation,
        secondaryAnimation: secondaryAnimation,
        child: child,
      ),
      AppPageTransition.none => child,
    };
  }

  /// Full-screen playback should not inherit large spatial transitions that
  /// can fight with immersive mode and Android platform views.
  static Widget quietPlayer({
    required BuildContext context,
    required Animation<double> animation,
    required Widget child,
  }) {
    if (!CoveMotion.shouldAnimate(context)) return child;
    final curve = _curve(animation);
    return FadeTransition(opacity: curve, child: child);
  }

  static Widget _system({
    required PageRoute<dynamic>? route,
    required BuildContext context,
    required Animation<double> animation,
    required Animation<double> secondaryAnimation,
    required Widget child,
  }) {
    if (route != null) {
      return switch (Theme.of(context).platform) {
        TargetPlatform.iOS || TargetPlatform.macOS =>
          const CupertinoPageTransitionsBuilder().buildTransitions<dynamic>(
            route,
            context,
            animation,
            secondaryAnimation,
            child,
          ),
        _ => const ZoomPageTransitionsBuilder().buildTransitions<dynamic>(
          route,
          context,
          animation,
          secondaryAnimation,
          child,
        ),
      };
    }
    return _zoom(
      route: null,
      context: context,
      animation: animation,
      secondaryAnimation: secondaryAnimation,
      child: child,
    );
  }

  static Widget _fade({
    required Animation<double> animation,
    required Animation<double> secondaryAnimation,
    required Widget child,
  }) => _secondaryExit(
    secondaryAnimation: secondaryAnimation,
    fade: true,
    child: FadeTransition(opacity: _curve(animation), child: child),
  );

  static Widget _slide({
    required Animation<double> animation,
    required Animation<double> secondaryAnimation,
    required Widget child,
    required Offset begin,
    bool fade = false,
  }) {
    final curve = _curve(animation);
    Widget incoming = SlideTransition(
      position: Tween<Offset>(begin: begin, end: Offset.zero).animate(curve),
      child: child,
    );
    if (fade) incoming = FadeTransition(opacity: curve, child: incoming);
    return _secondaryExit(
      secondaryAnimation: secondaryAnimation,
      exit: Offset(-begin.dx * .18, -begin.dy * .18),
      fade: fade,
      child: incoming,
    );
  }

  static Widget _zoom({
    required PageRoute<dynamic>? route,
    required BuildContext context,
    required Animation<double> animation,
    required Animation<double> secondaryAnimation,
    required Widget child,
  }) {
    if (route != null) {
      return const ZoomPageTransitionsBuilder().buildTransitions<dynamic>(
        route,
        context,
        animation,
        secondaryAnimation,
        child,
      );
    }
    final curve = _curve(animation);
    return _secondaryExit(
      secondaryAnimation: secondaryAnimation,
      fade: true,
      child: FadeTransition(
        opacity: curve,
        child: ScaleTransition(
          scale: Tween<double>(begin: .92, end: 1).animate(curve),
          child: child,
        ),
      ),
    );
  }

  static Widget _size({
    required Animation<double> animation,
    required Animation<double> secondaryAnimation,
    required Widget child,
  }) {
    final curve = _curve(animation);
    return _secondaryExit(
      secondaryAnimation: secondaryAnimation,
      fade: true,
      child: FadeTransition(
        opacity: curve,
        child: SizeTransition(
          sizeFactor: curve,
          axis: Axis.vertical,
          alignment: Alignment.topCenter,
          child: child,
        ),
      ),
    );
  }

  static Widget _cupertino({
    required PageRoute<dynamic>? route,
    required BuildContext context,
    required Animation<double> animation,
    required Animation<double> secondaryAnimation,
    required Widget child,
  }) {
    final activeRoute = route ?? ModalRoute.of(context);
    if (activeRoute is PageRoute<dynamic>) {
      return const CupertinoPageTransitionsBuilder().buildTransitions<dynamic>(
        activeRoute,
        context,
        animation,
        secondaryAnimation,
        child,
      );
    }
    return _slide(
      animation: animation,
      secondaryAnimation: secondaryAnimation,
      child: child,
      begin: const Offset(1, 0),
    );
  }

  static Widget _circularReveal({
    required Animation<double> animation,
    required Animation<double> secondaryAnimation,
    required Widget child,
  }) {
    final curve = _curve(animation);
    return _secondaryExit(
      secondaryAnimation: secondaryAnimation,
      fade: true,
      child: AnimatedBuilder(
        animation: curve,
        child: child,
        builder: (context, revealChild) => ClipPath(
          clipper: _CoveCircularRevealClipper(curve.value),
          child: revealChild,
        ),
      ),
    );
  }

  static Widget _secondaryExit({
    required Animation<double> secondaryAnimation,
    required Widget child,
    Offset exit = Offset.zero,
    bool fade = false,
  }) {
    final curve = CurvedAnimation(
      parent: secondaryAnimation,
      curve: Curves.easeInOutCubic,
      reverseCurve: Curves.easeInOutCubic.flipped,
    );
    Widget result = child;
    if (exit != Offset.zero) {
      result = SlideTransition(
        position: Tween<Offset>(begin: Offset.zero, end: exit).animate(curve),
        child: result,
      );
    }
    if (fade) {
      result = FadeTransition(
        opacity: Tween<double>(begin: 1, end: .88).animate(curve),
        child: result,
      );
    }
    return result;
  }

  static CurvedAnimation _curve(Animation<double> animation) => CurvedAnimation(
    parent: animation,
    curve: Curves.easeOutCubic,
    reverseCurve: Curves.easeInCubic,
  );
}

class _CoveCircularRevealClipper extends CustomClipper<Path> {
  const _CoveCircularRevealClipper(this.progress);

  final double progress;

  @override
  Path getClip(Size size) {
    final center = size.center(Offset.zero);
    final radius =
        math.sqrt(size.width * size.width + size.height * size.height) /
        2 *
        progress;
    return Path()..addOval(Rect.fromCircle(center: center, radius: radius));
  }

  @override
  bool shouldReclip(_CoveCircularRevealClipper oldClipper) =>
      progress != oldClipper.progress;
}

class CovePageTransitionsBuilder extends PageTransitionsBuilder {
  const CovePageTransitionsBuilder(this.preference, this.transition);

  final AppMotionPreference preference;
  final AppPageTransition transition;

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) => CoveRouteTransitions.build(
    route: route,
    context: context,
    animation: animation,
    secondaryAnimation: secondaryAnimation,
    child: child,
    preference: preference,
    transition: transition,
  );
}

PageTransitionsTheme covePageTransitionsTheme(
  AppMotionPreference preference,
  AppPageTransition transition,
) {
  final builder = CovePageTransitionsBuilder(preference, transition);
  return PageTransitionsTheme(
    builders: {for (final platform in TargetPlatform.values) platform: builder},
  );
}

/// A player route stays visually quiet so opening a full-screen playback
/// surface never inherits the broader page transition choice.
class CovePlayerRoute<T> extends PageRouteBuilder<T> {
  CovePlayerRoute({
    required WidgetBuilder builder,
    required AppMotionPreference preference,
    super.settings,
  }) : super(
         transitionDuration: CoveMotion.routeDuration(
           preference,
           AppPageTransition.fade,
         ),
         reverseTransitionDuration: CoveMotion.routeDuration(
           preference,
           AppPageTransition.fade,
         ),
         pageBuilder: (context, animation, secondaryAnimation) =>
             builder(context),
         transitionsBuilder: (context, animation, secondaryAnimation, child) =>
             CoveRouteTransitions.quietPlayer(
               context: context,
               animation: animation,
               child: child,
             ),
       );
}

/// The application route used for regular screens. Keeping selection in this
/// route as well as [CovePageTransitionsBuilder] prevents PageRouteBuilder
/// call sites from bypassing the configured transition style.
class CoveRoute<T> extends PageRouteBuilder<T> {
  CoveRoute({
    required WidgetBuilder builder,
    required AppMotionPreference preference,
    required AppPageTransition pageTransition,
    super.settings,
  }) : super(
         transitionDuration: CoveMotion.routeDuration(
           preference,
           pageTransition,
         ),
         reverseTransitionDuration: CoveMotion.routeDuration(
           preference,
           pageTransition,
         ),
         pageBuilder: (context, animation, secondaryAnimation) =>
             builder(context),
         transitionsBuilder: (context, animation, secondaryAnimation, child) =>
             CoveRouteTransitions.build(
               context: context,
               animation: animation,
               secondaryAnimation: secondaryAnimation,
               child: child,
               preference: preference,
               transition: pageTransition,
             ),
       );
}

class CoveCardExpandRoute<T> extends PageRouteBuilder<T> {
  CoveCardExpandRoute({
    required Rect origin,
    required WidgetBuilder builder,
    super.settings,
  }) : super(
         transitionDuration: const Duration(milliseconds: 360),
         reverseTransitionDuration: const Duration(milliseconds: 310),
         pageBuilder: (context, _, _) => builder(context),
         transitionsBuilder: (context, animation, _, child) {
           if (!CoveMotion.shouldAnimate(context) ||
               CoveMotionScope.preferenceOf(context) ==
                   AppMotionPreference.reduced) {
             return FadeTransition(opacity: animation, child: child);
           }
           final size = MediaQuery.sizeOf(context);
           final curve = CurvedAnimation(
             parent: animation,
             curve: Curves.easeOutCubic,
             reverseCurve: Curves.easeInCubic,
           );
           return AnimatedBuilder(
             animation: curve,
             child: child,
             builder: (context, page) {
               final value = curve.value;
               final rect = Rect.lerp(origin, Offset.zero & size, value)!;
               return Transform(
                 alignment: Alignment.topLeft,
                 transform: Matrix4.identity()
                   ..translateByDouble(rect.left, rect.top, 0, 1)
                   ..scaleByDouble(rect.width / size.width, rect.height / size.height, 1, 1),
                 child: ClipRSuperellipse(
                   borderRadius: BorderRadius.circular(12 * (1 - value)),
                   child: page,
                 ),
               );
             },
           );
         },
       );
}

Route<void> coveCupertinoDetailRoute({
  required AppPreferences preferences,
  required WidgetBuilder builder,
  Rect? origin,
}) =>
    preferences.cupertinoDetailTransition ==
            CupertinoDetailTransition.cardExpand &&
        origin != null
    ? CoveCardExpandRoute<void>(origin: origin, builder: builder)
    : CupertinoPageRoute<void>(builder: builder);
