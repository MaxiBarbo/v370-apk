import 'dart:convert';
import 'dart:io';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

enum WebConnectionStatus { connected, unauthorized, unavailable, invalidToken }

typedef WebProbeTransport = Future<({int status, String body})> Function(
  String token,
);

class V370WebConnection {
  V370WebConnection({WebProbeTransport? transport})
    : _transport = transport ?? _request;

  static const endpoint = 'https://v370.pages.dev/api/consultas-web';
  static const _key = 'v370_web_api_token_v1';
  static const _storage = FlutterSecureStorage();
  final WebProbeTransport _transport;

  static bool validToken(String token) =>
      token.length == 64 && RegExp(r'^[0-9a-fA-F]{64}$').hasMatch(token);

  Future<String?> readToken() => _storage.read(key: _key);

  Future<void> saveToken(String token) async {
    if (!validToken(token)) throw const FormatException('Invalid credential');
    await _storage.write(key: _key, value: token);
  }

  Future<void> removeToken() => _storage.delete(key: _key);

  Future<WebConnectionStatus> probe(String token) async {
    if (!validToken(token)) return WebConnectionStatus.invalidToken;
    try {
      final result = await _transport(token);
      if (result.status == 401) return WebConnectionStatus.unauthorized;
      if (result.status != 200) return WebConnectionStatus.unavailable;
      final data = jsonDecode(result.body);
      if (data is! Map<String, dynamic> ||
          data['ok'] != true ||
          data['consultas'] is! List ||
          (data['consultas'] as List).length > 1 ||
          data['siguiente_desde_id'] is! int ||
          data['hay_mas'] is! bool) {
        return WebConnectionStatus.unavailable;
      }
      return WebConnectionStatus.connected;
    } catch (_) {
      // Do not expose exception details, response content or credentials.
      return WebConnectionStatus.unavailable;
    }
  }

  static Future<({int status, String body})> _request(String token) async {
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 10);
    Future<({int status, String body})> perform() async {
      final uri = Uri.parse(endpoint)
          .replace(queryParameters: {'desde_id': '0', 'limite': '1'});
      final request = await client.getUrl(uri);
      request.followRedirects = false;
      request.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
      request.headers.set(HttpHeaders.acceptHeader, 'application/json');
      final response = await request.close();
      if (response.statusCode != 200) {
        return (status: response.statusCode, body: '');
      }
      if (response.headers.contentType?.mimeType != 'application/json') {
        return (status: 502, body: '');
      }
      final bytes = <int>[];
      await for (final chunk in response) {
        if (bytes.length + chunk.length > 32768) {
          throw const FormatException('Response too large');
        }
        bytes.addAll(chunk);
      }
      return (status: response.statusCode, body: utf8.decode(bytes));
    }

    try {
      return await perform().timeout(const Duration(seconds: 20));
    } finally {
      client.close(force: true);
    }
  }
}
