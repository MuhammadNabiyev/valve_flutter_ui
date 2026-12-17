// Simulyatorun pəncərəsini real serverlə sınayır: zavod yaradılır, siyahı PLC-yə göndərilir, əmrlər verilir.
// Birbaşa yox, "node tools/test_env.mjs --simulator" ilə işə salınır.
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:valve_simulator/main.dart';

const server = String.fromEnvironment('SERVER'), shots = String.fromEnvironment('SHOTS');
const textScale = int.fromEnvironment('TEXT_SCALE');
const plcPort = int.fromEnvironment('PLC_PORT');

final _root = GlobalKey();
int _n = 0;
String? _token;

Future<Map<String, dynamic>> call(String method, String path, [Object? body]) async {
  final c = HttpClient();
  final r = await c.openUrl(method, Uri.parse('$server/api$path'));
  r.headers.contentType = ContentType.json;
  if (_token != null) r.headers.set('Authorization', 'Bearer $_token');
  if (body != null) r.add(utf8.encode(jsonEncode(body)));
  final res = await r.close();
  final out = jsonDecode(await utf8.decodeStream(res)) as Map<String, dynamic>;
  c.close();
  if (res.statusCode >= 400) fail('$method $path: ${res.statusCode} ${out['message']}');
  return out;
}

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  binding.framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;

  testWidgets('simulyator pəncərəsi', (t) async {
    await t.binding.setSurfaceSize(const Size(1440, 900));
    if (textScale > 0) t.platformDispatcher.textScaleFactorTestValue = textScale / 100;
    final (bench, error) = await loadBench(port: plcPort);
    expect(error, isNull);
    final b = bench!;
    await t.pumpWidget(RepaintBoundary(key: _root, child: SimulatorApp(bench: b)));
    await b.start();
    await t.settle(600);
    expect(b.netError, isNull);
    await t.shot('bos');

    // ---- server qoşulur, siyahı gəlir
    _token = (await call('POST', '/auth/login', {'username': 'admin', 'password': 'admin'}))['accessToken'] as String;
    _token = (await call('POST', '/auth/change-password', {'currentPassword': 'admin', 'newPassword': 'yeni-sifre-1'}))['accessToken'] as String;
    final id = (await call('POST', '/plants/demo'))['plant']['id'];
    await call('PUT', '/plants/$id/plc', {'host': '127.0.0.1', 'port': plcPort, 'unitId': 1, 'enabled': true});
    await t.until(() => b.sim.modbus.clientCount > 0, 'server qoşulsun');
    await t.settle(500);
    await call('POST', '/plants/$id/plc/publish');
    await t.until(() => b.sim.field.valves.isNotEmpty, 'siyahı gəlsin');
    await t.settle(800);
    await t.shot('saha');

    Future<void> cmd(String node, String action, [num? value]) => call('POST', '/plants/$id/devices/$node/command', {'action': action, 'value': value});

    // ---- əmr, çıxış, hərəkət, son açar
    await cmd('kv301', 'open');
    await cmd('kv103', 'open');
    await cmd('kv101', 'goto', 60);
    await t.settle(1500);
    await t.shot('klapanlar-acilir');
    // Jurnaldan seçmək: kart sahədə də görünən yerə gəlir.
    await t.tap(find.textContaining('KV-301').first);
    await t.settle(400);
    await t.shot('klapan-secilib');
    final kv103 = b.sim.field.valves.firstWhere((v) => v.tag == 'KV-103');
    await t.until(() => kv103.openLimit, 'KV-103 açılsın', 40);
    await cmd('p101', 'start', 70);
    await t.settle(1800);

    // ---- canlı SCL
    await cmd('kv301', 'close');
    await t.settle(700);
    await t.tapText('Proqram');
    await t.settle(700);
    await t.shot('proqram-canli');
    await t.drag(find.byType(ListView).at(1), const Offset(0, -700));
    await t.settle(500);
    await t.shot('proqram-canli-asagi');
    await t.tapText('OB1, əsas dövr');
    await t.settle(300);
    await t.shot('proqram-ob1');
    await t.tapText('Sahə');

    // ---- nasos və ötürücü paneli
    b.select(b.sim.field.pumps.first);
    await t.settle(500);
    await t.shot('nasos-secilib');
    b.select(b.sim.field.sensors.first);
    await t.settle(500);
    await t.shot('oturucu-secilib');

    // ---- nasazlıq: klapan ilişir
    final kv301 = b.sim.field.valves.firstWhere((v) => v.tag == 'KV-301');
    await t.until(() => kv301.direction == 0, 'KV-301 dayansın', 40);
    b.select(kv301);
    await t.settle(200);
    await t.ensureVisible(find.text('Mexanizm ilişib'));
    await t.tapText('Mexanizm ilişib');
    expect(kv301.jammed, isTrue);
    await cmd('kv301', 'open');
    await t.until(() => b.plcView(kv301).fault != 0, 'PLC nasazlığı görsün', 60);
    await t.settle(400);
    await t.shot('nasazliq');

    // ---- yerli rejim
    await t.tapText('Hamısını düzəlt');
    await t.tapText('Yerli');
    await t.settle(300);
    await t.tapText('Aç', last: true);
    await t.settle(1500);
    expect(kv301.position, greaterThan(.05));
    await t.shot('yerli');

    // ---- qəza stopu, şəbəkə kabeli, kiçik pəncərə
    b.select(null);
    await t.tapText('Qəza stopu');
    await t.settle(700);
    expect(b.sim.field.eStopPressed, isTrue);
    await t.shot('qeza-stopu');
    await t.tapText('Qəza stopu basılıb');
    await t.settle(300);
    expect(b.sim.field.eStopPressed, isFalse);
    await t.tapText('Şəbəkə kabeli');
    await t.settle(500);
    expect(b.sim.modbus.isListening, isFalse);
    await t.tapText('STOP');
    await t.settle(400);
    expect(b.sim.running, isFalse);
    await t.shot('kabelsiz-stop');
    await t.tapText('RUN', last: true);
    await t.tapText('Şəbəkə kabeli');
    await t.until(() => b.sim.modbus.clientCount > 0, 'server özü geri qoşulsun', 30);
    b.select(b.sim.field.valves[2]);
    await t.binding.setSurfaceSize(const Size(1080, 680));
    await t.settle(600);
    await t.shot('kicik-pencere');
    await t.tapText('Proqram');
    await t.settle(400);
    await t.shot('kicik-pencere-proqram');

    // ---- port məşğuldur
    final busy = await ServerSocket.bind(InternetAddress.anyIPv4, 0);
    b.select(null);
    await b.listen(busy.port);
    await t.settle(400);
    expect(b.netError, isNotNull);
    await t.shot('port-mesguldur');
    await busy.close();
    await t.pumpWidget(const SizedBox());
    b.dispose();
  }, timeout: const Timeout(Duration(minutes: 8)));
}

extension on WidgetTester {
  Future<void> tapText(String text, {bool last = false}) async {
    var f = find.text(text);
    await until(() => f.evaluate().isNotEmpty, '"$text"');
    f = last ? f.last : f.first;
    await tap(f);
    await pump(const Duration(milliseconds: 60));
  }

  Future<void> settle(int ms) async {
    final end = DateTime.now().add(Duration(milliseconds: ms));
    while (DateTime.now().isBefore(end)) {
      await pump(const Duration(milliseconds: 30));
    }
  }

  Future<void> until(bool Function() ok, String what, [int seconds = 15]) async {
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
    await pump();
    final o = _root.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final ui.Image image = await o.toImage();
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    File('$shots/${(++_n).toString().padLeft(2, '0')}-$name.png').writeAsBytesSync(bytes!.buffer.asUint8List());
  }
}
