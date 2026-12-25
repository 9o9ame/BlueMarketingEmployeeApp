import 'package:bluemarketing_employee/employee_motion.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('Startup reveal gates the first screen only and releases it', (
    tester,
  ) async {
    Widget app(String screen) => MaterialApp(
      home: EmployeeStartupGate(
        logo: const Icon(Icons.apartment, size: 70),
        child: Scaffold(body: Text(screen)),
      ),
    );
    await tester.pumpWidget(app('Login screen'));
    expect(find.text('Login screen'), findsNothing);
    await tester.pump(const Duration(milliseconds: 700));
    expect(find.text('Smart'), findsOneWidget);
    expect(find.text('Developer'), findsOneWidget);
    expect(find.text('ERP'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 1400));
    await tester.pump();
    expect(find.text('Login screen'), findsNothing);
    await tester.pump(const Duration(milliseconds: 1900));
    await tester.pump();
    expect(find.text('Login screen'), findsOneWidget);
    await tester.pumpWidget(app('Employee dashboard'));
    expect(find.text('Employee dashboard'), findsOneWidget);
    expect(find.text('Smart'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Reduce motion bypasses startup and leaves the loader static', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(disableAnimations: true),
          child: EmployeeStartupGate(
            logo: const Icon(Icons.apartment),
            child: const Scaffold(body: Center(child: EmployeeMotionLoader())),
          ),
        ),
      ),
    );
    expect(find.byType(EmployeeMotionLoader), findsOneWidget);
    expect(find.text('Smart'), findsNothing);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'Capsule travel preserves selected state, labels and disabled actions',
    (tester) async {
      var selected = 0;
      final taps = <int>[];
      await tester.pumpWidget(
        MaterialApp(
          home: StatefulBuilder(
            builder: (context, setState) => Scaffold(
              bottomNavigationBar: EmployeeAnimatedNavigation(
                selectedIndex: selected,
                destinations: const [
                  EmployeeNavDestination(
                    label: 'Home',
                    icon: Icons.home_outlined,
                  ),
                  EmployeeNavDestination(
                    label: 'Tasks',
                    icon: Icons.assignment_outlined,
                    enabled: false,
                  ),
                  EmployeeNavDestination(
                    label: 'Attendance',
                    icon: Icons.access_time,
                  ),
                  EmployeeNavDestination(
                    label: 'Leads',
                    icon: Icons.people_outline,
                  ),
                  EmployeeNavDestination(label: 'More', icon: Icons.more_horiz),
                ],
                onSelected: (i) {
                  taps.add(i);
                  if (i != 4) setState(() => selected = i);
                },
              ),
            ),
          ),
        ),
      );
      final home = tester.getTopLeft(find.byType(AnimatedPositioned));
      await tester.tap(find.text('Tasks'));
      expect(taps, isEmpty);
      await tester.tap(find.text('Leads'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 140));
      final intermediate = tester.getTopLeft(find.byType(AnimatedPositioned));
      await tester.pumpAndSettle();
      final leads = tester.getTopLeft(find.byType(AnimatedPositioned));
      expect(intermediate.dx, greaterThan(home.dx));
      expect(intermediate.dx, lessThan(leads.dx));
      expect(selected, 3);
      await tester.tap(find.text('More'));
      await tester.pumpAndSettle();
      expect(taps, [3, 4]);
      expect(selected, 3);
      expect(find.text('Attendance'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('Press feedback executes the action once', (tester) async {
    int count = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: EmployeePressable(
            onTap: () => count++,
            child: const Text('Save'),
          ),
        ),
      ),
    );
    final gesture = await tester.startGesture(
      tester.getCenter(find.text('Save')),
    );
    await tester.pump(const Duration(milliseconds: 100));
    expect(count, 0);
    await gesture.up();
    await tester.pumpAndSettle();
    expect(count, 1);
    expect(tester.takeException(), isNull);
  });
}
