import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:plc_core/plc_core.dart';
import 'package:vc_ui/vc_ui.dart';
import 'bench.dart';

const _titles = {
  '10_Types.scl': 'Məlumat tipləri',
  '20_Data.scl': 'Məlumat blokları',
  '30_IoAccess.scl': 'Giriş və çıxış',
  '40_FB_Valve.scl': 'Klapan',
  '41_FB_Pump.scl': 'Nasos',
  '50_FB_System.scl': 'Sistem, server nəzarəti',
  '51_FB_Config.scl': 'Siyahının qəbulu',
  '52_FB_Plant.scl': 'Bütün avadanlıq',
  '60_FB_Comm.scl': 'Modbus TCP',
  '90_Main.scl': 'OB1, əsas dövr',
};

/// PLC-nin öz SCL kodu. Seçilmiş klapan və ya nasosun bloku canlıdır: icra olunan sətirlər və dəyişənlərin dəyərləri.
class ProgramView extends StatefulWidget {
  const ProgramView({super.key, required this.bench});
  final Bench bench;
  @override
  State<ProgramView> createState() => _ProgramViewState();
}

class _ProgramViewState extends State<ProgramView> {
  late String _file = _monitored ?? '40_FB_Valve.scl';
  FieldDevice? _followed;
  final _scroll = ScrollController();
  static const _lineHeight = 19.0;

  /// Canlı blok açılanda başlıq şərhinə yox, işləyən sətirlərə gedir.
  bool _toLive = false;

  String? get _monitored => switch (widget.bench.selected) { FieldValve() => '40_FB_Valve.scl', FieldPump() => '41_FB_Pump.scl', _ => null };

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _open(String f) {
    setState(() {
      _file = f;
      _toLive = f == _monitored;
    });
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  @override
  Widget build(BuildContext context) {
    final b = widget.bench, sources = b.sim.program.sources;
    // Başqa avadanlıq seçiləndə onun bloku açılır.
    if (!identical(_followed, b.selected)) {
      _followed = b.selected;
      if (_monitored case final f?) WidgetsBinding.instance.addPostFrameCallback((_) => mounted ? _open(f) : null);
    }
    final live = _file == _monitored;
    final lines = (sources[_file] ?? '').split('\n');
    final trace = b.sim.program.host.trace;
    if (_toLive && live && trace.executed.isNotEmpty) {
      _toLive = false;
      final first = trace.executed.reduce(math.min);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_scroll.hasClients) _scroll.jumpTo(((first - 3) * _lineHeight).clamp(0, _scroll.position.maxScrollExtent));
      });
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          width: 214,
          decoration: const BoxDecoration(border: Border(right: BorderSide(color: Vc.hairline))),
          child: ListView(
            padding: const EdgeInsets.symmetric(vertical: 8),
            children: [
              for (final f in sources.keys)
                VcRow(
                  rule: false,
                  height: 46,
                  selected: f == _file,
                  onTap: () => _open(f),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(_titles[f] ?? f, style: VcType.label, maxLines: 1, overflow: TextOverflow.ellipsis),
                      Text(f, style: VcType.mono.copyWith(fontSize: 10.5, height: 1.4).on(Vc.text3)),
                    ],
                  ),
                ),
            ],
          ),
        ),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                height: 42,
                padding: const EdgeInsets.only(left: 16, right: 8),
                decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: Vc.hairline))),
                child: Row(children: [
                  if (live) ...[
                    const VcStateMark(VcState.running, size: 13),
                    const SizedBox(width: 8),
                    Text('Canlı: ${b.selected!.tag}', style: VcType.label),
                    const SizedBox(width: 14),
                    Expanded(child: Text('yaşıl xətt: bu skanda icra olunan sətir', style: VcType.meta, maxLines: 1, overflow: TextOverflow.ellipsis)),
                  ] else
                    Expanded(child: Text(b.selected == null ? 'Canlı dəyərlər üçün sahədə klapan və ya nasos seçin.' : 'Canlı baxış yalnız seçilmiş avadanlığın blokunda var.', style: VcType.small.on(Vc.text3), maxLines: 1, overflow: TextOverflow.ellipsis)),
                  VcIconButton(VcIcons.copy, tooltip: 'Faylın mətnini köçür', onPressed: () {
                    Clipboard.setData(ClipboardData(text: sources[_file] ?? ''));
                    VcToasts.show('$_file köçürüldü', tone: VcTone.good);
                  }),
                ]),
              ),
              Expanded(
                child: Scrollbar(
                  controller: _scroll,
                  child: ListView.builder(
                    controller: _scroll,
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    itemExtent: _lineHeight,
                    itemCount: lines.length,
                    itemBuilder: (_, i) => _CodeLine(number: i + 1, text: lines[i].trimRight(), ran: live && trace.executed.contains(i + 1), values: live ? trace.values[i + 1] : null),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _CodeLine extends StatelessWidget {
  const _CodeLine({required this.number, required this.text, required this.ran, required this.values});
  final int number;
  final String text;
  final bool ran;
  final Map<String, Object>? values;

  @override
  Widget build(BuildContext context) => Row(
        children: [
          Container(width: 3, color: ran ? Vc.open : Colors.transparent),
          SizedBox(width: 42, child: Text('$number', textAlign: TextAlign.right, style: _mono.on(const Color(0xFF6E7F81)))),
          const SizedBox(width: 14),
          Expanded(child: Text.rich(_highlight(text), style: _mono, maxLines: 1, softWrap: false, overflow: TextOverflow.clip)),
          if (values != null && values!.isNotEmpty)
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Padding(
                padding: const EdgeInsets.only(left: 12, right: 14),
                child: Text.rich(
                  TextSpan(children: [
                    for (final (i, e) in values!.entries.where((e) => values!.length == 1 || !e.key.contains('FC_')).indexed) ...[
                      if (i > 0) const TextSpan(text: '   '),
                      TextSpan(text: '${e.key.replaceAll('#', '').split('.').last} ', style: _mono.on(Vc.text3)),
                      TextSpan(text: _show(e.value), style: _mono.on(e.value == true ? Vc.open : (e.value == false ? Vc.closed : Vc.brass))),
                    ],
                  ]),
                  style: _mono,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ),
        ],
      );

  static String _show(Object v) => v == true ? 'TRUE' : (v == false ? 'FALSE' : '$v');

  static final _mono = VcType.mono.copyWith(fontSize: 12, height: 1.3);
  static final _token = RegExp(
    r"(//.*|\(\*.*?\*\))|('[^']*')|(#\w+)|(\x22[^\x22]+\x22)|\b(\d+#[0-9A-Fa-f]+|T#\w+|\d+)\b|\b(FUNCTION_BLOCK|END_FUNCTION_BLOCK|FUNCTION|END_FUNCTION|ORGANIZATION_BLOCK|END_ORGANIZATION_BLOCK|DATA_BLOCK|END_DATA_BLOCK|TYPE|END_TYPE|STRUCT|END_STRUCT|VAR|VAR_INPUT|VAR_OUTPUT|VAR_IN_OUT|VAR_TEMP|CONSTANT|RETAIN|END_VAR|BEGIN|IF|THEN|ELSIF|ELSE|END_IF|CASE|OF|END_CASE|FOR|TO|DO|END_FOR|RETURN|AND|OR|NOT|XOR|MOD|TRUE|FALSE|ARRAY|VERSION|TITLE|REGION|END_REGION|CONTINUE|EXIT)\b",
    caseSensitive: false,
  );
  static final _cache = <String, TextSpan>{};

  static TextSpan _highlight(String line) => _cache[line] ??= () {
        final out = <TextSpan>[];
        var at = 0;
        for (final m in _token.allMatches(line)) {
          if (m.start > at) out.add(TextSpan(text: line.substring(at, m.start)));
          final s = m[0]!;
          out.add(TextSpan(
            text: s,
            style: m[1] != null
                ? const TextStyle(color: Vc.text3)
                : m[2] != null || m[5] != null
                    ? const TextStyle(color: Vc.local)
                    : m[3] != null
                        ? const TextStyle(color: Vc.text)
                        : m[4] != null
                            ? const TextStyle(color: Vc.brass)
                            : const TextStyle(color: Vc.moving),
          ));
          at = m.end;
        }
        if (at < line.length) out.add(TextSpan(text: line.substring(at)));
        return TextSpan(children: out);
      }();
}
