import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:socket_io_client/socket_io_client.dart' as sio;
import 'api.dart';
import 'models.dart';
import 'session.dart';

class LiveUpdate {
  const LiveUpdate(this.plantId, this.devices);
  final int plantId;
  final Map<String, DeviceLive> devices;
}

/// Serverlə canlı kanal: bütün zavodların vəziyyəti və açıq olan zavodun cihazları.
class Hub extends ChangeNotifier {
  Hub(this.session);
  final Session session;
  Api get api => session.api;

  List<PlantCard> plants = const [];
  bool loading = true;
  ApiException? error;
  bool connected = false;
  DateTime? lostAt;

  sio.Socket? _socket;
  int? _watching;
  Timer? _retry;
  bool _disposed = false;

  final _live = StreamController<LiveUpdate>.broadcast();
  final _alarms = StreamController<Alarm>.broadcast();
  final _commands = StreamController<Command>.broadcast();
  final _design = StreamController<(int plantId, int version, String by)>.broadcast();
  Stream<LiveUpdate> get live => _live.stream;
  Stream<Alarm> get alarms => _alarms.stream;
  Stream<Command> get commands => _commands.stream;
  Stream<(int, int, String)> get design => _design.stream;

  void start() {
    unawaited(reload());
    final s = sio.io(
      session.server,
      sio.OptionBuilder()
          .setTransports(['websocket'])
          .disableAutoConnect()
          .enableForceNew()
          .setReconnectionDelay(700)
          .setReconnectionDelayMax(4000)
          .setAuthFn((cb) => cb({'token': api.tokens?.access ?? ''}))
          .build(),
    );
    _socket = s
      ..onConnect((_) {
        connected = true;
        lostAt = null;
        notifyListeners();
        unawaited(reload());
        if (_watching != null) _watch(_watching!);
      })
      ..onDisconnect((reason) {
        _lost();
        // Server bağlantını özü kəsəndə (rol dəyişib, token köhnəlib) avtomatik qoşulma olmur.
        if (reason == 'io server disconnect') _reconnectWithFreshToken();
      })
      ..onConnectError((e) {
        _lost();
        if ('$e'.contains('unauthorized')) _reconnectWithFreshToken();
      })
      ..on('summary', (m) {
        final j = Map<String, dynamic>.from(m as Map);
        final p = plants.where((p) => p.id == j['plantId']).firstOrNull;
        if (p == null) {
          unawaited(reload());
          return;
        }
        p.status = PlantStatus.fromJson(j);
        notifyListeners();
      })
      ..on('live', (m) => _live.add(LiveUpdate(m['plantId'] as int, parseLive(Map<String, dynamic>.from(m['devices'] as Map)))))
      ..on('alarm', (m) => _alarms.add(Alarm.fromJson(Map<String, dynamic>.from(m['alarm'] as Map))))
      ..on('command', (m) => _commands.add(Command.fromJson(Map<String, dynamic>.from(m['command'] as Map))))
      ..on('design', (m) {
        _design.add((m['plantId'] as int, m['version'] as int, m['by'] as String));
        unawaited(reload());
      })
      ..connect();
  }

  void _lost() {
    if (_disposed || (!connected && lostAt != null)) return;
    connected = false;
    lostAt ??= DateTime.now();
    notifyListeners();
  }

  void _reconnectWithFreshToken() {
    _retry?.cancel();
    _retry = Timer(const Duration(seconds: 1), () async {
      if (_disposed) return;
      try {
        if (await api.refresh()) {
          if (!_disposed) _socket?.connect();
        } else {
          api.onSessionLost?.call();
        }
      } on ApiException {
        _reconnectWithFreshToken();
      }
    });
  }

  Future<void> reload() async {
    try {
      final j = await api.get('/plants');
      if (_disposed) return;
      plants = [for (final p in j['plants'] as List) PlantCard.fromJson(p as Json)];
      error = null;
    } on ApiException catch (e) {
      error = e;
    }
    loading = false;
    if (!_disposed) notifyListeners();
  }

  PlantCard? plant(int id) => plants.where((p) => p.id == id).firstOrNull;

  /// Açıq zavodun cihazları. null = heç birinə baxılmır.
  void watch(int? plantId) {
    _watching = plantId;
    if (plantId != null && connected) _watch(plantId);
  }

  void _watch(int plantId) {
    _socket?.emitWithAck('watch', plantId, ack: (Object? r) {
      final j = r is List ? r.first : r;
      if (j is! Map || j['success'] != true || _watching != plantId) return;
      _live.add(LiveUpdate(plantId, parseLive(Map<String, dynamic>.from((j['live'] as Map)['devices'] as Map))));
    });
  }

  @override
  void dispose() {
    _disposed = true;
    _retry?.cancel();
    _socket?.dispose();
    _live.close();
    _alarms.close();
    _commands.close();
    _design.close();
    super.dispose();
  }
}
