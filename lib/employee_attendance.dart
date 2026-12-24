import 'package:flutter/material.dart';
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
  });
  final ApiClient api;
  final int projectId;
  final bool embedded;
  @override
  State<EmployeeAttendance> createState() => _EmployeeAttendanceState();
}

class _EmployeeAttendanceState extends State<EmployeeAttendance> {
  DateTime month = DateTime.now().toUtc().add(const Duration(hours: 5));
  int page = 1;
  bool busy = false;
  late Future<List<Map<String, dynamic>>> data;
  Map<String, dynamic>? today;
  @override
  void initState() {
    super.initState();
    load();
  }

  void load() {
    final p = {'project_id': '${widget.projectId}'};
    final bounds = {
      ...p,
      'date_from': isoDate(DateTime(month.year, month.month, 1)),
      'date_to': isoDate(DateTime(month.year, month.month + 1, 0)),
    };
    data =
        Future.wait([
          widget.api.call('GET', 'attendance/staff/today', query: p),
          widget.api.call('GET', 'attendance/staff/summary', query: bounds),
          widget.api.call(
            'GET',
            'attendance/staff/history',
            query: {...bounds, 'page': '$page', 'per_page': '20'},
          ),
        ]).then((v) {
          if (mounted) today = objectOf(v[0]['data']);
          return v;
        });
    if (mounted) setState(() {});
  }

  void change(int offset) {
    month = DateTime(month.year, month.month + offset, 1);
    page = 1;
    load();
  }

  Future<void> punch() async {
    if (busy || today == null) return;
    final a = today!['can_check_in'] == true
        ? 'check-in'
        : today!['can_check_out'] == true
        ? 'check-out'
        : null;
    if (a == null ||
        !await EmployeeFeedback.confirm(context, 'Record your $a now?') ||
        !mounted)
      return;
    setState(() => busy = true);
    try {
      await widget.api.call(
        'POST',
        'attendance/staff/$a',
        data: {'project_id': widget.projectId},
      );
      if (mounted) {
        EmployeeFeedback.success(context, 'Attendance recorded');
        load();
      }
    } catch (e) {
      if (mounted) await EmployeeFeedback.failure(context, e);
    } finally {
      if (mounted) setState(() => busy = false);
    }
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
          return const Center(child: CircularProgressIndicator());
        if (snap.hasError)
          return ErrorPanel(message: snap.error.toString(), retry: load);
        final r = snap.data!,
            info = objectOf(r[0]['data']),
            stats = objectOf(r[1]['data']),
            rows = listOf(r[2]['data']).map(objectOf);
        final last = numberOf(objectOf(r[2]['meta'])['last_page']) ?? 1,
            now = DateTime.now().toUtc().add(const Duration(hours: 5));
        final canIn = info['can_check_in'] == true,
            canOut = info['can_check_out'] == true;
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
              const Text('View and manage your attendance.'),
              Row(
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
                            friendlyStatus(info['status']),
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              color: BmColors.navy,
                            ),
                          ),
                          if (info['status'] == 'another_project')
                            const Text(
                              'Attendance recorded in another project.',
                            )
                          else
                            Text(
                              'In: ${displayDate(info['check_in_time'])}\nOut: ${displayDate(info['check_out_time'])}',
                              style: const TextStyle(fontSize: 12),
                            ),
                        ],
                      ),
                    ),
                    if (canIn || canOut)
                      FilledButton(
                        onPressed: busy ? null : punch,
                        child: Text(canIn ? 'Check in' : 'Check out'),
                      ),
                  ],
                ),
              ),
              if (busy) const LinearProgressIndicator(),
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
                        displayDate(row['date']),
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
