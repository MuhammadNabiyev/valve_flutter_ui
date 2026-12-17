import 'dart:math' as math;
import 'dart:ui';
import 'package:flutter/foundation.dart';

export 'dart:ui' show Offset, Size, Rect;

enum AxKind {
  valve,
  pump,
  tank,
  sensor,
  junction,
  terminal,
  filter,
  exchanger,
  zone,
  label
}

enum AxValveStyle { gate, ball, butterfly, globe }

enum AxMedium { water, steam, oil, gas, chemical }

enum AxDir { left, right, up, down }

Object? _freeze(Object? value) {
  if (value is Enum) return value.name;
  if (value is Map) {
    return Map<String, Object?>.unmodifiable(
        value.map((k, v) => MapEntry(k.toString(), _freeze(v))));
  }
  if (value is List) return List<Object?>.unmodifiable(value.map(_freeze));
  return value;
}

Object? _json(Object? value) {
  if (value is Enum) return value.name;
  if (value is Map) {
    return value.map((k, v) => MapEntry(k.toString(), _json(v)));
  }
  if (value is List) return value.map(_json).toList();
  return value;
}

bool _equal(Object? a, Object? b) {
  if (a is Map && b is Map) {
    return a.length == b.length &&
        a.keys.every((k) => b.containsKey(k) && _equal(a[k], b[k]));
  }
  if (a is List && b is List) {
    return a.length == b.length &&
        List.generate(a.length, (i) => i).every((i) => _equal(a[i], b[i]));
  }
  return a == b;
}

int _hash(Object? a) {
  if (a is Map) {
    return Object.hashAllUnordered(
        a.entries.map((e) => Object.hash(e.key, _hash(e.value))));
  }
  if (a is List) return Object.hashAll(a.map(_hash));
  return a.hashCode;
}

T _enum<T extends Enum>(List<T> values, Object? value, T fallback) =>
    values.firstWhere((v) => v.name == value, orElse: () => fallback);
double _number(Object? value, [double fallback = 0]) =>
    value is num ? value.toDouble() : fallback;
Offset _point(dynamic value) => value is List && value.length >= 2
    ? Offset(_number(value[0]), _number(value[1]))
    : Offset.zero;
const _unset = Object();

@immutable
class AxPort {
  final String id;
  final Offset offset;
  final AxDir dir;
  const AxPort({required this.id, required this.offset, required this.dir});
  AxPort copyWith({String? id, Offset? offset, AxDir? dir}) => AxPort(
      id: id ?? this.id, offset: offset ?? this.offset, dir: dir ?? this.dir);
  Map<String, Object?> toJson() =>
      {'id': id, 'x': offset.dx, 'y': offset.dy, 'dir': dir.name};
  factory AxPort.fromJson(Map<String, dynamic> json) => AxPort(
      id: json['id'] as String,
      offset: Offset(_number(json['x']), _number(json['y'])),
      dir: _enum(AxDir.values, json['dir'], AxDir.right));
  @override
  bool operator ==(Object other) =>
      other is AxPort &&
      id == other.id &&
      offset == other.offset &&
      dir == other.dir;
  @override
  int get hashCode => Object.hash(id, offset, dir);
}

Offset axRotate(Offset p, int turns) => switch (turns % 4) {
      1 => Offset(-p.dy, p.dx),
      2 => -p,
      3 => Offset(p.dy, -p.dx),
      _ => p
    };
Offset axDirection(AxDir dir) => switch (dir) {
      AxDir.left => const Offset(-1, 0),
      AxDir.right => const Offset(1, 0),
      AxDir.up => const Offset(0, -1),
      AxDir.down => const Offset(0, 1)
    };

@immutable
class AxNode {
  final String id;
  final AxKind kind;
  final Offset position;
  final int turns;
  final Size? size;
  final String tag, title;
  final Map<String, Object?> props;
  AxNode(
      {required this.id,
      required this.kind,
      this.position = Offset.zero,
      int turns = 0,
      this.size,
      this.tag = '',
      this.title = '',
      Map<String, Object?> props = const {}})
      : turns = turns % 4,
        props = _freeze(props) as Map<String, Object?>;

  Size get effectiveSize =>
      size ??
      switch (kind) {
        AxKind.tank => const Size(120, 180),
        AxKind.zone => const Size(320, 220),
        AxKind.label => const Size(180, 40),
        _ => const Size(80, 80)
      };
  AxValveStyle get valveStyle => props['style'] is AxValveStyle
      ? props['style'] as AxValveStyle
      : _enum(AxValveStyle.values, props['style'], AxValveStyle.gate);
  List<AxPort> get ports {
    final s = effectiveSize;
    final ports = switch (kind) {
      AxKind.valve || AxKind.pump || AxKind.filter => [
          const AxPort(id: 'in', offset: Offset(-40, 0), dir: AxDir.left),
          const AxPort(id: 'out', offset: Offset(40, 0), dir: AxDir.right)
        ],
      AxKind.exchanger => [
          const AxPort(id: 'in', offset: Offset(-60, 0), dir: AxDir.left),
          const AxPort(id: 'out', offset: Offset(60, 0), dir: AxDir.right)
        ],
      AxKind.sensor => [
          const AxPort(id: 'p', offset: Offset(0, 40), dir: AxDir.down)
        ],
      AxKind.terminal => [
          props['role'] == 'sink'
              ? const AxPort(id: 'p', offset: Offset(-20, 0), dir: AxDir.left)
              : const AxPort(id: 'p', offset: Offset(20, 0), dir: AxDir.right)
        ],
      AxKind.junction => [
          for (final entry in {
            'l': AxDir.left,
            'r': AxDir.right,
            't': AxDir.up,
            'b': AxDir.down
          }.entries)
            AxPort(id: entry.key, offset: Offset.zero, dir: entry.value)
        ],
      AxKind.tank => [
          AxPort(id: 't', offset: Offset(0, -s.height / 2), dir: AxDir.up),
          AxPort(id: 'b', offset: Offset(0, s.height / 2), dir: AxDir.down),
          AxPort(id: 'l', offset: Offset(-s.width / 2, 0), dir: AxDir.left),
          AxPort(id: 'r', offset: Offset(s.width / 2, 0), dir: AxDir.right),
          AxPort(
              id: 'lt',
              offset: Offset(-s.width / 2, -s.height / 2 + 40),
              dir: AxDir.left),
          AxPort(
              id: 'lb',
              offset: Offset(-s.width / 2, s.height / 2 - 40),
              dir: AxDir.left),
          AxPort(
              id: 'rt',
              offset: Offset(s.width / 2, -s.height / 2 + 40),
              dir: AxDir.right),
          AxPort(
              id: 'rb',
              offset: Offset(s.width / 2, s.height / 2 - 40),
              dir: AxDir.right),
        ],
      _ => <AxPort>[],
    };
    const order = [AxDir.right, AxDir.down, AxDir.left, AxDir.up];
    return List.unmodifiable(ports.map((p) => p.copyWith(
        offset: axRotate(p.offset, turns),
        dir: order[(order.indexOf(p.dir) + turns) % 4])));
  }

  AxPort? port(String id) {
    for (final p in ports) {
      if (p.id == id) return p;
    }
    return null;
  }

  Rect get localBounds => switch (kind) {
        AxKind.valve => const Rect.fromLTRB(-40, -59, 40, 22),
        AxKind.pump => const Rect.fromLTRB(-40, -30, 40, 30),
        AxKind.filter => const Rect.fromLTRB(-40, -24, 40, 24),
        AxKind.exchanger => const Rect.fromLTRB(-60, -30, 60, 30),
        AxKind.sensor => const Rect.fromLTRB(-25, -25, 25, 40),
        AxKind.junction => const Rect.fromLTRB(-5, -5, 5, 5),
        AxKind.terminal => const Rect.fromLTRB(-20, -14, 20, 14),
        _ => Rect.fromCenter(
            center: Offset.zero,
            width: effectiveSize.width,
            height: effectiveSize.height),
      };
  Rect get bounds {
    final r = localBounds;
    final corners = [r.topLeft, r.topRight, r.bottomLeft, r.bottomRight]
        .map((p) => axRotate(p, turns) + position);
    return Rect.fromLTRB(
        corners.map((p) => p.dx).reduce(math.min),
        corners.map((p) => p.dy).reduce(math.min),
        corners.map((p) => p.dx).reduce(math.max),
        corners.map((p) => p.dy).reduce(math.max));
  }

  AxNode copyWith(
          {String? id,
          AxKind? kind,
          Offset? position,
          int? turns,
          Object? size = _unset,
          String? tag,
          String? title,
          Map<String, Object?>? props}) =>
      AxNode(
          id: id ?? this.id,
          kind: kind ?? this.kind,
          position: position ?? this.position,
          turns: turns ?? this.turns,
          size: identical(size, _unset) ? this.size : size as Size?,
          tag: tag ?? this.tag,
          title: title ?? this.title,
          props: props ?? this.props);
  Map<String, Object?> toJson() => {
        'id': id,
        'kind': kind.name,
        'x': position.dx,
        'y': position.dy,
        'turns': turns,
        if (size != null) 'w': size!.width,
        if (size != null) 'h': size!.height,
        'tag': tag,
        'title': title,
        'props': _json(props)
      };
  factory AxNode.fromJson(Map<String, dynamic> j) => AxNode(
      id: j['id'] as String,
      kind: _enum(AxKind.values, j['kind'], AxKind.label),
      position: Offset(_number(j['x']), _number(j['y'])),
      turns: (j['turns'] as num?)?.toInt() ?? 0,
      size: j['w'] is num && j['h'] is num
          ? Size(_number(j['w']), _number(j['h']))
          : null,
      tag: j['tag'] as String? ?? '',
      title: j['title'] as String? ?? '',
      props: (j['props'] as Map?)?.cast<String, Object?>() ?? const {});
  @override
  bool operator ==(Object other) =>
      other is AxNode &&
      id == other.id &&
      kind == other.kind &&
      position == other.position &&
      turns == other.turns &&
      size == other.size &&
      tag == other.tag &&
      title == other.title &&
      _equal(props, other.props);
  @override
  int get hashCode =>
      Object.hash(id, kind, position, turns, size, tag, title, _hash(props));
}

@immutable
class AxEdge {
  final String id, fromId, fromPort, toId, toPort;
  final List<Offset> waypoints;
  final AxMedium medium;
  final double width;
  AxEdge(
      {required this.id,
      required this.fromId,
      required this.fromPort,
      required this.toId,
      required this.toPort,
      List<Offset> waypoints = const [],
      this.medium = AxMedium.water,
      this.width = 1.0})
      : waypoints = List.unmodifiable(waypoints);
  AxEdge copyWith(
          {String? id,
          String? fromId,
          String? fromPort,
          String? toId,
          String? toPort,
          List<Offset>? waypoints,
          AxMedium? medium,
          double? width}) =>
      AxEdge(
          id: id ?? this.id,
          fromId: fromId ?? this.fromId,
          fromPort: fromPort ?? this.fromPort,
          toId: toId ?? this.toId,
          toPort: toPort ?? this.toPort,
          waypoints: waypoints ?? this.waypoints,
          medium: medium ?? this.medium,
          width: width ?? this.width);
  Map<String, Object?> toJson() => {
        'id': id,
        'from': [fromId, fromPort],
        'to': [toId, toPort],
        'points': waypoints.map((p) => [p.dx, p.dy]).toList(),
        'medium': medium.name,
        'width': width
      };
  factory AxEdge.fromJson(Map<String, dynamic> j) => AxEdge(
      id: j['id'] as String,
      fromId: (j['from'] as List)[0] as String,
      fromPort: (j['from'] as List)[1] as String,
      toId: (j['to'] as List)[0] as String,
      toPort: (j['to'] as List)[1] as String,
      waypoints: (j['points'] as List? ?? []).map(_point).toList(),
      medium: _enum(AxMedium.values, j['medium'], AxMedium.water),
      width: _number(j['width'], 1));
  @override
  bool operator ==(Object other) =>
      other is AxEdge &&
      id == other.id &&
      fromId == other.fromId &&
      fromPort == other.fromPort &&
      toId == other.toId &&
      toPort == other.toPort &&
      listEquals(waypoints, other.waypoints) &&
      medium == other.medium &&
      width == other.width;
  @override
  int get hashCode => Object.hash(id, fromId, fromPort, toId, toPort,
      Object.hashAll(waypoints), medium, width);
}

@immutable
class AxDocument {
  final List<AxNode> _nodes;
  final List<AxEdge> _edges;
  final List<Offset> _boundary;
  // A const constructor is part of the API. Read-only views protect the lists.
  const AxDocument(
      {List<AxNode> nodes = const [],
      List<AxEdge> edges = const [],
      List<Offset> boundary = const []})
      : _nodes = nodes,
        _edges = edges,
        _boundary = boundary;
  List<AxNode> get nodes => List.unmodifiable(_nodes);
  List<AxEdge> get edges => List.unmodifiable(_edges);
  List<Offset> get boundary => List.unmodifiable(_boundary);
  AxNode? node(String id) {
    for (final n in _nodes) {
      if (n.id == id) return n;
    }
    return null;
  }

  Rect get contentBounds {
    Rect? r;
    for (final n in _nodes) {
      r = r == null ? n.bounds : r.expandToInclude(n.bounds);
    }
    for (final p in [..._boundary, ..._edges.expand((e) => e.waypoints)]) {
      final b = Rect.fromLTWH(p.dx, p.dy, 0, 0);
      r = r == null ? b : r.expandToInclude(b);
    }
    return r ?? Rect.zero;
  }

  AxDocument copyWith(
          {List<AxNode>? nodes, List<AxEdge>? edges, List<Offset>? boundary}) =>
      AxDocument(
          nodes: List.unmodifiable(nodes ?? _nodes),
          edges: List.unmodifiable(edges ?? _edges),
          boundary: List.unmodifiable(boundary ?? _boundary));
  Map<String, Object?> toJson() => {
        'nodes': _nodes.map((n) => n.toJson()).toList(),
        'edges': _edges.map((e) => e.toJson()).toList(),
        'boundary': _boundary.map((p) => [p.dx, p.dy]).toList()
      };
  factory AxDocument.fromJson(Map<String, dynamic> j) {
    final nodes = (j['nodes'] as List? ?? [])
        .map((n) => AxNode.fromJson((n as Map).cast<String, dynamic>()))
        .toList();
    final byId = {for (final n in nodes) n.id: n};
    final edges = <AxEdge>[];
    for (final raw in j['edges'] as List? ?? []) {
      try {
        final e = AxEdge.fromJson((raw as Map).cast<String, dynamic>());
        if (byId[e.fromId]?.port(e.fromPort) != null &&
            byId[e.toId]?.port(e.toPort) != null) {
          edges.add(e);
        }
      } on Object {/* Malformed connections are deliberately dropped. */}
    }
    return AxDocument(
        nodes: List.unmodifiable(nodes),
        edges: List.unmodifiable(edges),
        boundary:
            List.unmodifiable((j['boundary'] as List? ?? []).map(_point)));
  }
  @override
  bool operator ==(Object other) =>
      other is AxDocument &&
      listEquals(_nodes, other._nodes) &&
      listEquals(_edges, other._edges) &&
      listEquals(_boundary, other._boundary);
  @override
  int get hashCode => Object.hash(Object.hashAll(_nodes),
      Object.hashAll(_edges), Object.hashAll(_boundary));
}
