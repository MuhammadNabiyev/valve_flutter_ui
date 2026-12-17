/// The equipment at the other end of the wires: valves with motors and limit switches, pumps, transmitters.
/// It only sees PLC outputs and only answers through PLC inputs, exactly like the real plant.
library;

import 'dart:math';

import 'scl_types.dart';

const int kNotWired = 65535;

/// Siemens value of a broken 4-20 mA loop.
const int kWireBreak = 32767;

class IoImage {
  final List<int> inputs;
  final List<int> outputs;
  IoImage(this.inputs, this.outputs);

  static bool _bit(List<int> m, int a) => a != kNotWired && (m[a >> 3] >> (a & 7)) & 1 == 1;
  bool input(int a) => _bit(inputs, a);
  bool output(int a) => _bit(outputs, a);
  void setInput(int a, bool v) {
    if (a == kNotWired) return;
    final m = 1 << (a & 7);
    inputs[a >> 3] = v ? inputs[a >> 3] | m : inputs[a >> 3] & ~m;
  }

  void setAnalog(int byte, int raw) {
    if (byte == kNotWired) return;
    inputs[byte] = (raw >> 8) & 255;
    inputs[byte + 1] = raw & 255;
  }

  int analogOut(int byte) => byte == kNotWired ? 0 : (outputs[byte] << 8) | outputs[byte + 1];
}

/// Reads one row of `DB_Config` as plain numbers.
Map<String, int> _row(StructNode n) =>
    {for (var i = 0; i < n.items.length; i++) n.type.fields[i].name: (n.items[i] as Scalar).value as int};

sealed class FieldDevice {
  /// Slot in the PLC program, 1-based like the SCL arrays.
  final int slot;
  String tag;
  Map<String, int> cfg;
  FieldDevice(this.slot, this.tag, this.cfg);
  void tick(double dt, IoImage io, bool powered);

  /// Names of the injected faults that are active now.
  bool get hasInjectedFault;
  void clearFaults();
}

class FieldValve extends FieldDevice {
  /// Real mechanical position, 0 = closed, 1 = open.
  double position = 0;

  /// -1 closing, 0 standing, 1 opening. What the motor does, not what was asked.
  int direction = 0;

  bool remote = true;
  bool localOpen = false, localClose = false;

  // Faults that can be injected by hand.
  bool motorTripped = false;
  bool jammed = false;
  bool openSwitchDead = false, closedSwitchDead = false;
  bool positionWireBroken = false;

  FieldValve(super.slot, super.tag, super.cfg);

  bool get modulating => cfg['Kind'] == 2;
  bool get openLimit => position >= 0.998 && !openSwitchDead;
  bool get closedLimit => position <= 0.002 && !closedSwitchDead;

  @override
  void tick(double dt, IoImage io, bool powered) {
    var open = remote ? io.output(cfg['DoOpen']!) : localOpen;
    var close = remote ? io.output(cfg['DoClose']!) : localClose;
    // Both contactors at once is a short circuit: the breaker trips.
    if (open && close) motorTripped = true;
    if (motorTripped) open = close = false;
    final want = open ? 1 : (close ? -1 : 0);
    direction = 0;
    if (want != 0 && powered && !jammed) {
      final seconds = max(cfg['TravelTime']!, 1) / 10;
      final next = (position + want * dt / seconds).clamp(0.0, 1.0);
      if (next != position) direction = want;
      position = next;
    }
    io.setInput(cfg['DiOpen']!, openLimit);
    io.setInput(cfg['DiClosed']!, closedLimit);
    io.setInput(cfg['DiHealthy']!, !motorTripped);
    io.setInput(cfg['DiRemote']!, remote);
    io.setAnalog(cfg['AiPosition']!, positionWireBroken ? kWireBreak : (position * 27648).round());
  }

  @override
  bool get hasInjectedFault =>
      motorTripped || jammed || openSwitchDead || closedSwitchDead || positionWireBroken;

  @override
  void clearFaults() =>
      motorTripped = jammed = openSwitchDead = closedSwitchDead = positionWireBroken = false;
}

class FieldPump extends FieldDevice {
  double speed = 0;
  bool contactor = false;
  double _pullIn = 0;

  bool remote = true;
  bool localRun = false;

  bool motorTripped = false;
  bool contactorDead = false;

  FieldPump(super.slot, super.tag, super.cfg);

  bool get variableSpeed => cfg['Kind'] == 2;

  @override
  void tick(double dt, IoImage io, bool powered) {
    final ask = powered && (remote ? io.output(cfg['DoRun']!) : localRun) && !motorTripped && !contactorDead;
    _pullIn = ask ? _pullIn + dt : 0;
    contactor = _pullIn > 0.15;
    final target = !contactor
        ? 0.0
        : (variableSpeed && remote && cfg['AqSpeed'] != kNotWired
            ? (io.analogOut(cfg['AqSpeed']!) / 27648).clamp(0.0, 1.0)
            : 1.0);
    final step = dt / 2.5;
    speed = speed < target ? min(target, speed + step) : max(target, speed - step);
    io.setInput(cfg['DiRunning']!, contactor);
    io.setInput(cfg['DiHealthy']!, !motorTripped);
    io.setInput(cfg['DiRemote']!, remote);
    io.setAnalog(cfg['AiSpeed']!, (speed * 27648).round());
  }

  @override
  bool get hasInjectedFault => motorTripped || contactorDead;
  @override
  void clearFaults() => motorTripped = contactorDead = false;
}

class FieldSensor extends FieldDevice {
  /// 0..1 of the measuring range.
  double level = 0.5;
  double shown = 0.5;
  bool wireBroken = false;
  static final _rnd = Random(7);

  FieldSensor(super.slot, super.tag, super.cfg);

  @override
  void tick(double dt, IoImage io, bool powered) {
    final noisy = level + (_rnd.nextDouble() - 0.5) * 0.006;
    shown += (noisy - shown) * min(1, dt * 2);
    io.setAnalog(cfg['AiValue']!, wireBroken ? kWireBreak : (shown.clamp(0.0, 1.0) * 27648).round());
  }

  @override
  bool get hasInjectedFault => wireBroken;
  @override
  void clearFaults() => wireBroken = false;
}

/// All devices, rebuilt from `DB_Config` whenever the server loads a new list.
class FieldModel {
  final List<FieldValve> valves = [];
  final List<FieldPump> pumps = [];
  final List<FieldSensor> sensors = [];
  bool eStopPressed = false;
  int _eStopAddr = kNotWired;

  Iterable<FieldDevice> get all => [...valves, ...pumps, ...sensors];

  /// Keeps the mechanical state of devices that stay in their slot.
  void wire(StructNode config, String Function(String kind, int slot) tagOf) {
    _eStopAddr = config.get('DiEStopOk') as int;
    _sync<FieldValve>(valves, config['Valve'] as ArrayNode, (s, c) => FieldValve(s, tagOf('valve', s), c),
        (s) => tagOf('valve', s));
    _sync<FieldPump>(
        pumps, config['Pump'] as ArrayNode, (s, c) => FieldPump(s, tagOf('pump', s), c), (s) => tagOf('pump', s));
    _sync<FieldSensor>(sensors, config['Sensor'] as ArrayNode, (s, c) => FieldSensor(s, tagOf('sensor', s), c),
        (s) => tagOf('sensor', s));
  }

  void _sync<T extends FieldDevice>(
      List<T> list, ArrayNode rows, T Function(int, Map<String, int>) make, String Function(int) tag) {
    final old = {for (final d in list) d.slot: d};
    list.clear();
    for (var i = 0; i < rows.items.length; i++) {
      final cfg = _row(rows.items[i] as StructNode);
      if (cfg['Kind'] == 0) continue;
      final d = old[i + 1] ?? make(i + 1, cfg);
      d
        ..cfg = cfg
        ..tag = tag(i + 1);
      list.add(d);
    }
  }

  void tick(double dt, IoImage io) {
    io.setInput(_eStopAddr, !eStopPressed);
    // The button also cuts the motor supply, as the wiring guide requires: local control stops too.
    final powered = !eStopPressed;
    for (final d in valves) {
      d.tick(dt, io, powered);
    }
    for (final d in pumps) {
      d.tick(dt, io, powered);
    }
    for (final d in sensors) {
      d.tick(dt, io, powered);
    }
  }
}
