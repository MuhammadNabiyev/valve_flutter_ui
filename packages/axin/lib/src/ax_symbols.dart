import 'dart:math' as math;
import 'package:flutter/widgets.dart';
import 'ax_drawing.dart';
import 'ax_live.dart';
import 'ax_model.dart';
import 'ax_theme.dart';

class AxSymbol extends StatelessWidget {
  final AxKind kind;
  final Map<String, Object?> props;
  final AxLive? live;
  final double size;
  final AxTheme theme;
  const AxSymbol(
      {super.key,
      required this.kind,
      this.props = const {},
      this.live,
      this.size = 40,
      this.theme = AxTheme.dark});
  @override
  Widget build(BuildContext context) => Semantics(
      label: '${kind.name}, ${live?.semanticsText ?? 'Əlaqə yoxdur'}',
      child: SizedBox.square(
          dimension: size,
          child: CustomPaint(
              painter: _SymbolPainter(
                  AxNode(id: '', kind: kind, props: props), live, theme))));
}

class _SymbolPainter extends CustomPainter {
  final AxNode node;
  final AxLive? live;
  final AxTheme theme;
  _SymbolPainter(this.node, this.live, this.theme);
  @override
  void paint(Canvas canvas, Size size) {
    if (node.kind == AxKind.zone || node.kind == AxKind.label) {
      if (node.kind == AxKind.zone) {
        axDashed(canvas, Path()..addRect((Offset.zero & size).deflate(8)),
            theme.line,
            width: 1, dash: 5, gap: 4);
      }
      axText(
          canvas,
          '${node.props['text'] ?? (node.kind == AxKind.zone ? 'Sahə' : 'Mətn')}',
          Offset(size.width / 2, size.height / 2 - 7),
          theme,
          size: 13,
          center: true,
          tag: true,
          weight: 600);
      return;
    }
    final b = node.localBounds.inflate(4),
        s = math.min(size.width / b.width, size.height / b.height);
    canvas.translate(size.width / 2, size.height / 2);
    canvas.scale(node.kind == AxKind.junction ? math.min(s, 1.0) : s);
    canvas.translate(-b.center.dx, -b.center.dy);
    AxSymbolDrawing.draw(canvas, node, live, theme);
  }

  @override
  bool shouldRepaint(_SymbolPainter old) =>
      old.node != node || old.live != live || old.theme != theme;
}

/// Reusable plan geometry, deliberately independent of widget lifecycle.
abstract final class AxSymbolDrawing {
  static void draw(Canvas c, AxNode n, AxLive? live, AxTheme t,
      {bool silhouette = false, bool staticRotor = true}) {
    c.save();
    c.translate(n.position.dx, n.position.dy);
    c.rotate(n.turns * math.pi / 2);
    if (silhouette && n.kind != AxKind.zone && n.kind != AxKind.label) {
      c.drawRRect(
          RRect.fromRectAndRadius(
              n.localBounds.inflate(6), const Radius.circular(4)),
          axFill(t.canvas));
    }
    final state = axStateColor(live, t, pump: n.kind == AxKind.pump);
    switch (n.kind) {
      case AxKind.valve:
        _valve(c, n, live, t, state);
      case AxKind.pump:
        _pump(c, live, t, state, staticRotor);
      case AxKind.tank:
        _tank(c, n, live, t);
      case AxKind.sensor:
        c.drawLine(Offset.zero, const Offset(0, 40), axStroke(t.line));
        c.drawCircle(Offset.zero, 24, axFill(t.surface1));
        c.drawCircle(Offset.zero, 24, axStroke(t.line));
        c.drawLine(
            const Offset(-23, 5), const Offset(23, 5), axStroke(t.line, 1));
        c.save();
        c.rotate(-n.turns * math.pi / 2);
        axText(c, '${n.props['letters'] ?? 'PT'}', const Offset(0, -16), t,
            weight: 600, size: 15, center: true);
        axText(c, '${n.props['unit'] ?? ''}', const Offset(0, 9), t,
            color: t.text3, size: 12, center: true);
        c.restore();
      case AxKind.junction:
        c.drawCircle(Offset.zero, 4, axFill(t.line));
      case AxKind.terminal:
        final sink = n.props['role'] == 'sink';
        final points = sink
            ? [
                const Offset(-20, -12),
                const Offset(2, -12),
                const Offset(20, 0),
                const Offset(2, 12),
                const Offset(-20, 12)
              ]
            : [
                const Offset(-20, -12),
                const Offset(4, -12),
                const Offset(20, 0),
                const Offset(4, 12),
                const Offset(-20, 12),
                const Offset(-8, 0)
              ];
        c.drawPath(axPolygon(points), axFill(t.surface2));
        c.drawPath(axPolygon(points), axStroke(t.line));
      case AxKind.filter:
        c.drawLine(
            const Offset(-40, 0), const Offset(40, 0), axStroke(t.line, 2));
        final body = axPolygon([
          const Offset(-26, -21),
          const Offset(26, -21),
          const Offset(26, 21),
          const Offset(-26, 21)
        ]);
        c.drawPath(body, axFill(t.surface1));
        c.drawPath(body, axStroke(t.line));
        c.save();
        c.clipPath(body);
        for (var x = -50.0; x < 60; x += 10) {
          c.drawLine(Offset(x, 21), Offset(x + 30, -21),
              axStroke(t.line.withValues(alpha: .7), 1));
        }
        c.restore();
        _flanges(c, 34, t);
      case AxKind.exchanger:
        c.drawLine(
            const Offset(-60, 0), const Offset(60, 0), axStroke(t.line, 2));
        c.drawRRect(
            RRect.fromRectAndRadius(const Rect.fromLTRB(-42, -27, 42, 27),
                const Radius.circular(24)),
            axFill(t.surface1));
        c.drawRRect(
            RRect.fromRectAndRadius(const Rect.fromLTRB(-42, -27, 42, 27),
                const Radius.circular(24)),
            axStroke(t.line));
        c.drawPath(
            Path()
              ..moveTo(-48, 0)
              ..lineTo(-28, 0)
              ..lineTo(-20, -13)
              ..lineTo(-5, 13)
              ..lineTo(10, -13)
              ..lineTo(24, 13)
              ..lineTo(31, 0)
              ..lineTo(48, 0),
            axStroke(t.text2, 1.5));
      case AxKind.zone:
        final r = n.localBounds;
        c.drawRect(r, axFill(t.brass.withValues(alpha: .025)));
        axDashed(c, Path()..addRect(r), t.line.withValues(alpha: .5));
      case AxKind.label:
        break;
    }
    // Dashed outline: the device is known but its state is not arriving. A plan without live data stays clean.
    if (live != null &&
        !live.online &&
        ![AxKind.zone, AxKind.label, AxKind.junction].contains(n.kind)) {
      axDashed(
          c,
          Path()
            ..addRRect(RRect.fromRectAndRadius(
                n.localBounds.inflate(4), const Radius.circular(3))),
          t.offline.withValues(alpha: .55),
          width: 1,
          dash: 3,
          gap: 4);
    }
    c.restore();
  }

  static void _flanges(Canvas c, double x, AxTheme t) {
    for (final d in [-x, x]) {
      c.drawLine(Offset(d, -10), Offset(d, 10), axStroke(t.line, 2));
    }
  }

  static void _valve(Canvas c, AxNode n, AxLive? l, AxTheme t, Color state) {
    c.drawLine(const Offset(-40, 0), const Offset(40, 0), axStroke(t.line, 2));
    _flanges(c, 35, t);
    c.drawLine(const Offset(0, -5), const Offset(0, -38), axStroke(t.text2, 2));
    c.drawLine(const Offset(-8, -30), const Offset(8, -30), axStroke(t.line));
    final actuator = RRect.fromRectAndRadius(
        const Rect.fromLTRB(-18, -58, 18, -36), const Radius.circular(2));
    c.drawRRect(actuator, axFill(t.surface3));
    c.drawRRect(actuator, axStroke(t.line));
    axText(c, 'M', const Offset(0, -55), t,
        size: 14, weight: 600, center: true);
    final body = Path()
      ..moveTo(-28, -19)
      ..lineTo(0, 0)
      ..lineTo(-28, 19)
      ..close()
      ..moveTo(28, -19)
      ..lineTo(0, 0)
      ..lineTo(28, 19)
      ..close();
    c.drawPath(body, axFill(t.surface1));
    final pos = (l?.position ?? 0).clamp(0.0, 1.0);
    c.save();
    c.clipPath(body);
    // Closed metal and open aperture share the exact same silhouette.
    if (l?.position != null) {
      c.drawRect(const Rect.fromLTRB(-30, -20, 30, 20),
          axFill(t.closed.withValues(alpha: .65)));
    }
    c.drawRect(Rect.fromLTRB(-30, 20 - 40 * pos, 30, 20), axFill(t.canvas));
    c.drawRect(Rect.fromLTRB(-30, 20 - 40 * pos, 30, 20),
        axFill(state.withValues(alpha: .15)));
    if (pos > 0 && pos < 1) {
      c.drawLine(Offset(-30, 20 - 40 * pos), Offset(30, 20 - 40 * pos),
          axStroke(state.withValues(alpha: .75), 1));
    }
    c.restore();
    c.drawPath(body, axStroke(state, 1.8));
    switch (n.valveStyle) {
      case AxValveStyle.ball:
        c.drawCircle(Offset.zero, 9, axFill(t.surface1));
        c.drawCircle(Offset.zero, 9, axStroke(state, 1.5));
        c.drawLine(Offset(-6 * pos, -6), Offset(6 * pos, 6), axStroke(state));
      case AxValveStyle.butterfly:
        c.save();
        c.rotate(-math.pi / 4 + pos * math.pi / 2);
        c.drawLine(
            const Offset(0, -13), const Offset(0, 13), axStroke(state, 3));
        c.restore();
      case AxValveStyle.globe:
        c.drawCircle(Offset.zero, 5, axFill(state));
      case AxValveStyle.gate:
        break;
    }
    if (l?.motion != AxMotion.none && l != null) {
      final d = l.motion == AxMotion.opening ? -1.0 : 1.0;
      for (final y in [-49.0, -41.0]) {
        c.drawPath(
            Path()
              ..moveTo(24, y - d * 3)
              ..lineTo(28, y + d * 2)
              ..lineTo(32, y - d * 3),
            axStroke(t.moving, 1.7));
      }
    }
    if (l != null &&
        (l.pending || l.motion != AxMotion.none) &&
        l.target != null) {
      final y = 20 - l.target!.clamp(0.0, 1.0) * 40;
      c.drawLine(Offset(32, y), Offset(39, y), axStroke(t.brass, 2));
    }
    if (l != null && (l.pending || l.motion != AxMotion.none)) {
      c.drawCircle(const Offset(-23, -48), 3,
          l.pending ? axStroke(t.brass) : axFill(t.brass));
    }
    var x = -27.0;
    if (l?.fault ?? false) {
      axBadge(c, Offset(x, -65), t.fault, '!', t);
      x += 20;
    }
    if (l?.local ?? false) {
      axBadge(c, Offset(x, -65), t.local, 'hand', t);
      x += 20;
    }
    if (l?.interlocked ?? false) {
      axBadge(c, Offset(x, -65), t.interlocked, 'lock', t);
    }
    if (l?.warning ?? false) {
      axBadge(c, const Offset(28, 23), t.warning, 'w', t);
    }
  }

  static void _pump(Canvas c, AxLive? l, AxTheme t, Color state, bool rotor) {
    c.drawLine(const Offset(-40, 0), const Offset(40, 0), axStroke(t.line, 2));
    c.drawCircle(Offset.zero, 27, axFill(t.surface1));
    c.drawCircle(Offset.zero, 27, axStroke(state, 1.8));
    c.drawPath(
        axPolygon(
            [const Offset(10, -12), const Offset(28, 0), const Offset(10, 12)]),
        axFill(l?.running == true ? state : t.closed));
    if (rotor) axImpeller(c, const Offset(-4, 0), 12, 0, state);
    c.drawLine(
        const Offset(-20, 29), const Offset(20, 29), axStroke(t.line, 2));
    if (l?.fault ?? false) axBadge(c, const Offset(26, -25), t.fault, '!', t);
    if (l?.local ?? false) {
      axBadge(c, const Offset(-26, -25), t.local, 'hand', t);
    }
    if (l?.interlocked ?? false) {
      axBadge(c, const Offset(26, 25), t.interlocked, 'lock', t);
    }
  }

  static Path vessel(Rect r) => Path()
    ..moveTo(r.left, r.top + 20)
    ..cubicTo(r.left, r.top - 7, r.right, r.top - 7, r.right, r.top + 20)
    ..lineTo(r.right, r.bottom - 20)
    ..cubicTo(
        r.right, r.bottom + 7, r.left, r.bottom + 7, r.left, r.bottom - 20)
    ..close();
  static void _tank(Canvas c, AxNode n, AxLive? l, AxTheme t) {
    final r = n.localBounds, path = vessel(r);
    c.drawPath(path, axFill(t.surface1));
    c.save();
    c.clipPath(path);
    final level = (l?.value ?? .0).clamp(0.0, 1.0),
        top = r.bottom - r.height * level;
    c.drawRect(Rect.fromLTRB(r.left, top, r.right, r.bottom),
        axFill(t.waterStart.withValues(alpha: .26)));
    if (l?.value != null) {
      c.drawLine(Offset(r.left, top), Offset(r.right, top),
          axStroke(t.waterEnd.withValues(alpha: .65), 1.2));
    }
    c.restore();
    c.drawPath(path, axStroke(t.line, 1.8));
    c.drawArc(Rect.fromLTRB(r.left, r.top + 2, r.right, r.top + 36), 0, math.pi,
        false, axStroke(t.line.withValues(alpha: .6), 1));
    for (var y = r.top + 40; y < r.bottom - 10; y += 20) {
      c.drawLine(
          Offset(r.right - 11, y), Offset(r.right - 5, y), axStroke(t.line, 1));
    }
    c.save();
    c.rotate(-n.turns * math.pi / 2);
    axText(
        c,
        l?.valueText ?? (l?.value == null ? '—' : '${(level * 100).round()}%'),
        Offset(0, r.center.dy - 11),
        t,
        size: 22,
        center: true,
        weight: 500);
    c.restore();
  }

  /// Tag, title and value of one node, laid out for the current zoom.
  static AxLabelBlock? labels(AxNode n, AxLive? live, AxTheme t,
      {double scale = 1}) {
    if (n.kind == AxKind.junction) return null;
    final b = n.bounds;
    final textScale = 1 / scale.clamp(.15, 1.0);
    if (n.kind == AxKind.zone || n.kind == AxKind.label) {
      final zone = n.kind == AxKind.zone;
      final size = (n.props['textSize'] as num?)?.toDouble() ?? 14;
      return AxLabelBlock(
          zone ? 4 : 1,
          b.topLeft + const Offset(12, 10),
          false,
          zone && scale < .22
              ? const []
              : [
                  axLine(n.title.isEmpty ? n.tag : n.title, t,
                      size: zone ? math.max(size, 12 * textScale) : size,
                      tag: true,
                      weight: 600,
                      color: zone ? t.text3 : t.text2,
                      maxWidth: math.max(20, b.width - 24))
                ],
          2);
    }
    final right = n.kind == AxKind.sensor;
    final controllable = n.kind == AxKind.valve || n.kind == AxKind.pump;
    final maxWidth = (controllable ? 145.0 : 220.0) * textScale;
    final urgent =
        live != null && live.online && (live.fault || live.motion != AxMotion.none);
    final lines = <TextPainter>[];
    if (scale >= .22 && n.tag.isNotEmpty) {
      lines.add(axLine(n.tag, t,
          size: (scale < .55 ? 11.5 : 13) * textScale,
          tag: true,
          weight: 600,
          maxWidth: maxWidth));
    }
    if (scale >= .7 && n.title.isNotEmpty) {
      lines.add(axLine(n.title, t,
          size: 12 * textScale, color: t.text2, maxWidth: maxWidth));
    }
    if ((scale >= .35 || urgent && scale >= .22) &&
        live != null &&
        (controllable || right)) {
      final percent = live.position == null
          ? '—'
          : '${(live.position!.clamp(0.0, 1.0) * 100).round()}%';
      // Zoomed out there is room for the number only; colour and shape carry the state.
      final value = !live.online
          ? scale < .7
              ? ''
              : 'Əlaqə yoxdur'
          : n.kind == AxKind.valve
              ? scale < .7
                  ? percent
                  : '$percent · ${live.stateText}'
              : n.kind == AxKind.pump
                  ? live.running
                      ? (live.speed ?? 0) > 0 && live.speed! < .995
                          ? '${(live.speed! * 100).round()}%'
                          : 'İşləyir'
                      : 'Dayanıb'
                  : live.valueText ??
                      (live.value != null
                          ? '${live.value} ${n.props['unit'] ?? ''}'
                          : '—');
      if (value.isNotEmpty) {
        lines.add(axLine(value, t,
            size: (scale < .55 ? 11.5 : 12) * textScale,
            weight: 500,
            color: right && !live.fault && !live.warning
                ? t.text2
                : axStateColor(live, t, pump: n.kind == AxKind.pump),
            maxWidth: maxWidth));
      }
    }
    if (lines.isEmpty) return null;
    return AxLabelBlock(
        live?.fault == true
            ? 0
            : urgent
                ? 1
                : controllable
                    ? 2
                    : 3,
        right
            ? Offset(b.right + 10 * textScale, b.top + 3)
            : Offset(b.center.dx, b.bottom + 9 * textScale),
        !right,
        lines,
        2 * textScale);
  }
}

/// Text lines of one symbol. Lower [priority] wins when two blocks would overlap.
class AxLabelBlock {
  AxLabelBlock(this.priority, this.at, this.center, this.lines, this.gap);
  final int priority;
  final Offset at;
  final bool center;
  final List<TextPainter> lines;
  final double gap;

  late final Rect bounds = () {
    var w = 0.0, h = 0.0;
    for (final l in lines) {
      w = math.max(w, l.width);
      h += l.height + gap;
    }
    return Rect.fromLTWH(center ? at.dx - w / 2 : at.dx, at.dy, w, h);
  }();

  void paint(Canvas c, AxTheme t, {bool plate = false}) {
    if (plate) {
      c.drawRRect(
          RRect.fromRectAndRadius(
              bounds.inflate(gap * 1.5), Radius.circular(gap)),
          axFill(t.canvas.withValues(alpha: .86)));
    }
    var y = at.dy;
    for (final l in lines) {
      l.paint(c, Offset(center ? at.dx - l.width / 2 : at.dx, y));
      y += l.height + gap;
    }
  }
}
