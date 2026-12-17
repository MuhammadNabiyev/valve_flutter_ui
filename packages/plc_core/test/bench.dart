import 'package:plc_core/plc_core.dart';
import 'scl_compile_test.dart' show plantSources;

/// Plays the plant server: writes registers the way the backend does and advances time.
class Bench {
  final PlcSimulator plc = PlcSimulator(plantSources());
  int _seq = 0, _beat = 0;
  bool serverAlive = true;

  ArrayNode get _hr => plc.program.db('DB_Modbus')['HR'] as ArrayNode;
  void w(int a, int v) => (_hr.items[a] as Scalar).value = v;
  int r(int a) => plc.register(a);

  void run(double seconds) {
    for (var t = 0; t < seconds * 1000; t += 20) {
      if (serverAlive && plc.scans % 50 == 0) w(20, ++_beat & 0xFFFF);
      plc.step(20);
    }
  }

  /// [valves]: kind per slot. Slot i uses DI (8+4i).., DO (2i).., AI 256+2i.
  int configure({List<int> valves = const [2], int pumps = 0, int permit = 0, int failSafe = 0, int travel = 100}) {
    for (var a = 3000; a < 4456; a++) {
      w(a, 0);
    }
    for (var i = 0; i < valves.length; i++) {
      final b = 3000 + i * 12, di = 8 + i * 4;
      final row = [valves[i], di, di + 1, di + 2, di + 3, i * 2, i * 2 + 1, 256 + i * 2, travel, failSafe, 5];
      for (var k = 0; k < row.length; k++) {
        w(b + k, row[k]);
      }
    }
    for (var i = 0; i < pumps; i++) {
      final b = 3800 + i * 12, di = 320 + i * 4;
      final row = [2, di, di + 1, di + 2, 200 + i, 256 + i * 2, 400 + i * 2, 30, 1, permit];
      for (var k = 0; k < row.length; k++) {
        w(b + k, row[k]);
      }
    }
    var sum = 0;
    for (var a = 3000; a < 4456; a++) {
      sum += r(a);
    }
    w(25, r(25) + 1);
    w(26, valves.length);
    w(27, pumps);
    w(28, 0);
    w(29, sum % 65536);
    w(30, 0);
    w(24, r(24) + 1);
    run(0.7);
    return r(9);
  }

  int valve(int i, int code, [int setpoint = 0]) {
    w(2000 + i * 4, setpoint);
    w(2001 + i * 4, code);
    w(2002 + i * 4, ++_seq);
    run(0.06);
    if (r(103 + i * 8) != _seq) throw StateError('valve did not acknowledge');
    return r(104 + i * 8);
  }

  int pump(int i, int code, [int speed = 1000]) {
    w(2300 + i * 4, speed);
    w(2301 + i * 4, code);
    w(2302 + i * 4, ++_seq);
    run(0.06);
    return r(704 + i * 8);
  }

  bool bit(int i, int b) => (r(100 + i * 8) >> b) & 1 == 1;
  int position(int i) => r(101 + i * 8);
  int fault(int i) => r(102 + i * 8);
}
