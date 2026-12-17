import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:http/http.dart' as http;

/// Server cavabındakı və ya əlaqədəki xəta. [toString] istifadəçiyə göstərilən mətndir.
class ApiException implements Exception {
  const ApiException(this.message, {this.status = 0, this.field, this.nodeId, this.code});
  final String message;
  final int status;
  final String? field, nodeId, code;
  bool get offline => status == 0;
  @override
  String toString() => message;
}

class Tokens {
  const Tokens(this.access, this.refresh);
  final String access, refresh;
}

class Api {
  Api([http.Client? client]) : _http = client ?? http.Client();
  final http.Client _http;

  String base = '';
  Tokens? tokens;

  /// Yenilənmiş tokenlər saxlanılsın deyə.
  void Function(Tokens tokens)? onTokens;

  /// Sessiya bitib və yenilənmir: istifadəçi yenidən daxil olmalıdır.
  void Function()? onSessionLost;
  Future<bool>? _refreshing;

  Future<Map<String, dynamic>> get(String path, [Map<String, Object?> query = const {}]) => _send('GET', path, query: query);
  Future<Map<String, dynamic>> post(String path, [Object? body]) => _send('POST', path, body: body);
  Future<Map<String, dynamic>> put(String path, Object? body) => _send('PUT', path, body: body);
  Future<Map<String, dynamic>> patch(String path, Object? body) => _send('PATCH', path, body: body);
  Future<Map<String, dynamic>> delete(String path) => _send('DELETE', path);

  Uri _uri(String path, Map<String, Object?> query) {
    final q = {for (final e in query.entries) if (e.value != null && '${e.value}'.isNotEmpty) e.key: '${e.value}'};
    return Uri.parse('$base/api$path').replace(queryParameters: q.isEmpty ? null : q);
  }

  Future<Map<String, dynamic>> _send(String method, String path, {Object? body, Map<String, Object?> query = const {}, bool retry = true}) async {
    final sentWith = tokens?.access;
    final http.Response r;
    try {
      final req = http.Request(method, _uri(path, query))
        ..headers['Content-Type'] = 'application/json'
        ..headers.addAll({if (sentWith != null) 'Authorization': 'Bearer $sentWith'});
      if (body != null) req.body = jsonEncode(body);
      r = await http.Response.fromStream(await _http.send(req).timeout(const Duration(seconds: 12)));
    } on TimeoutException {
      throw const ApiException('Server cavab vermir. Şəbəkəni yoxlayın.');
    } on SocketException {
      throw const ApiException('Serverlə əlaqə yoxdur. Server işləyirmi?');
    } on http.ClientException {
      throw const ApiException('Serverlə əlaqə kəsildi.');
    } on FormatException {
      throw const ApiException('Server ünvanı səhvdir.');
    }

    Map<String, dynamic> j;
    try {
      j = jsonDecode(utf8.decode(r.bodyBytes)) as Map<String, dynamic>;
    } catch (_) {
      throw ApiException('Bu ünvanda ValveControl serveri cavab vermir.', status: r.statusCode);
    }
    if (r.statusCode < 400 && j['success'] == true) return j;

    if (r.statusCode == 401 && sentWith != null && !path.startsWith('/auth/login')) {
      if (retry && await refresh(sentWith)) return _send(method, path, body: body, query: query, retry: false);
      onSessionLost?.call();
    }
    throw ApiException(
      j['message'] as String? ?? 'Naməlum xəta (${r.statusCode}).',
      status: r.statusCode,
      field: j['field'] as String?,
      nodeId: j['nodeId'] as String?,
      code: j['code'] as String?,
    );
  }

  /// Eyni anda bir neçə sorğu 401 alsa, token bir dəfə yenilənir.
  Future<bool> refresh([String? expired]) {
    if (expired != null && tokens != null && tokens!.access != expired) return Future.value(true);
    return _refreshing ??= _refresh().whenComplete(() => _refreshing = null);
  }

  Future<bool> _refresh() async {
    final old = tokens;
    if (old == null) return false;
    try {
      final r = await _http
          .post(_uri('/auth/refresh', const {}), headers: {'Content-Type': 'application/json'}, body: jsonEncode({'refreshToken': old.refresh}))
          .timeout(const Duration(seconds: 12));
      if (r.statusCode != 200) return false;
      final j = jsonDecode(utf8.decode(r.bodyBytes)) as Map<String, dynamic>;
      tokens = Tokens(j['accessToken'] as String, j['refreshToken'] as String);
      onTokens?.call(tokens!);
      return true;
    } on SocketException {
      throw const ApiException('Serverlə əlaqə yoxdur. Server işləyirmi?');
    } on TimeoutException {
      throw const ApiException('Server cavab vermir. Şəbəkəni yoxlayın.');
    } on http.ClientException {
      throw const ApiException('Serverlə əlaqə kəsildi.');
    }
  }
}
