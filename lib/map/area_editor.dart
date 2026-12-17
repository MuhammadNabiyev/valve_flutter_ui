import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:vc_ui/vc_ui.dart';
import '../core/geo.dart';
import 'base_map.dart';

/// Zavodun ərazisini künc-künc çəkmək. Xəritə üzərində və ya [tiles] = false ilə qara plan üzərində, eyni alətlə.
class AreaEditor extends StatefulWidget {
  const AreaEditor({super.key, required this.points, required this.onChanged, required this.tiles, this.center, this.zoom = 11, this.controller});
  final List<LatLng> points;
  final ValueChanged<List<LatLng>> onChanged;
  final bool tiles;
  final LatLng? center;
  final double zoom;
  final MapController? controller;

  @override
  State<AreaEditor> createState() => _AreaEditorState();
}

class _AreaEditorState extends State<AreaEditor> {
  late final _map = widget.controller ?? MapController();
  final _focus = FocusNode(debugLabel: 'AreaEditor');
  late bool _closed = widget.points.length > 2;
  LatLng? _cursor;
  int? _active;

  List<LatLng> get _p => widget.points;

  @override
  void didUpdateWidget(AreaEditor old) {
    super.didUpdateWidget(old);
    if (_p.isEmpty) {
      _closed = false;
    } else if (old.points.isEmpty && _p.length > 2) {
      _closed = true; // Hazır düzbucaqlı qoyulub.
    }
  }

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  void _tap(LatLng p) {
    _focus.requestFocus();
    if (_closed) return setState(() => _active = null);
    widget.onChanged([..._p, p]);
  }

  void _drag(int i, DragUpdateDetails d) {
    final box = context.findRenderObject()! as RenderBox;
    final at = box.globalToLocal(d.globalPosition);
    widget.onChanged([..._p]..[i] = _map.camera.pointToLatLng(math.Point(at.dx, at.dy)));
  }

  KeyEventResult _key(FocusNode _, KeyEvent e) {
    if (e is KeyUpEvent) return KeyEventResult.ignored;
    final k = e.logicalKey;
    if (k == LogicalKeyboardKey.enter && _p.length > 2) {
      setState(() => _closed = true);
    } else if (k == LogicalKeyboardKey.delete || k == LogicalKeyboardKey.backspace) {
      if (_p.isEmpty) return KeyEventResult.handled;
      final i = _active ?? _p.length - 1;
      widget.onChanged([..._p]..removeAt(i));
      setState(() {
        _active = null;
        if (_p.length <= 3) _closed = false;
      });
    } else if (k == LogicalKeyboardKey.escape) {
      widget.onChanged(const []);
    } else {
      return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final preview = !_closed && _cursor != null && _p.isNotEmpty ? [..._p, _cursor!] : _p;
    return Focus(
      focusNode: _focus,
      autofocus: true,
      onKeyEvent: _key,
      child: BaseMap(
        controller: _map,
        tiles: widget.tiles,
        center: widget.center,
        zoom: widget.zoom,
        bounds: widget.points.length > 2 ? LatLngBounds.fromPoints(widget.points) : null,
        cursor: _closed ? MouseCursor.defer : SystemMouseCursors.precise,
        doubleClickZoom: _closed,
        onTap: _tap,
        onHover: _closed ? null : (p) => setState(() => _cursor = p),
        children: [
          if (preview.length > 2)
            PolygonLayer(polygons: [
              Polygon(points: preview, color: Vc.tint(Vc.brass, .14), borderColor: _closed ? Vc.brass : Colors.transparent, borderStrokeWidth: 2),
            ]),
          if (!_closed && preview.length > 1) PolylineLayer(polylines: [Polyline(points: preview, color: Vc.brass, strokeWidth: 2)]),
          MarkerLayer(
            markers: [
              if (_closed)
                for (var i = 0; i < _p.length; i++) _side(i),
              for (var i = 0; i < _p.length; i++) _corner(i),
            ],
          ),
        ],
      ),
    );
  }

  Marker _corner(int i) {
    final closes = !_closed && i == 0 && _p.length > 2;
    return Marker(
      point: _p[i],
      width: 28,
      height: 28,
      child: Tooltip(
        message: closes ? 'Ərazini bağla' : 'Çəkib yerini dəyişin',
        child: MouseRegion(
          cursor: closes ? SystemMouseCursors.click : SystemMouseCursors.move,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () {
              _focus.requestFocus();
              setState(() => closes ? _closed = true : _active = i);
            },
            onPanStart: (_) => setState(() => _active = i),
            onPanUpdate: (d) => _drag(i, d),
            child: Center(
              child: Container(
                width: closes ? 16 : 11,
                height: closes ? 16 : 11,
                decoration: BoxDecoration(color: _active == i ? Vc.brass : Vc.canvas, border: Border.all(color: Vc.brass, width: 2)),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Tərəfin ortası: uzunluq, klikdə yeni künc.
  Marker _side(int i) {
    final a = _p[i], b = _p[(i + 1) % _p.length];
    final m = Geo.inMeters([a, b]);
    final length = (m[1] - m[0]).distance;
    return Marker(
      point: LatLng((a.latitude + b.latitude) / 2, (a.longitude + b.longitude) / 2),
      width: 84,
      height: 26,
      child: Center(
        child: Tooltip(
          message: 'Buraya künc əlavə et',
          child: MouseRegion(
            cursor: SystemMouseCursors.click,
            child: GestureDetector(
              onTap: () => widget.onChanged([..._p]..insert(i + 1, LatLng((a.latitude + b.latitude) / 2, (a.longitude + b.longitude) / 2))),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(color: Vc.surface1, borderRadius: Vc.radius, border: Border.all(color: Vc.hairline)),
                child: Text(length >= 1000 ? '${(length / 1000).toStringAsFixed(2).replaceAll('.', ',')} km' : '${length.round()} m', style: VcType.meta.on(Vc.text2)),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
