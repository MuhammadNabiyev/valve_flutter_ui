part of 'ax_diagram.dart';

class _OverlayPainter extends CustomPainter {
  final _AxDiagramState state;
  _OverlayPainter(this.state) : super(repaint: state.overlay);
  @override
  void paint(Canvas c, Size size) {
    final s = state,
        v = s.camera,
        t = s.widget.theme,
        controller = s.controller,
        unit = 1 / v.scale;
    c.save();
    c.clipRect(Offset.zero & size);
    c.translate(v.offset.dx, v.offset.dy);
    c.scale(v.scale);
    for (final id in controller.selection) {
      final n = controller.document.node(id);
      if (n != null) {
        final r = n.bounds.inflate(8 * unit);
        c.drawRRect(RRect.fromRectAndRadius(r, Radius.circular(3 * unit)),
            axStroke(t.brass, 1.2 * unit));
        if (controller.mode == AxMode.edit) {
          for (final p in [
            r.topLeft,
            r.topRight,
            r.bottomLeft,
            r.bottomRight
          ]) {
            c.drawRect(
                Rect.fromCenter(center: p, width: 5 * unit, height: 5 * unit),
                axFill(t.brass));
          }
        }
      } else {
        final pipe = s.scene.pipes[id];
        if (pipe != null) {
          c.drawPath(
              pipe.path, axStroke(t.brass.withValues(alpha: .6), 9 * unit));
        }
      }
    }
    if (controller.mode == AxMode.edit) {
      for (final n in controller.document.nodes) {
        if (s.connection == null &&
            n.id != s.hovered?.id &&
            !controller.selection.contains(n.id)) {
          continue;
        }
        for (final port in n.ports) {
          final p = n.position +
              port.offset +
              (n.kind == AxKind.junction
                  ? axDirection(port.dir) * 8 * unit
                  : Offset.zero);
          final target =
              s.targetPort?.$1.id == n.id && s.targetPort?.$2.id == port.id;
          final valid = s.connection != null &&
              !(s.connection!.$1.id == n.id && s.connection!.$2.id == port.id);
          c.drawCircle(p, (target ? 7 : 4) * unit, axFill(t.canvas));
          c.drawCircle(p, (target ? 7 : 4) * unit,
              axStroke(target || valid ? t.open : t.brass, 1.5 * unit));
        }
      }
    }
    if (s.connection != null && s.pointer != null) {
      final a = s.connection!.$1.position + s.connection!.$2.offset;
      final b = s.targetPort == null
          ? s.pointer!
          : s.targetPort!.$1.position + s.targetPort!.$2.offset;
      final path = AxRouter.path([
        a,
        Offset((a.dx + b.dx) / 2, a.dy),
        Offset((a.dx + b.dx) / 2, b.dy),
        b
      ]);
      axDashed(c, path, t.brass,
          width: 1.5 * unit, dash: 7 * unit, gap: 4 * unit);
    }
    if (s.marquee != null) {
      c.drawRect(s.marquee!, axFill(t.brass.withValues(alpha: .08)));
      c.drawRect(s.marquee!, axStroke(t.brass, unit));
    }
    for (final (a, b) in s.guides) {
      axDashed(
          c,
          Path()
            ..moveTo(a.dx, a.dy)
            ..lineTo(b.dx, b.dy),
          t.moving,
          width: unit,
          dash: 5 * unit,
          gap: 4 * unit);
    }
    if (controller.mode == AxMode.boundary && s.boundary.isNotEmpty) {
      final path = Path()..addPolygon(s.boundary, s.boundary.length > 2);
      if (s.boundary.length > 2) {
        c.drawPath(path, axFill(t.brass.withValues(alpha: .03)));
      }
      axDashed(c, path, t.brass,
          width: 1.5 * unit, dash: 8 * unit, gap: 4 * unit);
      for (var i = 0; i < s.boundary.length; i++) {
        final p = s.boundary[i];
        c.drawCircle(
            p, 5 * unit, axFill(i == s.boundaryIndex ? t.brass : t.canvas));
        c.drawCircle(p, 5 * unit, axStroke(t.brass, 1.5 * unit));
        if (s.boundary.length > 2) {
          final mid = (p + s.boundary[(i + 1) % s.boundary.length]) / 2;
          c.drawRect(
              Rect.fromCenter(center: mid, width: 5 * unit, height: 5 * unit),
              axFill(t.brass.withValues(alpha: .65)));
        }
      }
    }
    c.restore();
  }

  @override
  bool shouldRepaint(_OverlayPainter old) => true;
}
