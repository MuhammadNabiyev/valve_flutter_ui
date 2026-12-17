import 'dart:io';
import 'package:plc_core/plc_core.dart';
import 'package:test/test.dart';

Map<String, String> plantSources() {
  final files = Directory('../../plc/src').listSync().whereType<File>().toList()
    ..sort((a, b) => a.path.compareTo(b.path));
  return {for (final f in files) f.uri.pathSegments.last: f.readAsStringSync()};
}

void main() {
  test('the plant program compiles and scans', () {
    final p = SclProgram(plantSources());
    final w = Stopwatch()..start();
    for (var i = 0; i < 200; i++) {
      p.host.now += 20;
      p.scan();
    }
    print('average scan ${w.elapsedMicroseconds / 200} us, blocks ${p.blocks.keys}');
    expect(p.host.warnings, isEmpty);
  });

  String? errorOf(String body, {String vars = ''}) {
    try {
      SclProgram({'t.scl': 'ORGANIZATION_BLOCK "Main"\nVAR_TEMP\na : UInt; d : DInt; w : Word; x : Bool; $vars\nEND_VAR\nBEGIN\n$body\nEND_ORGANIZATION_BLOCK'});
      return null;
    } on SclError catch (e) {
      return '$e';
    }
  }

  test('type errors are reported with file and line', () {
    expect(errorOf('#d := #a;'), isNull);
    expect(errorOf('#a := #d;'), contains('t.scl:6: cannot assign DInt to UInt'));
    expect(errorOf('#a := 70000;'), contains('does not fit'));
    expect(errorOf('#x := #a;'), contains('cannot assign UInt to Bool'));
    expect(errorOf('#a := #w;'), contains('without a conversion'));
    expect(errorOf('IF #a THEN #a := 1; END_IF;'), contains('Bool condition'));
    expect(errorOf('#nope := 1;'), contains('not declared'));
    expect(errorOf('IF #x THEN #a := 1;'), contains('missing'));
  });
}
