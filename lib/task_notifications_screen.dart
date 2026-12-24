import 'dart:async';

import 'package:flutter/material.dart';

import 'employee_motion.dart';
import 'premium_design.dart';
import 'live_employee_app.dart';
import 'employee_feedback.dart';
import 'employee_tasks.dart';
import 'employee_attendance.dart';
import 'crm_screens.dart';

class TaskNotificationsScreen extends StatefulWidget {
  const TaskNotificationsScreen({
    super.key,
    required this.api,
    required this.projectId,
    required this.permissions,
    this.onChanged,
    this.refreshSignal,
  });
  final ApiClient api;
  final int projectId;
  final Set<String> permissions;
  final VoidCallback? onChanged;
  final Listenable? refreshSignal;
  @override
  State<TaskNotificationsScreen> createState() =>
      _TaskNotificationsScreenState();
}

class _TaskNotificationsScreenState extends State<TaskNotificationsScreen> {
  late Future<Map<String, dynamic>> data;
  String filter = 'all';
  int page = 1;
  bool busy = false;
  Timer? poll;
  String? session;
  @override
  void initState() {
    super.initState();
    session = widget.api.token;
    load();
    widget.refreshSignal?.addListener(refresh);
    if (widget.refreshSignal == null)
      poll = Timer.periodic(const Duration(seconds: 30), (_) => refresh());
  }

  @override
  void dispose() {
    poll?.cancel();
    widget.refreshSignal?.removeListener(refresh);
    super.dispose();
  }

  void refresh() {
    if (mounted &&
        !busy &&
        session == widget.api.token &&
        ModalRoute.of(context)?.isCurrent == true)
      load();
  }

  void load() {
    data = widget.api.call(
      'GET',
      'notifications',
      query: {
        'project_id': '${widget.projectId}',
        'status': filter,
        'page': '$page',
        'per_page': '25',
      },
    );
    if (mounted) setState(() {});
  }

  Future<void> mark(String? id, bool read) async {
    if (busy || session != widget.api.token) return;
    if (id == null &&
        (!await EmployeeFeedback.confirm(
              context,
              'Mark all notifications as read?',
            ) ||
            !mounted))
      return;
    setState(() => busy = true);
    try {
      await widget.api.call(
        id == null ? 'POST' : 'PATCH',
        id == null ? 'notifications/read-all' : 'notifications/$id/read',
        data: {'project_id': widget.projectId, if (id != null) 'read': read},
      );
      if (mounted && session == widget.api.token) {
        page = 1;
        load();
        widget.onChanged?.call();
      }
    } catch (e) {
      if (mounted) await EmployeeFeedback.failure(context, e);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> open(Map<String, dynamic> row) async {
    if (busy || session != widget.api.token) return;
    final id = row['id']?.toString();
    if (id == null) return;
    setState(() => busy = true);
    try {
      await openEmployeeNotification(
        context,
        api: widget.api,
        projectId: widget.projectId,
        notificationId: id,
        permissions: widget.permissions,
        onChanged: widget.onChanged,
      );
      if (mounted && session == widget.api.token) load();
    } catch (e) {
      if (mounted) await EmployeeFeedback.failure(context, e);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Notifications')),
    body: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Padding(
          padding: EdgeInsets.fromLTRB(16, 10, 16, 0),
          child: Text('Stay updated with your tasks and leads.'),
        ),
        Padding(
          padding: const EdgeInsets.all(10),
          child: Row(
            children: [
              for (final f in ['all', 'unread', 'read'])
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 3),
                    child: ChoiceChip(
                      label: Text(friendlyStatus(f)),
                      selected: filter == f,
                      onSelected: (_) {
                        filter = f;
                        page = 1;
                        load();
                      },
                    ),
                  ),
                ),
            ],
          ),
        ),
        if (busy) const LinearProgressIndicator(),
        Expanded(
          child: FutureBuilder<Map<String, dynamic>>(
            future: data,
            builder: (ctx, snap) {
              if (snap.connectionState == ConnectionState.waiting &&
                  !snap.hasData)
                return const Center(child: EmployeeMotionLoader());
              if (snap.hasError)
                return ErrorPanel(message: snap.error.toString(), retry: load);
              final meta = objectOf(snap.data?['meta']),
                  rows = listOf(snap.data?['data']).map(objectOf),
                  last = numberOf(meta['last_page']) ?? 1;
              return Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    child: Row(
                      children: [
                        BmStatusChip(
                          label: '${meta['unread_count'] ?? '—'} unread',
                        ),
                        const Spacer(),
                        TextButton.icon(
                          onPressed: busy || numberOf(meta['unread_count']) == 0
                              ? null
                              : () => mark(null, true),
                          icon: const Icon(Icons.done_all),
                          label: const Text('Mark all read'),
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: RefreshIndicator(
                      onRefresh: () async {
                        load();
                        try {
                          await data;
                        } catch (_) {}
                      },
                      child: ListView(
                        physics: const AlwaysScrollableScrollPhysics(),
                        padding: const EdgeInsets.all(12),
                        children: [
                          if (rows.isEmpty)
                            const BmSoftCard(
                              child: Text('No notifications here.'),
                            ),
                          for (final row in rows)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 8),
                              child: BmSoftCard(
                                padding: EdgeInsets.zero,
                                child: ListTile(
                                  leading: CircleAvatar(
                                    backgroundColor: row['read_at'] == null
                                        ? const Color(0xFFDCEAFF)
                                        : Colors.grey.shade100,
                                    child: Icon(
                                      row['module'] == 'tasks'
                                          ? Icons.assignment_outlined
                                          : row['module'] == 'attendance'
                                          ? Icons.fingerprint
                                          : row['module'] == 'crm'
                                          ? Icons.people_outline
                                          : Icons.notifications_outlined,
                                      color: BmColors.blue,
                                    ),
                                  ),
                                  title: Text(
                                    '${row['title'] ?? 'Notification'}',
                                    style: TextStyle(
                                      fontWeight: row['read_at'] == null
                                          ? FontWeight.w900
                                          : FontWeight.w600,
                                    ),
                                  ),
                                  subtitle: Text(
                                    '${row['message'] ?? ''}\n${displayDate(row['activity_at'] ?? row['created_at'])}',
                                  ),
                                  trailing: PopupMenuButton<bool>(
                                    tooltip: 'Read status',
                                    onSelected: (v) =>
                                        mark(row['id'].toString(), v),
                                    itemBuilder: (_) => [
                                      PopupMenuItem(
                                        value: row['read_at'] == null,
                                        child: Text(
                                          row['read_at'] == null
                                              ? 'Mark read'
                                              : 'Mark unread',
                                        ),
                                      ),
                                    ],
                                    icon: Icon(
                                      row['read_at'] == null
                                          ? Icons.circle
                                          : Icons.more_vert,
                                      size: row['read_at'] == null ? 12 : 24,
                                      color: BmColors.blue,
                                    ),
                                  ),
                                  onTap: busy ? null : () => open(row),
                                ),
                              ),
                            ),
                        ],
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
              );
            },
          ),
        ),
      ],
    ),
  );
}

/// Push data is a lookup hint. Authenticate both the notification and target before opening.
Future<void> openEmployeeNotification(
  BuildContext context, {
  required ApiClient api,
  required int projectId,
  required String notificationId,
  required Set<String> permissions,
  VoidCallback? onChanged,
}) async {
  if (!RegExp(r'^[a-fA-F0-9]{8}-(?:[a-fA-F0-9]{4}-){3}[a-fA-F0-9]{12}$')
      .hasMatch(notificationId))
    return;
  final session = api.token,
      r = await api.call(
        'GET',
        'notifications/$notificationId',
        query: {'project_id': '$projectId'},
      );
  if (!context.mounted || api.token != session) return;
  final row = objectOf(r['data']),
      target = objectOf(row['target']),
      id = numberOf(target['id']);
  Widget? destination;
  if (target['screen'] == 'task' && id != null) {
    await api.call('GET', 'tasks/$id', query: {'project_id': '$projectId'});
    destination = EmployeeTaskDetail(api: api, projectId: projectId, id: id);
  } else if (target['screen'] == 'attendance') {
    destination = EmployeeAttendance(api: api, projectId: projectId);
  } else if (target['screen'] == 'crm' && id != null) {
    await api.call('GET', 'crm/leads/$id', query: {'project_id': '$projectId'});
    destination = LeadDetail(
      api: api,
      projectId: projectId,
      id: id,
      permissions: permissions,
    );
  }
  if (!context.mounted || api.token != session) return;
  await api.call(
    'PATCH',
    'notifications/$notificationId/read',
    data: {'project_id': projectId, 'read': true},
  );
  if (!context.mounted || api.token != session) return;
  onChanged?.call();
  if (destination != null) {
    await Navigator.push(context, BmSlideRoute<void>(page: destination));
  } else {
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('${row['title'] ?? 'Notification'}'),
        content: SingleChildScrollView(child: Text('${row['message'] ?? ''}')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }
}
