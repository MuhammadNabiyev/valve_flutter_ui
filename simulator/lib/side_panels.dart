import 'package:axin/axin.dart';
import 'package:flutter/material.dart';
import 'package:plc_core/plc_core.dart';
import 'package:vc_ui/vc_ui.dart';
import 'bench.dart';
import 'field_view.dart';

String clockMs(DateTime t) => '${'${t.hour}'.padLeft(2, '0')}:${'${t.minute}'.padLeft(2, '0')}:${'${t.second}'.padLeft(2, '0')}.${'${t.millisecond}'.padLeft(3, '0')}';

/// Səbəb və nəticə bir sırada: serverdən əmr gəlir, PLC çıxışı yandırır, sahədən siqnal qayıdır.
class SignalLog extends StatefulWidget {
  const SignalLog({super.key, required this.bench, required this.width});
  final Bench bench;
  final double width;
  @override
  State<SignalLog> createState() => _SignalLogState();
}

class _SignalLogState extends State<SignalLog> {
  bool _only = true;

  @override
  Widget build(BuildContext context) {
    final b = widget.bench, sel = b.selected;
    final filtered = _only && sel != null;
    final rows = filtered ? [for (final e in b.events) if (identical(e.device, sel) || e.kind == EventKind.command && e.device == null) e] : b.events;
    return Container(
      width: widget.width,
      decoration: const BoxDecoration(color: Vc.surface1, border: Border(right: BorderSide(color: Vc.hairline))),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            height: 50,
            padding: const EdgeInsets.only(left: 16, right: 8),
            decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: Vc.hairline))),
            child: Row(children: [
              Expanded(child: Text('Siqnal ardıcıllığı', style: VcType.strong)),
              if (sel != null) VcButton(_only ? 'Yalnız ${sel.tag}' : 'Hamısı', kind: VcButtonKind.quiet, height: 28, tooltip: _only ? 'Bütün avadanlıqları göstər' : 'Yalnız seçilmiş avadanlığı göstər', onPressed: () => setState(() => _only = !_only)),
            ]),
          ),
          Expanded(
            child: rows.isEmpty
                ? Padding(
                    padding: const EdgeInsets.all(16),
                    child: Text('Proqramdan əmr verin. Burada addım-addım görünəcək: hansı əmr gəldi, PLC hansı çıxışı yandırdı, sahədən hansı siqnal qayıtdı.', style: VcType.small.on(Vc.text3)),
                  )
                : ListView.builder(itemCount: rows.length, itemExtent: 30, itemBuilder: (_, i) => _row(b, rows[i], filtered)),
          ),
          Container(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 10),
            decoration: const BoxDecoration(border: Border(top: BorderSide(color: Vc.hairline))),
            child: Text('I: PLC-yə gəlir.  Q: PLC verir.', style: VcType.meta, maxLines: 1, overflow: TextOverflow.ellipsis),
          ),
        ],
      ),
    );
  }

  Widget _row(Bench b, BenchEvent e, bool filtered) {
    final scaler = MediaQuery.textScalerOf(context);
    final command = e.kind == EventKind.command, link = e.kind == EventKind.link;
    return VcRow(
      rule: false,
      height: 30,
      onTap: e.device == null ? null : () => b.select(e.device),
      child: Container(
        decoration: command ? const BoxDecoration(border: Border(top: BorderSide(color: Vc.hairline))) : null,
        alignment: Alignment.center,
        child: Row(children: [
          SizedBox(width: scaler.scale(88), child: Text(clockMs(e.at), maxLines: 1, softWrap: false, style: VcType.mono.copyWith(fontSize: 11).on(Vc.text3))),
          if (command || link)
            SizedBox(width: 18 + scaler.scale(38), child: Align(alignment: Alignment.centerLeft, child: Icon(command ? VcIcons.right : (e.on ? VcIcons.online : VcIcons.offline), size: 15, color: command ? Vc.brass : (e.on ? Vc.open : Vc.fault))))
          else ...[
            SignalLamp(e.on),
            const SizedBox(width: 6),
            SizedBox(width: scaler.scale(38), child: Text(e.address, maxLines: 1, softWrap: false, style: VcType.mono.copyWith(fontSize: 11.5).on(e.kind == EventKind.output ? Vc.brass : Vc.text2))),
          ],
          Expanded(
            child: Text.rich(
              TextSpan(children: [if (e.tag.isNotEmpty && !filtered) TextSpan(text: '${e.tag}  ', style: VcType.tag.copyWith(fontSize: 12)), TextSpan(text: e.text)]),
              style: VcType.small.on(command || link ? Vc.text : Vc.text2).weight(command ? 500 : 400),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ]),
      ),
    );
  }
}

/// Seçilmiş avadanlıq: böyük görünüş, sahədəki açar, qəsdən yaradılan nasazlıqlar, naqillər.
class DevicePanel extends StatelessWidget {
  const DevicePanel({super.key, required this.bench});
  final Bench bench;

  @override
  Widget build(BuildContext context) {
    final d = bench.selected;
    return Container(
      width: 344,
      decoration: const BoxDecoration(color: Vc.surface1, border: Border(left: BorderSide(color: Vc.hairline))),
      child: d == null ? _Connection(bench: bench) : _device(context, d),
    );
  }

  Widget _device(BuildContext context, FieldDevice d) {
    final l = bench.live(d), s = bench.stateOf(d), p = bench.plcView(d);
    final channels = [for (final m in bench.sim.rack) for (final c in m.channels) if (identical(c.device, d)) c];
    final fault = switch (d) { FieldValve() => PlcView.valveFaults[p.fault], FieldPump() => PlcView.pumpFaults[p.fault], FieldSensor() => p.fault != 0 ? 'siqnal yoxdur, naqil qırılıb' : null };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          height: 50,
          padding: const EdgeInsets.only(left: 16, right: 8),
          decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: Vc.hairline))),
          child: Row(children: [
            Expanded(child: Text(d.tag, style: VcType.title)),
            VcIconButton(VcIcons.close, tooltip: 'Seçimi ləğv et', onPressed: () => bench.select(null)),
          ]),
        ),
        Expanded(
          child: ListView(
            padding: EdgeInsets.zero,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
                child: Column(children: [
                  if (d is FieldValve) AxFieldValve(live: l, style: d.modulating ? AxValveStyle.gate : AxValveStyle.ball, size: _picture(context)),
                  if (d is FieldPump) AxFieldPump(live: l, size: _picture(context)),
                  const SizedBox(height: 4),
                  Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                    Expanded(child: VcStateLabel(s, style: VcType.strong)),
                    Text(switch (d) { FieldValve() => '${(d.position * 100).round()}%', FieldPump() => '${(d.speed * 100).round()}%', FieldSensor() => d.wireBroken ? '—' : l.valueText! }, style: VcType.hero),
                  ]),
                  if (d is FieldSensor) VcSetpoint(actual: d.wireBroken ? null : d.shown, target: d.level, color: Vc.text2, onChanged: d.wireBroken ? null : (v) => bench.edit(() => d.level = v)),
                ]),
              ),
              if (fault != null) Padding(padding: const EdgeInsets.fromLTRB(16, 0, 16, 14), child: VcNotice(tone: VcTone.bad, text: 'PLC deyir: $fault. Səbəbi düzəldib proqramdan "Nasazlığı sıfırla" göndərin.')),
              if (d is FieldValve || d is FieldPump) _switch(d),
              _faults(d),
              VcSection(title: 'Naqillər', gap: 9, children: [for (final c in channels) _wire(c)]),
            ],
          ),
        ),
      ],
    );
  }

  Widget _switch(FieldDevice d) {
    final remote = d is FieldValve ? d.remote : (d as FieldPump).remote;
    void set(bool v) => bench.edit(() {
          if (d is FieldValve) {
            d.remote = v;
            d.localOpen = d.localClose = false;
          } else if (d is FieldPump) {
            d.remote = v;
            d.localRun = false;
          }
        });
    return VcSection(
      title: 'Sahədəki seçici açar',
      gap: 10,
      children: [
        VcSegmented<bool>(expand: true, value: remote, onChanged: set, segments: const [VcSegment(true, 'Uzaqdan'), VcSegment(false, 'Yerli')]),
        if (!remote && d is FieldValve)
          Row(children: [
            Expanded(child: VcButton('Aç', icon: VcIcons.up, color: Vc.open, expand: true, onPressed: () => bench.edit(() => (d..localClose = false).localOpen = true))),
            const SizedBox(width: 6),
            Expanded(child: VcButton('Saxla', icon: VcIcons.halt, expand: true, onPressed: d.localOpen || d.localClose ? () => bench.edit(() => d.localOpen = d.localClose = false) : null)),
            const SizedBox(width: 6),
            Expanded(child: VcButton('Bağla', icon: VcIcons.down, expand: true, onPressed: () => bench.edit(() => (d..localOpen = false).localClose = true))),
          ]),
        if (!remote && d is FieldPump)
          VcButton(d.localRun ? 'Dayandır' : 'İşə sal', icon: d.localRun ? VcIcons.halt : VcIcons.play, expand: true, onPressed: () => bench.edit(() => d.localRun = !d.localRun)),
      ],
    );
  }

  Widget _faults(FieldDevice d) {
    Widget sw(String label, String helper, bool value, void Function(bool) set) => VcSwitch(label: label, helper: helper, value: value, onChanged: (v) => bench.edit(() => set(v)));
    return VcSection(
      title: 'Nasazlıq yarat',
      gap: 12,
      trailing: d.hasInjectedFault ? VcLink('Hamısını düzəlt', onTap: () => bench.edit(d.clearFaults)) : null,
      children: switch (d) {
        FieldValve() => [
            sw('Mexanizm ilişib', 'Mühərrik var, klapan tərpənmir', d.jammed, (v) => d.jammed = v),
            sw('Mühərrik mühafizəsi atıb', 'İstilik relesi işləyib', d.motorTripped, (v) => d.motorTripped = v),
            sw('Açıq son açarı işləmir', 'Klapan açılır, siqnal gəlmir', d.openSwitchDead, (v) => d.openSwitchDead = v),
            sw('Bağlı son açarı işləmir', 'Klapan bağlanır, siqnal gəlmir', d.closedSwitchDead, (v) => d.closedSwitchDead = v),
            if (d.modulating) sw('Mövqe naqili qırılıb', '4–20 mA xətti açıqdır', d.positionWireBroken, (v) => d.positionWireBroken = v),
          ],
        FieldPump() => [
            sw('Mühərrik mühafizəsi atıb', 'İstilik relesi işləyib', d.motorTripped, (v) => d.motorTripped = v),
            sw('Kontaktor çəkmir', 'Çıxış var, nasos işə düşmür', d.contactorDead, (v) => d.contactorDead = v),
          ],
        FieldSensor() => [sw('Naqil qırılıb', '4–20 mA xətti açıqdır', d.wireBroken, (v) => d.wireBroken = v)],
      },
    );
  }

  Widget _wire(Channel c) {
    final analog = c.address.contains('W');
    final v = analog ? bench.analog(c) : null;
    final output = c.address.startsWith('Q');
    return Row(children: [
      SizedBox(width: 58, child: Text(c.address, style: VcType.mono.on(output ? Vc.brass : Vc.text2))),
      Expanded(child: Text(c.signal, style: VcType.small)),
      if (analog)
        Text(v == null ? 'qırılıb' : Bench.milliamps(v), style: VcType.mono.on(v == null ? Vc.fault : Vc.text))
      else ...[
        Text(bench.bit(c) ? '24 V' : '0 V', style: VcType.mono.on(bench.bit(c) ? Vc.text : Vc.text3)),
        const SizedBox(width: 10),
        SignalLamp(bench.bit(c)),
      ],
    ]);
  }
}

/// Heç nə seçilməyibsə: proqram bu PLC-ni necə tapır.
class _Connection extends StatefulWidget {
  const _Connection({required this.bench});
  final Bench bench;
  @override
  State<_Connection> createState() => _ConnectionState();
}

class _ConnectionState extends State<_Connection> {
  late double _port = widget.bench.port.toDouble();

  @override
  Widget build(BuildContext context) {
    final b = widget.bench, s = b.sim, plugged = s.modbus.isListening;
    final broken = [for (final d in s.field.all) if (d.hasInjectedFault) d];
    return ListView(
      padding: EdgeInsets.zero,
      children: [
        VcSection(
          first: true,
          title: 'Şəbəkə',
          gap: 14,
          children: [
            if (b.netError != null)
              VcNotice(tone: VcTone.bad, text: b.netError!)
            else
              VcNotice(
                tone: s.modbus.clientCount > 0 ? VcTone.good : VcTone.info,
                icon: s.modbus.clientCount > 0 ? VcIcons.online : VcIcons.network,
                text: !plugged ? 'Şəbəkə kabeli çıxarılıb.' : (s.modbus.clientCount > 0 ? 'ValveControl serveri qoşulub.' : 'Serverin qoşulması gözlənilir.'),
              ),
            VcSwitch(label: 'Şəbəkə kabeli', helper: 'Çıxarın: server itəndə PLC nə edir?', value: plugged, onChanged: (v) => v ? b.listen(b.port) : b.unplug()),
            Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Expanded(child: VcNumberField(label: 'Modbus TCP portu', value: _port, min: 1, max: 65535, onChanged: (v) => setState(() => _port = v ?? _port))),
              const SizedBox(width: 8),
              VcButton('Dəyiş', onPressed: _port.toInt() == b.port && b.netError == null ? null : () => b.listen(_port.toInt())),
            ]),
            const VcFact('Bu kompüterdən', '127.0.0.1', mono: true),
            for (final a in b.addresses) VcFact(a.$1, a.$2, mono: true),
          ],
        ),
        VcSection(
          title: 'CPU',
          gap: 12,
          children: [
            Text('Cərəyanı kəsib vermək kimidir: avadanlıq siyahısı yadda qalır, taymerlər və əmrlər sıfırlanır.', style: VcType.small),
            VcButton('Yenidən başlat', icon: VcIcons.refresh, expand: true, onPressed: () => b.edit(s.restart)),
          ],
        ),
        if (broken.isNotEmpty)
          VcSection(
            title: 'Yaradılmış nasazlıqlar',
            trailing: VcLink('Hamısını düzəlt', onTap: () => b.edit(() {
                  for (final d in broken) {
                    d.clearFaults();
                  }
                })),
            gap: 4,
            children: [for (final d in broken) VcRow(rule: false, height: 30, padding: EdgeInsets.zero, onTap: () => b.select(d), child: Row(children: [VcStateMark(b.stateOf(d), size: 13), const SizedBox(width: 8), Text(d.tag, style: VcType.tag)]))],
          ),
        VcSection(
          title: 'Klapanı seçin',
          children: [Text('Seçilmiş klapanın kanalları reykdə işarələnir. Yerli açarı, nasazlıqları və naqilləri burada idarə edirsiniz, "Proqram" bölməsində isə onun SCL kodu canlı dəyərlərlə görünür.', style: VcType.small)],
        ),
      ],
    );
  }
}

/// Alçaq pəncərədə şəkil kiçilir ki, açarlar və nasazlıqlar görünsün.
Size _picture(BuildContext context) {
  final h = (MediaQuery.sizeOf(context).height * .26).clamp(140.0, 248.0);
  return Size(h * 270 / 248, h);
}
