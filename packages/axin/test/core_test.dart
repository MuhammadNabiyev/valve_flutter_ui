import 'dart:convert';
import 'package:axin/axin.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'fixtures.dart';

void main() {
  test('model: stable JSON, unknown nested props, rotation, equality', () {
    final n = AxNode(
        id: 'v',
        kind: AxKind.valve,
        position: const Offset(10, 20),
        turns: 1,
        props: const {
          'style': 'ball',
          'vendor': {
            'serial': [1, true, 'x']
          }
        });
    expect(n.ports.first.offset, const Offset(0, -40));
    expect(n.ports.first.dir, AxDir.up);
    expect(n.bounds.width, 81);
    final d = AxDocument(
        nodes: [n], boundary: const [Offset(-100, -100), Offset(500, 500)]);
    final restored = AxDocument.fromJson(
        jsonDecode(jsonEncode(d.toJson())) as Map<String, dynamic>);
    expect(restored, d);
    expect(restored.hashCode, d.hashCode);
    expect(() => n.props['x'] = 2, throwsUnsupportedError);
    expect(() => (n.props['vendor'] as Map)['x'] = 2, throwsUnsupportedError);
    expect(d.contentBounds, const Rect.fromLTRB(-100, -100, 500, 500));
    expect(const AxDocument().contentBounds, Rect.zero);
  });
  test(
      'model: all kinds and rotated tank ports round-trip; invalid connections drop',
      () {
    final d = demoPlant();
    expect(AxDocument.fromJson(d.toJson()), d);
    final j = d.toJson();
    (j['edges'] as List).add({
      'id': 'bad',
      'from': ['v0', 'missing'],
      'to': ['p1', 'in']
    });
    expect(AxDocument.fromJson(j).edges.length, d.edges.length);
    final tank = AxNode(
        id: 't', kind: AxKind.tank, size: const Size(160, 240), turns: 2);
    expect(tank.port('lt')!.offset, const Offset(80, 80));
    expect(tank.copyWith(size: null).size, isNull);
    const live = AxLive(position: .3, target: .6, pending: true);
    expect(AxLive.fromJson(live.toJson()), live);
    expect(live.copyWith(position: null).position, isNull);
  });
  final live = {
    'v': const AxLive(position: .65),
    'p': const AxLive(running: true)
  };
  test('flow: series bottleneck and two independent tank endpoints', () {
    expect(AxFlow.solve(series(), live).values, everyElement(.65));
    expect(AxFlow.solve(series(tanks: true), live).values, everyElement(.65));
  });
  test('flow: closed, unknown, offline and stopped blocks whole path', () {
    for (final valve in [
      const AxLive(position: 0),
      const AxLive(position: .01),
      const AxLive(),
      const AxLive(position: 1, online: false)
    ]) {
      expect(AxFlow.solve(series(), {...live, 'v': valve}).values,
          everyElement(0));
    }
    expect(AxFlow.solve(series(), {...live, 'p': const AxLive()}).values,
        everyElement(0));
  });
  test('flow: parallel paths choose widest, dead branches do not flow', () {
    final base = series();
    final d = base.copyWith(nodes: [
      ...base.nodes,
      AxNode(id: 'wide', kind: AxKind.valve),
      AxNode(id: 'dead', kind: AxKind.junction)
    ], edges: [
      ...base.edges,
      pipe('d', 's', 'wide', fromPort: 'p'),
      pipe('e', 'wide', 'p'),
      pipe('dead', 's', 'dead', fromPort: 'p', toPort: 'l')
    ]);
    final solved =
        AxFlow.solve(d, {...live, 'wide': const AxLive(position: .9)});
    expect(solved['c'], .9);
    expect(solved['a'], .65);
    expect(solved['d'], .9);
    expect(solved['dead'], 0);
  });
  test('flow: cycles terminate, disconnected cycles have no supply or sink',
      () {
    expect(AxFlow.solve(series(cycle: true), live)['a'], .65);
    final base = series(cycle: true);
    final isolated = base.copyWith(
        edges:
            base.edges.where((e) => e.id == 'b' || e.id == 'cycle').toList());
    expect(AxFlow.solve(isolated, live).values, everyElement(0));
    final noSink = base.copyWith(
        nodes: base.nodes
            .map((n) => n.id == 't' ? n.copyWith(props: const {}) : n)
            .toList());
    expect(AxFlow.solve(noSink, live).values, everyElement(0));
  });
  test('router: orthogonal, actual ports, outward leads and obstacle clearance',
      () {
    final a = AxNode(id: 'a', kind: AxKind.valve, position: Offset.zero);
    final b =
        AxNode(id: 'b', kind: AxKind.pump, position: const Offset(400, 80));
    final obstacle =
        AxNode(id: 'block', kind: AxKind.tank, position: const Offset(200, 40));
    final e = pipe('e', 'a', 'b');
    final doc = AxDocument(nodes: [a, b, obstacle], edges: [e]);
    final route = AxRouter.route(doc, e);
    expect(route.first, a.position + a.port('out')!.offset);
    expect(route.last, b.position + b.port('in')!.offset);
    for (var i = 1; i < route.length; i++) {
      final p = route[i - 1], q = route[i];
      expect(p.dx == q.dx || p.dy == q.dy, isTrue);
      for (var t = 0.0; t <= 1; t += .05) {
        expect(obstacle.bounds.contains(Offset.lerp(p, q, t)!), isFalse);
      }
    }
    for (final edge in demoPlant().edges) {
      final points = AxRouter.route(demoPlant(), edge);
      for (var i = 1; i < points.length; i++) {
        expect(
            points[i].dx == points[i - 1].dx ||
                points[i].dy == points[i - 1].dy,
            isTrue);
      }
    }
  });
  test(
      'controller: edits, grouped previews, undo redo and saved-document dirty',
      () {
    final c = AxController(document: series());
    addTearDown(c.dispose);
    expect(c.isDirty, isFalse);
    c.select(['v']);
    c.nudgeSelection(const Offset(20, 0));
    expect(c.isDirty, isTrue);
    c.markSaved();
    expect(c.isDirty, isFalse);
    c.undo();
    expect(c.isDirty, isTrue);
    c.redo();
    expect(c.isDirty, isFalse);
    final before = c.document;
    c.beginGesture();
    c.preview(c.movedDocument(before, const Offset(20, 0)));
    c.preview(c.movedDocument(before, const Offset(60, 0)));
    c.endGesture();
    c.undo();
    expect(c.document, before);
    c.redo();
    expect(
        c.document.node('v')!.position.dx, before.node('v')!.position.dx + 60);
    c.removeSelection();
    expect(c.document.node('v'), isNull);
    expect(
        c.document.edges.any((e) => e.fromId == 'v' || e.toId == 'v'), isFalse);
    c.undo();
    expect(c.document.node('v'), isNotNull);
    c.load(series());
    expect(c.selection, isEmpty);
    expect(c.canUndo, isFalse);
    expect(c.isDirty, isFalse);
  });
  test(
      'controller: duplicates connected selection in one undo and preserves live isolation',
      () {
    final c = AxController(document: series());
    addTearDown(c.dispose);
    var serial = 0;
    c.idFactory = () => 'copy${serial++}';
    c.select(['v', 'p']);
    final original = c.document;
    c.duplicateSelection();
    expect(c.document.nodes.length, 6);
    expect(c.document.edges.length, 4);
    expect(c.selection.length, 2);
    c.undo();
    expect(c.document, original);
    var structural = 0, repaints = 0;
    c.addListener(() => structural++);
    c.liveChanges.addListener(() => repaints++);
    c.setLive(live);
    c.patchLive({'v': const AxLive(position: 1)});
    expect(structural, 0);
    expect(repaints, 2);
  });
  test('viewport: inverse, focal zoom, fit and focus math', () {
    const v = AxViewport(scale: 2.5, offset: Offset(-30, 70));
    const p = Offset(93, -15);
    expect(v.toPlan(v.toScreen(p)), p);
    final c = AxController(document: series());
    addTearDown(c.dispose);
    c.attachSize(const Size(1000, 600));
    c.setViewport(v);
    const focal = Offset(250, 170);
    final plan = c.viewport.toPlan(focal);
    c.zoomBy(2, focal: focal);
    expect(c.viewport.toPlan(focal), plan);
    c.fit(animate: false, padding: const EdgeInsets.all(64));
    final b = c.document.contentBounds;
    expect(c.viewport.toScreen(b.topLeft).dx, greaterThanOrEqualTo(64));
    expect(c.viewport.toScreen(b.bottomRight).dx, lessThanOrEqualTo(936));
  });
  test('flow: 300 nodes / 400 edges timing (warm solver)', () {
    final nodes = <AxNode>[
      AxNode(
          id: 'source', kind: AxKind.terminal, props: const {'role': 'source'}),
      for (var i = 0; i < 298; i++) AxNode(id: 'n$i', kind: AxKind.junction),
      AxNode(id: 'sink', kind: AxKind.terminal, props: const {'role': 'sink'})
    ];
    final edges = <AxEdge>[
      pipe('first', 'source', 'n0', fromPort: 'p', toPort: 'l'),
      for (var i = 0; i < 297; i++)
        pipe('e$i', 'n$i', 'n${i + 1}', fromPort: 'r', toPort: 'l'),
      pipe('last', 'n297', 'sink', fromPort: 'r', toPort: 'p'),
      for (var i = 0; i < 101; i++)
        pipe('skip$i', 'n$i', 'n${i + 2}', fromPort: 'r', toPort: 'l')
    ];
    final doc = AxDocument(nodes: nodes, edges: edges);
    for (var i = 0; i < 30; i++) {
      AxFlow.solve(doc, {});
    }
    final watch = Stopwatch()..start();
    for (var i = 0; i < 100; i++) {
      AxFlow.solve(doc, {});
    }
    watch.stop();
    // Debug VM is slower than production; retain the measured evidence.
    final micros = watch.elapsedMicroseconds / 100;
    // ignore: avoid_print
    print('Flow 300/400: ${micros.toStringAsFixed(0)} µs/solve (debug VM)');
    expect(micros, lessThan(4000));
  });
}
