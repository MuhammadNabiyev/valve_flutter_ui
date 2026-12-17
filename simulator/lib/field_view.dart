import 'package:axin/axin.dart';
import 'package:flutter/material.dart';
import 'package:plc_core/plc_core.dart';
import 'package:vc_ui/vc_ui.dart';
import 'bench.dart';

/// Sahə: PLC-nin naqillərinin o biri ucundakı avadanlıq. Burada görünən hərəkət PLC çıxışlarının nəticəsidir.
class FieldView extends StatefulWidget {
  const FieldView({super.key, required this.bench});
  final Bench bench;
  @override
  State<FieldView> createState() => _FieldViewState();
}

class _FieldViewState extends State<FieldView> {
  final _scroll = ScrollController();
  FieldDevice? _shown;

  Bench get bench => widget.bench;
  // Başlığın hündürlüyü sabitdir: seçilmiş kartın yeri hesablanır.
  static const _heading = 46.0;
  List<(String, List<FieldDevice>, double width, double height)> get _groups => [
        ('Klapanlar', bench.sim.field.valves, 172, 208),
        ('Nasoslar', bench.sim.field.pumps, 206, 196),
        ('Ötürücülər', bench.sim.field.sensors, 206, 118),
      ];
  static int _columns(double extent, double width) => (extent / width).floor().clamp(1, 12);

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  /// Reykdən və ya jurnaldan seçilən avadanlıq sahədə də görünsün.
  void _reveal(FieldDevice d, double extent) {
    if (!_scroll.hasClients) return;
    var y = 0.0;
    for (final (_, devices, width, height) in _groups) {
      if (devices.isEmpty) continue;
      final i = devices.indexOf(d), columns = _columns(extent, width);
      if (i < 0) {
        y += _heading + (devices.length / columns).ceil() * height;
        continue;
      }
      y += _heading + (i ~/ columns) * height;
      final p = _scroll.position, view = p.viewportDimension;
      if (y < p.pixels || y + height > p.pixels + view) _scroll.animateTo((y - (view - height) / 2).clamp(0, p.maxScrollExtent), duration: Vc.panel, curve: Vc.ease);
      return;
    }
  }

  @override
  Widget build(BuildContext context) {
    final f = bench.sim.field;
    if (f.all.isEmpty) {
      return VcEmpty(
        art: const VcMark(size: 40),
        title: 'PLC boşdur, avadanlıq siyahısı gözləyir',
        text: 'ValveControl proqramında zavodu açın, PLC səhifəsində ünvanı yazıb siyahını göndərin. Klapanlar dərhal burada görünəcək.',
        action: Column(children: [
          _Address('Server bu kompüterdədirsə', '127.0.0.1:${bench.port}'),
          if (bench.addresses.firstOrNull case final a?) _Address('Server başqa kompüterdədirsə', '${a.$2}:${bench.port}'),
        ]),
      );
    }
    return LayoutBuilder(builder: (context, c) {
      final sel = bench.selected;
      if (!identical(sel, _shown)) {
        _shown = sel;
        if (sel != null) WidgetsBinding.instance.addPostFrameCallback((_) => _reveal(sel, c.maxWidth));
      }
      return CustomScrollView(
        controller: _scroll,
        slivers: [for (final (title, devices, width, height) in _groups) if (devices.isNotEmpty) ..._group(title, devices, width, height)],
      );
    });
  }

  List<Widget> _group(String title, List<FieldDevice> devices, double width, double height) => [
        SliverToBoxAdapter(
          child: Container(
            height: _heading,
            alignment: Alignment.bottomLeft,
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
            child: Text.rich(TextSpan(text: title, style: VcType.strong, children: [TextSpan(text: '  ${devices.length}', style: VcType.small.on(Vc.text3))])),
          ),
        ),
        SliverLayoutBuilder(
          builder: (context, c) {
            final columns = _columns(c.crossAxisExtent, width);
            return SliverGrid(
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: columns, mainAxisExtent: height),
              delegate: SliverChildBuilderDelegate(
                childCount: devices.length,
                (context, i) => _Tile(
                  key: ValueKey('${devices[i].runtimeType}${devices[i].slot}'),
                  bench: bench,
                  device: devices[i],
                  top: i < columns,
                  right: i % columns != columns - 1,
                ),
              ),
            );
          },
        ),
      ];
}

class _Address extends StatelessWidget {
  const _Address(this.label, this.address);
  final String label, address;
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(vertical: 9),
        decoration: const BoxDecoration(border: Border(top: BorderSide(color: Vc.hairline))),
        child: Row(children: [
          Expanded(child: Text(label, style: VcType.small)),
          SelectableText(address, style: VcType.mono.copyWith(fontSize: 14).on(Vc.brass)),
        ]),
      );
}

class _Tile extends StatefulWidget {
  const _Tile({super.key, required this.bench, required this.device, required this.top, required this.right});
  final Bench bench;
  final FieldDevice device;
  final bool top, right;
  @override
  State<_Tile> createState() => _TileState();
}

class _TileState extends State<_Tile> {
  bool _hot = false, _focus = false;

  @override
  Widget build(BuildContext context) {
    final b = widget.bench, d = widget.device;
    final l = b.live(d), state = b.stateOf(d), on = identical(b.selected, d);
    const line = BorderSide(color: Vc.hairline);
    return Semantics(
      button: true,
      selected: on,
      label: '${d.tag}, ${state.text}',
      child: FocusableActionDetector(
        mouseCursor: SystemMouseCursors.click,
        onShowHoverHighlight: (v) => setState(() => _hot = v),
        onShowFocusHighlight: (v) => setState(() => _focus = v),
        actions: {ActivateIntent: CallbackAction<ActivateIntent>(onInvoke: (_) => b.select(d))},
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => b.select(on ? null : d),
          child: Container(
            decoration: BoxDecoration(
              color: on ? Vc.tint(Vc.brass, .09) : (_hot ? Vc.surface1 : null),
              border: Border(top: widget.top ? line : BorderSide.none, bottom: line, right: widget.right ? line : BorderSide.none),
            ),
            foregroundDecoration: _focus || on ? BoxDecoration(border: Border.all(color: _focus ? Vc.focus : Vc.brass, width: 1.5)) : null,
            padding: const EdgeInsets.fromLTRB(12, 9, 12, 9),
            child: switch (d) { FieldValve() => _valve(d, l, state), FieldPump() => _pump(d, l, state), FieldSensor() => _sensor(d, l, state) },
          ),
        ),
      ),
    );
  }

  Widget _head(FieldDevice d, VcState s, String value) => Row(children: [
        VcStateMark(s, size: 13),
        const SizedBox(width: 6),
        Expanded(child: Text(d.tag, style: VcType.tag, maxLines: 1, overflow: TextOverflow.ellipsis)),
        Text(value, style: VcType.label.weight(600).on(s == VcState.fault ? Vc.fault : Vc.text)),
      ]);

  Widget _valve(FieldValve v, AxLive l, VcState s) => Column(children: [
        _head(v, s, '${(v.position * 100).round()}%'),
        Expanded(child: Center(child: AxFieldValve(live: l, style: v.modulating ? AxValveStyle.gate : AxValveStyle.ball, size: const Size(152, 142)))),
        Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          _Output(widget.bench, v.cfg['DoOpen']!, 'aç'),
          _Output(widget.bench, v.cfg['DoClose']!, 'bağla'),
        ]),
      ]);

  Widget _pump(FieldPump p, AxLive l, VcState s) => Column(children: [
        _head(p, s, p.contactor || p.speed > 0 ? '${(p.speed * 100).round()}%' : ''),
        Expanded(child: Center(child: AxFieldPump(live: l, size: const Size(152, 142)))),
        Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          _Output(widget.bench, p.cfg['DoRun']!, 'işə sal'),
          if (p.variableSpeed) Text('QW${p.cfg['AqSpeed']}  ${(widget.bench.sim.io.analogOut(p.cfg['AqSpeed']!) / 276.48).round()}%', style: VcType.mono.copyWith(fontSize: 11).on(Vc.text2)),
        ]),
      ]);

  Widget _sensor(FieldSensor x, AxLive l, VcState s) => Column(children: [
        _head(x, s, x.wireBroken ? 'qırılıb' : l.valueText!),
        const SizedBox(height: 4),
        VcSetpoint(actual: x.wireBroken ? null : x.shown, target: x.level, color: Vc.text2, onChanged: x.wireBroken ? null : (v) => widget.bench.edit(() => x.level = v)),
        const Spacer(),
        Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          Text('IW${x.cfg['AiValue']}', style: VcType.mono.copyWith(fontSize: 11).on(Vc.text2)),
          Text(x.wireBroken ? '0 mA' : Bench.milliamps(x.shown), style: VcType.mono.copyWith(fontSize: 11).on(Vc.text2)),
        ]),
      ]);
}

/// PLC çıxışının lampası və ünvanı.
class _Output extends StatelessWidget {
  const _Output(this.bench, this.address, this.label);
  final Bench bench;
  final int address;
  final String label;
  @override
  Widget build(BuildContext context) {
    if (address == kNotWired) return const SizedBox();
    final on = bench.sim.io.output(address);
    return Tooltip(
      message: '${digitalAddress('Q', address)}: $label, ${on ? '24 V' : '0 V'}',
      child: Row(children: [
        SignalLamp(on),
        const SizedBox(width: 6),
        Text(digitalAddress('Q', address), style: VcType.mono.copyWith(fontSize: 11).on(on ? Vc.text : Vc.text3)),
      ]),
    );
  }
}

class SignalLamp extends StatelessWidget {
  const SignalLamp(this.on, {super.key, this.color = Vc.open});
  final bool on;
  final Color color;
  @override
  Widget build(BuildContext context) =>
      AnimatedContainer(duration: Vc.fast, width: 12, height: 7, decoration: BoxDecoration(color: on ? color : const Color(0xFF3A4547), borderRadius: BorderRadius.circular(1.5)));
}
