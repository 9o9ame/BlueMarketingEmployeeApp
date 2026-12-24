import 'package:flutter/material.dart';

import 'employee_motion.dart';
import 'employee_glass.dart';
import 'employee_scope.dart';
import 'live_employee_app.dart';
import 'premium_design.dart';
import 'employee_feedback.dart';
import 'crm_screens.dart' show isoDate;

class EmployeeAttendance extends StatefulWidget {
  const EmployeeAttendance({
    super.key,
    required this.api,
    required this.projectId,
    this.embedded = false,
    this.employeeId,
    this.supervisory = false,
  });
  final int? employeeId;
  final bool supervisory;
  bool get aggregate => supervisory && employeeId == null;
  final ApiClient api;
  final int projectId;
  final bool embedded;
  @override
  State<EmployeeAttendance> createState() => _EmployeeAttendanceState();
}

class _EmployeeAttendanceState extends State<EmployeeAttendance> {
  DateTime month = DateTime.now().toUtc().add(const Duration(hours: 5));
  int page = 1;
  late Future<List<Map<String, dynamic>>> data;
  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  void didUpdateWidget(covariant EmployeeAttendance oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.projectId != widget.projectId ||
        oldWidget.employeeId != widget.employeeId ||
        oldWidget.supervisory != widget.supervisory) {
      month = DateTime.now().toUtc().add(const Duration(hours: 5));
      page = 1;
      load();
    }
  }

  void load() {
    final p = employeeScopedQuery(
      widget.projectId,
      widget.supervisory ? widget.employeeId : null,
    );
    final bounds = {
      ...p,
      'date_from': isoDate(DateTime(month.year, month.month, 1)),
      'date_to': isoDate(DateTime(month.year, month.month + 1, 0)),
    };
    data = Future.wait([
      widget.api.call('GET', 'attendance/staff/today', query: p),
      widget.api.call('GET', 'attendance/staff/summary', query: bounds),
      widget.api.call(
        'GET',
        'attendance/staff/history',
        query: {...bounds, 'page': '$page', 'per_page': '40'},
      ),
    ]);
    if (mounted) setState(() {});
  }

  void change(int offset) {
    month = DateTime(month.year, month.month + offset, 1);
    page = 1;
    load();
  }

  Widget stat(String label, dynamic value, IconData icon, Color color) =>
      Expanded(
        child: BmSoftCard(
          padding: const EdgeInsets.all(10),
          child: Column(
            children: [
              Icon(icon, color: color),
              Text(
                label,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 11),
              ),
              Text(
                '${value ?? '—'}',
                style: const TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ],
          ),
        ),
      );
  @override
  Widget build(BuildContext context) {
    final body = FutureBuilder<List<Map<String, dynamic>>>(
      future: data,
      builder: (ctx, snap) {
        if (snap.connectionState == ConnectionState.waiting)
          return const Center(child: EmployeeMotionLoader());
        if (snap.hasError)
          return ErrorPanel(message: snap.error.toString(), retry: load);
        final r = snap.data!,
            info = objectOf(r[0]['data']),
            stats = objectOf(r[1]['data']),
            rows = listOf(r[2]['data']).map(objectOf).toList();
        final last = numberOf(objectOf(r[2]['meta'])['last_page']) ?? 1,
            now = DateTime.now().toUtc().add(const Duration(hours: 5));
        return RefreshIndicator(
          onRefresh: () async {
            load();
            try {
              await data;
            } catch (_) {}
          },
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.all(14),
            children: [
              const Text(
                'Attendance',
                style: TextStyle(
                  fontSize: 25,
                  fontWeight: FontWeight.w900,
                  color: BmColors.navy,
                ),
              ),
              const Text(
                'Attendance is recorded by the attendance machine. View your actual records here.',
              ),
              EmployeeGlassPanel(
                radius: 22,
                child: Row(
                  children: [
                    IconButton(
                      tooltip: 'Previous month',
                      onPressed: () => change(-1),
                      icon: const Icon(Icons.chevron_left),
                    ),
                    Expanded(
                      child: Text(
                        '${const ['January', 'February', 'March', 'April', 'May', 'June', 'July', 'August', 'September', 'October', 'November', 'December'][month.month - 1]} ${month.year}',
                        textAlign: TextAlign.center,
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Next month',
                      onPressed:
                          month.year < now.year ||
                              month.year == now.year && month.month < now.month
                          ? () => change(1)
                          : null,
                      icon: const Icon(Icons.chevron_right),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              BmSoftCard(
                child: Row(
                  children: [
                    const CircleAvatar(
                      backgroundColor: Color(0xFFD6F8ED),
                      child: Icon(Icons.fingerprint, color: BmColors.teal),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            attendanceMachineStatus(info['status']),
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              color: BmColors.navy,
                            ),
                          ),
                          if (info['status'] == 'another_project')
                            const Text(
                              'Attendance recorded in another project.',
                            )
                          else if (info['status'] == 'project_summary')
                            Text(
                              'Recorded employees: ${info['recorded_employees'] ?? '—'} · Open: ${info['open_punches'] ?? '—'} · Completed: ${info['completed_punches'] ?? '—'}',
                              style: const TextStyle(fontSize: 12),
                            )
                          else
                            Text(
                              'In: ${displayDate(info['check_in_time'])}\nOut: ${displayDate(info['check_out_time'])}',
                              style: const TextStyle(fontSize: 12),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  stat(
                    'Recorded days',
                    stats['recorded_days'],
                    Icons.event_available,
                    BmColors.blue,
                  ),
                  const SizedBox(width: 6),
                  stat(
                    'Completed',
                    stats['completed_punches'],
                    Icons.check_circle_outline,
                    BmColors.teal,
                  ),
                  const SizedBox(width: 6),
                  stat(
                    'Open',
                    stats['open_punches'],
                    Icons.schedule,
                    Colors.red.shade700,
                  ),
                ],
              ),
              const SizedBox(height: 14),
              if (!widget.aggregate)
                _AttendanceCalendar(
                  month: month,
                  rows: rows,
                  today: now,
                  completePage: last == 1,
                ),
              const SizedBox(height: 10),
              const EmployeeGlassPanel(
                radius: 18,
                padding: EdgeInsets.all(9),
                child: Row(
                  children: [
                    Icon(Icons.lock_outline, color: BmColors.navy, size: 19),
                    SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Machine records · Read only',
                        style: TextStyle(
                          color: BmColors.navy,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              const Text(
                'Attendance History',
                style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800),
              ),
              if (rows.isEmpty)
                const BmSoftCard(
                  child: Text('No attendance records for this month.'),
                ),
              for (final row in rows)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: BmSoftCard(
                    padding: EdgeInsets.zero,
                    child: ListTile(
                      leading: const Icon(
                        Icons.calendar_today_outlined,
                        color: BmColors.blue,
                      ),
                      title: Text(
                        widget.supervisory && row['employee_name'] != null
                            ? '${row['employee_name']} · ${displayDate(row['date'])}'
                            : displayDate(row['date']),
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                      subtitle: Text(
                        'In: ${displayDate(row['check_in_time'])}\nOut: ${displayDate(row['check_out_time'])}',
                      ),
                      trailing: BmStatusChip(
                        label: row['status'] == 'checked_out'
                            ? 'Completed'
                            : 'Open',
                        color: row['status'] == 'checked_out'
                            ? BmColors.teal
                            : Colors.orange.shade800,
                      ),
                    ),
                  ),
                ),
              if (last > 1)
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    IconButton(
                      tooltip: 'Previous page',
                      onPressed: page > 1
                          ? () {
                              page--;
                              load();
                            }
                          : null,
                      icon: const Icon(Icons.chevron_left),
                    ),
                    Text('Page $page / $last'),
                    IconButton(
                      tooltip: 'Next page',
                      onPressed: page < last
                          ? () {
                              page++;
                              load();
                            }
                          : null,
                      icon: const Icon(Icons.chevron_right),
                    ),
                  ],
                ),
            ],
          ),
        );
      },
    );
    return widget.embedded
        ? body
        : Scaffold(
            appBar: AppBar(title: const Text('Attendance')),
            body: body,
          );
  }
}

/// Month overview of actual server records only. No generated attendance,
/// no inferred absence/late designation and no write controls.
class _AttendanceCalendar extends StatelessWidget {
  const _AttendanceCalendar({
    required this.month,
    required this.rows,
    required this.today,
    required this.completePage,
  });
  final DateTime month, today;
  final List<Map<String, dynamic>> rows;
  final bool completePage;
  @override
  Widget build(BuildContext context) {
    final days = DateTime(month.year, month.month + 1, 0).day;
    final start = DateTime(month.year, month.month, 1).weekday - 1;
    final byDay = <int, bool>{};
    for (final row in rows) {
      final date = DateTime.tryParse('${row['date'] ?? ''}');
      if (date != null &&
          date.year == month.year &&
          date.month == month.month) {
        // Open if any punch on that date is still open.
        byDay[date.day] =
            (byDay[date.day] ?? true) && row['status'] == 'checked_out';
      }
    }
    return BmSoftCard(
      padding: const EdgeInsets.all(12),
      child: Column(
        children: [
          Row(
            children: [
              for (final label in const [
                'Mon',
                'Tue',
                'Wed',
                'Thu',
                'Fri',
                'Sat',
                'Sun',
              ])
                Expanded(
                  child: Center(
                    child: Text(
                      label,
                      style: const TextStyle(
                        color: BmColors.navy,
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 7),
          GridView.builder(
            padding: EdgeInsets.zero,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 7,
              mainAxisSpacing: 4,
              crossAxisSpacing: 4,
              childAspectRatio: 1.25,
            ),
            itemCount: start + days,
            itemBuilder: (context, index) {
              final day = index - start + 1;
              if (day < 1) return const SizedBox.shrink();
              final recorded = byDay.containsKey(day);
              final done = byDay[day] == true;
              final isToday =
                  month.year == today.year &&
                  month.month == today.month &&
                  day == today.day;
              final accent = recorded
                  ? (done ? EmployeeGlass.green : EmployeeGlass.amber)
                  : EmployeeGlass.muted;
              final label = recorded
                  ? (done ? 'Completed record' : 'Open record')
                  : 'No record shown';
              return Semantics(
                label: '${month.month}/$day · $label',
                child: EmployeeGlassPanel(
                  radius: 8,
                  tint: Color.lerp(
                    EmployeeGlass.ice,
                    accent,
                    recorded ? .21 : .025,
                  )!,
                  child: Center(
                    child: RichText(
                      text: TextSpan(
                        text: '$day',
                        style: TextStyle(
                          color: EmployeeGlass.readableAccent(accent),
                          fontWeight: isToday
                              ? FontWeight.w900
                              : FontWeight.w600,
                          fontSize: 13,
                          decoration: isToday
                              ? TextDecoration.underline
                              : TextDecoration.none,
                        ),
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              const BmStatusChip(
                label: 'Completed',
                color: EmployeeGlass.green,
              ),
              const BmStatusChip(label: 'Open', color: EmployeeGlass.amber),
              BmStatusChip(
                label: completePage
                    ? 'No record shown'
                    : 'Other days not on this page',
                color: EmployeeGlass.muted,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Read-only presentation: the API's historical self-punch flags are ignored.
String attendanceMachineStatus(dynamic status) {
  switch (status) {
    case 'project_summary':
      return 'Project attendance today';
    case 'not_checked_in':
      return 'No attendance recorded';
    case 'checked_in':
      return 'Machine check-in recorded';
    case 'checked_out':
      return 'Machine check-out recorded';
    case 'another_project':
      return 'Recorded in another project';
    default:
      return friendlyStatus(status);
  }
}
