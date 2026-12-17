import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'ax_controller.dart';
import 'ax_drawing.dart';
import 'ax_flow.dart';
import 'ax_live.dart';
import 'ax_model.dart';
import 'ax_router.dart';
import 'ax_symbols.dart';
import 'ax_theme.dart';

class AxPipeGeometry {
  final AxEdge edge;
  final List<Offset> points;
  final Path path;
  final List<ui.PathMetric> metrics;
  final List<(Path, Paint)> dashes;
  final List<Offset> bridges;
  final Path arrow;
  final Paint arrowPaint;
  AxPipeGeometry(this.edge, this.points, this.path, this.metrics, this.dashes,
      this.bridges, this.arrow, this.arrowPaint);
  factory AxPipeGeometry.build(
      AxEdge edge, AxTheme theme, List<Offset> points, List<Offset> bridges) {
    final path = AxRouter.path(points, bridges: bridges);
    final metrics = path.computeMetrics().toList();
    final colors = theme.medium(edge.medium), dashes = <(Path, Paint)>[];
    for (final metric in metrics) {
      // Two-unit quantization. Paths, metrics and gradient paints are allocated
      // on document/theme changes, never by the frame callback.
      for (var d = 0.0; d < metric.length; d += 2) {
        final end = math.min(d + 12, metric.length),
            a = metric.getTangentForOffset(d)!,
            b = metric.getTangentForOffset(end)!;
        final paint = axStroke(colors.last, 3.5 * edge.width.clamp(.75, 2));
        if ((b.position - a.position).distance > .01) {
          paint.shader = ui.Gradient.linear(a.position, b.position, colors);
        }
        dashes.add((metric.extractPath(d, end), paint));
      }
    }
    final arrow = Path();
    if (metrics.isNotEmpty) {
      final m = metrics.first, tangent = m.getTangentForOffset(m.length * .37)!;
      final v = tangent.vector,
          normal = Offset(-v.dy, v.dx),
          p = tangent.position;
      arrow.moveTo((p - v * 5 + normal * 4).dx, (p - v * 5 + normal * 4).dy);
      arrow.lineTo((p + v * 2).dx, (p + v * 2).dy);
      arrow.lineTo((p - v * 5 - normal * 4).dx, (p - v * 5 - normal * 4).dy);
    }
    return AxPipeGeometry(edge, points, path, metrics, dashes, bridges, arrow,
        axStroke(colors.last, 1.8));
  }
}

class AxScene extends ChangeNotifier {
  final AxController controller;
  AxTheme theme;
  bool transparent;
  AxDocument? _routed;
  AxTheme? _routedTheme;
  ui.Picture? _picture;
  ui.Picture? _labelsPicture;
  double _recordedLabelScale = 1;
  final pipes = <String, AxPipeGeometry>{};
  final _rotors = <(Offset, bool, ui.Picture)>[];
  final _travels = <(List<Offset>, ui.Picture)>[];
  Map<String, double> flow = {};
  double labelScale = 1;
  AxScene(this.controller, this.theme, this.transparent) {
    controller.addListener(_documentChanged);
    controller.liveChanges.addListener(_liveChanged);
    rebuild();
  }
  void _documentChanged() {
    if (controller.document != _routed) {
      rebuild();
    } else {
      notifyListeners();
    }
  }

  void _liveChanged() {
    _record();
    flow = AxFlow.solve(controller.document, controller.live);
    notifyListeners();
  }

  void configure(AxTheme next, bool clear, double scale) {
    double bucket(double s) => s < .22
        ? 0
        : s < .35
            ? .22
            : s < .55
                ? .35
                : s < .7
                    ? .55
                    : 1;
    final changed = theme != next ||
        transparent != clear ||
        bucket(labelScale) != bucket(scale) ||
        (scale < 1 && (scale / _recordedLabelScale - 1).abs() > .04);
    theme = next;
    transparent = clear;
    labelScale = scale;
    if (theme != _routedTheme) {
      rebuild();
    } else if (changed) {
      _recordLabels();
    }
  }

  void rebuild() {
    final previous = Map.of(pipes), sameTheme = _routedTheme == theme;
    _routed = controller.document;
    _routedTheme = theme;
    pipes.clear();
    final routes = {
      for (final e in controller.document.edges)
        e.id: AxRouter.route(controller.document, e)
    };
    final bridges = <String, List<Offset>>{};
    for (final a in routes.entries) {
      for (var i = 1; i < a.value.length; i++) {
        final p = a.value[i - 1], q = a.value[i];
        if (p.dy != q.dy) continue;
        for (final b in routes.entries) {
          if (a.key == b.key) continue;
          for (var j = 1; j < b.value.length; j++) {
            final r = b.value[j - 1], s = b.value[j];
            if (r.dx != s.dx) continue;
            if (r.dx > math.min(p.dx, q.dx) + 16 &&
                r.dx < math.max(p.dx, q.dx) - 16 &&
                p.dy > math.min(r.dy, s.dy) + 16 &&
                p.dy < math.max(r.dy, s.dy) - 16) {
              (bridges[a.key] ??= []).add(Offset(r.dx, p.dy));
            }
          }
        }
      }
    }
    for (final e in controller.document.edges) {
      final old = previous[e.id],
          points = routes[e.id]!,
          crosses = bridges[e.id] ?? <Offset>[];
      pipes[e.id] = sameTheme &&
              old != null &&
              old.edge == e &&
              listEquals(old.points, points) &&
              listEquals(old.bridges, crosses)
          ? old
          : AxPipeGeometry.build(e, theme, points, crosses);
    }
    flow = AxFlow.solve(controller.document, controller.live);
    _record();
    notifyListeners();
  }

  bool get animates =>
      flow.values.any((f) => f > 0) ||
      controller.document.nodes.any((n) {
        final l = controller.liveOf(n.id);
        return l != null &&
            l.online &&
            (l.motion != AxMotion.none || n.kind == AxKind.pump && l.running);
      });
  void _record() {
    _picture?.dispose();
    for (final rotor in _rotors) {
      rotor.$3.dispose();
    }
    _rotors.clear();
    for (final travel in _travels) {
      travel.$2.dispose();
    }
    _travels.clear();
    final recorder = ui.PictureRecorder(),
        c = Canvas(recorder),
        doc = controller.document,
        t = theme;
    if (doc.boundary.length > 2) {
      final p = axPolygon(doc.boundary);
      // Over a map the plant area is muted, so streets stay around the plan and not behind its symbols.
      if (transparent) c.drawPath(p, axFill(t.canvas.withValues(alpha: .72)));
      c.drawPath(p, axFill(t.brass.withValues(alpha: .03)));
      axDashed(c, p, t.line, width: 1.5, dash: 10, gap: 6);
    }
    for (final n in doc.nodes.where((n) => n.kind == AxKind.zone)) {
      AxSymbolDrawing.draw(c, n, controller.liveOf(n.id), t);
    }
    for (final pipe in pipes.values) {
      c.drawPath(
          pipe.path, axStroke(t.canvas, 7 * pipe.edge.width.clamp(.75, 2)));
      c.drawPath(pipe.path,
          axStroke(t.emptyPipe, 3.5 * pipe.edge.width.clamp(.75, 2)));
    }
    _crossings(c);
    for (final n in doc.nodes.where((n) => n.kind != AxKind.zone)) {
      AxSymbolDrawing.draw(c, n, controller.liveOf(n.id), t,
          silhouette: transparent && doc.boundary.length < 3,
          staticRotor: false);
    }
    for (final n in doc.nodes.where((n) => n.kind == AxKind.pump)) {
      final l = controller.liveOf(n.id), r = ui.PictureRecorder();
      axImpeller(Canvas(r), Offset.zero, 12, 0, axStateColor(l, t, pump: true));
      _rotors.add((
        n.position + axRotate(const Offset(-4, 0), n.turns),
        l?.online == true && l?.running == true,
        r.endRecording()
      ));
    }
    for (final n in doc.nodes.where((n) => n.kind == AxKind.valve)) {
      final l = controller.liveOf(n.id);
      if (l == null || !l.online || l.motion == AxMotion.none) continue;
      final r = ui.PictureRecorder();
      Canvas(r).drawCircle(Offset.zero, 1.5, axFill(t.moving));
      _travels.add((
        List.generate(
            12,
            (i) =>
                n.position +
                axRotate(
                    Offset(0,
                        -26 + i / 2 * (l.motion == AxMotion.opening ? -1 : 1)),
                    n.turns)),
        r.endRecording()
      ));
    }
    _picture = recorder.endRecording();
    _recordLabels();
  }

  void _recordLabels() {
    _labelsPicture?.dispose();
    final recorder = ui.PictureRecorder(), c = Canvas(recorder);
    // Text keeps its screen size while the plan shrinks, so neighbours start to collide: the less
    // important label is left out instead of being drawn on top of another one.
    final blocks = [
      for (final n in controller.document.nodes)
        if (AxSymbolDrawing.labels(n, controller.liveOf(n.id), theme,
                scale: labelScale)
            case final b?)
          b
    ];
    final order = [for (var i = 0; i < blocks.length; i++) i]..sort((a, b) {
        final p = blocks[a].priority.compareTo(blocks[b].priority);
        return p != 0 ? p : a.compareTo(b);
      });
    final taken = <Rect>[];
    for (final i in order) {
      final b = blocks[i], r = b.bounds;
      if (taken.any((t) => t.overlaps(r))) continue;
      taken.add(r.inflate(2));
      b.paint(c, theme,
          plate: transparent &&
              b.priority < 4 &&
              controller.document.boundary.length < 3);
    }
    _labelsPicture = recorder.endRecording();
    _recordedLabelScale = labelScale;
  }

  void _crossings(Canvas c) {
    for (final pipe in pipes.values) {
      for (final b in pipe.bridges) {
        final bridge = Path()
          ..moveTo(b.dx - 8, b.dy)
          ..cubicTo(b.dx - 5, b.dy - 10, b.dx + 5, b.dy - 10, b.dx + 8, b.dy);
        c.drawPath(
            bridge, axStroke(theme.canvas, 7 * pipe.edge.width.clamp(.75, 2)));
        c.drawPath(bridge,
            axStroke(theme.emptyPipe, 3.5 * pipe.edge.width.clamp(.75, 2)));
      }
    }
  }

  void drawStatic(Canvas c) {
    if (_picture != null) c.drawPicture(_picture!);
    if (_labelsPicture != null) c.drawPicture(_labelsPicture!);
  }

  void drawFlow(Canvas c, double seconds,
      {required bool reduced, required bool showFlow}) {
    if (showFlow) {
      for (final pipe in pipes.values) {
        final f = flow[pipe.edge.id] ?? 0;
        if (f <= 0) continue;
        if (reduced) {
          c.drawPath(pipe.arrow, pipe.arrowPaint);
          continue;
        }
        final phase = ((seconds * (10 + 24 * f) / 2).floor() % 22);
        for (var i = phase; i < pipe.dashes.length; i += 22) {
          final dash = pipe.dashes[i];
          c.drawPath(dash.$1, dash.$2);
        }
      }
    }
    for (final (p, running, picture) in _rotors) {
      c.save();
      c.translate(p.dx, p.dy);
      if (running && !reduced) c.rotate(seconds * 3.2);
      c.drawPicture(picture);
      c.restore();
    }
    if (!reduced) {
      for (final (points, picture) in _travels) {
        final p = points[(seconds * 20).floor() % points.length];
        c.save();
        c.translate(p.dx, p.dy);
        c.drawPicture(picture);
        c.restore();
      }
    }
  }

  AxNode? nodeAt(Offset p) {
    for (final n in controller.document.nodes.reversed) {
      if (n.kind != AxKind.zone && n.bounds.inflate(6).contains(p)) return n;
    }
    return null;
  }

  (AxNode, AxPort)? portAt(Offset p, double scale) {
    (AxNode, AxPort)? nearest;
    var distance = 10 / scale.clamp(.3, 8);
    for (final n in controller.document.nodes.reversed) {
      for (final port in n.ports) {
        final at = n.position +
                port.offset +
                (n.kind == AxKind.junction
                    ? axDirection(port.dir) * 8 / scale
                    : Offset.zero),
            d = (at - p).distance;
        if (d < distance) {
          nearest = (n, port);
          distance = d;
        }
      }
    }
    return nearest;
  }

  (AxPipeGeometry, int)? edgeAt(Offset p, double scale) {
    for (final pipe in pipes.values.toList().reversed) {
      for (var i = 1; i < pipe.points.length; i++) {
        if (AxRouter.distance(p, pipe.points[i - 1], pipe.points[i]) <
            7 / scale.clamp(.2, 8)) {
          return (pipe, i);
        }
      }
    }
    return null;
  }

  bool hit(Offset plan, double scale) =>
      nodeAt(plan) != null || edgeAt(plan, scale) != null;
  @override
  void dispose() {
    controller.removeListener(_documentChanged);
    controller.liveChanges.removeListener(_liveChanged);
    _picture?.dispose();
    _labelsPicture?.dispose();
    for (final rotor in _rotors) {
      rotor.$3.dispose();
    }
    for (final travel in _travels) {
      travel.$2.dispose();
    }
    super.dispose();
  }
}

class AxStaticPainter extends CustomPainter {
  final AxScene scene;
  final AxViewport Function() camera;
  final bool grid;
  AxStaticPainter(this.scene, this.camera, {required this.grid})
      : super(repaint: scene);
  @override
  void paint(Canvas c, Size size) {
    final v = camera(), t = scene.theme;
    if (!scene.transparent) c.drawRect(Offset.zero & size, axFill(t.canvas));
    c.save();
    c.clipRect(Offset.zero & size);
    c.translate(v.offset.dx, v.offset.dy);
    c.scale(v.scale);
    if (grid && !scene.transparent && v.scale >= .35) {
      final tl = v.toPlan(Offset.zero),
          br = v.toPlan(size.bottomRight(Offset.zero));
      final paint = axFill(t.hairline.withValues(alpha: .65));
      for (var x = (tl.dx / 20).floor() * 20.0; x < br.dx; x += 20) {
        for (var y = (tl.dy / 20).floor() * 20.0; y < br.dy; y += 20) {
          c.drawCircle(Offset(x, y), .7 / v.scale, paint);
        }
      }
    }
    scene.drawStatic(c);
    c.restore();
  }

  @override
  bool shouldRepaint(AxStaticPainter old) =>
      old.scene != scene || old.grid != grid || old.camera != camera;
  @override
  SemanticsBuilderCallback get semanticsBuilder => (size) {
        final v = camera();
        return [
          for (final n in scene.controller.document.nodes
              .where((n) => n.kind != AxKind.zone))
            CustomPainterSemantics(
                rect: Rect.fromPoints(v.toScreen(n.bounds.topLeft),
                    v.toScreen(n.bounds.bottomRight)),
                properties: SemanticsProperties(
                    label:
                        '${n.tag}, ${n.title}, ${scene.controller.liveOf(n.id)?.describe(n.kind) ?? 'Əlaqə yoxdur'}',
                    textDirection: TextDirection.ltr))
        ];
      };
  @override
  bool shouldRebuildSemantics(AxStaticPainter oldDelegate) => true;
}

class AxFlowPainter extends CustomPainter {
  final AxScene scene;
  final AxViewport Function() camera;
  final ValueNotifier<double> clock;
  final bool reduced, showFlow;
  AxFlowPainter(this.scene, this.camera, this.clock,
      {required this.reduced, required this.showFlow, required super.repaint});
  @override
  void paint(Canvas c, Size size) {
    final v = camera();
    c.save();
    c.clipRect(Offset.zero & size);
    c.translate(v.offset.dx, v.offset.dy);
    c.scale(v.scale);
    scene.drawFlow(c, clock.value, reduced: reduced, showFlow: showFlow);
    c.restore();
  }

  @override
  bool shouldRepaint(AxFlowPainter old) => true;
}
