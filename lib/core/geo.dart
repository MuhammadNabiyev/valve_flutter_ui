import 'dart:math' as math;
import 'package:axin/axin.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'models.dart';

const _r = 6378137.0; // Web Mercator kürəsi

double _x(double lng) => _r * lng * math.pi / 180;
double _y(double lat) => _r * math.log(math.tan(math.pi / 4 + lat * math.pi / 360));

/// Plan vahidləri ilə coğrafi koordinatlar arasında keçid. Mercator üzərində qurulub ki,
/// plan xəritə ilə istənilən böyütmədə üst-üstə düşsün.
extension GeoPlan on GeoAnchor {
  double get _k => math.cos(origin.latitude * math.pi / 180);

  LatLng toLatLng(Offset plan) {
    final x = _x(origin.longitude) + plan.dx * metersPerUnit / _k;
    final y = _y(origin.latitude) - plan.dy * metersPerUnit / _k;
    return LatLng((2 * math.atan(math.exp(y / _r)) - math.pi / 2) * 180 / math.pi, x / _r * 180 / math.pi);
  }

  Offset toPlan(LatLng p) => Offset(
        (_x(p.longitude) - _x(origin.longitude)) * _k / metersPerUnit,
        -(_y(p.latitude) - _y(origin.latitude)) * _k / metersPerUnit,
      );

  /// Diaqramın kamerası xəritənin kamerasından hesablanır.
  AxViewport viewport(MapCamera camera) {
    final o = camera.latLngToScreenPoint(origin);
    return AxViewport(scale: metersPerUnit / _k * 256 * math.pow(2, camera.zoom) / (2 * math.pi * _r), offset: Offset(o.x, o.y));
  }
}

abstract final class Geo {
  /// Sahə üçün əlverişli miqyas: avadanlıq işarəsi ərazinin içində nə itir, nə də onu doldurur.
  static double unitFor(double widthMeters, double heightMeters) {
    const steps = [.02, .03, .05, .075, .1, .15, .2, .25, .4, .5, .75, 1.0, 1.5, 2.0, 3.0, 5.0, 10.0];
    final want = math.max(widthMeters / 2400, heightMeters / 1500);
    return steps.firstWhere((s) => s >= want, orElse: () => 20);
  }

  /// Xəritədə çəkilmiş sahədən lövbər və plan vahidlərində sərhəd.
  static (GeoAnchor, List<Offset>) fromPolygon(List<LatLng> polygon) {
    final north = polygon.map((p) => p.latitude).reduce(math.max), west = polygon.map((p) => p.longitude).reduce(math.min);
    final meters = GeoAnchor(LatLng(north, west), 1);
    final pts = polygon.map(meters.toPlan).toList();
    final w = pts.map((p) => p.dx).reduce(math.max), h = pts.map((p) => p.dy).reduce(math.max);
    final anchor = GeoAnchor(meters.origin, unitFor(w, h));
    return (anchor, polygon.map((p) => _round(anchor.toPlan(p))).toList());
  }

  static Offset _round(Offset o) => Offset(o.dx.roundToDouble(), o.dy.roundToDouble());

  static double area(List<Offset> p) {
    var s = 0.0;
    for (var i = 0; i < p.length; i++) {
      final a = p[i], b = p[(i + 1) % p.length];
      s += a.dx * b.dy - b.dx * a.dy;
    }
    return s.abs() / 2;
  }

  static double perimeter(List<Offset> p) {
    var s = 0.0;
    for (var i = 0; i < p.length; i++) {
      s += (p[(i + 1) % p.length] - p[i]).distance;
    }
    return s;
  }

  static List<Offset> inMeters(List<LatLng> polygon) => polygon.isEmpty ? const [] : polygon.map(GeoAnchor(polygon.first, 1).toPlan).toList();
}
