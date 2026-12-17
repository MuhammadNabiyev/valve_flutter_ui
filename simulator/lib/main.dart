import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:plc_core/plc_core.dart';
import 'package:valve_plc/valve_plc.dart';
import 'package:vc_ui/vc_ui.dart';
import 'bench.dart';
import 'field_view.dart';
import 'program_view.dart';
import 'rack_view.dart';
import 'side_panels.dart';

/// ValveControl-Simulator.exe [--port 502] [--program C:\...\plc\src]
Future<void> main(List<String> args) async {
  WidgetsFlutterBinding.ensureInitialized();
  String? arg(String n) => args.contains(n) && args.indexOf(n) + 1 < args.length ? args[args.indexOf(n) + 1] : null;
  final loaded = await loadBench(port: int.tryParse(arg('--port') ?? '') ?? 502, folder: arg('--program'));
  await vcOpenWindow(title: 'ValveControl PLC simulyatoru');
  runApp(SimulatorApp(bench: loaded.$1, error: loaded.$2));
  await loaded.$1?.start();
}

/// SCL proqramını yığır. Qovluq verilibsə, oradakı fayllardan: kodu dəyişib nəticəyə dərhal baxmaq üçün.
Future<(Bench?, String?)> loadBench({required int port, String? folder}) async {
  try {
    final sources = <String, String>{};
    if (folder != null) {
      final files = Directory(folder).listSync().whereType<File>().where((f) => f.path.endsWith('.scl')).toList()..sort((a, b) => a.path.compareTo(b.path));
      for (final f in files) {
        sources[f.uri.pathSegments.last] = f.readAsStringSync();
      }
    } else {
      for (final f in sclFiles) {
        sources[f] = await rootBundle.loadString(sclAsset(f));
      }
    }
    // Windows sətir sonları sətir nömrələrini dəyişmir, amma ekranda artıq simvol verir.
    final clean = {for (final e in sources.entries) e.key: e.value.replaceAll('\r\n', '\n')};
    return (Bench(PlcSimulator(clean), port: port, folder: folder), null);
  } catch (e) {
    return (null, '$e');
  }
}

class SimulatorApp extends StatelessWidget {
  const SimulatorApp({super.key, required this.bench, this.error});
  final Bench? bench;
  final String? error;

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'ValveControl PLC simulyatoru',
        debugShowCheckedModeBanner: false,
        theme: vcTheme(),
        builder: (context, child) => VcToasts.host(child: child!),
        home: bench == null ? _Broken(error ?? '') : _BenchPage(bench: bench!),
      );
}

class _Broken extends StatelessWidget {
  const _Broken(this.error);
  final String error;
  @override
  Widget build(BuildContext context) => Scaffold(
        body: Column(children: [
          const VcTitleBar(name: 'PLC simulyatoru'),
          Expanded(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 620),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('SCL proqramı yığılmadı', style: VcType.title),
                    const SizedBox(height: 8),
                    Text('Faylı düzəldib simulyatoru yenidən açın.', style: VcType.body),
                    const SizedBox(height: 16),
                    SelectableText(error, style: VcType.mono.copyWith(fontSize: 13).on(Vc.fault)),
                  ],
                ),
              ),
            ),
          ),
        ]),
      );
}

class _BenchPage extends StatefulWidget {
  const _BenchPage({required this.bench});
  final Bench bench;
  @override
  State<_BenchPage> createState() => _BenchPageState();
}

class _BenchPageState extends State<_BenchPage> {
  bool _code = false;

  @override
  Widget build(BuildContext context) => Scaffold(
        body: ListenableBuilder(
          listenable: widget.bench,
          builder: (context, _) {
            final b = widget.bench;
            final moving = b.sim.field.valves.where((v) => v.direction != 0).length;
            return Column(
              children: [
                const VcTitleBar(name: 'PLC simulyatoru'),
                RackView(bench: b),
                Expanded(
                  child: LayoutBuilder(builder: (context, c) => Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // Kod geniş yer istəyir: proqrama baxanda jurnal bağlanır.
                      if (!_code) SignalLog(bench: b, width: c.maxWidth >= 1380 ? 372 : 304),
                      Expanded(
                        child: Column(
                          children: [
                            VcToolbar(
                              height: 50,
                              color: Vc.canvas,
                              children: [
                                VcSegmented<bool>(value: _code, onChanged: (v) => setState(() => _code = v), segments: const [VcSegment(false, 'Sahə', icon: VcIcons.plants), VcSegment(true, 'Proqram', icon: VcIcons.code)]),
                                const SizedBox(width: 16),
                                if (!_code) const Spacer(),
                                if (!_code && moving > 0) VcStateLabel(VcState.opening, text: '$moving klapan hərəkətdədir'),
                                if (_code) Expanded(child: Text(b.folder ?? 'TIA Portal-a yüklənən eyni fayllar', textAlign: TextAlign.right, style: VcType.small.on(Vc.text3), maxLines: 1, overflow: TextOverflow.ellipsis)),
                              ],
                            ),
                            Expanded(child: _code ? ProgramView(bench: b) : FieldView(bench: b)),
                          ],
                        ),
                      ),
                      DevicePanel(bench: b),
                    ],
                  )),
                ),
              ],
            );
          },
        ),
      );
}
