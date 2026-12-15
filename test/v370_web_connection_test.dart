import 'package:flutter_test/flutter_test.dart';
import 'package:v370_apk/v370_web_connection.dart';

void main() {
  final token = List.filled(64, 'a').join();
  test('invalid token never reaches transport', () async {
    var called = false;
    final connection = V370WebConnection(
      transport: (_) async {
        called = true;
        return (status: 200, body: '{}');
      },
    );
    expect(
      await connection.probe('not-a-token'),
      WebConnectionStatus.invalidToken,
    );
    expect(called, isFalse);
  });
  test('authorized response with one record', () async {
    final connection = V370WebConnection(
      transport: (value) async {
        expect(value, token);
        return (
          status: 200,
          body: '{"ok":true,"consultas":[{"id":1}],"siguiente_desde_id":1,"hay_mas":false}',
        );
      },
    );
    expect(await connection.probe(token), WebConnectionStatus.connected);
  });
  test('unauthorized response', () async {
    final connection = V370WebConnection(
      transport: (_) async => (status: 401, body: ''),
    );
    expect(await connection.probe(token), WebConnectionStatus.unauthorized);
  });
  test('malformed or unavailable response never succeeds', () async {
    for (final response in [
      (status: 200, body: '<html>'),
      (status: 200, body: '{"ok":true}'),
      (status: 503, body: '{}'),
      (status: 302, body: ''),
    ]) {
      final connection = V370WebConnection(transport: (_) async => response);
      expect(await connection.probe(token), WebConnectionStatus.unavailable);
    }
    final connection = V370WebConnection(
      transport: (_) async => throw StateError('simulated'),
    );
    expect(await connection.probe(token), WebConnectionStatus.unavailable);
  });
}
