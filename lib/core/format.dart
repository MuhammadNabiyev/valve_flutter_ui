/// Azərbaycan dilində tarix, vaxt, ədəd və PLC ünvanları.
abstract final class Fmt {
  static const months = ['yan', 'fev', 'mar', 'apr', 'may', 'iyn', 'iyl', 'avq', 'sen', 'okt', 'noy', 'dek'];
  static const notWired = 65535;

  static String _2(int v) => v.toString().padLeft(2, '0');
  static String clock(DateTime t) => '${_2(t.hour)}:${_2(t.minute)}';
  static String clockSeconds(DateTime t) => '${clock(t)}:${_2(t.second)}';
  static String date(DateTime t) => '${t.day} ${months[t.month - 1]} ${t.year}';
  static String dayMonth(DateTime t) => '${t.day} ${months[t.month - 1]}';

  /// Bu gün olan hadisədə yalnız saat, qalanlarında tarix də.
  static String stamp(DateTime? t, {bool seconds = false}) {
    if (t == null) return '—';
    final now = DateTime.now();
    final c = seconds ? clockSeconds(t) : clock(t);
    if (t.year == now.year && t.month == now.month && t.day == now.day) return c;
    return '${t.year == now.year ? dayMonth(t) : date(t)}, $c';
  }

  static String duration(Duration d) {
    if (d.inSeconds < 60) return '${d.inSeconds} san';
    if (d.inMinutes < 60) return '${d.inMinutes} dəq';
    if (d.inHours < 24) return '${d.inHours} saat ${d.inMinutes % 60} dəq';
    return '${d.inDays} gün ${d.inHours % 24} saat';
  }

  static String percent(double? v) => v == null ? '—' : '${(v.clamp(0, 1) * 100).round()}%';

  static String number(double v, [int decimals = 1]) {
    final s = v.toStringAsFixed(decimals);
    final parts = s.split('.');
    final grouped = parts[0].replaceAllMapped(RegExp(r'(\d)(?=(\d{3})+$)'), (m) => '${m[1]} ');
    return parts.length == 1 ? grouped : '$grouped,${parts[1]}';
  }

  static String area(double m2) => m2 >= 10000 ? '${number(m2 / 10000, m2 >= 100000 ? 1 : 2)} ha' : '${number(m2, 0)} m²';
  static String length(double m) => m >= 1000 ? '${number(m / 1000, 2)} km' : '${number(m, 0)} m';

  /// Siemens yazılışı: I1.0, Q0.3, IW256, QW258.
  static String io(String area, int? a) {
    if (a == null || a == notWired) return '—';
    return switch (area) {
      'DI' => 'I${a >> 3}.${a & 7}',
      'DO' => 'Q${a >> 3}.${a & 7}',
      'AI' => 'IW$a',
      _ => 'QW$a',
    };
  }

  /// "I1.0" -> 8, boş -> qoşulmayıb, səhv yazılış -> null.
  static int? parseIo(String area, String text) {
    final s = text.trim().toUpperCase().replaceAll(',', '.').replaceAll(' ', '').replaceAll('%', '');
    if (s.isEmpty || s == '—' || s == '-') return notWired;
    final digital = area == 'DI' || area == 'DO';
    final m = digital ? RegExp(r'^[IEQA]?(\d{1,3})\.([0-7])$').firstMatch(s) : RegExp(r'^(?:[IEQA]W)?(\d{1,4})$').firstMatch(s);
    if (m == null) return null;
    final a = digital ? int.parse(m[1]!) * 8 + int.parse(m[2]!) : int.parse(m[1]!);
    if (digital) return int.parse(m[1]!) <= 255 ? a : null;
    return a >= 256 && a <= 2046 && a.isEven ? a : null;
  }
}

/// Avadanlığın PLC-yə qoşulan siqnalları: ad, ünvan sahəsi, izah. Sıra PLC-dəki ilə eynidir.
class IoSignal {
  const IoSignal(this.name, this.area, this.label, this.detail, {this.optional = true});
  final String name, area, label, detail;
  final bool optional;

  static const valve = [
    IoSignal('diOpen', 'DI', 'Açıq son açarı', 'Klapan tam açılanda 24 V'),
    IoSignal('diClosed', 'DI', 'Bağlı son açarı', 'Klapan tam bağlananda 24 V'),
    IoSignal('diHealthy', 'DI', 'Mühərrik sazdır', 'İstilik relesi normaldırsa 24 V'),
    IoSignal('diRemote', 'DI', 'Uzaqdan rejim', 'Seçici açar "uzaqdan"dadırsa 24 V'),
    IoSignal('doOpen', 'DO', 'Açma relesi', 'Kontaktor, açma istiqaməti', optional: false),
    IoSignal('doClose', 'DO', 'Bağlama relesi', 'Kontaktor, bağlama istiqaməti', optional: false),
    IoSignal('aiPosition', 'AI', 'Mövqe ötürücüsü', '4–20 mA, 0–100%', optional: false),
  ];
  static const pump = [
    IoSignal('diRunning', 'DI', 'İşləyir', 'Kontaktorun köməkçi kontaktı'),
    IoSignal('diHealthy', 'DI', 'Mühərrik sazdır', 'İstilik relesi normaldırsa 24 V'),
    IoSignal('diRemote', 'DI', 'Uzaqdan rejim', 'Seçici açar "uzaqdan"dadırsa 24 V'),
    IoSignal('doRun', 'DO', 'İşə salma relesi', 'Kontaktor və ya çeviricinin start girişi', optional: false),
    IoSignal('aqSpeed', 'AO', 'Sürət tapşırığı', '4–20 mA, tezlik çeviricisinə', optional: false),
    IoSignal('aiSpeed', 'AI', 'Faktiki sürət', '4–20 mA, çeviricidən'),
  ];
  static const sensor = [IoSignal('aiValue', 'AI', 'Ölçü', '4–20 mA', optional: false)];

  static List<IoSignal> of(String kind) => switch (kind) { 'valve' => valve, 'pump' => pump, 'sensor' => sensor, _ => const [] };

  /// Bu avadanlıq üçün mənalı olan siqnallar.
  static List<IoSignal> used(String kind, Map<String, Object?> props) => [
        for (final s in of(kind))
          if (!(s.name == 'aiPosition' && props['mode'] == 'onoff') && !((s.name == 'aqSpeed' || s.name == 'aiSpeed') && props['drive'] != 'vfd')) s,
      ];
}
