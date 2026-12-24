import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:bluemarketing_employee/employee_alerts.dart';
import 'package:bluemarketing_employee/employee_inbox_sync.dart';
import 'package:bluemarketing_employee/live_employee_app.dart';

const first = '11111111-1111-4111-8111-111111111111';
const second = '22222222-2222-4222-8222-222222222222';
const third = '33333333-3333-4333-8333-333333333333';
Map<String, dynamic> row(
  String id,
  int seconds, {
  String revision = 'initial',
  int project = 4,
  bool read = false,
}) => {
  'id': id,
  'project_id': project,
  'revision': revision,
  'activity_at': DateTime.utc(2026, 12, 24, 10, 0, seconds).toIso8601String(),
  'read_at': read ? '2026-12-24T10:01:00Z' : null,
  'message': 'PRIVATE LEAD AND PHONE MUST NEVER APPEAR IN SYSTEM NOTIFICATION',
};
void main() {
  test(
    'baseline suppresses historic inbox; new unread revisions claim once across transports',
    () {
      final l = EmployeeAlertLedger()..begin('a', 4);
      expect(l.observe('a', 4, [row(first, 0)]), isEmpty);
      expect(l.claim('a', EmployeeAlertHint.parse(row(first, 0))!), isFalse);
      final fresh = l.observe('a', 4, [row(second, 1), row(first, 0)]);
      expect(fresh.map((h) => h.id), [second]);
      expect(l.claim('a', fresh.single), isFalse);
      final revised = row(second, 2, revision: 'new-revision');
      expect(l.claim('a', EmployeeAlertHint.parse(revised)!), isTrue);
      expect(l.observe('a', 4, [revised, row(first, 0)]), isEmpty);
      expect(l.observe('a', 4, [row(third, 3, read: true), revised]), isEmpty);
      expect(l.observe('a', 4, [row(third, 3), revised]), isEmpty);
    },
  );
  test(
    'baseline on resume/project switch avoids background FCM replay and old rows',
    () {
      final l = EmployeeAlertLedger()..begin('a', 4);
      l.observe('a', 4, [row(first, 0)]);
      l.begin('a', 4);
      expect(l.observe('a', 4, [row(second, 3), row(first, 0)]), isEmpty);
      expect(l.observe('a', 4, [row(third, 1), row(second, 3)]), isEmpty);
      l.begin('a', 5);
      expect(l.observe('a', 5, [row(third, 4, project: 5)]), isEmpty);
      expect(l.claim('b', EmployeeAlertHint.parse(row(second, 5))!), isFalse);
      l.begin('b', 4);
      expect(l.observe('b', 4, [row(first, 0)]), isEmpty);
      expect(l.observe('b', 4, [row(second, 1)]).single.id, second);
    },
  );
  test(
    'Android payload only contains authenticated lookup hints and same FCM tag',
    () {
      final h = EmployeeAlertHint.parse(row(first, 0, revision: 'abc-123'))!;
      expect(h.tag, 'sde-inbox-$first-abc-123');
      expect(h.notificationId, greaterThan(0));
      expect(
        h.notificationId,
        isNot(EmployeeAlertHint(second, 4, 'abc-123').notificationId),
      );
      expect(employeeAlertChannel, 'smart_developer_erp_alerts');
      expect(jsonDecode(h.payload), {
        'notification_id': first,
        'project_id': 4,
        'revision': 'abc-123',
      });
      expect(EmployeeAlertHint.fromPayload(h.payload)?.key, h.key);
      expect(
        EmployeeAlertHint.parse({
          'notification_id': 'https://evil.test',
          'project_id': 4,
        }),
        isNull,
      );
      expect(
        EmployeeAlertHint.parse(row(first, 0, project: 5), project: 4),
        isNull,
      );
      expect(EmployeeAlertHint.fromPayload('{invalid'), isNull);
    },
  );
  test(
    'foreground poll reads actual scoped inbox, dedupes repeated alerts and stops on logout',
    () async {
      var rows = [row(first, 0)];
      final alerts = <String>[];
      final api = ApiClient(
        'https://example.test',
        httpClient: MockClient((r) async {
          if (r.url.path.endsWith('/realtime')) {
            return http.Response(
              jsonEncode({
                'status': true,
                'data': {'enabled': false},
              }),
              200,
            );
          }
          expect(r.url.queryParameters['project_id'], '4');
          expect(r.url.queryParameters['status'], 'all');
          return http.Response(
            jsonEncode({
              'status': true,
              'data': rows,
              'meta': {'unread_count': rows.length},
            }),
            200,
          );
        }),
      )..token = 'fixture';
      final sync = EmployeeInboxSync(
        api,
        ledger: EmployeeAlertLedger(),
        onAlert: (session, h, count) async {
          expect(session, 'fixture');
          expect(count, 1);
          alerts.add(h.id);
        },
      );
      sync.start(4);
      await Future<void>.delayed(Duration.zero);
      expect(sync.unread, 1);
      expect(alerts, isEmpty);
      rows = [row(second, 1), row(first, 0)];
      await sync.refresh();
      await sync.refresh(changed: true);
      expect(alerts, [second]);
      expect(sync.unread, 2);
      sync.stop();
      api.token = null;
      rows = [row(third, 2)];
      await sync.refresh();
      expect(alerts, [second]);
      sync.dispose();
      api.close();
    },
  );
}
