import 'dart:math' as math;
import 'package:flutter/widgets.dart';
import 'ax_controller.dart';
import 'ax_drawing.dart';
import 'ax_model.dart';
import 'ax_router.dart';
import 'ax_theme.dart';

class AxMinimap extends StatelessWidget {
  final AxController controller;
  final Size size;
  final AxTheme theme;
  const AxMinimap(
      {super.key,
      required this.controller,
      this.size = const Size(180, 120),
      this.theme = AxTheme.dark});
  @override
  Widget build(BuildContext context) => Semantics(
      label: 'Planın icmalı',
      child: GestureDetector(
          onTapDown: (details) {
            final b = controller.document.contentBounds.inflate(40),
                s = math.min(size.width / math.max(1, b.width),
                    size.height / math.max(1, b.height));
            final offset = size.center(Offset.zero) - b.center * s;
            final point = (details.localPosition - offset) / s;
            // Preserve the viewport's current screen centre.
            final screen = controller.viewSize.center(Offset.zero);
            controller.setViewport(AxViewport(
                scale: controller.viewport.scale,
                offset: screen - point * controller.viewport.scale));
          },
          child: RepaintBoundary(
              child: SizedBox.fromSize(
                  size: size,
                  child: CustomPaint(
                      painter: _MinimapPainter(controller, theme))))));
}

class _MinimapPainter extends CustomPainter {
  final AxController controller;
  final AxTheme theme;
  AxDocument? _document;
  List<List<Offset>> _routes = [];
  _MinimapPainter(this.controller, this.theme) : super(repaint: controller);
  @override
  void paint(Canvas c, Size size) {
    c.drawRRect(
        RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(4)),
        axFill(theme.surface1));
    c.save();
    c.clipRect(Offset.zero & size);
    final b = controller.document.contentBounds.inflate(40),
        s = math.min(size.width / math.max(1, b.width),
            size.height / math.max(1, b.height)),
        offset = size.center(Offset.zero) - b.center * s;
    c.translate(offset.dx, offset.dy);
    c.scale(s);
    if (_document != controller.document) {
      _document = controller.document;
      _routes = controller.document.edges
          .map((e) => AxRouter.route(controller.document, e))
          .toList();
    }
    if (controller.document.boundary.length > 2) {
      c.drawPath(axPolygon(controller.document.boundary),
          axStroke(theme.hairline, 1 / s));
    }
    for (final points in _routes) {
      c.drawPath(AxRouter.path(points), axStroke(theme.line, 1 / s));
    }
    for (final n in controller.document.nodes
        .where((n) => n.kind != AxKind.zone && n.kind != AxKind.label)) {
      c.drawRect(
          n.bounds,
          axFill(
              controller.selection.contains(n.id) ? theme.brass : theme.text3));
    }
    final v = controller.viewport,
        view = Rect.fromPoints(v.toPlan(Offset.zero),
            v.toPlan(controller.viewSize.bottomRight(Offset.zero)));
    c.drawRect(view, axFill(theme.brass.withValues(alpha: .06)));
    c.drawRect(view, axStroke(theme.brass, 1 / s));
    c.restore();
    c.drawRRect(
        RRect.fromRectAndRadius(
            (Offset.zero & size).deflate(.5), const Radius.circular(4)),
        axStroke(theme.hairline, 1));
  }

  @override
  bool shouldRepaint(_MinimapPainter old) =>
      old.controller != controller || old.theme != theme;
}
