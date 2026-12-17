import 'package:axin/axin.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:vc_ui/vc_ui.dart';
import '../../core/format.dart';
import '../../core/plant_controller.dart';

/// Planın redaktəsi: solda avadanlıq, ortada plan, sağda seçilənin xüsusiyyətləri.
class EditorView extends StatelessWidget {
  const EditorView({super.key, required this.stage, required this.viewSwitch, required this.onClose});
  final Widget stage, viewSwitch;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final p = context.watch<PlantController>();
    return ListenableBuilder(
      listenable: p.ax,
      builder: (context, _) {
        final ax = p.ax;
        final has = ax.selection.isNotEmpty;
        final boundary = ax.mode == AxMode.boundary;
        return Column(
          children: [
            VcToolbar(
              children: [
                VcButton('Bağla', icon: VcIcons.back, kind: VcButtonKind.quiet, onPressed: onClose),
                const VcRule(),
                Expanded(
                  child: Row(children: [
                    Flexible(flex: 3, child: Text(p.details!.card.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: VcType.section)),
                    const SizedBox(width: 12),
                    Flexible(flex: 2, child: Text(ax.isDirty ? 'Saxlanılmayıb' : 'Yadda saxlanılıb', maxLines: 1, overflow: TextOverflow.ellipsis, style: VcType.small.on(ax.isDirty ? Vc.warning : Vc.text3))),
                    const SizedBox(width: 12),
                  ]),
                ),
                VcIconButton(VcIcons.undo, tooltip: 'Geri al (Ctrl+Z)', onPressed: ax.canUndo ? ax.undo : null),
                VcIconButton(VcIcons.redo, tooltip: 'Qaytar (Ctrl+Y)', onPressed: ax.canRedo ? ax.redo : null),
                const VcRule(),
                VcIconButton(VcIcons.rotate, tooltip: 'Döndər (R)', onPressed: has ? ax.rotateSelection : null),
                VcIconButton(VcIcons.copy, tooltip: 'Surətini çıxar (Ctrl+D)', onPressed: has ? ax.duplicateSelection : null),
                VcIconButton(VcIcons.delete, tooltip: 'Sil (Delete)', onPressed: has ? ax.removeSelection : null),
                const VcRule(),
                VcButton('Ərazi', icon: VcIcons.polygon, kind: boundary ? VcButtonKind.normal : VcButtonKind.quiet, color: boundary ? Vc.brass : null, tooltip: 'Zavodun sərhədini dəyiş', onPressed: () => ax.mode = boundary ? AxMode.edit : AxMode.boundary),
                const Spacer(),
                VcButton.primary('Yadda saxla', icon: VcIcons.save, busy: p.saving, tooltip: 'Ctrl+S', onPressed: ax.isDirty ? p.save : null),
              ],
            ),
            if (p.changedBy != null) VcNotice(flush: true, tone: VcTone.warning, text: '${p.changedBy} bu planı indicə dəyişdi. Sizin dəyişikliyiniz saxlanmayacaq: redaktədən çıxıb yenidən açın.'),
            Expanded(
              child: Row(
                children: [
                  const _Palette(),
                  Expanded(
                    child: Stack(children: [
                      Positioned.fill(child: stage),
                      Positioned(left: 16, top: 16, child: viewSwitch),
                    ]),
                  ),
                  Container(
                    width: 344,
                    decoration: const BoxDecoration(color: Vc.surface1, border: Border(left: BorderSide(color: Vc.hairline))),
                    child: _selected(context, p),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _selected(BuildContext context, PlantController p) {
    final ax = p.ax, sel = ax.selection;
    if (sel.length == 1) {
      final id = sel.first;
      final n = ax.document.node(id);
      if (n != null) return NodeForm(key: ValueKey(id), node: n);
      final e = ax.document.edges.where((e) => e.id == id).firstOrNull;
      if (e != null) return _EdgeForm(key: ValueKey(id), edge: e);
    }
    if (sel.length > 1) {
      final edges = [for (final e in ax.document.edges) if (sel.contains(e.id)) e];
      return ListView(
        padding: EdgeInsets.zero,
        children: [
          VcSection(first: true, title: '${sel.length} element seçilib', children: [Text('Birlikdə sürüşdürün, döndərin, surətini çıxarın və ya silin.', style: VcType.small)]),
          if (edges.length > 1) VcSection(title: '${edges.length} boru', children: _edgeFields(ax, edges)),
        ],
      );
    }
    final doc = ax.document;
    int c(AxKind k) => doc.nodes.where((n) => n.kind == k).length;
    return ListView(
      padding: EdgeInsets.zero,
      children: [
        VcSection(
          first: true,
          title: 'Plan',
          gap: 8,
          children: [
            VcFact('Klapan', '${c(AxKind.valve)} / 64'),
            VcFact('Nasos', '${c(AxKind.pump)} / 32'),
            VcFact('Ötürücü', '${c(AxKind.sensor)} / 64'),
            VcFact('Boru', '${doc.edges.length}'),
          ],
        ),
        VcSection(
          title: 'Necə işləyir',
          gap: 10,
          children: [
            for (final (k, t) in const [
              ('Yerləşdir', 'Sol siyahıdan plana çəkin və ya üstünə klikləyin.'),
              ('Birləşdir', 'Avadanlığın ucundan tutub o biri avadanlığın ucuna çəkin. Borunun üstünə atsanız, orada birləşmə yaranır.'),
              ('Borunu əy', 'Borunu seçib düz hissəsini yana çəkin.'),
              ('Bir neçəsini seç', 'Shift basılı halda boş yerdən çəkin.'),
            ])
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(k, style: VcType.label), Text(t, style: VcType.small.on(Vc.text3))]),
          ],
        ),
      ],
    );
  }
}

class _Item {
  const _Item(this.name, this.kind, {this.props = const {}, this.prefix = '', this.title = ''});
  final String name, prefix, title;
  final AxKind kind;
  final Map<String, Object?> props;
}

const _valve = {'mode': 'modulating', 'travel': 30, 'failSafe': 'hold', 'deadband': 1};
const _sections = <(String, List<_Item>)>[
  ('Klapanlar', [
    _Item('Siyirtmə', AxKind.valve, prefix: 'KV', props: {..._valve, 'style': 'gate'}),
    _Item('Kürəvi', AxKind.valve, prefix: 'KV', props: {'style': 'ball', 'mode': 'onoff', 'travel': 10, 'failSafe': 'hold', 'deadband': 1}),
    _Item('Kəpənək', AxKind.valve, prefix: 'KV', props: {..._valve, 'style': 'butterfly'}),
    _Item('Tənzimləyici', AxKind.valve, prefix: 'KV', props: {..._valve, 'style': 'globe'}),
  ]),
  ('Avadanlıq', [
    _Item('Nasos', AxKind.pump, prefix: 'P', props: {'drive': 'direct', 'feedback': 3, 'failSafe': 'stop'}),
    _Item('Çən', AxKind.tank, prefix: 'TK'),
    _Item('Filtr', AxKind.filter, prefix: 'F'),
    _Item('İstilik dəyişdirici', AxKind.exchanger, prefix: 'HX'),
  ]),
  ('Ötürücülər', [
    _Item('Təzyiq', AxKind.sensor, prefix: 'PT', props: {'letters': 'PT', 'unit': 'bar', 'min': 0, 'max': 10, 'decimals': 1}),
    _Item('Sərf', AxKind.sensor, prefix: 'FT', props: {'letters': 'FT', 'unit': 'm³/saat', 'min': 0, 'max': 100, 'decimals': 0}),
    _Item('Səviyyə', AxKind.sensor, prefix: 'LT', props: {'letters': 'LT', 'unit': '%', 'min': 0, 'max': 100, 'decimals': 0}),
    _Item('Temperatur', AxKind.sensor, prefix: 'TT', props: {'letters': 'TT', 'unit': '°C', 'min': 0, 'max': 150, 'decimals': 0}),
  ]),
  ('Xətt', [
    _Item('Mənbə', AxKind.terminal, title: 'Mənbə', props: {'role': 'source'}),
    _Item('Çıxış', AxKind.terminal, title: 'Çıxış', props: {'role': 'sink'}),
    _Item('Birləşmə', AxKind.junction),
    _Item('Sahə', AxKind.zone, title: 'Sahə'),
    _Item('Yazı', AxKind.label, title: 'Yazı'),
  ]),
];

class _Palette extends StatelessWidget {
  const _Palette();

  static String _nextTag(AxDocument d, _Item i) {
    if (i.prefix.isEmpty) return '';
    final used = {for (final n in d.nodes) n.tag.toUpperCase()};
    var k = 101;
    while (used.contains('${i.prefix}-$k')) {
      k++;
    }
    return '${i.prefix}-$k';
  }

  @override
  Widget build(BuildContext context) {
    final ax = context.read<PlantController>().ax;
    AxNode make(_Item i, [Offset at = Offset.zero]) => AxNode(id: ax.newId(), kind: i.kind, position: at, tag: _nextTag(ax.document, i), title: i.title, props: i.props);

    void place(_Item i) {
      // Klik: görünən sahənin ortasına, tutulmuş yerdən kənara.
      final box = context.findRenderObject()! as RenderBox;
      final c = ax.viewport.toPlan(Offset((MediaQuery.sizeOf(context).width - box.size.width - 344 - 240) / 2, 260));
      var at = Offset((c.dx / 20).round() * 20, (c.dy / 20).round() * 20);
      while (ax.document.nodes.any((n) => n.kind != AxKind.zone && (n.position - at).distance < 110)) {
        at += const Offset(120, 0);
      }
      final n = make(i, at);
      ax
        ..addNode(n)
        ..select([n.id]);
    }

    return Container(
      width: 208,
      decoration: const BoxDecoration(color: Vc.surface1, border: Border(right: BorderSide(color: Vc.hairline))),
      child: ListView(
        padding: const EdgeInsets.only(bottom: 16),
        children: [
          for (final (name, items) in _sections) ...[
            Padding(padding: const EdgeInsets.fromLTRB(14, 16, 14, 6), child: Text(name, style: VcType.small.on(Vc.text3))),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Wrap(
                children: [
                  for (final i in items)
                    _PaletteItem(
                      item: i,
                      onTap: () => place(i),
                      payload: () => make(i),
                    ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _PaletteItem extends StatefulWidget {
  const _PaletteItem({required this.item, required this.onTap, required this.payload});
  final _Item item;
  final VoidCallback onTap;
  final AxNode Function() payload;
  @override
  State<_PaletteItem> createState() => _PaletteItemState();
}

class _PaletteItemState extends State<_PaletteItem> {
  bool _hot = false, _focus = false;

  @override
  Widget build(BuildContext context) {
    final i = widget.item;
    final symbol = AxEquipmentImage.nameOf(i.kind, i.props) == null ? AxSymbol(kind: i.kind, props: i.props, size: 46) : AxEquipmentImage(kind: i.kind, props: i.props, size: 54);
    return Draggable<AxNode>(
      data: widget.payload(),
      dragAnchorStrategy: pointerDragAnchorStrategy,
      feedback: FractionalTranslation(translation: const Offset(-.5, -.5), child: Opacity(opacity: .85, child: AxSymbol(kind: i.kind, props: i.props, size: 72))),
      child: Semantics(
        button: true,
        label: '${i.name} əlavə et',
        child: FocusableActionDetector(
          mouseCursor: SystemMouseCursors.grab,
          onShowHoverHighlight: (v) => setState(() => _hot = v),
          onShowFocusHighlight: (v) => setState(() => _focus = v),
          actions: {ActivateIntent: CallbackAction<ActivateIntent>(onInvoke: (_) => widget.onTap())},
          child: GestureDetector(
            onTap: widget.onTap,
            child: AnimatedContainer(
              duration: Vc.fast,
              width: 95,
              height: i.name.length > 14 ? 100 : 88,
              decoration: BoxDecoration(color: _hot ? Vc.surface3 : Colors.transparent, borderRadius: Vc.radius, border: Border.all(color: _focus ? Vc.focus : Colors.transparent, width: 2)),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [symbol, const SizedBox(height: 4), Text(i.name, textAlign: TextAlign.center, maxLines: 2, overflow: TextOverflow.ellipsis, style: VcType.meta.on(_hot ? Vc.text : Vc.text2).copyWith(height: 1.25))],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

const _media = [
  VcOption(AxMedium.water, 'Su'),
  VcOption(AxMedium.steam, 'Buxar'),
  VcOption(AxMedium.oil, 'Neft, yağ'),
  VcOption(AxMedium.gas, 'Qaz'),
  VcOption(AxMedium.chemical, 'Reagent'),
];

List<Widget> _edgeFields(AxController ax, List<AxEdge> edges) {
  void all(AxEdge Function(AxEdge) f) {
    final ids = {for (final e in edges) e.id};
    ax.replaceDocument(ax.document.copyWith(edges: [for (final e in ax.document.edges) ids.contains(e.id) ? f(e) : e]));
  }

  final m = edges.map((e) => e.medium).toSet(), w = edges.map((e) => e.width).toSet();
  return [
    VcSelect<AxMedium>(
      label: 'Nə axır',
      value: m.length == 1 ? m.single : null,
      placeholder: 'Müxtəlif',
      options: [
        for (final o in _media)
          VcOption(o.value, o.label, leading: Container(width: 18, height: 5, decoration: BoxDecoration(gradient: LinearGradient(colors: AxTheme.dark.medium(o.value)), borderRadius: const BorderRadius.all(Radius.circular(1))))),
      ],
      onChanged: (v) => all((e) => e.copyWith(medium: v)),
    ),
    VcLabeled(
      label: 'Borunun qalınlığı',
      child: VcSegmented<double>(
        expand: true,
        value: w.length == 1 ? w.single : -1,
        onChanged: (v) => all((e) => e.copyWith(width: v)),
        segments: const [VcSegment(.75, 'Nazik'), VcSegment(1.0, 'Orta'), VcSegment(1.3, 'Qalın'), VcSegment(1.8, 'Magistral')],
      ),
    ),
  ];
}

class _EdgeForm extends StatelessWidget {
  const _EdgeForm({super.key, required this.edge});
  final AxEdge edge;
  @override
  Widget build(BuildContext context) {
    final ax = context.read<PlantController>().ax;
    String name(String id) {
      final n = ax.document.node(id);
      if (n == null) return '—';
      return n.tag.isNotEmpty ? n.tag : (n.title.isNotEmpty ? n.title : 'Birləşmə');
    }

    return ListView(
      padding: EdgeInsets.zero,
      children: [
        VcSection(
          first: true,
          title: 'Boru',
          gap: 14,
          children: [
            VcFact('İstiqamət', '${name(edge.fromId)} → ${name(edge.toId)}'),
            ..._edgeFields(ax, [edge]),
            Row(children: [
              VcButton('İstiqaməti çevir', kind: VcButtonKind.normal, icon: VcIcons.refresh, onPressed: () => ax.updateEdge(AxEdge(id: edge.id, fromId: edge.toId, fromPort: edge.toPort, toId: edge.fromId, toPort: edge.fromPort, waypoints: edge.waypoints.reversed.toList(), medium: edge.medium, width: edge.width))),
              const SizedBox(width: 8),
              if (edge.waypoints.isNotEmpty) VcButton('Düzləndir', kind: VcButtonKind.quiet, tooltip: 'Əl ilə verilmiş əyilmələri sil', onPressed: () => ax.updateEdge(edge.copyWith(waypoints: const []))),
            ]),
          ],
        ),
      ],
    );
  }
}

/// Seçilmiş avadanlığın xüsusiyyətləri. Hər dəyişiklik bir "geri al" addımıdır.
class NodeForm extends StatefulWidget {
  const NodeForm({super.key, required this.node});
  final AxNode node;
  @override
  State<NodeForm> createState() => _NodeFormState();
}

class _NodeFormState extends State<NodeForm> {
  final _ioErrors = <String, String>{};
  AxNode get n => widget.node;
  AxController get ax => context.read<PlantController>().ax;

  void _props(Map<String, Object?> changes) => ax.updateNode(n.copyWith(props: {...n.props, ...changes}));
  double? _num(String k) => (n.props[k] as num?)?.toDouble();

  static const _names = {
    AxKind.valve: 'Klapan', AxKind.pump: 'Nasos', AxKind.tank: 'Çən', AxKind.sensor: 'Ötürücü', AxKind.junction: 'Birləşmə',
    AxKind.terminal: 'Mənbə və ya çıxış', AxKind.filter: 'Filtr', AxKind.exchanger: 'İstilik dəyişdirici', AxKind.zone: 'Sahə', AxKind.label: 'Yazı',
  };

  @override
  Widget build(BuildContext context) {
    final p = context.watch<PlantController>();
    final problem = p.problem?.nodeId == n.id ? p.problem : null;
    String? err(String f) => problem?.field == f ? problem!.message : null;
    final device = n.kind == AxKind.valve || n.kind == AxKind.pump || n.kind == AxKind.sensor;
    final coded = device || n.kind == AxKind.tank || n.kind == AxKind.filter || n.kind == AxKind.exchanger;
    return ListView(
      padding: EdgeInsets.zero,
      children: [
        VcSection(
          first: true,
          title: _names[n.kind],
          trailing: SizedBox(height: 26, child: AxSymbol(kind: n.kind, props: n.props, size: 26)),
          gap: 14,
          children: [
            if (problem != null && problem.field == null) VcNotice(tone: VcTone.bad, text: problem.message),
            if (coded) VcField(label: 'Kod', initialValue: n.tag, hint: 'KV-101', maxLength: 24, error: err('tag'), onEditingDone: (v) => ax.updateNode(n.copyWith(tag: v.trim()))),
            if (n.kind != AxKind.junction) VcField(label: n.kind == AxKind.label ? 'Mətn' : 'Ad', initialValue: n.title, hint: device ? 'Məsələn: Buxar girişi' : null, maxLength: 80, onEditingDone: (v) => ax.updateNode(n.copyWith(title: v.trim()))),
            if (n.kind == AxKind.junction) Text('Boruların birləşdiyi nöqtədir, ayarı yoxdur.', style: VcType.small),
            ..._specific(p, err),
          ],
        ),
        if (device) _io(err),
      ],
    );
  }

  List<Widget> _specific(PlantController p, String? Function(String) err) => switch (n.kind) {
        AxKind.valve => [
            VcSelect<AxValveStyle>(
              label: 'Növ',
              value: n.valveStyle,
              options: [
                for (final (s, t) in const [(AxValveStyle.gate, 'Siyirtmə'), (AxValveStyle.ball, 'Kürəvi'), (AxValveStyle.butterfly, 'Kəpənək'), (AxValveStyle.globe, 'Tənzimləyici (yəhərli)')])
                  VcOption(s, t, leading: AxEquipmentImage(kind: AxKind.valve, props: {'style': s.name}, size: 26)),
              ],
              onChanged: (v) => _props({'style': v.name}),
            ),
            VcLabeled(
              label: 'İdarə',
              helper: n.props['mode'] == 'onoff' ? 'Yalnız tam açılır və tam bağlanır.' : 'İstənilən faizə gəlir, mövqe ötürücüsü lazımdır.',
              child: VcSegmented<String>(expand: true, value: '${n.props['mode'] ?? 'modulating'}', onChanged: (v) => _props({'mode': v}), segments: const [VcSegment('modulating', 'Faizlə'), VcSegment('onoff', 'Aç / bağla')]),
            ),
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(child: VcNumberField(label: 'Tam gediş vaxtı', value: _num('travel') ?? 30, min: 1, max: 600, decimals: 1, suffix: 'san', error: err('travel'), onChanged: (v) => _props({'travel': v}))),
              const SizedBox(width: 10),
              Expanded(child: VcNumberField(label: 'Dəqiqlik', value: _num('deadband') ?? 1, min: .2, max: 10, decimals: 1, suffix: '%', enabled: n.props['mode'] != 'onoff', onChanged: (v) => _props({'deadband': v}))),
            ]),
            VcSelect<String>(
              label: 'Serverlə əlaqə itəndə',
              value: '${n.props['failSafe'] ?? 'hold'}',
              options: const [VcOption('hold', 'Yerində qalır'), VcOption('close', 'Bağlanır'), VcOption('open', 'Açılır')],
              onChanged: (v) => _props({'failSafe': v}),
            ),
          ],
        AxKind.pump => [
            VcLabeled(
              label: 'Mühərrikin idarəsi',
              child: VcSegmented<String>(expand: true, value: '${n.props['drive'] ?? 'direct'}', onChanged: (v) => _props({'drive': v}), segments: const [VcSegment('direct', 'Birbaşa'), VcSegment('vfd', 'Tezlik çeviricisi')]),
            ),
            VcSelect<String>(
              label: 'Şərt klapanı',
              helper: 'Bu klapan açıq olmasa nasos işə düşmür, bağlansa dayanır.',
              value: p.ax.document.node('${n.props['permitId']}') == null ? '' : '${n.props['permitId']}',
              options: [const VcOption('', 'Yoxdur'), for (final v in p.ax.document.nodes) if (v.kind == AxKind.valve) VcOption(v.id, '${v.tag}  ${v.title}'.trim())],
              onChanged: (v) => _props({'permitId': v.isEmpty ? null : v}),
            ),
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(child: VcNumberField(label: 'İşə düşmə vaxtı', value: _num('feedback') ?? 3, min: .5, max: 60, decimals: 1, suffix: 'san', onChanged: (v) => _props({'feedback': v}))),
              const SizedBox(width: 10),
              Expanded(
                child: VcSelect<String>(label: 'Server itəndə', value: '${n.props['failSafe'] ?? 'stop'}', options: const [VcOption('stop', 'Dayanır'), VcOption('run', 'İşləyir')], onChanged: (v) => _props({'failSafe': v})),
              ),
            ]),
          ],
        AxKind.sensor => [
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(child: VcField(label: 'Hərflər', initialValue: '${n.props['letters'] ?? ''}', maxLength: 4, onEditingDone: (v) => _props({'letters': v.trim().toUpperCase()}))),
              const SizedBox(width: 10),
              Expanded(child: VcField(label: 'Vahid', initialValue: '${n.props['unit'] ?? ''}', maxLength: 12, onEditingDone: (v) => _props({'unit': v.trim()}))),
              const SizedBox(width: 10),
              Expanded(child: VcNumberField(label: 'Onluq', value: _num('decimals') ?? 1, min: 0, max: 3, onChanged: (v) => _props({'decimals': v?.toInt()}))),
            ]),
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(child: VcNumberField(label: '4 mA-də', value: _num('min') ?? 0, decimals: 2, error: err('min'), onChanged: (v) => _props({'min': v}))),
              const SizedBox(width: 10),
              Expanded(child: VcNumberField(label: '20 mA-də', value: _num('max') ?? 10, decimals: 2, error: err('max'), onChanged: (v) => _props({'max': v}))),
            ]),
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(child: VcNumberField(label: 'Aşağı hədd', value: _num('low'), nullable: true, decimals: 2, hint: 'Yoxdur', onChanged: (v) => _props({'low': v}))),
              const SizedBox(width: 10),
              Expanded(child: VcNumberField(label: 'Yuxarı hədd', value: _num('high'), nullable: true, decimals: 2, hint: 'Yoxdur', onChanged: (v) => _props({'high': v}))),
            ]),
          ],
        AxKind.tank => [
            VcSelect<String>(
              label: 'Səviyyə ötürücüsü',
              helper: 'Çənin səviyyəsi bu ötürücüdən göstərilir.',
              value: p.ax.document.node('${n.props['sensorId']}') == null ? '' : '${n.props['sensorId']}',
              options: [const VcOption('', 'Yoxdur'), for (final s in p.ax.document.nodes) if (s.kind == AxKind.sensor) VcOption(s.id, '${s.tag}  ${s.title}'.trim())],
              onChanged: (v) => _props({'sensorId': v.isEmpty ? null : v}),
            ),
            _size(60, 600),
          ],
        AxKind.terminal => [
            VcLabeled(
              label: 'Rolu',
              child: VcSegmented<String>(expand: true, value: '${n.props['role'] ?? 'source'}', onChanged: (v) => _props({'role': v}), segments: const [VcSegment('source', 'Mənbə'), VcSegment('sink', 'Çıxış')]),
            ),
          ],
        AxKind.zone => [_size(80, 8000)],
        _ => const [],
      };

  Widget _size(double min, double max) {
    final s = n.effectiveSize;
    double snap(double? v) => ((v ?? 0) / 20).round() * 20;
    return Row(children: [
      Expanded(child: VcNumberField(label: 'En', value: s.width, min: min, max: max, onChanged: (v) => ax.updateNode(n.copyWith(size: Size(snap(v), s.height))))),
      const SizedBox(width: 10),
      Expanded(child: VcNumberField(label: 'Hündürlük', value: s.height, min: min, max: max, onChanged: (v) => ax.updateNode(n.copyWith(size: Size(s.width, snap(v)))))),
    ]);
  }

  Widget _io(String? Function(String) err) {
    final io = {...?(n.props['io'] as Map?)?.cast<String, Object?>()};
    return VcSection(
      title: 'PLC ünvanları',
      gap: 8,
      children: [
        Text('Boş saxlasanız, server boş ünvan seçir. "—" yazsanız, siqnal qoşulmamış sayılır.', style: VcType.meta),
        for (final s in IoSignal.used(n.kind.name, n.props))
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: Padding(padding: const EdgeInsets.only(top: 8), child: Tooltip(message: s.detail, child: Text(s.label, style: VcType.small)))),
              SizedBox(
                width: 132,
                child: VcField(
                  mono: true,
                  initialValue: io[s.name] == null ? '' : Fmt.io(s.area, io[s.name] as int?),
                  hint: 'avtomatik',
                  error: _ioErrors[s.name] ?? (err('io.${s.name}') == null ? null : 'Ünvan tutulub'),
                  onEditingDone: (t) {
                    final a = Fmt.parseIo(s.area, t);
                    if (a == null) {
                      setState(() => _ioErrors[s.name] = switch (s.area) { 'DI' => 'I1.0 kimi', 'DO' => 'Q0.0 kimi', 'AI' => 'IW256 kimi', _ => 'QW256 kimi' });
                      return;
                    }
                    setState(() => _ioErrors.remove(s.name));
                    if (t.trim().isEmpty) {
                      io.remove(s.name);
                    } else {
                      io[s.name] = a;
                    }
                    _props({'io': io});
                  },
                ),
              ),
            ],
          ),
      ],
    );
  }
}
