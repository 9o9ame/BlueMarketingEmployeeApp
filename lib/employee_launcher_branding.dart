import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:http/http.dart' as http;

import 'employee_alerts.dart';

/// Only bundled, reviewed artwork can be selected as Android launcher icons.
/// Downloaded artwork is used only inside the app.
const employeeLauncherIcons = {
  'default',
  'erp_dashboard',
  'smart_buildings',
  'erp_network',
};
const employeeLauncherChannel = MethodChannel('smart_erp/launcher_branding');
const employeeMediaChannel = MethodChannel('smart_erp/branding_media');
const employeeMediaSlots = ['logo', 'high', 'medium', 'normal', 'error'];

String? _sha(dynamic value) =>
    value is String && RegExp(r'^[a-f0-9]{64}$').hasMatch(value) ? value : null;

class EmployeeBrandAsset {
  const EmployeeBrandAsset(this.slot, this.url, this.version, this.channelId);
  final String slot, version;
  final Uri url;
  final String? channelId;

  static EmployeeBrandAsset? parse(String slot, dynamic raw, Uri endpoint) {
    if (!employeeMediaSlots.contains(slot) || raw is! Map) return null;
    final version = _sha(raw['sha256'] ?? raw['version']);
    final otherHash = raw['sha256'] != null && raw['version'] != null
        ? _sha(raw['version'])
        : version;
    final value = raw['url'];
    if (version == null || otherHash != version || value is! String)
      return null;
    final relative = Uri.tryParse(value);
    if (relative == null) return null;
    final uri = endpoint.resolveUri(relative);
    if (uri.scheme != 'https' ||
        uri.host != endpoint.host ||
        uri.port != endpoint.port ||
        uri.userInfo.isNotEmpty ||
        uri.hasQuery ||
        uri.hasFragment ||
        uri.path != '/api/v1/mobile/app-branding/assets/$slot/$version') {
      return null;
    }
    final priority = slot != 'logo' && slot != 'error';
    final channelId = raw['channel_id'];
    final expected =
        'smart_developer_erp_priority_${slot}_${version.substring(0, 12)}';
    if (priority && channelId != expected) return null;
    return EmployeeBrandAsset(slot, uri, version, priority ? expected : null);
  }

  int get maxBytes => slot == 'logo' ? 2 * 1024 * 1024 : 1024 * 1024;
  bool validMime(String mime) => slot == 'logo'
      ? mime == 'image/png'
      : const ['audio/mpeg', 'audio/ogg'].contains(mime);
}

/// Fetches only publicly published immutable assets from the fixed API origin.
/// A checked hash, MIME, byte ceiling and native private cache prevent
/// accidental redirects, partial audio, mutable channel sounds or huge images.
/// A bad/old server response leaves existing usable artwork untouched.
class EmployeeLauncherBranding extends ChangeNotifier {
  EmployeeLauncherBranding(
    String host, {
    http.Client? client,
    MethodChannel channel = employeeLauncherChannel,
    MethodChannel mediaChannel = employeeMediaChannel,
    bool? supported,
    void Function(Map<String, String>, Map<String, String>)? onTones,
  }) : _url = Uri.tryParse(
         '${host.replaceFirst(RegExp(r'/$'), '')}/api/v1/mobile/app-branding',
       ),
       _client = client ?? http.Client(),
       _channel = channel,
       _media = mediaChannel,
       _onTones = onTones ?? EmployeeNativeAlerts.instance.setCustomTones,
       _supported =
           supported ??
           (!kIsWeb && defaultTargetPlatform == TargetPlatform.android);

  final Uri? _url;
  final http.Client _client;
  final MethodChannel _channel, _media;
  final bool _supported;
  final void Function(Map<String, String>, Map<String, String>) _onTones;
  final Map<String, String> _versions = {}, _channels = {}, _toneUris = {};
  Uint8List? _logo;
  Uint8List? get logo => _logo;
  bool _closed = false, _cacheLoaded = false;
  Future<void>? _refreshing;

  Future<void> refresh() {
    if (_closed ||
        !_supported ||
        _url?.scheme != 'https' ||
        _url!.userInfo.isNotEmpty)
      return Future.value();
    return _refreshing ??= _refresh().whenComplete(() => _refreshing = null);
  }

  /// Always read the Android private cache before network access. Persisted
  /// sounds are playable by the OS even after process death, and the logo
  /// reappears on the cold splash while the network refresh is underway.
  Future<void> _loadCached() async {
    if (_cacheLoaded) return;
    _cacheLoaded = true;
    try {
      final cached = await _media.invokeMapMethod<String, dynamic>(
        'loadBrandingCache',
        {'origin': _url!.origin},
      );
      if (_closed || cached == null) return;
      final bytes = cached['logo'];
      final version = _sha(cached['logo_version']);
      if (bytes is Uint8List &&
          version != null &&
          bytes.length <= 2 * 1024 * 1024 &&
          sha256.convert(bytes).toString() == version) {
        _logo = bytes;
        _versions['logo'] = version;
        notifyListeners();
      }
      for (final slot in ['high', 'medium', 'normal', 'error']) {
        final value = cached[slot];
        if (value is! Map) continue;
        final hash = _sha(value['version']);
        if (hash == null) continue;
        if (slot != 'error' && !_acceptReady(slot, hash, value)) continue;
        _versions[slot] = hash;
      }
      _publishTones();
    } catch (_) {
      // Native bridge may be unavailable on a test/old scaffold.
    }
  }

  bool _acceptReady(String slot, String hash, Map value) {
    final channel =
        'smart_developer_erp_priority_${slot}_${hash.substring(0, 12)}';
    final uri = Uri.tryParse(value['uri']?.toString() ?? '');
    if (value['channel_id'] != channel ||
        uri == null ||
        uri.scheme != 'content' ||
        !uri.host.endsWith('.sde-branding') ||
        uri.path != '/tones/$hash' ||
        uri.hasQuery ||
        uri.hasFragment ||
        uri.userInfo.isNotEmpty)
      return false;
    _channels[slot] = channel;
    _toneUris[slot] = uri.toString();
    return true;
  }

  void _publishTones() {
    if (!_closed)
      _onTones(
        Map<String, String>.unmodifiable(_channels),
        Map<String, String>.unmodifiable(_toneUris),
      );
  }

  Future<Uint8List?> _download(
    Uri url,
    int maxBytes,
    String? expectedMime, {
    EmployeeBrandAsset? asset,
  }) async {
    final request = http.Request('GET', url)
      ..followRedirects = false
      ..headers['Accept'] = expectedMime ?? 'image/png,audio/mpeg,audio/ogg';
    final response = await _client
        .send(request)
        .timeout(const Duration(seconds: 8));
    final mime = (response.headers['content-type'] ?? '')
        .split(';')
        .first
        .trim()
        .toLowerCase();
    if (response.statusCode != 200 ||
        (response.contentLength ?? 0) > maxBytes ||
        (expectedMime != null && mime != expectedMime) ||
        (asset != null && !asset.validMime(mime))) {
      // Cancel rather than downloading arbitrary oversized/untrusted payloads.
      await response.stream.listen((_) {}).cancel();
      return null;
    }
    final bytes = BytesBuilder(copy: false);
    await for (final part in response.stream.timeout(
      const Duration(seconds: 8),
    )) {
      if (bytes.length + part.length > maxBytes) return null;
      bytes.add(part);
    }
    if (bytes.isEmpty) return null;
    final complete = bytes.takeBytes();
    if (asset != null) {
      if (sha256.convert(complete).toString() != asset.version) return null;
      if (_closed) return null;
      // The native layer independently verifies the bytes and decodability
      // before storing a stable ContentProvider URI/channel. No registration
      // readiness is advertised until that operation succeeds.
      final ready = await _media.invokeMapMethod<String, dynamic>(
        'installBrandingAsset',
        {
          'origin': _url!.origin,
          'slot': asset.slot,
          'version': asset.version,
          'mime': mime,
          'bytes': complete,
          'channel_id': asset.channelId,
        },
      );
      if (_closed ||
          ready == null ||
          ready['version'] != asset.version ||
          (asset.channelId != null &&
              !_acceptReady(asset.slot, asset.version, ready)))
        return null;
    }
    return complete;
  }

  Future<void> _syncSlot(String slot, dynamic raw) async {
    if (_closed) return;
    if (raw == null) {
      await _media.invokeMethod<bool>('resetBrandingAsset', {
        'origin': _url!.origin,
        'slot': slot,
      });
      _versions.remove(slot);
      if (slot == 'logo' && _logo != null) {
        _logo = null;
        if (!_closed) notifyListeners();
      }
      _channels.remove(slot);
      _toneUris.remove(slot);
      return;
    }
    final asset = EmployeeBrandAsset.parse(slot, raw, _url!);
    if (asset == null || asset.version == _versions[slot]) return;
    final bytes = await _download(
      asset.url,
      asset.maxBytes,
      null,
      asset: asset,
    );
    if (bytes == null || _closed) return;
    _versions[slot] = asset.version;
    if (slot == 'logo') {
      _logo = bytes;
      notifyListeners();
    }
  }

  Future<void> _refresh() async {
    await _loadCached();
    try {
      final bytes = await _download(_url!, 64 * 1024, 'application/json');
      if (_closed || bytes == null) return;
      final decoded = jsonDecode(utf8.decode(bytes));
      if (decoded is! Map || decoded['status'] != true) return;
      final data = decoded['data'];
      if (data is! Map) return;
      final icon = data['launcher_icon'];
      if (icon is String && employeeLauncherIcons.contains(icon)) {
        try {
          await _channel.invokeMethod<bool>('applyLauncherIcon', icon);
        } catch (_) {}
      }
      // An explicitly null descriptor resets an asset; a missing key from an
      // older backend or malformed descriptor never resets existing media.
      final values = <String, dynamic>{
        if (data.containsKey('logo')) 'logo': data['logo'],
      };
      final sounds = data['sounds'];
      if (sounds is Map) {
        for (final slot in ['high', 'medium', 'normal', 'error']) {
          if (sounds.containsKey(slot)) values[slot] = sounds[slot];
        }
      }
      for (final entry in values.entries) {
        try {
          await _syncSlot(entry.key, entry.value);
        } catch (_) {
          // The last verified asset remains usable if installing fails.
        }
      }
      _publishTones();
    } catch (_) {
      // Old server or network outage does not block authentication.
    }
  }

  void close() {
    _closed = true;
    _client.close();
    dispose();
  }
}

/// Internal brand logos share a single refreshed value across splash, login,
/// drawer and other logo placements, with the bundled artwork as fallback.
class EmployeeBrandingMedia
    extends InheritedNotifier<EmployeeLauncherBranding> {
  const EmployeeBrandingMedia({
    super.key,
    required EmployeeLauncherBranding branding,
    required super.child,
  }) : super(notifier: branding);

  static Uint8List? logoOf(BuildContext context) => context
      .dependOnInheritedWidgetOfExactType<EmployeeBrandingMedia>()
      ?.notifier
      ?.logo;
}

/// Refresh on process start/reopen and every two minutes while foregrounded.
/// A force-stopped or closed app continues using the last ready native tones;
/// the next opening/resume fetches the newly published selection.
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
  Widget build(BuildContext context) =>
      EmployeeBrandingMedia(branding: widget.branding, child: widget.child);
}
