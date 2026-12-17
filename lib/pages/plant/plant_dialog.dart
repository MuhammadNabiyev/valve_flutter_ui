import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';
import 'package:vc_ui/vc_ui.dart';
import '../../core/geo.dart';
import '../../core/models.dart';
import '../../core/plant_controller.dart';
import '../../core/session.dart';
import '../../map/base_map.dart';

/// Zavodun adı, ünvanı və xəritədəki yeri. Yer dəyişəndə plan bütövlükdə köçür, cizgilər pozulmur.
class PlantInfoDialog extends StatefulWidget {
  const PlantInfoDialog({super.key, required this.plant});
  final PlantController plant;
  @override
  State<PlantInfoDialog> createState() => _PlantInfoDialogState();
}

class _PlantInfoDialogState extends State<PlantInfoDialog> {
  late final PlantCard _card = widget.plant.details!.card;
  late final _name = TextEditingController(text: _card.name), _address = TextEditingController(text: _card.address);
  late GeoAnchor? _anchor = _card.anchor;
  late bool _onMap = _card.onMap;
  final _map = MapController();
  bool _busy = false;
  String? _nameError;

  Offset get _middle {
    final r = widget.plant.details!.document.contentBounds;
    return r.isEmpty ? Offset.zero : r.center;
  }

  @override
  void dispose() {
    _name.dispose();
    _address.dispose();
    super.dispose();
  }

  /// Planın ortası klik edilən nöqtəyə düşür.
  void _place(LatLng at, [double? unit]) {
    final m = GeoAnchor(at, unit ?? _anchor?.metersPerUnit ?? .15);
    setState(() => _anchor = GeoAnchor(m.toLatLng(-_middle), m.metersPerUnit));
  }

  Future<void> _save() async {
    if (_name.text.trim().length < 2) return setState(() => _nameError = 'Zavodun adını yazın.');
    setState(() => _busy = true);
    final ok = await widget.plant.updatePlant({'name': _name.text.trim(), 'address': _address.text.trim(), 'view': _onMap ? 'map' : 'plan', 'anchor': _anchor?.toJson()});
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final a = _anchor;
    final outline = widget.plant.details!.document.boundary;
    final corners = a == null ? const <LatLng>[] : outline.map(a.toLatLng).toList();
    final center = a?.toLatLng(_middle);
    return VcDialog(
      title: 'Zavodun məlumatı',
      width: 720,
      actions: [
        VcButton('İmtina', kind: VcButtonKind.quiet, onPressed: () => Navigator.pop(context)),
        VcButton.primary('Yadda saxla', busy: _busy, onPressed: _save),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: VcField(label: 'Ad', controller: _name, autofocus: true, error: _nameError)),
              const SizedBox(width: 12),
              Expanded(child: VcField(label: 'Ünvan', controller: _address)),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: VcLabeled(
                  label: 'Açılanda göstər',
                  child: VcSegmented<bool>(expand: true, value: _onMap, onChanged: (v) => setState(() => _onMap = v), segments: const [VcSegment(false, 'Qara plan', icon: VcIcons.plan), VcSegment(true, 'Xəritə', icon: VcIcons.map)]),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: VcNumberField(
                  label: 'Planın miqyası: 1 xana',
                  value: (a?.metersPerUnit ?? .15) * 20,
                  min: .2,
                  max: 400,
                  decimals: 2,
                  suffix: 'm',
                  onChanged: (v) => center == null || v == null ? null : _place(center, v / 20),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Text(a == null ? 'Xəritədə zavodun yerinə klikləyin.' : 'Yerini dəyişmək üçün xəritədə klikləyin. Plan və borular olduğu kimi köçür.', style: VcType.small),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: Vc.radiusPanel,
            child: SizedBox(
              height: 300,
              child: ChangeNotifierProvider.value(
                value: widget.plant.hub.session,
                child: Consumer<Session>(
                  builder: (context, _, _) => BaseMap(
                    controller: _map,
                    center: center,
                    zoom: center == null ? 10 : 16,
                    doubleClickZoom: false,
                    onTap: _place,
                    children: [
                      if (corners.length > 2) PolygonLayer(polygons: [Polygon(points: corners, color: Vc.tint(Vc.brass, .16), borderColor: Vc.brass, borderStrokeWidth: 2)]),
                      if (center != null) MarkerLayer(markers: [Marker(point: center, width: 24, height: 24, child: const IgnorePointer(child: Icon(VcIcons.pin, color: Vc.brass, size: 22)))]),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
