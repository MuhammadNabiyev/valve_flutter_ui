import 'package:axin/axin.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'fixtures.dart';

Widget host(Widget child) => Directionality(
    textDirection: TextDirection.ltr,
    child: MediaQuery(
        data: const MediaQueryData(disableAnimations: true),
        child: Overlay(initialEntries: [OverlayEntry(builder: (_) => child)])));
Future<void> mount(WidgetTester tester, AxController c,
    {AxViewport? external, VoidCallback? empty}) async {
  await tester.pumpWidget(host(AxDiagram(
      controller: c,
      fitOnFirstLayout: false,
      externalViewport: external,
      onTapEmpty: (_) => empty?.call())));
  await tester.pump();
}

void main() {
  testWidgets('select, snapped node drag, delete, undo keyboard',
      (tester) async {
    final c = AxController(document: series(), mode: AxMode.edit);
    addTearDown(c.dispose);
    await mount(tester, c);
    await tester.tapAt(const Offset(160, -0 + 10));
    expect(c.selection, {'v'});
    await tester.dragFrom(const Offset(160, 10), const Offset(47, 43));
    await tester.pump();
    expect(c.document.node('v')!.position, const Offset(200, 40));
    await tester.sendKeyEvent(LogicalKeyboardKey.delete);
    await tester.pump();
    expect(c.document.node('v'), isNull);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyZ);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pump();
    expect(c.document.node('v'), isNotNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });
  testWidgets('connect exposed ports; undo is one step', (tester) async {
    final c = AxController(
        mode: AxMode.edit,
        document: AxDocument(nodes: [
          AxNode(id: 'a', kind: AxKind.valve, position: const Offset(140, 180)),
          AxNode(id: 'b', kind: AxKind.pump, position: const Offset(360, 180))
        ]));
    addTearDown(c.dispose);
    await mount(tester, c);
    await tester.dragFrom(const Offset(180, 180), const Offset(140, 0));
    await tester.pump();
    expect(c.document.edges, hasLength(1));
    final edge = c.document.edges.single;
    expect(edge.fromPort, 'out');
    expect(edge.toPort, 'in');
    c.undo();
    expect(c.document.edges, isEmpty);
    await tester.pumpWidget(const SizedBox.shrink());
  });
  testWidgets(
      'connection dropping on pipe inserts and splits junction atomically',
      (tester) async {
    final c = AxController(
        mode: AxMode.edit,
        document: AxDocument(nodes: [
          AxNode(id: 'a', kind: AxKind.valve, position: const Offset(100, 200)),
          AxNode(id: 'b', kind: AxKind.pump, position: const Offset(500, 200)),
          AxNode(
              id: 'c',
              kind: AxKind.valve,
              position: const Offset(300, 400),
              turns: 3)
        ], edges: [
          pipe('line', 'a', 'b')
        ]));
    addTearDown(c.dispose);
    await mount(tester, c);
    await tester.dragFrom(const Offset(300, 360), const Offset(0, -160));
    await tester.pump();
    expect(
        c.document.nodes.where((n) => n.kind == AxKind.junction), hasLength(1));
    expect(c.document.edges, hasLength(3));
    c.undo();
    expect(c.document.nodes, hasLength(3));
    expect(c.document.edges, hasLength(1));
    await tester.pumpWidget(const SizedBox.shrink());
  });
  testWidgets(
      'external viewport passes empty gestures through to underlying map',
      (tester) async {
    var mapTaps = 0, diagramTaps = 0;
    final c = AxController(
        document: AxDocument(nodes: [
      AxNode(id: 'a', kind: AxKind.valve, position: const Offset(200, 200))
    ]));
    addTearDown(c.dispose);
    const viewport = AxViewport(scale: 1.2, offset: Offset(40, 20));
    await tester.pumpWidget(host(Stack(children: [
      Positioned.fill(
          child: GestureDetector(
              behavior: HitTestBehavior.opaque, onTap: () => mapTaps++)),
      Positioned.fill(
          child: AxDiagram(
              controller: c,
              transparent: true,
              externalViewport: viewport,
              onTapNode: (_) => diagramTaps++))
    ])));
    await tester.tapAt(const Offset(600, 400));
    await tester.pump();
    expect(mapTaps, 1);
    await tester.tapAt(viewport.toScreen(const Offset(200, 210)));
    await tester.pump();
    expect(diagramTaps, 1);
    expect(mapTaps, 1);
    final before = c.viewport;
    await tester.dragFrom(const Offset(600, 400), const Offset(60, 50));
    expect(c.viewport, before);
    await tester.pumpWidget(const SizedBox.shrink());
  });
  testWidgets('palette drag copies payload at snapped point', (tester) async {
    final c = AxController(mode: AxMode.edit);
    addTearDown(c.dispose);
    final payload = AxNode(id: 'palette', kind: AxKind.valve, tag: 'KV-NEW');
    await tester.pumpWidget(host(Stack(children: [
      Positioned.fill(child: AxDiagram(controller: c, fitOnFirstLayout: false)),
      Positioned(
          left: 0,
          top: 0,
          child: Draggable<AxNode>(
              data: payload,
              feedback: const SizedBox(width: 40, height: 40),
              child: const SizedBox(
                  width: 60,
                  height: 60,
                  child: ColoredBox(color: Color(0xFFFFFFFF)))))
    ])));
    await tester.dragFrom(const Offset(20, 20), const Offset(257, 213));
    await tester.pump();
    expect(c.document.nodes, hasLength(1));
    expect(c.document.nodes.single.id, isNot('palette'));
    expect(c.document.nodes.single.position, const Offset(280, 240));
    expect(c.selection, {c.document.nodes.single.id});
    await tester.pumpWidget(const SizedBox.shrink());
  });
  testWidgets('boundary draft commits one undo and supports vertex editing',
      (tester) async {
    final c = AxController(mode: AxMode.boundary);
    addTearDown(c.dispose);
    await mount(tester, c);
    for (final p in const [
      Offset(100, 100),
      Offset(300, 100),
      Offset(300, 300)
    ]) {
      await tester.tapAt(p);
    }
    expect(c.document.boundary, isEmpty);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    expect(c.document.boundary, hasLength(3));
    expect(c.mode, AxMode.edit);
    c.undo();
    expect(c.document.boundary, isEmpty);
    expect(c.canUndo, isFalse);
    await tester.pumpWidget(const SizedBox.shrink());
  });
  testWidgets('live patches repaint without rebuilding parent widgets',
      (tester) async {
    final c = AxController(document: series());
    addTearDown(c.dispose);
    var builds = 0;
    await tester.pumpWidget(host(Builder(builder: (context) {
      builds++;
      return AxDiagram(controller: c, fitOnFirstLayout: false);
    })));
    final before = builds;
    c.patchLive({'v': const AxLive(position: .5)});
    await tester.pump();
    expect(builds, before);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });
  testWidgets('live semantics update without replacing the diagram widget',
      (tester) async {
    final semantics = tester.ensureSemantics();
    final c = AxController(
        document: AxDocument(nodes: [
      AxNode(
          id: 'v',
          kind: AxKind.valve,
          position: const Offset(200, 200),
          tag: 'KV-101',
          title: 'Test klapan')
    ]))
      ..setLive({'v': const AxLive(position: .5)});
    addTearDown(c.dispose);
    await mount(tester, c);
    String tree() =>
        tester
            .binding.renderViews.first.owner?.semanticsOwner?.rootSemanticsNode
            ?.toStringDeep() ??
        'No semantics tree';
    expect(tree(), contains('KV-101, Test klapan, Açıq, 50%'));
    c.patchLive({'v': const AxLive(online: false)});
    await tester.pump();
    expect(tree(), contains('KV-101, Test klapan, Əlaqə yoxdur'));
    await tester.pumpWidget(const SizedBox.shrink());
    semantics.dispose();
  });
  testWidgets('boundary first vertex can be dragged before committing',
      (tester) async {
    final c = AxController(
        mode: AxMode.boundary,
        document: const AxDocument(
            boundary: [Offset(100, 100), Offset(300, 100), Offset(300, 300)]));
    addTearDown(c.dispose);
    await mount(tester, c);
    await tester.dragFrom(const Offset(100, 100), const Offset(40, 20));
    expect(c.mode, AxMode.boundary);
    expect(c.document.boundary.first, const Offset(100, 100));
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    expect(c.document.boundary.first, const Offset(140, 120));
    c.undo();
    expect(c.document.boundary.first, const Offset(100, 100));
    await tester.pumpWidget(const SizedBox.shrink());
  });
  testWidgets('pipe segment drag stores orthogonal route and one undo entry',
      (tester) async {
    final doc = AxDocument(nodes: [
      AxNode(id: 'a', kind: AxKind.valve, position: const Offset(100, 200)),
      AxNode(id: 'b', kind: AxKind.pump, position: const Offset(500, 200))
    ], edges: [
      pipe('e', 'a', 'b')
    ]);
    final c = AxController(document: doc, mode: AxMode.edit);
    addTearDown(c.dispose);
    await mount(tester, c);
    await tester.dragFrom(const Offset(300, 200), const Offset(0, 65));
    await tester.pump();
    expect(c.document.edges.single.waypoints, isNotEmpty);
    final route = AxRouter.route(c.document, c.document.edges.single);
    expect(route.first, const Offset(140, 200));
    expect(route.last, const Offset(460, 200));
    for (var i = 1; i < route.length; i++) {
      expect(route[i].dx == route[i - 1].dx || route[i].dy == route[i - 1].dy,
          isTrue);
    }
    c.undo();
    expect(c.document, doc);
    expect(c.canUndo, isFalse);
    await tester.pumpWidget(const SizedBox.shrink());
  });
  testWidgets('wheel zoom preserves focal plan coordinate', (tester) async {
    final c = AxController();
    addTearDown(c.dispose);
    await mount(tester, c);
    const focal = Offset(200, 200);
    final before = c.viewport.toPlan(focal);
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: focal);
    tester.binding.handlePointerEvent(const PointerScrollEvent(
        position: focal, scrollDelta: Offset(0, -100)));
    await tester.pump();
    expect(c.viewport.scale, greaterThan(1));
    expect((c.viewport.toPlan(focal) - before).distance, lessThan(.0001));
    await mouse.removePointer();
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
