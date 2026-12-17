import 'package:axin/axin.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:vc_ui/vc_ui.dart';
import '../../core/format.dart';
import '../../core/models.dart';
import '../../core/plant_controller.dart';

/// Sağ panel: seçilmiş avadanlıq və onun idarəsi. Heç nə seçilməyibsə, indi nəyə baxmaq lazım olduğu.
class Inspector extends StatelessWidget {
  const Inspector({super.key, required this.onFocus, required this.onHistory, required this.onAlarms});
  final void Function(String nodeId) onFocus, onHistory;
  final VoidCallback onAlarms;

  @override
  Widget build(BuildContext context) {
    final p = context.watch<PlantController>();
    return Container(
      width: 344,
      decoration: const BoxDecoration(color: Vc.surface1, border: Border(left: BorderSide(color: Vc.hairline))),
      child: ListenableBuilder(
        listenable: p.ax,
        builder: (context, _) {
          final nodes = [for (final id in p.ax.selection) ?p.node(id)];
          final devices = [for (final n in nodes) if (n.kind == AxKind.valve || n.kind == AxKind.pump || n.kind == AxKind.sensor || n.kind == AxKind.tank) n];
          if (devices.length == 1) return DevicePanel(key: ValueKey(devices.single.id), node: devices.single, onHistory: onHistory, onFocus: onFocus);
          if (devices.length > 1) return _GroupPanel(nodes: devices, onFocus: onFocus);
          return _NowPanel(onFocus: onFocus, onAlarms: onAlarms);
        },
      ),
    );
  }
}

class _NowPanel extends StatelessWidget {
  const _NowPanel({required this.onFocus, required this.onAlarms});
  final void Function(String) onFocus;
  final VoidCallback onAlarms;

  @override
  Widget build(BuildContext context) {
    final p = context.watch<PlantController>();
    final open = p.openAlarms;
    final moving = [for (final n in p.devices) if (p.axLive(n.id) case final l? when l.online && l.motion != AxMotion.none) n];
    final running = [for (final n in p.devices) if (n.kind == AxKind.pump && p.stateOf(n) == VcState.running) n];
    final readings = [for (final n in p.devices) if (n.kind == AxKind.sensor) n];
    return ListView(
      padding: EdgeInsets.zero,
      children: [
        VcSection(
          first: true,
          title: 'Diqqət tələb edən',
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
          children: [
            if (open.isEmpty) Padding(padding: const EdgeInsets.only(bottom: 8), child: Text(p.plc.online ? 'Açıq həyəcan yoxdur.' : 'Açıq həyəcan yoxdur, amma PLC qoşulu deyil.', style: VcType.small.on(Vc.text3))),
          ],
        ),
        for (final a in open.take(6))
          VcRow(
            height: null,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            accent: a.active ? (a.isFault ? Vc.fault : Vc.warning) : null,
            onTap: a.nodeId == null ? onAlarms : () => onFocus(a.nodeId!),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(padding: const EdgeInsets.only(top: 2), child: VcStateMark(!a.active ? VcState.closed : (a.isFault ? VcState.fault : VcState.warning), size: 14)),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(children: [Expanded(child: Text(a.tag, style: VcType.tag)), Text(Fmt.stamp(a.raisedAt), style: VcType.meta)]),
                      Text(a.message, style: VcType.small),
                      if (!a.active) Text('Aradan qalxıb, təsdiqlənməyib', style: VcType.meta),
                    ],
                  ),
                ),
              ],
            ),
          ),
        if (open.length > 6) Padding(padding: const EdgeInsets.all(12), child: VcLink('Hamısına bax (${open.length})', onTap: onAlarms)),
        if (moving.isNotEmpty) _list(p, 'Hərəkətdə', moving),
        if (!p.isDrawing && readings.isNotEmpty)
          Container(
            decoration: const BoxDecoration(border: Border(top: BorderSide(color: Vc.hairline))),
            padding: const EdgeInsets.only(top: 14, bottom: 6),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(padding: const EdgeInsets.fromLTRB(16, 0, 16, 4), child: Text('Ölçülər', style: VcType.strong)),
                for (final n in readings) ReadingLine(n, onTap: () => onFocus(n.id)),
              ],
            ),
          ),
        if (running.isNotEmpty) _list(p, 'İşləyən nasoslar', running),
        if (p.recent.isNotEmpty)
          VcSection(
            title: 'Son əmrlər',
            gap: 10,
            children: [for (final c in p.recent.take(5)) CommandLine(c, showTag: true)],
          ),
      ],
    );
  }

  Widget _list(PlantController p, String title, List<AxNode> nodes) => Container(
        decoration: const BoxDecoration(border: Border(top: BorderSide(color: Vc.hairline))),
        padding: const EdgeInsets.only(top: 14, bottom: 6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(padding: const EdgeInsets.fromLTRB(16, 0, 16, 6), child: Text(title, style: VcType.strong)),
            for (final n in nodes) DeviceLine(n, onTap: () => onFocus(n.id)),
          ],
        ),
      );
}

/// Siyahı sətri: kod, ad, vəziyyət.
class DeviceLine extends StatelessWidget {
  const DeviceLine(this.node, {super.key, required this.onTap});
  final AxNode node;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final p = context.watch<PlantController>();
    final l = p.axLive(node.id), s = p.stateOf(node);
    return VcRow(
      onTap: onTap,
      rule: false,
      child: Row(children: [
        SizedBox(width: 74, child: Text(node.tag, style: VcType.tag)),
        Expanded(child: Text(node.title, style: VcType.small, maxLines: 1, overflow: TextOverflow.ellipsis)),
        const SizedBox(width: 8),
        VcStateLabel(s, text: deviceValue(node, l) ?? s.text),
      ]),
    );
  }
}

/// Ölçünün rəqəmi və ölçü aralığında yeri. Sarı hissələr hədlərdir.
class ReadingLine extends StatelessWidget {
  const ReadingLine(this.node, {super.key, required this.onTap});
  final AxNode node;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final p = context.watch<PlantController>();
    final l = p.axLive(node.id) ?? const AxLive(online: false), s = p.stateOf(node);
    return VcRow(
      onTap: onTap,
      rule: false,
      height: 46,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(children: [
            SizedBox(width: 74, child: Text(node.tag, style: VcType.tag)),
            Expanded(child: Text(node.title, style: VcType.small, maxLines: 1, overflow: TextOverflow.ellipsis)),
            const SizedBox(width: 8),
            if (s == VcState.normal) Text(l.valueText ?? '—', style: VcType.label.weight(600)) else VcStateLabel(s, text: s == VcState.warning ? l.valueText : null),
          ]),
          const SizedBox(height: 5),
          SizedBox(height: 4, child: CustomPaint(painter: _LimitBar(l.online ? l.value : null, limitAt(node, 'low'), limitAt(node, 'high'), s == VcState.normal ? Vc.text2 : s.color))),
        ],
      ),
    );
  }
}

/// Həddin ölçü aralığında yeri, 0…1.
double? limitAt(AxNode n, String key) {
  final v = n.props[key];
  if (v is! num) return null;
  final min = (n.props['min'] as num?) ?? 0, max = (n.props['max'] as num?) ?? 100;
  return max == min ? null : ((v - min) / (max - min)).clamp(0, 1).toDouble();
}

class _LimitBar extends CustomPainter {
  const _LimitBar(this.value, this.low, this.high, this.color);
  final double? value, low, high;
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    void bar(double from, double to, Color c) => canvas.drawRect(Rect.fromLTRB(size.width * from, 0, size.width * to, size.height), Paint()..color = c);
    bar(0, 1, Vc.surface3);
    if (low != null) bar(0, low!, Vc.tint(Vc.warning, .34));
    if (high != null) bar(high!, 1, Vc.tint(Vc.warning, .34));
    if (value != null) bar(0, value!.clamp(0, 1), color);
  }

  @override
  bool shouldRepaint(_LimitBar old) => old.value != value || old.low != low || old.high != high || old.color != color;
}

/// Cihazın əsas rəqəmi: faiz, sürət, ölçü.
String? deviceValue(AxNode n, AxLive? l) {
  if (l == null || !l.online) return null;
  return switch (n.kind) {
    AxKind.valve => l.position == null ? null : Fmt.percent(l.position),
    AxKind.pump => l.running ? Fmt.percent(l.speed) : null,
    _ => l.valueText,
  };
}

class _GroupPanel extends StatelessWidget {
  const _GroupPanel({required this.nodes, required this.onFocus});
  final List<AxNode> nodes;
  final void Function(String) onFocus;
  @override
  Widget build(BuildContext context) {
    final p = context.watch<PlantController>();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 8, 8),
          child: Row(children: [Expanded(child: Text('${nodes.length} avadanlıq', style: VcType.section)), VcIconButton(VcIcons.close, tooltip: 'Seçimi ləğv et', onPressed: p.ax.clearSelection)]),
        ),
        Expanded(child: ListView(padding: EdgeInsets.zero, children: [for (final n in nodes) DeviceLine(n, onTap: () => onFocus(n.id))])),
      ],
    );
  }
}

class CommandLine extends StatelessWidget {
  const CommandLine(this.command, {super.key, this.showTag = false});
  final Command command;
  final bool showTag;
  @override
  Widget build(BuildContext context) {
    final c = command;
    final color = switch (c.status) { CommandStatus.done => Vc.open, CommandStatus.rejected || CommandStatus.failed => Vc.fault, CommandStatus.replaced => Vc.text3, _ => Vc.moving };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(children: [
          Expanded(child: Text(showTag ? '${c.tag}: ${c.text}' : c.text, style: VcType.label.weight(400), maxLines: 1, overflow: TextOverflow.ellipsis)),
          const SizedBox(width: 8),
          Text(Fmt.stamp(c.createdAt), style: VcType.meta),
        ]),
        Text.rich(
          TextSpan(children: [TextSpan(text: c.status.label, style: VcType.meta.on(color)), TextSpan(text: ' · ${c.username}${c.reason == null ? '' : '. ${c.reason}'}')]),
          style: VcType.meta,
        ),
      ],
    );
  }
}

class DevicePanel extends StatelessWidget {
  const DevicePanel({super.key, required this.node, required this.onHistory, required this.onFocus});
  final AxNode node;
  final void Function(String) onHistory, onFocus;

  @override
  Widget build(BuildContext context) {
    final p = context.watch<PlantController>();
    final d = p.live[node.id];
    final l = p.axLive(node.id) ?? const AxLive(online: false);
    final s = p.stateOf(node);
    final last = [for (final c in p.recent) if (c.nodeId == node.id) c].take(3).toList();
    final slot = p.details?.slots[node.id];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 8, 0),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(node.tag, style: VcType.title), if (node.title.isNotEmpty) Text(node.title, style: VcType.small)]),
                ),
              ),
              if (node.kind != AxKind.tank) VcIconButton(VcIcons.history, tooltip: 'Tarixçəsinə bax', onPressed: () => onHistory(node.id)),
              VcIconButton(VcIcons.close, tooltip: 'Bağla', onPressed: p.ax.clearSelection),
            ],
          ),
        ),
        Expanded(
          child: ListView(
            padding: EdgeInsets.zero,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 14),
                child: switch (node.kind) {
                  AxKind.valve => Center(child: AxFieldValve(live: l, style: node.valveStyle, size: _picture(context))),
                  AxKind.pump => Center(child: AxFieldPump(live: l, size: _picture(context))),
                  _ => _Reading(node: node, live: l),
                },
              ),
              if (node.kind == AxKind.valve || node.kind == AxKind.pump)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Expanded(child: VcStateLabel(s, style: VcType.strong)),
                      if (l.online && node.kind == AxKind.valve) ...[
                        if (d?.estimated ?? false) Padding(padding: const EdgeInsets.only(right: 8, bottom: 3), child: Tooltip(message: 'Mövqe ötürücüsü yoxdur: gediş vaxtına görə hesablanır', child: Text('təxmini', style: VcType.meta))),
                        Text(Fmt.percent(l.position), style: VcType.hero),
                      ],
                      if (l.online && node.kind == AxKind.pump && node.props['drive'] == 'vfd') Text(Fmt.percent(l.running ? l.speed : 0), style: VcType.hero),
                    ],
                  ),
                ),
              if (d?.faultText != null && l.fault) Padding(padding: const EdgeInsets.fromLTRB(16, 0, 16, 14), child: VcNotice(tone: VcTone.bad, text: d!.faultText!)),
              if (node.kind == AxKind.valve) ValveControls(node: node, live: l),
              if (node.kind == AxKind.pump) PumpControls(node: node, live: l, onFocus: onFocus),
              VcSection(title: 'Məlumat', gap: 8, children: _facts(p, d, slot)),
              if (last.isNotEmpty) VcSection(title: 'Son əmrlər', gap: 10, children: [for (final c in last) CommandLine(c)]),
            ],
          ),
        ),
      ],
    );
  }

  List<Widget> _facts(PlantController p, DeviceLive? d, int? slot) {
    final x = node.props;
    final io = (x['io'] as Map?) ?? const {};
    final signals = [
      for (final s in IoSignal.used(node.kind.name, x))
        if (io[s.name] case final int a when a != Fmt.notWired) VcFact(s.label, Fmt.io(s.area, a), mono: true),
    ];
    String numText(Object? v) => VcNumberField.format((v as num?)?.toDouble(), 2);
    return [
      ...switch (node.kind) {
        AxKind.valve => [
            VcFact('İdarə', x['mode'] == 'onoff' ? 'Aç / bağla' : 'Faizlə tənzimlənir'),
            if (d?.lastTravel case final t? when t > 0) VcFact('Son gediş vaxtı', '${numText(t)} san'),
            if (d?.cycles != null) VcFact('Açılma sayı', Fmt.number(d!.cycles!.toDouble(), 0)),
            VcFact('Server itəndə', switch (x['failSafe']) { 'close' => 'Bağlanır', 'open' => 'Açılır', _ => 'Yerində qalır' }),
          ],
        AxKind.pump => [
            VcFact('Mühərrik', x['drive'] == 'vfd' ? 'Tezlik çeviricisi ilə' : 'Birbaşa'),
            if (d?.hours != null) VcFact('İş saatı', '${Fmt.number(d!.hours!.toDouble(), 0)} saat'),
            if (d?.starts != null) VcFact('İşə düşmə sayı', Fmt.number(d!.starts!.toDouble(), 0)),
            VcFact('Server itəndə', x['failSafe'] == 'run' ? 'İşləməyə davam edir' : 'Dayanır'),
          ],
        AxKind.sensor => [
            VcFact('Ölçü aralığı', '${numText(x['min'])} … ${numText(x['max'])} ${x['unit'] ?? ''}'),
            if (x['low'] != null) VcFact('Aşağı hədd', '${numText(x['low'])} ${x['unit'] ?? ''}'),
            if (x['high'] != null) VcFact('Yuxarı hədd', '${numText(x['high'])} ${x['unit'] ?? ''}'),
          ],
        _ => [VcFact('Səviyyə ötürücüsü', p.node('${x['sensorId']}')?.tag ?? 'Bağlanmayıb')],
      },
      ...signals,
      if (slot != null) VcFact('PLC yuvası', '$slot'),
    ];
  }
}

class _Reading extends StatelessWidget {
  const _Reading({required this.node, required this.live});
  final AxNode node;
  final AxLive live;

  @override
  Widget build(BuildContext context) {
    final x = node.props;
    final min = (x['min'] as num?)?.toDouble() ?? 0, max = (x['max'] as num?)?.toDouble() ?? 100;
    final s = VcState.of(node.kind, live);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 8),
        Text(live.online ? (live.valueText ?? '—') : '—', style: VcType.hero.copyWith(fontSize: 40)),
        const SizedBox(height: 4),
        VcStateLabel(s, text: s == VcState.normal ? 'Normal həddədir' : (s == VcState.fault ? 'Siqnal yoxdur' : null)),
        const SizedBox(height: 18),
        SizedBox(height: 30, width: double.infinity, child: CustomPaint(painter: _ScalePainter(live.online ? live.value : null, limitAt(node, 'low'), limitAt(node, 'high'), s.color))),
        if (node.kind == AxKind.sensor)
          Row(children: [Text(VcNumberField.format(min, 2), style: VcType.meta), const Spacer(), Text('${VcNumberField.format(max, 2)} ${x['unit'] ?? ''}', style: VcType.meta)]),
      ],
    );
  }
}

class _ScalePainter extends CustomPainter {
  const _ScalePainter(this.value, this.low, this.high, this.color);
  final double? value, low, high;
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    final r = Rect.fromLTWH(0, 8, size.width, 10);
    canvas.drawRect(r, Paint()..color = Vc.canvas);
    final zone = Paint()..color = Vc.tint(Vc.warning, .22);
    if (low != null) canvas.drawRect(Rect.fromLTWH(0, 8, size.width * low!, 10), zone);
    if (high != null) canvas.drawRect(Rect.fromLTRB(size.width * high!, 8, size.width, 18), zone);
    if (value != null) canvas.drawRect(Rect.fromLTWH(0, 11, size.width * value!.clamp(0, 1), 4), Paint()..color = color);
    canvas.drawRect(r, Paint()..style = PaintingStyle.stroke..color = const Color(0xFF465457));
    if (value != null) {
      final x = (size.width * value!.clamp(0, 1)).clamp(1.0, size.width - 1);
      canvas.drawLine(Offset(x, 4), Offset(x, 22), Paint()..color = Vc.text..strokeWidth = 2);
    }
    final tick = Paint()..color = Vc.line;
    for (var i = 0; i <= 10; i++) {
      final x = size.width * i / 10;
      canvas.drawLine(Offset(x, 22), Offset(x, i % 5 == 0 ? 28 : 25), tick);
    }
  }

  @override
  bool shouldRepaint(_ScalePainter old) => old.value != value || old.low != low || old.high != high || old.color != color;
}

/// Aç / Bağla / Dayandır və istənilən faiz. Əmrin göndərilməsi ilə yerinə yetirilməsi ayrı görünür.
class ValveControls extends StatefulWidget {
  const ValveControls({super.key, required this.node, required this.live});
  final AxNode node;
  final AxLive live;
  @override
  State<ValveControls> createState() => _ValveControlsState();
}

class _ValveControlsState extends State<ValveControls> {
  double? _target;

  @override
  Widget build(BuildContext context) {
    final p = context.watch<PlantController>();
    final l = widget.live, id = widget.node.id;
    if (!p.role.canOperate) return const _ReadOnlyNote();
    final blocked = p.blockReason(widget.node);
    final can = blocked == null && !l.fault;
    final moving = l.motion != AxMotion.none;
    final target = _target ?? (moving ? l.target : null) ?? l.position ?? 0;
    final percent = (target * 100).round();
    final changed = _target != null && (l.position == null || (_target! - l.position!).abs() > .005);
    void send(String a, [double? v]) {
      p.command(id, a, v);
      setState(() => _target = null);
    }

    return VcSection(
      gap: 12,
      children: [
        if (blocked != null) _Blocked(blocked),
        Row(
          children: [
            Expanded(flex: 5, child: VcButton('Aç', icon: VcIcons.up, color: Vc.open, expand: true, height: 40, onPressed: can && !(l.openLimit && !moving) ? () => send('open') : null)),
            const SizedBox(width: 8),
            Expanded(flex: 7, child: VcButton('Dayandır', icon: VcIcons.halt, expand: true, height: 40, onPressed: blocked == null && moving ? () => send('stop') : null)),
            const SizedBox(width: 8),
            Expanded(flex: 6, child: VcButton('Bağla', icon: VcIcons.down, color: Vc.closed, expand: true, height: 40, onPressed: can && !(l.closedLimit && !moving) ? () => send('close') : null)),
          ],
        ),
        if (l.fault) VcButton('Nasazlığı sıfırla', icon: VcIcons.reset, expand: true, onPressed: blocked == null ? () => send('reset') : null),
        if (widget.node.props['mode'] != 'onoff')
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(children: [Expanded(child: Text('Mövqe tapşırığı', style: VcType.small)), Text('$percent%', style: VcType.label.weight(600).on(changed ? Vc.brass : Vc.text))]),
              VcSetpoint(actual: l.position, target: target, color: VcState.of(AxKind.valve, l).color, onChanged: can ? (v) => setState(() => _target = v) : null),
              Row(
                children: [
                  for (final v in const [25, 50, 75]) Padding(padding: const EdgeInsets.only(right: 6), child: VcButton('$v%', height: 28, kind: VcButtonKind.quiet, onPressed: can ? () => setState(() => _target = v / 100) : null)),
                  const Spacer(),
                  VcButton.primary('Göndər', height: 30, onPressed: can && changed ? () => send('goto', percent.toDouble()) : null),
                ],
              ),
            ],
          ),
        if (l.pending) Text('Göndərildi, PLC-nin cavabı gözlənilir…', style: VcType.meta.on(Vc.moving)),
      ],
    );
  }
}

class PumpControls extends StatefulWidget {
  const PumpControls({super.key, required this.node, required this.live, required this.onFocus});
  final AxNode node;
  final AxLive live;
  final void Function(String) onFocus;
  @override
  State<PumpControls> createState() => _PumpControlsState();
}

class _PumpControlsState extends State<PumpControls> {
  double? _target;

  @override
  Widget build(BuildContext context) {
    final p = context.watch<PlantController>();
    final l = widget.live, id = widget.node.id;
    final vfd = widget.node.props['drive'] == 'vfd';
    final permit = widget.node.props['permitId'] == null ? null : p.node('${widget.node.props['permitId']}');
    final permitOpen = permit == null || ((p.axLive(permit.id)?.position ?? 0) > .05);
    final permitRow = permit == null
        ? null
        : VcRow(
            rule: false,
            height: 32,
            padding: EdgeInsets.zero,
            onTap: () => widget.onFocus(permit.id),
            child: Row(children: [
              Icon(permitOpen ? VcIcons.check : VcIcons.lock, size: 15, color: permitOpen ? Vc.open : Vc.interlocked),
              const SizedBox(width: 8),
              Expanded(child: Text.rich(TextSpan(children: [TextSpan(text: permit.tag, style: VcType.tag), TextSpan(text: permitOpen ? ' açıqdır, işə salmaq olar' : ' bağlıdır, əvvəl onu açın')]), style: VcType.small, maxLines: 1, overflow: TextOverflow.ellipsis)),
              const Icon(VcIcons.right, size: 14, color: Vc.text3),
            ]),
          );
    if (!p.role.canOperate) return const _ReadOnlyNote();

    final blocked = p.blockReason(widget.node);
    final can = blocked == null && !l.fault;
    final set = p.live[id]?.speedSet;
    final target = _target ?? (set != null && set > 0 ? set : .8);
    final percent = (target * 100).round();
    final changed = _target != null && l.running && (set == null || (_target! - set).abs() > .005);
    void send(String a, [double? v]) {
      p.command(id, a, v);
      setState(() => _target = null);
    }

    return VcSection(
      gap: 12,
      children: [
        if (blocked != null) _Blocked(blocked),
        ?permitRow,
        Row(
          children: [
            Expanded(child: VcButton('İşə sal', icon: VcIcons.play, color: Vc.open, expand: true, height: 40, onPressed: can && permitOpen && !l.running ? () => send('start', vfd ? percent.toDouble() : null) : null)),
            const SizedBox(width: 8),
            Expanded(child: VcButton('Dayandır', icon: VcIcons.halt, expand: true, height: 40, onPressed: blocked == null && (l.running || l.motion != AxMotion.none) ? () => send('stop') : null)),
          ],
        ),
        if (l.fault) VcButton('Nasazlığı sıfırla', icon: VcIcons.reset, expand: true, onPressed: blocked == null ? () => send('reset') : null),
        if (vfd)
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(children: [Expanded(child: Text('Sürət tapşırığı', style: VcType.small)), Text('$percent%', style: VcType.label.weight(600).on(changed ? Vc.brass : Vc.text))]),
              VcSetpoint(actual: l.running ? l.speed : 0, target: target, onChanged: can ? (v) => setState(() => _target = v) : null),
              if (l.running) Align(alignment: Alignment.centerRight, child: VcButton.primary('Göndər', height: 30, onPressed: can && changed ? () => send('speed', percent.toDouble()) : null)),
            ],
          ),
        if (l.pending) Text('Göndərildi, PLC-nin cavabı gözlənilir…', style: VcType.meta.on(Vc.moving)),
      ],
    );
  }
}

class _Blocked extends StatelessWidget {
  const _Blocked(this.reason);
  final String reason;
  @override
  Widget build(BuildContext context) => Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [const Padding(padding: EdgeInsets.only(top: 1, right: 8), child: Icon(VcIcons.lock, size: 15, color: Vc.interlocked)), Expanded(child: Text(reason, style: VcType.small))],
      );
}

class _ReadOnlyNote extends StatelessWidget {
  const _ReadOnlyNote();
  @override
  Widget build(BuildContext context) => const VcSection(children: [_Blocked('Siz izləyicisiniz: vəziyyəti görürsünüz, idarəni operator edir.')]);
}

/// Alçaq pəncərədə şəkil kiçilir ki, idarə düymələri sürüşdürmədən görünsün.
Size _picture(BuildContext context) {
  final h = (MediaQuery.sizeOf(context).height * .28).clamp(150.0, 248.0);
  return Size(h * 270 / 248, h);
}
