import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';
import 'package:vc_ui/vc_ui.dart';
import 'package:vector_map_tiles/vector_map_tiles.dart';
import '../core/session.dart';
import 'map_theme.dart';

/// Xəritə hissələri zavodun öz serverindən gəlir, internet lazım deyil.
class _ServerTiles extends VectorTileProvider {
  _ServerTiles(this.base);
  final String base;
  final _http = http.Client();
  @override
  int get maximumZoom => 14;
  @override
  int get minimumZoom => 0;

  @override
  Future<Uint8List> provide(TileIdentity t) async {
    try {
      final r = await _http.get(Uri.parse('$base/tiles/${t.z}/${t.x}/${t.y}.pbf')).timeout(const Duration(seconds: 10));
      if (r.statusCode == 200 || r.statusCode == 204) return r.bodyBytes;
      throw ProviderException(message: 'HTTP ${r.statusCode}', statusCode: r.statusCode, retryable: Retryable.none);
    } on http.ClientException catch (e) {
      throw ProviderException(message: e.message, retryable: Retryable.retry);
    } on TimeoutException {
      throw ProviderException(message: 'timeout', retryable: Retryable.retry);
    }
  }
}

const kDefaultCenter = LatLng(40.5726, 49.6373);

/// Ümumi xəritə: [tiles] false olanda eyni koordinatlar qara, metrik torlu plan kimi görünür.
class BaseMap extends StatefulWidget {
  const BaseMap({super.key, this.controller, this.center, this.zoom = 11, this.bounds, this.boundsPadding = const EdgeInsets.all(80), this.tiles = true, this.children = const [], this.onTap, this.onHover, this.onReady, this.onMoved, this.minZoom = 5, this.maxZoom = 22, this.cursor = MouseCursor.defer, this.controls = true, this.controlsPadding = const EdgeInsets.all(16), this.doubleClickZoom = true});
  final MapController? controller;
  final LatLng? center;
  final double zoom, minZoom, maxZoom;
  final LatLngBounds? bounds;
  final EdgeInsets boundsPadding, controlsPadding;
  final bool tiles, controls, doubleClickZoom;
  final List<Widget> children;
  final void Function(LatLng p)? onTap, onHover;
  final VoidCallback? onReady;
  final void Function(MapCamera camera)? onMoved;
  final MouseCursor cursor;

  @override
  State<BaseMap> createState() => _BaseMapState();
}

class _BaseMapState extends State<BaseMap> {
  late final _own = widget.controller ?? MapController();
  late final _tiles = TileProviders({'map': _ServerTiles(context.read<Session>().server)});

  void _zoom(double by) {
    final c = _own.camera;
    _own.move(c.center, (c.zoom + by).clamp(widget.minZoom, widget.maxZoom));
  }

  @override
  Widget build(BuildContext context) => Stack(
        children: [
          MouseRegion(
            cursor: widget.cursor,
            child: FlutterMap(
              mapController: _own,
              options: MapOptions(
                initialCenter: widget.center ?? kDefaultCenter,
                initialZoom: widget.zoom,
                initialCameraFit: widget.bounds == null ? null : CameraFit.bounds(bounds: widget.bounds!, padding: widget.boundsPadding, maxZoom: 20),
                minZoom: widget.minZoom,
                maxZoom: widget.maxZoom,
                backgroundColor: widget.tiles ? const Color(0xFF12181A) : Vc.canvas,
                interactionOptions: InteractionOptions(
                  flags: InteractiveFlag.drag | InteractiveFlag.pinchZoom | InteractiveFlag.pinchMove | InteractiveFlag.scrollWheelZoom | InteractiveFlag.flingAnimation | (widget.doubleClickZoom ? InteractiveFlag.doubleTapZoom : 0),
                  scrollWheelVelocity: .0045,
                ),
                onTap: widget.onTap == null ? null : (_, p) => widget.onTap!(p),
                onPointerHover: widget.onHover == null ? null : (PointerHoverEvent _, LatLng p) => widget.onHover!(p),
                onMapReady: widget.onReady,
                onPositionChanged: widget.onMoved == null ? null : (camera, _) => widget.onMoved!(camera),
              ),
              children: [
                if (widget.tiles) VectorTileLayer(tileProviders: _tiles, theme: plantMapTheme, layerMode: VectorTileLayerMode.vector, tileOffset: TileOffset.DEFAULT) else const _GridLayer(),
                ...widget.children,
              ],
            ),
          ),
          if (widget.tiles)
            Positioned(
              left: 8,
              bottom: 6,
              child: IgnorePointer(child: Text('© OpenStreetMap contributors', style: VcType.meta.copyWith(fontSize: 11, color: Vc.text3.withValues(alpha: .8)))),
            ),
          if (widget.controls)
            Positioned(
              right: widget.controlsPadding.right,
              top: widget.controlsPadding.top,
              child: VcZoomButtons(onIn: () => _zoom(1), onOut: () => _zoom(-1), onFit: widget.bounds == null ? null : () => _own.fitCamera(CameraFit.bounds(bounds: widget.bounds!, padding: widget.boundsPadding, maxZoom: 20))),
            ),
        ],
      );
}

/// Yaxınlaşdırma düymələri: plan və xəritə üçün eynidir.
class VcZoomButtons extends StatelessWidget {
  const VcZoomButtons({super.key, required this.onIn, required this.onOut, this.onFit});
  final VoidCallback onIn, onOut;
  final VoidCallback? onFit;
  @override
  Widget build(BuildContext context) => Container(
        decoration: BoxDecoration(color: Vc.surface1, borderRadius: Vc.radiusPanel, border: Border.all(color: Vc.hairline)),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            VcIconButton(VcIcons.zoomIn, tooltip: 'Yaxınlaşdır', onPressed: onIn),
            VcIconButton(VcIcons.zoomOut, tooltip: 'Uzaqlaşdır', onPressed: onOut),
            if (onFit != null) VcIconButton(VcIcons.fit, tooltip: 'Hamısını göstər', onPressed: onFit),
          ],
        ),
      );
}

/// Qara plan: real metr toru. Addım böyütməyə görə 10 m, 50 m, 100 m… olur.
class _GridLayer extends StatelessWidget {
  const _GridLayer();
  @override
  Widget build(BuildContext context) => CustomPaint(size: Size.infinite, painter: _GridPainter(MapCamera.of(context)));
}

class _GridPainter extends CustomPainter {
  const _GridPainter(this.camera);
  final MapCamera camera;

  @override
  void paint(Canvas canvas, Size size) {
    final lat = camera.center.latitude;
    final mpp = 156543.03392 * math.cos(lat * math.pi / 180) / math.pow(2, camera.zoom);
    var step = 1.0;
    for (final s in const [1, 5, 10, 50, 100, 500, 1000, 5000, 10000, 50000, 100000, 500000]) {
      step = s.toDouble();
      if (s / mpp >= 70) break;
    }
    final px = step / mpp;
    final o = camera.pixelOrigin;
    final minor = Paint()..color = const Color(0xFF192022);
    final major = Paint()..color = const Color(0xFF222B2D);
    void lines(double origin, double length, void Function(double at, Paint p) draw) {
      var i = (origin / px).ceil();
      for (var v = i * px - origin; v < length; v += px, i++) {
        draw(v, i % 5 == 0 ? major : minor);
      }
    }

    lines(o.x.toDouble(), size.width, (x, p) => canvas.drawLine(Offset(x, 0), Offset(x, size.height), p));
    lines(o.y.toDouble(), size.height, (y, p) => canvas.drawLine(Offset(0, y), Offset(size.width, y), p));

    final label = step >= 1000 ? '${(step / 1000).round()} km' : '${step.round()} m';
    final t = TextPainter(text: TextSpan(text: label, style: VcType.meta), textDirection: TextDirection.ltr)..layout();
    final y = size.height - 22, pen = Paint()..color = Vc.line..strokeWidth = 1;
    canvas
      ..drawLine(Offset(16, y), Offset(16 + px, y), pen)
      ..drawLine(Offset(16, y - 4), Offset(16, y + 4), pen)
      ..drawLine(Offset(16 + px, y - 4), Offset(16 + px, y + 4), pen);
    t.paint(canvas, Offset(24 + px, y - t.height / 2));
  }

  @override
  bool shouldRepaint(_GridPainter old) => old.camera != camera;
}
