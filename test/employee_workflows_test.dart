import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:bluemarketing_employee/live_employee_app.dart';
import 'package:bluemarketing_employee/employee_tasks.dart';
import 'package:bluemarketing_employee/premium_design.dart';
import 'package:bluemarketing_employee/employee_attendance.dart';
import 'package:bluemarketing_employee/crm_screens.dart';
import 'package:bluemarketing_employee/task_notifications_screen.dart';

http.Response response(dynamic data, {Map<String, dynamic>? meta}) =>
    http.Response(
      jsonEncode({
        'status': true,
        'data': data,
        if (meta != null) 'meta': meta,
      }),
      200,
    );
ApiClient apiWith(Future<http.Response> Function(http.Request) handler) =>
    ApiClient('https://example.test', httpClient: MockClient(handler))
      ..token = 'fixture';
void main() {
  test('timer idempotency keys are UUID v4', () {
    final a = timerRequestKey(), b = timerRequestKey();
    expect(a, isNot(b));
    expect(
      a,
      matches(
        RegExp(
          r'^[a-f0-9]{8}-[a-f0-9]{4}-4[a-f0-9]{3}-[89ab][a-f0-9]{3}-[a-f0-9]{12}$',
        ),
      ),
    );
  });
  test('follow-up picker formats Pakistan wall time', () {
    expect(
      pktTimestamp(DateTime.utc(2026, 12, 24, 15, 6)),
      '2026-12-24 15:06:00',
    );
  });
  testWidgets('Task list scopes pending_work and opens server detail', (
    tester,
  ) async {
    final calls = <http.Request>[];
    final api = apiWith((r) async {
      calls.add(r);
      expect(r.url.queryParameters['project_id'], '4');
      if (r.url.path.endsWith('/summary'))
        return response({'total': 1, 'pending': 1});
      if (r.url.path.endsWith('/12'))
        return response({
          'id': 12,
          'title': 'Prepare report',
          'status': 'new',
          'allowed_statuses': ['completed'],
          'timer_actions': ['start'],
          'history': [],
        });
      return response(
        [
          {
            'id': 12,
            'title': 'Prepare report',
            'status': 'new',
            'priority': 'high',
          },
        ],
        meta: {'last_page': 1},
      );
    });
    await tester.pumpWidget(
      MaterialApp(home: EmployeeTasks(api: api, projectId: 4)),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pending (1)'));
    await tester.pumpAndSettle();
    expect(
      calls.any((r) => r.url.queryParameters['status'] == 'pending_work'),
      isTrue,
    );
    await tester.tap(find.text('Prepare report'));
    await tester.pumpAndSettle();
    expect(find.text('Task Timer'), findsOneWidget);
    expect(find.text('Mark completed'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    api.close();
  });
  testWidgets('Monthly attendance uses server counts and other project guard', (
    tester,
  ) async {
    final api = apiWith((r) async {
      expect(r.url.queryParameters['project_id'], '4');
      if (r.url.path.endsWith('/today'))
        return response({
          'status': 'another_project',
          'can_check_in': true,
          'can_check_out': true,
        });
      if (r.url.path.endsWith('/summary'))
        return response({
          'recorded_days': 3,
          'completed_punches': 2,
          'open_punches': 1,
        });
      return response([], meta: {'last_page': 1});
    });
    await tester.pumpWidget(
      MaterialApp(home: EmployeeAttendance(api: api, projectId: 4)),
    );
    await tester.pumpAndSettle();
    expect(
      find.text('Attendance recorded in another project.'),
      findsOneWidget,
    );
    expect(find.text('Check in'), findsNothing);
    expect(find.text('Check out'), findsNothing);
    expect(find.text('3'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    api.close();
  });
  testWidgets(
    'Leads filter uses server overdue scope and hides create action without permission',
    (tester) async {
      final requests = <http.Request>[];
      final api = apiWith((r) async {
        requests.add(r);
        return response([], meta: {'last_page': 1, 'total': 0});
      });
      await tester.pumpWidget(
        MaterialApp(
          home: CrmScreen(api: api, projectId: 4, permissions: const {}),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Overdue'));
      await tester.pumpAndSettle();
      expect(requests.last.url.queryParameters['follow_up_scope'], 'overdue');
      expect(requests.last.url.queryParameters['project_id'], '4');
      expect(find.text('New lead'), findsNothing);
      await tester.pumpWidget(const SizedBox());
      api.close();
    },
  );
  testWidgets('Inbox read updates shared API with project scope', (
    tester,
  ) async {
    const id = '4d9c27c0-7f01-4d8d-85ce-fceb9fedac29';
    final requests = <http.Request>[];
    final api = apiWith((r) async {
      requests.add(r);
      if (r.method == 'PATCH') return response({'unread_count': 0});
      return response(
        [
          {
            'id': id,
            'title': 'New task assigned',
            'message': 'Prepare report',
            'read_at': null,
            'module': 'tasks',
          },
        ],
        meta: {'last_page': 1, 'unread_count': 1},
      );
    });
    await tester.pumpWidget(
      MaterialApp(
        home: TaskNotificationsScreen(
          api: api,
          projectId: 4,
          permissions: const {},
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('New task assigned'), findsOneWidget);
    await tester.tap(find.byTooltip('Read status'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mark read'));
    await tester.pumpAndSettle();
    final patch = requests.singleWhere((r) => r.method == 'PATCH');
    expect(patch.url.path.endsWith('/notifications/$id/read'), isTrue);
    expect(jsonDecode(patch.body), {'project_id': 4, 'read': true});
    await tester.pumpWidget(const SizedBox());
    api.close();
  });

  testWidgets(
    'Task completion validates, cancels without mutation, and posts exact evidence',
    (tester) async {
      final patches = <Map<String, dynamic>>[];
      Map<String, dynamic> row = {
        'id': 12,
        'title': 'Prepare report',
        'status': 'new',
        'allowed_statuses': ['completed'],
        'timer_actions': ['start'],
        'delay_reason_required': true,
        'history': [],
      };
      final api = apiWith((r) async {
        if (r.method == 'PATCH') {
          patches.add(objectOf(jsonDecode(r.body)));
          row = {
            ...row,
            'status': 'completed',
            'allowed_statuses': [],
            'timer_actions': [],
          };
        }
        return response(row);
      });
      await tester.pumpWidget(
        MaterialApp(home: EmployeeTaskDetail(api: api, projectId: 4, id: 12)),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Mark completed'));
      await tester.pumpAndSettle();
      expect(find.text('Completion evidence'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(patches, isEmpty);
      await tester.tap(find.text('Mark completed'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byType(TextFormField).at(0),
        'Completed report',
      );
      await tester.enterText(
        find.byType(TextFormField).at(1),
        'Report reference',
      );
      await tester.enterText(find.byType(TextFormField).at(2), 'Traffic delay');
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();
      expect(find.text('Please confirm'), findsOneWidget);
      expect(patches, isEmpty);
      await tester.tap(find.text('Confirm'));
      await tester.pumpAndSettle();
      expect(patches.single, {
        'project_id': 4,
        'completion_note': 'Completed report',
        'proof': 'Report reference',
        'delay_reason': 'Traffic delay',
        'status': 'completed',
      });
      expect(find.text('Mark completed'), findsNothing);
      await tester.pumpWidget(const SizedBox());
      api.close();
    },
  );
  testWidgets(
    'Portrait workspace animates to task tab under actual permission',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final api = ApiClient(
        'https://example.test',
        httpClient: MockClient((r) async {
          if (r.url.path.endsWith('/dashboard'))
            return response({
              'tasks': {'pending': 2, 'in_progress': 1},
              'crm': {'total_leads': 4, 'overdue_followups': 2},
            });
          if (r.url.path.endsWith('/summary'))
            return response({'total': 3, 'pending': 2});
          if (r.url.path.endsWith('/today'))
            return response({'status': 'not_checked_in', 'can_check_in': true});
          return response([], meta: {'last_page': 1});
        }),
      );
      await tester.pumpWidget(
        MaterialApp(
          home: BmDashboard(
            api: api,
            profile: const {
              'user': {'name': 'QA Employee'},
              'role_names': ['employee'],
              'permissions': ['read employee task'],
              'projects': [
                {'id': 4, 'name': 'QA project'},
              ],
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
      expect(find.text('Smart Developer ERP'), findsOneWidget);
      expect(find.text('QA project'), findsOneWidget);
      expect(find.text('View records'), findsOneWidget);
      expect(find.text('Check in'), findsNothing);
      expect(find.text('Check out'), findsNothing);
      await tester.tap(find.text('Tasks'));
      await tester.pumpAndSettle();
      expect(find.text('My Tasks'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      api.close();
    },
  );
}
