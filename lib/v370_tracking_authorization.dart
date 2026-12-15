import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'v370_web_connection.dart';

/// A separate, installation-local capability. Never part of workshop backups.
class V370TrackingAuthorization {
  V370TrackingAuthorization({
    Future<String?> Function()? readPublication,
    Future<void> Function(String)? writePublication,
    Future<void> Function()? deletePublication,
    Future<String?> Function()? readInquiry,
  }) : _readPublication = readPublication ?? _read,
       _writePublication = writePublication ?? _write,
       _deletePublication = deletePublication ?? _delete,
       _readInquiry = readInquiry ?? V370WebConnection().readToken;

  static const _storage = FlutterSecureStorage();
  static const _key = 'v370_tracking_publish_token_v1';
  final Future<String?> Function() _readPublication;
  final Future<void> Function(String) _writePublication;
  final Future<void> Function() _deletePublication;
  final Future<String?> Function() _readInquiry;

  static bool validToken(String value) =>
      value.length == 64 && RegExp(r'^[0-9a-f]{64}$').hasMatch(value);

  static Future<String?> _read() => _storage.read(key: _key);
  static Future<void> _write(String value) =>
      _storage.write(key: _key, value: value);
  static Future<void> _delete() => _storage.delete(key: _key);

  Future<String?> readToken() async {
    final value = await _readPublication();
    if (value == null || !validToken(value)) {
      return null;
    }
    final inquiry = await _readInquiry();
    if (inquiry?.toLowerCase() == value) {
      return null;
    }
    return value;
  }

  Future<void> saveToken(String value) async {
    if (!validToken(value)) {
      throw const FormatException('Invalid publication credential');
    }
    if ((await _readInquiry())?.toLowerCase() == value) {
      throw const FormatException('Publication credential must be separate');
    }
    await _writePublication(value);
  }

  Future<void> removeToken() => _deletePublication();
}
