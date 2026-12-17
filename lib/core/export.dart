import 'dart:convert';
import 'dart:io';

/// Cədvəli "Endirilənlər" qovluğuna yazır. Excel Azərbaycan hərflərini düz açsın deyə BOM və nöqtəli vergül işlənir.
Future<String> exportCsv(String name, List<String> header, Iterable<List<Object?>> rows) async {
  final home = Platform.environment['USERPROFILE'] ?? Platform.environment['HOME'] ?? Directory.current.path;
  final dir = Directory('$home${Platform.pathSeparator}Downloads');
  final folder = dir.existsSync() ? dir.path : home;
  final clean = name.replaceAll(RegExp(r'[<>:"/\\|?*]'), '-');
  var file = File('$folder${Platform.pathSeparator}$clean.csv');
  for (var i = 2; file.existsSync(); i++) {
    file = File('$folder${Platform.pathSeparator}$clean ($i).csv');
  }
  await file.writeAsBytes([0xEF, 0xBB, 0xBF, ...utf8.encode([header, ...rows].map((r) => r.map(_cell).join(';')).join('\r\n'))]);
  return file.path;
}

String _cell(Object? v) {
  var s = '${v ?? ''}';
  // Excel "=", "+", "-", "@" ilə başlayan mətni düstur kimi icra etməsin.
  if (v is String && RegExp(r'^[=+\-@\t]').hasMatch(s)) s = "'$s";
  return RegExp('[;"\r\n]').hasMatch(s) ? '"${s.replaceAll('"', '""')}"' : s;
}
