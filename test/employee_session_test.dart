import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:bluemarketing_employee/biometric_unlock.dart';
import 'package:bluemarketing_employee/live_employee_app.dart';
import 'package:bluemarketing_employee/remembered_accounts.dart';

class TestBiometrics extends BiometricUnlock {
  int requests = 0;
  bool allowed = true;
  @override
  Future<bool> verify() async {
    requests++;
    return allowed;
  }
}

const host = 'https://staging.example.com';
const email = 'test@example.com';
const profile = {
  'user': {'id': 1, 'name': 'Employee'},
  'projects': [
    {'id': 10, 'name': 'Project Alpha'},
    {'id': 20, 'name': 'Project Beta'},
  ],
  'permissions': <String>[],
  'role_names': <String>[],
};

http.Response success([Map<String, dynamic> data = profile]) =>
    http.Response(jsonEncode({'status': true, 'data': data}), 200);
http.Response expired() =>
    http.Response(jsonEncode({'message': 'Unauthenticated.'}), 401);

void main() {
  final storage = const FlutterSecureStorage();
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  Future<void> unlock(WidgetTester tester) async {
    final login = tester.widget<LoginScreen>(find.byType(LoginScreen));
    expect(login.locked, true);
    login.onFingerprint!();
    await tester.pumpAndSettle();
  }

  testWidgets(
    'close and reopen requires biometric unlock and retains push bearer',
    (tester) async {
      FlutterSecureStorage.setMockInitialValues({
        tokenKey: 'existing-token',
        tokenHostKey: host,
        biometricFlagKey: '1',
        rememberedEmailKey: email,
        RememberedAccounts.credentialKey(email): 'fixture-secret',
      });
      final biometrics = TestBiometrics();
      final requests = <String>[];
      ApiClient client() => ApiClient(
        host,
        httpClient: MockClient((request) async {
          requests.add(request.url.path);
          expectSync(request.headers['Authorization'], 'Bearer existing-token');
          return success();
        }),
      );
      await tester.pumpWidget(
        BlueMarketingLiveApp(apiClient: client(), biometricUnlock: biometrics),
      );
      await tester.pumpAndSettle();
      expect(find.byType(LoginScreen), findsOneWidget);
      expect(requests, isEmpty);
      await unlock(tester);
      expect(find.byType(ProjectSelectionScreen), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
      expect(await storage.read(key: tokenKey), 'existing-token');
      await tester.pumpWidget(
        BlueMarketingLiveApp(apiClient: client(), biometricUnlock: biometrics),
      );
      await tester.pumpAndSettle();
      expect(find.byType(LoginScreen), findsOneWidget);
      expect(requests.length, 1);
      await unlock(tester);
      expect(find.byType(ProjectSelectionScreen), findsOneWidget);
      expect(biometrics.requests, 2);
      expect(requests, List.filled(2, '/api/v1/mobile/auth/me'));
    },
  );

  testWidgets('manual logout revokes bearer and requires explicit fingerprint', (
    tester,
  ) async {
    FlutterSecureStorage.setMockInitialValues({
      tokenKey: 'old-token',
      tokenHostKey: host,
      biometricFlagKey: '1',
      rememberedEmailKey: email,
      RememberedAccounts.historyKey: jsonEncode([email]),
      RememberedAccounts.credentialKey(email): 'fixture-secret',
    });
    final biometrics = TestBiometrics();
    final requests = <String>[];
    ApiClient client() => ApiClient(
      host,
      httpClient: MockClient((request) async {
        final path = request.url.path.split('/').last;
        requests.add(path);
        if (path == 'logout') {
          expectSync(request.headers['Authorization'], 'Bearer old-token');
          return success({});
        }
        if (path == 'login') {
          expectSync(request.headers['Authorization'], isNull);
          expectSync(jsonDecode(request.body), {
            'email': email,
            'password': 'fixture-secret',
          });
          return success({...profile, 'token': 'fresh-token'});
        }
        return success();
      }),
    );
    await tester.pumpWidget(
      BlueMarketingLiveApp(apiClient: client(), biometricUnlock: biometrics),
    );
    await tester.pumpAndSettle();
    await unlock(tester);
    await tester.tap(find.byTooltip('Logout'));
    await tester.pumpAndSettle();
    expect(find.byType(LoginScreen), findsOneWidget);
    expect(await storage.read(key: tokenKey), isNull);
    expect(await storage.read(key: biometricFlagKey), '1');
    expect(
      await storage.read(key: RememberedAccounts.credentialKey(email)),
      'fixture-secret',
    );
    expect(biometrics.requests, 1);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
    await tester.pumpWidget(
      BlueMarketingLiveApp(apiClient: client(), biometricUnlock: biometrics),
    );
    await tester.pumpAndSettle();
    expect(find.byType(LoginScreen), findsOneWidget);
    expect(requests, ['me', 'logout']);
    expect(biometrics.requests, 1);
    final login = tester.widget<LoginScreen>(find.byType(LoginScreen));
    expect(login.showFingerprint, true);
    login.onFingerprint!();
    await tester.pumpAndSettle();
    final loginAfter = find.byType(LoginScreen).evaluate().firstOrNull?.widget;
    expect(
      find.byType(ProjectSelectionScreen),
      findsOneWidget,
      reason:
          'requests=$requests; biometric requests=${biometrics.requests}; error=${loginAfter is LoginScreen ? loginAfter.error : null}',
    );
    expect(biometrics.requests, 2);
    expect(await storage.read(key: tokenKey), 'fresh-token');
    expect(requests, ['me', 'logout', 'login']);
  });

  testWidgets('signed-out account without opt-in shows password login', (
    tester,
  ) async {
    final biometrics = TestBiometrics();
    final client = ApiClient(
      host,
      httpClient: MockClient((_) async {
        fail('No authentication request before user action.');
      }),
    );
    await tester.pumpWidget(
      BlueMarketingLiveApp(apiClient: client, biometricUnlock: biometrics),
    );
    await tester.pumpAndSettle();
    final login = tester.widget<LoginScreen>(find.byType(LoginScreen));
    expect(login.showFingerprint, false);
    expect(biometrics.requests, 0);
  });

  testWidgets(
    'invalid locked bearer clears session only after explicit unlock',
    (tester) async {
      FlutterSecureStorage.setMockInitialValues({
        tokenKey: 'expired-token',
        tokenHostKey: host,
        biometricFlagKey: '1',
        rememberedEmailKey: email,
        RememberedAccounts.credentialKey(email): 'fixture-secret',
      });
      final biometrics = TestBiometrics();
      final client = ApiClient(
        host,
        httpClient: MockClient((request) async {
          expectSync(
            request.url.path,
            anyOf(endsWith('/auth/me'), endsWith('/auth/login')),
          );
          return expired();
        }),
      );
      await tester.pumpWidget(
        BlueMarketingLiveApp(apiClient: client, biometricUnlock: biometrics),
      );
      await tester.pumpAndSettle();
      expect(find.byType(LoginScreen), findsOneWidget);
      expect(await storage.read(key: tokenKey), 'expired-token');
      expect(biometrics.requests, 0);
      await unlock(tester);
      expect(find.byType(LoginScreen), findsOneWidget);
      expect(await storage.read(key: tokenKey), isNull);
      expect(biometrics.requests, 1);
    },
  );

  testWidgets(
    'failed fingerprint or offline unlock preserves lock and never revokes push',
    (tester) async {
      FlutterSecureStorage.setMockInitialValues({
        tokenKey: 'valid-token',
        tokenHostKey: host,
        biometricFlagKey: '1',
        rememberedEmailKey: email,
        RememberedAccounts.credentialKey(email): 'fixture-secret',
      });
      final biometrics = TestBiometrics()..allowed = false;
      int attempts = 0;
      final client = ApiClient(
        host,
        httpClient: MockClient((request) async {
          expectSync(request.url.path, endsWith('/auth/me'));
          if (++attempts == 1) throw http.ClientException('Offline');
          return success();
        }),
      );
      await tester.pumpWidget(
        BlueMarketingLiveApp(apiClient: client, biometricUnlock: biometrics),
      );
      await tester.pumpAndSettle();
      await unlock(tester);
      expect(attempts, 0);
      expect(find.byType(LoginScreen), findsOneWidget);
      biometrics.allowed = true;
      await unlock(tester);
      expect(find.byType(LoginScreen), findsOneWidget);
      expect(await storage.read(key: tokenKey), 'valid-token');
      await unlock(tester);
      expect(
        find.byType(ProjectSelectionScreen),
        findsOneWidget,
        reason:
            'attempts=$attempts error=${find.byType(LoginScreen).evaluate().firstOrNull?.widget is LoginScreen ? tester.widget<LoginScreen>(find.byType(LoginScreen)).error : null}',
      );
      expect(attempts, 2);
    },
  );

  testWidgets(
    'background auto-lock and manual Lock app keep bearer, require fresh authenticate',
    (tester) async {
      FlutterSecureStorage.setMockInitialValues({
        tokenKey: 'valid-token',
        tokenHostKey: host,
        rememberedEmailKey: email,
        biometricFlagKey: '1',
        RememberedAccounts.credentialKey(email): 'fixture-secret',
      });
      final requests = <String>[];
      final client = ApiClient(
        host,
        httpClient: MockClient((request) async {
          requests.add(request.url.path);
          return success();
        }),
      );
      final biometrics = TestBiometrics();
      await tester.pumpWidget(
        BlueMarketingLiveApp(apiClient: client, biometricUnlock: biometrics),
      );
      await tester.pumpAndSettle();
      await unlock(tester);
      expect(find.byType(ProjectSelectionScreen), findsOneWidget);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump();
      expect(client.token, isNull);
      expect(await storage.read(key: tokenKey), 'valid-token');
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(find.byType(LoginScreen), findsOneWidget);
      expect(find.byType(ProjectSelectionScreen), findsNothing);
      await unlock(tester);
      await tester.tap(find.byTooltip('Lock app'));
      await tester.pumpAndSettle();
      expect(find.byType(LoginScreen), findsOneWidget);
      expect(client.token, isNull);
      expect(requests.every((p) => p.endsWith('/auth/me')), isTrue);
      expect(requests.length, 2);
    },
  );

  testWidgets(
    'password unlock is verified on server before replacing previous locked session',
    (tester) async {
      FlutterSecureStorage.setMockInitialValues({
        tokenKey: 'locked-token',
        tokenHostKey: host,
        rememberedEmailKey: email,
      });
      final requests = <http.Request>[];
      final client = ApiClient(
        host,
        httpClient: MockClient((request) async {
          requests.add(request);
          if (request.url.path.endsWith('/auth/login')) {
            expect(request.headers['Authorization'], isNull);
            expect(jsonDecode(request.body), {
              'email': email,
              'password': 'real-pass',
            });
            return success({...profile, 'token': 'new-token'});
          }
          expect(request.url.path, endsWith('/auth/logout'));
          expect(request.headers['Authorization'], 'Bearer locked-token');
          return success({});
        }),
      );
      await tester.pumpWidget(BlueMarketingLiveApp(apiClient: client));
      await tester.pumpAndSettle();
      final login = tester.widget<LoginScreen>(find.byType(LoginScreen));
      expect(login.locked, true);
      expect(login.showFingerprint, false);
      await login.onLogin(email, 'real-pass');
      await tester.pumpAndSettle();
      expect(find.byType(ProjectSelectionScreen), findsOneWidget);
      expect(await storage.read(key: tokenKey), 'new-token');
      expect(requests.map((r) => r.url.path.split('/').last), [
        'login',
        'logout',
      ]);
    },
  );

  test(
    'registration queued during logout cannot rebind a revoked token',
    () async {
      final arrived = Completer<void>(), gate = Completer<http.Response>();
      final requests = <String>[];
      final client = ApiClient(
        host,
        httpClient: MockClient((r) {
          requests.add(r.url.path);
          arrived.complete();
          return gate.future;
        }),
      )..token = 'signed-in';
      final first = client.registerDevice('device-a', 'signed-in');
      await arrived.future;
      final queued = client.registerDevice('device-b', 'signed-in');
      client.sessionClosing = true;
      gate.complete(success({}));
      await first;
      await queued;
      await client.waitForDeviceRegistration();
      expect(requests, ['/api/v1/mobile/devices']);
      client.token = 'fresh';
      client.sessionClosing = false;
      await client.registerDevice('stale', 'signed-in');
      expect(requests.length, 1);
      client.close();
    },
  );

  test(
    'late unauthorized response cannot invalidate a different session',
    () async {
      final arrived = Completer<void>(), response = Completer<http.Response>();
      final client = ApiClient(
        host,
        httpClient: MockClient((_) {
          arrived.complete();
          return response.future;
        }),
      )..token = 'old';
      String? invalid;
      client.onUnauthorized = (session) => invalid = session;
      final pending = client.call('GET', 'notifications');
      await arrived.future;
      client.token = 'new';
      response.complete(expired());
      await expectLater(pending, throwsA(isA<ApiRequestException>()));
      expect(invalid, isNull);
      client.close();
    },
  );
}
