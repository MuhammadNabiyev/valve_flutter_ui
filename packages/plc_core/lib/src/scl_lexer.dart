/// Turns Siemens SCL text into tokens.
library;

enum Tok { ident, quoted, local, integer, real, time, string, slice, op, eof }

class Token {
  final Tok kind;
  final String text;
  final Object? value;
  final int line;

  /// True when the literal was written without a type prefix (`5`, `16#0F`).
  const Token(this.kind, this.text, this.line, [this.value]);

  @override
  String toString() => '$kind($text)@$line';
}

class SclError implements Exception {
  final String message;
  final String file;
  final int line;
  SclError(this.message, this.file, this.line);
  @override
  String toString() => '$file:$line: $message';
}

class Lexer {
  final String src;
  final String file;
  int _i = 0;
  int _line = 1;

  Lexer(this.src, this.file);

  static const _ops = [
    ':=', '=>', '<>', '<=', '>=', '..', '+', '-', '*', '/', '(', ')', '[', ']', //
    ',', ';', ':', '.', '=', '<', '>', '&',
  ];

  List<Token> run() {
    final out = <Token>[];
    while (true) {
      _skipBlank();
      if (_i >= src.length) {
        out.add(Token(Tok.eof, '<eof>', _line));
        return out;
      }
      out.add(_next());
    }
  }

  Never _fail(String m) => throw SclError(m, file, _line);

  void _skipBlank() {
    while (_i < src.length) {
      final c = src[_i];
      if (c == '\n') {
        _line++;
        _i++;
      } else if (c == ' ' || c == '\t' || c == '\r' || c == '﻿') {
        _i++;
      } else if (src.startsWith('//', _i)) {
        while (_i < src.length && src[_i] != '\n') {
          _i++;
        }
      } else if (src.startsWith('(*', _i)) {
        _until('*)');
      } else if (c == '{') {
        _until('}');
      } else if (_wordAt('REGION')) {
        while (_i < src.length && src[_i] != '\n') {
          _i++;
        }
      } else if (_wordAt('END_REGION')) {
        _i += 'END_REGION'.length;
      } else {
        return;
      }
    }
  }

  void _until(String end) {
    final e = src.indexOf(end, _i);
    if (e < 0) _fail('"$end" is missing');
    _line += '\n'.allMatches(src.substring(_i, e)).length;
    _i = e + end.length;
  }

  bool _wordAt(String w) {
    if (!src.startsWith(w, _i)) return false;
    final after = _i + w.length;
    return (after >= src.length || !_isWord(src.codeUnitAt(after))) &&
        (_i == 0 || !_isWord(src.codeUnitAt(_i - 1)));
  }

  static bool _isDigit(int c) => c >= 48 && c <= 57;
  static bool _isWord(int c) =>
      _isDigit(c) || (c >= 65 && c <= 90) || (c >= 97 && c <= 122) || c == 95 || c > 127;

  String _word() {
    final s = _i;
    while (_i < src.length && _isWord(src.codeUnitAt(_i))) {
      _i++;
    }
    return src.substring(s, _i);
  }

  Token _next() {
    final c = src.codeUnitAt(_i);
    final ch = src[_i];
    if (ch == '"') {
      final e = src.indexOf('"', _i + 1);
      if (e < 0) _fail('closing " is missing');
      final t = src.substring(_i + 1, e);
      _i = e + 1;
      return Token(Tok.quoted, t, _line);
    }
    if (ch == "'") {
      final e = src.indexOf("'", _i + 1);
      if (e < 0) _fail("closing ' is missing");
      final t = src.substring(_i + 1, e);
      _i = e + 1;
      return Token(Tok.string, t, _line, t);
    }
    if (ch == '#') {
      _i++;
      return Token(Tok.local, _word(), _line);
    }
    if (ch == '%') {
      final m = RegExp(r'%X(\d+)').matchAsPrefix(src, _i);
      if (m == null) _fail('only bit access like %X3 is supported');
      _i = m.end;
      return Token(Tok.slice, m[0]!, _line, int.parse(m[1]!));
    }
    if (_isDigit(c)) return _number();
    if (_isWord(c)) {
      final w = _word();
      if ((w == 'T' || w == 'TIME') && _i < src.length && src[_i] == '#') {
        _i++;
        return _time();
      }
      return Token(Tok.ident, w, _line);
    }
    for (final op in _ops) {
      if (src.startsWith(op, _i)) {
        _i += op.length;
        return Token(Tok.op, op, _line);
      }
    }
    _fail('unexpected character "$ch"');
  }

  Token _number() {
    final based = RegExp(r'(2|8|16)#([0-9A-Fa-f_]+)').matchAsPrefix(src, _i);
    if (based != null) {
      _i = based.end;
      return Token(Tok.integer, based[0]!, _line,
          int.parse(based[2]!.replaceAll('_', ''), radix: int.parse(based[1]!)));
    }
    final real = RegExp(r'\d+\.\d+([eE][+-]?\d+)?').matchAsPrefix(src, _i);
    if (real != null) {
      _i = real.end;
      return Token(Tok.real, real[0]!, _line, double.parse(real[0]!));
    }
    final m = RegExp(r'\d+').matchAsPrefix(src, _i)!;
    _i = m.end;
    return Token(Tok.integer, m[0]!, _line, int.parse(m[0]!));
  }

  Token _time() {
    final m = RegExp(r'(?:(\d+)d_?)?(?:(\d+)h_?)?(?:(\d+)m(?!s)_?)?(?:(\d+)s_?)?(?:(\d+)ms)?', caseSensitive: false)
        .matchAsPrefix(src, _i)!;
    if (m[0]!.isEmpty) _fail('bad TIME literal');
    _i = m.end;
    int g(int n) => int.parse(m[n] ?? '0');
    final ms = ((g(1) * 24 + g(2)) * 60 + g(3)) * 60000 + g(4) * 1000 + g(5);
    return Token(Tok.time, 'T#${m[0]}', _line, ms);
  }
}
