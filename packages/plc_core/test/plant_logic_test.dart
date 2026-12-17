import 'package:plc_core/plc_core.dart';
import 'package:test/test.dart';
import 'bench.dart';

void main() {
  late Bench b;
  setUp(() {
    b = Bench()..run(1);
  });
  FieldValve v(int i) => b.plc.field.valves[i];

  test('an empty PLC identifies itself and has no configuration', () {
    expect(b.r(0), 0x5643);
    expect(b.r(10), 0);
    expect((b.r(3) >> 2) & 1, 1, reason: 'server heartbeat is seen');
  });

  test('configuration is accepted, a damaged one is refused', () {
    expect(b.configure(), 1);
    expect(b.r(10), 1);
    b.w(3008, 77);
    b.w(24, b.r(24) + 1);
    b.run(0.1);
    expect(b.r(9), 4, reason: 'checksum');
  });

  test('opens fully in the travel time and stops on the limit switch', () {
    b.configure(travel: 50);
    b.run(0.2);
    expect(b.bit(0, 1), isTrue);
    expect(b.valve(0, 1), 1);
    b.run(2.5);
    expect(b.bit(0, 2), isTrue, reason: 'opening');
    expect(b.position(0), inInclusiveRange(450, 560));
    b.run(3.5);
    expect(b.bit(0, 0), isTrue);
    expect(b.bit(0, 2), isFalse);
    expect(b.plc.io.output(0), isFalse);
    expect(b.position(0), 1000);
  });

  test('goes to a position and stays inside the deadband', () {
    b.configure(travel: 100);
    b.valve(0, 3, 370);
    b.run(8);
    expect(b.position(0), closeTo(370, 6));
    expect(b.bit(0, 2) || b.bit(0, 3), isFalse);
    b.valve(0, 3, 120);
    b.run(6);
    expect(b.position(0), closeTo(120, 6));
  });

  test('a simple open/close valve refuses a position', () {
    b.configure(valves: [1]);
    expect(b.valve(0, 3, 500), 5);
  });

  test('reversing pauses the motor and never energises both contactors', () {
    b.configure(travel: 100);
    b.valve(0, 1);
    b.run(3);
    b.valve(0, 2);
    var off = 0, seenClose = false;
    for (var i = 0; i < 100; i++) {
      final open = b.plc.io.output(0), close = b.plc.io.output(1);
      expect(open && close, isFalse);
      if (!open && !close && !seenClose) off += 20;
      if (close) seenClose = true;
      b.run(0.02);
    }
    expect(seenClose, isTrue);
    expect(off, greaterThanOrEqualTo(480));
    expect(v(0).motorTripped, isFalse);
  });

  test('stop holds the valve where it is', () {
    b.configure(travel: 100);
    b.valve(0, 1);
    b.run(4);
    b.valve(0, 4);
    final p = b.position(0);
    b.run(3);
    expect(b.position(0), closeTo(p, 8));
  });

  test('a jammed valve times out, refuses commands, and recovers after reset', () {
    b.configure(travel: 40);
    v(0).jammed = true;
    b.valve(0, 1);
    b.run(9);
    expect(b.fault(0), 1);
    expect(b.plc.io.output(0), isFalse);
    expect(b.valve(0, 1), 4);
    v(0).jammed = false;
    expect(b.valve(0, 5), 1);
    expect(b.fault(0), 0);
    b.valve(0, 1);
    b.run(5);
    expect(b.bit(0, 0), isTrue);
  });

  test('motor trip stops the motor and comes back if reset too early', () {
    b.configure();
    b.valve(0, 1);
    b.run(2);
    v(0).motorTripped = true;
    b.run(0.1);
    expect(b.fault(0), 3);
    expect(b.plc.io.output(0), isFalse);
    b.valve(0, 5);
    expect(b.fault(0), 3);
  });

  test('a broken position wire is a fault, not zero percent', () {
    b.configure();
    v(0).positionWireBroken = true;
    b.run(0.1);
    expect(b.fault(0), 4);
    expect(b.bit(0, 8), isFalse);
  });

  test('local mode refuses remote commands and drops the outputs', () {
    b.configure();
    b.valve(0, 1);
    b.run(1);
    v(0).remote = false;
    b.run(0.1);
    expect(b.plc.io.output(0), isFalse);
    expect(b.bit(0, 5), isTrue);
    expect(b.valve(0, 1), 2);
    v(0).localOpen = true;
    final p = b.position(0);
    b.run(1);
    expect(b.position(0), greaterThan(p + 50), reason: 'a move made by hand is still reported');
  });

  test('emergency stop stops everything; nothing restarts by itself', () {
    b.configure(valves: [2, 2]);
    b.valve(0, 1);
    b.valve(1, 1);
    b.run(1);
    b.plc.field.eStopPressed = true;
    b.run(0.1);
    expect(b.plc.io.output(0) || b.plc.io.output(2), isFalse);
    expect(b.valve(0, 1), 3);
    b.plc.field.eStopPressed = false;
    b.run(2);
    expect(b.bit(0, 2), isFalse);
  });

  test('emergency stop cuts the motor supply, so local control stops too, without a false fault', () {
    b.configure(valves: [2]);
    final v = b.plc.field.valves.first..remote = false;
    v.localOpen = true;
    b.run(1);
    expect(v.direction, 1);
    b.plc.field.eStopPressed = true;
    b.run(0.1);
    final p = v.position;
    b.run(2);
    expect(v.direction, 0);
    expect(v.position, p);
    expect(b.plc.register(102), 0, reason: 'no fault code');
  });

  test('losing the server closes fail-safe valves and leaves the others', () {
    b.configure(failSafe: 1, travel: 50);
    b.valve(0, 1);
    b.run(6);
    expect(b.bit(0, 0), isTrue);
    b.serverAlive = false;
    b.run(4);
    expect(b.bit(0, 0), isTrue, reason: 'still within the 5 s window');
    b.run(8);
    expect(b.bit(0, 1), isTrue);
  });

  test('a pump needs its valve open, and stops when it closes', () {
    b.configure(pumps: 1, permit: 1, travel: 50);
    b.run(0.2);
    expect(b.pump(0, 1), 6);
    b.valve(0, 1);
    b.run(6);
    expect(b.pump(0, 1, 600), 1);
    b.run(4);
    expect(b.r(700) & 1, 1);
    expect(b.r(701), closeTo(600, 3));
    b.valve(0, 2);
    b.run(6);
    expect(b.r(700) & 1, 0);
  });

  test('a dead contactor is reported as missing feedback', () {
    b.configure(pumps: 1);
    b.plc.field.pumps[0].contactorDead = true;
    b.pump(0, 1);
    b.run(4);
    expect(b.r(702), 5);
  });

  test('configuration is refused while something moves', () {
    b.configure();
    b.valve(0, 1);
    b.run(1);
    expect(b.configure(), 2);
  });

  test('configuration survives a power cycle, commands do not', () {
    b.configure(travel: 100);
    b.valve(0, 1);
    b.run(1);
    b.plc.restart();
    b.plc.stop();
    b.run(1);
    expect(b.r(10), 1);
    expect(b.bit(0, 2), isFalse);
  });

  test('64 valves run together within the cycle', () {
    expect(b.configure(valves: List.filled(64, 2), travel: 60), 1);
    for (var i = 0; i < 64; i++) {
      b.valve(i, 1);
    }
    b.run(8);
    for (var i = 0; i < 64; i++) {
      expect(b.bit(i, 0), isTrue, reason: 'valve ${i + 1}');
    }
    print('64 valves: ${b.plc.scanMicros} us per scan, rack of ${b.plc.rack.length} modules');
    expect(b.plc.program.host.warnings, isEmpty);
  });
}
