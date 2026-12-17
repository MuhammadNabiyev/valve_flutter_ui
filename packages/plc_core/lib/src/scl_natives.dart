/// The few Siemens system functions and blocks the program uses.
library;

import 'scl_program.dart';
import 'scl_types.dart';

class NativeFunction {
  /// Parameter name to type; null = any integer type, all such parameters must agree.
  final Map<String, ScalarType?> params;
  final ScalarType? returns;
  final Object Function(Host h, List<Object> a) run;
  const NativeFunction(this.params, this.returns, this.run);
}

List<int> _area(Host h, Object area) => switch (area) {
      0x81 => h.inputs,
      0x82 => h.outputs,
      _ => throw StateError('memory area $area is not supported'),
    };

final Map<String, NativeFunction> nativeFunctions = () {
  final at = {'area': ScalarType.byte, 'dbNumber': ScalarType.dint, 'byteOffset': ScalarType.dint};
  return <String, NativeFunction>{
    'PEEK_BOOL': NativeFunction({...at, 'bitOffset': ScalarType.int_}, ScalarType.bool_,
        (h, a) => (_area(h, a[0])[a[2] as int] >> (a[3] as int)) & 1 == 1),
    'PEEK_WORD': NativeFunction(at, ScalarType.word, (h, a) {
      final m = _area(h, a[0]), o = a[2] as int;
      return (m[o] << 8) | m[o + 1];
    }),
    'POKE_BOOL': NativeFunction(
        {...at, 'bitOffset': ScalarType.int_, 'value': ScalarType.bool_}, ScalarType.void_, (h, a) {
      final m = _area(h, a[0]), o = a[2] as int, b = 1 << (a[3] as int);
      m[o] = a[4] as bool ? m[o] | b : m[o] & ~b;
      return 0;
    }),
    'POKE_WORD': NativeFunction({...at, 'value': ScalarType.word}, ScalarType.void_, (h, a) {
      final m = _area(h, a[0]), o = a[2] as int, v = a[3] as int;
      m[o] = (v >> 8) & 255;
      m[o + 1] = v & 255;
      return 0;
    }),
    'MIN': NativeFunction(
        const {'IN1': null, 'IN2': null}, null, (_, a) => (a[0] as int) < (a[1] as int) ? a[0] : a[1]),
    'MAX': NativeFunction(
        const {'IN1': null, 'IN2': null}, null, (_, a) => (a[0] as int) > (a[1] as int) ? a[0] : a[1]),
    'LIMIT': NativeFunction(const {'MN': null, 'IN': null, 'MX': null}, null,
        (_, a) => (a[1] as int).clamp(a[0] as int, a[2] as int)),
  };
}();

Object convert(ScalarType from, ScalarType to, Object v) {
  if (from.family == 'bool') return to.family == 'bool' ? v : ((v as bool) ? 1 : 0);
  if (to.family == 'real') return (v as num).toDouble();
  if (v is double) return to.wrap(v.round());
  return to.wrap(v);
}

/// Types written without quotes that are not scalars.
final Map<String, StructType> nativeTypes = {
  'TON_TIME': StructType('TON_TIME', [
    Field('IN', ScalarType.bool_, 'input', 0),
    Field('PT', ScalarType.time, 'input', 0),
    Field('Q', ScalarType.bool_, 'output', 0),
    Field('ET', ScalarType.time, 'output', 0),
    Field('_start', ScalarType.time, 'static', 0),
    Field('_on', ScalarType.bool_, 'static', 0),
  ]),
  'TCON_IP_V4': StructType('TCON_IP_v4', [
    Field('InterfaceId', ScalarType.word, 'static', 0),
    Field('ID', ScalarType.word, 'static', 0),
    Field('ConnectionType', ScalarType.byte, 'static', 0),
    Field('ActiveEstablished', ScalarType.bool_, 'static', 0),
    Field('LocalPort', ScalarType.uint, 'static', 0),
  ]),
  'MB_SERVER': StructType('MB_SERVER', [
    Field('DISCONNECT', ScalarType.bool_, 'input', 0),
    Field('MB_HOLD_REG', ScalarType.word, 'inout', 0),
    Field('CONNECT', ScalarType.word, 'inout', 0),
  ]),
};

final Map<String, void Function(Host h, StructNode s)> nativeBlocks = {
  'TON_TIME': (h, s) {
    final on = (s.items[0] as Scalar).value as bool;
    final pt = (s.items[1] as Scalar).value as int;
    final q = s.items[2] as Scalar, et = s.items[3] as Scalar;
    final start = s.items[4] as Scalar, was = s.items[5] as Scalar;
    if (!on) {
      q.value = false;
      et.value = 0;
    } else {
      if (!(was.value as bool)) start.value = h.now;
      final e = h.now - (start.value as int);
      et.value = e < pt ? e : pt;
      q.value = e >= pt;
    }
    was.value = on;
  },
  // The Modbus traffic itself is served by ModbusServer between two scans.
  'MB_SERVER': (h, s) {},
};
