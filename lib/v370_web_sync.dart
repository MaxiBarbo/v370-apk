import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/widgets.dart';

import 'v370_web_connection.dart';
import 'v370_web_inquiry_store.dart';
import 'workshop_sample.dart';

enum WebSyncStatus {
  idle,
  syncing,
  ready,
  notConfigured,
  unauthorized,
  unavailable,
  paused,
}

class WebSyncSnapshot {
  const WebSyncSnapshot(
    this.status, {
    this.unread = 0,
    this.cursor = 0,
    this.inserted = 0,
    this.lastSuccess,
    this.hasMore = false,
  });
  final WebSyncStatus status;
  final int unread;
  final int cursor;
  final int inserted;
  final DateTime? lastSuccess;
  final bool hasMore;
}

typedef WebPageTransport = Future<({int status, String body})> Function(
  String token,
  int cursor,
  int limit,
);

class WebInquirySync {
  WebInquirySync({
    required this.readToken,
    required this.openStore,
    WebPageTransport? transport,
  }) : transport = transport ?? _fetch;
  final Future<String?> Function() readToken;
  final Future<WebInquiryStore> Function() openStore;
  final WebPageTransport transport;
  static const pageSize = 50;
  static const maxPages = 10;

  Future<WebSyncSnapshot> run({
    required bool Function() active,
    WebSyncSnapshot previous = const WebSyncSnapshot(WebSyncStatus.idle),
  }) async {
    var cursor = previous.cursor;
    var unread = previous.unread;
    var inserted = 0;
    var hasMore = false;
    var lastSuccess = previous.lastSuccess;
    WebSyncSnapshot result(WebSyncStatus status) => WebSyncSnapshot(
      status,
      cursor: cursor,
      unread: unread,
      inserted: inserted,
      lastSuccess: lastSuccess,
      hasMore: hasMore,
    );
    try {
      if (!active()) {
        return result(WebSyncStatus.paused);
      }
      final store = await openStore();
      cursor = await store.cursor();
      unread = await store.unreadCount();
      final token = await readToken();
      if (token == null || !V370WebConnection.validToken(token)) {
        return result(WebSyncStatus.notConfigured);
      }
      for (var i = 0; i < maxPages; i++) {
        if (!active() || await readToken() != token || !active()) {
          return result(WebSyncStatus.paused);
        }
        final reply = await transport(token, cursor, pageSize);
        if (!active() || await readToken() != token || !active()) {
          return result(WebSyncStatus.paused);
        }
        if (reply.status == 401) {
          return result(WebSyncStatus.unauthorized);
        }
        if (reply.status != 200) {
          return result(WebSyncStatus.unavailable);
        }
        final data = jsonDecode(reply.body);
        if (data is! Map<String, dynamic> ||
            data['ok'] != true ||
            data['consultas'] is! List ||
            data['siguiente_desde_id'] is! int ||
            data['hay_mas'] is! bool) {
          throw const FormatException('Invalid page');
        }
        final raw = data['consultas'] as List;
        if (raw.length > pageSize) {
          throw const FormatException('Invalid page size');
        }
        final items = <Map<String, Object?>>[];
        var next = cursor;
        for (final item in raw) {
          if (item is! Map<String, dynamic> ||
              item['id'] is! int ||
              (item['id'] as int) <= next) {
            throw const FormatException('Invalid page order');
          }
          next = item['id'] as int;
          items.add(Map<String, Object?>.from(item));
        }
        final more = data['hay_mas'] as bool;
        if (data['siguiente_desde_id'] != next || (more && items.isEmpty)) {
          throw const FormatException('Invalid cursor');
        }
        // Each page commits atomically. The persisted maximum ID is our cursor.
        inserted += await store.cachePage(items);
        cursor = await store.cursor();
        unread = await store.unreadCount();
        hasMore = more;
        lastSuccess = DateTime.now().toUtc();
        if (!more) {
          break;
        }
      }
      return result(WebSyncStatus.ready);
    } catch (_) {
      // Never print response content, credentials or personal data.
      return result(WebSyncStatus.unavailable);
    }
  }

  static Future<({int status, String body})> _fetch(
    String token,
    int cursor,
    int limit,
  ) async {
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 10);
    Future<({int status, String body})> perform() async {
      final uri = Uri.parse(
        V370WebConnection.endpoint,
      ).replace(queryParameters: {'desde_id': '$cursor', 'limite': '$limit'});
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
        if (bytes.length + chunk.length > 512 * 1024) {
          throw const FormatException('Page too large');
        }
        bytes.addAll(chunk);
      }
      return (status: 200, body: utf8.decode(bytes));
    }

    try {
      return await perform().timeout(const Duration(seconds: 20));
    } finally {
      client.close(force: true);
    }
  }
}

/// Foreground only. One request loop at a time; resume immediately, retry every minute.
class V370WebSync extends ChangeNotifier with WidgetsBindingObserver {
  V370WebSync._()
    : _sync = WebInquirySync(
        readToken: V370WebConnection().readToken,
        openStore: openWorkshopWebInquiryStore,
      );
  static final instance = V370WebSync._();
  final WebInquirySync _sync;
  WebSyncSnapshot snapshot = const WebSyncSnapshot(WebSyncStatus.idle);
  Timer? _timer;
  bool _started = false;
  bool _foreground = false;
  bool _busy = false;
  bool _queued = false;
  int _generation = 0;
  int _readRevision = 0;
  int _countRequest = 0;

  /// Update only local state; reading an inquiry never needs network access.
  Future<void> setReadState(int id, bool read) async {
    final store = await openWorkshopWebInquiryStore();
    if (read) {
      await store.markRead(id);
    } else {
      await store.markUnread(id);
    }
    _readRevision++;
    await _publishLocalUnread();
  }

  Future<void> deleteInquiry(int id) async {
    await (await openWorkshopWebInquiryStore()).deleteLocal(id);
    _readRevision++;
    await _publishLocalUnread();
  }

  Future<void> editInquiryContact(
    int id,
    String name,
    String phone,
    String? email,
  ) async {
    await (await openWorkshopWebInquiryStore()).editContact(
      id,
      name,
      phone,
      email,
    );
    await _publishLocalUnread();
  }

  Future<void> _publishLocalUnread() async {
    final request = ++_countRequest;
    try {
      final store = await openWorkshopWebInquiryStore();
      final count = await store.unreadCount();
      if (request != _countRequest) {
        return;
      }
      final prior = snapshot;
      snapshot = WebSyncSnapshot(
        prior.status,
        unread: count,
        cursor: prior.cursor,
        inserted: prior.inserted,
        lastSuccess: prior.lastSuccess,
        hasMore: prior.hasMore,
      );
      notifyListeners();
    } catch (_) {
      // Reading was persisted; next local reload/sync can recover the counter.
      if (request == _countRequest) {
        notifyListeners();
      }
    }
  }

  void start() {
    if (_started) {
      return;
    }
    _started = true;
    WidgetsBinding.instance.addObserver(this);
    final state = WidgetsBinding.instance.lifecycleState;
    if (state == null || state == AppLifecycleState.resumed) {
      _resume();
    }
  }

  void stop() {
    if (!_started) {
      return;
    }
    WidgetsBinding.instance.removeObserver(this);
    _started = false;
    _pause();
  }

  void _resume() {
    if (!_started) {
      return;
    }
    _foreground = true;
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 60), (_) {
      unawaited(refresh());
    });
    unawaited(refresh());
  }

  void _pause() {
    _foreground = false;
    _generation++;
    _queued = false;
    _timer?.cancel();
    _timer = null;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _resume();
    } else {
      _pause();
    }
  }

  Future<void> refresh() async {
    if (!_started || !_foreground) {
      return;
    }
    if (_busy) {
      _queued = true;
      return;
    }
    _busy = true;
    final generation = _generation;
    bool active() => _started && _foreground && generation == _generation;
    final prior = snapshot;
    final readRevision = _readRevision;
    snapshot = WebSyncSnapshot(
      WebSyncStatus.syncing,
      unread: prior.unread,
      cursor: prior.cursor,
      lastSuccess: prior.lastSuccess,
      hasMore: prior.hasMore,
    );
    notifyListeners();
    try {
      final result = await _sync.run(active: active, previous: prior);
      if (active()) {
        // Do not let an in-flight remote read overwrite a newer local read state.
        _countRequest++;
        snapshot = WebSyncSnapshot(
          result.status,
          unread: readRevision == _readRevision
              ? result.unread
              : snapshot.unread,
          cursor: result.cursor,
          inserted: result.inserted,
          lastSuccess: result.lastSuccess,
          hasMore: result.hasMore,
        );
        notifyListeners();
        await _publishLocalUnread();
      }
    } finally {
      _busy = false;
      if (_queued && _started && _foreground) {
        _queued = false;
        unawaited(refresh());
      }
    }
  }
}
