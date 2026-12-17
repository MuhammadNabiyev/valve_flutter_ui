import 'package:axin/axin.dart';
import 'package:latlong2/latlong.dart';

typedef Json = Map<String, dynamic>;

DateTime? _time(Object? ms) => ms is num ? DateTime.fromMillisecondsSinceEpoch(ms.toInt()) : null;
double? _num(Object? v) => (v as num?)?.toDouble();

enum Role {
  user('İzləyici', 'Plana, vəziyyətə və həyəcanlara baxır. Heç nəyi dəyişə bilmir.'),
  superuser('Operator', 'Klapan və nasosları idarə edir, zavod əlavə edir, planı dəyişir.'),
  admin('Admin', 'Hər şey: istifadəçilər, PLC ayarları, silmə, jurnal.');

  const Role(this.label, this.description);
  final String label, description;
  bool get canOperate => this != user;
  bool get isAdmin => this == admin;
  static Role of(Object? s) => values.firstWhere((r) => r.name == s, orElse: () => user);
}

class User {
  User.fromJson(Json j)
      : id = j['id'] as int,
        username = j['username'] as String,
        role = Role.of(j['role']),
        mustChangePassword = j['mustChangePassword'] == true,
        active = j['active'] != false,
        createdAt = _time(j['createdAt']),
        createdBy = j['createdBy'] as String?,
        lastLoginAt = _time(j['lastLoginAt']);
  final int id;
  final String username;
  final Role role;
  final bool mustChangePassword, active;
  final DateTime? createdAt, lastLoginAt;
  final String? createdBy;
}

enum PlcState { none, disabled, offline, mismatch, online }

class PlcInfo {
  const PlcInfo(this.state, this.text, {this.estop = false});
  PlcInfo.fromJson(Json? j)
      : state = PlcState.values.firstWhere((s) => s.name == j?['state'], orElse: () => PlcState.none),
        text = j?['text'] as String? ?? '',
        estop = j?['estop'] == true;
  final PlcState state;
  final String text;
  final bool estop;
  bool get online => state == PlcState.online;

  String get label => switch (state) {
        PlcState.online => 'PLC qoşulub',
        PlcState.offline => 'PLC əlaqəsi yoxdur',
        PlcState.mismatch => 'PLC siyahısı fərqlidir',
        PlcState.disabled => 'PLC söndürülüb',
        PlcState.none => 'PLC qurulmayıb',
      };
}

/// Planın xəritədəki yeri: (0,0) nöqtəsinin koordinatı və bir vahidin neçə metr olduğu.
class GeoAnchor {
  const GeoAnchor(this.origin, this.metersPerUnit);
  static GeoAnchor? fromJson(Json? j) => j == null ? null : GeoAnchor(LatLng(_num(j['lat'])!, _num(j['lng'])!), _num(j['metersPerUnit']) ?? .25);
  final LatLng origin;
  final double metersPerUnit;
  Json toJson() => {'lat': origin.latitude, 'lng': origin.longitude, 'metersPerUnit': metersPerUnit, 'rotation': 0};
}

List<Offset> _points(Object? v) => [
      for (final p in (v as List? ?? const [])) Offset(_num((p as List)[0])!, _num(p[1])!),
    ];
List<List<double>> pointsJson(List<Offset> p) => [for (final o in p) [o.dx, o.dy]];

/// Siyahı və ümumi xəritə üçün: zavodun adı, yeri və hazırkı vəziyyəti.
class PlantCard {
  PlantCard.fromJson(Json j)
      : id = j['id'] as int,
        name = j['name'] as String,
        address = j['address'] as String? ?? '',
        onMap = j['view'] == 'map',
        anchor = GeoAnchor.fromJson(j['anchor'] as Json?),
        boundary = _points(j['boundary']),
        status = PlantStatus.fromJson(j);
  final int id;
  final String name, address;
  final bool onMap;
  final GeoAnchor? anchor;
  final List<Offset> boundary;
  PlantStatus status;
}

class PlantStatus {
  PlantStatus.fromJson(Json j)
      : plc = PlcInfo.fromJson(j['plc'] as Json?),
        unpublished = j['unpublished'] == true,
        faults = j['faults'] as int? ?? 0,
        warnings = j['warnings'] as int? ?? 0,
        unacked = j['unacked'] as int? ?? 0,
        valves = j['valves'] as int? ?? 0,
        pumps = j['pumps'] as int? ?? 0,
        sensors = j['sensors'] as int? ?? 0;
  final PlcInfo plc;
  final bool unpublished;
  final int faults, warnings, unacked, valves, pumps, sensors;
}

class PlcSettings {
  PlcSettings.fromJson(Json j)
      : host = j['host'] as String? ?? '',
        port = j['port'] as int? ?? 502,
        unit = j['unit'] as int? ?? 1,
        enabled = j['enabled'] == true,
        estopAddress = j['estopAddress'] as int? ?? 0,
        revision = j['revision'] as int? ?? 0,
        publishedAt = _time(j['publishedAt']);
  final String host;
  final int port, unit, estopAddress, revision;
  final bool enabled;
  final DateTime? publishedAt;
}

class PlantDetails {
  PlantDetails.fromJson(Json j)
      : card = PlantCard.fromJson(j),
        version = j['version'] as int,
        document = AxDocument.fromJson({'nodes': j['nodes'], 'edges': j['edges'], 'boundary': j['boundary']}),
        slots = {for (final n in j['nodes'] as List) if ((n as Json)['slot'] != null) n['id'] as String: n['slot'] as int},
        plc = PlcSettings.fromJson(j['plcSettings'] as Json),
        live = parseLive((j['live'] as Json)['devices'] as Json);
  final PlantCard card;
  final int version;
  final AxDocument document;
  final Map<String, int> slots;
  final PlcSettings plc;
  final Map<String, DeviceLive> live;
}

/// Serverdən gələn canlı vəziyyət: diaqram üçün [ax], inspektor üçün qalan məlumat.
class DeviceLive {
  DeviceLive(Json j)
      : ax = AxLive.fromJson(j),
        estimated = j['estimated'] == true,
        unpublished = j['unpublished'] == true,
        ready = j['ready'] == true,
        faultText = j['faultText'] as String?,
        cycles = j['cycles'] as int?,
        lastTravel = _num(j['lastTravel']),
        speedSet = _num(j['speedSet']),
        hours = j['hours'] as int?,
        starts = j['starts'] as int?,
        reading = _num(j['reading']);
  final AxLive ax;

  /// Mövqe ölçülmür, gediş vaxtına görə hesablanır.
  final bool estimated;
  final bool unpublished, ready;
  final String? faultText;
  final int? cycles, hours, starts;
  final double? lastTravel, speedSet, reading;
}

Map<String, DeviceLive> parseLive(Json devices) => {for (final e in devices.entries) e.key: DeviceLive(e.value as Json)};

class Alarm {
  Alarm.fromJson(Json j)
      : id = j['id'] as int,
        nodeId = j['nodeId'] as String?,
        tag = j['tag'] as String? ?? '',
        code = j['code'] as String,
        isFault = j['severity'] == 'fault',
        message = j['message'] as String,
        raisedAt = _time(j['raisedAt'])!,
        clearedAt = _time(j['clearedAt']),
        ackedAt = _time(j['ackedAt']),
        ackedBy = j['ackedBy'] as String?;
  final int id;
  final String? nodeId, ackedBy;
  final String tag, code, message;
  final bool isFault;
  final DateTime raisedAt;
  final DateTime? clearedAt, ackedAt;
  bool get active => clearedAt == null;
  bool get open => clearedAt == null || ackedAt == null;
}

enum CommandStatus {
  sent('Göndərilir'),
  accepted('İcra olunur'),
  done('Yerinə yetirildi'),
  rejected('Rədd edildi'),
  failed('Alınmadı'),
  replaced('Yeni əmrlə əvəz olundu');

  const CommandStatus(this.label);
  final String label;
}

class Command {
  Command.fromJson(Json j)
      : id = j['id'] as int,
        nodeId = j['nodeId'] as String,
        tag = j['tag'] as String,
        username = j['username'] as String,
        action = j['action'] as String,
        value = _num(j['value']),
        status = CommandStatus.values.firstWhere((s) => s.name == j['status'], orElse: () => CommandStatus.failed),
        reason = j['reason'] as String?,
        createdAt = _time(j['createdAt'])!,
        finishedAt = _time(j['finishedAt']);
  final int id;
  final String nodeId, tag, username, action;
  final double? value;
  final CommandStatus status;
  final String? reason;
  final DateTime createdAt;
  final DateTime? finishedAt;

  String get text {
    final v = value?.round();
    return switch (action) {
      'open' => 'Aç',
      'close' => 'Bağla',
      'goto' => '$v%-ə gətir',
      'stop' => 'Dayandır',
      'reset' => 'Nasazlığı sıfırla',
      'start' => v == null || v == 100 ? 'İşə sal' : 'İşə sal, $v%',
      'speed' => 'Sürət $v%',
      _ => action,
    };
  }
}

class Event {
  Event.fromJson(Json j)
      : id = j['id'] as int,
        at = _time(j['at'])!,
        username = j['username'] as String? ?? '',
        category = j['category'] as String,
        description = j['description'] as String,
        plantId = j['plantId'] as int?,
        ip = j['ip'] as String?;
  final int id;
  final DateTime at;
  final String username, category, description;
  final int? plantId;
  final String? ip;
}

class HistoryPoint {
  HistoryPoint.fromJson(Json j)
      : t = (j['t'] as num).toDouble(),
        v = _num(j['v']),
        lo = _num(j['lo']),
        hi = _num(j['hi']);
  final double t;
  final double? v, lo, hi;
}
