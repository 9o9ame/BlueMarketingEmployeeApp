import 'dart:async';
import 'dart:typed_data';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'biometric_unlock.dart';
import 'remembered_accounts.dart';
import 'crm_screens.dart';
import 'stock_screens.dart';
import 'labour_screens.dart';
import 'approval_screens.dart';
import 'project_reports.dart';
import 'premium_design.dart';
import 'employee_feedback.dart';
import 'employee_motion.dart';
import 'employee_glass.dart';
import 'employee_task_clock.dart';
import 'employee_scope.dart';
import 'employee_profile.dart';
import 'employee_session_guard.dart';

import 'package:flutter/services.dart';

import 'employee_launcher_branding.dart';
import 'employee_attendance.dart';
import 'employee_alerts.dart';
import 'employee_inbox_sync.dart';

const apiHost = String.fromEnvironment(
  'API_BASE_URL',
  defaultValue: 'https://dev.bluemarketing.com.pk',
);
const tokenStorage = FlutterSecureStorage();
const tokenKey = 'bm_access_token';
const biometricFlagKey = 'bm_biometric_enabled';
const rememberedEmailKey = 'bm_remembered_email';
const rememberedProjectKey = 'bm_session_project';
const tokenHostKey = 'bm_session_host';

class ApiRequestException implements Exception {
  const ApiRequestException(this.statusCode, this.message);
  final int statusCode;
  final String message;
  @override
  String toString() => message;
}

Map<String, dynamic> objectOf(dynamic raw) => raw is Map
    ? raw.map((key, value) => MapEntry(key.toString(), value))
    : <String, dynamic>{};
List<dynamic> listOf(dynamic raw) => raw is List ? raw : <dynamic>[];
int? numberOf(dynamic raw) => raw is int ? raw : int.tryParse(raw.toString());

class ApiClient {
  ApiClient(this.host, {http.Client? httpClient})
    : client = httpClient ?? http.Client();
  final String host;
  final http.Client client;
  String? token;
  bool sessionClosing = false;
  void Function(String)? onUnauthorized;
  Future<void> _deviceRegistration = Future.value();
  String? _avatarSession, _avatarKey;
  Future<Uint8List?>? _avatarFuture;
  int _avatarRevision = 0;

  void invalidateAvatar() {
    _avatarRevision++;
    _avatarSession = null;
    _avatarKey = null;
    _avatarFuture = null;
  }

  /// Request only the one authenticated same-origin profile image endpoint.
  /// No token is ever attached to arbitrary avatar URLs or redirects. Cache
  /// lives in the current API client/session only, never global image cache.
  Future<Uint8List?> profileAvatar(Map<String, dynamic> user) {
    final session = token;
    final raw = user['avatar_url']?.toString() ?? '';
    if (session == null || sessionClosing || raw.isEmpty)
      return Future.value(null);
    final base = Uri.tryParse(host), candidate = Uri.tryParse(raw);
    if (base == null || candidate == null || base.scheme != 'https')
      return Future.value(null);
    final uri = base.resolveUri(candidate);
    if (uri.scheme != 'https' ||
        uri.host != base.host ||
        uri.port != base.port ||
        uri.userInfo.isNotEmpty ||
        uri.path != '/api/v1/mobile/profile/avatar')
      return Future.value(null);
    final key = '${user['id']}|${user['avatar']}|$_avatarRevision|$uri';
    if (_avatarSession == session && _avatarKey == key && _avatarFuture != null)
      return _avatarFuture!;
    _avatarSession = session;
    _avatarKey = key;
    final version = _avatarRevision;
    _avatarFuture = () async {
      try {
        final request = http.Request('GET', uri)
          ..followRedirects = false
          ..headers['Accept'] = 'image/jpeg,image/png,image/webp'
          ..headers['Authorization'] = 'Bearer $session';
        final response = await client
            .send(request)
            .timeout(const Duration(seconds: 20));
        if (response.statusCode != 200 ||
            !(response.headers['content-type'] ?? '').startsWith('image/')) {
          await response.stream.drain<void>();
          return null;
        }
        final bytes = BytesBuilder(copy: false);
        await for (final part in response.stream.timeout(
          const Duration(seconds: 15),
        )) {
          if (bytes.length + part.length > 5 * 1024 * 1024) return null;
          bytes.add(part);
        }
        if (token != session || sessionClosing || version != _avatarRevision)
          return null;
        return bytes.takeBytes();
      } catch (_) {
        return null;
      }
    }();
    return _avatarFuture!;
  }

  Future<Map<String, dynamic>> updateOwnProfile(
    String name,
    Uint8List? photo,
    String? filename, {
    String? gender,
    String? phoneNumber,
  }) async {
    final uri = Uri.parse(
      '${host.replaceFirst(RegExp(r'/$'), '')}/api/v1/mobile/profile',
    );
    if (uri.scheme != 'https' || token == null || sessionClosing)
      throw const FormatException('Sign in securely to update your profile.');
    final session = token;
    final request = http.MultipartRequest('POST', uri)
      ..followRedirects = false
      ..headers['Accept'] = 'application/json'
      ..headers['Authorization'] = 'Bearer $session';
    request.fields['name'] = name;
    if (gender != null) request.fields['gender'] = gender;
    if (phoneNumber != null) request.fields['phone_number'] = phoneNumber;
    if (photo != null && filename != null)
      request.files.add(
        http.MultipartFile.fromBytes('avatar', photo, filename: filename),
      );
    final response = await http.Response.fromStream(
      await client.send(request).timeout(const Duration(seconds: 30)),
    );
    _checkUnauthorized(response, session);
    return _decode(response);
  }

  /// Serialize registrations across dashboard instances and prevent new device
  /// registrations once a root logout has begun.
  Future<void> registerDevice(String deviceToken, String session) {
    final job = _deviceRegistration.catchError((Object _) {}).then((_) async {
      if (sessionClosing || token != session) return;
      await call(
        'POST',
        'devices',
        data: {
          'token': deviceToken,
          'platform': 'android',
          'notification_channel_version': 2,
          'sound_channels': EmployeeNativeAlerts.instance.soundChannels.value,
        },
      );
    });
    _deviceRegistration = job;
    return job;
  }

  Future<void> waitForDeviceRegistration() =>
      _deviceRegistration.catchError((Object _) {});

  void _checkUnauthorized(http.Response response, String? session) {
    if (response.statusCode == 401 &&
        session != null &&
        session == token &&
        !sessionClosing)
      onUnauthorized?.call(session);
  }

  Future<Map<String, dynamic>> call(
    String method,
    String endpoint, {
    Map<String, dynamic>? data,
    Map<String, String>? query,
  }) async {
    if (!host.startsWith('https://')) {
      throw const FormatException(
        'Set HTTPS API_BASE_URL to use the live app.',
      );
    }
    final base = host.replaceFirst(RegExp(r'/$'), '');
    final uri = Uri.parse('$base/api/v1/mobile/$endpoint')
        .replace(queryParameters: query);
    final request = http.Request(method, uri)
      ..headers['Accept'] = 'application/json'
      ..headers['Content-Type'] = 'application/json';
    final requestToken = endpoint == 'auth/login' ? null : token;
    if (requestToken != null)
      request.headers['Authorization'] = 'Bearer $requestToken';
    if (data != null) request.body = jsonEncode(data);
    final response = await http.Response.fromStream(
      await client.send(request).timeout(const Duration(seconds: 30)),
    );
    if (endpoint != 'auth/me' && endpoint != 'auth/logout') {
      _checkUnauthorized(response, requestToken);
    }
    final decoded = _decode(response);
    if (endpoint == 'tasks' ||
        RegExp(r'^tasks/\d+(?:/(?:timer|status))?$').hasMatch(endpoint)) {
      EmployeeTaskReceipt.stamp(decoded);
    }
    return decoded;
  }

  Future<Map<String, dynamic>> multipart(
    String endpoint,
    Map<String, dynamic> data,
    String path,
  ) async {
    if (!host.startsWith('https://'))
      throw const FormatException(
        'Set HTTPS API_BASE_URL to use the live app.',
      );
    final base = host.replaceFirst(RegExp(r'/$'), '');
    final request = http.MultipartRequest(
      'POST',
      Uri.parse('$base/api/v1/mobile/$endpoint'),
    )..headers['Accept'] = 'application/json';
    final requestToken = token;
    if (requestToken != null)
      request.headers['Authorization'] = 'Bearer $requestToken';
    request.fields.addAll(data.map((k, v) => MapEntry(k, v.toString())));
    request.files.add(await http.MultipartFile.fromPath('attachment', path));
    final response = await http.Response.fromStream(
      await client.send(request).timeout(const Duration(seconds: 30)),
    );
    _checkUnauthorized(response, requestToken);
    return _decode(response);
  }

  Map<String, dynamic> _decode(http.Response response) {
    dynamic decoded;
    try {
      decoded = jsonDecode(response.body);
    } catch (_) {
      throw ApiRequestException(
        response.statusCode,
        'Invalid server response. Please try again.',
      );
    }

    if (decoded is! Map) {
      throw const FormatException('Invalid API response.');
    }
    final result = objectOf(decoded);
    if (response.statusCode >= 400 || result['status'] == false) {
      throw ApiRequestException(
        response.statusCode,
        [
          result['message']?.toString() ?? 'Request failed',
          ...objectOf(result['errors']).values
              .expand((v) => listOf(v))
              .map((e) => e.toString()),
        ].toSet().join('\n'),
      );
    }
    return result;
  }

  void close() {
    invalidateAvatar();
    client.close();
  }
}

class ModuleLink {
  const ModuleLink(
    this.title,
    this.route,
    this.icon,
    this.permissions, {
    this.needsProject = true,
  });
  final String title;
  final String route;
  final IconData icon;
  final Set<String> permissions;
  final bool needsProject;
}

const modules = <ModuleLink>[
  ModuleLink('CRM Leads', 'crm/leads', Icons.people_alt_outlined, {
    'read lead',
  }),
  ModuleLink('CRM Summary', 'crm/summary', Icons.insights_outlined, {
    'read lead',
  }),
  ModuleLink('Labour', 'attendance/labour', Icons.engineering_outlined, {
    'read labour',
    'read attendance',
  }),
  ModuleLink('Stock Workspace', 'stock/entries', Icons.inventory_2_outlined, {
    'read stock',
    'view inventory',
  }),
  ModuleLink('Stock Items', 'stock/items', Icons.category_outlined, {
    'read stock',
    'view inventory',
  }),
  ModuleLink('Stock Report', 'stock/report', Icons.bar_chart_outlined, {
    'read stock',
    'view inventory',
  }),
  ModuleLink('Project Reports', 'reports/projects', Icons.apartment_outlined, {
    'read project',
    'view project report',
  }),
  ModuleLink(
    'Inventory Report',
    'reports/inventory',
    Icons.analytics_outlined,
    {'view inventory', 'read stock'},
  ),
  ModuleLink('Approvals', 'approvals/', Icons.task_alt_outlined, {
    'direct-update',
  }, needsProject: false),
];

List<ModuleLink> allowedModules(
  Set<String> permissions, {
  bool superadmin = false,
}) => modules
    .where(
      (module) => superadmin || module.permissions.any(permissions.contains),
    )
    .toList();

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  EmployeeNativeAlerts.instance.initialize();
  runApp(
    EmployeeLauncherBrandingScope(
      branding: EmployeeLauncherBranding(apiHost),
      child: const BlueMarketingLiveApp(),
    ),
  );
}

class BlueMarketingLiveApp extends StatefulWidget {
  const BlueMarketingLiveApp({
    super.key,
    this.apiClient,
    this.storage = tokenStorage,
    this.biometricUnlock,
  });
  final ApiClient? apiClient;
  final FlutterSecureStorage storage;
  final BiometricUnlock? biometricUnlock;
  @override
  State<BlueMarketingLiveApp> createState() => _BlueMarketingLiveAppState();
}

class _BlueMarketingLiveAppState extends State<BlueMarketingLiveApp>
    with WidgetsBindingObserver {
  late final ApiClient api = widget.apiClient ?? ApiClient(apiHost);
  FlutterSecureStorage get storage => widget.storage;
  GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();
  String? _lockedToken;
  final _lockedPush = EmployeeLockedPushBridge();
  bool _privacyCovered = false, _coldLaunch = true, _backgrounded = false;
  bool get _locked => _lockedToken != null;

  Map<String, dynamic>? profile;
  String? error;
  int? projectId;
  bool loading = true;
  bool biometricsEnabled = false;
  bool projectChosen = false;
  String? rememberedEmail;
  List<String> savedAccounts = const [];
  late final accountVault = RememberedAccounts(storage);
  late final biometric = widget.biometricUnlock ?? BiometricUnlock();
  bool _biometricPromptInProgress = false;
  bool _restoreFailed = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    api.onUnauthorized = (session) {
      if (mounted && api.token == session && !api.sessionClosing) {
        unawaited(_invalidateExpiredToken());
      }
    };
    restore();
  }

  Future<bool> _verifyOnDevice() async {
    if (_biometricPromptInProgress) {
      return false;
    }
    _biometricPromptInProgress = true;
    try {
      return await EmployeeSystemDialogGuard.run(biometric.verify);
    } finally {
      _biometricPromptInProgress = false;
    }
  }

  void _lockWorkspace() {
    if (!mounted || api.token == null || api.sessionClosing || profile == null)
      return;
    final session = api.token!;
    setState(() {
      _lockedToken = session;
      api.token = null;
      api.invalidateAvatar();
      profile = null;
      projectId = null;
      projectChosen = false;
      _restoreFailed = false;
      loading = false;
      error = null;
      // Recreate the route stack rather than leaving a sensitive dialog,
      // settings screen or task detail behind the locked login.
      navigatorKey = GlobalKey<NavigatorState>();
      _coldLaunch = false;
    });
    EmployeeNativeAlerts.instance.pause(session);
    unawaited(_lockedPush.start(session));
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    switch (state) {
      case AppLifecycleState.inactive:
        if (mounted) setState(() => _privacyCovered = true);
        break;
      case AppLifecycleState.hidden:
      case AppLifecycleState.paused:
      case AppLifecycleState.detached:
        _backgrounded = true;
        if (mounted) setState(() => _privacyCovered = true);
        if (!EmployeeSystemDialogGuard.active && !_biometricPromptInProgress) {
          _lockWorkspace();
        }
        break;
      case AppLifecycleState.resumed:
        _backgrounded = false;
        if (mounted) setState(() => _privacyCovered = false);
        break;
    }
  }

  void setProfile(Map<String, dynamic> data, {int? restoredProject}) {
    profile = data;
    final projects = listOf(data['projects']);
    if (!EmployeeSupervision.canSwitchProject(data)) {
      final selected = numberOf(data['selected_project_id']);
      projectId =
          projects.map(objectOf).any((p) => numberOf(p['id']) == selected)
          ? selected
          : projects.isNotEmpty
          ? numberOf(objectOf(projects.first)['id'])
          : null;
      projectChosen = true;
      return;
    }
    // Restore a previously selected project only if the current server
    // profile still authorizes it. First login still requires a project choice.
    final allowed =
        restoredProject != null &&
        projects.map(objectOf).any((p) => numberOf(p['id']) == restoredProject);
    projectChosen = allowed || projects.length <= 1;
    projectId = allowed
        ? restoredProject
        : projectChosen && projects.isNotEmpty
        ? numberOf(objectOf(projects.first)['id'])
        : null;
  }

  Future<void> chooseProject(int id) async {
    final allowed = listOf(profile?['projects'])
        .map(objectOf)
        .any((project) => numberOf(project['id']) == id);
    if (!allowed ||
        (projectChosen &&
            id != projectId &&
            !EmployeeSupervision.canSwitchProject(profile ?? const {}))) {
      return;
    }
    setState(() {
      projectId = id;
      projectChosen = true;
    });
    try {
      await storage.write(key: rememberedProjectKey, value: '$id');
    } catch (_) {
      // An optional project preference never prevents live access.
    }
  }

  Future<Map<String, dynamic>> saveOwnProfile(
    String name,
    String gender,
    String phoneNumber,
    Uint8List? photo,
    String? filename,
  ) async {
    final session = api.token;
    if (session == null || api.sessionClosing || profile == null)
      throw const FormatException('Sign in to update your profile.');
    final response = await api.updateOwnProfile(
      name.trim(),
      photo,
      filename,
      gender: gender,
      phoneNumber: phoneNumber,
    );
    if (!mounted || session != api.token || api.sessionClosing)
      throw const FormatException('Session changed. Sign in and retry.');
    final updated = objectOf(objectOf(response['data'])['user']);
    final previous = objectOf(profile?['user']);
    if (updated.isEmpty || numberOf(updated['id']) != numberOf(previous['id']))
      throw const FormatException(
        'Profile response was invalid. Refresh your session.',
      );
    api.invalidateAvatar();
    setState(
      () => profile = {
        ...profile!,
        'user': {...previous, ...updated},
      },
    );
    return objectOf(profile?['user']);
  }

  Future<void> changeOwnPassword(
    String current,
    String password,
    String confirmation,
  ) async {
    final session = api.token;
    final user = objectOf(profile?['user']);
    final email = user['email']?.toString() ?? rememberedEmail;
    if (session == null || api.sessionClosing || email == null || email.isEmpty)
      throw const FormatException('Sign in to change your password.');
    // Revoke the old device credential BEFORE mutation so interrupted requests
    // cannot leave a stale reusable biometric password. Other saved accounts
    // are untouched. The active server bearer remains valid.
    await accountVault.clearPassword(email);
    if (!mounted || api.token != session || api.sessionClosing)
      throw const FormatException('Session changed. Sign in and retry.');
    setState(() => biometricsEnabled = false);
    final response = await api.call(
      'POST',
      'profile/password',
      data: {
        'current_password': current,
        'password': password,
        'password_confirmation': confirmation,
      },
    );
    if (objectOf(response['data'])['password_changed'] != true)
      throw const FormatException(
        'Password change was not confirmed by the server.',
      );
    if (!mounted || api.token != session || api.sessionClosing)
      throw const FormatException('Session changed. Sign in again.');
  }

  Future<void> configureBiometrics(bool enabled) async {
    if (enabled) {
      final email = rememberedEmail;
      if (email == null || !await accountVault.hasPassword(email)) {
        throw Exception(
          'Sign in once with Remember for fingerprint selected to securely save your credential.',
        );
      }
      if (!await _verifyOnDevice()) {
        throw Exception('Fingerprint or face verification was not completed.');
      }
    }
    if (!enabled) {
      // Explicitly disabling biometric login destroys saved login passwords.
      await accountVault.clearPasswords();
    }
    await storage.write(key: biometricFlagKey, value: enabled ? '1' : '0');
    if (mounted) {
      setState(() {
        biometricsEnabled = enabled;
      });
    }
  }

  Future<void> _fetchCurrentUser() async {
    final response = await api.call('GET', 'auth/me');
    final selected = int.tryParse(
      await storage.read(key: rememberedProjectKey) ?? '',
    );
    setProfile(objectOf(response['data']), restoredProject: selected);
  }

  Future<void> _clearLocalSession() async {
    // Token removal precedes plugin/network work so a crash cannot restore an
    // explicitly revoked or invalid session.
    api.token = null;
    _lockedToken = null;
    _lockedPush.stop();
    api.invalidateAvatar();
    profile = null;
    projectId = null;
    projectChosen = false;
    _restoreFailed = false;
    await storage.delete(key: tokenKey);
    await storage.delete(key: tokenHostKey);
    await storage.delete(key: rememberedProjectKey);
    await EmployeePushBridge.clearDeviceAlerts();
    navigatorKey.currentState?.popUntil((route) => route.isFirst);
    if (mounted) {
      setState(() {
        profile = null;
        projectId = null;
        projectChosen = false;
        _restoreFailed = false;
      });
    }
  }

  Future<void> _invalidateExpiredToken() async {
    if (api.sessionClosing) return;
    api.sessionClosing = true;
    if (mounted) setState(() => loading = true);
    try {
      await api.waitForDeviceRegistration();
      await _clearLocalSession();
      error = 'Session expired or access revoked. Please sign in again.';
    } finally {
      api.sessionClosing = false;
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> _persistToken(String token) async {
    // Keep environment tokens separate: never send a saved staging token to
    // production (old installations without a host marker are migrated once).
    await storage.delete(key: rememberedProjectKey);
    await storage.write(key: tokenHostKey, value: api.host);
    await storage.write(key: tokenKey, value: token);
    api.invalidateAvatar();
    api.token = token;
    _lockedToken = null;
    _lockedPush.stop();
  }

  /// Revoke a locked old bearer only after a fresh credential login succeeded,
  /// and before replacing it in secure storage. A failed revoke keeps the
  /// workspace locked so another account cannot receive old push items.
  Future<void> _replaceLockedToken(
    String fresh, {
    required bool sameAccount,
  }) async {
    final old = _lockedToken;
    final remoteTap = EmployeePushBridge.pendingTap;
    final localTap = old == null
        ? null
        : EmployeeNativeAlerts.instance.pendingWhileLocked(old);
    if (old != null && old != fresh) {
      api.token = old;
      api.sessionClosing = true;
      try {
        await api.waitForDeviceRegistration();
        try {
          await api.call('POST', 'auth/logout');
        } on ApiRequestException catch (e) {
          if (e.statusCode != 401 && e.statusCode != 403) rethrow;
        }
        // Clear old inbox taps and registration before allowing another user
        // to bind FCM. A same-account biometric unlock does not use this path.
        await EmployeePushBridge.clearDeviceAlerts();
      } catch (_) {
        // Best effort revoke the just-issued unused token. Do not expose
        // workspace data or replace the saved locked session on failure.
        api.token = fresh;
        try {
          await api.call('POST', 'auth/logout');
        } catch (_) {}
        rethrow;
      } finally {
        api.token = null;
        api.sessionClosing = false;
      }
    }
    await _persistToken(fresh);
    // Preserve the tapped opaque hint only when credentials authenticated the
    // same remembered account. The new bearer still verifies the inbox row.
    if (sameAccount && old != null) {
      if (remoteTap != null && remoteTap.token == old) {
        EmployeePushBridge.pendingTap = (
          id: remoteTap.id,
          project: remoteTap.project,
          token: fresh,
        );
      } else if (localTap != null) {
        EmployeePushBridge.pendingTap = (
          id: localTap.id,
          project: localTap.project,
          token: fresh,
        );
      }
    }
  }

  Future<void> _loginFromVault(String email) async {
    // This private method MUST only be called after biometric verification.
    final password = await accountVault.passwordAfterBiometric(email);
    if (password == null || password.isEmpty) {
      throw const FormatException(
        'No biometric credential stored for this account. Enter its password once.',
      );
    }
    final response = await api.call(
      'POST',
      'auth/login',
      data: {'email': email, 'password': password},
    );
    final data = objectOf(response['data']);
    final token = data['token']?.toString();
    if (token == null || token.isEmpty) {
      throw const FormatException('Login token missing.');
    }
    await _replaceLockedToken(token, sameAccount: email == rememberedEmail);
    rememberedEmail = email;
    await storage.write(key: rememberedEmailKey, value: email);
    await accountVault.recordLogin(email);
    savedAccounts = await accountVault.list();
    biometricsEnabled =
        (await storage.read(key: biometricFlagKey)) == '1' &&
        await accountVault.hasPassword(email);
    setProfile(data);
  }

  Future<void> restore() async {
    if (mounted)
      setState(() {
        loading = true;
        _restoreFailed = false;
        error = null;
      });
    try {
      biometricsEnabled = (await storage.read(key: biometricFlagKey)) == '1';
      savedAccounts = await accountVault.list();
      rememberedEmail = await storage.read(key: rememberedEmailKey);
      rememberedEmail ??= savedAccounts.isEmpty ? null : savedAccounts.first;
      biometricsEnabled =
          biometricsEnabled &&
          rememberedEmail != null &&
          await accountVault.hasPassword(rememberedEmail!);
      final stored = await storage.read(key: tokenKey);
      final savedHost = await storage.read(key: tokenHostKey);
      if (stored != null && savedHost != null && savedHost != api.host) {
        await _clearLocalSession();
        return;
      }
      _lockedToken = stored;
      api.token = null;
      // A cold-open starts at the secure login/biometric unlock screen. No
      // authenticated data is fetched until the employee authenticates.
      if (stored == null) {
        await EmployeePushBridge.clearDeviceAlerts();
      } else {
        unawaited(_lockedPush.start(stored));
      }
    } on ApiRequestException catch (problem) {
      if (problem.statusCode == 401 || problem.statusCode == 403) {
        await _invalidateExpiredToken();
      } else {
        _restoreFailed = api.token != null;
        error = problem.message;
      }
    } catch (_) {
      _restoreFailed = api.token != null;
      error = 'Unable to restore the session. Check your connection and retry.';
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> retryBiometric([String? chosenEmail]) async {
    if (!biometricsEnabled &&
        !(chosenEmail != null &&
            (await storage.read(key: biometricFlagKey)) == '1' &&
            await accountVault.hasPassword(chosenEmail))) {
      setState(
        () => error = 'Enable fingerprint sign-in by choosing Remember for fingerprint at login.',
      );
      return;
    }
    final email =
        chosenEmail ??
        rememberedEmail ??
        (savedAccounts.isEmpty ? null : savedAccounts.first);
    if (email == null) {
      setState(
        () => error = 'No account saved. Sign in using your password first.',
      );
      return;
    }
    setState(() {
      loading = true;
      error = null;
    });
    try {
      if (!await _verifyOnDevice()) {
        error = 'Fingerprint verification was cancelled or failed.';
      } else if (_lockedToken != null &&
          (chosenEmail == null ||
              email.toLowerCase() == rememberedEmail?.toLowerCase())) {
        final locked = _lockedToken!;
        api.token = locked;
        try {
          await _fetchCurrentUser();
          await storage.write(key: tokenHostKey, value: api.host);
          _lockedToken = null;
          _lockedPush.stop();
        } on ApiRequestException catch (problem) {
          api.token = null;
          profile = null;
          if (problem.statusCode != 401 && problem.statusCode != 403) rethrow;
          // A revoked session cannot be resumed; an opt-in fingerprint can
          // perform a real sign-in using its previously protected credential.
          await _clearLocalSession();
          await _loginFromVault(email);
        } catch (_) {
          api.token = null;
          profile = null;
          rethrow;
        }
      } else {
        await _loginFromVault(email);
      }
    } on ApiRequestException catch (problem) {
      error = problem.message;
    } catch (problem) {
      error = '$problem';
    } finally {
      if (mounted) {
        setState(() => loading = false);
        if (_backgrounded && !EmployeeSystemDialogGuard.active)
          _lockWorkspace();
      }
    }
  }

  Future<void> selectSavedAccount(String email) async {
    // Use a saved credential only after biometric verification; the chooser
    // itself never reads or displays a password.
    if ((await storage.read(key: biometricFlagKey)) == '1' &&
        await accountVault.hasPassword(email)) {
      await retryBiometric(email);
    } else if (mounted) {
      setState(() {
        if (!_locked) rememberedEmail = email;
        error = 'Account selected. Use its password or Android Autofill to sign in.';
      });
    }
  }

  Future<void> login(String email, String password) async {
    Object? signInFailure;
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final cleanEmail = RememberedAccounts.normalized(email);
      final response = await api.call(
        'POST',
        'auth/login',
        data: {'email': cleanEmail, 'password': password},
      );
      final data = objectOf(response['data']);
      final token = data['token']?.toString();
      if (token == null || token.isEmpty) {
        throw const FormatException('Login token missing.');
      }
      final restoreProject = _locked && cleanEmail == rememberedEmail
          ? int.tryParse(await storage.read(key: rememberedProjectKey) ?? '')
          : null;
      await _replaceLockedToken(
        token,
        sameAccount: cleanEmail == rememberedEmail,
      );
      await storage.write(key: rememberedEmailKey, value: cleanEmail);
      rememberedEmail = cleanEmail;
      try {
        await accountVault.recordLogin(cleanEmail);
        savedAccounts = await accountVault.list();
      } catch (_) {
        // A storage failure must not invalidate a successful server login.
      }
      biometricsEnabled =
          (await storage.read(key: biometricFlagKey)) == '1' &&
          await accountVault.hasPassword(cleanEmail);
      setProfile(data, restoredProject: restoreProject);
    } catch (problem) {
      signInFailure = problem;
    } finally {
      if (mounted) {
        setState(() => loading = false);
        if (_backgrounded && !EmployeeSystemDialogGuard.active)
          _lockWorkspace();
        if (signInFailure != null)
          WidgetsBinding.instance.addPostFrameCallback((_) {
            final ctx = navigatorKey.currentContext;
            if (mounted && profile == null && ctx != null)
              EmployeeFeedback.failure(ctx, signInFailure!);
          });
      }
    }
  }

  Future<void> loginRemembered(
    String email,
    String password,
    bool remember,
  ) async {
    await login(email, password);
    final session = api.token;
    if (!remember || profile == null || session == null) {
      return;
    }
    // Never save passwords silently: this checkbox requires explicit opt-in,
    // and a successful device biometric prompt gates the first save.
    if (!await _verifyOnDevice() ||
        api.token != session ||
        api.sessionClosing) {
      return;
    }
    try {
      await accountVault.rememberPassword(email, password);
      await storage.write(key: biometricFlagKey, value: '1');
      if (mounted) {
        setState(() {
          biometricsEnabled = true;
        });
      }
    } catch (_) {
      // Login remains successful even if the optional vault write fails.
    }
  }

  Future<void> logout() async {
    if (api.sessionClosing) return;
    api.sessionClosing = true;
    final wasLocked = _locked;
    if (wasLocked) api.token = _lockedToken;
    setState(() => loading = true);
    Object? failure;
    try {
      // Block new registrations immediately and drain in-flight ones before
      // revoking the bearer. Successful server logout removes the usable
      // session and its push binding.
      await api.waitForDeviceRegistration();
      if (api.token != null) {
        try {
          await api.call('POST', 'auth/logout');
        } on ApiRequestException catch (problem) {
          if (problem.statusCode != 401 && problem.statusCode != 403) rethrow;
        }
      }
      await _clearLocalSession();
      error = null;
    } catch (problem) {
      // A network error is NOT proof of server revocation. Do not promise
      // that background push has stopped until logout is acknowledged.
      failure = problem;
    } finally {
      api.sessionClosing = false;
      if (wasLocked && _locked) api.token = null;
      if (mounted) {
        setState(() => loading = false);
        if (failure != null) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            final ctx = navigatorKey.currentContext;
            if (mounted && ctx != null)
              EmployeeFeedback.failure(
                ctx,
                'Could not sign out securely. Check your connection and retry.',
              );
          });
        }
      }
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    api.onUnauthorized = null;
    _lockedPush.stop();
    api.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
    navigatorKey: navigatorKey,
    title: employeeBrand,
    debugShowCheckedModeBanner: false,
    builder: (context, child) => Stack(
      fit: StackFit.expand,
      children: [
        const EmployeeGlassBackdrop(),
        if (child != null)
          ExcludeSemantics(
            excluding: _privacyCovered,
            child: IgnorePointer(ignoring: _privacyCovered, child: child),
          ),
        if (_privacyCovered)
          const Positioned.fill(
            child: ColoredBox(
              color: Color(0xFF0A234E),
              child: Center(child: BmLogo(size: 82)),
            ),
          ),
      ],
    ),
    theme: ThemeData(
      useMaterial3: true,
      fontFamily: 'Roboto',
      colorScheme: ColorScheme.fromSeed(seedColor: BmColors.blue).copyWith(
        primary: BmColors.blue,
        onPrimary: Colors.white,
        surface: EmployeeGlass.pearl,
        onSurface: BmColors.navy,
        onSurfaceVariant: BmColors.muted,
        error: EmployeeGlass.red,
        onError: Colors.white,
        primaryContainer: const Color(0xFFB9D9FD),
        onPrimaryContainer: BmColors.navy,
        secondaryContainer: const Color(0xFFD2E7FB),
        onSecondaryContainer: BmColors.navy,
      ),
      scaffoldBackgroundColor: Colors.transparent,
      canvasColor: EmployeeGlass.pearl,
      textTheme: ThemeData.light(useMaterial3: true).textTheme
          .apply(bodyColor: BmColors.navy, displayColor: BmColors.navy),
      iconTheme: const IconThemeData(color: BmColors.navy),
      dividerColor: const Color(0xFF9EB9D7),
      dialogTheme: DialogThemeData(
        backgroundColor: EmployeeGlass.pearl,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(28),
          side: const BorderSide(color: Colors.white, width: 2),
        ),
        titleTextStyle: const TextStyle(
          color: BmColors.navy,
          fontWeight: FontWeight.w900,
          fontSize: 23,
        ),
        contentTextStyle: const TextStyle(color: BmColors.navy, fontSize: 15),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: EmployeeGlass.pearl,
        surfaceTintColor: Colors.transparent,
        textStyle: const TextStyle(color: BmColors.navy),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: EmployeeGlass.pearl,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(32)),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: const Color(0xFFEAF4FF),
        selectedColor: const Color(0xFFB9D9FD),
        labelStyle: const TextStyle(
          fontFamily: 'Roboto',
          color: BmColors.navy,
          fontWeight: FontWeight.w700,
        ),
        secondaryLabelStyle: const TextStyle(
          fontFamily: 'Roboto',
          color: BmColors.navy,
          fontWeight: FontWeight.w800,
        ),
        side: const BorderSide(color: Color(0xFFA4BFDA)),
        shape: const StadiumBorder(),
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: Color(0xDAF1F8FF),
        surfaceTintColor: Colors.transparent,
        foregroundColor: BmColors.navy,
        systemOverlayStyle: SystemUiOverlayStyle.dark,
        elevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(
          fontFamily: 'Roboto',
          color: BmColors.navy,
          fontSize: 19,
          fontWeight: FontWeight.w800,
        ),
      ),
      cardTheme: CardThemeData(
        color: Color(0xE8F1F8FF),
        surfaceTintColor: Colors.transparent,
        elevation: 3,
        shadowColor: BmColors.navy.withValues(alpha: .10),
        margin: const EdgeInsets.symmetric(vertical: 5, horizontal: 7),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(19),
          side: const BorderSide(color: Colors.white, width: 1.4),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: BmColors.blue,
          foregroundColor: Colors.white,
          minimumSize: const Size(0, 49),
          elevation: 4,
          shadowColor: const Color(0x66064BB8),
          side: const BorderSide(color: Color(0xFFADE2FF), width: 1.4),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(24),
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: BmColors.blue,
          minimumSize: const Size(0, 46),
          backgroundColor: const Color(0xEEF0F8FF),
          side: const BorderSide(color: Color(0xFF91B4DA), width: 1.2),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(22),
          ),
        ),
      ),
      floatingActionButtonTheme: const FloatingActionButtonThemeData(
        backgroundColor: BmColors.blue,
        foregroundColor: Colors.white,
      ),
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          TargetPlatform.android: EmployeePageTransitionsBuilder(),
          TargetPlatform.iOS: EmployeePageTransitionsBuilder(),
        },
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: const Color(0xEAF3F9FF),
        labelStyle: const TextStyle(
          color: BmColors.muted,
          fontWeight: FontWeight.w600,
        ),
        hintStyle: const TextStyle(color: BmColors.muted),
        prefixIconColor: BmColors.navy,
        suffixIconColor: BmColors.navy,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(19)),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(19),
          borderSide: const BorderSide(color: BmColors.blue, width: 2.1),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(19),
          borderSide: const BorderSide(color: EmployeeGlass.red, width: 1.8),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(19),
          borderSide: const BorderSide(color: EmployeeGlass.red, width: 2.3),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(19),
          borderSide: const BorderSide(color: Color(0xFF9FB9D4), width: 1.2),
        ),
      ),
    ),
    home: _coldLaunch
        ? EmployeeStartupGate(logo: const BmLogo(size: 82), child: _workspace())
        : _workspace(),
  );

  Widget _workspace() => loading
      ? const Scaffold(body: Center(child: EmployeeMotionLoader()))
      : _restoreFailed
      ? Scaffold(
          body: Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const BmLogo(size: 64),
                  const SizedBox(height: 18),
                  Text(
                    error ?? 'Unable to reconnect.',
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 16),
                  FilledButton(
                    onPressed: restore,
                    child: const Text('Retry connection'),
                  ),
                  TextButton(onPressed: logout, child: const Text('Sign out')),
                ],
              ),
            ),
          ),
        )
      : profile == null
      ? LoginScreen(
          onLogin: login,
          error: error,
          onLoginRemembered: loginRemembered,
          savedAccounts: savedAccounts,
          onSavedAccount: selectSavedAccount,
          rememberedEmail: rememberedEmail,
          showFingerprint: biometricsEnabled,
          onFingerprint: () => retryBiometric(),
          locked: _locked,
          onFullLogout: _locked ? logout : null,
        )
      : !projectChosen
      ? ProjectSelectionScreen(
          profile: profile!,
          onSelect: chooseProject,
          onLogout: logout,
          onLock: _lockWorkspace,
        )
      : HomeScreen(
          api: api,
          profile: profile!,
          projectId: projectId,
          onProject: (value) {
            if (value != null) unawaited(chooseProject(value));
          },
          onLogout: logout,
          onLock: _lockWorkspace,
          biometricsEnabled: biometricsEnabled,
          onBiometricsChanged: configureBiometrics,
          onProfileChanged: saveOwnProfile,
          onPasswordChanged: changeOwnPassword,
        );
}

class LoginScreen extends StatefulWidget {
  const LoginScreen({
    super.key,
    required this.onLogin,
    required this.error,
    this.rememberedEmail,
    this.showFingerprint = false,
    this.onFingerprint,
    this.savedAccounts = const [],
    this.onSavedAccount,
    this.onLoginRemembered,
    this.locked = false,
    this.onFullLogout,
  });
  final Future<void> Function(String, String) onLogin;
  final Future<void> Function(String, String, bool)? onLoginRemembered;
  final Future<void> Function(String)? onSavedAccount;
  final List<String> savedAccounts;
  final String? error;
  final bool locked;
  final Future<void> Function()? onFullLogout;
  final String? rememberedEmail;
  final bool showFingerprint;
  final VoidCallback? onFingerprint;

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  late final email = TextEditingController(text: widget.rememberedEmail ?? '');
  final password = TextEditingController();
  final form = GlobalKey<FormState>();
  bool obscure = true;
  bool saveForFingerprint = false;
  bool historySuggested = false;
  int validationAttempt = 0;

  void suggestHistory() {
    if (!historySuggested && widget.savedAccounts.isNotEmpty) {
      historySuggested = true;
      chooseAccount();
    }
  }

  Future<void> chooseAccount() async {
    if (widget.savedAccounts.isEmpty) {
      return;
    }
    FocusScope.of(context).unfocus();
    final chosen = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (dialog) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(dialog).height * .75,
            ),
            child: ListView(
              shrinkWrap: true,
              children: [
                const ListTile(
                  title: Text(
                    'Recent Smart Developer ERP accounts',
                    style: TextStyle(fontWeight: FontWeight.w800),
                  ),
                  subtitle: Text('Most recent account first.'),
                ),
                for (final account in widget.savedAccounts)
                  ListTile(
                    leading: const Icon(
                      Icons.account_circle_rounded,
                      color: BmColors.blue,
                    ),
                    title: Text(account),
                    subtitle: const Text('Tap to sign in'),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () => Navigator.pop(dialog, account),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
    if (chosen == null || !mounted) {
      return;
    }
    email.text = chosen;
    password.clear();
    setState(() {});
    await widget.onSavedAccount?.call(chosen);
  }

  @override
  void dispose() {
    email.dispose();
    password.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: Colors.transparent,
    body: Stack(
      children: [
        const Positioned.fill(child: EmployeeGlassBackdrop()),
        SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 26),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 430),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Center(child: BmLogo(size: 94)),
                    const SizedBox(height: 14),
                    const Text(
                      employeeBrand,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: BmColors.navy,
                        fontSize: 28,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    const Text(
                      'Employee Workspace',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: BmColors.muted, fontSize: 14),
                    ),
                    const SizedBox(height: 30),

                    EmployeeFocusGlow(
                      child: BmSoftCard(
                        padding: const EdgeInsets.all(20),
                        child: ValidationShake(
                          attempt: validationAttempt,
                          child: Form(
                            key: form,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Text(
                                  widget.locked
                                      ? 'Workspace locked'
                                      : 'Welcome back',
                                  style: const TextStyle(
                                    fontSize: 22,
                                    fontWeight: FontWeight.w900,
                                    color: BmColors.navy,
                                  ),
                                ),
                                Text(
                                  widget.locked
                                      ? 'Unlock with your fingerprint or work password. Your recent notifications stay active.'
                                      : 'Access your tasks, leads, projects and employee tools.',
                                ),
                                const SizedBox(height: 16),
                                TextFormField(
                                  controller: email,
                                  autovalidateMode:
                                      AutovalidateMode.onUserInteraction,
                                  keyboardType: TextInputType.emailAddress,
                                  autofillHints: const [AutofillHints.email],
                                  onTap: suggestHistory,
                                  decoration: InputDecoration(
                                    labelText: 'Work email',
                                    prefixIcon: const Icon(
                                      Icons.person_outline_rounded,
                                    ),
                                    suffixIcon: widget.savedAccounts.isEmpty
                                        ? null
                                        : IconButton(
                                            tooltip: 'Choose recent account',
                                            icon: const Icon(
                                              Icons.manage_accounts_rounded,
                                            ),
                                            onPressed: chooseAccount,
                                          ),
                                  ),
                                  validator: (value) =>
                                      value?.contains('@') == true
                                      ? null
                                      : 'Enter a valid email',
                                ),
                                const SizedBox(height: 15),
                                TextFormField(
                                  controller: password,
                                  obscureText: obscure,
                                  autovalidateMode:
                                      AutovalidateMode.onUserInteraction,
                                  autofillHints: const [AutofillHints.password],
                                  onTap: suggestHistory,
                                  decoration: InputDecoration(
                                    labelText: 'Password',
                                    prefixIcon: const Icon(
                                      Icons.lock_outline_rounded,
                                    ),
                                    suffixIcon: IconButton(
                                      icon: Icon(
                                        obscure
                                            ? Icons.visibility_outlined
                                            : Icons.visibility_off_outlined,
                                      ),
                                      onPressed: () =>
                                          setState(() => obscure = !obscure),
                                    ),
                                  ),
                                  validator: (value) =>
                                      value?.isNotEmpty == true
                                      ? null
                                      : 'Enter password',
                                ),
                                if (widget.savedAccounts.isNotEmpty) ...[
                                  const SizedBox(height: 8),
                                  TextButton.icon(
                                    onPressed: chooseAccount,
                                    icon: const Icon(Icons.history_rounded),
                                    label: const Text('Use a recent account'),
                                  ),
                                ],
                                if (widget.error != null) ...[
                                  const SizedBox(height: 10),
                                  Text(
                                    widget.error!,
                                    style: const TextStyle(
                                      color: EmployeeGlass.red,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ],
                                const SizedBox(height: 12),
                                CheckboxListTile(
                                  contentPadding: EdgeInsets.zero,
                                  dense: true,
                                  value: saveForFingerprint,
                                  onChanged: (value) => setState(
                                    () => saveForFingerprint = value ?? false,
                                  ),
                                  controlAffinity:
                                      ListTileControlAffinity.leading,
                                  title: const Text(
                                    'Remember for fingerprint sign-in',
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  subtitle: const Text(
                                    'Optional encrypted password storage; '
                                    'requires biometric verification.',
                                    style: TextStyle(fontSize: 10),
                                  ),
                                ),
                                const SizedBox(height: 12),
                                BmPrimaryButton(
                                  label: widget.locked
                                      ? 'Unlock workspace'
                                      : 'Secure sign in',
                                  onPressed: !apiHost.startsWith('https://')
                                      ? null
                                      : () async {
                                          if (form.currentState!.validate()) {
                                            if (widget.onLoginRemembered !=
                                                null) {
                                              widget.onLoginRemembered!(
                                                email.text.trim(),
                                                password.text,
                                                saveForFingerprint,
                                              );
                                            } else {
                                              widget.onLogin(
                                                email.text.trim(),
                                                password.text,
                                              );
                                            }
                                          } else {
                                            setState(() => validationAttempt++);
                                            await EmployeeFeedback.failure(
                                              context,
                                              'Enter your work email and password.',
                                            );
                                          }
                                        },
                                ),
                                if (widget.showFingerprint &&
                                    widget.onFingerprint != null) ...[
                                  const SizedBox(height: 13),
                                  OutlinedButton.icon(
                                    icon: const Icon(
                                      Icons.fingerprint_rounded,
                                      size: 26,
                                    ),
                                    label: Text(
                                      widget.locked
                                          ? 'Unlock with fingerprint / face'
                                          : 'Sign in with fingerprint / face',
                                    ),
                                    onPressed: widget.onFingerprint,
                                  ),
                                ],
                                if (widget.onFullLogout != null)
                                  TextButton(
                                    onPressed: widget.onFullLogout,
                                    child: const Text(
                                      'Sign out completely (stop notifications)',
                                    ),
                                  ),
                                const SizedBox(height: 13),
                                const Text(
                                  'Recent emails are remembered. Passwords are saved '
                                  'only if you select biometric sign-in.',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    color: BmColors.muted,
                                    fontSize: 11,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    ),
  );
}

class ProjectSelectionScreen extends StatefulWidget {
  const ProjectSelectionScreen({
    super.key,
    required this.profile,
    required this.onSelect,
    required this.onLogout,
    this.onLock,
  });
  final Map<String, dynamic> profile;
  final Future<void> Function(int) onSelect;
  final VoidCallback onLogout;
  final VoidCallback? onLock;

  @override
  State<ProjectSelectionScreen> createState() => _ProjectSelectionScreenState();
}

class _ProjectSelectionScreenState extends State<ProjectSelectionScreen> {
  String search = '';
  @override
  Widget build(BuildContext context) {
    final projects = listOf(widget.profile['projects'])
        .map(objectOf)
        .where(
          (p) => (p['name']?.toString() ?? '').toLowerCase().contains(
            search.toLowerCase(),
          ),
        )
        .toList();
    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        title: const Text('Select a project'),
        actions: [
          if (widget.onLock != null)
            IconButton(
              tooltip: 'Lock app',
              icon: const Icon(Icons.lock_outline),
              onPressed: widget.onLock,
            ),
          IconButton(
            tooltip: 'Logout',
            onPressed: widget.onLogout,
            icon: const Icon(Icons.logout_rounded),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(18),
        children: [
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [BmColors.blue, BmColors.purple],
              ),
              borderRadius: BorderRadius.circular(23),
            ),
            child: const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                BmLogo(size: 40),
                SizedBox(height: 12),
                Text(
                  'Choose your workspace',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                Text(
                  'Choose a project to continue your work',
                  style: TextStyle(color: Colors.white70),
                ),
              ],
            ),
          ),
          const SizedBox(height: 19),
          TextField(
            onChanged: (value) => setState(() => search = value),
            decoration: const InputDecoration(
              prefixIcon: Icon(Icons.search_rounded),
              labelText: 'Search projects',
            ),
          ),
          const SizedBox(height: 15),
          if (projects.isEmpty)
            const BmSoftCard(
              child: ListTile(
                title: Text('No matching projects'),
                subtitle: Text(
                  'Check your search or contact your administrator.',
                ),
              ),
            ),
          for (var i = 0; i < projects.length; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: TweenAnimationBuilder<double>(
                key: ValueKey(projects[i]['id']),
                duration: Duration(milliseconds: 250 + i * 50),
                tween: Tween(begin: .95, end: 1),
                builder: (context, amount, child) =>
                    Transform.scale(scale: amount, child: child),
                child: BmSoftCard(
                  padding: EdgeInsets.zero,
                  child: ListTile(
                    contentPadding: const EdgeInsets.all(14),
                    leading: Container(
                      width: 54,
                      height: 54,
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: i.isEven
                              ? [BmColors.cyan, BmColors.blue]
                              : [BmColors.purple, BmColors.blue],
                        ),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: const Icon(
                        Icons.apartment_rounded,
                        color: Colors.white,
                      ),
                    ),
                    title: Text(
                      projects[i]['name']?.toString() ?? 'Project',
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        color: BmColors.navy,
                      ),
                    ),
                    subtitle: const Text(
                      'Tap to open workspace',
                      style: TextStyle(color: BmColors.muted),
                    ),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: numberOf(projects[i]['id']) == null
                        ? null
                        : () => widget.onSelect(numberOf(projects[i]['id'])!),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class HomeScreen extends StatelessWidget {
  const HomeScreen({
    super.key,
    required this.api,
    required this.profile,
    required this.projectId,
    required this.onProject,
    required this.onLogout,
    this.onLock,
    required this.biometricsEnabled,
    required this.onBiometricsChanged,
    this.onProfileChanged,
    this.onPasswordChanged,
  });
  final ProfileSave? onProfileChanged;
  final PasswordSave? onPasswordChanged;
  final ApiClient api;
  final Map<String, dynamic> profile;
  final int? projectId;
  final ValueChanged<int?> onProject;
  final Future<void> Function() onLogout;
  final VoidCallback? onLock;
  final bool biometricsEnabled;
  final Future<void> Function(bool) onBiometricsChanged;

  void open(
    BuildContext context,
    String title,
    String path, {
    bool project = true,
  }) {
    if (project && projectId == null) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Select a project first.')));
      return;
    }
    if (path == 'crm/leads' && projectId != null) {
      final permissions = listOf(profile['permissions'])
          .map((e) => e.toString())
          .toSet();
      final roles = listOf(profile['role_names'])
          .map((e) => e.toString())
          .toSet();
      Navigator.push(
        context,
        MaterialPageRoute<void>(
          builder: (_) => CrmScreen(
            api: api,
            projectId: projectId!,
            permissions: roles.contains('superadmin')
                ? {...permissions, 'create lead', 'update lead'}
                : permissions,
          ),
        ),
      );
      return;
    }
    final permissions = listOf(profile['permissions'])
        .map((e) => e.toString())
        .toSet();
    final roles = listOf(profile['role_names'])
        .map((e) => e.toString())
        .toSet();
    if (path.startsWith('stock/') && projectId != null) {
      final isWorkspace = path == 'stock/entries';
      Navigator.push(
        context,
        MaterialPageRoute<void>(
          builder: (_) => isWorkspace
              ? StockWorkspace(
                  api: api,
                  projectId: projectId!,
                  canWrite:
                      permissions.contains('create stock') ||
                      roles.contains('admin') ||
                      roles.contains('superadmin'),
                )
              : StockRecords(
                  api: api,
                  projectId: projectId!,
                  path: path,
                  title: title,
                ),
        ),
      );
      return;
    }
    if (path == 'attendance/labour' && projectId != null) {
      Navigator.push(
        context,
        MaterialPageRoute<void>(
          builder: (_) => LabourWorkspace(
            api: api,
            projectId: projectId!,
            permissions: permissions,
            roles: roles,
          ),
        ),
      );
      return;
    }
    if (path == 'reports/inventory' && projectId != null) {
      Navigator.push(
        context,
        MaterialPageRoute<void>(
          builder: (_) => StockRecords(
            api: api,
            projectId: projectId!,
            path: 'reports/inventory',
            title: 'Inventory report',
          ),
        ),
      );
      return;
    }
    if (path == 'reports/projects' && projectId != null) {
      Navigator.push(
        context,
        MaterialPageRoute<void>(
          builder: (_) => ProjectReportsHome(
            api: api,
            projectId: projectId!,
            permissions: permissions,
            roles: roles,
          ),
        ),
      );
      return;
    }
    if (path == 'approvals/' && mayReadApprovals(permissions, roles)) {
      Navigator.push(
        context,
        MaterialPageRoute<void>(
          builder: (_) => ApprovalWorkspace(
            api: api,
            permissions: permissions,
            roles: roles,
          ),
        ),
      );
      return;
    }
    Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => DataScreen(
          api: api,
          title: title,
          path: path,
          projectId: project ? projectId : null,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final permissions = listOf(profile['permissions'])
        .map((e) => e.toString())
        .toSet();
    final roles = listOf(profile['role_names'])
        .map((e) => e.toString())
        .toSet();
    final available = allowedModules(
      permissions,
      superadmin:
          roles.contains('superadmin') ||
          roles.contains('super-admin') ||
          roles.contains('admin'),
    );
    return BmDashboard(
      api: api,
      profile: profile,
      projectId: projectId,
      modules: available,
      biometricsEnabled: biometricsEnabled,
      onBiometricsChanged: onBiometricsChanged,
      onProfileChanged: onProfileChanged,
      onPasswordChanged: onPasswordChanged,
      onProject: onProject,
      onLogout: onLogout,
      onLock: onLock,
      onModule: (module) => open(
        context,
        module.title,
        module.route,
        project: module.needsProject,
      ),
    );
  }
}

class AttendanceScreen extends StatelessWidget {
  const AttendanceScreen({
    super.key,
    required this.api,
    required this.projectId,
  });
  final ApiClient api;
  final int? projectId;
  @override
  Widget build(BuildContext context) => projectId == null
      ? Scaffold(
          appBar: AppBar(title: const Text('Attendance')),
          body: const Center(child: Text('Select a project first.')),
        )
      : EmployeeAttendance(api: api, projectId: projectId!);
}

class DataScreen extends StatefulWidget {
  const DataScreen({
    super.key,
    required this.api,
    required this.title,
    required this.path,
    required this.projectId,
    this.employeeId,
  });
  final int? employeeId;
  final ApiClient api;
  final String title;
  final String path;
  final int? projectId;
  @override
  State<DataScreen> createState() => _DataScreenState();
}

class _DataScreenState extends State<DataScreen> {
  late Future<Map<String, dynamic>> response;
  @override
  void initState() {
    super.initState();
    reload();
  }

  void reload() {
    response = widget.api.call(
      'GET',
      widget.path,
      query: widget.projectId == null
          ? null
          : employeeScopedQuery(
              widget.projectId!,
              widget.path == 'crm/summary' ? widget.employeeId : null,
            ),
    );
    if (mounted) {
      setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(widget.title)),
    body: FutureBuilder<Map<String, dynamic>>(
      future: response,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return ErrorPanel(message: snapshot.error.toString(), retry: reload);
        }
        if (!snapshot.hasData) {
          return const Center(child: EmployeeMotionLoader());
        }
        final data = snapshot.data!['data'];
        final rows = data is List
            ? data
            : objectOf(data).entries
                  .map((e) => {'key': e.key, 'value': e.value})
                  .toList();
        if (rows.isEmpty) {
          return const Center(child: Text('No records found.'));
        }
        return RefreshIndicator(
          onRefresh: () async {
            reload();
            await response;
          },
          child: ListView.builder(
            padding: const EdgeInsets.all(12),
            itemCount: rows.length,
            itemBuilder: (context, i) {
              final row = objectOf(rows[i]);
              final title =
                  row['name'] ??
                  row['first_name'] ??
                  row['item_name'] ??
                  row['project'] ??
                  row['key'] ??
                  row['id'] ??
                  'Record';
              final summary =
                  row['value'] ??
                  row['description'] ??
                  row['status'] ??
                  row['date'] ??
                  '';
              return Card(
                child: ExpansionTile(
                  title: Text(title.toString()),
                  subtitle: Text(
                    summary is Map || summary is List
                        ? 'Tap to inspect details'
                        : summary.toString(),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  children: [
                    for (final entry in row.entries)
                      ListTile(
                        dense: true,
                        title: Text(entry.key),
                        subtitle: Text(
                          entry.value is Map || entry.value is List
                              ? 'Structured data'
                              : (entry.value?.toString() ?? '—'),
                          maxLines: 3,
                        ),
                      ),
                  ],
                ),
              );
            },
          ),
        );
      },
    ),
  );
}

class ErrorPanel extends StatelessWidget {
  const ErrorPanel({super.key, required this.message, required this.retry});
  final String message;
  final VoidCallback retry;
  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.error_outline, size: 40),
          const SizedBox(height: 10),
          Text(message, textAlign: TextAlign.center),
          const SizedBox(height: 14),
          FilledButton(onPressed: retry, child: const Text('Retry')),
        ],
      ),
    ),
  );
}
