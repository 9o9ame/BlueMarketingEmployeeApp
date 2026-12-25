import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';

import 'live_employee_app.dart';
import 'employee_alerts.dart';

const enableFirebasePush = bool.fromEnvironment(
  'ENABLE_FIREBASE_PUSH',
  defaultValue: false,
);

/// Pusher is a private invalidation channel only; real data is fetched over HTTP.
class EmployeeInboxSync extends ChangeNotifier {
  EmployeeInboxSync(
    this.api, {
    EmployeeAlertLedger? ledger,
    Future<void> Function(String, EmployeeAlertHint, int)? onAlert,
    this.onBanner,
  }) : ledger = ledger ?? EmployeeNativeAlerts.instance.ledger,
       onAlert = onAlert ?? EmployeeNativeAlerts.instance.show;
  final EmployeeAlertLedger ledger;
  final Future<void> Function(String, EmployeeAlertHint, int) onAlert;
  final ApiClient api;
  final void Function(EmployeeAlertHint, Map<String, dynamic>)? onBanner;
  int? projectId, unread;
  String? _session;
  WebSocket? _socket;
  Timer? _poll, _debounce;
  int _generation = 0, _ticks = 0;
  bool _closed = false,
      _fetching = false,
      _connecting = false,
      _pending = false;
  bool _valid(int g) =>
      !_closed &&
      g == _generation &&
      projectId != null &&
      _session != null &&
      api.token == _session;
  void start(int? project) {
    stop();
    if (project == null || api.token == null || _closed) return;
    projectId = project;
    _session = api.token;
    ledger.begin(_session!, project);
    _ticks = 0;
    refresh();
    _connect(_generation);
    _poll = Timer.periodic(const Duration(seconds: 25), (_) {
      refresh();
      if (++_ticks % 3 == 0 && _socket == null) _connect(_generation);
    });
  }

  void stop() {
    _generation++;
    _poll?.cancel();
    _poll = null;
    _debounce?.cancel();
    _debounce = null;
    final old = _socket;
    _socket = null;
    old?.close();
    projectId = null;
    _session = null;
    unread = null;
    _fetching = false;
    _connecting = false;
    _pending = false;
  }

  Future<void> refresh({bool changed = false}) async {
    final g = _generation;
    if (!_valid(g)) return;
    if (_fetching) {
      _pending = true;
      return;
    }
    _fetching = true;
    try {
      final r = await api.call(
        'GET',
        'notifications',
        query: {
          'project_id': '$projectId',
          'status': 'all',
          'page': '1',
          'per_page': '100',
        },
      );
      if (!_valid(g)) return;
      unread = numberOf(objectOf(r['meta'])['unread_count']);
      final rows = listOf(r['data']).map(objectOf).toList();
      final fresh = ledger.observe(_session!, projectId!, rows);
      // Preserve one alert for a batch; prefer highest priority for the
      // visible heads-up banner and native channel.
      fresh.sort((a, b) => b.priority.index.compareTo(a.priority.index));
      notifyListeners();
      if (fresh.isNotEmpty && _valid(g)) {
        final hint = fresh.first;
        final row = rows.firstWhere(
          (r) => r['id']?.toString() == hint.id,
          orElse: () => {},
        );
        if (row.isNotEmpty) onBanner?.call(hint, row);
        await onAlert(_session!, hint, fresh.length);
      }
    } catch (_) {
      if (_valid(g)) {
        unread = null;
        notifyListeners();
      }
    } finally {
      if (_valid(g)) {
        _fetching = false;
        if (_pending) {
          _pending = false;
          _scheduleRefresh();
        }
      }
    }
  }

  void _scheduleRefresh() {
    _debounce?.cancel();
    _debounce = Timer(
      const Duration(milliseconds: 400),
      () => refresh(changed: true),
    );
  }

  Future<void> _connect(int g) async {
    if (!_valid(g) || _connecting || _socket != null) return;
    _connecting = true;
    WebSocket? connection;
    try {
      final r = await api.call(
        'GET',
        'notifications/realtime',
        query: {'project_id': '$projectId'},
      );
      if (!_valid(g)) return;
      final info = objectOf(r['data']);
      if (info['enabled'] != true) return;
      final cluster = info['cluster']?.toString() ?? '',
          key = info['key']?.toString() ?? '',
          channel = info['channel']?.toString() ?? '';
      if (!RegExp(r'^[a-zA-Z0-9-]+$').hasMatch(cluster) ||
          !RegExp(r'^[a-zA-Z0-9_-]+$').hasMatch(key) ||
          !channel.startsWith('private-'))
        return;
      connection = await WebSocket.connect(
        'wss://ws-$cluster.pusher.com/app/$key?protocol=7&client=flutter&version=1.0&flash=false',
      ).timeout(const Duration(seconds: 15));
      if (!_valid(g)) {
        await connection.close();
        return;
      }
      final socket = connection;
      _socket = socket;
      socket.pingInterval = const Duration(seconds: 25);
      bool subscribed = false;
      socket.listen(
        (message) async {
          if (!_valid(g) || _socket != socket) return;
          try {
            final packet = objectOf(jsonDecode(message as String)),
                event = packet['event'];
            if (event == 'pusher:connection_established') {
              final raw = packet['data'],
                  id = objectOf(
                    raw is String ? jsonDecode(raw) : raw,
                  )['socket_id'];
              if (id == null) return;
              final auth = await api.call(
                'POST',
                'notifications/channel-auth',
                data: {
                  'project_id': projectId,
                  'socket_id': id,
                  'channel_name': channel,
                },
              );
              if (_valid(g) && _socket == socket && auth['auth'] is String)
                socket.add(
                  jsonEncode({
                    'event': 'pusher:subscribe',
                    'data': {'channel': channel, 'auth': auth['auth']},
                  }),
                );
            } else if (event == 'pusher_internal:subscription_succeeded' &&
                packet['channel'] == channel) {
              subscribed = true;
              _scheduleRefresh();
            } else if (event == 'pusher:ping') {
              socket.add(jsonEncode({'event': 'pusher:pong', 'data': {}}));
            } else if (subscribed &&
                packet['channel'] == channel &&
                (event == info['event'] || event == info['module_event'])) {
              _scheduleRefresh();
            }
          } catch (_) {
            socket.close();
          }
        },
        onError: (_) {
          if (_socket == socket) _socket = null;
        },
        onDone: () {
          if (_socket == socket) _socket = null;
        },
        cancelOnError: true,
      );
    } catch (_) {
      await connection?.close();
      if (_valid(g)) _socket = null;
    } finally {
      if (_valid(g)) _connecting = false;
    }
  }

  @override
  void dispose() {
    stop();
    _closed = true;
    super.dispose();
  }
}

/// Optional Firebase native setup; no sensitive content in push display.
class EmployeePushBridge {
  EmployeePushBridge(
    this.api, {
    required this.onWake,
    required this.onTap,
    EmployeeAlertLedger? ledger,
    Future<void> Function(String, EmployeeAlertHint, int)? onAlert,
    this.onBanner,
  }) : ledger = ledger ?? EmployeeNativeAlerts.instance.ledger,
       onAlert = onAlert ?? EmployeeNativeAlerts.instance.show;
  final EmployeeAlertLedger ledger;
  final Future<void> Function(String, EmployeeAlertHint, int) onAlert;
  static ({String id, int project, String token})? pendingTap;
  final ApiClient api;
  final void Function(EmployeeAlertHint, Map<String, dynamic>)? onBanner;
  final VoidCallback onWake;
  final void Function(String id, int project) onTap;
  StreamSubscription<String>? _token;
  StreamSubscription<RemoteMessage>? _message, _opened;
  String? _session;
  int _generation = 0;
  bool _disposed = false,
      _started = false,
      _active = false,
      _consumedInitial = false;
  Future<void>? _registration;
  String? _providerToken;
  bool _listeningTones = false;

  void _tonesChanged() {
    final token = _providerToken;
    if (token != null && _valid(_generation)) {
      unawaited(_register(token, _generation));
    }
  }

  bool _same(int g) =>
      !_disposed &&
      g == _generation &&
      _session != null &&
      api.token == _session &&
      !api.sessionClosing;
  bool _valid(int g) => _active && _same(g);
  Future<void> start() async {
    if (!enableFirebasePush ||
        !Platform.isAndroid ||
        _disposed ||
        api.token == null ||
        api.sessionClosing)
      return;
    _active = true;
    if (_started && _session == api.token) {
      _tonesChanged();
      return;
    }
    final g = ++_generation;
    _session = api.token;
    _started = true;
    try {
      if (!await EmployeeNativeAlerts.instance.initialize()) {
        _started = false;
        return;
      }
      if (Firebase.apps.isEmpty) await Firebase.initializeApp();
      if (!_valid(g)) {
        _started = false;
        return;
      }
      final m = FirebaseMessaging.instance;
      if (!_listeningTones) {
        EmployeeNativeAlerts.instance.soundChannels.addListener(_tonesChanged);
        _listeningTones = true;
      }
      await m.setAutoInitEnabled(true);
      if (!_valid(g)) return;
      if (!await EmployeeNativeAlerts.instance.requestPermission()) {
        _started = false;
        return;
      }
      final permission = await m.getNotificationSettings();
      if (!_valid(g)) {
        _started = false;
        return;
      }
      if (permission.authorizationStatus != AuthorizationStatus.authorized &&
          permission.authorizationStatus != AuthorizationStatus.provisional) {
        _started = false;
        return;
      }
      await _token?.cancel();
      await _message?.cancel();
      await _opened?.cancel();
      _token = m.onTokenRefresh.listen((t) {
        _providerToken = t;
        if (_valid(g)) _register(t, g);
      });
      _message = FirebaseMessaging.onMessage.listen((message) {
        if (_valid(g)) _foregroundMessage(message, g);
      });
      _opened = FirebaseMessaging.onMessageOpenedApp.listen((msg) {
        if (_same(g)) _tap(msg);
      });
      final token = await m.getToken();
      _providerToken = token;
      if (token != null && _valid(g)) await _register(token, g);
      if (!_valid(g)) return;
      if (!_consumedInitial) {
        _consumedInitial = true;
        final initial = await m.getInitialMessage();
        if (initial != null && _same(g)) _tap(initial);
      }
    } catch (_) {
      _started = false;
    }
  }

  Future<void> _register(String t, int g) async {
    if (!_valid(g)) return;
    await _registration;
    if (!_valid(g)) return;
    final job = () async {
      try {
        await api.registerDevice(t, _session!);
      } catch (_) {
        _started = false;
      }
    }();
    _registration = job;
    await job;
    if (_registration == job) _registration = null;
  }

  Future<void> _foregroundMessage(RemoteMessage message, int g) async {
    final hint = EmployeeAlertHint.parse(message.data);
    if (hint == null || !_valid(g)) return;
    try {
      final response = await api.call(
        'GET',
        'notifications/${hint.id}',
        query: {'project_id': '${hint.project}'},
      );
      if (!_valid(g)) return;
      final row = objectOf(response['data']),
          verified = EmployeeAlertHint.parse(row, project: hint.project);
      if (verified != null &&
          verified.key == hint.key &&
          row['read_at'] == null &&
          ledger.claim(_session!, hint)) {
        onBanner?.call(verified, row);
        await onAlert(_session!, verified, 1);
      }
    } catch (_) {
      /* No unverified or revoked notification is displayed. */
    }
    if (_valid(g)) onWake();
  }

  void _tap(RemoteMessage m) {
    final hint = EmployeeAlertHint.parse(m.data);
    if (hint == null || _session == null) return;
    pendingTap = (id: hint.id, project: hint.project, token: _session!);
    onTap(hint.id, hint.project);
  }

  void pause() {
    _active = false;
  }

  /// Root owns logout even when no dashboard was created (project chooser,
  /// session restore failure or a revoked token). Do not unregister on close
  /// or background: Firebase retains the active installation binding.
  static Future<void> clearDeviceAlerts() async {
    pendingTap = null;
    await EmployeeNativeAlerts.instance.signOut();
    if (enableFirebasePush && Platform.isAndroid) {
      try {
        if (Firebase.apps.isEmpty) await Firebase.initializeApp();
        final messaging = FirebaseMessaging.instance;
        await messaging
            .setAutoInitEnabled(false)
            .timeout(const Duration(seconds: 5));
        await messaging.deleteToken().timeout(const Duration(seconds: 5));
        // Discard an old provider launch hint before a new account signs in.
        await messaging.getInitialMessage().timeout(const Duration(seconds: 3));
      } catch (_) {
        // Server revocation already blocked future authorized FCM sends.
      }
    }
    // Also clear any delivered item that arrived during the cleanup.
    await EmployeeNativeAlerts.instance.signOut();
  }

  void dispose() {
    if (_listeningTones) {
      EmployeeNativeAlerts.instance.soundChannels.removeListener(_tonesChanged);
      _listeningTones = false;
    }
    _disposed = true;
    _active = false;
    _generation++;
    _token?.cancel();
    _message?.cancel();
    _opened?.cancel();
  }
}

/// Keeps inbox taps as opaque lookup hints during the app lock. No bearer
/// requests, private data fetch or session registration is performed here.
/// FCM's Android OS notification still arrives when the process is stopped;
/// while the login/lock screen is foreground, display its server-authorized
/// title/body through the same private, configured native priority channel.
class EmployeeLockedPushBridge {
  StreamSubscription<RemoteMessage>? _opened, _message;
  String? _session;
  int _generation = 0;
  Future<void> start(String session) async {
    stop();
    _session = session;
    final g = _generation;
    EmployeeNativeAlerts.instance.holdLockedSession(session);
    if (!enableFirebasePush || !Platform.isAndroid) return;
    try {
      if (Firebase.apps.isEmpty) await Firebase.initializeApp();
      if (!_valid(g, session)) return;
      _opened = FirebaseMessaging.onMessageOpenedApp.listen((message) {
        if (_valid(g, session)) _capture(message, session);
      });
      _message = FirebaseMessaging.onMessage.listen((message) async {
        if (!_valid(g, session)) return;
        final notification = message.notification;
        final hint = EmployeeAlertHint.parse({
          ...message.data,
          'title': notification?.title,
          'message': notification?.body,
        });
        // Only provider-created display messages for this bound installation
        // may be surfaced; data-only hints remain non-display lookup data.
        if (hint != null && notification != null && _valid(g, session)) {
          await EmployeeNativeAlerts.instance.showLocked(session, hint);
        }
      });
      final initial = await FirebaseMessaging.instance.getInitialMessage();
      if (initial != null && _valid(g, session)) _capture(initial, session);
    } catch (_) {}
  }

  bool _valid(int g, String session) => _generation == g && _session == session;

  void _capture(RemoteMessage msg, String session) {
    final hint = EmployeeAlertHint.parse(msg.data);
    if (hint == null) return;
    EmployeePushBridge.pendingTap = (
      id: hint.id,
      project: hint.project,
      token: session,
    );
  }

  void stop() {
    _generation++;
    _session = null;
    unawaited(_opened?.cancel());
    unawaited(_message?.cancel());
    _opened = null;
    _message = null;
  }
}
