import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';
import 'package:vc_ui/vc_ui.dart';
import '../core/api.dart';
import '../core/format.dart';
import '../core/geo.dart';
import '../core/hub.dart';
import '../core/models.dart';
import '../map/area_editor.dart';
import '../map/base_map.dart';
import '../shell/shell.dart';

/// Yeni zavod: ad və ərazi. Ərazi real xəritədə və ya qara planda çəkilir, eyni addımlarla.
class NewPlantPage extends StatefulWidget {
  const NewPlantPage({super.key});
  @override
  State<NewPlantPage> createState() => _NewPlantPageState();
}

class _NewPlantPageState extends State<NewPlantPage> {
  final _name = TextEditingController(), _address = TextEditingController();
  final _map = MapController();
  bool _onMap = true, _busy = false;
  List<LatLng> _points = const [];
  double _w = 200, _h = 120;
  String? _nameError, _areaError;

  late final LatLng _start = context.read<Hub>().plants.where((p) => p.anchor != null).firstOrNull?.anchor?.origin ?? kDefaultCenter;

  @override
  void dispose() {
    _name.dispose();
    _address.dispose();
    super.dispose();
  }

  /// Ekranın ortasına ölçüsü məlum düzbucaqlı qoyur.
  void _rectangle() {
    final a = GeoAnchor(_map.camera.center, 1);
    final pts = [Offset(-_w / 2, -_h / 2), Offset(_w / 2, -_h / 2), Offset(_w / 2, _h / 2), Offset(-_w / 2, _h / 2)].map(a.toLatLng).toList();
    setState(() {
      _points = const [];
      _areaError = null;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      setState(() => _points = pts);
      _map.fitCamera(CameraFit.bounds(bounds: LatLngBounds.fromPoints(pts), padding: const EdgeInsets.all(120), maxZoom: 20));
    });
  }

  Future<void> _create() async {
    setState(() {
      _nameError = _name.text.trim().length < 2 ? 'Zavodun adını yazın.' : null;
      _areaError = _points.length < 3 ? 'Ərazini çəkin: ən azı üç künc lazımdır.' : null;
    });
    if (_nameError != null || _areaError != null) return;
    setState(() => _busy = true);
    final hub = context.read<Hub>(), nav = Nav.of(context);
    final (anchor, boundary) = Geo.fromPolygon(_points);
    try {
      final j = await hub.api.post('/plants', {
        'name': _name.text.trim(),
        'address': _address.text.trim(),
        'view': _onMap ? 'map' : 'plan',
        'anchor': anchor.toJson(),
        'boundary': pointsJson(boundary),
      });
      await hub.reload();
      if (mounted) nav.go(PlantPlace((j['plant'] as Json)['id'] as int, edit: true));
    } on ApiException catch (e) {
      if (mounted) setState(() => e.field == 'name' ? _nameError = e.message : _areaError = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final m = Geo.inMeters(_points);
    return Row(
      children: [
        Container(
          width: 360,
          decoration: const BoxDecoration(color: Vc.surface1, border: Border(right: BorderSide(color: Vc.hairline))),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Padding(padding: const EdgeInsets.fromLTRB(20, 20, 20, 4), child: Text('Yeni zavod', style: VcType.title)),
                      VcSection(
                        first: true,
                        padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
                        gap: 16,
                        children: [
                          VcField(label: 'Ad', controller: _name, autofocus: true, hint: 'Məsələn: 2 saylı nasos stansiyası', error: _nameError, onChanged: (_) => _nameError == null ? null : setState(() => _nameError = null)),
                          VcField(label: 'Ünvan', controller: _address, hint: 'İstəyə bağlı'),
                        ],
                      ),
                      VcSection(
                        title: 'Ərazi',
                        padding: const EdgeInsets.all(20),
                        gap: 14,
                        children: [
                          VcSegmented<bool>(
                            expand: true,
                            value: _onMap,
                            onChanged: (v) => setState(() => _onMap = v),
                            segments: const [VcSegment(true, 'Xəritədə', icon: VcIcons.map), VcSegment(false, 'Qara planda', icon: VcIcons.plan)],
                          ),
                          Text(
                            _points.isEmpty
                                ? (_onMap ? 'Xəritədə zavodu tapın və hasarın künclərini bir-bir klikləyin. Axırda birinci küncə klikləyin.' : 'Torun üzərində künc-künc klikləyin və ya ölçünü yazıb düzbucaqlı qoyun.')
                                : 'Küncü çəkib yerini dəyişin. Tərəfin ölçüsünə klikləsəniz yeni künc yaranır. Delete küncü silir.',
                            style: VcType.small,
                          ),
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Expanded(child: VcNumberField(label: 'En', value: _w, min: 5, max: 20000, suffix: 'm', onChanged: (v) => setState(() => _w = v ?? _w))),
                              const SizedBox(width: 8),
                              Expanded(child: VcNumberField(label: 'Uzunluq', value: _h, min: 5, max: 20000, suffix: 'm', onChanged: (v) => setState(() => _h = v ?? _h))),
                              const SizedBox(width: 8),
                              VcIconButton(VcIcons.rectangle, filled: true, tooltip: 'Bu ölçüdə düzbucaqlı qoy', onPressed: _rectangle),
                            ],
                          ),
                          if (_areaError != null) VcNotice(tone: VcTone.bad, text: _areaError!),
                          if (_points.length > 2) ...[
                            VcFact('Sahə', Fmt.area(Geo.area(m))),
                            VcFact('Perimetr', Fmt.length(Geo.perimeter(m))),
                            VcFact('Künc', '${_points.length}'),
                          ],
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.all(16),
                decoration: const BoxDecoration(border: Border(top: BorderSide(color: Vc.hairline))),
                child: Row(
                  children: [
                    if (_points.isNotEmpty) VcButton('Ərazini sil', kind: VcButtonKind.quiet, onPressed: () => setState(() => _points = const [])),
                    const Spacer(),
                    VcButton.primary('Yarat və planı aç', busy: _busy, onPressed: _create),
                  ],
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: AreaEditor(
            controller: _map,
            tiles: _onMap,
            center: _start,
            zoom: math.max(_onMap ? 14 : 17, 0),
            points: _points,
            onChanged: (p) => setState(() {
              _points = p;
              _areaError = null;
            }),
          ),
        ),
      ],
    );
  }
}
