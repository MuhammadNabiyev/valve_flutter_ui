import 'package:axin/axin.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:vc_ui/vc_ui.dart';
import '../../core/api.dart';
import '../../core/models.dart';
import '../../core/plant_controller.dart';
import '../../shell/shell.dart';
import 'alarms_tab.dart';
import 'devices_tab.dart';
import 'editor.dart';
import 'history_tab.dart';
import 'inspector.dart';
import 'plant_dialog.dart';
import 'plc_tab.dart';
import 'stage.dart';

enum PlantTab { plan, devices, alarms, history, plc }

class PlantPage extends StatefulWidget {
  const PlantPage({super.key, this.startEditing = false, this.tab = PlantTab.plan});
  final bool startEditing;
  final PlantTab tab;
  @override
  State<PlantPage> createState() => _PlantPageState();
}

class _PlantPageState extends State<PlantPage> {
  final _stage = GlobalKey<PlantStageState>();
  late PlantTab _tab = widget.tab;
  StageView? _view;
  String? _historyOf;
  bool _started = false;

  void _show(String nodeId) {
    setState(() => _tab = PlantTab.plan);
    WidgetsBinding.instance.addPostFrameCallback((_) => _stage.currentState?.focus(nodeId));
  }

  void _history(String nodeId) => setState(() {
        _historyOf = nodeId;
        _tab = PlantTab.history;
      });

  Future<void> _leaveEditor(PlantController p) async {
    if (p.ax.isDirty) {
      final ok = await vcConfirm(context, title: 'Dəyişikliklər saxlanılmayıb', consequence: 'Redaktədən çıxsanız, son saxlamadan sonra etdiyiniz dəyişikliklər itəcək.', action: 'Saxlamadan çıx', danger: true);
      if (!ok) return;
    }
    p.stopEditing();
  }

  Future<void> _stopAll(PlantController p) async {
    final ok = await vcConfirm(
      context,
      title: 'Bütün hərəkət dayandırılsın?',
      consequence: 'Hərəkətdə olan bütün klapanlar olduğu yerdə, işləyən bütün nasoslar dayanacaq. Bu, sahədəki qəza stopunu əvəz etmir.',
      action: 'Hamısını dayandır',
      danger: true,
      icon: VcIcons.stop,
    );
    if (ok) await p.systemCommand('stopAll', 'Hamısı dayandırıldı');
  }

  Future<void> _closeAll(PlantController p) async {
    final n = p.devices.where((d) => d.kind == AxKind.valve).length;
    final ok = await vcConfirm(context, title: 'Bütün klapanlar bağlansın?', consequence: '$n klapanın hamısına bağlanma əmri gedəcək. Nasos işləyirsə, PLC onu əvvəlcə dayandırır.', action: 'Hamısını bağla', danger: true);
    if (ok) await p.systemCommand('closeAll', 'Bağlanma əmri göndərildi');
  }

  Future<void> _delete(PlantController p) async {
    final nav = Nav.of(context);
    final name = p.details!.card.name;
    final ok = await vcConfirm(context, title: '"$name" silinsin?', consequence: 'Plan, tarixçə və həyəcanlar birdəfəlik silinir. PLC-dəki proqram toxunulmaz qalır.', action: 'Zavodu sil', danger: true, icon: VcIcons.delete);
    if (!ok) return;
    try {
      await p.api.delete('/plants/${p.plantId}');
      VcToasts.show('"$name" silindi');
      nav.go(const OverviewPlace());
      await p.hub.reload();
    } on ApiException catch (e) {
      VcToasts.error(e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.watch<PlantController>();
    final d = p.details;
    if (d == null) {
      return p.error == null
          ? const Column(children: [VcToolbar(children: []), Expanded(child: SizedBox())])
          : VcEmpty(title: 'Zavod açılmadı', text: p.error!.message, action: VcButton('Yenidən cəhd et', icon: VcIcons.refresh, onPressed: p.load));
    }
    if (widget.startEditing && !_started) {
      _started = true;
      WidgetsBinding.instance.addPostFrameCallback((_) => p.startEditing());
    }
    final session = p.hub.session;
    final view = _view ??= StageView.values.asNameMap()[session.rememberedView('view.${p.plantId}')] ?? StageView.solid;
    void look(StageView v) {
      session.rememberView('view.${p.plantId}', v.name);
      setState(() => _view = v);
    }

    // Redaktə dəqiq çertyojda aparılır: 3D ondan özü qurulur.
    final editView = view == StageView.solid ? (d.card.onMap ? StageView.map : StageView.plan) : view;
    final viewSwitch = VcSegmented<StageView>(
      value: p.editing ? editView : view,
      onChanged: look,
      segments: [for (final v in StageView.values) if (!p.editing || v != StageView.solid) VcSegment(v, v.label, icon: v.icon)],
    );

    if (p.editing) {
      return CallbackShortcuts(
        bindings: {const SingleActivator(LogicalKeyboardKey.keyS, control: true): p.save},
        child: EditorView(
          viewSwitch: viewSwitch,
          stage: PlantStage(key: _stage, view: editView),
          onClose: () => _leaveEditor(p),
        ),
      );
    }

    final unacked = p.openAlarms.where((a) => a.ackedAt == null).length;
    return Column(
      children: [
        VcToolbar(
          height: 58,
          children: [
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(d.card.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: VcType.strong.copyWith(fontSize: 15, height: 1.3)),
                  _PlcLine(plc: p.plc, connected: p.hub.connected, onTap: () => setState(() => _tab = PlantTab.plc)),
                ],
              ),
            ),
            const SizedBox(width: 16),
            VcSegmented<PlantTab>(
              value: _tab,
              onChanged: (t) => setState(() => _tab = t),
              segments: [
                const VcSegment(PlantTab.plan, 'Plan'),
                const VcSegment(PlantTab.devices, 'Avadanlıq'),
                VcSegment(PlantTab.alarms, 'Həyəcanlar', count: unacked == 0 ? null : unacked),
                const VcSegment(PlantTab.history, 'Tarixçə'),
                const VcSegment(PlantTab.plc, 'PLC'),
              ],
            ),
            const SizedBox(width: 16),
            if (p.role.canOperate) ...[
              VcButton('Hamısını dayandır', icon: VcIcons.stop, kind: VcButtonKind.danger, onPressed: p.plc.online && p.hub.connected ? () => _stopAll(p) : null),
              const SizedBox(width: 8),
              VcButton('Redaktə', icon: VcIcons.edit, onPressed: p.startEditing),
              const SizedBox(width: 4),
              VcMenu(
                minWidth: 240,
                items: [
                  VcMenuItem('Bütün klapanları bağla', icon: VcIcons.lock, p.plc.online ? () => _closeAll(p) : null),
                  VcMenuItem('Bütün nasazlıqları sıfırla', icon: VcIcons.reset, p.plc.online ? () => p.systemCommand('resetAll', 'Nasazlıqlar sıfırlandı') : null),
                  null,
                  VcMenuItem('Zavodun məlumatı', icon: VcIcons.pin, () => showVcDialog<void>(context, (_) => PlantInfoDialog(plant: p))),
                  if (p.role.isAdmin) VcMenuItem('Zavodu sil', icon: VcIcons.delete, danger: true, () => _delete(p)),
                ],
                builder: (context, toggle, open) => VcIconButton(VcIcons.more, tooltip: 'Digər əməliyyatlar', selected: open, onPressed: toggle),
              ),
            ],
          ],
        ),
        ..._notices(p),
        Expanded(
          child: switch (_tab) {
            PlantTab.plan => Row(
                children: [
                  Expanded(
                    child: Column(
                      children: [
                        Expanded(
                          child: Stack(children: [
                            Positioned.fill(child: PlantStage(key: _stage, view: view, onView: look)),
                            Positioned(left: 16, top: 16, child: viewSwitch),
                          ]),
                        ),
                        if (!p.isDrawing) _StateStrip(plant: p),
                      ],
                    ),
                  ),
                  Inspector(onFocus: _show, onHistory: _history, onAlarms: () => setState(() => _tab = PlantTab.alarms)),
                ],
              ),
            PlantTab.devices => DevicesTab(onShow: _show, onHistory: _history),
            PlantTab.alarms => AlarmsTab(onShow: _show),
            PlantTab.history => HistoryTab(key: ValueKey(_historyOf), initial: _historyOf),
            PlantTab.plc => const PlcTab(),
          },
        ),
      ],
    );
  }

  List<Widget> _notices(PlantController p) => [
        if (!p.hub.connected)
          const VcNotice(flush: true, tone: VcTone.bad, icon: VcIcons.offline, text: 'Serverlə əlaqə kəsilib. Ekrandakı vəziyyət köhnə ola bilər, əmr göndərmək olmur.')
        else if (p.plc.estop)
          const VcNotice(flush: true, tone: VcTone.bad, text: 'Qəza stopu basılıb. Bütün hərəkət dayandırılıb, düymə açılana qədər əmr qəbul olunmur.')
        else if (p.plc.state == PlcState.offline)
          VcNotice(flush: true, tone: VcTone.bad, icon: VcIcons.offline, text: p.plc.text, actions: [if (p.role.isAdmin) VcButton('PLC ayarları', height: 28, onPressed: () => setState(() => _tab = PlantTab.plc))])
        else if (p.plc.state == PlcState.none || p.plc.state == PlcState.disabled)
          if (p.devices.isNotEmpty)
            VcNotice(
              flush: true,
              tone: VcTone.info,
              text: p.plc.state == PlcState.none ? 'PLC hələ qoşulmayıb, plan yalnız çertyoj kimi görünür.' : 'PLC əlaqəsi söndürülüb.',
              actions: [if (p.role.isAdmin) VcButton('PLC-ni qoş', icon: VcIcons.plc, height: 28, onPressed: () => setState(() => _tab = PlantTab.plc))],
            )
          else
            const SizedBox()
        else if (p.status?.unpublished ?? false)
          VcNotice(
            flush: true,
            tone: VcTone.warning,
            text: p.details!.plc.revision == 0 ? 'PLC qoşulub, amma avadanlıq siyahısı hələ göndərilməyib.' : 'Plan dəyişib, amma PLC hələ köhnə siyahı ilə işləyir.',
            actions: [if (p.role.isAdmin) VcButton('PLC-yə göndər', icon: VcIcons.send, height: 28, onPressed: () => publishWithConfirm(context, p)) else Text('Göndərmək üçün adminə müraciət edin.', style: VcType.meta)],
          ),
      ];
}

/// Zavodun adının altında PLC-nin vəziyyəti. Klik PLC səhifəsini açır.
class _PlcLine extends StatelessWidget {
  const _PlcLine({required this.plc, required this.connected, required this.onTap});
  final PlcInfo plc;
  final bool connected;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final color = !connected
        ? Vc.offline
        : switch (plc.state) { PlcState.online => plc.estop ? Vc.fault : Vc.open, PlcState.offline => Vc.fault, PlcState.mismatch => Vc.warning, _ => Vc.offline };
    return Tooltip(
      message: plc.text,
      child: VcLink(plc.online && plc.estop ? 'Qəza stopu basılıb' : plc.label, icon: plc.online ? (plc.estop ? VcIcons.fault : VcIcons.online) : VcIcons.offline, color: color, onTap: onTap),
    );
  }
}

/// Vəziyyətlərin sayı. Klik həmin avadanlıqları planda seçir.
class _StateStrip extends StatelessWidget {
  const _StateStrip({required this.plant});
  final PlantController plant;

  @override
  Widget build(BuildContext context) {
    final groups = <String, (VcState, List<String>)>{};
    void add(String name, VcState mark, AxNode n) => (groups[name] ??= (mark, [])).$2.add(n.id);
    for (final n in plant.devices) {
      final s = plant.stateOf(n);
      switch (s) {
        case VcState.open || VcState.partial:
          add('Açıq', VcState.open, n);
        case VcState.closed:
          add('Bağlı', s, n);
        case VcState.opening || VcState.closing || VcState.starting || VcState.stopping:
          add('Hərəkətdə', VcState.opening, n);
        case VcState.running:
          add('İşləyən nasos', s, n);
        case VcState.stopped:
          add('Dayanan nasos', s, n);
        case VcState.fault:
          add('Nasazlıq', s, n);
        case VcState.warning:
          add('Hədd keçilib', s, n);
        case VcState.offline || VcState.unknown:
          add(plant.plc.online && (plant.live[n.id]?.unpublished ?? false) ? 'PLC siyahısında yoxdur' : 'Əlaqə yoxdur', VcState.offline, n);
        case VcState.normal:
          break;
      }
    }
    const order = ['Nasazlıq', 'Hədd keçilib', 'Hərəkətdə', 'Açıq', 'Bağlı', 'İşləyən nasos', 'Dayanan nasos', 'PLC siyahısında yoxdur', 'Əlaqə yoxdur'];
    if (groups.isEmpty) return const SizedBox();
    return Container(
      height: 38,
      decoration: const BoxDecoration(color: Vc.surface1, border: Border(top: BorderSide(color: Vc.hairline))),
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 8),
        children: [
          for (final k in order)
            if (groups[k] case (final mark, final ids))
              Tooltip(
                message: 'Planda seç',
                child: VcRow(
                  rule: false,
                  height: 37,
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  onTap: () => plant.ax.select(ids),
                  semanticLabel: '$k: ${ids.length}',
                  child: Row(children: [VcStateMark(mark, size: 12), const SizedBox(width: 7), Text(k, style: VcType.small), const SizedBox(width: 6), Text('${ids.length}', style: VcType.label.weight(600))]),
                ),
              ),
        ],
      ),
    );
  }
}
