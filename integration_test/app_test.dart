// Proqramı operator kimi sürür: real server, real Modbus, real SCL proqramı, simulyasiya olunan klapanlar.
// Birbaşa yox, "node tools/test_env.mjs" ilə işə salınır.
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:axin/axin.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:valve_control/core/api.dart';
import 'package:valve_control/core/plant_controller.dart';
import 'package:valve_control/core/session.dart';
import 'package:valve_control/main.dart';
import 'package:valve_control/pages/plant/history_tab.dart';
import 'package:valve_control/pages/plant/inspector.dart';
import 'package:vc_ui/vc_ui.dart';

const server = String.fromEnvironment('SERVER'), control = String.fromEnvironment('PLC_CONTROL'), shots = String.fromEnvironment('SHOTS');
const textScale = int.fromEnvironment('TEXT_SCALE');
const plcPort = int.fromEnvironment('PLC_PORT');
const password = 'yeni-sifre-1';

final _root = GlobalKey();
int _n = 0;

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  binding.framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;

  testWidgets('ilk gündən idarəyə qədər', (t) async {
    await t.binding.setSurfaceSize(const Size(1440, 900));
    if (textScale > 0) t.platformDispatcher.textScaleFactorTestValue = textScale / 100;
    SharedPreferences.setMockInitialValues({});
    final session = Session(Api(), await SharedPreferences.getInstance());
    await t.pumpWidget(RepaintBoundary(key: _root, child: ValveControlApp(session: session)));
    await session.restore();

    // ---- serveri seçmək
    await t.until(() => find.text('Serveri seçin').evaluate().isNotEmpty, 'server səhifəsi');
    await t.settle(1500);
    await t.shot('server');
    await t.enterText(t.field('Və ya ünvanı yazın'), server.replaceFirst('http://', ''));
    await t.tapText('Qoşul');

    // ---- giriş və müvəqqəti şifrə
    await t.until(() => find.text('Daxil olun').evaluate().isNotEmpty, 'giriş');
    await t.enterText(t.field('İstifadəçi adı'), 'admin');
    await t.enterText(t.field('Şifrə'), 'sehv');
    await t.tapText('Daxil ol');
    await t.until(() => find.textContaining('Qalan cəhd: 2').evaluate().isNotEmpty, 'səhv şifrə mesajı');
    await t.settle(300);
    await t.shot('giris-sehv');
    await t.enterText(t.field('Şifrə'), 'admin');
    await t.tapText('Daxil ol');
    await t.until(() => find.text('Öz şifrənizi qoyun').evaluate().isNotEmpty, 'şifrə səhifəsi');
    await t.enterText(t.field('Müvəqqəti şifrə'), 'admin');
    await t.enterText(t.field('Yeni şifrə'), password);
    await t.enterText(t.field('Yeni şifrə, bir də'), password);
    await t.shot('yeni-sifre');
    await t.tapText('Yadda saxla və davam et');

    // ---- boş sistem və nümunə zavod
    await t.until(() => find.text('Hələ zavod yoxdur').evaluate().isNotEmpty, 'boş sistem');
    await t.shot('bos');
    await t.tapText('Nümunə zavodu aç');
    // Zavod 3D görünüşdə açılır (onu solid_test sınayır). Buradan sonra sxemlə davam edirik.
    await t.until(() => find.byType(Inspector).evaluate().isNotEmpty, 'nümunə zavod');
    await t.settle(1500);
    await t.tapText('Sxem');
    await t.until(() => find.byType(AxDiagram).evaluate().isNotEmpty, 'sxem');
    await t.settle(800);
    await t.shot('plan-plc-siz');
    final plant = t.plant;

    // ---- PLC-ni qoşmaq
    await t.tapText('PLC', first: true);
    await t.enterText(t.field('PLC-nin IP ünvanı'), '127.0.0.1');
    await t.enterText(t.field('Port'), '$plcPort');
    await t.testTextInput.receiveAction(TextInputAction.done);
    await t.tapText('Yoxla');
    await t.settle(1500);
    await t.shot('plc-yoxlama');
    await t.tapText('Yadda saxla');
    await t.until(() => find.text('Siyahını PLC-yə göndər').evaluate().isNotEmpty && plant.plc.state.name != 'none', 'PLC ayarı');
    await t.settle(1200);
    await t.tapText('Siyahını PLC-yə göndər');
    await t.settle(400);
    await t.shot('plc-tesdiq');
    await t.tapText('PLC-yə göndər', last: true);
    await t.until(() => plant.plc.online && plant.live['kv101']?.ax.online == true, 'PLC işə düşsün');
    await t.settle(600);
    await t.shot('plc-hazir');

    // ---- klapanı açmaq
    await t.tapText('Plan', first: true);
    await t.settle(500);
    await t.shot('plan-canli');
    plant.ax.select(['kv101']);
    await t.settle(300);
    await t.tapText('Aç');
    await t.until(() => (plant.live['kv101']?.ax.position ?? 0) > .3, 'klapan açılır');
    await t.shot('klapan-acilir');
    expect((await plc('/state'))['valves'][0]['outOpen'], true, reason: 'PLC-nin açma çıxışı yanır');
    await t.until(() => plant.lastCommand('kv101')?.status.name == 'done', 'əmr bitsin', 30);
    expect((await plc('/state'))['valves'][0]['position'], greaterThan(.99));
    await t.shot('klapan-aciq');

    // ---- xətti işə salmaq: su axmalıdır
    for (final v in ['kv103', 'kv105', 'kv201', 'kv202', 'kv401', 'kv403', 'kv405']) {
      await plant.command(v, 'open');
    }
    await t.until(() => ['kv103', 'kv105', 'kv405'].every((v) => plant.live[v]?.ax.openLimit == true), 'xətt açılsın', 30);
    await plant.command('p101', 'start', 80);
    await plant.command('p201', 'start', 65);
    await t.until(() => (plant.live['p101']?.ax.speed ?? 0) > .75, 'nasos', 20);
    plant.ax.select(['p101']);
    await t.settle(500);
    await t.shot('nasos-isleyir');

    // ---- mövqe tapşırığı
    plant.ax.select(['kv202']);
    await t.settle(300);
    await t.tapText('50%');
    await t.settle(200);
    await t.shot('movqe-tapsirigi');
    await t.tapText('Göndər');
    await t.until(() => ((plant.live['kv202']?.ax.position ?? 0) - .5).abs() < .02 && plant.lastCommand('kv202')?.status.name == 'done', '50 faiz', 30);

    // ---- nasazlıq
    await plc('/valve/2?jammed=true', post: true);
    await plc('/sensor/2?level=0.93', post: true);
    await plant.command('kv102', 'open');
    await t.until(() => plant.openAlarms.any((a) => a.nodeId == 'kv102'), 'ilişmə həyəcanı', 40);
    plant.ax.select(['kv102']);
    await t.settle(400);
    await t.shot('nasazliq');
    plant.ax.clearSelection();
    await t.settle(300);
    await t.shot('diqqet-paneli');
    await t.tapText('Həyəcanlar', first: true);
    await t.settle(400);
    await t.shot('heyecanlar');
    await t.tapText('Hamısını təsdiqlə');
    await plc('/valve/2?jammed=false', post: true);
    await plant.command('kv102', 'reset');
    await t.until(() => plant.live['kv102']?.ax.fault == false, 'sıfırlama');

    // ---- cədvəl və tarixçə
    await t.tapText('Avadanlıq', first: true);
    await t.settle(400);
    await t.shot('avadanliq');
    await t.tapText('Tarixçə', first: true);
    await t.settle(800);
    await t.tapText('15 dəq');
    await t.settle(800);
    await t.shot('tarixce');

    // ---- xəritə
    await t.tapText('Plan', first: true);
    await t.settle(300);
    await t.tapText('Xəritə');
    await t.settle(5000);
    await t.shot('xerite');

    // ---- redaktə: klapanı paletdən plana çəkmək, saxlamaq
    await t.tapText('Sxem');
    await t.settle(400);
    await t.tapText('Redaktə');
    await t.settle(500);
    await t.shot('redaktor');
    final before = plant.ax.document.nodes.length;
    final from = t.getCenter(find.text('Siyirtmə').first), to = t.getCenter(find.byType(AxDiagram).first) + const Offset(0, 300);
    final g = await t.startGesture(from, kind: PointerDeviceKind.mouse);
    for (var i = 1; i <= 10; i++) {
      await g.moveTo(Offset.lerp(from, to, i / 10)!);
      await t.settle(20);
    }
    await g.up();
    await g.removePointer();
    await t.settle(300);
    expect(plant.ax.document.nodes.length, before + 1, reason: 'paletdən atılan klapan plana düşdü');
    await t.shot('redaktor-yeni-klapan');
    await t.tapText('Yadda saxla');
    await t.until(() => !plant.ax.isDirty && !plant.saving, 'saxlanma');
    await t.settle(400);
    final added = plant.details!.document.nodes.last;
    expect(added.tag, startsWith('KV-'));
    expect((added.props['io'] as Map)['doOpen'], isNotNull, reason: 'server ünvan verdi');
    await t.shot('redaktor-saxlanildi');
    await t.tapText('Bağla');
    await t.settle(800);
    await t.shot('siyahi-ferqlidir');

    // ---- ümumi xəritə, yeni zavod
    await t.tapText('Bütün zavodlar', first: true);
    await t.settle(4000);
    await t.shot('butun-zavodlar');
    await t.tapText('Zavod əlavə et', first: true);
    await t.settle(3000);
    await t.enterText(t.field('Ad'), '2 saylı nasos stansiyası');
    await t.tapTip('Bu ölçüdə düzbucaqlı qoy');
    await t.settle(3000);
    await t.shot('yeni-zavod-xerite');
    await t.tapText('Qara planda');
    await t.settle(600);
    await t.shot('yeni-zavod-qara-plan');
    await t.tapText('Yarat və planı aç');
    await t.until(() => find.text('Saxlanılmayıb').evaluate().isNotEmpty || find.text('Yadda saxlanılıb').evaluate().isNotEmpty, 'yeni zavodun redaktoru');
    await t.settle(800);
    await t.shot('yeni-zavod-redaktor');
    await t.tapText('Bağla');
    await t.settle(600);

    // ---- istifadəçi yaratmaq, jurnal
    await t.tapText('İstifadəçilər');
    await t.settle(500);
    await t.tapText('İstifadəçi yarat');
    await t.settle(400);
    await t.enterText(t.field('İstifadəçi adı'), 'novbe.1');
    await t.tapText('Operator', last: true);
    await t.settle(700);
    await t.shot('istifadeci-yarat');
    await t.tapText('Hesab yarat');
    await t.until(() => find.text('Müvəqqəti şifrə').evaluate().isNotEmpty, 'müvəqqəti şifrə');
    await t.settle(300);
    await t.shot('muveqqeti-sifre');
    await t.tapText('Bağla', last: true);
    await t.settle(700);
    await t.shot('istifadeciler');
    await t.tapText('Jurnal');
    await t.settle(900);
    await t.shot('jurnal');

    // ---- əlaqənin kəsilməsi
    await t.tapText('Nümunə: su hazırlama stansiyası', first: true);
    await t.settle(800);
    await plc('/plc?network=false', post: true);
    await t.until(() => !t.plant.plc.online, 'PLC əlaqəsi kəsilsin', 20);
    await t.settle(500);
    await t.shot('plc-kesildi');
    await plc('/plc?network=true', post: true);
    await t.until(() => t.plant.plc.online, 'PLC qayıtsın', 25);

    // ---- qəza stopu
    await plc('/plc?estop=true', post: true);
    await t.until(() => t.plant.plc.estop, 'qəza stopu', 20);
    t.plant.ax.select(['kv105']);
    await t.settle(700);
    await t.shot('qeza-stopu');
    await plc('/plc?estop=false', post: true);
    await t.until(() => !t.plant.plc.estop, 'qəza stopu açılsın', 20);

    // ---- yerli rejim və bloklama
    await plc('/valve/3?remote=false', post: true);
    await t.until(() => t.plant.live['kv103']?.ax.local == true, 'yerli rejim');
    t.plant.ax.select(['kv103']);
    await t.settle(500);
    await t.shot('yerli-rejim');
    await plc('/valve/3?remote=true', post: true);
    t.plant.ax.select(['p102']);
    await t.settle(500);
    await t.shot('nasos-bloklanib');

    // ---- açılan siyahılar və menyular
    await t.tapText('Tarixçə', first: true);
    await t.settle(900);
    await t.tap(find.byType(VcSelect<String>).first);
    await t.settle(400);
    await t.shot('secim-siyahisi');
    await t.tapText('PT-101  Basqı təzyiqi', last: true);
    await t.settle(900);
    final chart = t.getRect(find.byType(HistoryChart));
    final mouse = await t.createGesture(kind: PointerDeviceKind.mouse, pointer: 77);
    await mouse.addPointer(location: chart.center);
    await mouse.moveTo(Offset(chart.right - 60, chart.center.dy));
    await t.settle(300);
    await t.shot('tarixce-olcu');
    await mouse.removePointer();
    await t.tapText('Cədvəl');
    await t.settle(400);
    await t.shot('tarixce-cedvel');
    await t.tapText('Plan', first: true);
    await t.settle(300);
    await t.tapTip('Digər əməliyyatlar');
    await t.settle(300);
    await t.shot('menyu');
    await t.tapText('Zavodun məlumatı');
    await t.settle(1500);
    await t.shot('zavod-melumati');
    await t.tapText('İmtina', last: true);
    await t.settle(300);

    // ---- zavod bir neçə vəziyyətdə: hamısını dayandır
    await t.tapText('Hamısını dayandır', first: true);
    await t.settle(400);
    await t.shot('hamisini-dayandir');
    await t.tapText('Hamısını dayandır', last: true);
    await t.until(() => t.plant.live['p101']?.ax.running == false && t.plant.live['p201']?.ax.running == false, 'nasoslar dayansın', 20);
    await t.settle(500);
    await t.shot('dayandirildi');

    // ---- kiçik pəncərə
    await t.binding.setSurfaceSize(const Size(1080, 680));
    await t.settle(600);
    t.plant.ax.select(['kv101']);
    await t.settle(400);
    await t.shot('kicik-pencere');
    await t.tapText('Redaktə', first: true);
    await t.settle(500);
    await t.shot('kicik-redaktor');
    await t.tapText('Bağla', first: true);
    await t.settle(300);

    // ---- izləyici hesabı: yalnız baxır
    await t.binding.setSurfaceSize(const Size(1440, 900));
    final created = await session.api.post('/auth/register', {'username': 'qonaq', 'role': 'user'});
    await session.signOut();
    await t.until(() => find.text('Daxil olun').evaluate().isNotEmpty, 'çıxış');
    await t.enterText(t.field('İstifadəçi adı'), 'qonaq');
    await t.enterText(t.field('Şifrə'), created['temporaryPassword'] as String);
    await t.tapText('Daxil ol');
    await t.until(() => find.text('Öz şifrənizi qoyun').evaluate().isNotEmpty, 'ilk giriş');
    await t.enterText(t.field('Müvəqqəti şifrə'), created['temporaryPassword'] as String);
    await t.enterText(t.field('Yeni şifrə'), password);
    await t.enterText(t.field('Yeni şifrə, bir də'), password);
    await t.tapText('Yadda saxla və davam et');
    await t.until(() => find.text('Nümunə: su hazırlama stansiyası').evaluate().isNotEmpty, 'izləyicinin siyahısı');
    await t.tapText('Nümunə: su hazırlama stansiyası', first: true);
    await t.settle(1200);
    t.plant.ax.select(['kv101']);
    await t.settle(500);
    await t.shot('izleyici');
    expect(find.text('Redaktə'), findsNothing);
    expect(find.text('Hamısını dayandır'), findsNothing);
  }, timeout: const Timeout(Duration(minutes: 12)));
}

Future<Map<String, dynamic>> plc(String path, {bool post = false}) async {
  final c = HttpClient();
  final r = await (await c.openUrl(post ? 'POST' : 'GET', Uri.parse('$control$path'))).close();
  final j = jsonDecode(await utf8.decodeStream(r)) as Map<String, dynamic>;
  c.close();
  return j;
}

extension on WidgetTester {
  Finder field(String label) => find.descendant(of: find.byWidgetPredicate((w) => w is VcField && w.label == label), matching: find.byType(TextField)).first;

  PlantController get plant => element(find.byType(AxDiagram).evaluate().isNotEmpty ? find.byType(AxDiagram).first : find.byType(Inspector).first).read<PlantController>();

  Future<void> tapText(String text, {bool first = false, bool last = false}) async {
    var f = find.text(text);
    await until(() => f.evaluate().isNotEmpty, '"$text" düyməsi');
    if (last) f = f.last;
    if (first) f = f.first;
    await tap(f);
    await pump(const Duration(milliseconds: 60));
  }

  Future<void> tapTip(String tip) async {
    await tap(find.byTooltip(tip).first);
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
    final b = _root.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final ui.Image image = await b.toImage();
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    File('$shots/${(++_n).toString().padLeft(2, '0')}-$name.png').writeAsBytesSync(bytes!.buffer.asUint8List());
  }
}
