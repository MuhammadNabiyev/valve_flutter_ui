import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:vc_ui/vc_ui.dart';
import '../../core/api.dart';
import '../../core/format.dart';
import '../../core/models.dart';
import '../../core/plant_controller.dart';

/// Açıq həyəcanlar (aktiv və ya təsdiqlənməmiş) və hamısının arxivi.
class AlarmsTab extends StatefulWidget {
  const AlarmsTab({super.key, required this.onShow});
  final void Function(String nodeId) onShow;
  @override
  State<AlarmsTab> createState() => _AlarmsTabState();
}

class _AlarmsTabState extends State<AlarmsTab> {
  bool _archive = false;
  List<Alarm>? _all;
  ApiException? _error;
  List<Alarm>? _seen;

  Future<void> _load() async {
    final p = context.read<PlantController>();
    try {
      final j = await p.api.get('/plants/${p.plantId}/alarms');
      if (!mounted) return;
      setState(() {
        _all = [for (final a in j['alarms'] as List) Alarm.fromJson(a as Json)];
        _error = null;
      });
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.watch<PlantController>();
    if (_archive && !identical(_seen, p.openAlarms)) {
      _seen = p.openAlarms;
      unawaited(Future.microtask(_load));
    }
    final rows = _archive ? _all : p.openAlarms;
    final unacked = p.openAlarms.where((a) => a.ackedAt == null).length;
    return Column(
      children: [
        VcToolbar(
          height: 50,
          color: Vc.canvas,
          children: [
            VcSegmented<bool>(
              value: _archive,
              onChanged: (v) => setState(() {
                _archive = v;
                _seen = null;
              }),
              segments: [VcSegment(false, 'Açıq', count: p.openAlarms.length), const VcSegment(true, 'Arxiv')],
            ),
            const Spacer(),
            if (p.role.canOperate) VcButton('Hamısını təsdiqlə', icon: VcIcons.check, onPressed: unacked == 0 ? null : p.acknowledge),
          ],
        ),
        Expanded(
          child: _archive && _error != null && rows == null
              ? VcEmpty(title: 'Arxiv yüklənmədi', text: _error!.message, action: VcButton('Yenidən cəhd et', icon: VcIcons.refresh, onPressed: _load))
              : rows == null
                  ? const VcSkeleton()
                  : rows.isEmpty
                      ? VcEmpty(title: _archive ? 'Həyəcan olmayıb' : 'Açıq həyəcan yoxdur', text: _archive ? 'Nasazlıq və hədd aşmaları burada saxlanılır.' : 'Yeni nasazlıq yarananda dərhal burada görünəcək.')
                      : VcTable<Alarm>(
                          rows: rows,
                          rowKey: (a) => a.id,
                          rowHeight: 44,
                          minWidth: 900,
                          onTap: (a) => a.nodeId == null ? null : widget.onShow(a.nodeId!),
                          accent: (a) => a.active && a.ackedAt == null ? (a.isFault ? Vc.fault : Vc.warning) : null,
                          columns: [
                            VcColumn('Vaxt', width: 150, sortKey: (a) => -a.raisedAt.millisecondsSinceEpoch, (a) => Text(Fmt.stamp(a.raisedAt, seconds: true))),
                            VcColumn('Avadanlıq', width: 110, sortKey: (a) => a.tag, (a) => Text(a.tag, style: VcType.tag)),
                            VcColumn('Səbəb', flex: 1, (a) => Row(children: [
                                  VcStateMark(!a.active ? VcState.closed : (a.isFault ? VcState.fault : VcState.warning)),
                                  const SizedBox(width: 10),
                                  Expanded(child: Tooltip(message: a.message, child: Text(a.message, maxLines: 1, overflow: TextOverflow.ellipsis, style: VcType.small.on(a.active ? Vc.text : Vc.text2)))),
                                ])),
                            VcColumn('Davam edib', width: 140, sortKey: (a) => (a.clearedAt ?? DateTime.now()).difference(a.raisedAt).inSeconds, (a) => a.active
                                ? Text('Davam edir', style: VcType.small.on(a.isFault ? Vc.fault : Vc.warning))
                                : Text(Fmt.duration(a.clearedAt!.difference(a.raisedAt)))),
                            VcColumn('Təsdiq', width: 190, (a) => a.ackedAt != null
                                ? Text('${a.ackedBy}, ${Fmt.stamp(a.ackedAt)}')
                                : p.role.canOperate
                                    ? VcButton('Təsdiqlə', height: 28, onPressed: () => p.acknowledge([a.id]))
                                    : Text('Gözləyir', style: VcType.small.on(Vc.text3))),
                          ],
                        ),
        ),
      ],
    );
  }
}
