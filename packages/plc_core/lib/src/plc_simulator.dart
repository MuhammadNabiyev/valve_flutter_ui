/// The virtual CPU: runs the SCL program in a fixed cycle against the field model and a Modbus TCP server.
library;

import 'dart:async';
import 'dart:collection';
import 'dart:convert';

import 'field_model.dart';
import 'modbus_server.dart';
import 'rack.dart';
import 'scl_program.dart';
import 'scl_types.dart';

class IoEvent {
  final DateTime at;
  final Channel channel;
  final bool output;
  final bool value;
  IoEvent(this.channel, this.output, this.value) : at = DateTime.now();
}

class PlcSimulator {
  static const cycle = Duration(milliseconds: 20);
  static const registerCount = 6000;

  final Map<String, String> sources;
  late SclProgram program;
  late ArrayNode _hr;
  late IoImage io;
  final FieldModel field = FieldModel();
  List<RackModule> rack = const [];
  late final ModbusServer modbus;

  /// Newest first.
  final Queue<ModbusEvent> traffic = Queue();
  final Queue<IoEvent> ioLog = Queue();
  final Map<String, Channel> _channels = {};

  bool running = false;

  /// Set when the program stopped itself (division by zero, index error...).
  String? cpuError;
  int scans = 0;
  int scanMicros = 0;
  Timer? _timer;
  final Stopwatch _clock = Stopwatch();
  int _lastMs = 0;
  int _revision = -1;
  String _names = '';
  List<int> _lastIn = const [], _lastOut = const [];

  final _changes = StreamController<void>.broadcast();

  /// Fires after every scan while running.
  Stream<void> get onScan => _changes.stream;

  PlcSimulator(this.sources) {
    _build();
    modbus = ModbusServer(
      size: registerCount,
      read: (a) => register(a),
      write: (a, v) => (_hr.items[a] as Scalar).value = v,
      onEvent: _onModbus,
    );
  }

  void _build() {
    program = SclProgram(sources);
    _hr = program.db('DB_Modbus')['HR'] as ArrayNode;
    io = IoImage(program.host.inputs, program.host.outputs);
    _lastIn = List.of(io.inputs);
    _lastOut = List.of(io.outputs);
  }

  int register(int a) => (_hr.items[a] as Scalar).value as int;

  Future<void> listen(int port) => modbus.start(port);

  void _onModbus(ModbusEvent e) {
    // Polling reads would flood the log; the counter shows them instead.
    if (e.kind == 'read') return;
    // The server's heartbeat is a write every second, equally uninteresting.
    if (e.kind == 'write' && e.address == 20 && e.count == 1) return;
    traffic.addFirst(e);
    while (traffic.length > 300) {
      traffic.removeLast();
    }
  }

  // ---- CPU ---------------------------------------------------------------------------------------

  void run() {
    if (running) return;
    running = true;
    cpuError = null;
    _clock.start();
    _lastMs = _clock.elapsedMilliseconds;
    _timer = Timer.periodic(cycle, (_) {
      final now = _clock.elapsedMilliseconds;
      step(now - _lastMs);
      _lastMs = now;
    });
  }

  /// STOP: outputs drop, the program does not run, the field keeps living.
  void stop() {
    running = false;
    _timer?.cancel();
    _timer = null;
    io.outputs.fillRange(0, io.outputs.length, 0);
    field.tick(0.02, io);
    _logIo();
    _changes.add(null);
  }

  /// Power cycle. Retentive data (`DB_Config`) survives, everything else starts from zero.
  void restart() {
    stop();
    final kept = program.db('DB_Config');
    _build();
    copyNode(kept, program.db('DB_Config'));
    _revision = -1;
    run();
  }

  /// Advances plant and program by [ms]. Called by the timer, or directly from tests.
  void step(int ms) {
    program.host.now += ms;
    field.tick(ms / 1000, io);
    final w = Stopwatch()..start();
    try {
      program.scan();
    } catch (e) {
      cpuError = '$e';
      stop();
      return;
    }
    scanMicros = (scanMicros * 0.95 + w.elapsedMicroseconds * 0.05).round();
    scans++;
    final rev = register(10);
    if (rev != _revision || (scans % 25 == 0 && _readNames() != _names)) rewire();
    _logIo();
    _changes.add(null);
  }

  // ---- wiring ------------------------------------------------------------------------------------

  static const _nameBase = {'valve': (5000, 64), 'pump': (5400, 32), 'sensor': (5600, 64)};
  static const _fallback = {'valve': 'Klapan', 'pump': 'Nasos', 'sensor': 'Ötürücü'};

  String _readNames() =>
      [for (final (b, n) in _nameBase.values) for (var i = b; i < b + n * 6; i++) register(i)].join(',');

  String _tag(String kind, int slot) {
    final base = _nameBase[kind]!.$1 + (slot - 1) * 6;
    final bytes = [for (var i = 0; i < 6; i++) ...[register(base + i) >> 8, register(base + i) & 255]];
    final end = bytes.indexOf(0);
    final s = utf8.decode(end < 0 ? bytes : bytes.sublist(0, end), allowMalformed: true).trim();
    return s.isEmpty ? '${_fallback[kind]} $slot' : s;
  }

  void rewire() {
    _revision = register(10);
    _names = _readNames();
    final cfg = program.db('DB_Config');
    field.wire(cfg, _tag);
    rack = buildRack(field, cfg.get('DiEStopOk') as int);
    _channels.clear();
    for (final m in rack) {
      for (final c in m.channels) {
        if (c.used) _channels[c.address] = c;
      }
    }
  }

  void _logIo() {
    void diff(List<int> was, List<int> now, String area, bool output) {
      for (var b = 0; b < 64; b++) {
        var x = was[b] ^ now[b];
        while (x != 0) {
          final bit = x.bitLength - 1;
          x &= ~(1 << bit);
          final c = _channels['$area$b.$bit'];
          if (c != null) ioLog.addFirst(IoEvent(c, output, (now[b] >> bit) & 1 == 1));
        }
        was[b] = now[b];
      }
    }

    diff(_lastIn, io.inputs, 'I', false);
    diff(_lastOut, io.outputs, 'Q', true);
    while (ioLog.length > 300) {
      ioLog.removeLast();
    }
  }

  // ---- online view -------------------------------------------------------------------------------

  /// Watches one valve or pump block while it runs.
  void monitor(FieldDevice? d) {
    final host = program.host;
    host.trace.clear();
    final logic = program.db('DB_PlantLogic');
    switch (d) {
      case FieldValve():
        host.monitorBlock = program.blocks['FB_Valve'];
        host.monitorInstance = (logic['Valve'] as ArrayNode).at(d.slot) as StructNode;
      case FieldPump():
        host.monitorBlock = program.blocks['FB_Pump'];
        host.monitorInstance = (logic['Pump'] as ArrayNode).at(d.slot) as StructNode;
      default:
        host.monitorBlock = null;
        host.monitorInstance = null;
    }
  }

  Future<void> dispose() async {
    stop();
    await modbus.stop();
    await _changes.close();
  }
}
