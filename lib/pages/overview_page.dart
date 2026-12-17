import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';
import 'package:vc_ui/vc_ui.dart';
import '../core/api.dart';
import '../core/geo.dart';
import '../core/hub.dart';
import '../core/models.dart';
import '../map/base_map.dart';
import '../shell/shell.dart';

/// Bütün zavodlar: solda vəziyyət cədvəli, sağda yerləri. Xəritə və ya qara plan.
class OverviewPage extends StatefulWidget {
  const OverviewPage({super.key});
  @override
  State<OverviewPage> createState() => _OverviewPageState();
}

class _OverviewPageState extends State<OverviewPage> {
  bool _tiles = true;
  int? _hover;
  bool _busy = false;

  Future<void> _demo() async {
    setState(() => _busy = true);
    final hub = context.read<Hub>(), nav = Nav.of(context);
    try {
      final j = await hub.api.post('/plants/demo');
      await hub.reload();
      if (mounted) nav.go(PlantPlace((j['plant'] as Json)['id'] as int));
    } on ApiException catch (e) {
      VcToasts.error(e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final hub = context.watch<Hub>();
    final role = hub.session.role;
    final go = Nav.of(context).go;
    if (hub.error != null && hub.plants.isEmpty) {
      return VcEmpty(title: 'Zavodlar yüklənmədi', text: hub.error!.message, action: VcButton('Yenidən cəhd et', icon: VcIcons.refresh, onPressed: hub.reload));
    }
    if (!hub.loading && hub.plants.isEmpty) {
      return VcEmpty(
        art: const VcMark(size: 44),
        title: 'Hələ zavod yoxdur',
        text: role.canOperate
            ? 'Zavodun yerini xəritədə və ya qara planda seçin, sonra klapan, nasos və boruları yerləşdirin.'
            : 'Operator və ya admin zavod əlavə edəndə burada görünəcək.',
        action: !role.canOperate
            ? null
            : Wrap(spacing: 8, runSpacing: 8, children: [
                VcButton.primary('Zavod əlavə et', icon: VcIcons.add, onPressed: () => go(const NewPlantPlace())),
                if (role.isAdmin) VcButton('Nümunə zavodu aç', busy: _busy, onPressed: _demo, tooltip: '20 klapanlı hazır su stansiyası'),
              ]),
      );
    }

    final placed = [for (final p in hub.plants) if (p.anchor != null) p];
    final points = [for (final p in placed) ..._outline(p)];
    return Column(
      children: [
        VcToolbar(children: [
          Text('Bütün zavodlar', style: VcType.section),
          const Spacer(),
          VcSegmented<bool>(
            value: _tiles,
            onChanged: (v) => setState(() => _tiles = v),
            segments: const [VcSegment(false, 'Qara plan', icon: VcIcons.plan), VcSegment(true, 'Xəritə', icon: VcIcons.map)],
          ),
          if (role.canOperate) ...[const SizedBox(width: 12), VcButton('Zavod əlavə et', icon: VcIcons.add, onPressed: () => go(const NewPlantPlace()))],
        ]),
        Expanded(
          child: LayoutBuilder(
            builder: (context, box) => Row(
              children: [
                SizedBox(
                  width: math.min(520, box.maxWidth * .46),
                  child: hub.loading
                      ? const VcSkeleton()
                      : VcTable<PlantCard>(
                          rows: hub.plants,
                          rowKey: (p) => p.id,
                          rowHeight: 48,
                          onTap: (p) => go(PlantPlace(p.id)),
                          accent: (p) => p.status.faults > 0 && hub.connected ? Vc.fault : (_hover == p.id ? Vc.brass : null),
                          columns: [
                            VcColumn('Zavod', flex: 1, sortKey: (p) => p.name.toLowerCase(), (p) => Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(p.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: VcType.label),
                                    if (p.address.isNotEmpty) Text(p.address, maxLines: 1, overflow: TextOverflow.ellipsis, style: VcType.meta),
                                  ],
                                )),
                            VcColumn('Vəziyyət', width: 168, sortKey: (p) => plantState(p, hub.connected).urgency, (p) => VcStateLabel(plantState(p, hub.connected), text: plantSummary(p.status, hub.connected))),
                            VcColumn('Klapan', width: 68, alignRight: true, sortKey: (p) => p.status.valves, (p) => Text('${p.status.valves}', style: VcType.label.weight(400))),
                          ],
                        ),
                ),
                const VerticalDivider(width: 1),
                Expanded(
                  child: hub.loading
                      ? const SizedBox()
                      : points.isEmpty
                          ? const VcEmpty(title: 'Heç bir zavodun yeri göstərilməyib', text: 'Zavodun ayarlarında xəritədəki yerini seçsəniz, burada görünəcək.')
                          : BaseMap(
                              key: ValueKey(placed.map((p) => p.id).join(',')),
                              tiles: _tiles,
                              bounds: LatLngBounds.fromPoints(points),
                              boundsPadding: const EdgeInsets.all(120),
                              children: [
                                PolygonLayer(polygons: [
                                  for (final p in placed)
                                    if (p.boundary.length > 2)
                                      Polygon(
                                        points: _outline(p),
                                        color: Vc.tint(plantState(p, hub.connected).color, _hover == p.id ? .3 : .16),
                                        borderColor: plantState(p, hub.connected).color,
                                        borderStrokeWidth: 1.5,
                                      ),
                                ]),
                                MarkerLayer(markers: [
                                  for (final p in placed)
                                    Marker(
                                      point: _center(p),
                                      width: 340,
                                      height: 46,
                                      child: Center(child: _PlantPin(plant: p, state: plantState(p, hub.connected), onHover: (v) => setState(() => _hover = v ? p.id : null), onTap: () => go(PlantPlace(p.id)))),
                                    ),
                                ]),
                              ],
                            ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  static List<LatLng> _outline(PlantCard p) => p.boundary.isEmpty ? [p.anchor!.origin] : p.boundary.map(p.anchor!.toLatLng).toList();
  static LatLng _center(PlantCard p) {
    if (p.boundary.isEmpty) return p.anchor!.origin;
    final xs = p.boundary.map((o) => o.dx), ys = p.boundary.map((o) => o.dy);
    return p.anchor!.toLatLng(Offset((xs.reduce(math.min) + xs.reduce(math.max)) / 2, (ys.reduce(math.min) + ys.reduce(math.max)) / 2));
  }
}

class _PlantPin extends StatefulWidget {
  const _PlantPin({required this.plant, required this.state, required this.onTap, required this.onHover});
  final PlantCard plant;
  final VcState state;
  final VoidCallback onTap;
  final ValueChanged<bool> onHover;
  @override
  State<_PlantPin> createState() => _PlantPinState();
}

class _PlantPinState extends State<_PlantPin> {
  bool _hot = false;
  void _set(bool v) {
    setState(() => _hot = v);
    widget.onHover(v);
  }

  @override
  Widget build(BuildContext context) => MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => _set(true),
        onExit: (_) => _set(false),
        child: GestureDetector(
          onTap: widget.onTap,
          child: AnimatedContainer(
            duration: Vc.fast,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
            decoration: BoxDecoration(color: _hot ? Vc.surface3 : Vc.surface1, borderRadius: Vc.radiusPanel, border: Border.all(color: _hot ? Vc.brass : const Color(0xFF465457))),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [VcStateMark(widget.state), const SizedBox(width: 8), Flexible(child: Text(widget.plant.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: VcType.label))],
            ),
          ),
        ),
      );
}
