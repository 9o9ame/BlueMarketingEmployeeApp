import 'dart:convert';
import 'dart:io';

import 'package:flutter_local_notifications/flutter_local_notifications.dart';

const employeeAlertChannel = 'smart_developer_erp_alerts';
const employeeAlertChannelName = 'Smart Developer ERP alerts';

/// Only opaque, syntactically valid lookup hints cross the lock screen.
class EmployeeAlertHint {
  const EmployeeAlertHint(this.id, this.project, this.revision);
  final String id;
  final int project;
  final String revision;
  String get key => '$project:$id:$revision';
  String get tag => 'sde-inbox-$id-$revision';
  // Android PendingIntent uses the numeric notification ID as requestCode.
  // Distinct IDs preserve each tray item's own tap payload (even with tags).
  int get notificationId {
    var hash = 2166136261;
    for (final code in key.codeUnits) {
      hash = ((hash ^ code) * 16777619) & 0xffffffff;
    }
    return (hash & 0x7fffffff) == 0 ? 1 : hash & 0x7fffffff;
  }

  String get payload => jsonEncode({
    'notification_id': id,
    'project_id': project,
    'revision': revision,
  });

  static EmployeeAlertHint? parse(Map<dynamic, dynamic> data, {int? project}) {
    final id = (data['notification_id'] ?? data['id'])?.toString();
    final p = int.tryParse(data['project_id']?.toString() ?? '') ?? project;
    final rev = data['revision']?.toString() ?? 'initial';
    if (id == null ||
        !RegExp(r'^[a-fA-F0-9]{8}-(?:[a-fA-F0-9]{4}-){3}[a-fA-F0-9]{12}$')
            .hasMatch(id) ||
        p == null ||
        p < 1 ||
        (project != null && p != project) ||
        !RegExp(r'^[A-Za-z0-9_-]{1,100}$').hasMatch(rev))
      return null;
    return EmployeeAlertHint(id, p, rev);
  }

  static EmployeeAlertHint? fromPayload(String? payload) {
    try {
      final decoded = jsonDecode(payload ?? '');
      return decoded is Map ? parse(decoded) : null;
    } catch (_) {
      return null;
    }
  }
}

/// Realtime, polling, and FCM all claim the same opaque id/revision once.
/// Baseline the first snapshot at sign-in/project switch/resume so the old
/// inbox never becomes a flood of system notifications.
class EmployeeAlertLedger {
  String? _session;
  final Map<int, DateTime?> _watermarks = {};
  final Set<int> _baselined = {};
  final Set<String> _seen = {};

  void begin(String session, int project) {
    _select(session);
    _baselined.remove(project);
    _watermarks.remove(project);
  }

  void _select(String session) {
    if (_session == session) return;
    clear();
    _session = session;
  }

  void clear() {
    _session = null;
    _watermarks.clear();
    _baselined.clear();
    _seen.clear();
  }

  bool claim(String session, EmployeeAlertHint hint) {
    if (_session != session) return false;
    return _seen.add(hint.key);
  }

  List<EmployeeAlertHint> observe(
    String session,
    int project,
    Iterable<Map<String, dynamic>> snapshot,
  ) {
    if (_session != session) return [];
    final seeded = _baselined.contains(project),
        watermark = _watermarks[project];
    DateTime? newest = watermark;
    final fresh = <EmployeeAlertHint>[];
    for (final row in snapshot) {
      final hint = EmployeeAlertHint.parse(row, project: project);
      if (hint == null) continue;
      final time = DateTime.tryParse(
        row['activity_at']?.toString() ?? row['created_at']?.toString() ?? '',
      )?.toUtc();
      if (time != null && (newest == null || time.isAfter(newest)))
        newest = time;
      final added = _seen.add(hint.key);
      if (seeded &&
          added &&
          row['read_at'] == null &&
          time != null &&
          (watermark == null || !time.isBefore(watermark)))
        fresh.add(hint);
    }
    _baselined.add(project);
    _watermarks[project] = newest;
    return fresh;
  }
}

/// Single native channel, shared by local foreground and Firebase OS delivery.
/// Android's own notification sound/vibration and user-selected channel policy
/// apply. No lead names, comments, tasks or token are written to OS payloads.
class EmployeeNativeAlerts {
  EmployeeNativeAlerts._();
  static final instance = EmployeeNativeAlerts._();
  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  final EmployeeAlertLedger ledger = EmployeeAlertLedger();
  Future<bool>? _initializing;
  bool _permissionRequested = false, _active = false;
  String? _session;
  void Function()? _onTap;
  EmployeeAlertHint? _pending;
  bool get supported => Platform.isAndroid;

  Future<bool> initialize() {
    if (!supported) return Future.value(false);
    return _initializing ??= _initialize();
  }

  Future<bool> _initialize() async {
    try {
      final result = await _plugin.initialize(
        settings: const InitializationSettings(
          android: AndroidInitializationSettings('ic_sde_notification'),
        ),
        onDidReceiveNotificationResponse: (response) =>
            _receive(response.payload),
      );
      if (result != true) return false;
      final android = _plugin
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >();
      if (android == null) return false;
      await android.createNotificationChannel(
        const AndroidNotificationChannel(
          employeeAlertChannel,
          employeeAlertChannelName,
          description: 'New employee inbox alerts',
          importance: Importance.high,
          playSound: true,
          enableVibration: true,
          showBadge: true,
        ),
      );
      final launch = await _plugin.getNotificationAppLaunchDetails();
      if (launch?.didNotificationLaunchApp == true)
        _receive(launch!.notificationResponse?.payload);
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<bool> requestPermission() async {
    if (!await initialize()) return false;
    final android = _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    if (android == null) return false;
    try {
      if (await android.areNotificationsEnabled() == true) {
        await _removeDuplicateTrayItems();
        return true;
      }
      if (!_permissionRequested) {
        _permissionRequested = true;
        return await android.requestNotificationsPermission() == true;
      }
    } catch (_) {}
    return false;
  }

  void activate(String session, void Function() onTap) {
    if (_session != null && _session != session) {
      _pending = null;
      ledger.clear();
    }
    _session = session;
    _active = true;
    _onTap = onTap;
  }

  void pause(String? session) {
    if (_session != session) return;
    _active = false;
    _onTap = null;
  }

  void _receive(String? payload) {
    final hint = EmployeeAlertHint.fromPayload(payload);
    if (hint == null) return;
    _pending = hint;
    if (_active) _onTap?.call();
  }

  EmployeeAlertHint? takePending(String? session) {
    if (!_active || session == null || _session != session) return null;
    final hint = _pending;
    _pending = null;
    return hint;
  }

  /// If FCM's automatic background tray item arrives after a local foreground
  /// alert, retain the FCM item and remove the same-tag local duplicate on
  /// resume. Foreground duplication is prevented before delivery by ledger.
  Future<void> _removeDuplicateTrayItems() async {
    try {
      final active = await _plugin.getActiveNotifications();
      final providerTags = active
          .where((n) => n.id == 0 && n.tag?.startsWith('sde-inbox-') == true)
          .map((n) => n.tag)
          .toSet();
      for (final n in active) {
        if (n.id != null && n.id != 0 && providerTags.contains(n.tag)) {
          await _plugin.cancel(id: n.id!, tag: n.tag);
        }
      }
    } catch (_) {}
  }

  Future<void> show(String session, EmployeeAlertHint hint, int count) async {
    if (!_active || session != _session || !await initialize()) return;
    if (!_active || session != _session) return;
    var id = hint.notificationId;
    try {
      final active = await _plugin.getActiveNotifications();
      if (active.any((n) => n.tag == hint.tag)) return;
      final ids = active.map((n) => n.id).toSet();
      while (ids.contains(id)) {
        id = id == 0x7fffffff ? 1 : id + 1;
      }
    } catch (_) {}
    if (!_active || session != _session) return;
    try {
      await _plugin.show(
        id: id,
        title: 'Smart Developer ERP',
        body: count > 1
            ? 'You have $count new notifications.'
            : 'You have a new notification.',
        notificationDetails: NotificationDetails(
          android: AndroidNotificationDetails(
            employeeAlertChannel,
            employeeAlertChannelName,
            channelDescription: 'New employee inbox alerts',
            importance: Importance.high,
            priority: Priority.high,
            playSound: true,
            enableVibration: true,
            visibility: NotificationVisibility.private,
            tag: hint.tag,
            onlyAlertOnce: true,
            icon: 'ic_sde_notification',
            category: AndroidNotificationCategory.message,
          ),
        ),
        payload: hint.payload,
      );
      if (!_active || session != _session) {
        await _plugin.cancel(id: id, tag: hint.tag);
      }
    } catch (_) {}
  }

  Future<void> signOut() async {
    _active = false;
    _session = null;
    _onTap = null;
    _pending = null;
    ledger.clear();
    if (await initialize()) {
      try {
        await _plugin.cancelAll();
      } catch (_) {}
    }
    // Initialization may consume an old native launch payload while signing
    // out. Never deliver that pending tap into a later signed-in account.
    _pending = null;
  }
}
