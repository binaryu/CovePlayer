import 'dart:math';
import 'dart:ui' as ui;

import 'package:canvas_danmaku/models/danmaku_content_item.dart';
import 'package:flutter/material.dart';

abstract final class DmUtils {
  static const maxRasterizeSize = 8192.0;

  static double devicePixelRatio = 1;
  static final Paint _selfSendPaint = Paint()
    ..style = PaintingStyle.stroke
    ..color = Colors.green;

  static void updateSelfSendPaint(double strokeWidth) {
    _selfSendPaint.strokeWidth = strokeWidth;
  }

  static ui.Paragraph generateParagraph({
    required DanmakuContentItem content,
    required double fontSize,
    required int fontWeight,
    required double shadow,
  }) {
    final textColor = content.gradient != null || content.isColorful
        ? Colors.white
        : content.color;
    final builder = ui.ParagraphBuilder(
      ui.ParagraphStyle(
        textAlign: TextAlign.left,
        fontWeight: FontWeight.values[fontWeight],
        textDirection: TextDirection.ltr,
        maxLines: 1,
      ),
    );

    if (content.count case final count?) {
      builder
        ..pushStyle(
          ui.TextStyle(
            color: textColor,
            fontSize: fontSize * 0.6,
            shadows: shadow > 0
                ? [Shadow(color: Colors.black, blurRadius: shadow)]
                : null,
          ),
        )
        ..addText('($count)')
        ..pop();
    }

    builder
      ..pushStyle(ui.TextStyle(
        color: textColor,
        fontSize: fontSize,
        shadows: shadow > 0
            ? [Shadow(color: Colors.black, blurRadius: shadow)]
            : null,
      ))
      ..addText(content.text);

    return builder.build()
      ..layout(const ui.ParagraphConstraints(width: double.infinity));
  }

  static ui.Image recordDanmakuImage({
    required ui.Paragraph contentParagraph,
    required DanmakuContentItem content,
    required double fontSize,
    required int fontWeight,
    required double strokeWidth,
    required double shadow,
  }) {
    final gradient = content.gradient ??
        (content.isColorful
            ? const DanmakuLinearGradient(
                angle: 0,
                stops: [
                  DanmakuGradientStop(
                    position: 0,
                    color: Color(0xFFF2509E),
                  ),
                  DanmakuGradientStop(
                    position: 1,
                    color: Color(0xFF308BCD),
                  ),
                ],
              )
            : null);
    final gradientStrokeWidth = gradient == null
        ? strokeWidth
        : max(strokeWidth, max(2.7, fontSize * 0.105)).toDouble();
    final haloStrokeWidth = gradient == null
        ? gradientStrokeWidth
        : gradientStrokeWidth + max(0.9, fontSize * 0.025);
    final padding =
        max(max(strokeWidth, haloStrokeWidth), shadow * 3).toDouble();
    double w = contentParagraph.maxIntrinsicWidth + padding;
    double h = contentParagraph.height + padding;

    final offset = Offset(
      (padding / 2.0) + (content.selfSend ? 2.0 : 0.0),
      padding / 2.0,
    );

    final rec = ui.PictureRecorder();
    final canvas = ui.Canvas(rec);
    if (devicePixelRatio != 1) {
      canvas.scale(devicePixelRatio);
    }

    if (strokeWidth != 0) {
      if (gradient != null) {
        final haloPaint = Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = haloStrokeWidth
          ..color = const Color(0x57090C14);
        _drawStrokeParagraph(
          canvas,
          content,
          fontSize: fontSize,
          fontWeight: fontWeight,
          paint: haloPaint,
          offset: offset,
        );
      }

      final strokePaint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = gradientStrokeWidth;
      if (gradient == null) {
        strokePaint.color = Colors.black;
      } else {
        final angle = gradient.angle * pi / 180;
        final direction = Offset(cos(angle), sin(angle));
        final center = Offset(w / 2, h / 2);
        final extent = (direction.dx.abs() * w + direction.dy.abs() * h) / 2;
        strokePaint.shader = ui.Gradient.linear(
          center - direction * extent,
          center + direction * extent,
          gradient.stops.map((stop) => stop.color).toList(growable: false),
          gradient.stops.map((stop) => stop.position).toList(growable: false),
        );
      }
      _drawStrokeParagraph(
        canvas,
        content,
        fontSize: fontSize,
        fontWeight: fontWeight,
        paint: strokePaint,
        offset: offset,
      );
    }

    canvas.drawParagraph(contentParagraph, offset);

    if (content.selfSend) {
      w += 4;
      canvas.drawRect(Rect.fromLTRB(0, 0, w, h), _selfSendPaint);
    }

    final pic = rec.endRecording();
    final img = pic.toImageSync(
      (w * devicePixelRatio).ceil(),
      (h * devicePixelRatio).ceil(),
    );
    pic.dispose();
    return img;
  }

  static void _drawStrokeParagraph(
    ui.Canvas canvas,
    DanmakuContentItem content, {
    required double fontSize,
    required int fontWeight,
    required Paint paint,
    required Offset offset,
  }) {
    final builder = ui.ParagraphBuilder(
      ui.ParagraphStyle(
        textAlign: TextAlign.left,
        fontWeight: FontWeight.values[fontWeight],
        textDirection: TextDirection.ltr,
        maxLines: 1,
      ),
    );
    if (content.count case final count?) {
      builder
        ..pushStyle(
          ui.TextStyle(fontSize: fontSize * 0.6, foreground: paint),
        )
        ..addText('($count)')
        ..pop();
    }
    builder
      ..pushStyle(ui.TextStyle(fontSize: fontSize, foreground: paint))
      ..addText(content.text);
    final paragraph = builder.build()
      ..layout(const ui.ParagraphConstraints(width: double.infinity));
    canvas.drawParagraph(paragraph, offset);
    paragraph.dispose();
  }

  static ui.Image recordSpecialDanmakuImg({
    required SpecialDanmakuContentItem content,
    required int fontWeight,
    required double strokeWidth,
  }) {
    final builder = ui.ParagraphBuilder(
      ui.ParagraphStyle(
        textAlign: TextAlign.left,
        fontWeight: FontWeight.values[fontWeight],
        textDirection: TextDirection.ltr,
        fontSize: content.fontSize,
      ),
    )
      ..pushStyle(
        ui.TextStyle(
          color: content.color,
          fontSize: content.fontSize,
          shadows: content.hasStroke
              ? [Shadow(color: Colors.black, blurRadius: strokeWidth)]
              : null,
        ),
      )
      ..addText(content.text);

    final paragraph = builder.build()
      ..layout(const ui.ParagraphConstraints(width: double.infinity));

    final strokeOffset = strokeWidth / 2;
    final totalWidth = paragraph.maxIntrinsicWidth + strokeWidth;
    final totalHeight = paragraph.height + strokeWidth;

    final rec = ui.PictureRecorder();
    final canvas = ui.Canvas(rec);

    Rect rect;

    if (content.rotateZ != 0 || content.matrix != null) {
      rect = _calculateRotatedBounds(
        totalWidth,
        totalHeight,
        content.rotateZ,
        content.matrix,
      );

      if (devicePixelRatio != 1) {
        canvas.scale(devicePixelRatio);
      }
      canvas.translate(strokeOffset - rect.left, strokeOffset - rect.top);

      if (content.matrix case final matrix?) {
        canvas.transform(matrix.storage);
      } else {
        canvas.rotate(content.rotateZ);
      }
      canvas.drawParagraph(paragraph, Offset.zero);
    } else {
      rect = Rect.fromLTRB(0, 0, totalWidth, totalHeight);

      if (devicePixelRatio != 1) {
        canvas.scale(devicePixelRatio);
      }
      canvas.drawParagraph(paragraph, Offset(strokeOffset, strokeOffset));
    }
    paragraph.dispose();

    double width = rect.width * devicePixelRatio;
    double height = rect.height * devicePixelRatio;
    if (width > maxRasterizeSize || height > maxRasterizeSize) {
      final scaledMaxSize = maxRasterizeSize / devicePixelRatio;
      final left = rect.left;
      final top = rect.top;
      double right = rect.right;
      double bottom = rect.bottom;

      if (width > maxRasterizeSize) {
        right = left + scaledMaxSize;
        width = maxRasterizeSize;
      }

      if (height > maxRasterizeSize) {
        bottom = top + scaledMaxSize;
        height = maxRasterizeSize;
      }

      rect = Rect.fromLTRB(left, top, right, bottom);
    }

    content.rect = rect;

    final pic = rec.endRecording();
    final img = pic.toImageSync(width.ceil(), height.ceil());
    pic.dispose();

    return img;
  }

  static Rect _calculateRotatedBounds(
    double w,
    double h,
    double rotateZ,
    Matrix4? matrix,
  ) {
    final double cosZ;
    final double cosY;
    final double sinZ;
    if (matrix == null) {
      cosZ = cos(rotateZ);
      sinZ = sin(rotateZ);
      cosY = 1;
    } else {
      cosZ = matrix[5];
      sinZ = matrix[1];
      cosY = matrix[10];
    }

    final wx = w * cosZ * cosY;
    final wy = w * sinZ;
    final hx = -h * sinZ * cosY;
    final hy = h * cosZ;

    final minX = _min4(0.0, wx, hx, wx + hx);
    final maxX = _max4(0.0, wx, hx, wx + hx);
    final minY = _min4(0.0, wy, hy, wy + hy);
    final maxY = _max4(0.0, wy, hy, wy + hy);

    return Rect.fromLTRB(minX, minY, maxX, maxY);
  }

  @pragma("vm:prefer-inline")
  static double _min4(double a, double b, double c, double d) {
    final ab = a < b ? a : b;
    final cd = c < d ? c : d;
    return ab < cd ? ab : cd;
  }

  @pragma("vm:prefer-inline")
  static double _max4(double a, double b, double c, double d) {
    final ab = a > b ? a : b;
    final cd = c > d ? c : d;
    return ab > cd ? ab : cd;
  }
}
