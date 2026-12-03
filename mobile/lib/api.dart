import 'dart:convert';

import 'package:http/http.dart' as http;

/// Server URL. Debug on a USB phone: `adb reverse tcp:8080 tcp:8080` makes localhost reach the Mac.
/// Release: `flutter build apk --dart-define=API_BASE=https://api.munshi.blackprism.in`.
const apiBase = String.fromEnvironment('API_BASE', defaultValue: 'http://localhost:8080');

class ApiError implements Exception {
  ApiError(this.message);
  final String message;
  @override
  String toString() => message;
}

class Api {
  static String? token;

  static Future<Map<String, dynamic>> post(String path, Map<String, dynamic> body,
          {Duration timeout = const Duration(seconds: 45)}) =>
      send('POST', path, body: body, timeout: timeout);

  /// Any method; a 409 conflict comes back as ApiConflict with the server's copy.
  static Future<Map<String, dynamic>> send(String method, String path,
      {Map<String, dynamic>? body, Duration timeout = const Duration(seconds: 45)}) async {
    http.Response r;
    try {
      final req = http.Request(method, Uri.parse('$apiBase$path'))
        ..headers.addAll({'Content-Type': 'application/json', if (token != null) 'Authorization': 'Bearer $token'});
      if (body != null) req.body = jsonEncode(body);
      r = await http.Response.fromStream(await req.send().timeout(timeout)).timeout(timeout);
    } catch (_) {
      throw ApiError('Server se connect nahi ho paya. Internet check karein.');
    }
    Map<String, dynamic> j;
    try {
      j = jsonDecode(utf8.decode(r.bodyBytes)) as Map<String, dynamic>;
    } catch (_) {
      throw ApiError('Server error (${r.statusCode})');
    }
    if (r.statusCode == 409) throw ApiConflict(j);
    if (r.statusCode == 401) throw ApiAuth('${j['error'] ?? 'Login again'}');
    if (r.statusCode >= 400) throw ApiError('${j['error'] ?? 'Server error (${r.statusCode})'}');
    return j;
  }

  static Future<Map<String, dynamic>> requestOtp(String phone) => post('/api/auth/otp/request', {'phone': phone});
  static Future<Map<String, dynamic>> verifyOtp(String phone, String code, String? challenge) =>
      post('/api/auth/otp/verify', {'phone': phone, 'code': code, 'challenge': challenge});
  static Future<Map<String, dynamic>> parse(Map<String, dynamic> body) => post('/api/parse', body);
  static Future<Map<String, dynamic>> config() => send('GET', '/api/config', timeout: const Duration(seconds: 20));
}

class ApiConflict extends ApiError {
  ApiConflict(this.body) : super('conflict');
  final Map<String, dynamic> body;
}

class ApiAuth extends ApiError {
  ApiAuth(super.message);
}
