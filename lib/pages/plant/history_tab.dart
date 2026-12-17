import 'dart:async';
import 'dart:math' as math;
import 'package:axin/axin.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:vc_ui/vc_ui.dart';
import '../../core/api.dart';
import '../../core/export.dart';
import '../../core/format.dart';
import '../../core/models.dart';
import '../../core/plant_controller.dart';

/// Bir avadanlığın keçmişi: dəyər qrafiki və ona verilən əmrlər.
class HistoryTab extends StatefulWidget {
  const HistoryTab({super.key, this.initial});
  final String? initial;
  @override
  State<HistoryTab> createState() => _HistoryTabState();
}

class _HistoryTabState extends State<HistoryTab> {
  static const _periods = {15: '15 dəq', 60: '1 saat', 480: '8 saat', 1440: '1 gün', 10080: '7 gün', 43200: '30 gün'};
  String? _id;
  int _minutes = 60;

  /// null = indiyə qədər, canlı yenilənir.
  DateTime? _end;
  List<HistoryPoint>? _points;
  List<Command> _commands = const [];
  double _from = 0, _to = 1;
  ApiException? _error;
  Timer? _timer;
  int _request = 0;
  bool _table = false;

  @override
  void initState() {
    super.initState();
    final p = context.read<PlantController>();
    _id = widget.initial ?? p.ax.selection.where((id) => p.devices.any((n) => n.id == id)).firstOrNull ?? p.devices.firstOrNull?.id;
    _load();
    _timer = Timer.periodic(const Duration(seconds: 5), (_) => _end == null ? _load() : null);
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _load({bool clear = false}) async {
    final p = context.read<PlantController>(), id = _id;
    if (id == null) return;
    final n = ++_request;
    if (clear) setState(() => _points = null);
    final to = (_end ?? DateTime.now()).millisecondsSinceEpoch;
    try {
      final r = await Future.wait([
        p.api.get('/plants/${p.plantId}/history/$id', {'from': to - _minutes * 60000, 'to': to}),
        p.api.get('/plants/${p.plantId}/commands', {'node': id}),
      ]);
      if (!mounted || n != _request) return;
      setState(() {
        _points = [for (final x in r[0]['points'] as List) HistoryPoint.fromJson(x as Json)];
        _from = (r[0]['from'] as num).toDouble();
        _to = (r[0]['to'] as num).toDouble();
        _commands = [for (final c in r[1]['commands'] as List) Command.fromJson(c as Json)];
        _error = null;
      });
    } on ApiException catch (e) {
      if (mounted && n == _request) setState(() => _error = e);
    }
  }

  void _shift(int dir) {
    final step = Duration(minutes: _minutes);
    final end = (_end ?? DateTime.now()).add(step * dir);
    setState(() => _end = end.isAfter(DateTime.now()) ? null : end);
    _load(clear: true);
  }

  Future<void> _export(AxNode n) async {
    try {
      final path = await exportCsv('${n.tag} ${Fmt.date(DateTime.now())}', ['Vaxt', 'Orta', 'Ən kiçik', 'Ən böyük'], [
        for (final p in _points ?? const <HistoryPoint>[])
          [() {
            final t = DateTime.fromMillisecondsSinceEpoch(p.t.toInt());
            return '${Fmt.date(t)} ${Fmt.clockSeconds(t)}';
          }(), for (final v in [p.v, p.lo, p.hi]) v?.toStringAsFixed(2).replaceAll('.', ',')],
      ]);
      VcToasts.show('Cədvəl yadda saxlanıldı', tone: VcTone.good, detail: path);
    } catch (e) {
      VcToasts.show('Fayl yazılmadı', tone: VcTone.bad, detail: '$e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.watch<PlantController>();
    final devices = p.devices;
    final n = devices.where((d) => d.id == _id).firstOrNull;
    if (n == null) return const VcEmpty(title: 'Tarixçə üçün avadanlıq yoxdur', text: 'Plana klapan, nasos və ya ötürücü əlavə edin.');
    final scale = _Scale.of(n);
    final points = _points;
    final inRange = [for (final c in _commands) if (c.createdAt.millisecondsSinceEpoch >= _from && c.createdAt.millisecondsSinceEpoch <= _to) c];
    return Column(
      children: [
        VcToolbar(
          height: 50,
          color: Vc.canvas,
          children: [
            SizedBox(
              width: 250,
              child: VcSelect<String>(
                value: n.id,
                options: [for (final d in devices) VcOption(d.id, '${d.tag}  ${d.title}')],
                onChanged: (v) {
                  setState(() => _id = v);
                  _load(clear: true);
                },
              ),
            ),
            const SizedBox(width: 12),
            VcSegmented<int>(
              value: _minutes,
              onChanged: (v) {
                setState(() => _minutes = v);
                _load(clear: true);
              },
              segments: [for (final e in _periods.entries) VcSegment(e.key, e.value)],
            ),
            const SizedBox(width: 8),
            VcIconButton(VcIcons.left, tooltip: 'Əvvəlki dövr', onPressed: () => _shift(-1)),
            VcIconButton(VcIcons.right, tooltip: 'Növbəti dövr', onPressed: _end == null ? null : () => _shift(1)),
            if (_end != null) VcButton('İndi', kind: VcButtonKind.quiet, onPressed: () {
              setState(() => _end = null);
              _load(clear: true);
            }),
            const Spacer(),
            VcSegmented<bool>(value: _table, onChanged: (v) => setState(() => _table = v), segments: const [VcSegment(false, 'Qrafik'), VcSegment(true, 'Cədvəl')]),
            const SizedBox(width: 4),
            VcIconButton(VcIcons.export, tooltip: 'CSV kimi yadda saxla', onPressed: points == null || points.isEmpty ? null : () => _export(n)),
          ],
        ),
        Expanded(
          child: Row(
            children: [
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 18, 20, 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('${n.tag} · ${scale.title}', style: VcType.section),
                      const SizedBox(height: 2),
                      Text(_rangeText(), style: VcType.small.on(Vc.text3)),
                      const SizedBox(height: 16),
                      Expanded(
                        child: _error != null && points == null
                            ? VcEmpty(title: 'Tarixçə yüklənmədi', text: _error!.message, action: VcButton('Yenidən cəhd et', icon: VcIcons.refresh, onPressed: () => _load(clear: true)))
                            : points == null
                                ? const SizedBox()
                                : points.every((x) => x.v == null)
                                    ? const VcEmpty(title: 'Bu dövrdə ölçü yoxdur', text: 'Avadanlıq PLC ilə əlaqədə olanda dəyərlər avtomatik yazılır.')
                                    : _table
                                        ? _PointsTable(points: points, scale: scale)
                                        : HistoryChart(points: points, from: _from, to: _to, scale: scale, commands: inRange),
                      ),
                    ],
                  ),
                ),
              ),
              if (n.kind != AxKind.sensor) Container(
                width: 320,
                height: double.infinity,
                decoration: const BoxDecoration(color: Vc.surface1, border: Border(left: BorderSide(color: Vc.hairline))),
                child: _commands.isEmpty
                    ? Padding(padding: const EdgeInsets.all(16), child: Text('Bu avadanlığa hələ əmr verilməyib.', style: VcType.small.on(Vc.text3)))
                    : ListView(
                        padding: EdgeInsets.zero,
                        children: [
                          Padding(padding: const EdgeInsets.fromLTRB(16, 16, 16, 8), child: Text('Əmrlər', style: VcType.strong)),
                          for (final c in _commands) Padding(padding: const EdgeInsets.fromLTRB(16, 6, 16, 8), child: _CommandEntry(c)),
                        ],
                      ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  String _rangeText() {
    final a = DateTime.fromMillisecondsSinceEpoch(_from.toInt()), b = DateTime.fromMillisecondsSinceEpoch(_to.toInt());
    if (_points == null) return ' ';
    return '${Fmt.date(a)}, ${Fmt.clock(a)} – ${a.day == b.day && a.month == b.month ? '' : '${Fmt.date(b)}, '}${Fmt.clock(b)}${_end == null ? ' (canlı)' : ''}';
  }
}

class _CommandEntry extends StatelessWidget {
  const _CommandEntry(this.c);
  final Command c;
  @override
  Widget build(BuildContext context) {
    final bad = c.status == CommandStatus.failed || c.status == CommandStatus.rejected;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(padding: const EdgeInsets.only(top: 4), child: Icon(bad ? VcIcons.fault : VcIcons.check, size: 14, color: bad ? Vc.fault : (c.status == CommandStatus.done ? Vc.open : Vc.text3))),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [Expanded(child: Text(c.text, style: VcType.label)), Text(Fmt.stamp(c.createdAt, seconds: true), style: VcType.meta)]),
              Text('${c.status.label} · ${c.username}${c.reason == null ? '' : '. ${c.reason}'}', style: VcType.meta),
            ],
          ),
        ),
      ],
    );
  }
}

/// Şaquli oxun mənası: klapan və nasosda faiz, ötürücüdə öz vahidi və hədləri.
class _Scale {
  const _Scale(this.title, this.min, this.max, this.unit, this.decimals, {this.low, this.high});
  factory _Scale.of(AxNode n) {
    double? v(String k) => (n.props[k] as num?)?.toDouble();
    return switch (n.kind) {
      AxKind.pump => const _Scale('Sürət', 0, 100, '%', 0),
      AxKind.sensor => _Scale(n.title.isEmpty ? 'Ölçü' : n.title, v('min') ?? 0, v('max') ?? 10, '${n.props['unit'] ?? ''}', (n.props['decimals'] as num?)?.toInt() ?? 1, low: v('low'), high: v('high')),
      _ => const _Scale('Mövqe', 0, 100, '%', 0),
    };
  }
  final String title, unit;
  final double min, max;
  final double? low, high;
  final int decimals;
  String text(double v) => unit == '%' ? '${v.toStringAsFixed(decimals).replaceAll('.', ',')}%' : '${v.toStringAsFixed(decimals).replaceAll('.', ',')} $unit'.trim();
}

class _PointsTable extends StatelessWidget {
  const _PointsTable({required this.points, required this.scale});
  final List<HistoryPoint> points;
  final _Scale scale;
  @override
  Widget build(BuildContext context) {
    String t(double? v) => v == null ? 'Siqnal yoxdur' : scale.text(v);
    return DecoratedBox(
      decoration: BoxDecoration(border: Border.all(color: Vc.hairline)),
      child: VcTable<HistoryPoint>(
        rows: points.reversed.toList(),
        rowKey: (p) => p.t,
        columns: [
          VcColumn('Vaxt', flex: 1, (p) => Text(Fmt.stamp(DateTime.fromMillisecondsSinceEpoch(p.t.toInt()), seconds: true))),
          VcColumn('Orta', width: 130, alignRight: true, (p) => Text(t(p.v), style: VcType.label)),
          VcColumn('Ən kiçik', width: 130, alignRight: true, (p) => Text(p.v == null ? '—' : t(p.lo))),
          VcColumn('Ən böyük', width: 130, alignRight: true, (p) => Text(p.v == null ? '—' : t(p.hi))),
        ],
      ),
    );
  }
}

/// Bir sıra, bir ox. Ortanın xətti və ən kiçik–ən böyük zolağı; əmrlər aşağıda işarələnir.
class HistoryChart extends StatefulWidget {
  const HistoryChart({super.key, required this.points, required this.from, required this.to, required this.scale, required this.commands});
  final List<HistoryPoint> points;
  final double from, to;
  // ignore: library_private_types_in_public_api
  final _Scale scale;
  final List<Command> commands;
  @override
  State<HistoryChart> createState() => _HistoryChartState();
}

class _HistoryChartState extends State<HistoryChart> {
  static const _pad = EdgeInsets.fromLTRB(52, 8, 12, 48);
  int? _at;
  final _focus = FocusNode(debugLabel: 'HistoryChart');

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  void _hover(Offset o, Size size) {
    final t = widget.from + ((o.dx - _pad.left) / (size.width - _pad.horizontal)).clamp(0, 1) * (widget.to - widget.from);
    var best = 0;
    for (var i = 1; i < widget.points.length; i++) {
      if ((widget.points[i].t - t).abs() < (widget.points[best].t - t).abs()) best = i;
    }
    if (best != _at) setState(() => _at = best);
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, box) {
          final size = box.biggest;
          final i = _at == null ? null : math.min(_at!, widget.points.length - 1);
          final p = i == null ? null : widget.points[i];
          final x = p == null ? 0.0 : _pad.left + (p.t - widget.from) / (widget.to - widget.from) * (size.width - _pad.horizontal);
          return Focus(
            focusNode: _focus,
            onKeyEvent: (_, e) {
              if (e is KeyUpEvent) return KeyEventResult.ignored;
              final d = switch (e.logicalKey) { LogicalKeyboardKey.arrowLeft => -1, LogicalKeyboardKey.arrowRight => 1, _ => 0 };
              if (d == 0) return KeyEventResult.ignored;
              setState(() => _at = ((_at ?? widget.points.length) + d).clamp(0, widget.points.length - 1));
              return KeyEventResult.handled;
            },
            child: Semantics(
              label: '${widget.scale.title} qrafiki. Sol və sağ oxlarla nöqtələrə baxın.',
              value: p == null ? null : '${Fmt.stamp(DateTime.fromMillisecondsSinceEpoch(p.t.toInt()))}: ${p.v == null ? 'siqnal yoxdur' : widget.scale.text(p.v!)}',
              child: MouseRegion(
                onHover: (e) => _hover(e.localPosition, size),
                onExit: (_) => setState(() => _at = null),
                child: GestureDetector(
                  onTap: _focus.requestFocus,
                  child: Stack(
                    children: [
                      Positioned.fill(child: RepaintBoundary(child: CustomPaint(painter: _ChartPainter(widget.points, widget.from, widget.to, widget.scale, widget.commands, _pad)))),
                      if (p != null) ...[
                        Positioned(left: x - .5, top: _pad.top, bottom: _pad.bottom, child: const IgnorePointer(child: VerticalDivider(width: 1, color: Vc.line))),
                        Positioned(
                          left: x < size.width - 220 ? x + 12 : null,
                          right: x < size.width - 220 ? null : size.width - x + 12,
                          top: _pad.top + 8,
                          child: IgnorePointer(child: _Tip(point: p, scale: widget.scale)),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      );
}

class _Tip extends StatelessWidget {
  const _Tip({required this.point, required this.scale});
  final HistoryPoint point;
  final _Scale scale;
  @override
  Widget build(BuildContext context) {
    final p = point;
    final spread = p.v != null && p.lo != null && p.hi != null && scale.text(p.lo!) != scale.text(p.hi!);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(color: Vc.surface3, borderRadius: Vc.radiusPanel, border: Border.all(color: const Color(0xFF465457))),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(p.v == null ? 'Siqnal yoxdur' : scale.text(p.v!), style: VcType.strong),
          if (spread) Text('${scale.text(p.lo!)} – ${scale.text(p.hi!)}', style: VcType.meta.on(Vc.text2)),
          Text(Fmt.stamp(DateTime.fromMillisecondsSinceEpoch(p.t.toInt()), seconds: true), style: VcType.meta),
        ],
      ),
    );
  }
}

class _ChartPainter extends CustomPainter {
  const _ChartPainter(this.points, this.from, this.to, this.scale, this.commands, this.pad);
  final List<HistoryPoint> points;
  final double from, to;
  final _Scale scale;
  final List<Command> commands;
  final EdgeInsets pad;

  @override
  void paint(Canvas canvas, Size size) {
    final r = pad.deflateRect(Offset.zero & size);
    double x(double t) => r.left + (t - from) / (to - from) * r.width;
    double y(double v) => r.bottom - ((v - scale.min) / (scale.max - scale.min)).clamp(0, 1) * r.height;
    TextPainter text(String s, [Color? c]) => TextPainter(text: TextSpan(text: s, style: VcType.meta.on(c ?? Vc.text3)), textDirection: TextDirection.ltr)..layout();

    final grid = Paint()..color = const Color(0xFF20282A);
    for (var i = 0; i <= 4; i++) {
      final v = scale.min + (scale.max - scale.min) * i / 4, py = y(v);
      canvas.drawLine(Offset(r.left, py), Offset(r.right, py), i == 0 ? (Paint()..color = Vc.hairline) : grid);
      final digits = (scale.max - scale.min) / 4 % 1 == 0 ? 0 : math.max(1, scale.decimals);
      final t = text(v.toStringAsFixed(digits).replaceAll('.', ',') + (scale.unit == '%' ? '%' : ''));
      t.paint(canvas, Offset(r.left - 8 - t.width, py - t.height / 2));
    }

    // Vaxt bölgüləri yuvarlaq saatlara düşür.
    const steps = [1, 2, 5, 10, 15, 30, 60, 120, 240, 360, 720, 1440, 2880, 7200];
    final want = (to - from) / 60000 / math.max(2, r.width / 110);
    final step = steps.firstWhere((s) => s >= want, orElse: () => 10080);
    final start = DateTime.fromMillisecondsSinceEpoch(from.toInt());
    var tick = DateTime(start.year, start.month, start.day);
    while (tick.millisecondsSinceEpoch < from) {
      tick = step >= 1440 ? DateTime(tick.year, tick.month, tick.day + step ~/ 1440) : tick.add(Duration(minutes: step));
    }
    while (tick.millisecondsSinceEpoch <= to) {
      final px = x(tick.millisecondsSinceEpoch.toDouble());
      canvas.drawLine(Offset(px, r.bottom), Offset(px, r.bottom + 4), Paint()..color = Vc.line);
      final t = text(step >= 1440 || (tick.hour == 0 && tick.minute == 0) ? Fmt.dayMonth(tick) : Fmt.clock(tick));
      if (px + t.width / 2 < size.width && px - t.width / 2 > r.left - 30) t.paint(canvas, Offset(px - t.width / 2, r.bottom + 7));
      tick = step >= 1440 ? DateTime(tick.year, tick.month, tick.day + step ~/ 1440) : tick.add(Duration(minutes: step));
    }

    canvas.save();
    canvas.clipRect(Rect.fromLTRB(r.left, r.top - 2, r.right, r.bottom + 2));

    // Ölçü olmayan aralıqlar sıfır deyil: zolaqla göstərilir.
    final runs = <List<HistoryPoint>>[[]];
    for (var i = 0; i < points.length; i++) {
      if (points[i].v == null) {
        final end = i + 1 < points.length ? points[i + 1].t : to;
        canvas.drawRect(Rect.fromLTRB(x(points[i].t), r.top, math.max(x(end), x(points[i].t) + 1), r.bottom), Paint()..color = Vc.tint(Vc.offline, .09));
        if (runs.last.isNotEmpty) runs.add([]);
      } else {
        runs.last.add(points[i]);
      }
    }
    for (final run in runs) {
      if (run.isEmpty) continue;
      final last = identical(run.last, points.last);
      final end = last ? to : x(run.last.t) == x(run.first.t) ? run.last.t + 1 : run.last.t;
      final band = Path()..moveTo(x(run.first.t), y(run.first.hi ?? run.first.v!));
      final line = Path()..moveTo(x(run.first.t), y(run.first.v!));
      for (final p in run.skip(1)) {
        band.lineTo(x(p.t), y(p.hi ?? p.v!));
        line.lineTo(x(p.t), y(p.v!));
      }
      line.lineTo(x(end), y(run.last.v!));
      for (final p in run.reversed) {
        band.lineTo(x(p.t), y(p.lo ?? p.v!));
      }
      canvas
        ..drawPath(band..close(), Paint()..color = Vc.tint(Vc.brass, .2))
        ..drawPath(
          line,
          Paint()
            ..color = Vc.brass
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2
            ..strokeJoin = StrokeJoin.round,
        );
    }
    canvas.restore();

    for (final (v, name) in [(scale.low, 'Aşağı hədd'), (scale.high, 'Yuxarı hədd')]) {
      if (v == null) continue;
      final pen = Paint()..color = Vc.warning.withValues(alpha: .7);
      for (var px = r.left; px < r.right; px += 9) {
        canvas.drawLine(Offset(px, y(v)), Offset(math.min(px + 5, r.right), y(v)), pen);
      }
      final t = text('$name ${scale.text(v)}', Vc.text2);
      t.paint(canvas, Offset(r.left + 6, y(v) - t.height - 3));
    }

    // Əmrlər: zaman oxunun altında kiçik işarələr.
    final mark = Paint()..color = Vc.text3;
    final bad = Paint()..color = Vc.fault;
    for (final c in commands) {
      final px = x(c.createdAt.millisecondsSinceEpoch.toDouble());
      canvas.drawPath(
        Path()
          ..moveTo(px, r.bottom + 30)
          ..lineTo(px - 4, r.bottom + 38)
          ..lineTo(px + 4, r.bottom + 38)
          ..close(),
        c.status == CommandStatus.failed || c.status == CommandStatus.rejected ? bad : mark,
      );
    }
    if (commands.isNotEmpty) text('Əmrlər').paint(canvas, Offset(0, r.bottom + 27));
  }

  @override
  bool shouldRepaint(_ChartPainter old) => old.points != points || old.to != to || old.commands != commands;
}
