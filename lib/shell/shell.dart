import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:vc_ui/vc_ui.dart';
import '../core/hub.dart';
import '../core/models.dart';
import '../core/plant_controller.dart';
import '../core/session.dart';
import '../pages/events_page.dart';
import '../pages/login_page.dart';
import '../pages/new_plant_page.dart';
import '../pages/overview_page.dart';
import '../pages/plant/plant_page.dart';
import '../pages/users_page.dart';

/// Haradayıq. Zavodların özü naviqasiyadır, ona görə ayrıca "zavodlar" menyusu yoxdur.
sealed class Place {
  const Place();
}

class OverviewPlace extends Place {
  const OverviewPlace();
}

class NewPlantPlace extends Place {
  const NewPlantPlace();
}

class PlantPlace extends Place {
  const PlantPlace(this.id, {this.edit = false});
  final int id;
  final bool edit;
}

class UsersPlace extends Place {
  const UsersPlace();
}

class EventsPlace extends Place {
  const EventsPlace();
}

/// Səhifələrin bir-birinə keçməsi üçün.
class Nav extends InheritedWidget {
  const Nav({super.key, required this.go, required this.place, required super.child});
  final void Function(Place place) go;
  final Place place;
  static Nav of(BuildContext context) => context.getInheritedWidgetOfExactType<Nav>()!;
  @override
  bool updateShouldNotify(Nav old) => old.place != place;
}

class Shell extends StatefulWidget {
  const Shell({super.key, this.start = const OverviewPlace()});
  final Place start;
  @override
  State<Shell> createState() => ShellState();
}

class ShellState extends State<Shell> {
  late Place _place = widget.start;
  PlantController? _plant;
  Hub? _hub;
  late bool _landed = widget.start is! OverviewPlace;

  /// İstifadəçi seçməyibsə, panel dar pəncərədə özü yığılır.
  bool? _wide;

  @override
  void initState() {
    super.initState();
    final start = widget.start;
    if (start is PlantPlace) _plant = PlantController(context.read<Hub>(), start.id)..hub.watch(start.id);
    if (!_landed) {
      _hub = context.read<Hub>()..addListener(_land);
      _land();
    }
  }

  /// Girişdən sonra operator birbaşa zavoduna düşür: axırıncı baxdığı, ya da sistemdəki yeganə zavod.
  void _land() {
    final hub = _hub!;
    if (_landed || hub.loading) return;
    _landed = true;
    hub.removeListener(_land);
    final last = int.tryParse(context.read<Session>().rememberedView('last.plant') ?? '');
    final id = hub.plant(last ?? -1)?.id ?? (hub.plants.length == 1 ? hub.plants.single.id : null);
    // Hub çərçivənin ortasında xəbər verə bilər.
    if (id != null) WidgetsBinding.instance.addPostFrameCallback((_) => mounted && _place is OverviewPlace ? go(PlantPlace(id)) : null);
  }

  Future<void> go(Place place) async {
    final p = _plant;
    if (p != null && p.editing && p.ax.isDirty) {
      final leave = await vcConfirm(context, title: 'Plandakı dəyişikliklər saxlanılmayıb', consequence: 'Bu səhifədən çıxsanız, son saxlamadan sonra etdiyiniz dəyişikliklər itəcək.', action: 'Saxlamadan çıx', danger: true);
      if (!leave || !mounted) return;
    }
    _landed = true;
    final hub = context.read<Hub>();
    if (place is PlantPlace) context.read<Session>().rememberView('last.plant', '${place.id}');
    if (place is PlantPlace && place.id == p?.plantId) {
      setState(() => _place = place);
      return;
    }
    setState(() {
      _place = place;
      _plant = place is PlantPlace ? PlantController(hub, place.id) : null;
    });
    hub.watch(place is PlantPlace ? place.id : null);
    p?.dispose();
  }

  @override
  void dispose() {
    _hub?.removeListener(_land);
    _plant?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final hub = context.watch<Hub>();
    return Nav(
      go: go,
      place: _place,
      child: Scaffold(
        body: Column(
          children: [
            VcTitleBar(
              name: 'ValveControl',
              trailing: [
                if (hub.lostAt != null)
                  const Padding(padding: EdgeInsets.only(right: 12), child: _ServerLost())
                else if (hub.plants.fold(0, (n, p) => n + p.status.unacked) case final n when n > 0)
                  Padding(padding: const EdgeInsets.only(right: 12), child: VcBadge('$n təsdiqlənməmiş həyəcan', color: Vc.fault, icon: VcIcons.alarm)),
                const _UserMenu(),
              ],
            ),
            Expanded(
              child: LayoutBuilder(builder: (context, box) {
                final wide = _wide ?? box.maxWidth >= 1240;
                return Row(
                children: [
                  _Sidebar(wide: wide, place: _place, onToggle: () => setState(() => _wide = !wide)),
                  Expanded(
                    child: ClipRect(
                      child: switch (_place) {
                        OverviewPlace() => const OverviewPage(),
                        NewPlantPlace() => const NewPlantPage(),
                        UsersPlace() => const UsersPage(),
                        EventsPlace() => const EventsPage(),
                        PlantPlace(:final id, :final edit) => ChangeNotifierProvider.value(value: _plant!, child: PlantPage(key: ValueKey(id), startEditing: edit)),
                      },
                    ),
                  ),
                ],
              );
              }),
            ),
          ],
        ),
      ),
    );
  }
}

class _ServerLost extends StatelessWidget {
  const _ServerLost();
  @override
  Widget build(BuildContext context) => const VcBadge('Serverlə əlaqə kəsilib, yenidən qoşulur', color: Vc.fault, icon: VcIcons.offline);
}

class _UserMenu extends StatelessWidget {
  const _UserMenu();
  @override
  Widget build(BuildContext context) {
    final s = context.watch<Session>();
    final u = s.user;
    if (u == null) return const SizedBox();
    return VcMenu(
      items: [
        VcMenuItem('Şifrəni dəyiş', icon: VcIcons.key, () => showVcDialog<void>(context, (d) => VcDialog(title: 'Şifrəni dəyiş', width: 400, child: PasswordForm(action: 'Şifrəni dəyiş', onDone: () {
              Navigator.pop(d);
              VcToasts.show('Şifrə dəyişdirildi', tone: VcTone.good);
            })))),
        null,
        VcMenuItem('Hesabdan çıx', icon: VcIcons.signOut, s.signOut),
      ],
      builder: (context, toggle, open) => VcButton('${u.username} · ${u.role.label}', icon: VcIcons.user, kind: VcButtonKind.quiet, height: 28, onPressed: toggle),
    );
  }
}

class _Sidebar extends StatelessWidget {
  const _Sidebar({required this.wide, required this.place, required this.onToggle});
  final bool wide;
  final Place place;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final hub = context.watch<Hub>();
    final role = hub.session.role;
    final go = Nav.of(context).go;
    return AnimatedContainer(
      duration: Vc.panel,
      curve: Vc.ease,
      width: wide ? 240 : 52,
      clipBehavior: Clip.hardEdge,
      decoration: const BoxDecoration(color: Vc.surface1, border: Border(right: BorderSide(color: Vc.hairline))),
      child: OverflowBox(
        alignment: Alignment.centerLeft,
        minWidth: wide ? 239 : 51,
        maxWidth: wide ? 239 : 51,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _NavItem(icon: VcIcons.map, label: 'Bütün zavodlar', wide: wide, selected: place is OverviewPlace, onTap: () => go(const OverviewPlace())),
            const Divider(),
            Expanded(
              child: ListView(
                padding: EdgeInsets.zero,
                children: [
                  if (hub.loading && hub.plants.isEmpty) const VcSkeleton(rows: 4),
                  for (final p in hub.plants) _PlantItem(plant: p, wide: wide, connected: hub.connected, selected: place is PlantPlace && (place as PlantPlace).id == p.id, onTap: () => go(PlantPlace(p.id))),
                  if (role.canOperate) _NavItem(icon: VcIcons.add, label: 'Zavod əlavə et', wide: wide, selected: place is NewPlantPlace, quiet: true, onTap: () => go(const NewPlantPlace())),
                ],
              ),
            ),
            const Divider(),
            if (role.isAdmin) ...[
              _NavItem(icon: VcIcons.users, label: 'İstifadəçilər', wide: wide, selected: place is UsersPlace, onTap: () => go(const UsersPlace())),
              _NavItem(icon: VcIcons.journal, label: 'Jurnal', wide: wide, selected: place is EventsPlace, onTap: () => go(const EventsPlace())),
            ],
            _NavItem(icon: VcIcons.sidebar, label: 'Paneli yığ', wide: wide, selected: false, quiet: true, onTap: onToggle),
          ],
        ),
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  const _NavItem({required this.icon, required this.label, required this.wide, required this.selected, required this.onTap, this.quiet = false});
  final IconData icon;
  final String label;
  final bool wide, selected, quiet;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final row = VcRow(
      height: 40,
      rule: false,
      selected: selected,
      onTap: onTap,
      semanticLabel: label,
      child: Row(
        children: [
          Icon(icon, size: 18, color: selected ? Vc.brass : (quiet ? Vc.text3 : Vc.text2)),
          if (wide) ...[const SizedBox(width: 12), Expanded(child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: VcType.label.weight(selected ? 600 : 400).on(selected ? Vc.text : (quiet ? Vc.text3 : Vc.text2))))],
        ],
      ),
    );
    return wide ? row : Tooltip(message: label, child: row);
  }
}

class _PlantItem extends StatelessWidget {
  const _PlantItem({required this.plant, required this.wide, required this.selected, required this.onTap, required this.connected});
  final PlantCard plant;
  final bool wide, selected, connected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final s = plant.status;
    final state = plantState(plant, connected);
    final row = VcRow(
      height: 54,
      rule: false,
      selected: selected,
      onTap: onTap,
      semanticLabel: '${plant.name}, ${plantSummary(s, connected)}',
      child: Row(
        children: [
          SizedBox(width: 18, child: Center(child: VcStateMark(state, size: 14))),
          if (wide) ...[
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(plant.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: VcType.label.weight(selected ? 600 : 500)),
                  Text(plantSummary(s, connected), maxLines: 1, overflow: TextOverflow.ellipsis, style: VcType.meta.on(s.faults > 0 && connected ? Vc.fault : Vc.text3)),
                ],
              ),
            ),
          ],
        ],
      ),
    );
    return wide ? row : Tooltip(message: plant.name, child: row);
  }
}

/// Bir zavodun ümumi vəziyyəti, bir işarə ilə.
VcState plantState(PlantCard p, bool connected) {
  final s = p.status;
  if (!connected || s.plc.state == PlcState.offline) return VcState.offline;
  if (s.faults > 0) return VcState.fault;
  if (s.warnings > 0 || s.plc.state == PlcState.mismatch) return VcState.warning;
  return s.plc.online ? VcState.normal : VcState.unknown;
}

String plantSummary(PlantStatus s, bool connected) {
  if (!connected) return 'Serverlə əlaqə yoxdur';
  if (!s.plc.online) return s.plc.label;
  if (s.faults > 0) return '${s.faults} nasazlıq${s.warnings > 0 ? ', ${s.warnings} xəbərdarlıq' : ''}';
  if (s.warnings > 0) return '${s.warnings} xəbərdarlıq';
  return '${s.valves} klapan, ${s.pumps} nasos';
}
