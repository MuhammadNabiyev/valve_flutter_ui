import 'dart:io';
import 'dart:ui' as ui;
import 'package:axin/axin.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'fixtures.dart';

const theme = AxTheme.dark;
Widget caption(String text,
        {double size = 13, Color? color, bool tag = false}) =>
    Text(text,
        style: theme.type(
            size: size, color: color, tag: tag, weight: tag ? 600 : 400));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    final loader = FontLoader('packages/axin/Archivo')
      ..addFont(rootBundle.load('packages/axin/assets/fonts/Archivo.ttf'));
    await loader.load();
  });
  Future<void> capture(
      WidgetTester tester, String name, Size size, Widget child) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    final key = GlobalKey();
    await tester.pumpWidget(Directionality(
        textDirection: TextDirection.ltr,
        child: MediaQuery(
            data: const MediaQueryData(disableAnimations: true),
            child: RepaintBoundary(
                key: key,
                child: ColoredBox(color: theme.canvas, child: child)))));
    await tester.pump(const Duration(milliseconds: 250));
    // Renders are decoded on a real thread, outside of the fake clock: every step of it needs a turn of both.
    for (var i = 0; i < 12; i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 40)));
      await tester.pump();
    }
    final boundary =
        key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    await tester.runAsync(() async {
      final image = await boundary.toImage(pixelRatio: 1.5),
          bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      final dir = Directory('test/out')..createSync(recursive: true);
      await File('${dir.path}/$name.png')
          .writeAsBytes(bytes!.buffer.asUint8List());
      image.dispose();
    });
    await tester.pumpWidget(const SizedBox.shrink());
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  }

  testWidgets('render demo plant with bundled Archivo', (tester) async {
    final c = AxController(document: demoPlant())..setLive(demoLive());
    await capture(
        tester,
        'plant',
        const Size(1500, 940),
        Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Padding(
              padding: const EdgeInsets.fromLTRB(36, 28, 36, 12),
              child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                caption('Dövriyyə sistemi', size: 24, tag: true),
                const Spacer(),
                caption('Demo plan · Su təchizatı', color: theme.text3)
              ])),
          Expanded(
              child: Stack(children: [
            Positioned.fill(
                child: AxDiagram(
                    controller: c, showGrid: false, reducedMotion: true)),
            Positioned(right: 36, bottom: 24, child: AxMinimap(controller: c))
          ])),
          Padding(
              padding: const EdgeInsets.fromLTRB(36, 4, 36, 24),
              child: Row(children: [
                for (final entry in [
                  ('Açıq', theme.open),
                  ('Bağlı', theme.closed),
                  ('Açılır', theme.moving),
                  ('Nasazlıq', theme.fault),
                  ('Əlaqə yoxdur', theme.offline)
                ])
                  Padding(
                      padding: const EdgeInsets.only(right: 28),
                      child: Row(children: [
                        Container(width: 7, height: 7, color: entry.$2),
                        const SizedBox(width: 8),
                        caption(entry.$1, color: entry.$2)
                      ]))
              ])),
        ]));
    c.dispose();
  });
  testWidgets('render every symbol and valve style in every state',
      (tester) async {
    const states = <(String, AxLive)>[
      ('Bağlı', AxLive(position: 0, value: 0)),
      ('35%', AxLive(position: .35, value: .35)),
      ('Açıq', AxLive(position: 1, value: 1, running: true)),
      (
        'Açılır',
        AxLive(
            position: .55, motion: AxMotion.opening, target: 1, running: true)
      ),
      ('Bağlanır', AxLive(position: .55, motion: AxMotion.closing, target: 0)),
      ('Nasazlıq', AxLive(position: .4, fault: true)),
      ('Yerli', AxLive(position: .8, local: true)),
      ('Kilidli', AxLive(position: 0, interlocked: true)),
      ('Offline', AxLive(online: false)),
      ('Gözlənilir', AxLive(position: .2, pending: true, target: 1)),
      ('Xəbərdarlıq', AxLive(position: .8, warning: true)),
    ];
    final rows = <(String, AxKind, Map<String, Object?>)>[
      for (final style in AxValveStyle.values)
        (style.name, AxKind.valve, {'style': style.name}),
      for (final kind in AxKind.values.where((k) => k != AxKind.valve))
        (kind.name, kind, {'letters': 'PT', 'unit': 'bar'}),
    ];
    await capture(
        tester,
        'symbols',
        const Size(1540, 1870),
        Padding(
            padding: const EdgeInsets.all(28),
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              caption('Avadanlıq · Simvol kitabxanası', size: 24, tag: true),
              const SizedBox(height: 24),
              Row(children: [
                const SizedBox(width: 140),
                for (final state in states)
                  SizedBox(
                      width: 120,
                      child: Center(
                          child:
                              caption(state.$1, size: 12, color: theme.text2)))
              ]),
              const SizedBox(height: 8),
              for (final row in rows)
                SizedBox(
                    height: 130,
                    child: DecoratedBox(
                        decoration: BoxDecoration(
                            border:
                                Border(top: BorderSide(color: theme.hairline))),
                        child: Row(children: [
                          SizedBox(
                              width: 140,
                              child: caption(row.$1,
                                  tag: true, color: theme.text2)),
                          for (final state in states)
                            SizedBox(
                                width: 120,
                                child: Center(
                                    child: AxSymbol(
                                        kind: row.$2,
                                        props: row.$3,
                                        live: state.$2,
                                        size: 82))),
                        ]))),
            ])));
  });
  testWidgets('render signature field valve and pump gallery', (tester) async {
    const samples = <(String, AxLive, AxValveStyle)>[
      ('Bağlı · 0%', AxLive(position: 0), AxValveStyle.gate),
      ('Qismən açıq · 35%', AxLive(position: .35), AxValveStyle.gate),
      ('Açıq · 100%', AxLive(position: 1), AxValveStyle.gate),
      (
        'Açılır · Hədəf 100%',
        AxLive(
            position: .58, motion: AxMotion.opening, target: 1, pending: true),
        AxValveStyle.gate
      ),
      (
        'Nasazlıq · Kürəvi',
        AxLive(position: .35, fault: true),
        AxValveStyle.ball
      ),
      (
        'Yerli idarə · Kəpənək',
        AxLive(position: .65, local: true),
        AxValveStyle.butterfly
      ),
      (
        'Kilidlənib · Qlobus',
        AxLive(position: .4, interlocked: true),
        AxValveStyle.globe
      ),
      ('Əlaqə yoxdur', AxLive(online: false), AxValveStyle.gate),
    ];
    await capture(
        tester,
        'field',
        const Size(1200, 1020),
        Padding(
            padding: const EdgeInsets.all(32),
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              caption('Sahə avadanlığı', size: 24, tag: true),
              const SizedBox(height: 24),
              for (var row = 0; row < 2; row++)
                Row(children: [
                  for (final sample in samples.skip(row * 4).take(4))
                    SizedBox(
                        width: 284,
                        height: 316,
                        child: Column(children: [
                          AxFieldValve(
                              live: sample.$2, style: sample.$3),
                          const SizedBox(height: 10),
                          caption(sample.$1, color: theme.text2),
                        ]))
                ]),
              Container(height: 1, color: theme.hairline),
              const SizedBox(height: 24),
              Row(children: [
                for (final l in [
                  const AxLive(),
                  const AxLive(running: true),
                  const AxLive(fault: true),
                  const AxLive(running: true, local: true, interlocked: true)
                ])
                  SizedBox(
                      width: 284,
                      child: Column(children: [
                        AxFieldPump(live: l),
                        const SizedBox(height: 10),
                        caption(l.stateText, color: theme.text2)
                      ]))
              ]),
            ])));
  });
  testWidgets('render transparent map overlay, crossing and rotated labels',
      (tester) async {
    final doc = AxDocument(nodes: [
      AxNode(
          id: 'source',
          kind: AxKind.terminal,
          position: const Offset(100, 300),
          tag: 'SU',
          title: 'Təchizat',
          props: const {'role': 'source'}),
      AxNode(
          id: 'sink',
          kind: AxKind.terminal,
          position: const Offset(860, 300),
          turns: 2,
          tag: 'ÇIXIŞ',
          title: 'İstehlak',
          props: const {'role': 'sink'}),
      AxNode(
          id: 'filter',
          kind: AxKind.filter,
          position: const Offset(300, 300),
          tag: 'F-201',
          title: 'Torlu filtr'),
      AxNode(
          id: 'hx',
          kind: AxKind.exchanger,
          position: const Offset(580, 300),
          tag: 'HX-201',
          title: 'İstilik dəyişdiricisi'),
      AxNode(
          id: 'steam',
          kind: AxKind.terminal,
          position: const Offset(460, 90),
          turns: 1,
          title: 'Buxar',
          props: const {'role': 'source'}),
      AxNode(
          id: 'tank',
          kind: AxKind.tank,
          position: const Offset(460, 580),
          tag: 'TK-201',
          title: 'Proses çəni'),
      AxNode(
          id: 'valve',
          kind: AxKind.valve,
          position: const Offset(740, 510),
          turns: 1,
          tag: 'KV-201',
          title: 'Şaquli klapan'),
      AxNode(id: 'j', kind: AxKind.junction, position: const Offset(740, 300)),
    ], edges: [
      pipe('a', 'source', 'filter', fromPort: 'p'),
      pipe('cross', 'filter', 'hx'),
      pipe('b', 'hx', 'j', toPort: 'l'),
      pipe('c', 'j', 'sink', fromPort: 'r', toPort: 'p'),
      pipe('steam', 'steam', 'tank',
          fromPort: 'p', toPort: 't', medium: AxMedium.steam),
      pipe('branch', 'j', 'valve', fromPort: 'b'),
      pipe('return', 'valve', 'tank', toPort: 'r'),
    ]);
    final c = AxController(document: doc)
      ..setLive({
        'valve': const AxLive(position: .65, local: true),
        'tank': const AxLive(value: .42)
      });
    await capture(
        tester,
        'overlay',
        const Size(1400, 1040),
        Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Padding(
              padding: const EdgeInsets.all(32),
              child: caption('Xəritə üzərində · Demo', size: 24, tag: true)),
          Expanded(
              child: Stack(fit: StackFit.expand, children: [
            CustomPaint(painter: _MapBackdrop()),
            AxDiagram(
                controller: c,
                transparent: true,
                externalViewport:
                    const AxViewport(scale: 1.25, offset: Offset(80, 20)),
                reducedMotion: true)
          ])),
        ]));
    c.dispose();
  });
}

class _MapBackdrop extends CustomPainter {
  @override
  void paint(Canvas c, Size size) {
    c.drawRect(Offset.zero & size, Paint()..color = const Color(0xFF192122));
    final road = Paint()
      ..color = const Color(0xFF354042)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 20;
    c.drawPath(
        Path()
          ..moveTo(0, 170)
          ..lineTo(400, 170)
          ..lineTo(720, 740)
          ..lineTo(size.width, 740),
        road);
    c.drawLine(Offset(size.width * .78, 0),
        Offset(size.width * .78, size.height), road..strokeWidth = 13);
    final parcel = Paint()
      ..color = const Color(0xFF455052)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    for (var x = 40.0; x < size.width; x += 180) {
      for (var y = 60.0; y < size.height; y += 220) {
        c.drawRect(Rect.fromLTWH(x, y, 120, 140), parcel);
      }
    }
  }

  @override
  bool shouldRepaint(_MapBackdrop oldDelegate) => false;
}
