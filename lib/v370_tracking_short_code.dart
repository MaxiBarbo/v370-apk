import 'dart:convert';
import 'dart:io';

import 'v370_public_tracking.dart';
import 'v370_tracking_authorization.dart';

/// Requests a permanent public alias only after the original is published.
class V370TrackingShortCode {
  static bool valid(String value) =>
      RegExp(r'^[23456789ABCDEFGHJKLMNPQRSTUVWXYZ]{6}$').hasMatch(value);

  static Future<String?> load(String code) async {
    if (!V370PublicTracking.validCode(code)) {
      return null;
    }
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 8);
    try {
      final token = await V370TrackingAuthorization().readToken();
      if (token == null) {
        throw const V370ShortCodeException('authorization');
      }
      Future<String?> requestAlias() async {
        final request = await client.putUrl(
          Uri.parse('https://v370.pages.dev/api/seguimiento'),
        );
        request.followRedirects = false;
        request.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
        request.headers.set(HttpHeaders.acceptHeader, 'application/json');
        request.headers.contentType = ContentType.json;
        request.headers.set(
          HttpHeaders.userAgentHeader,
          'v370-Diagnostics/1.0',
        );
        final bytesToSend = utf8.encode(
          jsonEncode({'codigo': code, 'alias': true}),
        );
        request.contentLength = bytesToSend.length;
        request.add(bytesToSend);
        final response = await request.close();
        if (response.statusCode != 200) {
          throw V370ShortCodeException('http', response.statusCode);
        }
        if (response.headers.contentType?.mimeType != 'application/json') {
          throw const V370ShortCodeException('response');
        }
        final bytes = <int>[];
        await for (final chunk in response) {
          if (bytes.length + chunk.length > 2048) {
            return null;
          }
          bytes.addAll(chunk);
        }
        final data = jsonDecode(utf8.decode(bytes));
        if (data is! Map || data['ok'] != true || data['alias'] is! String) {
          return null;
        }
        final alias = data['alias'] as String;
        return valid(alias) ? alias : null;
      }

      return await requestAlias().timeout(const Duration(seconds: 15));
    } finally {
      client.close(force: true);
    }
  }
}

class V370ShortCodeException implements Exception {
  const V370ShortCodeException(this.kind, [this.status]);
  final String kind;
  final int? status;
}
