import 'package:axin/axin.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:vc_ui/vc_ui.dart';
import '../../core/api.dart';
import '../../core/export.dart';
import '../../core/format.dart';
import '../../core/models.dart';
import '../../core/plant_controller.dart';

Future<void> publishWithConfirm(BuildContext context, PlantController p) async {
  int n(AxKind k) => p.devices.where((d) => d.kind == k).length;
  final ok = await vcConfirm(
    context,
    title: 'Siyahı PLC-yə göndərilsin?',
    consequence: '${n(AxKind.valve)} klapan, ${n(AxKind.pump)} nasos və ${n(AxKind.sensor)} ötürücünün ünvanları PLC-yə yazılacaq və dərhal işləyəcək. '
        'Naqillərin bu ünvanlara qoşulduğuna əmin olun. Klapan hərəkətdədirsə və ya nasos işləyirsə, PLC siyahını qəbul etmir.',
    action: 'PLC-yə göndər',
    icon: VcIcons.send,
  );
  if (ok) await p.publish();
}

/// PLC əlaqəsi və elektrik üçün siqnal siyahısı.
class PlcTab extends StatefulWidget {
  const PlcTab({super.key});
  @override
  State<PlcTab> createState() => _PlcTabState();
}

class _PlcTabState extends State<PlcTab> {
  late final PlcSettings _saved = context.read<PlantController>().details!.plc;
  late final _host = TextEditingController(text: _saved.host);
  late final _estop = TextEditingController(text: Fmt.io('DI', _saved.estopAddress));
  late double _port = _saved.port.toDouble(), _unit = _saved.unit.toDouble();
  late bool _enabled = _saved.enabled || _saved.host.isEmpty;
  bool _testing = false, _saving = false, _publishing = false;
  (bool, String)? _test;
  String? _hostError, _estopError;
  String _q = '';

  @override
  void dispose() {
    _host.dispose();
    _estop.dispose();
    super.dispose();
  }

  bool _valid() {
    setState(() {
      _hostError = _host.text.trim().isEmpty ? 'PLC-nin IP ünvanını yazın.' : null;
      _estopError = Fmt.parseIo('DI', _estop.text) == null ? 'Ünvan I0.0 kimi yazılmalıdır.' : null;
    });
    return _hostError == null && _estopError == null;
  }

  Future<void> _try(PlantController p) async {
    if (!_valid()) return;
    setState(() {
      _testing = true;
      _test = null;
    });
    try {
      final j = await p.api.post('/plc/test', {'host': _host.text.trim(), 'port': _port.toInt(), 'unit': _unit.toInt()});
      final r = j['result'] as Json;
      setState(() => _test = (r['ok'] == true, r['message'] as String));
    } on ApiException catch (e) {
      if (mounted) setState(() => e.field == 'host' ? _hostError = e.message : _test = (false, e.message));
    } finally {
      if (mounted) setState(() => _testing = false);
    }
  }

  Future<void> _save(PlantController p) async {
    if (!_valid()) return;
    setState(() => _saving = true);
    await p.savePlc({'host': _host.text.trim(), 'port': _port.toInt(), 'unit': _unit.toInt(), 'enabled': _enabled, 'estopAddress': Fmt.parseIo('DI', _estop.text)});
    if (mounted) setState(() => _saving = false);
  }

  Future<void> _publish(PlantController p) async {
    setState(() => _publishing = true);
    await publishWithConfirm(context, p);
    if (mounted) setState(() => _publishing = false);
  }

  List<_Signal> _signals(PlantController p) {
    final s = p.details!.plc;
    return [
      if (s.estopAddress != Fmt.notWired) _Signal('PLC', 'Qəza stopu', 'DI', s.estopAddress, 'Normal halda 24 V, basılanda 0 V (NC kontakt)'),
      for (final n in p.devices)
        for (final x in IoSignal.used(n.kind.name, n.props))
          _Signal(n.tag, x.label, x.area, (n.props['io'] as Map?)?[x.name] as int? ?? Fmt.notWired, x.detail, title: n.title),
    ];
  }

  Future<void> _export(PlantController p, List<_Signal> rows) async {
    try {
      final path = await exportCsv('${p.details!.card.name} PLC siqnalları', ['Ünvan', 'Avadanlıq', 'Ad', 'Siqnal', 'Tip', 'Qeyd'], [
        for (final s in rows) [s.address == Fmt.notWired ? '' : Fmt.io(s.area, s.address), s.tag, s.title, s.signal, s.area, s.detail],
      ]);
      VcToasts.show('Siqnal siyahısı yadda saxlanıldı', tone: VcTone.good, detail: path);
    } catch (e) {
      VcToasts.show('Fayl yazılmadı', tone: VcTone.bad, detail: '$e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.watch<PlantController>();
    final s = p.details!.plc;
    final admin = p.role.isAdmin;
    final all = _signals(p);
    final q = _q.toLowerCase();
    final rows = [for (final x in all) if (q.isEmpty || '${x.tag} ${x.signal} ${x.title} ${Fmt.io(x.area, x.address)}'.toLowerCase().contains(q)) x];
    int count(String a) => all.where((x) => x.area == a && x.address != Fmt.notWired).length;

    return Row(
      children: [
        Container(
          width: 372,
          decoration: const BoxDecoration(color: Vc.surface1, border: Border(right: BorderSide(color: Vc.hairline))),
          child: ListView(
            padding: EdgeInsets.zero,
            children: [
              VcSection(
                first: true,
                title: 'Əlaqə',
                padding: const EdgeInsets.all(20),
                gap: 14,
                children: [
                  VcNotice(tone: p.plc.online ? VcTone.good : (p.plc.state == PlcState.offline ? VcTone.bad : VcTone.info), icon: p.plc.online ? VcIcons.online : VcIcons.offline, text: p.plc.text),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: VcField(label: 'PLC-nin IP ünvanı', controller: _host, mono: true, hint: '192.168.1.10', enabled: admin, error: _hostError)),
                      const SizedBox(width: 8),
                      SizedBox(width: 84, child: VcNumberField(label: 'Port', value: _port, min: 1, max: 65535, enabled: admin, onChanged: (v) => _port = v ?? _port)),
                    ],
                  ),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: VcField(label: 'Qəza stopu ünvanı', controller: _estop, mono: true, enabled: admin, error: _estopError, helper: 'Yoxdursa boş saxlayın.')),
                      const SizedBox(width: 8),
                      SizedBox(width: 84, child: VcNumberField(label: 'Modbus №', value: _unit, min: 0, max: 255, enabled: admin, onChanged: (v) => _unit = v ?? _unit)),
                    ],
                  ),
                  if (admin) ...[
                    VcSwitch(label: 'Əlaqə yandırılıb', helper: 'Söndürüləndə server PLC-yə heç nə göndərmir', value: _enabled, onChanged: (v) => setState(() => _enabled = v)),
                    if (_test != null) VcNotice(tone: _test!.$1 ? VcTone.good : VcTone.bad, text: _test!.$2),
                    Row(children: [
                      VcButton('Yoxla', icon: VcIcons.network, busy: _testing, onPressed: () => _try(p)),
                      const Spacer(),
                      VcButton.primary('Yadda saxla', busy: _saving, onPressed: () => _save(p)),
                    ]),
                  ] else
                    Text('Bu ayarları yalnız admin dəyişə bilər.', style: VcType.meta),
                ],
              ),
              VcSection(
                title: 'Avadanlıq siyahısı',
                padding: const EdgeInsets.all(20),
                gap: 10,
                children: [
                  Text('Planda dəyişdirdiyiniz ünvan və ayarlar PLC-yə göndərildikdən sonra işləyir.', style: VcType.small),
                  VcFact('PLC-dəki siyahı', s.revision == 0 ? 'Göndərilməyib' : '№ ${s.revision}'),
                  if (s.publishedAt != null) VcFact('Göndərilib', Fmt.stamp(s.publishedAt)),
                  VcFact('Vəziyyət', (p.status?.unpublished ?? true) ? 'Plan PLC-dən fərqlidir' : 'Plan və PLC eynidir', color: (p.status?.unpublished ?? true) ? Vc.warning : Vc.open),
                  if (admin)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: VcButton('Siyahını PLC-yə göndər', icon: VcIcons.send, expand: true, busy: _publishing, onPressed: p.devices.isEmpty || !p.hub.connected ? null : () => _publish(p)),
                    ),
                ],
              ),
              VcSection(
                title: 'Lazım olan giriş və çıxışlar',
                padding: const EdgeInsets.all(20),
                gap: 8,
                children: [
                  VcFact('Rəqəmsal giriş (DI)', '${count('DI')}'),
                  VcFact('Rəqəmsal çıxış (DQ)', '${count('DO')}'),
                  VcFact('Analoq giriş (AI)', '${count('AI')}'),
                  VcFact('Analoq çıxış (AQ)', '${count('AO')}'),
                ],
              ),
            ],
          ),
        ),
        Expanded(
          child: Column(
            children: [
              VcToolbar(
                height: 50,
                color: Vc.canvas,
                children: [
                  Text('Siqnal siyahısı', style: VcType.strong),
                  const SizedBox(width: 10),
                  Text('${all.length}', style: VcType.small.on(Vc.text3)),
                  const Spacer(),
                  SizedBox(width: 220, child: VcField(hint: 'Kod, ünvan və ya siqnal', icon: VcIcons.search, onChanged: (v) => setState(() => _q = v.trim()))),
                  const SizedBox(width: 8),
                  VcButton('CSV', icon: VcIcons.export, tooltip: 'Elektrik üçün cədvəl: Excel-də açılır', onPressed: all.isEmpty ? null : () => _export(p, all)),
                ],
              ),
              Expanded(
                child: rows.isEmpty
                    ? VcEmpty(title: all.isEmpty ? 'Siqnal yoxdur' : 'Heç nə tapılmadı', text: all.isEmpty ? 'Plana klapan, nasos və ya ötürücü əlavə edəndə ünvanlar burada görünür.' : 'Axtarışı dəyişin.')
                    : VcTable<_Signal>(
                        rows: rows,
                        rowKey: (x) => '${x.tag}/${x.signal}',
                        minWidth: 760,
                        columns: [
                          VcColumn('Ünvan', width: 100, sortKey: (x) => '${x.area}${x.address.toString().padLeft(6, '0')}', (x) => Text(Fmt.io(x.area, x.address), style: VcType.mono.copyWith(fontSize: 13).on(x.address == Fmt.notWired ? Vc.text3 : Vc.brass))),
                          VcColumn('Avadanlıq', width: 110, sortKey: (x) => x.tag, (x) => Text(x.tag, style: VcType.tag)),
                          VcColumn('Siqnal', width: 180, sortKey: (x) => x.signal, (x) => Text(x.signal, style: VcType.small.on(Vc.text))),
                          VcColumn('Qeyd', flex: 1, (x) => Text(x.address == Fmt.notWired ? 'Qoşulmayıb' : x.detail, style: VcType.small.on(Vc.text3))),
                        ],
                      ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _Signal {
  const _Signal(this.tag, this.signal, this.area, this.address, this.detail, {this.title = ''});
  final String tag, signal, area, detail, title;
  final int address;
}
