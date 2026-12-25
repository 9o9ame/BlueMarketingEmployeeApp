import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:bluemarketing_employee/live_employee_app.dart';
import 'package:bluemarketing_employee/biometric_unlock.dart';
import 'package:bluemarketing_employee/remembered_accounts.dart';
import 'package:bluemarketing_employee/employee_glass.dart';
import 'package:bluemarketing_employee/employee_motion.dart';

class RenderBiometrics extends BiometricUnlock {
  @override
  Future<bool> verify() async => true;
}

void main() {
  testWidgets('real app glass dashboard, drawer and task page fit portrait', (
    tester,
  ) async {
    final capture = Platform.environment['SMART_ERP_CAPTURE_DIR'];
    final fonts = Platform.environment['SMART_ERP_ROBOTO_DIR'];
    final icons = Platform.environment['SMART_ERP_MATERIAL_ICONS'];
    if (capture != null && fonts != null) {
      final loader = FontLoader('Roboto');
      for (final file in ['Roboto_400Regular.ttf', 'Roboto_700Bold.ttf']) {
        final bytes = File('$fonts/$file').readAsBytesSync();
        loader.addFont(Future.value(ByteData.sublistView(bytes)));
      }
      await loader.load();
      if (icons != null) {
        final material = FontLoader('MaterialIcons');
        material.addFont(
          Future.value(ByteData.sublistView(File(icons).readAsBytesSync())),
        );
        await material.load();
      }
      final oldShadows = debugDisableShadows;
      debugDisableShadows = false;
      addTearDown(() => debugDisableShadows = oldShadows);
    }
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    const host = 'https://fixture.test';
    FlutterSecureStorage.setMockInitialValues({
      tokenKey: 'fixture-token',
      tokenHostKey: host,
      rememberedEmailKey: 'ahmed@example.test',
      biometricFlagKey: '1',
      RememberedAccounts.credentialKey('ahmed@example.test'): 'test-pass',
    });
    final date = DateTime.now().toUtc();
    final task = {
      'id': 12,
      'title': 'Inspect Site A',
      'description': 'Review the foundation and site report.',
      'status': 'in_progress',
      'display_status': 'in_progress',
      'priority': 'high',
      'due_date': date.toIso8601String().substring(0, 10),
      'deadline_at': date
          .add(const Duration(hours: 22, minutes: 25, seconds: 30))
          .toIso8601String(),
      'server_now': date.toIso8601String(),
      'timer_started_at': date
          .subtract(const Duration(minutes: 18, seconds: 42))
          .toIso8601String(),
      'tracked_seconds': 0,
      'elapsed_seconds': 1122,
      'timer_actions': ['pause'],
      'allowed_statuses': ['completed'],
      'history': [],
    };
    final api = ApiClient(
      host,
      httpClient: MockClient((request) async {
        final path = request.url.path;
        dynamic data;
        if (path.endsWith('/auth/me')) {
          data = {
            'user': {'name': 'Ahmed Khan', 'email': 'ahmed@example.test'},
            'permissions': [
              'read employee task',
              'read lead',
              'update lead',
              'create calllog',
            ],
            'role_names': ['employee'],
            'projects': [
              {'id': 4, 'name': 'Blue City'},
            ],
          };
        } else if (path.endsWith('/dashboard')) {
          data = {
            'tasks': {'pending': 12, 'in_progress': 3},
            'crm': {'total_leads': 8, 'overdue_followups': 2},
          };
        } else if (path.endsWith('/attendance/staff/today')) {
          data = {
            'status': 'checked_out',
            'check_in_time': '2026-12-24T04:02:00Z',
            'check_out_time': '2026-12-24T12:31:00Z',
          };
        } else if (path.endsWith('/tasks/summary')) {
          data = {'total': 3, 'pending': 2, 'in_progress': 1};
        } else if (path.endsWith('/tasks/12')) {
          data = task;
        } else if (path.endsWith('/tasks')) {
          data = [
            task,
            {
              'id': 13,
              'title': 'Prepare site report',
              'description': 'Compile findings and submit',
              'status': 'new',
              'priority': 'medium',
              'server_now': date.toIso8601String(),
              'deadline_at': date
                  .add(const Duration(days: 3))
                  .toIso8601String(),
            },
          ];
        } else if (path.endsWith('/crm/leads')) {
          data = [
            {
              'id': 22,
              'first_name': 'Ayesha',
              'last_name': 'Khan',
              'follow_up': '2026-12-24T10:00:00Z',
              'phone_number': '03001234567',
              'follow_status_label': 'Interested',
              'crm_priority': 'high',
            },
          ];
        } else if (path.endsWith('/notifications/realtime')) {
          data = {'enabled': false};
        } else {
          data = [];
        }
        return http.Response(
          jsonEncode({
            'status': true,
            'data': data,
            'meta': {'last_page': 1, 'unread_count': 2},
          }),
          200,
        );
      }),
    );
    final boundary = GlobalKey();
    await tester.pumpWidget(
      RepaintBoundary(
        key: boundary,
        child: BlueMarketingLiveApp(
          apiClient: api,
          biometricUnlock: RenderBiometrics(),
        ),
      ),
    );
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    tester.widget<LoginScreen>(find.byType(LoginScreen)).onFingerprint!();
    await tester.pumpAndSettle();
    expect(find.text('Welcome, Ahmed Khan'), findsOneWidget);
    expect(find.byType(EmployeeGlassPanel), findsWidgets);
    expect(find.byType(EmployeeAnimatedNavigation), findsOneWidget);
    expect(tester.takeException(), isNull);
    Future<void> snap(String name) async {
      if (capture == null) return;
      await tester.runAsync(() async {
        final render =
            boundary.currentContext!.findRenderObject()!
                as RenderRepaintBoundary;
        final image = await render.toImage(pixelRatio: 2);
        final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
        File('$capture/$name.png')
            .writeAsBytesSync(bytes!.buffer.asUint8List());
        image.dispose();
      });
    }

    await snap('dashboard');
    await tester.tap(find.byTooltip('Open menu'));
    await tester.pumpAndSettle();
    expect(find.byType(EmployeeCurvedDrawer), findsOneWidget);
    expect(find.text('My Leads'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await snap('drawer');
    expect(find.byTooltip('Close menu'), findsNothing);
    final nameText = tester.widget<Text>(
      find.byKey(const ValueKey('drawer-full-name')),
    );
    final brandText = tester.widget<Text>(
      find.byKey(const ValueKey('drawer-app-name')),
    );
    expect(nameText.maxLines, 1);
    expect(brandText.maxLines, 1);
    await tester.tapAt(const Offset(388, 420));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tasks'));
    await tester.pumpAndSettle();
    expect(find.text('My Tasks'), findsOneWidget);
    expect(find.text('Running timer'), findsOneWidget);
    expect(find.text('Deadline remaining'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await snap('tasks');
    await tester.tap(find.text('Inspect Site A'));
    await tester.pumpAndSettle();
    expect(find.text('Task Timer'), findsOneWidget);
    expect(find.text('Deadline remaining'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await snap('task-detail');
    await tester.pumpWidget(const SizedBox());
    if (capture != null && fonts != null) debugDisableShadows = true;
  });
}
