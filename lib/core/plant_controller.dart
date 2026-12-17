import 'dart:async';
import 'package:axin/axin.dart';
import 'package:flutter/foundation.dart';
import 'package:vc_ui/vc_ui.dart';
import 'api.dart';
import 'hub.dart';
import 'models.dart';

/// Açıq olan bir zavod: plan, canlı vəziyyət, həyəcanlar, əmrlər.
class PlantController extends ChangeNotifier {
  PlantController(this.hub, this.plantId) {
    _subs.addAll([
      hub.live.where((u) => u.plantId == plantId).listen((u) => _patch(u.devices)),
      hub.alarms.listen(_onAlarm),
      hub.commands.listen(_onCommand),
      hub.design.where((d) => d.$1 == plantId && d.$2 != details?.version).listen((d) {
        if (editing && ax.isDirty) {
          changedBy = d.$3;
          notifyListeners();
        } else {
          unawaited(load());
        }
      }),
    ]);
    hub.addListener(_hubChanged);
    _wasConnected = hub.connected;
    unawaited(load());
  }

  final Hub hub;
  final int plantId;
  final _subs = <StreamSubscription<Object?>>[];
  Api get api => hub.api;
  Role get role => hub.session.role;

  final ax = AxController();
  PlantDetails? details;
  ApiException? error;
  final live = <String, DeviceLive>{};
  List<Alarm> openAlarms = const [];
  List<Command> recent = const [];

  bool editing = false;

  /// Redaktə zamanı planı başqası saxlayıbsa, onun adı.
  String? changedBy;

  /// Serverin qəbul etmədiyi sahə: yoxlamadan keçməyən avadanlıq və səbəbi.
  ({String? nodeId, String? field, String message})? problem;
  bool saving = false;
  late bool _wasConnected;
  PlcState? _pushedAs;
  bool _disposed = false;

  PlantStatus? get status => hub.plant(plantId)?.status ?? details?.card.status;
  PlcInfo get plc => status?.plc ?? const PlcInfo(PlcState.none, '');

  /// Serverlə əlaqə kəsiləndə ekrandakı vəziyyət artıq köhnədir.
  bool get fresh => hub.connected && plc.online;

  List<AxNode> get devices => [
        for (final n in details?.document.nodes ?? const <AxNode>[])
          if (n.kind == AxKind.valve || n.kind == AxKind.pump || n.kind == AxKind.sensor) n,
      ];
  AxNode? node(String id) => (editing ? ax.document : details?.document ?? const AxDocument()).node(id);
  AxLive? axLive(String id) => hub.connected ? live[id]?.ax : live[id]?.ax.copyWith(online: false);
  VcState stateOf(AxNode n) => VcState.of(n.kind, axLive(n.id));

  Future<void> load() async {
    try {
      final results = await Future.wait([
        api.get('/plants/$plantId'),
        api.get('/plants/$plantId/alarms', {'scope': 'open'}),
        api.get('/plants/$plantId/commands'),
      ]);
      if (_disposed) return;
      _apply(PlantDetails.fromJson(results[0]['plant'] as Json));
      openAlarms = [for (final a in results[1]['alarms'] as List) Alarm.fromJson(a as Json)];
      recent = [for (final c in results[2]['commands'] as List) Command.fromJson(c as Json)];
      error = null;
    } on ApiException catch (e) {
      error = e;
    }
    if (!_disposed) notifyListeners();
  }

  void _apply(PlantDetails d, {bool keepSelection = true}) {
    final selected = ax.selection.toList();
    final first = details == null;
    details = d;
    if (!editing) {
      ax.load(d.document);
      if (keepSelection && !first) ax.select([for (final id in selected) if (d.document.node(id) != null) id]);
    }
    live
      ..clear()
      ..addAll(d.live);
    _pushLive();
  }

  /// PLC heç qurulmayıbsa, plan sadəcə çertyojdur: hər simvolu "əlaqə yoxdur" kimi işarələmirik.
  bool get isDrawing => plc.state == PlcState.none || plc.state == PlcState.disabled;

  void _pushLive() {
    _pushedAs = plc.state;
    ax.setLive(isDrawing ? const {} : {for (final id in live.keys) id: axLive(id)!});
  }

  void _patch(Map<String, DeviceLive> changed) {
    live.addAll(changed);
    if (!isDrawing) ax.patchLive({for (final id in changed.keys) id: axLive(id)!});
    notifyListeners();
  }

  void _hubChanged() {
    if (hub.connected != _wasConnected) {
      _wasConnected = hub.connected;
      _pushLive();
      if (hub.connected) unawaited(load());
    } else if (plc.state != _pushedAs) {
      _pushLive();
    }
    notifyListeners();
  }

  void _onAlarm(Alarm a) {
    if (details == null) return;
    final known = openAlarms.any((x) => x.id == a.id);
    if (!known && !a.open) return;
    openAlarms = [
      if (!known) a,
      for (final x in openAlarms)
        if (x.id != a.id) x else if (a.open) a,
    ];
    notifyListeners();
  }

  void _onCommand(Command c) {
    final known = recent.any((x) => x.id == c.id);
    recent = [
      if (!known) c,
      for (final x in recent.take(100)) x.id == c.id ? c : x,
    ];
    if (c.username == hub.session.user?.username) {
      if (c.status == CommandStatus.failed) VcToasts.show('${c.tag}: ${c.text}. Alınmadı.', tone: VcTone.bad, detail: c.reason);
    }
    notifyListeners();
  }

  Command? lastCommand(String nodeId) => recent.where((c) => c.nodeId == nodeId).firstOrNull;

  // ---- idarəetmə -----------------------------------------------------------------------------------

  /// Əmrin niyə verilə bilmədiyi. null = olar.
  String? blockReason(AxNode n) {
    if (!role.canOperate) return 'İzləyici rolu yalnız baxır. İdarə üçün operator hüququ lazımdır.';
    if (!hub.connected) return 'Serverlə əlaqə kəsilib.';
    if (!plc.online) return plc.text;
    final l = live[n.id];
    if (l == null || l.unpublished) return 'Bu avadanlıq hələ PLC-yə göndərilməyib.';
    if (!l.ax.online) return 'PLC bu avadanlığı görmür.';
    if (plc.estop) return 'Qəza stopu basılıb.';
    if (l.ax.local) return 'Avadanlıq yerli rejimdədir. Sahədəki seçici açarı "uzaqdan" vəziyyətinə keçirin.';
    return null;
  }

  Future<void> command(String nodeId, String action, [double? percent]) async {
    try {
      await api.post('/plants/$plantId/devices/$nodeId/command', {'action': action, 'value': percent});
    } on ApiException catch (e) {
      final tag = node(nodeId)?.tag ?? '';
      VcToasts.show(tag.isEmpty ? e.message : '$tag: ${e.message}', tone: VcTone.bad);
    }
  }

  Future<void> systemCommand(String action, String done) async {
    try {
      await api.post('/plants/$plantId/command', {'action': action});
      VcToasts.show(done, tone: VcTone.good);
    } on ApiException catch (e) {
      VcToasts.error(e);
    }
  }

  Future<void> acknowledge([List<int>? ids]) async {
    try {
      await api.post('/plants/$plantId/alarms/ack', {'ids': ids});
    } on ApiException catch (e) {
      VcToasts.error(e);
    }
  }

  // ---- redaktə -------------------------------------------------------------------------------------

  void startEditing() {
    final d = details;
    if (d == null) return;
    editing = true;
    problem = null;
    changedBy = null;
    ax
      ..load(d.document)
      ..mode = AxMode.edit;
    notifyListeners();
  }

  void stopEditing() {
    editing = false;
    problem = null;
    changedBy = null;
    ax.mode = AxMode.view;
    ax.load(details!.document);
    _pushLive();
    unawaited(load());
    notifyListeners();
  }

  Future<bool> save() async {
    final d = details;
    if (d == null || saving) return false;
    saving = true;
    problem = null;
    notifyListeners();
    try {
      final j = await api.put('/plants/$plantId/design', {...ax.document.toJson(), 'version': d.version});
      final saved = PlantDetails.fromJson(j['plant'] as Json);
      _apply(saved);
      // Server boş ünvanları doldurub: redaktorda da görünsün.
      ax.replaceDocument(saved.document);
      ax.markSaved();
      VcToasts.show('Plan yadda saxlanıldı', tone: VcTone.good, detail: saved.card.status.unpublished ? 'Dəyişikliyin PLC-də işləməsi üçün siyahını göndərin.' : null);
      return true;
    } on ApiException catch (e) {
      problem = (nodeId: e.nodeId, field: e.field, message: e.message);
      if (e.nodeId != null) {
        ax.select([e.nodeId!]);
        ax.focusOn(e.nodeId!);
      }
      VcToasts.error(e);
      return false;
    } finally {
      saving = false;
      if (!_disposed) notifyListeners();
    }
  }

  Future<bool> updatePlant(Json changes) => _admin(() => api.patch('/plants/$plantId', changes), 'Zavodun məlumatı yadda saxlanıldı');
  Future<bool> savePlc(Json settings) => _admin(() => api.put('/plants/$plantId/plc', settings), 'PLC ayarları yadda saxlanıldı');
  Future<bool> publish() => _admin(() => api.post('/plants/$plantId/plc/publish'), 'Siyahı PLC-yə göndərildi');

  Future<bool> _admin(Future<Map<String, dynamic>> Function() call, String done) async {
    try {
      final j = await call();
      if (_disposed) return true;
      _apply(PlantDetails.fromJson(j['plant'] as Json));
      notifyListeners();
      unawaited(hub.reload());
      VcToasts.show(done, tone: VcTone.good);
      return true;
    } on ApiException catch (e) {
      VcToasts.error(e);
      return false;
    }
  }

  @override
  void dispose() {
    _disposed = true;
    for (final s in _subs) {
      s.cancel();
    }
    hub.removeListener(_hubChanged);
    ax.dispose();
    super.dispose();
  }
}
