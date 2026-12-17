// Headless simulator: the same virtual PLC without a window, for automated tests and servers.
//   dart run bin/plc_sim.dart --port 502 --control 5021 --program ../../plc/src
//
// Control (localhost only):
//   GET  /state                       everything the field and the CPU are doing
//   POST /valve/1?jammed=true         set any of: remote, localOpen, localClose, motorTripped, jammed,
//                                     openSwitchDead, closedSwitchDead, positionWireBroken, position
//   POST /pump/1?motorTripped=true    remote, localRun, motorTripped, contactorDead
//   POST /sensor/1?level=0.8          level, wireBroken
//   POST /plc?estop=true              estop, network, run
import 'dart:convert';
import 'dart:io';

import 'package:plc_core/plc_core.dart';

Future<void> main(List<String> args) async {
  String opt(String name, String fallback) {
    final i = args.indexOf('--$name');
    return i >= 0 && i + 1 < args.length ? args[i + 1] : fallback;
  }

  final dir = Directory(opt('program', '../../plc/src'));
  final files = dir.listSync().whereType<File>().where((f) => f.path.endsWith('.scl')).toList()
    ..sort((a, b) => a.path.compareTo(b.path));
  final plc = PlcSimulator({for (final f in files) f.uri.pathSegments.last: f.readAsStringSync()});
  final port = int.parse(opt('port', '502'));
  await plc.listen(port);
  plc.run();
  stdout.writeln('PLC RUN, Modbus TCP on port ${plc.modbus.port}, ${files.length} SCL files');

  final control = int.parse(opt('control', '0'));
  if (control == 0) return;
  final http = await HttpServer.bind(InternetAddress.loopbackIPv4, control);
  stdout.writeln('Control on http://127.0.0.1:$control');
  await for (final r in http) {
    try {
      final seg = r.uri.pathSegments, q = r.uri.queryParameters;
      if (r.method == 'POST') await _apply(plc, seg, q, port);
      r.response.headers.contentType = ContentType.json;
      r.response.write(jsonEncode(_state(plc)));
    } catch (e) {
      r.response.statusCode = 400;
      r.response.write(jsonEncode({'error': '$e'}));
    }
    await r.response.close();
  }
}

Future<void> _apply(PlcSimulator plc, List<String> seg, Map<String, String> q, int port) async {
  bool on(String k) => q[k] == 'true';
  T find<T extends FieldDevice>(List<T> l) => l.firstWhere((d) => '${d.slot}' == seg[1]);
  switch (seg[0]) {
    case 'valve':
      final v = find(plc.field.valves);
      if (q.containsKey('remote')) v.remote = on('remote');
      if (q.containsKey('localOpen')) v.localOpen = on('localOpen');
      if (q.containsKey('localClose')) v.localClose = on('localClose');
      if (q.containsKey('motorTripped')) v.motorTripped = on('motorTripped');
      if (q.containsKey('jammed')) v.jammed = on('jammed');
      if (q.containsKey('openSwitchDead')) v.openSwitchDead = on('openSwitchDead');
      if (q.containsKey('closedSwitchDead')) v.closedSwitchDead = on('closedSwitchDead');
      if (q.containsKey('positionWireBroken')) v.positionWireBroken = on('positionWireBroken');
      if (q.containsKey('position')) v.position = double.parse(q['position']!).clamp(0, 1);
    case 'pump':
      final p = find(plc.field.pumps);
      if (q.containsKey('remote')) p.remote = on('remote');
      if (q.containsKey('localRun')) p.localRun = on('localRun');
      if (q.containsKey('motorTripped')) p.motorTripped = on('motorTripped');
      if (q.containsKey('contactorDead')) p.contactorDead = on('contactorDead');
    case 'sensor':
      final s = find(plc.field.sensors);
      if (q.containsKey('level')) s.level = double.parse(q['level']!).clamp(0, 1);
      if (q.containsKey('wireBroken')) s.wireBroken = on('wireBroken');
    case 'plc':
      if (q.containsKey('estop')) plc.field.eStopPressed = on('estop');
      if (q.containsKey('run')) on('run') ? plc.run() : plc.stop();
      if (q.containsKey('restart')) plc.restart();
      if (q.containsKey('network')) on('network') ? await plc.listen(port) : await plc.modbus.stop();
    default:
      throw ArgumentError('unknown target ${seg[0]}');
  }
}

Map<String, Object?> _state(PlcSimulator plc) => {
      'running': plc.running,
      'error': plc.cpuError,
      'scans': plc.scans,
      'scanMicros': plc.scanMicros,
      'clients': plc.modbus.clientCount,
      'requests': plc.modbus.requests,
      'estop': plc.field.eStopPressed,
      'warnings': plc.program.host.warnings,
      'valves': [
        for (final v in plc.field.valves)
          {
            'slot': v.slot,
            'tag': v.tag,
            'position': double.parse(v.position.toStringAsFixed(3)),
            'direction': v.direction,
            'remote': v.remote,
            'outOpen': plc.io.output(v.cfg['DoOpen']!),
            'outClose': plc.io.output(v.cfg['DoClose']!),
          }
      ],
      'pumps': [
        for (final p in plc.field.pumps)
          {'slot': p.slot, 'tag': p.tag, 'contactor': p.contactor, 'speed': double.parse(p.speed.toStringAsFixed(3))}
      ],
      'sensors': [
        for (final s in plc.field.sensors) {'slot': s.slot, 'tag': s.tag, 'level': s.level}
      ],
      'io': [
        for (final e in plc.ioLog.take(20)) '${e.channel.address}=${e.value ? 1 : 0} ${e.channel.tag} ${e.channel.signal}'
      ],
      'rack': [for (final m in plc.rack) m.name],
    };
