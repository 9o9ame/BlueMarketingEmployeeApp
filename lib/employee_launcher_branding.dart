import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:http/http.dart' as http;

/// Only bundled, reviewed artwork can be selected. Unknown settings or an
/// unavailable API must leave the last native launcher selection untouched.
const employeeLauncherIcons = {
  'default',
  'erp_dashboard',
  'smart_buildings',
  'erp_network',
};

const employeeLauncherChannel = MethodChannel('smart_erp/launcher_branding');

class EmployeeLauncherBranding {
  EmployeeLauncherBranding(
    String host, {
    http.Client? client,
    MethodChannel channel = employeeLauncherChannel,
    bool? supported,
  }) : _url = Uri.tryParse(
         '${host.replaceFirst(RegExp(r'/$'), '')}/api/v1/mobile/app-branding',
       ),
       _client = client ?? http.Client(),
       _channel = channel,
       _supported =
           supported ??
           (!kIsWeb && defaultTargetPlatform == TargetPlatform.android);

  final Uri? _url;
  final http.Client _client;
  final MethodChannel _channel;
  final bool _supported;
  bool _closed = false;
  Future<void>? _refreshing;

  /// Runs independently of login/dashboard state. No auth token is read or
  /// sent; there are no session side-effects or errors on the login screen.
  Future<void> refresh() {
    if (_closed || !_supported || _url?.scheme != 'https') {
      return Future.value();
    }
    return _refreshing ??= _refresh().whenComplete(() => _refreshing = null);
  }

  Future<void> _refresh() async {
    try {
      final request = http.Request('GET', _url!)
        ..followRedirects = false
        ..headers['Accept'] = 'application/json'
        ..headers['Cache-Control'] = 'no-cache';
      final response = await http.Response.fromStream(
        await _client.send(request).timeout(const Duration(seconds: 8)),
      ).timeout(const Duration(seconds: 8));
      if (_closed || response.statusCode != 200) return;
      final decoded = jsonDecode(response.body);
      if (decoded is! Map || decoded['status'] != true) return;
      final data = decoded['data'];
      if (data is! Map) return;
      final icon = data['launcher_icon'];
      if (icon is! String || !employeeLauncherIcons.contains(icon)) return;
      // Android PackageManager persists enabled component state across process
      // restarts. Native apply is idempotent; it also repairs interrupted
      // pre-Android-13 switches. No reset on network/validation/plugin failure.
      await _channel.invokeMethod<bool>('applyLauncherIcon', icon);
    } catch (_) {
      // Missing plugin, older backend or network outage is intentionally silent.
    }
  }

  void close() {
    _closed = true;
    _client.close();
  }
}

/// Refresh on process start/reopen and every two minutes while foregrounded.
/// Android cannot reliably run background polling after a force-stop; the next
/// opening/resume always checks the explicitly configured global setting.
class EmployeeLauncherBrandingScope extends StatefulWidget {
  const EmployeeLauncherBrandingScope({
    super.key,
    required this.branding,
    required this.child,
    this.interval = const Duration(minutes: 2),
  });
  final EmployeeLauncherBranding branding;
  final Widget child;
  final Duration interval;

  @override
  State<EmployeeLauncherBrandingScope> createState() =>
      _EmployeeLauncherBrandingScopeState();
}

class _EmployeeLauncherBrandingScopeState
    extends State<EmployeeLauncherBrandingScope>
    with WidgetsBindingObserver {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _resume();
  }

  void _resume() {
    unawaited(widget.branding.refresh());
    _timer?.cancel();
    _timer = Timer.periodic(widget.interval, (_) {
      unawaited(widget.branding.refresh());
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _resume();
    } else if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.detached) {
      _timer?.cancel();
      _timer = null;
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    widget.branding.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
