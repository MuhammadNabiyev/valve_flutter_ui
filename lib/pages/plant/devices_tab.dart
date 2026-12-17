import 'package:axin/axin.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:vc_ui/vc_ui.dart';
import '../../core/format.dart';
import '../../core/plant_controller.dart';
import 'inspector.dart';

/// Bütün avadanlıq bir cədvəldə: axtarış, növ, vəziyyətə görə sıralama, sətirdən birbaşa idarə.
class DevicesTab extends StatefulWidget {
  const DevicesTab({super.key, required this.onShow, required this.onHistory});
  final void Function(String) onShow, onHistory;
  @override
  State<DevicesTab> createState() => _DevicesTabState();
}

class _DevicesTabState extends State<DevicesTab> {
  AxKind? _kind;
  String _q = '';

  @override
  Widget build(BuildContext context) {
    final p = context.watch<PlantController>();
    final all = p.devices;
    int count(AxKind k) => all.where((n) => n.kind == k).length;
    final q = _q.toLowerCase();
    final rows = [
      for (final n in all)
        if ((_kind == null || n.kind == _kind) && (q.isEmpty || '${n.tag} ${n.title}'.toLowerCase().contains(q))) n,
    ];
    return Row(
      children: [
        Expanded(
          child: Column(
            children: [
              VcToolbar(
                height: 50,
                color: Vc.canvas,
                children: [
                  Flexible(
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: VcSegmented<AxKind?>(
                        value: _kind,
                        onChanged: (v) => setState(() => _kind = v),
                        segments: [
                          VcSegment(null, 'Hamısı', count: all.length),
                          VcSegment(AxKind.valve, 'Klapan', count: count(AxKind.valve)),
                          VcSegment(AxKind.pump, 'Nasos', count: count(AxKind.pump)),
                          VcSegment(AxKind.sensor, 'Ötürücü', count: count(AxKind.sensor)),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  SizedBox(width: 220, child: VcField(hint: 'Kod və ya ad', icon: VcIcons.search, onChanged: (v) => setState(() => _q = v.trim()))),
                ],
              ),
              Expanded(
                child: rows.isEmpty
                    ? VcEmpty(title: all.isEmpty ? 'Avadanlıq yoxdur' : 'Heç nə tapılmadı', text: all.isEmpty ? 'Planı redaktə edib klapan, nasos və ötürücü əlavə edin.' : 'Axtarışı və ya filtri dəyişin.')
                    : ListenableBuilder(
                        listenable: p.ax,
                        builder: (context, _) => VcTable<AxNode>(
                          rows: rows,
                          rowKey: (n) => n.id,
                          rowHeight: 40,
                          minWidth: 760,
                          isSelected: (n) => p.ax.selection.contains(n.id),
                          onTap: (n) => p.ax.select([n.id]),
                          accent: (n) => p.stateOf(n) == VcState.fault ? Vc.fault : null,
                          columns: [
                            VcColumn('Kod', width: 134, sortKey: (n) => n.tag, (n) => Row(children: [
                                  SizedBox(width: 40, child: AxSymbol(kind: n.kind, props: n.props, live: p.axLive(n.id), size: 28)),
                                  Flexible(child: Text(n.tag, style: VcType.tag, overflow: TextOverflow.ellipsis)),
                                ])),
                            VcColumn('Ad', flex: 1, sortKey: (n) => n.title.toLowerCase(), (n) => Text(n.title)),
                            VcColumn('Vəziyyət', width: 150, sortKey: (n) => '${p.stateOf(n).urgency}${p.stateOf(n).text}', (n) => VcStateLabel(p.stateOf(n))),
                            VcColumn('Dəyər', width: 120, alignRight: true, sortKey: (n) => _number(p.axLive(n.id), n.kind), (n) => Text(deviceValue(n, p.axLive(n.id)) ?? '—', style: VcType.label)),
                            VcColumn('Son əmr', width: 190, sortKey: (n) => -(p.lastCommand(n.id)?.createdAt.millisecondsSinceEpoch ?? 0), (n) {
                              final c = p.lastCommand(n.id);
                              return Text(c == null ? '—' : '${c.text}, ${Fmt.stamp(c.createdAt)}');
                            }),
                            VcColumn('', width: 84, (n) => Row(children: [
                                  VcIconButton(VcIcons.pin, tooltip: 'Planda göstər', size: 30, iconSize: 16, onPressed: () => widget.onShow(n.id)),
                                  VcIconButton(VcIcons.history, tooltip: 'Tarixçə', size: 30, iconSize: 16, onPressed: () => widget.onHistory(n.id)),
                                ])),
                          ],
                        ),
                      ),
              ),
            ],
          ),
        ),
        Inspector(onFocus: (id) => p.ax.select([id]), onHistory: widget.onHistory, onAlarms: () {}),
      ],
    );
  }

  static num _number(AxLive? l, AxKind k) => l == null || !l.online ? -1 : (k == AxKind.valve ? l.position : (k == AxKind.pump ? l.speed : l.value)) ?? -1;
}
