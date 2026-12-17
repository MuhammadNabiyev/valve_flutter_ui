part of 'scl_program.dart';

class _Parser {
  final SclProgram p;
  final List<Token> t;
  final String file;
  int i = 0;
  late Block block;
  _Parser(this.p, this.t, this.file);

  Token get cur => t[i];
  Never fail(String m, [int? line]) => throw SclError(m, file, line ?? cur.line);
  bool isOp(String s) => cur.kind == Tok.op && cur.text == s;
  bool isWord(String s) => cur.kind == Tok.ident && cur.text.toUpperCase() == s;
  bool op(String s) {
    if (!isOp(s)) return false;
    i++;
    return true;
  }

  bool word(String s) {
    if (!isWord(s)) return false;
    i++;
    return true;
  }

  void need(String s) {
    if (!(cur.kind == Tok.op ? op(s) : word(s))) fail('expected "$s" but found "${cur.text}"');
  }

  String name() {
    if (cur.kind != Tok.ident && cur.kind != Tok.quoted) fail('a name is expected, found "${cur.text}"');
    return t[i++].text;
  }

  // ---- declarations ----------------------------------------------------------------------------

  void declarations() {
    while (cur.kind != Tok.eof) {
      final line = cur.line;
      if (word('TYPE')) {
        final n = name();
        _header();
        need('STRUCT');
        final f = fields('static', 'END_STRUCT');
        op(';');
        need('END_TYPE');
        p._rawTypes[n] = f;
      } else if (word('DATA_BLOCK')) {
        final n = name();
        p._rawData.add((n, _bodyUntil('END_DATA_BLOCK', n), file, line));
      } else if (isWord('FUNCTION_BLOCK') || isWord('FUNCTION') || isWord('ORGANIZATION_BLOCK')) {
        _block(t[i++].text.toUpperCase(), line);
      } else {
        fail('unexpected "${cur.text}"');
      }
    }
  }

  List<Token> _bodyUntil(String end, String owner) {
    final start = i;
    while (!isWord(end)) {
      if (cur.kind == Tok.eof) fail('$end is missing for "$owner"');
      i++;
    }
    final body = [...t.sublist(start, i), Token(Tok.eof, '<eof>', cur.line)];
    i++;
    return body;
  }

  void _header() {
    while (true) {
      if (word('VERSION')) {
        need(':');
        i++;
      } else if (word('TITLE')) {
        need('=');
        i++;
      } else if (!word('NON_RETAIN')) {
        return;
      }
    }
  }

  void _block(String keyword, int line) {
    final kind = const {'FUNCTION_BLOCK': 'FB', 'FUNCTION': 'FC', 'ORGANIZATION_BLOCK': 'OB'}[keyword]!;
    final n = name();
    if (p.blocks.containsKey(n)) fail('"$n" is declared twice', line);
    final b = Block(n, kind, file, line);
    if (kind == 'FC') {
      need(':');
      final r = type();
      if (r is! ScalarType) fail('only scalar return types are supported');
      b.returns = r;
    }
    _header();
    b.fields = [..._sections(), if (kind == 'FC') Field(n, b.returns, 'return', line)];
    need('BEGIN');
    b._tokens = _bodyUntil('END_$keyword', n);
    b.endLine = b._tokens.last.line;
    p.blocks[n] = b;
  }

  List<Field> _sections() {
    const sections = {
      'VAR_INPUT': 'input', 'VAR_OUTPUT': 'output', 'VAR_IN_OUT': 'inout', 'VAR_TEMP': 'temp', 'VAR': 'static', //
    };
    final out = <Field>[];
    while (cur.kind == Tok.ident && sections.containsKey(cur.text.toUpperCase())) {
      var s = sections[t[i++].text.toUpperCase()]!;
      if (word('CONSTANT')) s = 'const';
      if (!word('RETAIN')) word('NON_RETAIN');
      out.addAll(fields(s, 'END_VAR'));
    }
    final seen = <String>{};
    for (final f in out) {
      if (!seen.add(f.name)) fail('"${f.name}" is declared twice', f.line);
    }
    return out;
  }

  List<Field> fields(String section, String end) {
    final out = <Field>[];
    while (!word(end)) {
      final line = cur.line;
      final n = name();
      need(':');
      final ty = type();
      Object? init;
      if (op(':=')) {
        if (isOp('(')) {
          while (!op(')')) {
            i++;
          }
        } else {
          init = _constant(ty);
        }
      }
      need(';');
      if (section == 'const' && init == null) fail('constant "$n" has no value', line);
      out.add(Field(n, ty, section, line, init));
    }
    return out;
  }

  Object _constant(SclType ty) {
    final neg = op('-');
    final c = t[i++];
    Object v;
    if (c.kind == Tok.ident && c.text.toUpperCase() == 'TRUE') {
      v = true;
    } else if (c.kind == Tok.ident && c.text.toUpperCase() == 'FALSE') {
      v = false;
    } else if (c.value != null) {
      v = c.value!;
    } else {
      fail('a constant is expected, found "${c.text}"', c.line);
    }
    if (neg) v = v is int ? -v : -(v as double);
    if (ty is ScalarType && v is int && ty.isInteger && !ty.holds(v)) {
      fail('$v does not fit into ${ty.name}', c.line);
    }
    return v;
  }

  SclType type() {
    if (word('ARRAY')) {
      need('[');
      final lo = _constant(ScalarType.dint) as int;
      need('..');
      final hi = _constant(ScalarType.dint) as int;
      need(']');
      need('OF');
      return ArrayType(lo, hi, type());
    }
    final line = cur.line;
    final quoted = cur.kind == Tok.quoted;
    final n = name();
    if (quoted) return _LazyType(p, n, file, line);
    final s = ScalarType.byName[n.toUpperCase()] ?? nativeTypes[n.toUpperCase()];
    if (s == null) fail('unknown type $n', line);
    return s;
  }

  DataBlock dataBlock(String n, int line) {
    _header();
    Block? of;
    StructType ty;
    if (cur.kind == Tok.quoted) {
      final fb = name();
      of = p.blocks[fb];
      if (of == null || of.kind != 'FB') fail('"$fb" is not a function block', line);
      ty = of.instance;
    } else {
      ty = StructType(n, _sections());
    }
    need('BEGIN');
    return DataBlock(n, ty.create() as StructNode, of);
  }

  // ---- statements ------------------------------------------------------------------------------

  Stmt statements(Set<String> ends) {
    final list = <Stmt>[];
    while (true) {
      if (cur.kind == Tok.eof) {
        if (ends.contains('<eof>')) break;
        fail('missing ${ends.join(' / ')}');
      }
      if (cur.kind == Tok.ident && ends.contains(cur.text.toUpperCase())) break;
      if (ends.contains('<label>') && _atLabel()) break;
      if (op(';')) continue;
      final line = cur.line;
      final s = statement();
      list.add((f) {
        f.trace?.executed.add(line);
        return s(f);
      });
    }
    if (list.length == 1) return list[0];
    return (f) {
      for (final s in list) {
        final r = s(f);
        if (r != kNext) return r;
      }
      return kNext;
    };
  }

  Stmt statement() {
    if (word('IF')) return _if();
    if (word('CASE')) return _case();
    if (word('FOR')) return _for();
    if (word('WHILE')) return _while();
    for (final (w, code) in const [('RETURN', kReturn), ('EXIT', kExit), ('CONTINUE', kContinue)]) {
      if (word(w)) {
        need(';');
        return (_) => code;
      }
    }
    return _assignOrCall();
  }

  Ex boolean() {
    final line = cur.line;
    final e = expr();
    if (e.type != ScalarType.bool_) fail('a Bool condition is expected, found ${e.type.name}', line);
    return e;
  }

  Stmt _if() {
    final arms = <(Ex, Stmt)>[];
    Stmt? otherwise;
    do {
      final c = boolean();
      need('THEN');
      arms.add((c, statements(const {'ELSIF', 'ELSE', 'END_IF'})));
    } while (word('ELSIF'));
    if (word('ELSE')) otherwise = statements(const {'END_IF'});
    need('END_IF');
    need(';');
    return (f) {
      for (final (c, body) in arms) {
        if (c.eval(f) as bool) return body(f);
      }
      return otherwise == null ? kNext : otherwise(f);
    };
  }

  Stmt _while() {
    final c = boolean();
    need('DO');
    final body = statements(const {'END_WHILE'});
    need('END_WHILE');
    need(';');
    return (f) {
      var guard = 0;
      while (c.eval(f) as bool) {
        if (++guard > 1000000) throw StateError('WHILE does not end (cycle time exceeded)');
        final r = body(f);
        if (r == kReturn) return r;
        if (r == kExit) break;
      }
      return kNext;
    };
  }

  /// A label is a literal or a constant followed by ':' ',' or '..'.
  bool _atLabel() {
    var k = i;
    if (t[k].kind == Tok.op && t[k].text == '-') k++;
    if (t[k].kind != Tok.integer && t[k].kind != Tok.local) return false;
    final n = t[k + 1];
    return n.kind == Tok.op && (n.text == ':' || n.text == ',' || n.text == '..');
  }

  int _label() {
    if (cur.kind != Tok.local) return _constant(ScalarType.dint) as int;
    final c = t[i++];
    final idx = block.tempIndex[c.text];
    final fld = idx == null ? null : block.temps[idx];
    if (fld == null || fld.section != 'const') fail('CASE label must be a constant', c.line);
    return fld.init! as int;
  }

  Stmt _case() {
    final line = cur.line;
    final sel = expr();
    if (sel.type is! ScalarType || !sel.scalar.isInteger) fail('CASE needs an integer', line);
    need('OF');
    final arms = <(List<(int, int)>, Stmt)>[];
    Stmt? otherwise;
    while (!isWord('END_CASE')) {
      if (word('ELSE')) {
        op(':');
        otherwise = statements(const {'END_CASE'});
        break;
      }
      if (!_atLabel()) fail('a CASE label is expected, found "${cur.text}"');
      final ranges = <(int, int)>[];
      do {
        final a = _label();
        ranges.add((a, op('..') ? _label() : a));
      } while (op(','));
      need(':');
      arms.add((ranges, statements(const {'<label>', 'ELSE', 'END_CASE'})));
    }
    need('END_CASE');
    need(';');
    return (f) {
      final v = sel.eval(f) as int;
      for (final (ranges, body) in arms) {
        for (final (a, b) in ranges) {
          if (v >= a && v <= b) return body(f);
        }
      }
      return otherwise == null ? kNext : otherwise(f);
    };
  }

  Stmt _for() {
    final line = cur.line;
    final v = primary();
    if (v.ref == null || v.type is! ScalarType || v.scalar.family != 'int') {
      fail('FOR needs an integer variable', line);
    }
    need(':=');
    final from = expr();
    need('TO');
    final to = expr();
    final by = word('BY') ? expr() : null;
    need('DO');
    for (final e in [from, to, if (by != null) by]) {
      _checkAssign(v.type, e, line);
    }
    final body = statements(const {'END_FOR'});
    need('END_FOR');
    need(';');
    return (f) {
      final cell = v.ref!(f) as Scalar;
      final end = to.eval(f) as int;
      final step = by == null ? 1 : by.eval(f) as int;
      for (var k = from.eval(f) as int; step > 0 ? k <= end : k >= end; k += step) {
        cell.value = k;
        final r = body(f);
        if (r == kReturn) return r;
        if (r == kExit) break;
      }
      return kNext;
    };
  }

  Stmt _asStatement(Ex call) {
    need(';');
    return (f) {
      call.eval(f);
      return kNext;
    };
  }

  Stmt _assignOrCall() {
    final line = cur.line;
    final calls = t[i + 1].kind == Tok.op && t[i + 1].text == '(';
    if (cur.kind == Tok.quoted && calls) {
      final n = name();
      final b = p.blocks[n];
      if (b != null && b.kind == 'FC') return _asStatement(_callFunction(b, line));
      final db = p.data[n];
      if (db?.of == null) fail('"$n" cannot be called', line);
      final call = _callInstance((_) => db.node, db!.of!.instance, db.of, line);
      need(';');
      return call;
    }
    if (cur.kind == Tok.ident && calls) return _asStatement(expr());

    final target = primary(write: true);
    if (isOp('(')) {
      final ty = _real(target.type);
      if (ty is! StructType) fail('"${target.text}" cannot be called', line);
      final call = _callInstance((f) => target.ref!(f) as StructNode, ty, p.blocks[ty.name], line);
      need(';');
      return call;
    }
    need(':=');
    final value = expr();
    need(';');
    return _store(target, value, line);
  }

  Stmt _store(Ex target, Ex value, int line) {
    final text = target.text;
    if (target is _SliceEx) {
      _checkAssign(ScalarType.bool_, value, line);
      final mask = 1 << target.bit;
      return (f) {
        final s = target.word(f) as Scalar;
        final on = value.eval(f) as bool;
        s.value = on ? (s.value as int) | mask : (s.value as int) & ~mask;
        f.trace?.put(line, text, on);
        return kNext;
      };
    }
    if (target.ref == null) fail('"$text" cannot be written', line);
    final ty = _real(target.type);
    if (ty is! ScalarType) {
      if (value.ref == null || _real(value.type).name != ty.name) {
        fail('cannot assign ${value.type.name} to ${ty.name}', line);
      }
      return (f) {
        copyNode(value.ref!(f), target.ref!(f));
        return kNext;
      };
    }
    _checkAssign(ty, value, line);
    return (f) {
      final v = ty.wrap(value.eval(f));
      (target.ref!(f) as Scalar).value = v;
      f.trace?.put(line, text, v);
      return kNext;
    };
  }

  void _checkAssign(SclType to, Ex e, int line) {
    final a = _real(to), b = _real(e.type);
    if (a is! ScalarType || b is! ScalarType) {
      if (a.name != b.name) fail('cannot assign ${b.name} to ${a.name}', line);
      return;
    }
    if (a == b) return;
    if (b == ScalarType.literal) {
      final c = e.constant;
      if (a.isInteger && a.family != 'time') {
        if (c is int && !a.holds(c)) fail('$c does not fit into ${a.name}', line);
        return;
      }
    } else if (widens(b, a)) {
      return;
    }
    fail('cannot assign ${b.name} to ${a.name} without a conversion', line);
  }

  static bool widens(ScalarType from, ScalarType to) {
    if (from.family == 'bits' && to.family == 'bits') return to.bits >= from.bits;
    if (from.family == 'int' && to.family == 'int') {
      if (from.signed == to.signed) return to.bits >= from.bits;
      return to.signed && to.bits > from.bits;
    }
    return from.family == 'int' && to.family == 'real' && from.bits <= 16;
  }

  // ---- calls -----------------------------------------------------------------------------------

  /// `name := value` and `name => target` pairs, with their lines.
  (Map<String, (Ex, int)>, Map<String, (Ex, int)>) _arguments() {
    final ins = <String, (Ex, int)>{}, outs = <String, (Ex, int)>{};
    need('(');
    while (!op(')')) {
      final line = cur.line;
      final n = name();
      if (op('=>')) {
        outs[n] = (primary(write: true), line);
      } else {
        need(':=');
        ins[n] = (expr(), line);
      }
      if (!isOp(')')) need(',');
    }
    return (ins, outs);
  }

  Stmt _callInstance(StructNode Function(Frame) inst, StructType ty, Block? fb, int line) {
    final native = nativeBlocks[ty.name.toUpperCase()];
    if (fb == null && native == null) fail('"${ty.name}" is not a function block', line);
    final (ins, outs) = _arguments();
    final before = <void Function(Frame, StructNode)>[], after = <void Function(Frame, StructNode)>[];
    ins.forEach((n, a) {
      final (e, at) = a;
      final idx = ty.index[n];
      if (idx == null) fail('"${ty.name}" has no parameter "$n"', at);
      final fld = ty.fields[idx];
      if (fld.section == 'inout') {
        if (e.ref == null) fail('"$n" needs a variable', at);
        if (native == null && _real(fld.type).name != _real(e.type).name) {
          fail('"$n" expects ${fld.type.name}, found ${e.type.name}', at);
        }
        before.add((f, s) => s.items[idx] = e.ref!(f));
      } else if (fld.section == 'input') {
        _checkAssign(fld.type, e, at);
        final st = _real(fld.type) as ScalarType;
        before.add((f, s) => (s.items[idx] as Scalar).value = st.wrap(e.eval(f)));
      } else {
        fail('"$n" is not an input', at);
      }
    });
    if (fb != null) {
      for (final f in ty.fields) {
        if (f.section == 'inout' && !ins.containsKey(f.name)) fail('IN_OUT "${f.name}" is not connected', line);
      }
    }
    outs.forEach((n, a) {
      final idx = ty.index[n];
      if (idx == null || ty.fields[idx].section != 'output') fail('"${ty.name}" has no output "$n"', a.$2);
      final target = a.$1;
      after.add((f, s) => (target.ref!(f) as Scalar).value = (s.items[idx] as Scalar).value);
    });
    return (f) {
      final s = inst(f);
      for (final b in before) {
        b(f, s);
      }
      if (fb != null) {
        p.callBlock(fb, s, fb.newTemps());
      } else {
        native!(p.host, s);
      }
      for (final a in after) {
        a(f, s);
      }
      return kNext;
    };
  }

  Ex _callFunction(Block fc, int line) {
    final (ins, outs) = _arguments();
    final before = <void Function(Frame, List<Node>)>[], after = <void Function(Frame, List<Node>)>[];
    for (final fld in fc.temps) {
      final idx = fc.tempIndex[fld.name]!;
      if (fld.section == 'input' || fld.section == 'inout') {
        final a = ins.remove(fld.name);
        if (a == null) fail('"${fc.name}" needs "${fld.name}"', line);
        final (e, at) = a;
        if (fld.section == 'inout') {
          if (e.ref == null) fail('"${fld.name}" needs a variable', at);
          before.add((f, s) => s[idx] = e.ref!(f));
        } else {
          _checkAssign(fld.type, e, at);
          final st = _real(fld.type) as ScalarType;
          before.add((f, s) => (s[idx] as Scalar).value = st.wrap(e.eval(f)));
        }
      } else if (fld.section == 'output') {
        final a = outs.remove(fld.name);
        if (a == null) fail('"${fc.name}" needs "${fld.name}"', line);
        final (target, at) = a;
        if (_real(target.type) != _real(fld.type)) fail('"${fld.name}" is ${fld.type.name}', at);
        after.add((f, s) => (target.ref!(f) as Scalar).value = (s[idx] as Scalar).value);
      }
    }
    for (final n in [...ins.keys, ...outs.keys]) {
      fail('"${fc.name}" has no parameter "$n"', line);
    }
    final ret = fc.tempIndex[fc.name]!;
    return Ex(fc.returns, text: fc.name, (f) {
      final s = fc.newTemps();
      for (final b in before) {
        b(f, s);
      }
      p.callBlock(fc, null, s);
      for (final a in after) {
        a(f, s);
      }
      final v = (s[ret] as Scalar).value;
      if (fc.returns != ScalarType.void_) f.trace?.put(line, fc.name, v);
      return v;
    });
  }

  Ex _callNative(String n, int line) {
    final fn = nativeFunctions[n.toUpperCase()];
    if (fn == null) return _callConversion(n, line);
    final (ins, _) = _arguments();
    for (final k in fn.params.keys) {
      if (!ins.containsKey(k)) fail('$n needs "$k"', line);
    }
    for (final k in ins.keys) {
      if (!fn.params.containsKey(k)) fail('$n has no parameter "$k"', line);
    }
    ScalarType? generic;
    for (final k in fn.params.keys) {
      final want = fn.params[k];
      final (e, at) = ins[k]!;
      if (want != null) {
        _checkAssign(want, e, at);
      } else if (e.type != ScalarType.literal) {
        if (generic != null && generic != e.type) fail('$n mixes ${generic.name} and ${e.type.name}', at);
        generic = e.scalar;
      }
    }
    final args = [for (final k in fn.params.keys) ins[k]!.$1];
    return Ex(fn.returns ?? generic ?? ScalarType.literal,
        text: n, (f) => fn.run(p.host, [for (final a in args) a.eval(f)]));
  }

  /// UINT_TO_DINT(x) and friends.
  Ex _callConversion(String n, int line) {
    final m = RegExp(r'^([A-Za-z]+)_TO_([A-Za-z]+)$').firstMatch(n);
    final from = m == null ? null : ScalarType.byName[m[1]!.toUpperCase()];
    final to = m == null ? null : ScalarType.byName[m[2]!.toUpperCase()];
    if (from == null || to == null) fail('unknown function $n', line);
    need('(');
    final e = expr();
    need(')');
    _checkAssign(from, e, line);
    final checks = from.family == 'int' && to.family == 'int';
    return Ex(to, text: n, (f) {
      final x = e.eval(f);
      final v = convert(from, to, x);
      if (checks && v != x && p.host.warnings.length < 200) {
        p.host.warnings.add('$file:$line: $n lost the value $x');
      }
      return v;
    });
  }

  // ---- expressions -----------------------------------------------------------------------------

  static const _levels = [
    ['OR'],
    ['XOR'],
    ['AND', '&'],
    ['=', '<>'],
    ['<', '<=', '>', '>='],
    ['+', '-'],
    ['*', '/', 'MOD'],
  ];

  Ex expr([int level = 0]) {
    if (level == _levels.length) return unary();
    var a = expr(level + 1);
    while (true) {
      final w = cur.text.toUpperCase();
      if ((cur.kind != Tok.op && cur.kind != Tok.ident) || !_levels[level].contains(w)) return a;
      final line = cur.line;
      i++;
      a = _binary(w == '&' ? 'AND' : w, a, expr(level + 1), line);
    }
  }

  Ex unary() {
    final line = cur.line;
    if (word('NOT')) {
      final e = unary();
      if (e.type == ScalarType.bool_) return Ex(ScalarType.bool_, (f) => !(e.eval(f) as bool));
      if (e.type is ScalarType && e.scalar.family == 'bits') {
        return Ex(e.type, (f) => e.scalar.wrap(~(e.eval(f) as int)));
      }
      fail('NOT does not work on ${e.type.name}', line);
    }
    if (op('-')) {
      final e = unary();
      final c = e.constant;
      if (c is int) return Ex(e.type, (_) => -c, constant: -c);
      if (e.scalar.family == 'real') return Ex(e.type, (f) => -(e.eval(f) as double));
      return Ex(e.type, (f) => e.scalar.wrap(-(e.eval(f) as int)));
    }
    return primary();
  }

  Ex _binary(String o, Ex a, Ex b, int line) {
    final ta = _real(a.type), tb = _real(b.type);
    if (ta is! ScalarType || tb is! ScalarType) fail('operator $o needs simple values', line);
    final t = _common(ta, tb, o, line);
    if (o == 'AND' || o == 'OR' || o == 'XOR') {
      if (t == ScalarType.bool_) {
        // Both sides are always evaluated, as on the CPU.
        return Ex(t, (f) {
          final x = a.eval(f) as bool, y = b.eval(f) as bool;
          return o == 'AND' ? x && y : (o == 'OR' ? x || y : x != y);
        });
      }
      if (t.family != 'bits') fail('$o does not work on ${t.name}', line);
      return Ex(t, (f) {
        final x = a.eval(f) as int, y = b.eval(f) as int;
        return o == 'AND' ? x & y : (o == 'OR' ? x | y : x ^ y);
      });
    }
    if (o == '=') return Ex(ScalarType.bool_, (f) => a.eval(f) == b.eval(f));
    if (o == '<>') return Ex(ScalarType.bool_, (f) => a.eval(f) != b.eval(f));
    if (t == ScalarType.bool_) fail('$o does not work on Bool', line);
    if (o.startsWith('<') || o.startsWith('>')) {
      return Ex(ScalarType.bool_, (f) {
        final x = a.eval(f) as num, y = b.eval(f) as num;
        return switch (o) { '<' => x < y, '<=' => x <= y, '>' => x > y, _ => x >= y };
      });
    }
    if (t.family == 'bits') fail('$o does not work on ${t.name}', line);
    if (t.family == 'real') {
      return Ex(t, (f) {
        final x = (a.eval(f) as num).toDouble(), y = (b.eval(f) as num).toDouble();
        return switch (o) { '+' => x + y, '-' => x - y, '*' => x * y, _ => x / y };
      });
    }
    int calc(int x, int y) {
      if ((o == '/' || o == 'MOD') && y == 0) throw StateError('$file:$line: division by zero');
      return switch (o) { '+' => x + y, '-' => x - y, '*' => x * y, '/' => x ~/ y, _ => x.remainder(y) };
    }

    final ca = a.constant, cb = b.constant;
    if (ca is int && cb is int) {
      final c = calc(ca, cb);
      return Ex(t, (_) => c, constant: c);
    }
    return Ex(t, (f) => t.wrap(calc(a.eval(f) as int, b.eval(f) as int)));
  }

  ScalarType _common(ScalarType a, ScalarType b, String o, int line) {
    if (a == b) return a;
    if (a == ScalarType.literal && b.isInteger && b.family != 'time') return b;
    if (b == ScalarType.literal && a.isInteger && a.family != 'time') return a;
    if (widens(a, b)) return b;
    if (widens(b, a)) return a;
    fail('$o between ${a.name} and ${b.name} needs a conversion', line);
  }

  Ex primary({bool write = false}) {
    final k = cur;
    i++;
    switch (k.kind) {
      case Tok.integer:
        return Ex(ScalarType.literal, (_) => k.value!, text: k.text, constant: k.value);
      case Tok.real:
        return Ex(ScalarType.real, (_) => k.value!, text: k.text, constant: k.value);
      case Tok.time:
        return Ex(ScalarType.time, (_) => k.value!, text: k.text, constant: k.value);
      case Tok.string:
        return Ex(ScalarType.string, (_) => k.value!, text: k.text, constant: k.value);
      case Tok.op when k.text == '(':
        final e = expr();
        need(')');
        return Ex(e.type, e.eval, constant: e.constant);
      case Tok.ident:
        final u = k.text.toUpperCase();
        if (u == 'TRUE' || u == 'FALSE') return Ex(ScalarType.bool_, (_) => u == 'TRUE', text: u);
        if (isOp('(')) return _callNative(k.text, k.line);
        fail('unknown name "${k.text}" (local variables start with #)', k.line);
      case Tok.quoted:
        if (isOp('(')) {
          final b = p.blocks[k.text];
          if (b == null || b.kind != 'FC') fail('"${k.text}" is not a function', k.line);
          return _callFunction(b, k.line);
        }
        final db = p.data[k.text];
        if (db == null) fail('data block "${k.text}" does not exist', k.line);
        return _path(db.node.type, (_) => db.node, '"${k.text}"', k.line);
      case Tok.local:
        return _local(k, write);
      default:
        fail('unexpected "${k.text}"', k.line);
    }
  }

  Ex _local(Token k, bool write) {
    final ti = block.tempIndex[k.text];
    final si = ti == null ? block.instance.index[k.text] : null;
    if (ti == null && si == null) fail('"#${k.text}" is not declared in "${block.name}"', k.line);
    final fld = ti != null ? block.temps[ti] : block.instance.fields[si!];
    if (fld.section == 'const') {
      if (write) fail('constant "#${k.text}" cannot be written', k.line);
      return Ex(_real(fld.type), (_) => fld.init!, text: k.text, constant: fld.init);
    }
    if (write && fld.section == 'input') fail('input "#${k.text}" cannot be written', k.line);
    return _path(fld.type, ti != null ? (f) => f.temps[ti] : (f) => f.inst!.items[si!], k.text, k.line);
  }

  /// Follows `.member`, `[index]` and `.%X3` after a variable.
  Ex _path(SclType start, Node Function(Frame) startRef, String startText, int line) {
    var ty = _real(start);
    var ref = startRef;
    var text = startText;
    while (true) {
      final r = ref;
      if (op('[')) {
        final a = ty;
        if (a is! ArrayType) fail('"$text" is not an array', line);
        final idx = expr();
        if (idx.type is! ScalarType || !idx.scalar.isInteger) fail('array index must be an integer', line);
        final c = idx.constant;
        if (c is int && (c < a.lo || c > a.hi)) fail('index $c is outside ${a.lo}..${a.hi}', line);
        need(']');
        ref = (f) => (r(f) as ArrayNode).at(idx.eval(f) as int);
        text = '$text[${idx.text.isEmpty ? '…' : idx.text}]';
        ty = _real(a.element);
      } else if (isOp('.') && t[i + 1].kind == Tok.slice) {
        final bit = t[i + 1].value as int;
        final w = ty;
        if (w is! ScalarType || w.family != 'bits' || bit >= w.bits) fail('no bit $bit in "$text"', line);
        i += 2;
        return _SliceEx(ref, bit, '$text.%X$bit', line);
      } else if (op('.')) {
        final s = ty;
        final n = name();
        if (s is! StructType || !s.index.containsKey(n)) fail('"$text" has no member "$n"', line);
        final k = s.index[n]!;
        ref = (f) => (r(f) as StructNode).items[k];
        text = '$text.$n';
        ty = _real(s.fields[k].type);
      } else {
        break;
      }
    }
    final r = ref, label = text;
    if (ty is! ScalarType) {
      return Ex(ty, (_) => throw StateError('"$label" has no single value'), ref: r, text: label);
    }
    return Ex(ty, (f) {
      final v = (r(f) as Scalar).value;
      f.trace?.put(line, label, v);
      return v;
    }, ref: r, text: label);
  }
}
