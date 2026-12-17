import 'package:axin/axin.dart';

AxEdge pipe(String id, String from, String to,
        {String fromPort = 'out',
        String toPort = 'in',
        AxMedium medium = AxMedium.water,
        List<Offset> points = const []}) =>
    AxEdge(
        id: id,
        fromId: from,
        fromPort: fromPort,
        toId: to,
        toPort: toPort,
        medium: medium,
        waypoints: points);

AxDocument demoPlant() => AxDocument(nodes: [
      AxNode(
          id: 'z',
          kind: AxKind.zone,
          position: const Offset(735, 385),
          size: const Size(1210, 610),
          title: 'Dövriyyə sistemi · Demo'),
      AxNode(
          id: 't1',
          kind: AxKind.tank,
          position: const Offset(220, 400),
          tag: 'TK-101',
          title: 'Təchizat çəni'),
      AxNode(
          id: 't2',
          kind: AxKind.tank,
          position: const Offset(1260, 400),
          tag: 'TK-102',
          title: 'Qəbul çəni'),
      AxNode(
          id: 'p1',
          kind: AxKind.pump,
          position: const Offset(420, 280),
          tag: 'P-101',
          title: 'Əsas nasos'),
      AxNode(
          id: 'p2',
          kind: AxKind.pump,
          position: const Offset(420, 560),
          tag: 'P-102',
          title: 'Ehtiyat nasos'),
      for (var i = 0; i < 6; i++)
        AxNode(
            id: 'v$i',
            kind: AxKind.valve,
            position: Offset(640.0 + i % 3 * 240, i < 3 ? 280 : 560),
            tag: 'KV-${101 + i}',
            title: [
              'Buxar girişi',
              'Tənzimləyici',
              'Çıxış klapanı',
              'Ehtiyat xətt',
              'Keçid klapanı',
              'Təhlükəsizlik'
            ][i],
            props: {'style': AxValveStyle.values[i % 4].name}),
      AxNode(id: 'j1', kind: AxKind.junction, position: const Offset(760, 280)),
      AxNode(
          id: 'j2', kind: AxKind.junction, position: const Offset(1000, 560)),
      AxNode(
          id: 'pt',
          kind: AxKind.sensor,
          position: const Offset(760, 180),
          tag: 'PT-101',
          title: 'Çıxış təzyiqi',
          props: const {'letters': 'PT', 'unit': 'bar'}),
      AxNode(
          id: 'ft',
          kind: AxKind.sensor,
          position: const Offset(1000, 460),
          tag: 'FT-102',
          title: 'Axın sərfi',
          props: const {'letters': 'FT', 'unit': 'm³/h'}),
    ], edges: [
      pipe('a', 't1', 'p1', fromPort: 'rt'),
      pipe('b', 't1', 'p2', fromPort: 'rb'),
      pipe('c', 'p1', 'v0'),
      pipe('d', 'v0', 'j1', toPort: 'l'),
      pipe('e', 'j1', 'v1', fromPort: 'r'),
      pipe('f', 'v1', 'v2'),
      pipe('g', 'v2', 't2', toPort: 'lt'),
      pipe('h', 'p2', 'v3'),
      pipe('i', 'v3', 'v4'),
      pipe('j', 'v4', 'j2', toPort: 'l'),
      pipe('k', 'j2', 'v5', fromPort: 'r'),
      pipe('l', 'v5', 't2', toPort: 'lb'),
      pipe('m', 'j1', 'pt', fromPort: 't', toPort: 'p'),
      pipe('n', 'j2', 'ft', fromPort: 't', toPort: 'p'),
    ], boundary: const [
      Offset(80, 40),
      Offset(1380, 40),
      Offset(1420, 100),
      Offset(1420, 740),
      Offset(80, 740)
    ]);

Map<String, AxLive> demoLive() => {
      't1': const AxLive(value: .72),
      't2': const AxLive(value: .36),
      'p1': const AxLive(running: true, speed: .8),
      'p2': const AxLive(),
      'v0': const AxLive(position: 1, openLimit: true),
      'v1': const AxLive(position: .75),
      'v2': const AxLive(position: .35, motion: AxMotion.opening, target: 1),
      'v3': const AxLive(position: 0, closedLimit: true),
      'v4': const AxLive(position: .65, fault: true),
      'v5': const AxLive(online: false, local: true, interlocked: true),
      'pt': const AxLive(valueText: '4.2 bar'),
      'ft': const AxLive(valueText: '0.0 m³/h'),
    };

AxDocument series({bool tanks = false, bool cycle = false}) =>
    AxDocument(nodes: [
      AxNode(
          id: 's',
          kind: tanks ? AxKind.tank : AxKind.terminal,
          props: const {'role': 'source'}),
      AxNode(id: 'v', kind: AxKind.valve, position: const Offset(160, 0)),
      AxNode(id: 'p', kind: AxKind.pump, position: const Offset(320, 0)),
      AxNode(
          id: 't',
          kind: tanks ? AxKind.tank : AxKind.terminal,
          position: const Offset(480, 0),
          props: const {'role': 'sink'}),
    ], edges: [
      pipe('a', 's', 'v', fromPort: tanks ? 'r' : 'p'),
      pipe('b', 'v', 'p'),
      pipe('c', 'p', 't', toPort: tanks ? 'l' : 'p'),
      if (cycle) pipe('cycle', 'p', 'v')
    ]);
