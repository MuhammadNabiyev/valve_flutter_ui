import 'package:flutter/foundation.dart';
import 'ax_model.dart';

enum AxMotion { none, opening, closing }

const _unset = Object();

@immutable
class AxLive {
  final bool online,
      openLimit,
      closedLimit,
      running,
      fault,
      local,
      interlocked,
      warning,
      pending;
  final double? position, speed, target, value;
  final String? valueText;
  final AxMotion motion;
  const AxLive(
      {this.online = true,
      this.position,
      this.openLimit = false,
      this.closedLimit = false,
      this.motion = AxMotion.none,
      this.running = false,
      this.speed,
      this.fault = false,
      this.local = false,
      this.interlocked = false,
      this.warning = false,
      this.pending = false,
      this.target,
      this.value,
      this.valueText});
  AxLive copyWith(
          {bool? online,
          Object? position = _unset,
          bool? openLimit,
          bool? closedLimit,
          AxMotion? motion,
          bool? running,
          Object? speed = _unset,
          bool? fault,
          bool? local,
          bool? interlocked,
          bool? warning,
          bool? pending,
          Object? target = _unset,
          Object? value = _unset,
          Object? valueText = _unset}) =>
      AxLive(
          online: online ?? this.online,
          position:
              identical(position, _unset) ? this.position : position as double?,
          openLimit: openLimit ?? this.openLimit,
          closedLimit: closedLimit ?? this.closedLimit,
          motion: motion ?? this.motion,
          running: running ?? this.running,
          speed: identical(speed, _unset) ? this.speed : speed as double?,
          fault: fault ?? this.fault,
          local: local ?? this.local,
          interlocked: interlocked ?? this.interlocked,
          warning: warning ?? this.warning,
          pending: pending ?? this.pending,
          target: identical(target, _unset) ? this.target : target as double?,
          value: identical(value, _unset) ? this.value : value as double?,
          valueText: identical(valueText, _unset)
              ? this.valueText
              : valueText as String?);
  Map<String, Object?> toJson() => {
        'online': online,
        'position': position,
        'openLimit': openLimit,
        'closedLimit': closedLimit,
        'motion': motion.name,
        'running': running,
        'speed': speed,
        'fault': fault,
        'local': local,
        'interlocked': interlocked,
        'warning': warning,
        'pending': pending,
        'target': target,
        'value': value,
        'valueText': valueText
      };
  factory AxLive.fromJson(Map<String, dynamic> j) => AxLive(
      online: j['online'] as bool? ?? true,
      position: (j['position'] as num?)?.toDouble(),
      openLimit: j['openLimit'] as bool? ?? false,
      closedLimit: j['closedLimit'] as bool? ?? false,
      motion: AxMotion.values.firstWhere((m) => m.name == j['motion'],
          orElse: () => AxMotion.none),
      running: j['running'] as bool? ?? false,
      speed: (j['speed'] as num?)?.toDouble(),
      fault: j['fault'] as bool? ?? false,
      local: j['local'] as bool? ?? false,
      interlocked: j['interlocked'] as bool? ?? false,
      warning: j['warning'] as bool? ?? false,
      pending: j['pending'] as bool? ?? false,
      target: (j['target'] as num?)?.toDouble(),
      value: (j['value'] as num?)?.toDouble(),
      valueText: j['valueText'] as String?);
  String get stateText => !online
      ? 'Əlaqə yoxdur'
      : fault
          ? 'Nasazlıq'
          : motion == AxMotion.opening
              ? 'Açılır'
              : motion == AxMotion.closing
                  ? 'Bağlanır'
                  : position != null
                      ? position! > .01
                          ? 'Açıq'
                          : 'Bağlı'
                      : running
                          ? 'İşləyir'
                          : 'Dayanıb';
  String get semanticsText => [
        stateText,
        if (position != null) '${(position!.clamp(0, 1) * 100).round()}%',
        if (local) 'Yerli idarə',
        if (interlocked) 'Kilidlənib',
        if (warning) 'Xəbərdarlıq',
        if (pending) 'Təsdiq gözlənilir',
        if (valueText != null) valueText!
      ].join(', ');

  /// Kind-aware spoken state; an unknown valve never sounds closed.
  String describe(AxKind kind) {
    final measurement = kind == AxKind.sensor || kind == AxKind.tank;
    final state = !online
        ? 'Əlaqə yoxdur'
        : fault
            ? 'Nasazlıq'
            : measurement
                ? valueText ??
                    (value == null
                        ? 'Məlumat yoxdur'
                        : kind == AxKind.tank
                            ? '${(value!.clamp(0, 1) * 100).round()}%'
                            : '$value')
                : kind == AxKind.valve &&
                        position == null &&
                        motion == AxMotion.none
                    ? 'Mövqe məlum deyil'
                    : stateText;
    return [
      state,
      if (!measurement && position != null)
        '${(position!.clamp(0, 1) * 100).round()}%',
      if (local) 'Yerli idarə',
      if (interlocked) 'Kilidlənib',
      if (warning) 'Xəbərdarlıq',
      if (pending) 'Təsdiq gözlənilir'
    ].join(', ');
  }

  @override
  bool operator ==(Object other) =>
      other is AxLive && mapEquals(toJson(), other.toJson());
  @override
  int get hashCode => Object.hashAll(toJson().values);
}
