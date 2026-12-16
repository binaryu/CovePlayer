import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Small, consistently filled navigation symbols drawn for Cove's media model.
/// The paths are independent Flutter geometry; no third-party glyph paths are
/// embedded here.
enum MediaNavigationGlyph { media, watching, resources, settings }

class MediaNavigationGlyphView extends StatelessWidget {
  const MediaNavigationGlyphView({
    super.key,
    required this.glyph,
    required this.color,
    this.size = 23,
  });

  final MediaNavigationGlyph glyph;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: CustomPaint(
      size: Size.square(size),
      painter: _MediaNavigationGlyphPainter(glyph, color),
    ),
  );
}

class _MediaNavigationGlyphPainter extends CustomPainter {
  const _MediaNavigationGlyphPainter(this.glyph, this.color);

  final MediaNavigationGlyph glyph;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final scale = math.min(size.width, size.height) / 24;
    canvas.save();
    canvas.scale(scale, scale);
    final fill = Paint()..color = color;
    switch (glyph) {
      case MediaNavigationGlyph.media:
        final frame = RRect.fromRectAndRadius(
          const Rect.fromLTWH(2, 3, 20, 18),
          const Radius.circular(5),
        );
        final play = Path()
          ..moveTo(10, 8)
          ..lineTo(10, 16)
          ..quadraticBezierTo(10, 17, 11, 16.4)
          ..lineTo(16.7, 12.8)
          ..quadraticBezierTo(17.5, 12, 16.7, 11.2)
          ..lineTo(11, 7.6)
          ..quadraticBezierTo(10, 7, 10, 8)
          ..close();
        final shape = Path()
          ..fillType = PathFillType.evenOdd
          ..addRRect(frame)
          ..addPath(play, Offset.zero);
        canvas.drawPath(shape, fill);
      case MediaNavigationGlyph.watching:
        // 两张横向实体的错位边缘表达观看堆叠，不使用列表刻线。
        final transform = Matrix4.rotationZ(-.15)..setTranslationRaw(10, 9, 0);
        final back =
            (Path()..addRRect(
                  RRect.fromRectAndRadius(
                    const Rect.fromLTWH(-8, -7, 17, 14),
                    const Radius.circular(3),
                  ),
                ))
                .transform(transform.storage);
        final front = RRect.fromRectAndRadius(
          const Rect.fromLTWH(6, 7, 17, 15),
          const Radius.circular(3),
        );
        final separation = Path()..addRRect(front.inflate(1));
        canvas.drawPath(
          Path.combine(PathOperation.difference, back, separation),
          fill,
        );
        canvas.drawRRect(front, fill);
      case MediaNavigationGlyph.resources:
        final enclosure = Path()
          ..moveTo(3.5, 10)
          ..lineTo(6.3, 4.5)
          ..quadraticBezierTo(6.8, 3, 8.5, 3)
          ..lineTo(15.5, 3)
          ..quadraticBezierTo(17.2, 3, 17.7, 4.5)
          ..lineTo(20.5, 10)
          ..close();
        canvas.drawPath(enclosure, fill);
        final drive = Path()
          ..fillType = PathFillType.evenOdd
          ..addRRect(
            RRect.fromRectAndRadius(
              const Rect.fromLTWH(1, 12, 22, 9),
              const Radius.circular(4),
            ),
          )
          ..addOval(
            Rect.fromCircle(center: const Offset(18.5, 16.5), radius: 1.2),
          );
        canvas.drawPath(drive, fill);
      case MediaNavigationGlyph.settings:
        final gear = Path()..fillType = PathFillType.evenOdd;
        const center = Offset(12, 12);
        const teeth = 32;
        for (var index = 0; index < teeth; index++) {
          final angle = -math.pi / 2 + 2 * math.pi * index / teeth;
          final phase = index % 4;
          final radius = switch (phase) {
            0 || 1 => 10.7,
            _ => 8.1,
          };
          final point = Offset(
            center.dx + math.cos(angle) * radius,
            center.dy + math.sin(angle) * radius,
          );
          if (index == 0) {
            gear.moveTo(point.dx, point.dy);
          } else {
            gear.lineTo(point.dx, point.dy);
          }
        }
        gear.close();
        gear.addOval(Rect.fromCircle(center: center, radius: 3.1));
        canvas.drawPath(gear, fill);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_MediaNavigationGlyphPainter oldDelegate) =>
      oldDelegate.glyph != glyph || oldDelegate.color != color;
}
