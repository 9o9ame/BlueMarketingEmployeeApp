import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:bluemarketing_employee/employee_glass.dart';
import 'package:bluemarketing_employee/employee_tasks.dart';
import 'package:bluemarketing_employee/employee_attendance.dart';
import 'package:bluemarketing_employee/crm_screens.dart';
import 'package:bluemarketing_employee/employee_scope.dart';
import 'package:bluemarketing_employee/live_employee_app.dart';
import 'package:bluemarketing_employee/biometric_unlock.dart';
import 'package:bluemarketing_employee/premium_design.dart';
import 'package:bluemarketing_employee/remembered_accounts.dart';

class ProfileTestBiometrics extends BiometricUnlock {
  @override
  Future<bool> verify() async => true;
}

const host = 'https://employee.example.test';
const profile = {
  'user': {'id': 1, 'name': 'QA Sales Officer', 'email': 'staff@example.test'},
  'projects': [
    {'id': 4, 'name': 'Blue City'},
    {'id': 5, 'name': 'Green City'},
  ],
  'permissions': ['read employee task', 'read lead'],
  'role_names': ['superadmin'],
  'supervision': {'tasks': true, 'attendance': false, 'crm': false},
  'can_switch_project': true,
};
http.Response ok(dynamic data, {Map<String, dynamic> meta = const {}}) =>
    http.Response(
      jsonEncode({'status': true, 'data': data, 'meta': meta}),
      200,
    );
void portrait(WidgetTester tester) {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

void main() {
  test('supervision flags are server-issued exact booleans, role name alone never turns on filters', () {
    expect(
      EmployeeSupervision.fromProfile({
        'role_names': ['superadmin'],
      }).any,
      isFalse,
    );
    expect(
      EmployeeSupervision.fromProfile({
        'supervision': {'tasks': 'true', 'attendance': 1},
      }).any,
      isFalse,
    );
    final s = EmployeeSupervision.fromProfile(profile);
    expect(s.tasks, isTrue);
    expect(s.attendance, isFalse);
    expect(s.crm, isFalse);
    expect(EmployeeSupervision.canSwitchProject(profile), isTrue);
    expect(
      EmployeeSupervision.canSwitchProject({
        ...profile,
        'can_switch_project': false,
      }),
      isFalse,
    );
  });
  test('profile multipart and authenticated avatar only use correct same-origin endpoint', () async {
    final requests = <http.Request>[];
    final api = ApiClient(
      host,
      httpClient: MockClient((r) async {
        requests.add(r);
        if (r.method == 'POST')
          return ok({
            'user': {'id': 1, 'name': 'Changed'},
          });
        return http.Response.bytes(
          [1, 2, 3],
          200,
          headers: {'content-type': 'image/png'},
        );
      }),
    )..token = 'actor-token';
    await api.updateOwnProfile(
      'Changed',
      Uint8List.fromList([1, 2, 3]),
      'profile.png',
      gender: 'female',
      phoneNumber: '03001234567',
    );
    final upload = requests.single;
    expect(upload.url.path, '/api/v1/mobile/profile');
    expect(upload.headers['Authorization'], 'Bearer actor-token');
    expect(upload.body, contains('name="name"'));
    expect(upload.body, contains('name="gender"'));
    expect(upload.body, contains('name="phone_number"'));
    expect(upload.body, contains('03001234567'));
    expect(upload.body, contains('name="avatar"; filename="profile.png"'));
    expect(upload.body, isNot(contains('employee_id')));
    final user = {
      'id': 1,
      'avatar': 'photo.png',
      'avatar_url': '$host/api/v1/mobile/profile/avatar?v=1',
    };
    expect(
      await api.profileAvatar({
        ...user,
        'avatar_url': 'https://elsewhere.test/api/v1/mobile/profile/avatar',
      }),
      isNull,
    );
    expect(
      await api.profileAvatar({...user, 'avatar_url': '$host/unrelated'}),
      isNull,
    );
    expect(requests.length, 1);
    expect(await api.profileAvatar(user), [1, 2, 3]);
    expect(requests.last.headers['Authorization'], 'Bearer actor-token');
    expect(requests.last.followRedirects, isFalse);
    await api.profileAvatar(user);
    expect(requests.length, 2);
    api.invalidateAvatar();
    await api.profileAvatar(user);
    expect(requests.length, 3);
    api.token = 'another-token';
    await api.profileAvatar(user);
    expect(requests.last.headers['Authorization'], 'Bearer another-token');
    api.close();
  });
  testWidgets(
    'mixed-capability employee filter scopes requests; project switch clears scope',
    (tester) async {
      portrait(tester);
      final requests = <http.Request>[];
      final oldReply = Completer<http.Response>();
      bool delayOld = false;
      final api = ApiClient(
        host,
        httpClient: MockClient((r) async {
          requests.add(r);
          final path = r.url.path, q = r.url.queryParameters;
          if (path.endsWith('/employees'))
            return ok(
              [
                {'id': 8, 'name': 'Employee Eight', 'employee_profile_id': 2},
              ],
              meta: {'last_page': 1},
            );
          if (path.endsWith('/dashboard'))
            return ok({
              'tasks': {
                'pending': q['employee_id'] == '8' ? 88 : 2,
                'in_progress': 0,
              },
              'crm': {'total_leads': 7, 'overdue_followups': 1},
            });
          if (path.endsWith('/today')) return ok({'status': 'not_checked_in'});
          if (path.endsWith('/realtime')) return ok({'enabled': false});
          if (path.endsWith('/tasks/summary'))
            return ok({'total': 1, 'pending': 1});
          if (path.endsWith('/tasks')) {
            if (delayOld && q['project_id'] == '4' && q['employee_id'] == '8')
              return oldReply.future;
            return ok(
              [
                {
                  'id': 12,
                  'title': q['project_id'] == '5'
                      ? 'Green project task'
                      : q['employee_id'] == '8'
                      ? 'Employee Eight task'
                      : 'Blue project task',
                  'priority': 'normal',
                  'status': 'new',
                  'assigned_to': 'Employee Eight',
                },
              ],
              meta: {'last_page': 1},
            );
          }
          return ok([], meta: {'last_page': 1, 'unread_count': 0});
        }),
      );
      int project = 4;
      await tester.pumpWidget(
        MaterialApp(
          home: StatefulBuilder(
            builder: (context, setState) => BmDashboard(
              api: api,
              profile: profile,
              projectId: project,
              modules: const [
                ModuleLink('CRM Leads', 'crm/leads', Icons.people_outline, {
                  'read lead',
                }),
              ],
              onModule: (_) {},
              onProject: (value) {
                if (value != null) setState(() => project = value);
              },
              onLogout: () async {},
              biometricsEnabled: false,
              onBiometricsChanged: (_) async {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('employee-scope-picker')),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const ValueKey('employee-scope-picker')));
      await tester.pumpAndSettle();
      expect(
        requests
            .where((r) => r.url.path.endsWith('/employees'))
            .single
            .url
            .queryParameters['project_id'],
        '4',
      );
      final before = requests.length;
      delayOld = true;
      await tester.tap(find.text('Employee Eight'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump();
      final filtered = requests
          .skip(before)
          .where((r) => r.url.queryParameters['employee_id'] == '8')
          .toList();
      expect(filtered.any((r) => r.url.path.endsWith('/dashboard')), isTrue);
      expect(filtered.any((r) => r.url.path.endsWith('/tasks')), isTrue);
      expect(
        filtered.any(
          (r) =>
              r.url.path.contains('crm/leads') ||
              r.url.path.contains('attendance/'),
        ),
        isFalse,
      );
      expect(find.text('Employee Eight'), findsOneWidget);
      // Switch project with the old selected-employee response still pending.
      await tester.tap(find.byTooltip('Switch project'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      await tester.tap(find.text('Green City'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      oldReply.complete(
        ok([
          {'id': 99, 'title': 'STALE PRIVATE OLD PROJECT', 'status': 'new'},
        ]),
      );
      await tester.pumpAndSettle();
      expect(find.text('All project employees'), findsOneWidget);
      expect(find.text('STALE PRIVATE OLD PROJECT'), findsNothing);
      expect(
        requests.where(
          (r) =>
              r.url.queryParameters['project_id'] == '5' &&
              r.url.queryParameters.containsKey('employee_id'),
        ),
        isEmpty,
      );
      await tester.pumpWidget(const SizedBox());
      api.close();
    },
  );
  testWidgets(
    'ordinary account never gets employee picker even with role-name text',
    (tester) async {
      portrait(tester);
      final requests = <http.Request>[];
      final api = ApiClient(
        host,
        httpClient: MockClient((r) async {
          requests.add(r);
          if (r.url.path.endsWith('/dashboard'))
            return ok({
              'tasks': {'pending': 1},
            });
          if (r.url.path.endsWith('/today'))
            return ok({'status': 'not_checked_in'});
          return ok([]);
        }),
      );
      await tester.pumpWidget(
        MaterialApp(
          home: BmDashboard(
            api: api,
            profile: {
              ...profile,
              'supervision': {
                'tasks': false,
                'attendance': false,
                'crm': false,
              },
            },
            projectId: 4,
            modules: const [],
            onModule: (_) {},
            onProject: (_) {},
            onLogout: () async {},
            biometricsEnabled: false,
            onBiometricsChanged: (_) async {},
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('employee-scope-picker')), findsNothing);
      expect(
        requests.any(
          (r) =>
              r.url.path.endsWith('/employees') ||
              r.url.queryParameters.containsKey('employee_id'),
        ),
        isFalse,
      );
      await tester.pumpWidget(const SizedBox());
      api.close();
    },
  );
  testWidgets(
    'drawer header single line, no X, 480ms animation both ways, swipe/back close',
    (tester) async {
      portrait(tester);
      final api = ApiClient(
        host,
        httpClient: MockClient(
          (r) async => ok(r.url.path.endsWith('/dashboard') ? {} : []),
        ),
      );
      await tester.pumpWidget(
        MaterialApp(
          home: BmDashboard(
            api: api,
            profile: {...profile, 'supervision': {}},
            projectId: 4,
            modules: const [],
            onModule: (_) {},
            onProject: (_) {},
            onLogout: () async {},
            biometricsEnabled: false,
            onBiometricsChanged: (_) async {},
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Open menu'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 220));
      final halfway = tester
          .widget<EmployeeCurvedDrawer>(find.byType(EmployeeCurvedDrawer))
          .progress;
      expect(halfway, greaterThan(0));
      expect(halfway, lessThan(1));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<Text>(find.byKey(const ValueKey('drawer-full-name')))
            .maxLines,
        1,
      );
      expect(
        tester
            .widget<Text>(find.byKey(const ValueKey('drawer-app-name')))
            .maxLines,
        1,
      );
      expect(find.byTooltip('Close menu'), findsNothing);
      await tester.binding.handlePopRoute();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 220));
      expect(find.byType(EmployeeCurvedDrawer), findsOneWidget);
      expect(
        tester
            .widget<EmployeeCurvedDrawer>(find.byType(EmployeeCurvedDrawer))
            .progress,
        lessThan(1),
      );
      await tester.pumpAndSettle();
      expect(find.byType(EmployeeCurvedDrawer), findsNothing);
      await tester.tap(find.byTooltip('Open menu'));
      await tester.pumpAndSettle();
      await tester.drag(
        find.byKey(const ValueKey('drawer-full-name')),
        const Offset(-150, 0),
      );
      await tester.pumpAndSettle();
      expect(find.byType(EmployeeCurvedDrawer), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      api.close();
    },
  );
  testWidgets(
    'edit self profile and change password confirms, retains bearer, clears only own stored credential',
    (tester) async {
      portrait(tester);
      const email = 'staff@example.test', other = 'another@example.test';
      FlutterSecureStorage.setMockInitialValues({
        tokenKey: 'actor-token',
        tokenHostKey: host,
        rememberedProjectKey: '4',
        biometricFlagKey: '1',
        rememberedEmailKey: email,
        RememberedAccounts.historyKey: jsonEncode([email, other]),
        RememberedAccounts.credentialKey(email): 'old-pass',
        RememberedAccounts.credentialKey(other): 'other-pass',
      });
      final requests = <http.Request>[];
      final thisProfile = {
        ...profile,
        'supervision': {},
        'role_names': ['employee'],
        'user': {
          ...objectOf(profile['user']),
          'gender': 'male',
          'phone_number': '03001234567',
        },
      };
      final api = ApiClient(
        host,
        httpClient: MockClient((r) async {
          requests.add(r);
          final path = r.url.path;
          if (path.endsWith('/auth/me')) return ok(thisProfile);
          if (path.endsWith('/profile/password'))
            return ok({'password_changed': true});
          if (path.endsWith('/profile'))
            return ok({
              'user': {
                'id': 1,
                'name': 'QA Updated Officer',
                'email': email,
                'gender': 'male',
                'phone_number': '03001234567',
                'avatar_url': null,
              },
            });
          if (path.endsWith('/dashboard'))
            return ok({
              'tasks': {'pending': 1, 'in_progress': 0},
            });
          if (path.endsWith('/today')) return ok({'status': 'not_checked_in'});
          if (path.endsWith('/realtime')) return ok({'enabled': false});
          return ok([], meta: {'last_page': 1, 'unread_count': 0});
        }),
      );
      await tester.pumpWidget(
        BlueMarketingLiveApp(
          apiClient: api,
          biometricUnlock: ProfileTestBiometrics(),
        ),
      );
      await tester.pumpAndSettle();
      tester.widget<LoginScreen>(find.byType(LoginScreen)).onFingerprint!();
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Settings'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Edit my profile'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byType(TextFormField).first,
        'QA Updated Officer',
      );
      expect(find.text('Gender'), findsOneWidget);
      expect(find.text('Phone number'), findsOneWidget);
      await tester.ensureVisible(find.text('Save changes'));
      await tester.tap(find.text('Save changes'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Confirm'));
      await tester.pumpAndSettle();
      expect(find.text('QA Updated Officer'), findsOneWidget);
      await tester.tap(find.text('Change password'));
      await tester.pumpAndSettle();
      final fields = find.byType(TextFormField);
      await tester.enterText(fields.at(0), 'old-pass');
      await tester.enterText(fields.at(1), 'new-pass-2027');
      await tester.enterText(fields.at(2), 'new-pass-2027');
      // button and app bar share the same title; button is actual last Text.
      final submit = find.descendant(
        of: find.byType(BmPrimaryButton),
        matching: find.text('Change password'),
      );
      await tester.ensureVisible(submit);
      await tester.tap(submit);
      await tester.pumpAndSettle();
      expect(
        requests.where((r) => r.url.path.endsWith('/profile/password')),
        isEmpty,
      );
      await tester.tap(find.text('Confirm'));
      await tester.pumpAndSettle();
      final change = requests
          .where((r) => r.url.path.endsWith('/profile/password'))
          .single;
      expect(jsonDecode(change.body), {
        'current_password': 'old-pass',
        'password': 'new-pass-2027',
        'password_confirmation': 'new-pass-2027',
      });
      expect(change.headers['Authorization'], 'Bearer actor-token');
      final storage = const FlutterSecureStorage();
      expect(await storage.read(key: tokenKey), 'actor-token');
      expect(
        await storage.read(key: RememberedAccounts.credentialKey(email)),
        isNull,
      );
      expect(
        await storage.read(key: RememberedAccounts.credentialKey(other)),
        'other-pass',
      );
      expect(find.byType(SwitchListTile), findsOneWidget);
      expect(
        tester.widget<SwitchListTile>(find.byType(SwitchListTile)).value,
        isFalse,
      );
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.text('Welcome, QA Updated Officer'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    },
  );
  testWidgets(
    'task, attendance and CRM records carry selected employee on reads but do not expose unauthorized actions',
    (tester) async {
      portrait(tester);
      final requests = <http.Request>[];
      final api = ApiClient(
        host,
        httpClient: MockClient((r) async {
          requests.add(r);
          final p = r.url.path;
          if (p.endsWith('/tasks/summary')) return ok({'total': 1});
          if (p.endsWith('/tasks/12'))
            return ok({
              'id': 12,
              'title': 'Employee task',
              'status': 'new',
              'assigned_to': 'Employee Eight',
              'timer_actions': [],
              'allowed_statuses': [],
              'history': [],
            });
          if (p.endsWith('/tasks'))
            return ok(
              [
                {
                  'id': 12,
                  'title': 'Employee task',
                  'status': 'new',
                  'assigned_to': 'Employee Eight',
                },
              ],
              meta: {'last_page': 1},
            );
          if (p.endsWith('/attendance/staff/today'))
            return ok({'status': 'checked_out'});
          if (p.endsWith('/attendance/staff/summary'))
            return ok({'recorded_days': 1, 'completed_punches': 1});
          if (p.endsWith('/attendance/staff/history'))
            return ok(
              [
                {
                  'date': '2026-12-24',
                  'employee_name': 'Employee Eight',
                  'status': 'checked_out',
                },
              ],
              meta: {'last_page': 1},
            );
          if (p.endsWith('/crm/leads/22/history')) return ok([]);
          if (p.endsWith('/crm/leads/22'))
            return ok({
              'id': 22,
              'first_name': 'Example',
              'last_name': 'Lead',
              'status': 'active',
              'capabilities': {},
              'assigned_users': [
                {'id': 8, 'name': 'Employee Eight'},
              ],
            });
          if (p.endsWith('/crm/leads'))
            return ok(
              [
                {
                  'id': 22,
                  'first_name': 'Example',
                  'last_name': 'Lead',
                  'assigned_users': [
                    {'id': 8, 'name': 'Employee Eight'},
                  ],
                },
              ],
              meta: {'last_page': 1},
            );
          return ok([]);
        }),
      )..token = 'actor-token';
      await tester.pumpWidget(
        MaterialApp(
          home: EmployeeTasks(
            api: api,
            projectId: 4,
            employeeId: 8,
            supervisory: true,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Project Tasks'), findsWidgets);
      expect(find.text('Assigned to: Employee Eight'), findsOneWidget);
      await tester.tap(find.text('Employee task'));
      await tester.pumpAndSettle();
      expect(find.text('No timer actions available.'), findsOneWidget);
      expect(find.text('Mark completed'), findsNothing);
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
      await tester.pumpWidget(
        MaterialApp(
          home: EmployeeAttendance(
            api: api,
            projectId: 4,
            employeeId: 8,
            supervisory: true,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Check in'), findsNothing);
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
      await tester.pumpWidget(
        MaterialApp(
          home: CrmScreen(
            api: api,
            projectId: 4,
            employeeId: 8,
            supervisory: true,
            permissions: const {},
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Project Leads'), findsWidgets);
      expect(find.text('Assigned: Employee Eight'), findsOneWidget);
      await tester.tap(find.text('Example Lead'));
      await tester.pumpAndSettle();
      expect(find.text('Add activity'), findsNothing);
      expect(
        requests.every(
          (r) =>
              r.method == 'GET' &&
              r.url.queryParameters['project_id'] == '4' &&
              r.url.queryParameters['employee_id'] == '8',
        ),
        isTrue,
      );
      expect(
        requests.any((r) => r.url.path.endsWith('/crm/leads/22/history')),
        isTrue,
      );
      await tester.pumpWidget(const SizedBox());
      api.close();
    },
  );
}
