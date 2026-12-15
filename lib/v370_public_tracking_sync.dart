import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/widgets.dart';

import 'v370_public_tracking_outbox.dart';
import 'v370_tracking_profile.dart';
import 'v370_tracking_authorization.dart';
import 'workshop_sample.dart';

enum TrackingSyncResult {
  disabled,
  idle,
  ready,
  paused,
  notConfigured,
  unauthorized,
  unavailable,
  conflict,
}

typedef TrackingTransport = Future<({int status, String body})> Function(
  String token,
  TrackingPublication item,
);

class TrackingPublisher {
  TrackingPublisher({
    required this.openOutbox,
    required this.readToken,
    required this.enabled,
    TrackingTransport? transport,
  }) : transport = transport ?? _send;
  final Future<V370TrackingOutbox> Function() openOutbox;
  final Future<String?> Function() readToken;
  final bool Function() enabled;
  final TrackingTransport transport;
  static const endpoint = 'https://v370.pages.dev/api/seguimiento';

  Future<TrackingSyncResult> run({required bool Function() active}) async {
    try {
      if (!active()) {
        return TrackingSyncResult.paused;
      }
      final outbox = await openOutbox();
      await outbox.captureLatest();
      if (!enabled()) {
        return TrackingSyncResult.disabled;
      }
      if (!active()) {
        return TrackingSyncResult.paused;
      }
      final token = await readToken();
      if (token == null || !RegExp(r'^[0-9a-f]{64}$').hasMatch(token)) {
        return TrackingSyncResult.notConfigured;
      }
      final items = await outbox.pending();
      if (items.isEmpty) {
        return TrackingSyncResult.idle;
      }
      var conflict = false;
      for (final item in items) {
        if (!active() ||
            !enabled() ||
            await readToken() != token ||
            !active() ||
            !enabled()) {
          return TrackingSyncResult.paused;
        }
        final response = await transport(token, item);
        if (response.status == 401) {
          return TrackingSyncResult.unauthorized;
        }
        if (response.status == 409) {
          await outbox.blockConflict(item);
          conflict = true;
          continue;
        }
        if (response.status != 200) {
          return TrackingSyncResult.unavailable;
        }
        final data = jsonDecode(response.body);
        if (data is! Map<String, dynamic> ||
            data['ok'] != true ||
            data['revision'] is! int ||
            data['revision'] != item.revision) {
          return TrackingSyncResult.unavailable;
        }
        // A real acknowledgement is valid even if the app paused in flight.
        await outbox.acknowledge(item);
      }
      return conflict ? TrackingSyncResult.conflict : TrackingSyncResult.ready;
    } catch (_) {
      // No credentials, codes or response details in logs.
      return TrackingSyncResult.unavailable;
    }
  }

  static Future<({int status, String body})> _send(
    String token,
    TrackingPublication item,
  ) => _sendPayload(token, item.toJson());

  static Future<({int status, String body})> _sendPayload(
    String token,
    Map<String, Object?> payload,
  ) async {
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 10);
    Future<({int status, String body})> perform() async {
      final request = await client.putUrl(Uri.parse(endpoint));
      request.followRedirects = false;
      request.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
      request.headers.set(HttpHeaders.acceptHeader, 'application/json');
      request.headers.contentType = ContentType.json;
      final bytes = utf8.encode(jsonEncode(payload));
      request.contentLength = bytes.length;
      request.add(bytes);
      final response = await request.close();
      if (response.statusCode != 200) {
        return (status: response.statusCode, body: '');
      }
      if (response.headers.contentType?.mimeType != 'application/json') {
        return (status: 502, body: '');
      }
      final body = <int>[];
      await for (final chunk in response) {
        if (body.length + chunk.length > 2048) {
          throw const FormatException('Response too large');
        }
        body.addAll(chunk);
      }
      return (status: 200, body: utf8.decode(body));
    }

    try {
      return await perform().timeout(const Duration(seconds: 20));
    } finally {
      client.close(force: true);
    }
  }
}

/// Foreground only. Capture on launch/resume and every minute. The live gate
/// requires the separate credential on the operational installation.
class V370PublicTrackingSync with WidgetsBindingObserver {
  V370PublicTrackingSync._()
    : _publisher = TrackingPublisher(
        openOutbox: openWorkshopTrackingOutbox,
        readToken: V370TrackingAuthorization().readToken,
        enabled: () => publicationEnabled,
      );
  static final instance = V370PublicTrackingSync._();
  static const publicationEnabled = true;
  // v370: automatic order data uses the existing publication authorization.
  static const profilePublicationEnabled = publicationEnabled;
  final TrackingPublisher _publisher;
  Timer? _timer;
  bool _started = false;
  bool _foreground = false;
  bool _busy = false;
  bool _queued = false;
  int _generation = 0;
  TrackingSyncResult lastResult = TrackingSyncResult.disabled;
  ProfileSyncResult lastProfileResult = ProfileSyncResult.disabled;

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
    _timer = Timer.periodic(
      const Duration(seconds: 60),
      (_) => unawaited(refresh()),
    );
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

  // v370: manual check of the actual foreground publisher, without secrets.
  Future<TrackingSyncResult?> checkPublicationNow() async {
    if (!_started || !_foreground || _busy) {
      return null;
    }
    await refresh();
    return lastResult;
  }

  Future<({int missing, int pending, int confirmed, int blocked})>
  orderDataSummary() async {
    final stateOutbox = await openWorkshopTrackingOutbox();
    return V370ProfileOutbox(stateOutbox.db).summary();
  }

  Future<void> _refreshProfile(int generation) async {
    bool active() => _started && _foreground && _generation == generation;
    try {
      if (!active()) {
        return;
      }
      final stateOutbox = await openWorkshopTrackingOutbox();
      final outbox = V370ProfileOutbox(stateOutbox.db);
      // Capture directly from current order, customer and device records.
      await outbox.captureLatest();
      lastProfileResult = await V370ProfilePublisher(
        outbox: outbox,
        readToken: V370TrackingAuthorization().readToken,
        enabled: () =>
            profilePublicationEnabled &&
            (lastResult == TrackingSyncResult.ready ||
                lastResult == TrackingSyncResult.idle ||
                lastResult == TrackingSyncResult.conflict),
        transport: (token, item) =>
            TrackingPublisher._sendPayload(token, item.toJson()),
      ).run(active: active);
    } catch (_) {
      lastProfileResult = ProfileSyncResult.unavailable;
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
    try {
      lastResult = await _publisher.run(
        active: () => _started && _foreground && _generation == generation,
      );
      // A failure in the optional profile must not change the status result.
      await _refreshProfile(generation);
    } finally {
      _busy = false;
      if (_queued && _started && _foreground) {
        _queued = false;
        unawaited(refresh());
      }
    }
  }
}
