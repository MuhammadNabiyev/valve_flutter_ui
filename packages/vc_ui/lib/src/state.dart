import 'dart:math' as math;
import 'package:axin/axin.dart';
import 'package:flutter/material.dart';
import 'tokens.dart';

/// What an operator needs to know first about a device. Always shown as shape + word, never colour alone.
enum VcState {
  open('Açıq', Vc.open),
  partial('Qismən açıq', Vc.open),
  closed('Bağlı', Vc.closed),
  opening('Açılır', Vc.moving),
  closing('Bağlanır', Vc.moving),
  running('İşləyir', Vc.open),
  stopped('Dayanıb', Vc.closed),
  starting('İşə düşür', Vc.moving),
  stopping('Dayanır', Vc.moving),
  normal('Normal', Vc.open),
  warning('Hədd keçilib', Vc.warning),
  fault('Nasazlıq', Vc.fault),
  unknown('Məlum deyil', Vc.offline),
  offline('Əlaqə yoxdur', Vc.offline);

  const VcState(this.text, this.color);
  final String text;
  final Color color;

  static VcState of(AxKind kind, AxLive? l) {
    if (l == null || !l.online) return offline;
    if (l.fault) return fault;
    switch (kind) {
      case AxKind.pump:
        if (l.motion == AxMotion.opening) return starting;
        if (l.motion == AxMotion.closing) return stopping;
        return l.running ? running : stopped;
      case AxKind.sensor:
      case AxKind.tank:
        return l.warning ? warning : normal;
      default:
        if (l.motion == AxMotion.opening) return opening;
        if (l.motion == AxMotion.closing) return closing;
        if (l.closedLimit) return closed;
        if (l.openLimit) return open;
        final p = l.position;
        if (p == null) return unknown;
        return p <= .01 ? closed : (p >= .99 ? open : partial);
    }
  }

  /// Faults first, then what moves, then the rest: the order an operator scans a list in.
  int get urgency => switch (this) {
        fault => 0,
        warning => 1,
        offline || unknown => 2,
        opening || closing || starting || stopping => 3,
        _ => 4,
      };
}

class VcStateMark extends StatelessWidget {
  const VcStateMark(this.state, {super.key, this.size = 14});
  final VcState state;
  final double size;
  @override
  Widget build(BuildContext context) => CustomPaint(size: Size.square(size), painter: _MarkPainter(state));
}

class _MarkPainter extends CustomPainter {
  const _MarkPainter(this.state);
  final VcState state;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width, c = Offset(s / 2, s / 2), r = s * .39;
    final fill = Paint()..color = state.color;
    final stroke = Paint()
      ..color = state.color
      ..style = PaintingStyle.stroke
      ..strokeWidth = s * .13
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round;
    Path polygon(int n, double start, double radius) => Path()
      ..addPolygon([for (var i = 0; i < n; i++) c + Offset.fromDirection(start + i * 2 * math.pi / n, radius)], true);

    switch (state) {
      case VcState.open || VcState.normal:
        canvas.drawCircle(c, r, stroke);
      case VcState.partial:
        canvas.drawCircle(c, r, stroke);
        canvas.drawArc(Rect.fromCircle(center: c, radius: r), 0, math.pi, true, fill);
      case VcState.closed || VcState.stopped:
        canvas.drawRect(Rect.fromCenter(center: c, width: s * .66, height: s * .66), fill);
      case VcState.running:
        canvas.drawPath(polygon(3, 0, s * .46).shift(Offset(-s * .05, 0)), fill);
      case VcState.opening || VcState.closing || VcState.starting || VcState.stopping:
        final up = state == VcState.opening || state == VcState.starting;
        for (final dy in [-.2, .18]) {
          final y = c.dy + dy * s, d = up ? s * .16 : -s * .16;
          canvas.drawPath(Path()..moveTo(c.dx - s * .32, y + d)..lineTo(c.dx, y - d)..lineTo(c.dx + s * .32, y + d), stroke);
        }
      case VcState.warning:
        canvas.drawPath(polygon(3, -math.pi / 2, s * .5).shift(Offset(0, s * .08)), fill);
      case VcState.fault:
        canvas.drawPath(polygon(8, math.pi / 8, s * .5), fill);
        canvas.drawLine(c.translate(0, -s * .22), c.translate(0, s * .04), Paint()..color = Vc.canvas..strokeWidth = s * .14..strokeCap = StrokeCap.round);
        canvas.drawCircle(c.translate(0, s * .25), s * .08, Paint()..color = Vc.canvas);
      case VcState.offline || VcState.unknown:
        for (var i = 0; i < 5; i++) {
          canvas.drawArc(Rect.fromCircle(center: c, radius: r), i * 2 * math.pi / 5, math.pi / 5, false, stroke);
        }
    }
  }

  @override
  bool shouldRepaint(_MarkPainter old) => old.state != state;
}

class VcStateLabel extends StatelessWidget {
  const VcStateLabel(this.state, {super.key, this.text, this.style});
  final VcState state;
  final String? text;
  final TextStyle? style;
  @override
  Widget build(BuildContext context) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          ExcludeSemantics(child: VcStateMark(state, size: 13)),
          const SizedBox(width: 7),
          Flexible(child: Text(text ?? state.text, maxLines: 1, overflow: TextOverflow.ellipsis, style: (style ?? VcType.small).on(state.color))),
        ],
      );
}

/// A small boxed word: role, "Yerli idarə", "Göndərilməyib".
class VcBadge extends StatelessWidget {
  const VcBadge(this.text, {super.key, this.color = Vc.text2, this.icon});
  final String text;
  final Color color;
  final IconData? icon;
  @override
  Widget build(BuildContext context) => Container(
        height: 22,
        padding: const EdgeInsets.symmetric(horizontal: 7),
        decoration: BoxDecoration(color: Vc.tint(color, .1), borderRadius: Vc.radius, border: Border.all(color: Vc.tint(color, .35))),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) Padding(padding: const EdgeInsets.only(right: 5), child: Icon(icon, size: 13, color: color)),
            Text(text, style: VcType.meta.on(color).copyWith(height: 1.1)),
          ],
        ),
      );
}
