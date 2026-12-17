import 'dart:async';
import 'dart:io';
import 'package:axin/axin.dart';
import 'package:flutter/foundation.dart';
import 'package:plc_core/plc_core.dart';
import 'package:vc_ui/vc_ui.dart';

/// Ardıcıllıqdakı bir hadisə: serverdən gələn əmr, PLC-nin çıxışı və ya sahədən gələn siqnal.
enum EventKind { command, output, input, link }

class BenchEvent {
  BenchEvent(this.at, this.kind, this.text, {this.tag = '', this.address = '', this.on = false, this.device});
  final DateTime at;
  final EventKind kind;
  final String text, tag, address;
  final bool on;
  final FieldDevice? device;
}

/// PLC-nin özünün avadanlıq haqqında dediyi. Sahədəki həqiqətdən fərqli ola bilər: nasazlıq məhz budur.
class PlcView {
  const PlcView({required this.fault, required this.interlocked, required this.motion, required this.target, required this.ready});
  final int fault;
  final bool interlocked, ready;
  final AxMotion motion;
  final double? target;

  static const valveFaults = {1: 'vaxtında son vəziyyətə çatmadı', 2: 'hər iki son açar işləyir', 3: 'mühərrik mühafizəsi işləyib', 4: 'mövqe siqnalı yoxdur'};
  static const pumpFaults = {3: 'mühərrik mühafizəsi işləyib', 5: 'kontaktordan cavab gəlmədi', 6: 'işləyərkən əks əlaqə itdi'};
}

/// Simulyatorun vəziyyəti. PLC 20 ms-də bir skan edir, ekran isə saniyədə 20 dəfə təzələnir.
class Bench extends ChangeNotifier {
  Bench(this.sim, {this.port = 502, this.folder}) {
    _sub = sim.onScan.listen((_) => _dirty = true);
    _ui = Timer.periodic(const Duration(milliseconds: 50), (_) => _tick());
  }

  final PlcSimulator sim;

  /// SCL faylları diskdən oxunubsa, həmin qovluq.
  final String? folder;
  int port;
  String? netError;

  /// Bu kompüterin şəbəkə ünvanları: əvvəl adi şəbəkə kartları, sonra virtual olanlar.
  List<(String name, String address)> addresses = const [];

  late final StreamSubscription<void> _sub;
  late final Timer _ui;
  bool _dirty = true;

  final events = <BenchEvent>[];
  ModbusEvent? _lastTraffic;
  IoEvent? _lastIo;

  /// Kanalın sonuncu dəyişmə vaxtı: reykdə qısa müddət işarələnir.
  final changed = <String, DateTime>{};

  FieldDevice? selected;
  int _requests = 0;
  DateTime _requestsAt = DateTime.now();
  double requestsPerSecond = 0;

  Future<void> start() async {
    sim.run();
    await listen(port);
    final found = [
      for (final i in await NetworkInterface.list(type: InternetAddressType.IPv4))
        for (final a in i.addresses)
          if (!a.isLoopback && !a.address.startsWith('169.254')) (i.name, a.address),
    ];
    final virtual = RegExp('vEthernet|WSL|Docker|VirtualBox|VMware|Tailscale|ZeroTier|VPN', caseSensitive: false);
    addresses = [...found.where((a) => !virtual.hasMatch(a.$1)), ...found.where((a) => virtual.hasMatch(a.$1))];
    notifyListeners();
  }

  Future<void> listen(int p) async {
    await sim.modbus.stop();
    port = p;
    try {
      await sim.listen(p);
      netError = null;
    } on SocketException catch (e) {
      netError = switch (e.osError?.errorCode) {
        10048 || 98 || null => '$p portu məşğuldur. Başqa proqram, bəlkə də ikinci simulyator onu işlədir.',
        10013 || 13 => 'Windows $p portunu açmağa icazə vermir. Başqa port yazın, məsələn 1502.',
        _ => '$p portu açılmadı: ${e.osError!.message}',
      };
    }
    notifyListeners();
  }

  Future<void> unplug() async {
    await sim.modbus.stop();
    netError = null;
    notifyListeners();
  }

  void select(FieldDevice? d) {
    selected = d;
    sim.monitor(d);
    notifyListeners();
  }

  /// Sahədə əl ilə dəyişiklik: düymə, seçici açar, nasazlıq.
  void edit(VoidCallback change) {
    change();
    _dirty = true;
    notifyListeners();
  }

  void _tick() {
    if (!_dirty) return;
    _dirty = false;
    _collect();
    final now = DateTime.now(), ms = now.difference(_requestsAt).inMilliseconds;
    if (ms >= 1000) {
      requestsPerSecond = (sim.modbus.requests - _requests) * 1000 / ms;
      _requests = sim.modbus.requests;
      _requestsAt = now;
    }
    // Siyahı yenilənəndə köhnə avadanlıq yox ola bilər.
    if (selected != null && !sim.field.all.contains(selected)) select(sim.field.all.where((d) => d.runtimeType == selected.runtimeType && d.slot == selected!.slot).firstOrNull);
    notifyListeners();
  }

  void _collect() {
    final fresh = <BenchEvent>[];
    for (final e in sim.ioLog) {
      if (identical(e, _lastIo)) break;
      changed[e.channel.address] = e.at;
      fresh.add(BenchEvent(e.at, e.output ? EventKind.output : EventKind.input, e.channel.signal, tag: e.channel.tag, address: e.channel.address, on: e.value, device: e.channel.device));
    }
    for (final e in sim.traffic) {
      if (identical(e, _lastTraffic)) break;
      final decoded = _decode(e);
      if (decoded != null) fresh.add(decoded);
    }
    _lastIo = sim.ioLog.firstOrNull;
    _lastTraffic = sim.traffic.firstOrNull;
    if (fresh.isEmpty) return;
    fresh.sort((a, b) => b.at.compareTo(a.at));
    events.insertAll(0, fresh);
    if (events.length > 400) events.removeRange(400, events.length);
  }

  BenchEvent? _decode(ModbusEvent e) {
    if (e.kind == 'connect') return BenchEvent(e.at, EventKind.link, 'Server qoşuldu: ${e.client.split(':').first}', on: true);
    if (e.kind == 'disconnect') return BenchEvent(e.at, EventKind.link, 'Server ayrıldı: ${e.client.split(':').first}');
    if (e.kind != 'write' || e.values.isEmpty) return null;
    final a = e.address, v = e.values;
    FieldDevice? at(List<FieldDevice> list, int slot) => list.where((d) => d.slot == slot).firstOrNull;
    if (a >= 2000 && a < 2256 && v.length >= 2) {
      final d = at(sim.field.valves, (a - 2000) ~/ 4 + 1);
      final text = switch (v[1]) { 1 => 'Aç', 2 => 'Bağla', 3 => '${(v[0] / 10).round()}%-ə gətir', 4 => 'Dayandır', 5 => 'Nasazlığı sıfırla', _ => 'Əmr ${v[1]}' };
      return BenchEvent(e.at, EventKind.command, text, tag: d?.tag ?? 'Klapan ${(a - 2000) ~/ 4 + 1}', device: d);
    }
    if (a >= 2300 && a < 2428 && v.length >= 2) {
      final d = at(sim.field.pumps, (a - 2300) ~/ 4 + 1);
      final text = switch (v[1]) { 1 => 'İşə sal, ${(v[0] / 10).round()}%', 2 => 'Dayandır', 3 => 'Sürət ${(v[0] / 10).round()}%', 5 => 'Nasazlığı sıfırla', _ => 'Əmr ${v[1]}' };
      return BenchEvent(e.at, EventKind.command, text, tag: d?.tag ?? 'Nasos ${(a - 2300) ~/ 4 + 1}', device: d);
    }
    if (a == 21) return BenchEvent(e.at, EventKind.command, switch (v[0]) { 1 => 'Bütün nasazlıqları sıfırla', 2 => 'Hamısını dayandır', 3 => 'Bütün klapanları bağla', _ => 'Ümumi əmr ${v[0]}' }, tag: 'Hamısı');
    if (a == 24) return BenchEvent(e.at, EventKind.command, 'Avadanlıq siyahısı gəldi');
    return null;
  }

  // ---- PLC və sahə --------------------------------------------------------------------------------

  PlcView plcView(FieldDevice d) {
    int r(int a) => sim.register(a);
    switch (d) {
      case FieldValve():
        final b = 100 + 8 * (d.slot - 1), s = r(b);
        return PlcView(
          fault: r(b + 2),
          interlocked: s & 64 != 0,
          ready: s & 128 != 0,
          motion: s & 4 != 0 ? AxMotion.opening : (s & 8 != 0 ? AxMotion.closing : AxMotion.none),
          target: s & 12 != 0 ? r(b + 5) / 1000 : null,
        );
      case FieldPump():
        final b = 700 + 8 * (d.slot - 1), s = r(b);
        return PlcView(
          fault: r(b + 2),
          interlocked: s & 64 != 0,
          ready: s & 128 != 0,
          motion: s & 2 != 0 ? AxMotion.opening : (s & 4 != 0 ? AxMotion.closing : AxMotion.none),
          target: r(b + 5) / 1000,
        );
      case FieldSensor():
        return PlcView(fault: r(1000 + 2 * (d.slot - 1) + 1) & 1 == 0 ? 1 : 0, interlocked: false, ready: true, motion: AxMotion.none, target: null);
    }
  }

  /// Sahədəki həqiqi vəziyyət, üstündə PLC-nin nasazlıq və bloklama işarəsi.
  AxLive live(FieldDevice d) {
    final p = plcView(d);
    switch (d) {
      case FieldValve():
        return AxLive(
          position: d.position,
          openLimit: d.position >= .998,
          closedLimit: d.position <= .002,
          motion: d.direction > 0 ? AxMotion.opening : (d.direction < 0 ? AxMotion.closing : AxMotion.none),
          fault: p.fault != 0,
          local: !d.remote,
          interlocked: p.interlocked,
          target: p.target,
        );
      case FieldPump():
        return AxLive(running: d.contactor, speed: d.speed, motion: d.contactor ? AxMotion.none : p.motion, fault: p.fault != 0, local: !d.remote, interlocked: p.interlocked);
      case FieldSensor():
        return AxLive(value: d.shown, valueText: '${(d.shown * 100).toStringAsFixed(1).replaceAll('.', ',')}%', fault: d.wireBroken);
    }
  }

  static AxKind kindOf(FieldDevice d) => switch (d) { FieldValve() => AxKind.valve, FieldPump() => AxKind.pump, FieldSensor() => AxKind.sensor };
  VcState stateOf(FieldDevice d) => VcState.of(kindOf(d), live(d));

  /// Kanalın indiki dəyəri: diskretdə 0/1, analoqda 0…1 (naqil qırılıbsa null).
  bool bit(Channel c) => c.address.startsWith('I') ? sim.io.input(c.raw) : sim.io.output(c.raw);
  double? analog(Channel c) {
    final m = c.address.startsWith('I') ? sim.io.inputs : sim.io.outputs;
    final raw = (m[c.raw] << 8) | m[c.raw + 1];
    return raw > 32511 ? null : (raw / 27648).clamp(0, 1.18).toDouble();
  }

  static String milliamps(double ratio) => '${(4 + 16 * ratio).toStringAsFixed(1).replaceAll('.', ',')} mA';

  @override
  void dispose() {
    _ui.cancel();
    _sub.cancel();
    unawaited(sim.dispose());
    super.dispose();
  }
}
