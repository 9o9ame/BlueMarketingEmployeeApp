import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'live_employee_app.dart';

const enableFirebasePush = bool.fromEnvironment(
  'ENABLE_FIREBASE_PUSH',
  defaultValue: false,
);

/// Pusher is a private invalidation channel only; real data is fetched over HTTP.
class EmployeeInboxSync extends ChangeNotifier {
  EmployeeInboxSync(this.api);
  final ApiClient api;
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
        'notifications/unread-count',
        query: {'project_id': '$projectId'},
      );
      if (!_valid(g)) return;
      unread = numberOf(objectOf(r['data'])['unread_count']);
      notifyListeners();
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
  EmployeePushBridge(this.api, {required this.onWake, required this.onTap});
  static ({String id, int project, String token})? pendingTap;
  final ApiClient api;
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
  bool _same(int g) =>
      !_disposed &&
      g == _generation &&
      _session != null &&
      api.token == _session;
  bool _valid(int g) => _active && _same(g);
  Future<void> start() async {
    if (!enableFirebasePush ||
        !Platform.isAndroid ||
        _disposed ||
        api.token == null)
      return;
    _active = true;
    if (_started && _session == api.token) return;
    final g = ++_generation;
    _session = api.token;
    _started = true;
    try {
      if (Firebase.apps.isEmpty) await Firebase.initializeApp();
      if (!_valid(g)) {
        _started = false;
        return;
      }
      final m = FirebaseMessaging.instance,
          permission = await FirebaseMessaging.instance.requestPermission(
            alert: true,
            badge: true,
            sound: true,
          );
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
        if (_valid(g)) _register(t, g);
      });
      _message = FirebaseMessaging.onMessage.listen((_) {
        if (_valid(g)) onWake();
      });
      _opened = FirebaseMessaging.onMessageOpenedApp.listen((msg) {
        if (_same(g)) _tap(msg);
      });
      final token = await m.getToken();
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
        await api.call(
          'POST',
          'devices',
          data: {'token': t, 'platform': 'android'},
        );
      } catch (_) {
        _started = false;
      }
    }();
    _registration = job;
    await job;
    if (_registration == job) _registration = null;
  }

  void _tap(RemoteMessage m) {
    final id = m.data['notification_id']?.toString(),
        project = int.tryParse(m.data['project_id']?.toString() ?? '');
    if (id != null && project != null && _session != null) {
      pendingTap = (id: id, project: project, token: _session!);
      onTap(id, project);
    }
  }

  void pause() {
    _active = false;
  }

  Future<void> unregister() async {
    pendingTap = null;
    _active = false;
    _generation++;
    _started = false;
    await _registration;
    if (enableFirebasePush && Platform.isAndroid && api.token != null) {
      try {
        await api.call('DELETE', 'devices/current');
      } catch (_) {}
      if (Firebase.apps.isNotEmpty) {
        try {
          await FirebaseMessaging.instance.deleteToken();
        } catch (_) {}
      }
    }
  }

  void dispose() {
    _disposed = true;
    _active = false;
    _generation++;
    _token?.cancel();
    _message?.cancel();
    _opened?.cancel();
  }
}
