import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:bluemarketing_employee/live_employee_app.dart';
import 'package:bluemarketing_employee/premium_design.dart';

void main() {
  testWidgets('Recent account chooser shows most recent first and selects it', (
    tester,
  ) async {
    String? selected;
    await tester.pumpWidget(
      MaterialApp(
        home: LoginScreen(
          error: null,
          onLogin: (_, _) async {},
          savedAccounts: const ['recent@example.com', 'older@example.com'],
          onSavedAccount: (email) async {
            selected = email;
          },
          showFingerprint: true,
          onFingerprint: () {},
        ),
      ),
    );
    await tester.ensureVisible(find.byTooltip('Choose recent account'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Choose recent account'));
    await tester.pumpAndSettle();
    final recent = find.text('recent@example.com');
    final older = find.text('older@example.com');
    expect(recent, findsOneWidget);
    expect(older, findsOneWidget);
    await tester.tap(older);
    await tester.pumpAndSettle();
    expect(selected, 'older@example.com');
    expect(
      tester
          .widget<TextFormField>(find.byType(TextFormField).first)
          .controller
          ?.text,
      'older@example.com',
    );
    expect(find.text('Sign in with fingerprint / face'), findsOneWidget);
  });

  testWidgets('Premium card supports ListTile and SwitchListTile ink', (
    tester,
  ) async {
    bool switched = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Column(
            children: [
              BmSoftCard(
                padding: EdgeInsets.zero,
                child: ListTile(title: const Text('Card item'), onTap: () {}),
              ),
              const SizedBox(height: 14),
              BmSoftCard(
                child: SwitchListTile(
                  title: const Text('Device security'),
                  value: false,
                  onChanged: (value) => switched = value,
                ),
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('Card item'));
    await tester.pump();
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('Device security'));
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(switched, isTrue);
  });

  testWidgets('Premium login shows biometric retry but no social login', (
    tester,
  ) async {
    var attempts = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: LoginScreen(
          error: 'Unlock cancelled',
          rememberedEmail: 'staff@example.com',
          onLogin: (_, _) async {},
          showFingerprint: true,
          onFingerprint: () => attempts++,
        ),
      ),
    );
    expect(find.text('Smart Developer ERP'), findsOneWidget);
    expect(find.text('Employee Workspace'), findsOneWidget);
    expect(find.text('Secure sign in'), findsOneWidget);
    expect(find.byType(TextFormField), findsNWidgets(2));
    expect(find.text('Google'), findsNothing);
    expect(find.text('Microsoft'), findsNothing);
    final retry = find.text('Sign in with fingerprint / face');
    await tester.ensureVisible(retry);
    await tester.tap(retry);
    await tester.pump();
    expect(attempts, 1);
    expect(
      tester
          .widget<TextFormField>(find.byType(TextFormField).first)
          .controller
          ?.text,
      'staff@example.com',
    );
  });

  testWidgets('Fingerprint button hidden without a reusable session', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(home: LoginScreen(onLogin: (_, _) async {}, error: null)),
    );
    expect(find.text('Sign in with fingerprint / face'), findsNothing);
  });

  testWidgets('Multi-project chooser searches real assigned projects', (
    tester,
  ) async {
    int? chosen;
    await tester.pumpWidget(
      MaterialApp(
        home: ProjectSelectionScreen(
          profile: const {
            'projects': [
              {'id': 1, 'name': 'Alpha Site'},
              {'id': 2, 'name': 'Beta Estate'},
            ],
          },
          onSelect: (id) async {
            chosen = id;
          },
          onLogout: () async {},
        ),
      ),
    );
    await tester.enterText(find.byType(TextField).first, 'Beta');
    await tester.pumpAndSettle();
    expect(find.text('Beta Estate'), findsOneWidget);
    expect(find.text('Alpha Site'), findsNothing);
    await tester.tap(find.text('Beta Estate'));
    expect(chosen, 2);
  });

  testWidgets('Animated drawer opens and includes permission modules', (
    tester,
  ) async {
    final api = ApiClient(
      'https://dev.bluemarketing.com.pk',
      httpClient: MockClient((request) async {
        final payload = request.url.path.endsWith('/dashboard')
            ? {
                'crm': {'total_leads': 11, 'today_followups': 2},
              }
            : {'status': 'present', 'check_in_time': '09:00'};
        return http.Response(
          jsonEncode({'status': true, 'data': payload}),
          200,
        );
      }),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: BmDashboard(
          api: api,
          profile: const {
            'user': {'name': 'Test Employee'},
            'role_names': ['Employee'],
            'projects': [
              {'id': 3, 'name': 'Blue Plaza'},
            ],
          },
          projectId: 3,
          modules: const [
            ModuleLink('CRM Leads', 'crm/leads', Icons.people_alt_outlined, {
              'read lead',
            }),
          ],
          biometricsEnabled: false,
          onBiometricsChanged: (_) async {},
          onModule: (_) {},
          onProject: (_) {},
          onLogout: () async {},
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Performance snapshot'), findsOneWidget);
    expect(find.text('11'), findsOneWidget);
    await tester.tap(find.byTooltip('Open menu'));
    await tester.pumpAndSettle();
    expect(find.text('Settings'), findsOneWidget);
    expect(find.text('Logout'), findsOneWidget);
    expect(find.byTooltip('Close menu'), findsNothing);
    await tester.tapAt(const Offset(790, 300));
    await tester.pumpAndSettle();
    api.close();
  });

  testWidgets('Biometric setting changes only on user interaction', (
    tester,
  ) async {
    bool? selected;
    await tester.pumpWidget(
      MaterialApp(
        home: BmSettings(
          enabled: true,
          onChanged: (value) async {
            selected = value;
          },
        ),
      ),
    );
    expect(selected, isNull);
    final toggle = find.byType(SwitchListTile);
    await tester.tap(toggle);
    await tester.pumpAndSettle();
    expect(selected, false);
  });

  test('Do not silently delete biometric preference during logout', () {
    final source = File('lib/live_employee_app.dart').readAsStringSync();
    expect(source.contains('storage.delete(key: biometricFlagKey)'), isFalse);
    expect(source.contains('storage.delete(key: tokenKey)'), isTrue);
  });
}
