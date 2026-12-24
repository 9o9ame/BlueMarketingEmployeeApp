import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:bluemarketing_employee/employee_glass.dart';
import 'package:bluemarketing_employee/employee_task_clock.dart';
import 'package:bluemarketing_employee/employee_notification_glass.dart';
import 'package:bluemarketing_employee/employee_alerts.dart';

const utcClock = '2026-12-24T00:00:00Z';
const deadline = '2026-12-25T00:00:00Z';
Map<String, dynamic> row({String status = 'in_progress'}) => {
  'id': 9,
  'status': status,
  'timer_started_at': '2026-12-23T23:59:30Z',
  'elapsed_seconds': 90,
  'tracked_seconds': 60,
  'server_now': utcClock,
  'deadline_at': deadline,
  'due_date': '2026-12-24',
};

void main() {
  test('strong contrast on actual dark lens and deepest ice glass', () {
    const floor = Color(0xFFD4E5F5);
    for (final foreground in [
      EmployeeGlass.ink,
      EmployeeGlass.muted,
      EmployeeGlass.cobalt,
      EmployeeGlass.red,
      EmployeeGlass.amber,
      EmployeeGlass.green,
      EmployeeGlass.darkCyan,
    ]) {
      expect(
        EmployeeGlass.contrast(foreground, floor),
        greaterThanOrEqualTo(4.5),
        reason: '$foreground',
      );
    }
    for (final color in EmployeeGlass.sapphire.colors) {
      expect(
        EmployeeGlass.contrast(Colors.white, color),
        greaterThanOrEqualTo(4.5),
      );
    }
    for (final accent in [
      Colors.orange,
      Colors.greenAccent,
      Colors.cyanAccent,
      Colors.redAccent,
    ]) {
      expect(
        EmployeeGlass.contrast(EmployeeGlass.readableAccent(accent), floor),
        greaterThanOrEqualTo(4.5),
      );
    }
  });
  test(
    'timer and reverse deadline are server anchored, last day, terminal safe',
    () {
      final t = EmployeeTaskTiming(row(), localNow: DateTime.utc(1999));
      expect(t.running, isTrue);
      expect(EmployeeTaskTiming.format(t.elapsed(Duration.zero)), '00:01:30');
      expect(
        EmployeeTaskTiming.format(t.elapsed(const Duration(seconds: 34))),
        '00:02:04',
      );
      expect(t.showDeadline(Duration.zero), isTrue);
      expect(
        t.remainingText(const Duration(hours: 1, minutes: 34, seconds: 30)),
        '22:25:30',
      );
      expect(t.overdue(const Duration(hours: 24)), isTrue);
      expect(t.remainingText(const Duration(days: 2)), '00:00:00');
      expect(
        EmployeeTaskTiming({...row(), 'deadline_at': '2026-12-25T00:00:01Z'})
            .showDeadline(Duration.zero),
        isFalse,
      );
      final done = EmployeeTaskTiming(row(status: 'completed'));
      expect(done.running, isFalse);
      expect(done.elapsed(const Duration(hours: 8)), 60);
      expect(done.showDeadline(Duration.zero), isFalse);
      final paused = EmployeeTaskTiming({...row(), 'timer_started_at': null});
      expect(paused.elapsed(const Duration(hours: 8)), 60);
    },
  );
  test('date-only legacy deadline follows Pakistan exclusive midnight', () {
    final t = EmployeeTaskTiming({
      'due_date': '2026-12-24',
      'status': 'new',
    }, localNow: DateTime.utc(2026, 12, 23, 18, 59, 59));
    expect(t.deadline, DateTime.utc(2026, 12, 24, 19));
    expect(t.showDeadline(Duration.zero), isFalse);
    expect(t.showDeadline(const Duration(seconds: 1)), isTrue);
    expect(t.overdue(const Duration(hours: 24, seconds: 1)), isTrue);
    expect(EmployeeTaskTiming({'due_date': '2026-02-30'}).deadline, isNull);
  });
  test(
    'receipt age starts at API acceptance even if list tile mounts late',
    () async {
      final task = row();
      EmployeeTaskReceipt.stamp({
        'data': [task],
      });
      final first = EmployeeTaskReceipt.age(task)!;
      await Future<void>.delayed(const Duration(milliseconds: 35));
      expect(EmployeeTaskReceipt.age(task)!, greaterThan(first));
      expect(EmployeeTaskReceipt.wall(task), isNotNull);
      final copied = Map<String, dynamic>.from(task);
      expect(EmployeeTaskReceipt.age(copied)!, greaterThanOrEqualTo(first));
    },
  );
  testWidgets(
    'running and deadline counters tick on shared pulse and stop at terminal',
    (tester) async {
      var elapsed = Duration.zero;
      Widget app(Map<String, dynamic> data) => MaterialApp(
        home: Scaffold(
          body: EmployeeTaskCounters(
            row: data,
            large: true,
            elapsedSince: () => elapsed,
          ),
        ),
      );
      await tester.pumpWidget(app(row()));
      expect(find.text('00:01:30'), findsOneWidget);
      expect(find.text('24:00:00'), findsOneWidget);
      elapsed = const Duration(seconds: 1);
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('00:01:31'), findsOneWidget);
      expect(find.text('23:59:59'), findsOneWidget);
      elapsed = const Duration(hours: 24);
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('Deadline passed · Overdue'), findsOneWidget);
      expect(find.text('00:00:00'), findsOneWidget);
      await tester.pumpWidget(app(row(status: 'completed')));
      expect(find.text('Running timer'), findsNothing);
      expect(find.text('Deadline passed · Overdue'), findsNothing);
      expect(find.text('00:01:00'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    },
  );
  test('native alert title and concise description are meaningful, payload lookup-only', () {
    final hint = EmployeeAlertHint.parse({
      'id': '11111111-1111-4111-8111-111111111111',
      'project_id': 4,
      'priority': 'urgent',
      'title': '<b>Task overdue</b>',
      'message': 'Inspect site\nby 4pm',
      'revision': 'v1',
    })!;
    expect(hint.priority, EmployeeAlertPriority.high);
    expect(hint.trayTitle, 'HIGH · Task overdue');
    expect(hint.trayMessage(1), 'Inspect site by 4pm');
    expect(jsonDecode(hint.payload), {
      'notification_id': hint.id,
      'project_id': 4,
      'revision': 'v1',
    });
    expect(
      EmployeeAlertPriority.values.map((p) => p.channel).toSet().length,
      3,
    );
    expect(
      EmployeeAlertHint.displayText(List.filled(220, 'x').join()).runes.length,
      140,
    );
  });
  testWidgets(
    'glass priority card uses explicit priority text and view action',
    (tester) async {
      var tapped = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: EmployeeNotificationPanel(
              priority: EmployeeAlertPriority.high,
              title: 'Task overdue',
              message: 'Inspect site',
              module: 'tasks',
              onTap: () => tapped++,
            ),
          ),
        ),
      );
      expect(find.text('HIGH PRIORITY'), findsOneWidget);
      expect(find.text('Task overdue'), findsOneWidget);
      await tester.tap(find.text('View task'));
      await tester.pump();
      expect(tapped, 1);
      expect(tester.takeException(), isNull);
    },
  );
}
