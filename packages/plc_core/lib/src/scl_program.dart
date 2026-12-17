/// Parses SCL sources, checks types like a compiler would, and turns every block into Dart closures.
library;

import 'scl_lexer.dart';
import 'scl_natives.dart';
import 'scl_types.dart';

part 'scl_parser.dart';

/// Values seen while one block instance ran, keyed by source line. Feeds the "online" code view.
class Trace {
  final Map<int, Map<String, Object>> values = {};
  final Set<int> executed = {};
  void clear() {
    values.clear();
    executed.clear();
  }

  void put(int line, String text, Object v) => (values[line] ??= {})[text] = v;
}

class Frame {
  final StructNode? inst;
  final List<Node> temps;
  final Trace? trace;
  Frame(this.inst, this.temps, this.trace);
}

const int kNext = 0, kReturn = 1, kExit = 2, kContinue = 3;
typedef Stmt = int Function(Frame f);

/// A compiled expression.
class Ex {
  final SclType type;
  final Object Function(Frame) eval;
  final Node Function(Frame)? ref;
  final String text;

  /// Known at compile time for literals, so that range errors are caught early.
  final Object? constant;
  Ex(this.type, this.eval, {this.ref, this.text = '', this.constant});
  ScalarType get scalar => type as ScalarType;
}

const _persistentSections = {'input', 'output', 'inout', 'static'};

class Block {
  final String name;

  /// 'FB', 'FC', 'OB'
  final String kind;
  final String file;
  final int line;
  int endLine = 0;
  late final List<Field> fields;
  late final StructType instance;
  late final List<Field> temps;
  late final Map<String, int> tempIndex;
  ScalarType returns = ScalarType.void_;
  Stmt body = (_) => kNext;
  late List<Token> _tokens;
  Block(this.name, this.kind, this.file, this.line);

  bool _persistent(Field f) => kind == 'FB' && _persistentSections.contains(f.section);

  List<Node> newTemps() => [
        for (final t in temps)
          if (t.init != null && t.type is ScalarType) Scalar(t.type as ScalarType, t.init!) else t.type.create(),
      ];
}

class DataBlock {
  final String name;
  final StructNode node;

  /// Set when this is the instance of a function block.
  final Block? of;
  DataBlock(this.name, this.node, this.of);
}

/// What the running program needs from its surroundings.
class Host {
  final inputs = List<int>.filled(2048, 0);
  final outputs = List<int>.filled(2048, 0);

  /// PLC clock in milliseconds.
  int now = 0;
  Block? monitorBlock;
  StructNode? monitorInstance;
  final Trace trace = Trace();
  final List<String> warnings = [];
}

class SclProgram {
  final Map<String, String> sources;
  final Host host = Host();
  final Map<String, Block> blocks = {};
  final Map<String, DataBlock> data = {};
  final Map<String, StructType> types = {};
  final Map<String, List<Field>> _rawTypes = {};
  final List<(String, List<Token>, String, int)> _rawData = [];
  final Map<String, StructType> _instanceTypes = {};

  /// [sources]: file name to SCL text, compiled together like one TIA source folder.
  SclProgram(this.sources) {
    for (final e in sources.entries) {
      _Parser(this, Lexer(e.value, e.key).run(), e.key).declarations();
    }
    for (final b in blocks.values) {
      b.temps = b.fields.where((f) => !b._persistent(f)).toList();
      b.tempIndex = {for (var i = 0; i < b.temps.length; i++) b.temps[i].name: i};
      b.instance = _instanceType(b);
    }
    for (final (name, tokens, file, line) in _rawData) {
      data[name] = _Parser(this, tokens, file).dataBlock(name, line);
    }
    for (final b in blocks.values) {
      final p = _Parser(this, b._tokens, b.file)..block = b;
      b.body = p.statements(const {'<eof>'});
    }
  }

  StructType _instanceType(Block b) =>
      _instanceTypes[b.name] ??= StructType(b.name, b.fields.where(b._persistent).toList());

  SclType namedType(String name, String file, int line) {
    final done = types[name];
    if (done != null) return done;
    final raw = _rawTypes[name];
    if (raw != null) return types[name] = StructType(name, raw);
    final b = blocks[name];
    if (b != null && b.kind == 'FB') return _instanceType(b);
    throw SclError('unknown type "$name"', file, line);
  }

  StructNode db(String name) => data[name]!.node;

  int callBlock(Block b, StructNode? inst, List<Node> temps) {
    final watched = identical(host.monitorBlock, b) && identical(host.monitorInstance, inst);
    if (watched) host.trace.clear();
    return b.body(Frame(inst, temps, watched ? host.trace : null));
  }

  /// One pass of OB1.
  void scan() {
    final ob = blocks['Main'];
    if (ob == null) throw StateError('OB "Main" is missing');
    callBlock(ob, null, ob.newTemps());
  }
}

/// Resolved when first used, because blocks and types may be declared in any order.
class _LazyType extends SclType {
  final SclProgram p;
  @override
  final String name;
  final String file;
  final int line;
  _LazyType(this.p, this.name, this.file, this.line);
  late final SclType real = p.namedType(name, file, line);
  @override
  Node create() => real.create();
}

SclType _real(SclType t) => t is _LazyType ? t.real : t;

/// `#Bits.%X3`: one bit of a word.
class _SliceEx extends Ex {
  final Node Function(Frame) word;
  final int bit;
  _SliceEx(this.word, this.bit, String text, int line)
      : super(ScalarType.bool_, (f) {
          final v = (((word(f) as Scalar).value as int) >> bit) & 1 == 1;
          f.trace?.put(line, text, v);
          return v;
        }, text: text);
}
