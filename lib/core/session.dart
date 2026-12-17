import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'api.dart';
import 'models.dart';

enum SessionStage { loading, noServer, signedOut, mustChangePassword, ready }

class ServerInfo {
  const ServerInfo(this.url, this.version);
  final String url, version;
}

/// Hansı serverə kim daxil olub.
class Session extends ChangeNotifier {
  Session(this.api, this._prefs) {
    api
      ..onTokens = _save
      ..onSessionLost = () => _end('Sessiya bitib. Yenidən daxil olun.');
  }

  final Api api;
  final SharedPreferences _prefs;
  SessionStage stage = SessionStage.loading;
  User? user;
  bool remember = true;

  /// Giriş səhifəsində göstərilən izah: niyə çıxarılıb.
  String? notice;

  String get server => api.base;
  /// Bu kompüterə aid görünüş seçimləri (məsələn zavodun 3D və ya xəritədə açılması).
  String? rememberedView(String key) => _prefs.getString(key);
  void rememberView(String key, String value) => unawaited(_prefs.setString(key, value));

  String get lastUsername => _prefs.getString('username') ?? '';
  Role get role => user?.role ?? Role.user;

  Future<void> restore() async {
    api.base = _prefs.getString('server') ?? '';
    final refresh = _prefs.getString('refresh');
    if (api.base.isEmpty) return _go(SessionStage.noServer);
    if (refresh == null) return _go(SessionStage.signedOut);
    api.tokens = Tokens('', refresh);
    try {
      final j = await api.post('/auth/refresh', {'refreshToken': refresh});
      _signedIn(j);
    } on ApiException catch (e) {
      api.tokens = null;
      // Server müvəqqəti söndürülübsə saxlanmış giriş itməsin.
      if (!e.offline) await _prefs.remove('refresh');
      notice = e.offline ? e.message : null;
      _go(SessionStage.signedOut);
    }
  }

  static String normalize(String text) {
    var s = text.trim().replaceAll(RegExp(r'/+$'), '');
    if (s.isEmpty) throw const ApiException('Server ünvanını yazın.', field: 'server');
    if (!s.contains('://')) s = 'http://$s';
    final u = Uri.tryParse(s);
    if (u == null || u.host.isEmpty || !(u.scheme == 'http' || u.scheme == 'https')) {
      throw const ApiException('Server ünvanı səhvdir. Məsələn: 192.168.1.20', field: 'server');
    }
    return '${u.scheme}://${u.host}:${u.hasPort ? u.port : (u.scheme == 'https' ? 443 : 4000)}';
  }

  static Future<ServerInfo> check(String url) async {
    final probe = Api()..base = normalize(url);
    final j = await probe.get('/health');
    if (j['name'] != 'ValveControl') throw const ApiException('Bu ünvanda ValveControl serveri cavab vermir.');
    return ServerInfo(probe.base, j['version'] as String? ?? '');
  }

  Future<void> connect(String url) async {
    final info = await check(url);
    api.base = info.url;
    await _prefs.setString('server', info.url);
    notice = null;
    _go(SessionStage.signedOut);
  }

  void changeServer() {
    notice = null;
    _go(SessionStage.noServer);
  }

  Future<void> signIn(String username, String password) async {
    api.tokens = null;
    final j = await api.post('/auth/login', {'username': username.trim(), 'password': password});
    await _prefs.setString('username', username.trim());
    notice = null;
    _signedIn(j);
  }

  Future<void> changePassword(String current, String next) async {
    final j = await api.post('/auth/change-password', {'currentPassword': current, 'newPassword': next});
    _signedIn(j);
  }

  Future<void> signOut() async {
    unawaited(api.post('/auth/logout').then<void>((_) {}, onError: (_) {}));
    await _end(null);
  }

  void _signedIn(Map<String, dynamic> j) {
    final t = Tokens(j['accessToken'] as String, j['refreshToken'] as String);
    api.tokens = t;
    _save(t);
    user = User.fromJson(j['user'] as Json);
    _go(user!.mustChangePassword ? SessionStage.mustChangePassword : SessionStage.ready);
  }

  void _save(Tokens t) {
    if (remember) {
      _prefs.setString('refresh', t.refresh);
    } else {
      _prefs.remove('refresh');
    }
  }

  Future<void> _end(String? why) async {
    if (stage == SessionStage.signedOut) return;
    api.tokens = null;
    user = null;
    notice = why;
    _go(SessionStage.signedOut);
    await _prefs.remove('refresh');
  }

  void _go(SessionStage s) {
    stage = s;
    notifyListeners();
  }
}

/// Şəbəkədə server axtarışı: yayım sorğusuna server öz ünvanı ilə cavab verir.
Stream<ServerInfo> discoverServers({Duration duration = const Duration(seconds: 3)}) async* {
  final RawDatagramSocket socket;
  try {
    socket = await RawDatagramSocket.bind(InternetAddress.anyIPv4, 0);
  } on SocketException {
    return;
  }
  socket.broadcastEnabled = true;
  final found = StreamController<ServerInfo>();
  final seen = <String>{};
  final sub = socket.listen((event) {
    final d = event == RawSocketEvent.read ? socket.receive() : null;
    if (d == null) return;
    try {
      final j = jsonDecode(utf8.decode(d.data)) as Map<String, dynamic>;
      if (j['name'] != 'ValveControl') return;
      final url = 'http://${d.address.address}:${j['port']}';
      if (seen.add(url)) found.add(ServerInfo(url, '${j['version']}'));
    } catch (_) {
      // Başqa proqramın paketi.
    }
  });
  final ask = utf8.encode('valvecontrol?');
  final targets = {InternetAddress('255.255.255.255'), InternetAddress.loopbackIPv4};
  try {
    for (final i in await NetworkInterface.list(type: InternetAddressType.IPv4)) {
      for (final a in i.addresses) {
        final p = a.address.split('.');
        targets.add(InternetAddress('${p[0]}.${p[1]}.${p[2]}.255'));
      }
    }
  } on SocketException {
    // İnterfeys siyahısı alınmasa da ümumi yayım qalır.
  }
  void send() {
    for (final t in targets) {
      try {
        socket.send(ask, t, 4001);
      } on SocketException {
        // Söndürülmüş şəbəkə kartı.
      }
    }
  }

  send();
  final again = Timer(const Duration(milliseconds: 900), send);
  Timer(duration, () async {
    again.cancel();
    await sub.cancel();
    socket.close();
    await found.close();
  });
  yield* found.stream;
}
