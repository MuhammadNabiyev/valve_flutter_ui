import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:plc_core/plc_core.dart';
import 'package:vc_ui/vc_ui.dart';
import 'bench.dart';

const _case = Color(0xFF232B2D);
const _caseEdge = Color(0xFF3B484B);
const _slot = Color(0xFF151A1B);
const _ledOff = Color(0xFF3A4547);
const moduleHeight = 252.0;

/// Montaj relsində S7-1500: CPU və ona lazım olan giriş/çıxış modulları. Hər lampa real kanaldır.
class RackView extends StatefulWidget {
  const RackView({super.key, required this.bench});
  final Bench bench;
  @override
  State<RackView> createState() => _RackViewState();
}

class _RackViewState extends State<RackView> {
  Channel? _hover;

  @override
  Widget build(BuildContext context) {
    final b = widget.bench;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          color: Vc.canvas,
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
          height: moduleHeight + 26,
          child: Row(
            children: [
              Expanded(
                child: Stack(
                  children: [
                    // Montaj relsi modulların arxasından keçir.
                    Positioned(
                      left: 0,
                      right: 0,
                      top: 34,
                      child: Container(height: 12, decoration: const BoxDecoration(color: Color(0xFF2B3537), border: Border.symmetric(horizontal: BorderSide(color: Color(0xFF47575A))))),
                    ),
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          _Cpu(bench: b),
                          for (final m in b.sim.rack) _Module(key: ValueKey(m.slot), bench: b, module: m, onHover: (c) => c == _hover ? null : setState(() => _hover = c)),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 20),
              _EStop(bench: b),
            ],
          ),
        ),
        _Readout(bench: b, hover: _hover),
      ],
    );
  }
}

/// Reykin altındakı sətir: üstündə durulan kanal nəyə qoşulub və indi nə göstərir.
class _Readout extends StatelessWidget {
  const _Readout({required this.bench, required this.hover});
  final Bench bench;
  final Channel? hover;

  @override
  Widget build(BuildContext context) {
    final c = hover;
    return Container(
      height: 34,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      decoration: const BoxDecoration(color: Vc.surface1, border: Border.symmetric(horizontal: BorderSide(color: Vc.hairline))),
      child: Row(
        children: c == null
            ? [
                const _Dot(Vc.open),
                Text('siqnal var', style: VcType.small),
                const SizedBox(width: 16),
                const _Dot(_ledOff),
                Text('siqnal yoxdur', style: VcType.small),
                const SizedBox(width: 16),
                Container(width: 14, height: 9, margin: const EdgeInsets.only(right: 7), decoration: BoxDecoration(border: Border.all(color: Vc.brass, width: 1.5), borderRadius: BorderRadius.circular(2))),
                Text('seçilmiş avadanlığın kanalı', style: VcType.small),
                const Spacer(),
                Text('Lampanın üstünə gəlin: kanalın nəyə qoşulduğu burada yazılır.', style: VcType.small.on(Vc.text3)),
              ]
            : [
                Text(c.address, style: VcType.mono.copyWith(fontSize: 13).on(Vc.brass)),
                const SizedBox(width: 14),
                if (!c.used)
                  Text('Boş kanal, heç nə qoşulmayıb', style: VcType.small.on(Vc.text3))
                else ...[
                  Text(c.tag, style: VcType.tag),
                  const SizedBox(width: 8),
                  Text(c.signal, style: VcType.small),
                  const SizedBox(width: 18),
                  ..._value(c),
                ],
              ],
      ),
    );
  }

  List<Widget> _value(Channel c) {
    if (c.address.contains('W')) {
      final v = bench.analog(c);
      return [Text(v == null ? 'naqil qırılıb' : '${Bench.milliamps(v)}  ·  ${(v * 100).round()}%', style: VcType.label.on(v == null ? Vc.fault : Vc.text))];
    }
    final on = bench.bit(c);
    return [_Dot(on ? Vc.open : _ledOff), Text(on ? '24 V' : '0 V', style: VcType.label)];
  }
}

class _Dot extends StatelessWidget {
  const _Dot(this.color);
  final Color color;
  @override
  Widget build(BuildContext context) => Container(width: 12, height: 7, margin: const EdgeInsets.only(right: 7), decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(1.5)));
}

class _Cpu extends StatelessWidget {
  const _Cpu({required this.bench});
  final Bench bench;

  @override
  Widget build(BuildContext context) {
    final s = bench.sim;
    final devices = s.field.all.length;
    final bad = s.field.all.any((d) => bench.plcView(d).fault != 0);
    final error = s.cpuError != null;
    return Container(
      width: 226,
      height: moduleHeight,
      margin: const EdgeInsets.only(right: 3),
      decoration: BoxDecoration(color: _case, border: Border.all(color: _caseEdge), borderRadius: Vc.radius),
      padding: const EdgeInsets.fromLTRB(12, 9, 12, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Row(children: [
              _Led(s.running ? Vc.open : Vc.warning, s.running ? 'RUN' : 'STOP'),
              const SizedBox(width: 12),
              _Led(error ? Vc.fault : null, 'ERROR'),
              const SizedBox(width: 12),
              _Led(bad ? Vc.warning : null, 'MAINT'),
            ]),
          ),
          const SizedBox(height: 9),
          Expanded(
            child: Container(
              padding: const EdgeInsets.fromLTRB(11, 8, 11, 8),
              decoration: BoxDecoration(color: _slot, border: Border.all(color: const Color(0xFF0B0F10)), borderRadius: BorderRadius.circular(2)),
              child: error
                  ? SingleChildScrollView(child: Text('Proqram dayandı\n${s.cpuError}', style: VcType.meta.on(Vc.fault)))
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('CPU 1511-1 PN', style: VcType.tag),
                        const SizedBox(height: 1),
                        Text('ValveControl', style: VcType.meta),
                        const Spacer(),
                        _line('Skan', '${(s.scanMicros / 1000).toStringAsFixed(2).replaceAll('.', ',')} ms'),
                        _line('Avadanlıq', '$devices'),
                        _line('Siyahı', s.register(10) == 0 ? 'boşdur' : '№ ${s.register(10)}'),
                        _line('Server', s.modbus.clientCount == 0 ? 'yoxdur' : '${bench.requestsPerSecond.round()} sorğu/san', color: s.modbus.clientCount == 0 ? Vc.text3 : Vc.open),
                      ],
                    ),
            ),
          ),
          const SizedBox(height: 9),
          VcSegmented<bool>(
            expand: true,
            height: 30,
            value: s.running,
            onChanged: (v) => bench.edit(v ? s.run : s.stop),
            segments: const [VcSegment(true, 'RUN'), VcSegment(false, 'STOP')],
          ),
        ],
      ),
    );
  }

  Widget _line(String k, String v, {Color color = Vc.text}) => Padding(
        padding: const EdgeInsets.only(top: 2),
        child: Row(children: [Text(k, style: VcType.meta), const Spacer(), Text(v, style: VcType.meta.weight(500).on(color))]),
      );
}

class _Led extends StatelessWidget {
  const _Led(this.color, this.label);
  final Color? color;
  final String label;
  @override
  Widget build(BuildContext context) => Semantics(
        label: '$label ${color == null ? 'sönülü' : 'yanır'}',
        child: ExcludeSemantics(
          child: Row(children: [
            AnimatedContainer(duration: Vc.fast, width: 9, height: 9, decoration: BoxDecoration(color: color ?? _ledOff, borderRadius: BorderRadius.circular(2))),
            const SizedBox(width: 5),
            Text(label, style: VcType.meta.copyWith(fontSize: 11).on(color == null ? Vc.text3 : Vc.text2)),
          ]),
        ),
      );
}

class _Module extends StatelessWidget {
  const _Module({super.key, required this.bench, required this.module, required this.onHover});
  final Bench bench;
  final RackModule module;
  final ValueChanged<Channel?> onHover;

  static const width = 88.0;
  bool get _digital => module.kind == ModuleKind.di || module.kind == ModuleKind.dq;

  /// Kanalın moduldakı yeri. Diskretdə iki sütun, hər səkkizlik arasında boşluq.
  static Rect cell(RackModule m, int i) {
    if (m.kind == ModuleKind.di || m.kind == ModuleKind.dq) {
      final row = i % 16, col = i ~/ 16;
      return Rect.fromLTWH(col == 0 ? 3 : width / 2, 40 + row * 10.6 + (row >= 8 ? 6 : 0), width / 2 - 3, 10.6);
    }
    return Rect.fromLTWH(3, 40 + i * (m.channels.length > 4 ? 21.8 : 43.6), width - 6, m.channels.length > 4 ? 21.8 : 43.6);
  }

  int? _at(Offset p) {
    for (var i = 0; i < module.channels.length; i++) {
      if (cell(module, i).contains(p)) return i;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) => Semantics(
        label: '${module.name}, ${module.channels.where((c) => c.used).length} kanal qoşulub',
        child: MouseRegion(
          onHover: (e) => onHover(switch (_at(e.localPosition)) { final int i => module.channels[i], _ => null }),
          onExit: (_) => onHover(null),
          child: GestureDetector(
            onTapDown: (d) {
              final i = _at(d.localPosition);
              final device = i == null ? null : module.channels[i].device;
              if (device != null) bench.select(device);
            },
            child: Container(
              width: width,
              height: moduleHeight,
              margin: const EdgeInsets.only(right: 3),
              child: RepaintBoundary(child: CustomPaint(painter: _ModulePainter(bench, module, _digital))),
            ),
          ),
        ),
      );
}

class _ModulePainter extends CustomPainter {
  _ModulePainter(this.bench, this.module, this.digital) : super(repaint: bench);
  final Bench bench;
  final RackModule module;
  final bool digital;

  // Yazılar dəyişmir: hər modul üçün bir dəfə çəkilir.
  static final _static = Expando<ui.Picture>();

  static void _text(Canvas c, String s, Offset at, TextStyle style, {TextAlign align = TextAlign.left, double width = 40}) {
    final t = TextPainter(text: TextSpan(text: s, style: style), textDirection: TextDirection.ltr, maxLines: 1)..layout();
    t.paint(c, Offset(align == TextAlign.right ? at.dx + width - t.width : (align == TextAlign.center ? at.dx + (width - t.width) / 2 : at.dx), at.dy));
  }

  ui.Picture _face(Size size) {
    final rec = ui.PictureRecorder(), c = Canvas(rec);
    final r = RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(3));
    c.drawRRect(r, Paint()..color = _case);
    c.drawRRect(r.deflate(.5), Paint()..style = PaintingStyle.stroke..color = _caseEdge);
    c.drawRect(Rect.fromLTWH(1, 34, size.width - 2, size.height - 34 - 30), Paint()..color = _slot);
    _text(c, switch (module.kind) { ModuleKind.di => 'DI 32', ModuleKind.dq => 'DQ 32', ModuleKind.ai => 'AI 8', ModuleKind.aq => 'AQ 4' }, const Offset(8, 13), VcType.tag.copyWith(fontSize: 12));
    _text(c, '${module.slot}', Offset(size.width - 28, 14), VcType.meta.copyWith(fontSize: 10.5), align: TextAlign.right, width: 20);
    final small = VcType.mono.copyWith(fontSize: 9.5, height: 1);
    for (final (i, ch) in module.channels.indexed) {
      final cell = _Module.cell(module, i);
      if (digital) {
        final bit = ch.raw & 7, right = i >= 16;
        final label = bit == 0 ? '${ch.raw >> 3}.0' : '.$bit';
        _text(c, label, Offset(right ? cell.left + 18 : cell.left, cell.top + .4), small.on(ch.used ? Vc.text2 : const Color(0xFF59676A)), align: right ? TextAlign.left : TextAlign.right, width: 24);
      } else {
        _text(c, '${ch.raw}', Offset(cell.left + 3, cell.center.dy - 4.5), small.on(ch.used ? Vc.text2 : const Color(0xFF59676A)));
      }
    }
    final first = module.channels.first.address, last = module.channels.last.address;
    _text(c, digital ? '$first – ${last.substring(1)}' : '$first – ${last.substring(2)}', Offset(0, size.height - 21), VcType.mono.copyWith(fontSize: 9.5, height: 1).on(Vc.text3), align: TextAlign.center, width: size.width);
    return rec.endRecording();
  }

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawPicture(_static[module] ??= _face(size));
    final running = bench.sim.running, now = DateTime.now();
    canvas.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(8, 6, 7, 4), const Radius.circular(1)), Paint()..color = running ? Vc.open : _ledOff);
    final sel = bench.selected;
    var broken = false;
    for (final (i, ch) in module.channels.indexed) {
      final cell = _Module.cell(module, i);
      final mine = sel != null && identical(ch.device, sel);
      final at = bench.changed[ch.address];
      final flash = at == null ? 0.0 : (1 - now.difference(at).inMilliseconds / 1200).clamp(0.0, 1.0);
      final Rect lamp;
      if (digital) {
        lamp = Rect.fromLTWH(i >= 16 ? cell.left + 2 : cell.right - 15, cell.top + 2, 12, 6.6);
        final on = ch.used && bench.bit(ch);
        canvas.drawRRect(RRect.fromRectAndRadius(lamp, const Radius.circular(1.2)), Paint()..color = on ? Vc.open : (ch.used ? _ledOff : const Color(0xFF232B2D)));
      } else {
        final v = ch.used ? bench.analog(ch) : 0.0;
        if (v == null) broken = true;
        lamp = Rect.fromLTWH(cell.left + 25, cell.center.dy - 4, cell.width - 31, 8);
        canvas.drawRRect(RRect.fromRectAndRadius(lamp, const Radius.circular(1.2)), Paint()..color = ch.used ? _ledOff : const Color(0xFF232B2D));
        if (v == null) {
          canvas.drawRRect(RRect.fromRectAndRadius(lamp, const Radius.circular(1.2)), Paint()..color = Vc.fault);
        } else if (ch.used && v > 0) {
          canvas.drawRect(Rect.fromLTWH(lamp.left, lamp.top, lamp.width * math.min(v, 1), lamp.height), Paint()..color = module.kind == ModuleKind.aq ? Vc.open : Vc.text2);
        }
      }
      if (mine) {
        canvas.drawRRect(RRect.fromRectAndRadius(lamp.inflate(1.6), const Radius.circular(2)), Paint()..style = PaintingStyle.stroke..strokeWidth = 1.4..color = Vc.brass);
      }
      if (flash > 0) {
        canvas.drawRRect(RRect.fromRectAndRadius(lamp.inflate(1.6 + (1 - flash) * 3), const Radius.circular(3)), Paint()..style = PaintingStyle.stroke..strokeWidth = 1.4..color = Vc.text.withValues(alpha: flash * .9));
      }
    }
    canvas.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(18, 6, 7, 4), const Radius.circular(1)), Paint()..color = broken ? Vc.fault : _ledOff);
  }

  @override
  bool shouldRepaint(_ModulePainter old) => old.module != module || old.bench != bench;
}

/// Sarı lövhədə qırmızı göbələk düymə. Basılı qalır, yenidən basanda açılır.
class _EStop extends StatelessWidget {
  const _EStop({required this.bench});
  final Bench bench;

  @override
  Widget build(BuildContext context) {
    final pressed = bench.sim.field.eStopPressed;
    return Semantics(
      button: true,
      toggled: pressed,
      label: 'Qəza stopu',
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          onTap: () => bench.edit(() => bench.sim.field.eStopPressed = !pressed),
          child: SizedBox(
            width: 148,
            height: moduleHeight,
            child: Column(
              children: [
                TweenAnimationBuilder<double>(
                  tween: Tween(end: pressed ? 1 : 0),
                  duration: Vc.panel,
                  curve: Vc.ease,
                  builder: (_, t, _) => CustomPaint(size: const Size(148, 168), painter: _EStopPainter(t)),
                ),
                const SizedBox(height: 10),
                Text(pressed ? 'Qəza stopu basılıb' : 'Qəza stopu', style: VcType.strong.on(pressed ? Vc.fault : Vc.text)),
                Text(pressed ? 'Açmaq üçün klikləyin' : 'Basmaq üçün klikləyin', style: VcType.meta),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _EStopPainter extends CustomPainter {
  const _EStopPainter(this.t);
  final double t;
  @override
  void paint(Canvas canvas, Size size) {
    final plate = RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(6));
    canvas.drawRRect(plate, Paint()..color = const Color(0xFFD8B13A));
    canvas.drawRRect(plate.deflate(.5), Paint()..style = PaintingStyle.stroke..color = const Color(0xFF8E7220));
    for (final at in [const Offset(11, 11), Offset(size.width - 11, 11), Offset(11, size.height - 11), Offset(size.width - 11, size.height - 11)]) {
      canvas.drawCircle(at, 4, Paint()..color = const Color(0xFF8E7220));
      canvas.drawLine(at + const Offset(-2.4, -2.4), at + const Offset(2.4, 2.4), Paint()..color = const Color(0xFF5B4913)..strokeWidth = 1.3);
    }
    final c = size.center(Offset.zero);
    canvas.drawCircle(c, 56, Paint()..color = const Color(0xFF23292A));
    canvas.drawCircle(c, 56, Paint()..style = PaintingStyle.stroke..color = const Color(0xFF0F1314));
    // Basılanda göbələk lövhəyə yaxınlaşır: kölgə qısalır, başlıq kiçilir.
    final lift = 7 * (1 - t), r = 47 - 2.5 * t;
    canvas.drawCircle(c + Offset(0, lift), r, Paint()..color = const Color(0xFF5E1715));
    canvas.drawCircle(c, r, Paint()..color = Color.lerp(const Color(0xFFC93A33), const Color(0xFFA62C27), t)!);
    canvas.drawCircle(c, r - 9, Paint()..style = PaintingStyle.stroke..strokeWidth = 1.4..color = const Color(0xFFE77A72));
    // Açmaq üçün fırlanma oxları.
    final pen = Paint()..style = PaintingStyle.stroke..strokeWidth = 2.4..strokeCap = StrokeCap.round..color = const Color(0xFFF3D9D5);
    for (var i = 0; i < 3; i++) {
      final a = i * math.pi * 2 / 3 - math.pi / 2 + t * .5;
      canvas.drawArc(Rect.fromCircle(center: c, radius: 24), a, 1.35, false, pen);
      final e = a + 1.35, tip = c + Offset(math.cos(e), math.sin(e)) * 24, along = Offset(-math.sin(e), math.cos(e)), out = Offset(math.cos(e), math.sin(e));
      canvas.drawPath(Path()..moveTo((tip - along * 6 + out * 5).dx, (tip - along * 6 + out * 5).dy)..lineTo(tip.dx, tip.dy)..lineTo((tip - along * 6 - out * 5).dx, (tip - along * 6 - out * 5).dy), pen);
    }
  }

  @override
  bool shouldRepaint(_EStopPainter old) => old.t != t;
}
