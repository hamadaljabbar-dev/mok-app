import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

/// خطأ من السيرفر: code ثابت للبرنامج، message عربية تنعرض للمستخدم كما هي.
class ApiError implements Exception {
  final String code;
  final String message;
  final int status;
  final Map<String, dynamic> data;
  const ApiError(this.code, this.message, {this.status = 0, this.data = const {}});
  @override
  String toString() => message;
}

abstract class TokenStore {
  Future<String?> read();
  Future<void> write(String? token);
}

class MemoryTokenStore implements TokenStore {
  String? _t;
  MemoryTokenStore([this._t]);
  @override
  Future<String?> read() async => _t;
  @override
  Future<void> write(String? token) async => _t = token;
}

class PrefsTokenStore implements TokenStore {
  final String key;
  PrefsTokenStore(this.key);
  @override
  Future<String?> read() async => (await SharedPreferences.getInstance()).getString(key);
  @override
  Future<void> write(String? token) async {
    final p = await SharedPreferences.getInstance();
    if (token == null || token.isEmpty) {
      await p.remove(key);
    } else {
      await p.setString(key, token);
    }
  }
}

int asInt(Object? v) => v is num ? v.toInt() : int.tryParse('${v ?? ''}') ?? 0;
int? asIntOrNull(Object? v) => v == null ? null : (v is num ? v.toInt() : int.tryParse('$v'));
String asStr(Object? v) => v == null ? '' : '$v';
DateTime? asDate(Object? v) => v == null ? null : DateTime.tryParse('$v')?.toLocal();

/// طلبات JSON مع توكن. 401 يمسح التوكن حتى يرجع المستخدم لشاشة الدخول.
class ApiBase {
  final String baseUrl;
  final TokenStore tokens;
  final http.Client client;
  ApiBase(this.baseUrl, this.tokens, {http.Client? client}) : client = client ?? http.Client();

  Future<Map<String, dynamic>> get(String path) => send('GET', path);
  Future<Map<String, dynamic>> post(String path, Map<String, dynamic> body) => send('POST', path, body);

  Future<Map<String, dynamic>> send(String method, String path, [Map<String, dynamic>? body, String? base]) async {
    final t = await tokens.read();
    final headers = <String, String>{
      'content-type': 'application/json',
      if (t != null && t.isNotEmpty) 'authorization': 'Bearer $t',
    };
    final uri = Uri.parse('${base ?? baseUrl}$path');
    http.Response r;
    try {
      r = method == 'GET'
          ? await client.get(uri, headers: headers).timeout(const Duration(seconds: 30))
          : await client.post(uri, headers: headers, body: jsonEncode(body ?? const {})).timeout(const Duration(seconds: 60));
    } catch (_) {
      throw const ApiError('network', 'ماكو اتصال بالإنترنت، تأكد وحاول مرة ثانية');
    }
    Map<String, dynamic> j = const {};
    try {
      final d = jsonDecode(utf8.decode(r.bodyBytes));
      if (d is Map<String, dynamic>) j = d;
    } catch (_) {}
    if (r.statusCode >= 400 || j['error'] != null) {
      if (r.statusCode == 401) await tokens.write(null);
      throw ApiError(asStr(j['code']).isEmpty ? 'http_${r.statusCode}' : asStr(j['code']),
          asStr(j['error']).isEmpty ? 'صار خطأ، حاول مرة ثانية' : asStr(j['error']),
          status: r.statusCode, data: j);
    }
    return j;
  }
}
