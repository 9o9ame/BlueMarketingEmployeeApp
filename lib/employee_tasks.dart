import 'dart:math';

import 'package:flutter/material.dart';

import 'employee_motion.dart';
import 'live_employee_app.dart';
import 'premium_design.dart';
import 'employee_feedback.dart';
import 'employee_task_clock.dart';
import 'employee_glass.dart';
import 'employee_scope.dart';

String timerRequestKey() {
  final b = List<int>.generate(16, (_) => Random.secure().nextInt(256));
  b[6] = (b[6] & 15) | 64;
  b[8] = (b[8] & 63) | 128;
  final h = b.map((n) => n.toRadixString(16).padLeft(2, '0')).join();
  return '${h.substring(0, 8)}-${h.substring(8, 12)}-${h.substring(12, 16)}-${h.substring(16, 20)}-${h.substring(20)}';
}

Color taskColor(dynamic value) {
  switch (value?.toString()) {
    case 'overdue':
    case 'high':
    case 'urgent':
    case 'cancelled':
      return Colors.red.shade700;
    case 'completed':
    case 'low':
      return BmColors.teal;
    case 'medium':
      return Colors.orange.shade800;
    case 'in_progress':
      return BmColors.cyan;
    default:
      return BmColors.blue;
  }
}

Widget taskRow(
  Map<String, dynamic> row,
  VoidCallback? tap, {
  bool showCounters = true,
  bool showAssignee = false,
}) {
  final status = row['display_status'] ?? row['status'];
  return BmSoftCard(
    padding: EdgeInsets.zero,
    child: InkWell(
      borderRadius: BorderRadius.circular(19),
      onTap: tap,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 43,
              height: 43,
              child: EmployeeGlassPanel(
                tint: Color.lerp(EmployeeGlass.ice, taskColor(status), .17)!,
                radius: 13,
                child: Icon(
                  Icons.assignment_outlined,
                  color: EmployeeGlass.readableAccent(taskColor(status)),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${row['title'] ?? 'Task'}',
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w900,
                      color: BmColors.navy,
                    ),
                  ),
                  if (row['description'] != null &&
                      row['description'].toString().trim().isNotEmpty)
                    Text(
                      '${row['description']}',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: BmColors.muted,
                        fontSize: 12,
                      ),
                    ),
                  if (showAssignee && row['assigned_to'] != null)
                    Text(
                      'Assigned to: ${row['assigned_to']}',
                      style: const TextStyle(
                        color: BmColors.muted,
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  const SizedBox(height: 5),
                  Text(
                    'Due: ${displayDate(row['due_date'])}',
                    style: const TextStyle(color: BmColors.muted),
                  ),
                  const SizedBox(height: 4),
                  Wrap(
                    spacing: 5,
                    runSpacing: 4,
                    children: [
                      BmStatusChip(
                        label: friendlyStatus(status),
                        color: taskColor(status),
                      ),
                      BmStatusChip(
                        label: 'Priority: ${friendlyStatus(row['priority'])}',
                        color: taskColor(row['priority']),
                      ),
                    ],
                  ),
                  if (showCounters) ...[
                    const SizedBox(height: 7),
                    EmployeeTaskCounters(
                      key: ValueKey('task-clock-${row['id']}'),
                      row: row,
                    ),
                  ],
                ],
              ),
            ),
            if (tap != null)
              const Icon(Icons.chevron_right, color: BmColors.navy),
          ],
        ),
      ),
    ),
  );
}

class EmployeeTasks extends StatefulWidget {
  const EmployeeTasks({
    super.key,
    required this.api,
    required this.projectId,
    this.embedded = false,
    this.employeeId,
    this.supervisory = false,
  });
  final int? employeeId;
  final bool supervisory;
  final ApiClient api;
  final int projectId;
  final bool embedded;
  @override
  State<EmployeeTasks> createState() => _EmployeeTasksState();
}

class _EmployeeTasksState extends State<EmployeeTasks>
    with WidgetsBindingObserver {
  final search = TextEditingController();
  int page = 1;
  String status = '', priority = '';
  late Future<Map<String, dynamic>> data, summary;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    load();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) load();
  }

  @override
  void didUpdateWidget(covariant EmployeeTasks oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.projectId != widget.projectId ||
        oldWidget.employeeId != widget.employeeId ||
        oldWidget.supervisory != widget.supervisory) {
      search.clear();
      status = '';
      priority = '';
      load(reset: true);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    search.dispose();
    super.dispose();
  }

  void load({bool reset = false}) {
    if (reset) page = 1;
    final q = employeeScopedQuery(
      widget.projectId,
      widget.supervisory ? widget.employeeId : null,
    );
    data = widget.api.call(
      'GET',
      'tasks',
      query: {
        ...q,
        'page': '$page',
        'per_page': '20',
        if (status.isNotEmpty) 'status': status,
        if (priority.isNotEmpty) 'priority': priority,
        if (search.text.trim().isNotEmpty) 'search': search.text.trim(),
      },
    );
    summary = widget.api.call('GET', 'tasks/summary', query: q);
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final body = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
          child: Text(
            widget.supervisory ? 'Project Tasks' : 'My Tasks',
            style: const TextStyle(
              fontSize: 25,
              fontWeight: FontWeight.w900,
              color: BmColors.navy,
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Text(
            widget.supervisory
                ? 'View authorized employee tasks. Actions use your own permissions.'
                : 'Manage and track your assigned tasks.',
          ),
        ),
        Padding(
          padding: const EdgeInsets.all(12),
          child: TextField(
            controller: search,
            textInputAction: TextInputAction.search,
            onSubmitted: (_) => load(reset: true),
            decoration: InputDecoration(
              labelText: 'Search tasks',
              prefixIcon: const Icon(Icons.search),
              suffixIcon: IconButton(
                onPressed: () => load(reset: true),
                icon: const Icon(Icons.arrow_forward),
              ),
            ),
          ),
        ),
        FutureBuilder<Map<String, dynamic>>(
          future: summary,
          builder: (ctx, snap) {
            final counts = objectOf(snap.data?['data']);
            return SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Row(
                children: [
                  for (final f in {
                    '': 'All',
                    'pending_work': 'Pending',
                    'in_progress': 'In progress',
                    'completed': 'Done',
                    'overdue': 'Overdue',
                    'due_today': 'Due today',
                  }.entries)
                    Padding(
                      padding: const EdgeInsets.only(right: 5),
                      child: ChoiceChip(
                        label: Text(
                          '${f.value}${counts[f.key.isEmpty
                                      ? 'total'
                                      : f.key == 'pending_work'
                                      ? 'pending'
                                      : f.key] == null ? '' : ' (${counts[f.key.isEmpty
                                    ? 'total'
                                    : f.key == 'pending_work'
                                    ? 'pending'
                                    : f.key]})'}',
                        ),
                        selected: status == f.key,
                        onSelected: (_) {
                          status = f.key;
                          load(reset: true);
                        },
                      ),
                    ),
                  PopupMenuButton<String>(
                    tooltip: 'Priority filter',
                    initialValue: priority,
                    onSelected: (p) {
                      priority = p;
                      load(reset: true);
                    },
                    itemBuilder: (_) => [
                      for (final p in ['', 'urgent', 'high', 'medium', 'low'])
                        PopupMenuItem(
                          value: p,
                          child: Text(
                            p.isEmpty ? 'All priorities' : friendlyStatus(p),
                          ),
                        ),
                    ],
                    icon: const Icon(Icons.filter_list),
                  ),
                ],
              ),
            );
          },
        ),
        Expanded(
          child: FutureBuilder<Map<String, dynamic>>(
            future: data,
            builder: (ctx, snap) {
              if (snap.connectionState == ConnectionState.waiting)
                return const Center(child: EmployeeMotionLoader());
              if (snap.hasError)
                return ErrorPanel(message: snap.error.toString(), retry: load);
              final rows = listOf(snap.data?['data']).map(objectOf);
              final last =
                  numberOf(objectOf(snap.data?['meta'])['last_page']) ?? 1;
              return Column(
                children: [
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
                            const BmSoftCard(child: Text('No tasks found.')),
                          for (final row in rows)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 8),
                              child: taskRow(row, () async {
                                final id = numberOf(row['id']);
                                if (id == null) return;
                                await Navigator.push(
                                  context,
                                  BmSlideRoute<void>(
                                    page: EmployeeTaskDetail(
                                      api: widget.api,
                                      projectId: widget.projectId,
                                      id: id,
                                      employeeId: widget.supervisory
                                          ? widget.employeeId
                                          : null,
                                      supervisory: widget.supervisory,
                                    ),
                                  ),
                                );
                                if (mounted) load();
                              }, showAssignee: widget.supervisory),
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
    );
    return widget.embedded
        ? body
        : Scaffold(
            appBar: AppBar(
              title: Text(widget.supervisory ? 'Project Tasks' : 'My Tasks'),
            ),
            body: body,
          );
  }
}

class EmployeeTaskDetail extends StatefulWidget {
  const EmployeeTaskDetail({
    super.key,
    required this.api,
    required this.projectId,
    required this.id,
    this.employeeId,
    this.supervisory = false,
  });
  final int? employeeId;
  final bool supervisory;
  final ApiClient api;
  final int projectId, id;
  @override
  State<EmployeeTaskDetail> createState() => _EmployeeTaskDetailState();
}

class _EmployeeTaskDetailState extends State<EmployeeTaskDetail>
    with WidgetsBindingObserver {
  late Future<Map<String, dynamic>> data;
  Map<String, dynamic>? row, retryBody;
  bool busy = false;
  int _generation = 0;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    load();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted && !busy) load();
  }

  @override
  void didUpdateWidget(covariant EmployeeTaskDetail oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.projectId != widget.projectId ||
        oldWidget.employeeId != widget.employeeId ||
        oldWidget.id != widget.id ||
        oldWidget.supervisory != widget.supervisory) {
      row = null;
      retryBody = null;
      busy = false;
      load();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  void load() {
    final generation = ++_generation;
    data = widget.api
        .call(
          'GET',
          'tasks/${widget.id}',
          query: employeeScopedQuery(
            widget.projectId,
            widget.supervisory ? widget.employeeId : null,
          ),
        )
        .then((r) {
          if (mounted && generation == _generation)
            setState(() {
              row = objectOf(r['data']);
            });
          return r;
        });
    if (mounted) setState(() {});
  }

  Future<void> action(String action, {bool status = false}) async {
    if (busy) return;
    if (!status && retryBody != null && retryBody!['action'] != action) {
      await EmployeeFeedback.failure(
        context,
        'Retry the previous timer action first to avoid duplicate time.',
      );
      return;
    }
    Map<String, dynamic>? details;
    if (!status && retryBody != null) {
      details = retryBody;
    } else if (status && action == 'completed' ||
        !status && action == 'manual') {
      details = await showDialog<Map<String, dynamic>>(
        context: context,
        builder: (_) => _TaskEvidence(
          delay: status && row?['delay_reason_required'] == true,
          manual: !status,
        ),
      );
      if (details == null || !mounted) return;
    }
    if (!mounted ||
        !await EmployeeFeedback.confirm(
          context,
          '${friendlyStatus(action)} this task?',
        ) ||
        !mounted)
      return;
    ++_generation;
    setState(() => busy = true);
    final body = <String, dynamic>{
      'project_id': widget.projectId,
      ...?details,
      if (status) 'status': action else 'action': action,
      if (!status) 'request_key': details?['request_key'] ?? timerRequestKey(),
    };
    if (!status) retryBody = body;
    try {
      final r = await widget.api.call(
        status ? 'PATCH' : 'POST',
        'tasks/${widget.id}/${status ? 'status' : 'timer'}',
        data: body,
      );
      if (!mounted) return;
      retryBody = null;
      setState(() {
        row = objectOf(r['data']);
      });
      load();
      if (status && action == 'completed') {
        setState(() => busy = false);
        await EmployeeFeedback.completion(context, 'Your changes are saved.');
      } else {
        EmployeeFeedback.success(context, 'Task updated');
      }
    } catch (e) {
      if (e is ApiRequestException && e.statusCode < 500) retryBody = null;
      if (mounted) await EmployeeFeedback.failure(context, e);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Task Details')),
    body: FutureBuilder<Map<String, dynamic>>(
      future: data,
      builder: (ctx, snap) {
        if (snap.hasError)
          return ErrorPanel(message: snap.error.toString(), retry: load);
        if (row == null) return const Center(child: EmployeeMotionLoader());
        final item = row!,
            actions = listOf(item['timer_actions']).map((v) => v.toString()),
            statuses = listOf(item['allowed_statuses'])
                .map((v) => v.toString());
        return RefreshIndicator(
          onRefresh: () async {
            load();
            try {
              await data;
            } catch (_) {}
          },
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              taskRow(item, null, showCounters: false),
              const SizedBox(height: 12),
              BmSoftCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Assigned by: ${item['created_by'] ?? '—'}'),
                    Text('Assigned to: ${item['assigned_to'] ?? '—'}'),
                    const Divider(),
                    const Text(
                      'Description',
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                    Text('${item['description'] ?? 'No description'}'),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              BmSoftCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Task Timer',
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 9),
                    EmployeeTaskCounters(row: item, large: true),
                    const SizedBox(height: 9),
                    Wrap(
                      spacing: 6,
                      children: [
                        for (final a in actions)
                          FilledButton(
                            onPressed: busy ? null : () => action(a),
                            child: Text(friendlyStatus(a)),
                          ),
                      ],
                    ),
                    if (actions.isEmpty)
                      const Text('No timer actions available.'),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              if (busy) const LinearProgressIndicator(),
              for (final s in statuses)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: FilledButton(
                    onPressed: busy ? null : () => action(s, status: true),
                    child: Text(
                      s == 'completed'
                          ? 'Mark completed'
                          : 'Mark ${friendlyStatus(s)}',
                    ),
                  ),
                ),
              if (item['completion_note'] != null)
                BmSoftCard(
                  child: Text('Completion note: ${item['completion_note']}'),
                ),
              const SizedBox(height: 12),
              const Text(
                'Execution History',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
              ),
              for (final h in listOf(item['history']).map(objectOf))
                ListTile(
                  leading: const Icon(Icons.timeline, color: BmColors.blue),
                  title: Text(friendlyStatus(h['event'])),
                  subtitle: Text(
                    '${h['actor'] ?? '—'} · ${displayDate(h['at'])}',
                  ),
                ),
              if (listOf(item['history']).isEmpty)
                const Text('No execution history.'),
            ],
          ),
        );
      },
    ),
  );
}

class _TaskEvidence extends StatefulWidget {
  const _TaskEvidence({this.delay = false, this.manual = false});
  final bool delay, manual;
  @override
  State<_TaskEvidence> createState() => _TaskEvidenceState();
}

class _TaskEvidenceState extends State<_TaskEvidence> {
  final form = GlobalKey<FormState>();
  final note = TextEditingController(),
      proof = TextEditingController(),
      delay = TextEditingController(),
      mins = TextEditingController();
  int attempt = 0;
  @override
  void dispose() {
    for (final c in [note, proof, delay, mins]) c.dispose();
    super.dispose();
  }

  Widget field(TextEditingController c, String label, {bool number = false}) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: TextFormField(
          controller: c,
          autovalidateMode: AutovalidateMode.onUserInteraction,
          keyboardType: number ? TextInputType.number : TextInputType.text,
          decoration: InputDecoration(labelText: label),
          validator: (v) => v == null || v.trim().isEmpty
              ? 'Required'
              : number && (int.tryParse(v) == null || int.parse(v) < 1)
              ? 'Enter positive minutes'
              : null,
        ),
      );
  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.manual ? 'Log manual time' : 'Completion evidence'),
    content: SingleChildScrollView(
      child: ValidationShake(
        attempt: attempt,
        child: Form(
          key: form,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (widget.manual) field(mins, 'Minutes', number: true),
              field(note, widget.manual ? 'Note' : 'Completion note'),
              if (!widget.manual) field(proof, 'Evidence reference'),
              if (widget.delay) field(delay, 'Delay reason'),
            ],
          ),
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(
        onPressed: () async {
          if (!form.currentState!.validate()) {
            setState(() => attempt++);
            await EmployeeFeedback.failure(
              context,
              'Complete the required fields.',
            );
            return;
          }
          Navigator.pop(
            context,
            widget.manual
                ? {'minutes': int.parse(mins.text), 'note': note.text.trim()}
                : {
                    'completion_note': note.text.trim(),
                    'proof': proof.text.trim(),
                    if (widget.delay) 'delay_reason': delay.text.trim(),
                  },
          );
        },
        child: const Text('Continue'),
      ),
    ],
  );
}
