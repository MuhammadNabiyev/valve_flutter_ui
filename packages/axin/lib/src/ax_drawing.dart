import 'dart:math' as math;
import 'package:flutter/painting.dart';
import 'ax_live.dart';
import 'ax_theme.dart';

Paint axStroke(Color color, [double width = 1.5]) => Paint()
  ..color = color
  ..style = PaintingStyle.stroke
  ..strokeWidth = width
  ..strokeCap = StrokeCap.round
  ..strokeJoin = StrokeJoin.round;
Paint axFill(Color color) => Paint()..color = color;
Path axPolygon(List<Offset> points) => Path()..addPolygon(points, true);
void axDashed(Canvas c, Path path, Color color,
    {double width = 1.5, double dash = 7, double gap = 5}) {
  final paint = axStroke(color, width);
  for (final metric in path.computeMetrics()) {
    for (var d = 0.0; d < metric.length; d += dash + gap) {
      c.drawPath(
          metric.extractPath(d, math.min(d + dash, metric.length)), paint);
    }
  }
}

Size axText(Canvas c, String text, Offset position, AxTheme theme,
    {double size = 13,
    Color? color,
    double weight = 400,
    bool tag = false,
    bool center = false,
    bool plate = false,
    double maxWidth = 280}) {
  final tp = TextPainter(
      text: TextSpan(
          text: text,
          style:
              theme.type(size: size, color: color, weight: weight, tag: tag)),
      textDirection: TextDirection.ltr,
      maxLines: 1,
      ellipsis: '…')
    ..layout(maxWidth: maxWidth);
  final p = position - Offset(center ? tp.width / 2 : 0, 0);
  if (plate && text.isNotEmpty) {
    c.drawRRect(
        RRect.fromRectAndRadius(
            (p & tp.size).inflate(3), const Radius.circular(2)),
        axFill(theme.canvas));
  }
  tp.paint(c, p);
  return tp.size;
}

TextPainter axLine(String text, AxTheme theme,
        {double size = 13,
        Color? color,
        double weight = 400,
        bool tag = false,
        double maxWidth = 280}) =>
    TextPainter(
        text: TextSpan(
            text: text,
            style:
                theme.type(size: size, color: color, weight: weight, tag: tag)),
        textDirection: TextDirection.ltr,
        maxLines: 1,
        ellipsis: '…')
      ..layout(maxWidth: maxWidth);

Color axStateColor(AxLive? live, AxTheme t, {bool pump = false}) {
  if (live == null || !live.online) return t.offline;
  if (live.fault) return t.fault;
  if (live.motion != AxMotion.none) return t.moving;
  if (live.warning) return t.warning;
  return (pump ? live.running : (live.position ?? 0) > .01) ? t.open : t.closed;
}

/// Hand-drawn vector status marks share one stroke language at both scales.
void axBadge(Canvas c, Offset at, Color color, String mark, AxTheme t,
    {double radius = 8}) {
  c.save();
  c.translate(at.dx, at.dy);
  Path shape;
  if (mark == '!') {
    shape = axPolygon(List.generate(
        8,
        (i) => Offset(math.cos(math.pi / 8 + i * math.pi / 4) * radius,
            math.sin(math.pi / 8 + i * math.pi / 4) * radius)));
  } else if (mark == 'w') {
    shape = axPolygon([
      Offset(0, -radius),
      Offset(radius, radius * .8),
      Offset(-radius, radius * .8)
    ]);
  } else {
    shape = Path()
      ..addRRect(RRect.fromRectAndRadius(
          Rect.fromCenter(
              center: Offset.zero, width: radius * 2, height: radius * 2),
          const Radius.circular(2)));
  }
  c.drawPath(shape, axFill(t.canvas));
  c.drawPath(shape, axStroke(color));
  final p = axStroke(color, 1.3);
  if (mark == 'lock') {
    c.drawRRect(
        RRect.fromRectAndRadius(
            const Rect.fromLTRB(-3.5, -1, 3.5, 4.5), const Radius.circular(1)),
        p);
    c.drawArc(
        const Rect.fromLTRB(-2.5, -6, 2.5, 1), math.pi, math.pi, false, p);
  } else if (mark == 'hand') {
    final hand = Path()
      ..moveTo(-4, 1)
      ..lineTo(-2, 4)
      ..lineTo(2, 4)
      ..lineTo(4, 0)
      ..lineTo(4, -2)
      ..lineTo(2, -2)
      ..lineTo(2, -5)
      ..lineTo(0, -5)
      ..lineTo(0, 0)
      ..lineTo(-2, -2)
      ..close();
    c.drawPath(hand, p);
  } else {
    c.drawLine(const Offset(0, -3), const Offset(0, 1), p);
    c.drawCircle(const Offset(0, 4), .8, axFill(color));
  }
  c.restore();
}

void axImpeller(
    Canvas c, Offset center, double radius, double phase, Color color) {
  c.save();
  c.translate(center.dx, center.dy);
  c.rotate(phase);
  final p = axStroke(color, 1.5);
  for (var i = 0; i < 3; i++) {
    c.rotate(math.pi * 2 / 3);
    c.drawPath(
        Path()
          ..moveTo(2, 0)
          ..cubicTo(
              radius * .6, -radius * .75, radius, -radius * .25, radius, 0),
        p);
  }
  c.drawCircle(Offset.zero, 2.5, axFill(color));
  c.restore();
}
