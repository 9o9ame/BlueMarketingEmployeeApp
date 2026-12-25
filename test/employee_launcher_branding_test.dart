import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:bluemarketing_employee/employee_launcher_branding.dart';

http.Response brandingResponse(dynamic icon, {bool status = true}) =>
    http.Response(
      jsonEncode({
        'status': status,
        'data': {'launcher_icon': icon},
      }),
      200,
      headers: {'content-type': 'application/json'},
    );

class _CountingBranding extends EmployeeLauncherBranding {
  _CountingBranding() : super('https://staging.example.com', supported: true);
  int calls = 0;
  @override
  Future<void> refresh() async {
    calls++;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  final applied = <String>[];
  setUp(() {
    applied.clear();
    messenger.setMockMethodCallHandler(
      employeeMediaChannel,
      (call) async => <String, dynamic>{},
    );
    messenger.setMockMethodCallHandler(employeeLauncherChannel, (call) async {
      expectSync(call.method, 'applyLauncherIcon');
      applied.add(call.arguments as String);
      return true;
    });
  });
  tearDown(() {
    messenger.setMockMethodCallHandler(employeeLauncherChannel, null);
    messenger.setMockMethodCallHandler(employeeMediaChannel, null);
  });

  test(
    'public endpoint requests have no login token; all four choices work',
    () async {
      final remaining = employeeLauncherIcons.toList();
      final service = EmployeeLauncherBranding(
        'https://staging.example.com/',
        supported: true,
        client: MockClient((request) async {
          expect(request.method, 'GET');
          expect(
            request.url.toString(),
            'https://staging.example.com/api/v1/mobile/app-branding',
          );
          expect(request.headers['Authorization'], isNull);
          expect(request.followRedirects, false);
          return brandingResponse(remaining.removeAt(0));
        }),
      );
      for (final _ in employeeLauncherIcons) {
        await service.refresh();
      }
      expect(applied, employeeLauncherIcons.toList());
      service.close();
    },
  );

  test(
    'offline, invalid, unsupported or old backend preserves prior selection',
    () async {
      final responses = <Future<http.Response> Function()>[
        () async => brandingResponse('smart_buildings'),
        () async => http.Response('Not Found', 404),
        () async => http.Response('<html>Oops</html>', 200),
        () async => brandingResponse('arbitrary_external_icon'),
        () async => brandingResponse('default', status: false),
        () async => brandingResponse(null),
        () async => throw http.ClientException('Offline'),
        () async => brandingResponse('default'),
      ];
      final service = EmployeeLauncherBranding(
        'https://staging.example.com',
        supported: true,
        client: MockClient((_) => responses.removeAt(0)()),
      );
      await service.refresh();
      for (var i = 0; i < 6; i++) {
        await service.refresh();
        expect(applied, ['smart_buildings']);
      }
      await service.refresh();
      expect(applied, ['smart_buildings', 'default']);
      service.close();
    },
  );

  test('unsupported platform and insecure host make no request', () async {
    int requests = 0;
    Future<http.Response> unexpected(http.Request _) async {
      requests++;
      return brandingResponse('erp_dashboard');
    }

    final unsupported = EmployeeLauncherBranding(
      'https://staging.example.com',
      supported: false,
      client: MockClient(unexpected),
    );
    final insecure = EmployeeLauncherBranding(
      'http://staging.example.com',
      supported: true,
      client: MockClient(unexpected),
    );
    await unsupported.refresh();
    await insecure.refresh();
    expect(requests, 0);
    expect(applied, isEmpty);
    unsupported.close();
    insecure.close();
  });

  test('concurrent startup/resume fetches are serialized', () async {
    var calls = 0;
    final completer = Completer<http.Response>();
    final service = EmployeeLauncherBranding(
      'https://staging.example.com',
      supported: true,
      client: MockClient((_) {
        calls++;
        return completer.future;
      }),
    );
    final first = service.refresh();
    final second = service.refresh();
    expect(identical(first, second), true);
    completer.complete(brandingResponse('erp_network'));
    await Future.wait([first, second]);
    expect(calls, 1);
    expect(applied, ['erp_network']);
    service.close();
  });

  test('missing platform bridge cannot break startup or reset icon', () async {
    messenger.setMockMethodCallHandler(employeeLauncherChannel, null);
    final service = EmployeeLauncherBranding(
      'https://staging.example.com',
      supported: true,
      client: MockClient((_) async => brandingResponse('erp_dashboard')),
    );
    await service.refresh();
    service.close();
  });

  testWidgets(
    'refreshes even on signed-out screen, pauses polling and resumes',
    (tester) async {
      final service = _CountingBranding();
      await tester.pumpWidget(
        EmployeeLauncherBrandingScope(
          branding: service,
          interval: const Duration(seconds: 10),
          child: const MaterialApp(home: Scaffold(body: Text('Signed out'))),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Signed out'), findsOneWidget);
      expect(service.calls, 1);
      for (var i = 0; i < 6; i++) {
        await tester.pump();
      }
      await tester.pump(const Duration(seconds: 10));
      await tester.pumpAndSettle();
      for (var i = 0; i < 6; i++) {
        await tester.pump();
      }
      expect(service.calls, 2);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump(const Duration(seconds: 20));
      expect(service.calls, 2);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(service.calls, 3);
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
    },
  );
}
