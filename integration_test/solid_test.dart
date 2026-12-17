// 3D görünüşü real pəncərədə sınayır. 3D səhnə ayrıca teksturadır, ona görə şəkillər ekrandan çəkilir.
// "node tools/test_env.mjs --3d" ilə işə salınır; bu müddətdə pəncərənin üstünü örtməyin.
import 'dart:io';
import 'package:axin/axin.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:plant3d/plant3d.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:valve_control/core/api.dart';
import 'package:valve_control/core/models.dart';
import 'package:valve_control/core/plant_controller.dart';
import 'package:valve_control/core/session.dart';
import 'package:valve_control/main.dart';
import 'package:valve_control/pages/plant/inspector.dart';
import 'package:vc_ui/vc_ui.dart';

const server = String.fromEnvironment('SERVER'), shots = String.fromEnvironment('SHOTS'), tools = String.fromEnvironment('TOOLS');
const plcPort = int.fromEnvironment('PLC_PORT');
int _n = 0, _pointer = 70;

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  binding.framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;

  testWidgets('3D zavod real pəncərədə', (t) async {
    await vcOpenWindow(title: 'ValveControl sınaq');
    SharedPreferences.setMockInitialValues({});
    final session = Session(Api(), await SharedPreferences.getInstance());
    await session.connect(server);
    await t.pumpWidget(ValveControlApp(session: session));
    await session.signIn('admin', 'admin');
    await session.changePassword('admin', 'yeni-sifre-1');
    await t.until(() => find.text('Nümunə zavodu aç').evaluate().isNotEmpty, 'boş sistem');
    await t.tap(find.text('Nümunə zavodu aç'));
    final engine = Plant3dEngine.instance;
    final clock = Stopwatch()..start();
    await t.until(() => engine.status == Plant3dStatus.ready || engine.status == Plant3dStatus.unavailable, '3D səhnə', 40);
    expect(engine.status, Plant3dStatus.ready, reason: engine.reason);
    debugPrint('3D hazır: ${clock.elapsedMilliseconds} ms, ${engine.gpu}');
    await t.settle(2500);
    await t.shot('plc-siz');

    final p = t.plant;
    await p.savePlc({'host': '127.0.0.1', 'port': plcPort, 'unitId': 1, 'enabled': true});
    await t.until(() => p.plc.state == PlcState.mismatch || p.plc.online, 'PLC qoşulsun');
    await p.publish();
    await t.until(() => p.fresh && (p.live['kv101']?.ax.online ?? false), 'canlı məlumat');
    await t.settle(6000);
    await t.shot('canli-bagli');

    for (final v in ['kv101', 'kv103', 'kv105', 'kv201', 'kv202', 'kv401', 'kv403', 'kv405']) {
      await p.command(v, 'open');
    }
    await t.settle(3000);
    await t.shot('klapanlar-acilir');
    await t.until(() => p.live['kv103']!.ax.openLimit && p.live['kv401']!.ax.openLimit && p.live['kv405']!.ax.openLimit, 'klapanlar açılsın', 40);
    await p.command('p101', 'start', 80);
    await p.command('p201', 'start', 60);
    await t.settle(4000);
    await t.shot('axin');
    debugPrint('fps ${engine.fps}');
    // Nümunə zavod normal işləyəndə həyəcan olmamalıdır.
    expect([for (final a in p.openAlarms) '${a.tag} ${a.message}'], isEmpty);

    // ---- səhnədə klik seçir, boş yer seçimi silir, siçan döndərir
    final stage = t.getRect(find.byType(Plant3dView));
    t.state<Plant3dViewState>(find.byType(Plant3dView)).focus('kv103');
    p.ax.select(['kv103']);
    await t.settle(1500);
    await t.shot('klapan-yaxindan');
    p.ax.clearSelection();
    await t.settle(400);
    // Düymələrin tutduğu yer çıxılandan sonra qalan sahənin ortası.
    final middle = stage.center + const Offset(-24, 24);
    await t.click(middle);
    await t.settle(700);
    expect(p.ax.selection, contains('kv103'), reason: 'ortadakı klapana klik onu seçir');
    final g = await t.mouse(stage.center + const Offset(200, 160), buttons: 2);
    for (var i = 0; i < 25; i++) {
      await g.moveBy(const Offset(-9, -2));
      await t.pump(const Duration(milliseconds: 16));
    }
    await g.up();
    await g.removePointer();
    await t.settle(900);
    await t.shot('donderilib');
    t.state<Plant3dViewState>(find.byType(Plant3dView)).fit();
    await t.settle(1200);

    // ---- sxem və geri: səhnə dərhal qayıdır
    await t.tap(find.text('Sxem'));
    await t.settle(900);
    expect(find.byType(AxDiagram), findsOneWidget);
    await t.tap(find.text('3D'));
    await t.settle(1500);
    await t.shot('qayitdi');
  }, timeout: const Timeout(Duration(minutes: 6)));
}

extension on WidgetTester {
  PlantController get plant => element(find.byType(Inspector).first).read<PlantController>();

  Future<TestGesture> mouse(Offset at, {int buttons = 1}) async {
    final g = await createGesture(kind: PointerDeviceKind.mouse, pointer: ++_pointer, buttons: buttons);
    await g.addPointer(location: at - const Offset(6, 6));
    await g.moveTo(at);
    await pump(const Duration(milliseconds: 60));
    await g.down(at);
    await pump(const Duration(milliseconds: 60));
    return g;
  }

  Future<void> click(Offset at) async {
    final g = await mouse(at);
    await g.up();
    await g.removePointer();
  }

  Future<void> settle(int ms) async {
    final end = DateTime.now().add(Duration(milliseconds: ms));
    while (DateTime.now().isBefore(end)) {
      await pump(const Duration(milliseconds: 30));
    }
  }

  Future<void> until(bool Function() ok, String what, [int seconds = 20]) async {
    final end = DateTime.now().add(Duration(seconds: seconds));
    while (!ok()) {
      if (DateTime.now().isAfter(end)) {
        await shot('gozlenilmedi');
        fail('Gözlənilən baş vermədi: $what');
      }
      await pump(const Duration(milliseconds: 50));
    }
  }

  Future<void> shot(String name) async {
    final out = '$shots/${(++_n).toString().padLeft(2, '0')}-$name.png';
    final capture = Process.run('powershell', ['-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', '$tools/capture.ps1', '-ProcessId', '$pid', '-Screen', '-Out', out]);
    var done = false;
    capture.whenComplete(() => done = true);
    while (!done) {
      await pump(const Duration(milliseconds: 30));
    }
    final r = await capture;
    if (r.exitCode != 0) debugPrint('şəkil çəkilmədi: ${r.stderr}');
  }
}
