import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:webview_windows/webview_windows.dart';

enum Plant3dStatus { off, starting, ready, unavailable }

/// Bütün proqram üçün bir 3D səhnə. Səhifə dəyişəndə dayanır, amma yaddaşda qalır: zavoda qayıdanda dərhal görünür.
class Plant3dEngine extends ChangeNotifier {
  Plant3dEngine._();
  static final instance = Plant3dEngine._();

  Plant3dStatus status = Plant3dStatus.off;

  /// 3D-nin niyə açılmadığı, operatora göstərilən mətn.
  String? reason;
  String? gpu;
  double fps = 0;

  WebviewController? controller;
  final _messages = StreamController<Map<String, dynamic>>.broadcast();
  Stream<Map<String, dynamic>> get messages => _messages.stream;
  Timer? _watchdog;
  static bool _environment = false;

  Future<void> start() async {
    if (status == Plant3dStatus.starting || status == Plant3dStatus.ready) return;
    _set(Plant3dStatus.starting);
    try {
      if (!Platform.isWindows || await WebviewController.getWebViewVersion() == null) {
        return _fail('Bu kompüterdə Microsoft Edge WebView2 quraşdırılmayıb. 3D görünüş onunla işləyir.');
      }
      if (!_environment) {
        final data = Platform.environment['LOCALAPPDATA'] ?? Directory.systemTemp.path;
        await WebviewController.initializeEnvironment(
          userDataPath: '$data\\ValveControl\\WebView2',
          additionalArguments: '--ignore-gpu-blocklist --disable-background-networking --disable-component-update --no-first-run',
        );
        _environment = true;
      }
      await controller?.dispose();
      final c = controller = WebviewController();
      await c.initialize();
      c.webMessage.listen(_receive);
      c.onLoadError.listen((e) => _fail('3D səhnə yüklənmədi ($e).'));
      await c.setBackgroundColor(const Color(0xFF0E1213));
      await c.setPopupWindowPolicy(WebviewPopupWindowPolicy.deny);
      final folder = '${File(Platform.resolvedExecutable).parent.path}\\data\\flutter_assets\\packages\\plant3d\\assets';
      await c.addVirtualHostNameMapping('plant3d.local', folder, WebviewHostResourceAccessKind.allow);
      await c.loadUrl('https://plant3d.local/index.html');
      _watchdog?.cancel();
      _watchdog = Timer(const Duration(seconds: 25), () => status == Plant3dStatus.starting ? _fail('3D səhnə 25 saniyəyə açılmadı.') : null);
    } on PlatformException catch (e) {
      _fail('3D səhnə açılmadı: ${e.message ?? e.code}');
    }
  }

  void send(Map<String, Object?> message) => unawaited(controller?.postWebMessage(jsonEncode(message)).catchError((Object _) {}));

  void _receive(dynamic raw) {
    final m = raw is String ? jsonDecode(raw) : raw;
    if (m is! Map) return;
    final msg = m.cast<String, dynamic>();
    switch (msg['type']) {
      case 'ready':
        gpu = '${msg['gpu'] ?? ''}';
        _watchdog?.cancel();
        // Videokart yoxdursa, prosessorla çəkilən 3D bütün kompüteri ləngidir.
        if (RegExp('swiftshader|basic render|llvmpipe', caseSensitive: false).hasMatch(gpu!)) return _fail('Bu kompüterdə videokart sürücüsü yoxdur, ona görə 3D söndürülüb.');
        _set(Plant3dStatus.ready);
      case 'stats':
        fps = (msg['fps'] as num?)?.toDouble() ?? 0;
      case 'error':
        debugPrint('plant3d: ${msg['message']}');
        if (status != Plant3dStatus.ready) return _fail('3D səhnə açılmadı: ${msg['message']}');
    }
    _messages.add(msg);
  }

  void _fail(String why) {
    reason = why;
    _watchdog?.cancel();
    send({'type': 'pause', 'on': true});
    _set(Plant3dStatus.unavailable);
  }

  void _set(Plant3dStatus s) {
    status = s;
    if (s != Plant3dStatus.unavailable) reason = null;
    notifyListeners();
  }
}
