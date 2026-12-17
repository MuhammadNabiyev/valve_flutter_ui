import 'dart:math' as math;
import 'dart:ui';
import 'ax_model.dart';

/// Orthogonal routing with outward port leads and obstacle-aware A* fallback.
abstract final class AxRouter {
  static List<Offset> route(AxDocument doc, AxEdge edge) {
    final from = doc.node(edge.fromId), to = doc.node(edge.toId);
    final fp = from?.port(edge.fromPort), tp = to?.port(edge.toPort);
    if (from == null || to == null || fp == null || tp == null) return const [];
    final a = from.position + fp.offset, b = to.position + tp.offset;
    final start = a + axDirection(fp.dir) * 20,
        end = b + axDirection(tp.dir) * 20;
    if (edge.waypoints.isNotEmpty) {
      return simplify(_orthogonal([a, start, ...edge.waypoints, end, b]));
    }
    final obstacles = doc.nodes
        .where((n) =>
            n.id != from.id &&
            n.id != to.id &&
            n.kind != AxKind.zone &&
            n.kind != AxKind.label &&
            n.kind != AxKind.junction)
        .map((n) => n.bounds.inflate(12))
        .toList();
    // Include the endpoint bodies beyond their outward leads.
    if (from.kind != AxKind.junction) obstacles.add(from.bounds.deflate(.5));
    if (to.id != from.id && to.kind != AxKind.junction) {
      obstacles.add(to.bounds.deflate(.5));
    }
    final candidates = <List<Offset>>[
      [start, Offset(end.dx, start.dy), end],
      [start, Offset(start.dx, end.dy), end],
      [
        start,
        Offset((start.dx + end.dx) / 2, start.dy),
        Offset((start.dx + end.dx) / 2, end.dy),
        end
      ],
      [
        start,
        Offset(start.dx, (start.dy + end.dy) / 2),
        Offset(end.dx, (start.dy + end.dy) / 2),
        end
      ],
    ];
    double cost(List<Offset> route) {
      final p = simplify([a, ...route, b]);
      var length = 0.0;
      for (var i = 1; i < p.length; i++) {
        length += (p[i] - p[i - 1]).distance;
      }
      return length + p.length * 16;
    }

    candidates.sort((x, y) => cost(x).compareTo(cost(y)));
    for (final p in candidates) {
      if (_clear(p, obstacles)) return simplify([a, ...p, b]);
    }
    final result = _search(start, end, obstacles);
    return simplify(
        [a, ...?result, if (result == null) ...candidates.first, b]);
  }

  static List<Offset> _orthogonal(List<Offset> raw) {
    final result = <Offset>[raw.first];
    for (final p in raw.skip(1)) {
      final last = result.last;
      if (last.dx != p.dx && last.dy != p.dy) result.add(Offset(p.dx, last.dy));
      result.add(p);
    }
    return result;
  }

  static List<Offset> simplify(List<Offset> points) {
    final result = <Offset>[];
    for (final p in points) {
      if (result.isNotEmpty && (result.last - p).distance < .001) continue;
      while (result.length > 1) {
        final a = result[result.length - 2], b = result.last;
        final d = b - a, e = p - b;
        if ((d.dx * e.dy - d.dy * e.dx).abs() > .001 ||
            d.dx * e.dx + d.dy * e.dy < 0) {
          break;
        }
        result.removeLast();
      }
      result.add(p);
    }
    return result;
  }

  static bool _clear(List<Offset> points, List<Rect> obstacles) {
    for (var i = 1; i < points.length; i++) {
      if (!_segmentClear(points[i - 1], points[i], obstacles)) return false;
    }
    return true;
  }

  static bool _segmentClear(Offset a, Offset b, List<Rect> obstacles) {
    for (final r in obstacles) {
      if (a.dx == b.dx) {
        if (a.dx > r.left &&
            a.dx < r.right &&
            math.max(a.dy, b.dy) > r.top &&
            math.min(a.dy, b.dy) < r.bottom) {
          return false;
        }
      } else if (a.dy > r.top &&
          a.dy < r.bottom &&
          math.max(a.dx, b.dx) > r.left &&
          math.min(a.dx, b.dx) < r.right) {
        return false;
      }
    }
    return true;
  }

  static List<Offset>? _search(Offset start, Offset end, List<Rect> obstacles) {
    final xs = <double>{start.dx, end.dx}, ys = <double>{start.dy, end.dy};
    for (final r in obstacles) {
      xs.addAll([r.left - 8, r.right + 8]);
      ys.addAll([r.top - 8, r.bottom + 8]);
    }
    final x = xs.toList()..sort(), y = ys.toList()..sort();
    final height = y.length;
    int key(int xi, int yi) => xi * height + yi;
    Offset point(int k) => Offset(x[k ~/ height], y[k % height]);
    final first = key(x.indexOf(start.dx), y.indexOf(start.dy)),
        last = key(x.indexOf(end.dx), y.indexOf(end.dy));
    final distance = <int, double>{first: 0}, parent = <int, int>{};
    final open = _Queue()..add(first, 0);
    var visited = 0;
    while (open.isNotEmpty && visited++ < 30000) {
      final u = open.remove();
      if (u == last) {
        final result = <Offset>[end];
        var v = last;
        while (parent.containsKey(v)) {
          v = parent[v]!;
          result.add(point(v));
        }
        return result.reversed.toList();
      }
      final xi = u ~/ height, yi = u % height, p = point(u);
      for (final (dx, dy) in const [(1, 0), (-1, 0), (0, 1), (0, -1)]) {
        final nx = xi + dx, ny = yi + dy;
        if (nx < 0 || ny < 0 || nx >= x.length || ny >= height) continue;
        final v = key(nx, ny), q = point(v);
        if (!_segmentClear(p, q, obstacles)) continue;
        final cost = distance[u]! + (q - p).distance;
        if (cost >= (distance[v] ?? double.infinity)) continue;
        distance[v] = cost;
        parent[v] = u;
        open.add(v, cost + (q.dx - end.dx).abs() + (q.dy - end.dy).abs());
      }
    }
    return null;
  }

  static Path path(List<Offset> points,
      {double radius = 8, List<Offset> bridges = const []}) {
    final p = Path();
    if (points.isEmpty) return p;
    p.moveTo(points.first.dx, points.first.dy);
    var cursor = points.first;
    for (var i = 1; i < points.length - 1; i++) {
      final a = points[i - 1], b = points[i], c = points[i + 1];
      final d1 = (b - a).distance, d2 = (c - b).distance;
      if (d1 == 0 || d2 == 0) continue;
      final r = math.min(radius, math.min(d1 / 2, d2 / 2));
      final enter = b + (a - b) / d1 * r, leave = b + (c - b) / d2 * r;
      _line(p, cursor, enter, bridges);
      p.quadraticBezierTo(b.dx, b.dy, leave.dx, leave.dy);
      cursor = leave;
    }
    _line(p, cursor, points.last, bridges);
    return p;
  }

  static void _line(Path p, Offset from, Offset to, List<Offset> bridges) {
    if (from.dy == to.dy) {
      final crosses = bridges
          .where((b) =>
              (b.dy - from.dy).abs() < .01 &&
              b.dx > math.min(from.dx, to.dx) + 8 &&
              b.dx < math.max(from.dx, to.dx) - 8)
          .toList()
        ..sort((a, b) =>
            from.dx < to.dx ? a.dx.compareTo(b.dx) : b.dx.compareTo(a.dx));
      final sign = from.dx < to.dx ? 1.0 : -1.0;
      for (final b in crosses) {
        p.lineTo(b.dx - sign * 8, b.dy);
        p.cubicTo(b.dx - sign * 5, b.dy - 10, b.dx + sign * 5, b.dy - 10,
            b.dx + sign * 8, b.dy);
      }
    }
    p.lineTo(to.dx, to.dy);
  }

  static double distance(Offset p, Offset a, Offset b) {
    final d = b - a, len = d.dx * d.dx + d.dy * d.dy;
    if (len == 0) return (p - a).distance;
    final t = (((p - a).dx * d.dx + (p - a).dy * d.dy) / len).clamp(0.0, 1.0);
    return (p - (a + d * t)).distance;
  }
}

class _Queue {
  final _items = <(int, double)>[];
  bool get isNotEmpty => _items.isNotEmpty;
  void add(int n, double p) {
    _items.add((n, p));
    var i = _items.length - 1;
    while (i > 0) {
      final parent = (i - 1) ~/ 2;
      if (_items[parent].$2 <= p) break;
      _items[i] = _items[parent];
      i = parent;
    }
    _items[i] = (n, p);
  }

  int remove() {
    final result = _items.first.$1, last = _items.removeLast();
    if (_items.isEmpty) return result;
    var i = 0;
    while (i * 2 + 1 < _items.length) {
      var c = i * 2 + 1;
      if (c + 1 < _items.length && _items[c + 1].$2 < _items[c].$2) c++;
      if (_items[c].$2 >= last.$2) break;
      _items[i] = _items[c];
      i = c;
    }
    _items[i] = last;
    return result;
  }
}
