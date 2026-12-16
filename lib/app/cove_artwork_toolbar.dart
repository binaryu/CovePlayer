import 'package:flutter/material.dart';

/// 给沉浸顶栏提供稳定的底色，渐隐只发生在按钮区域下方。
class CoveArtworkToolbarBackdrop extends StatelessWidget {
  const CoveArtworkToolbarBackdrop({super.key, required this.artworkReady});

  final bool artworkReady;

  @override
  Widget build(BuildContext context) {
    final height = MediaQuery.paddingOf(context).top + kToolbarHeight;
    final fullHeight = height + 32;
    final surface = Theme.of(context).colorScheme.surface;
    final start = artworkReady ? Colors.black.withValues(alpha: .66) : surface;
    final middle = artworkReady ? Colors.black.withValues(alpha: .55) : surface;
    return IgnorePointer(
      child: SizedBox(
        height: fullHeight,
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              stops: [0, (height - 12) / fullHeight, 1],
              colors: [start, middle, middle.withValues(alpha: 0)],
            ),
          ),
        ),
      ),
    );
  }
}
