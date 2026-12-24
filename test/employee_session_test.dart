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
  @override
  Future<bool> verify() async {
    requests++;
    return true;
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

  testWidgets('closed and reopened keeps bearer without biometric or logout', (
    tester,
  ) async {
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
    expect(find.byType(ProjectSelectionScreen), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
    expect(await storage.read(key: tokenKey), 'existing-token');
    await tester.pumpWidget(
      BlueMarketingLiveApp(apiClient: client(), biometricUnlock: biometrics),
    );
    await tester.pumpAndSettle();
    expect(find.byType(ProjectSelectionScreen), findsOneWidget);
    expect(biometrics.requests, 0);
    expect(requests, List.filled(2, '/api/v1/mobile/auth/me'));
  });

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
    await tester.tap(find.byTooltip('Logout'));
    await tester.pumpAndSettle();
    expect(find.byType(LoginScreen), findsOneWidget);
    expect(await storage.read(key: tokenKey), isNull);
    expect(await storage.read(key: biometricFlagKey), '1');
    expect(
      await storage.read(key: RememberedAccounts.credentialKey(email)),
      'fixture-secret',
    );
    expect(biometrics.requests, 0);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
    await tester.pumpWidget(
      BlueMarketingLiveApp(apiClient: client(), biometricUnlock: biometrics),
    );
    await tester.pumpAndSettle();
    expect(find.byType(LoginScreen), findsOneWidget);
    expect(requests, ['me', 'logout']);
    expect(biometrics.requests, 0);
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
    expect(biometrics.requests, 1);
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

  testWidgets('invalid bearer clears session without silently relogging', (
    tester,
  ) async {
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
        expectSync(request.url.path, endsWith('/auth/me'));
        return expired();
      }),
    );
    await tester.pumpWidget(
      BlueMarketingLiveApp(apiClient: client, biometricUnlock: biometrics),
    );
    await tester.pumpAndSettle();
    expect(find.byType(LoginScreen), findsOneWidget);
    expect(await storage.read(key: tokenKey), isNull);
    expect(biometrics.requests, 0);
  });

  testWidgets('network outage preserves token and retry restores session', (
    tester,
  ) async {
    FlutterSecureStorage.setMockInitialValues({
      tokenKey: 'valid-token',
      tokenHostKey: host,
    });
    int attempts = 0;
    final client = ApiClient(
      host,
      httpClient: MockClient((request) async {
        if (++attempts == 1) throw http.ClientException('Offline');
        return success();
      }),
    );
    await tester.pumpWidget(BlueMarketingLiveApp(apiClient: client));
    await tester.pumpAndSettle();
    expect(find.text('Retry connection'), findsOneWidget);
    expect(await storage.read(key: tokenKey), 'valid-token');
    await tester.tap(find.text('Retry connection'));
    await tester.pumpAndSettle();
    expect(find.byType(ProjectSelectionScreen), findsOneWidget);
  });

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
