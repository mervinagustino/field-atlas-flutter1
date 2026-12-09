// ignore_for_file: deprecated_member_use

import 'dart:math' as math;

import 'package:flutter/material.dart';

class SignalPainter extends CustomPainter {
  const SignalPainter(this.values, {required this.bars, required this.color});
  final List<double> values;
  final bool bars;
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    final grid = Paint()
      ..color = Colors.white12
      ..strokeWidth = 1;
    for (var i = 1; i < 4; i++) {
      canvas.drawLine(Offset(0, size.height * i / 4),
          Offset(size.width, size.height * i / 4), grid);
    }
    if (values.isEmpty) return;
    if (bars) {
      final w = size.width / values.length;
      for (var i = 0; i < values.length; i++) {
        final h = values[i].clamp(0, 100) / 100 * size.height;
        canvas.drawRRect(
            RRect.fromRectAndRadius(
                Rect.fromLTWH(
                    i * w + 1, size.height - h, math.max(1, w - 2), h),
                const Radius.circular(2)),
            Paint()..color = color.withValues(alpha: .85));
      }
      return;
    }
    final path = Path();
    for (var i = 0; i < values.length; i++) {
      final p = Offset(i * size.width / math.max(1, values.length - 1),
          size.height * (1 - values[i].clamp(0, 100) / 100));
      if (i == 0) {
        path.moveTo(p.dx, p.dy);
      } else {
        path.lineTo(p.dx, p.dy);
      }
    }
    canvas.drawPath(
        path,
        Paint()
          ..color = color
          ..strokeWidth = 2.5
          ..style = PaintingStyle.stroke
          ..strokeJoin = StrokeJoin.round);
  }

  @override
  bool shouldRepaint(covariant SignalPainter old) =>
      old.values != values || old.bars != bars || old.color != color;
}

class SurveyPainter extends CustomPainter {
  const SurveyPainter(this.values, this.color, this.selected,
      {this.surface = false});
  final List<double> values;
  final Color color;
  final int selected;
  final bool surface;
  @override
  void paint(Canvas canvas, Size size) =>
      surface ? _paintSurface(canvas, size) : _paintHeatmap(canvas, size);
  void _paintHeatmap(Canvas canvas, Size size) {
    final cellW = size.width / 8, cellH = size.height / 8;
    for (var i = 0; i < 64; i++) {
      final rect = Rect.fromLTWH(
          (i % 8) * cellW + 2, (i ~/ 8) * cellH + 2, cellW - 4, cellH - 4);
      final t = (values[i].clamp(0, 100) / 100).toDouble();
      final fill = Color.lerp(const Color(0xFF203435), color, t)!;
      canvas.drawRRect(RRect.fromRectAndRadius(rect, const Radius.circular(6)),
          Paint()..color = fill.withValues(alpha: .25 + .7 * t));
      final outline = Paint()
        ..color = i == selected ? const Color(0xFFE39A62) : Colors.white12
        ..style = PaintingStyle.stroke
        ..strokeWidth = i == selected ? 2.5 : 1;
      canvas.drawRRect(
          RRect.fromRectAndRadius(rect, const Radius.circular(6)), outline);
    }
  }

  void _paintSurface(Canvas canvas, Size size) {
    const tiltX = .55, tiltY = .28;
    final cellW = size.width / 10, cellH = size.height / 15;
    final origin = Offset(size.width * .5, size.height * .14);
    Offset project(int x, int y, double z) => Offset(
        origin.dx + (x - y) * cellW * tiltX,
        origin.dy + (x + y) * cellH * tiltY - z * size.height * .38);
    for (var sum = 14; sum >= 0; sum--) {
      for (var y = 7; y >= 0; y--) {
        final x = sum - y;
        if (x < 0 || x > 7) {
          continue;
        }
        final i = y * 8 + x;
        final z = values[i].clamp(0, 100) / 100;
        final a = project(x, y, z),
            b = project(x + 1, y, z),
            c = project(x + 1, y + 1, z),
            d = project(x, y + 1, z);
        final path = Path()
          ..moveTo(a.dx, a.dy)
          ..lineTo(b.dx, b.dy)
          ..lineTo(c.dx, c.dy)
          ..lineTo(d.dx, d.dy)
          ..close();
        final shade = Color.lerp(const Color(0xFF203435), color, z)!;
        canvas.drawPath(
            path, Paint()..color = shade.withValues(alpha: .34 + .62 * z));
        canvas.drawPath(
            path,
            Paint()
              ..color = Colors.white24
              ..style = PaintingStyle.stroke
              ..strokeWidth = i == selected ? 2.2 : .8);
      }
    }
    final text = TextPainter(
        text: const TextSpan(
            text: 'RELATIVE RESPONSE SURFACE · MANUAL GRID',
            style: TextStyle(
                color: Colors.white70, fontSize: 10, letterSpacing: 1)),
        textDirection: TextDirection.ltr)
      ..layout(maxWidth: size.width);
    text.paint(canvas, Offset(4, size.height - 17));
  }

  @override
  bool shouldRepaint(covariant SurveyPainter old) =>
      old.values != values ||
      old.color != color ||
      old.selected != selected ||
      old.surface != surface;
}
