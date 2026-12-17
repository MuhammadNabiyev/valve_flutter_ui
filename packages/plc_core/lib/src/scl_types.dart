/// SCL data types and the memory that holds their values.
library;

abstract class SclType {
  String get name;
  Node create();
}

class ScalarType extends SclType {
  @override
  final String name;
  final int bits;
  final bool signed;

  /// 'int', 'bits' (Byte, Word, DWord), 'bool', 'real', 'time', 'string', 'literal'
  final String family;
  ScalarType._(this.name, this.bits, this.signed, this.family);

  static final bool_ = ScalarType._('Bool', 1, false, 'bool');
  static final byte = ScalarType._('Byte', 8, false, 'bits');
  static final word = ScalarType._('Word', 16, false, 'bits');
  static final dword = ScalarType._('DWord', 32, false, 'bits');
  static final sint = ScalarType._('SInt', 8, true, 'int');
  static final usint = ScalarType._('USInt', 8, false, 'int');
  static final int_ = ScalarType._('Int', 16, true, 'int');
  static final uint = ScalarType._('UInt', 16, false, 'int');
  static final dint = ScalarType._('DInt', 32, true, 'int');
  static final udint = ScalarType._('UDInt', 32, false, 'int');
  static final real = ScalarType._('Real', 32, true, 'real');
  static final time = ScalarType._('Time', 32, true, 'time');
  static final string = ScalarType._('String', 0, false, 'string');

  /// An integer constant whose type is decided by where it is used.
  static final literal = ScalarType._('<literal>', 64, true, 'literal');
  static final void_ = ScalarType._('Void', 0, false, 'void');

  static final Map<String, ScalarType> byName = {
    for (final t in [bool_, byte, word, dword, sint, usint, int_, uint, dint, udint, real, time, string, void_])
      t.name.toUpperCase(): t,
  };

  bool get isInteger => family == 'int' || family == 'bits' || family == 'literal' || family == 'time';

  Object get zero => switch (family) {
        'bool' => false,
        'real' => 0.0,
        'string' => '',
        _ => 0,
      };

  /// Cuts an integer to this type exactly like a 16/32 bit register would.
  Object wrap(Object v) {
    if (v is! int || bits >= 64 || bits == 0) return v;
    final m = v & ((1 << bits) - 1);
    return signed && m >= (1 << (bits - 1)) ? m - (1 << bits) : m;
  }

  bool holds(int v) => signed
      ? v >= -(1 << (bits - 1)) && v < (1 << (bits - 1))
      : v >= 0 && v < (1 << bits);

  @override
  Node create() => Scalar(this, zero);
  @override
  String toString() => name;
}

class ArrayType extends SclType {
  final int lo, hi;
  final SclType element;
  ArrayType(this.lo, this.hi, this.element);
  @override
  String get name => 'Array[$lo..$hi] of ${element.name}';
  @override
  Node create() => ArrayNode(this, List.generate(hi - lo + 1, (_) => element.create()));
}

class Field {
  final String name;
  final SclType type;
  final Object? init;

  /// 'input', 'output', 'inout', 'static', 'temp', 'const'
  final String section;
  final int line;
  const Field(this.name, this.type, this.section, this.line, [this.init]);
}

class StructType extends SclType {
  @override
  final String name;
  final List<Field> fields;
  final Map<String, int> index;
  StructType(this.name, this.fields) : index = {for (var i = 0; i < fields.length; i++) fields[i].name: i};

  @override
  Node create() => StructNode(this, [
        for (final f in fields)
          if (f.init != null && f.type is ScalarType) Scalar(f.type as ScalarType, f.init!) else f.type.create(),
      ]);
}

sealed class Node {}

class Scalar extends Node {
  final ScalarType type;
  Object value;
  Scalar(this.type, this.value);
}

class ArrayNode extends Node {
  final ArrayType type;
  final List<Node> items;
  ArrayNode(this.type, this.items);
  Node at(int i) {
    if (i < type.lo || i > type.hi) {
      throw StateError('array index $i is outside ${type.lo}..${type.hi}');
    }
    return items[i - type.lo];
  }
}

class StructNode extends Node {
  final StructType type;

  /// Mutable on purpose: IN_OUT parameters are bound by replacing the node.
  final List<Node> items;
  StructNode(this.type, this.items);
  Node operator [](String name) {
    final i = type.index[name];
    if (i == null) throw StateError('${type.name} has no "$name"');
    return items[i];
  }

  Object get(String name) => (this[name] as Scalar).value;
  void set(String name, Object v) => (this[name] as Scalar).value = v;
}

void copyNode(Node from, Node to) {
  switch ((from, to)) {
    case (Scalar f, Scalar t):
      t.value = f.value;
    case (ArrayNode f, ArrayNode t):
      for (var i = 0; i < f.items.length; i++) {
        copyNode(f.items[i], t.items[i]);
      }
    case (StructNode f, StructNode t):
      for (var i = 0; i < f.items.length; i++) {
        copyNode(f.items[i], t.items[i]);
      }
    default:
      throw StateError('cannot copy between different structures');
  }
}
