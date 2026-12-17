import 'dart:math' as math;
import 'ax_live.dart';
import 'ax_model.dart';

/// Directed widest-path propagation. Tanks terminate incoming paths and seed
/// outgoing paths independently; disconnected cycles receive no capacity.
abstract final class AxFlow {
  static final _graphs = Expando<_Graph>();
  static Map<String, double> solve(AxDocument doc, Map<String, AxLive> live) {
    final graph = _graphs[doc] ??= _Graph(doc);
    final nodes = graph.nodes,
        edges = graph.edges,
        forward = graph.forward,
        reverse = graph.reverse,
        endpoints = graph.endpoints;
    final capacity = nodes.map((n) {
      final l = live[n.id];
      return switch (n.kind) {
        AxKind.valve => l != null && l.online && (l.position ?? 0) > .01
            ? l.position!.clamp(0.0, 1.0)
            : 0.0,
        AxKind.pump => l != null && l.online && l.running ? 1.0 : 0.0,
        AxKind.zone || AxKind.label || AxKind.sensor => 0.0,
        _ => 1.0,
      };
    }).toList();
    List<double> propagate(bool backwards) {
      final best = List.filled(nodes.length, 0.0);
      final heap = _Heap();
      for (final i in backwards ? graph.consumers : graph.supplies) {
        best[i] = 1;
        heap.add(i, 1);
      }
      while (heap.isNotEmpty) {
        final (u, value) = heap.remove();
        if (value < best[u]) continue;
        for (final ei in backwards ? reverse[u] : forward[u]) {
          final v = backwards ? endpoints[ei].$1 : endpoints[ei].$2;
          final candidate = math.min(value, capacity[v]);
          if (candidate > best[v]) {
            best[v] = candidate;
            heap.add(v, candidate);
          }
        }
      }
      return best;
    }

    final start = propagate(false), end = propagate(true);
    return {
      for (var i = 0; i < edges.length; i++)
        edges[i].id:
            endpoints[i].$1 < 0 || endpoints[i].$2 < 0 || !graph.valid[i]
                ? 0
                : math.min(start[endpoints[i].$1], end[endpoints[i].$2])
    };
  }
}

class _Graph {
  final List<AxNode> nodes;
  final List<AxEdge> edges;
  late final List<List<int>> forward, reverse;
  final endpoints = <(int, int)>[];
  final valid = <bool>[];
  final supplies = <int>[], consumers = <int>[];
  _Graph(AxDocument doc)
      : nodes = doc.nodes,
        edges = doc.edges {
    forward = List.generate(nodes.length, (_) => <int>[]);
    reverse = List.generate(nodes.length, (_) => <int>[]);
    final index = {for (var i = 0; i < nodes.length; i++) nodes[i].id: i};
    final ports = nodes.map((n) => n.ports.map((p) => p.id).toSet()).toList();
    for (var i = 0; i < nodes.length; i++) {
      final n = nodes[i];
      if (n.kind == AxKind.tank ||
          n.kind == AxKind.terminal && n.props['role'] == 'source') {
        supplies.add(i);
      }
      if (n.kind == AxKind.tank ||
          n.kind == AxKind.terminal && n.props['role'] == 'sink') {
        consumers.add(i);
      }
    }
    for (var i = 0; i < edges.length; i++) {
      final e = edges[i], a = index[e.fromId], b = index[e.toId];
      endpoints.add((a ?? -1, b ?? -1));
      final exists = a != null &&
          b != null &&
          ports[a].contains(e.fromPort) &&
          ports[b].contains(e.toPort);
      valid.add(exists);
      if (exists) {
        forward[a].add(i);
        reverse[b].add(i);
      }
    }
  }
}

class _Heap {
  final _items = <(int, double)>[];
  bool get isNotEmpty => _items.isNotEmpty;
  void add(int node, double value) {
    _items.add((node, value));
    var i = _items.length - 1;
    while (i > 0) {
      final p = (i - 1) ~/ 2;
      if (_items[p].$2 >= value) break;
      _items[i] = _items[p];
      i = p;
    }
    _items[i] = (node, value);
  }

  (int, double) remove() {
    final result = _items.first, last = _items.removeLast();
    if (_items.isEmpty) return result;
    var i = 0;
    while (i * 2 + 1 < _items.length) {
      var c = i * 2 + 1;
      if (c + 1 < _items.length && _items[c + 1].$2 > _items[c].$2) c++;
      if (_items[c].$2 <= last.$2) break;
      _items[i] = _items[c];
      i = c;
    }
    _items[i] = last;
    return result;
  }
}
