import 'package:flutter/material.dart';

import 'employee_motion.dart';
import 'live_employee_app.dart';
import 'premium_design.dart';
import 'employee_session_guard.dart';
import 'employee_feedback.dart';
import 'employee_glass.dart';
import 'employee_scope.dart';

import 'package:url_launcher/url_launcher.dart';
import 'package:file_picker/file_picker.dart';

String displayLeadName(Map<String, dynamic> lead) => [
  lead['first_name'],
  lead['last_name'],
].where((v) => v != null).map((v) => v.toString()).join(' ');

String _leadInitials(String name) {
  final parts = name
      .trim()
      .split(RegExp(r'\s+'))
      .where((p) => p.isNotEmpty)
      .toList();
  if (parts.isEmpty) return '?';
  return (parts.length == 1 ? parts.first[0] : parts.first[0] + parts.last[0])
      .toUpperCase();
}

Color _leadPriorityColor(dynamic value) {
  switch (value?.toString().toLowerCase()) {
    case 'urgent':
    case 'critical':
    case 'high':
      return EmployeeGlass.red;
    case 'medium':
      return EmployeeGlass.amber;
    case 'low':
      return EmployeeGlass.green;
    default:
      return EmployeeGlass.cobalt;
  }
}

String displayLeadAssignees(Map<String, dynamic> lead) {
  final names = listOf(lead['assigned_users'])
      .map(objectOf)
      .map((u) => u['name']?.toString() ?? '')
      .where((n) => n.trim().isNotEmpty)
      .toSet();
  final single = objectOf(lead['assigned_user'])['name']?.toString();
  if (names.isEmpty && single != null && single.isNotEmpty) names.add(single);
  return names.join(', ');
}

String? validateMobile(String? text) {
  if (text == null || text.trim().isEmpty) {
    return null;
  }
  return RegExp(r'^[0-9]{11}$').hasMatch(text.trim()) ? null : 'Use 11 digits';
}

class CrmScreen extends StatefulWidget {
  const CrmScreen({
    super.key,
    required this.api,
    required this.projectId,
    required this.permissions,
    this.embedded = false,
    this.employeeId,
    this.supervisory = false,
  });
  final int? employeeId;
  final bool supervisory;
  final ApiClient api;
  final int projectId;
  final Set<String> permissions;
  final bool embedded;
  @override
  State<CrmScreen> createState() => _CrmScreenState();
}

class _CrmScreenState extends State<CrmScreen> {
  final search = TextEditingController();
  Future<Map<String, dynamic>>? data;
  int page = 1;
  String status = 'all';
  String scope = '';
  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  void didUpdateWidget(covariant CrmScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.projectId != widget.projectId ||
        oldWidget.employeeId != widget.employeeId ||
        oldWidget.supervisory != widget.supervisory) {
      search.clear();
      status = 'all';
      scope = '';
      load(reset: true);
    }
  }

  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  void load({bool reset = false}) {
    if (reset) {
      page = 1;
    }
    data = widget.api.call(
      'GET',
      'crm/leads',
      query: {
        ...employeeScopedQuery(
          widget.projectId,
          widget.supervisory ? widget.employeeId : null,
        ),
        'page': page.toString(),
        'per_page': '20',
        'sort_by': 'follow_up',
        if (search.text.trim().isNotEmpty) 'search': search.text.trim(),
        if (status != 'all') 'status': status,
        if (scope.isNotEmpty) 'follow_up_scope': scope,
      },
    );
    if (mounted) {
      setState(() {});
    }
  }

  Future<void> create() async {
    final saved = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => LeadForm(api: widget.api, projectId: widget.projectId),
      ),
    );
    if (saved == true) {
      load(reset: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final body = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
          child: Text(
            widget.supervisory ? 'Project Leads' : 'My Leads',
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
                ? 'View authorized project leads; actions use your own access.'
                : 'Manage and follow up your leads.',
          ),
        ),
        Padding(
          padding: const EdgeInsets.all(12),
          child: TextField(
            controller: search,
            textInputAction: TextInputAction.search,
            onSubmitted: (_) => load(reset: true),
            decoration: InputDecoration(
              labelText: 'Search name or phone',
              prefixIcon: const Icon(Icons.search),
              suffixIcon: IconButton(
                icon: const Icon(Icons.arrow_forward),
                onPressed: () => load(reset: true),
              ),
            ),
          ),
        ),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Row(
            children: [
              for (final f in {
                '': 'All',
                'due_today': 'Due today',
                'overdue': 'Overdue',
              }.entries)
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: ChoiceChip(
                    label: Text(f.value),
                    selected: scope == f.key,
                    onSelected: (_) {
                      scope = f.key;
                      if (scope.isNotEmpty) status = 'all';
                      load(reset: true);
                    },
                  ),
                ),
              PopupMenuButton<String>(
                tooltip: 'Lead status',
                initialValue: status,
                onSelected: (v) {
                  status = v;
                  scope = '';
                  load(reset: true);
                },
                itemBuilder: (_) => const [
                  PopupMenuItem(value: 'all', child: Text('All')),
                  PopupMenuItem(value: 'active', child: Text('Active')),
                  PopupMenuItem(value: 'inactive', child: Text('Inactive')),
                ],
                icon: const Icon(Icons.filter_list),
              ),
            ],
          ),
        ),
        Expanded(
          child: FutureBuilder<Map<String, dynamic>>(
            future: data,
            builder: (ctx, snap) {
              if (snap.connectionState == ConnectionState.waiting)
                return const Center(child: EmployeeMotionLoader());
              if (snap.hasError)
                return _Problem(message: snap.error.toString(), retry: load);
              final rows = listOf(snap.data?['data']).map(objectOf).toList(),
                  meta = objectOf(snap.data?['meta']);
              final last = numberOf(meta['last_page']) ?? 1;
              return Column(
                children: [
                  Text(
                    "Total ${meta['total'] ?? rows.length} · Page $page/$last",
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
                            const BmSoftCard(child: Text('No leads found.')),
                          for (final lead in rows)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 8),
                              child: BmSoftCard(
                                padding: EdgeInsets.zero,
                                child: ListTile(
                                  leading: SizedBox(
                                    width: 45,
                                    height: 45,
                                    child: EmployeeGlassPanel(
                                      radius: 24,
                                      tint: const Color(0xFFC5E0FB),
                                      child: Center(
                                        child: Text(
                                          _leadInitials(displayLeadName(lead)),
                                          style: const TextStyle(
                                            color: BmColors.navy,
                                            fontWeight: FontWeight.w900,
                                            fontSize: 16,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                  title: Text(
                                    displayLeadName(lead),
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                  subtitle: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text('${lead['phone_number'] ?? '—'}'),
                                      if (widget.supervisory &&
                                          displayLeadAssignees(lead).isNotEmpty)
                                        Text(
                                          'Assigned: ${displayLeadAssignees(lead)}',
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            fontWeight: FontWeight.w700,
                                            color: BmColors.muted,
                                          ),
                                        ),
                                      Text(
                                        'Follow-up: ${displayDate(lead['follow_up'])}',
                                      ),
                                      Wrap(
                                        spacing: 5,
                                        runSpacing: 3,
                                        children: [
                                          if (lead['follow_status_label'] !=
                                              null)
                                            BmStatusChip(
                                              label:
                                                  '${lead['follow_status_label']}',
                                            ),
                                          if (lead['follow_up_status'] != null)
                                            BmStatusChip(
                                              label:
                                                  '${lead['follow_up_status']}',
                                              color:
                                                  lead['follow_up_status'] ==
                                                      'Overdue'
                                                  ? Colors.red.shade700
                                                  : BmColors.blue,
                                            ),
                                          if (lead['crm_priority'] != null)
                                            BmStatusChip(
                                              label: friendlyStatus(
                                                lead['crm_priority'],
                                              ),
                                              color: _leadPriorityColor(
                                                lead['crm_priority'],
                                              ),
                                            ),
                                        ],
                                      ),
                                    ],
                                  ),
                                  trailing: const Icon(Icons.chevron_right),
                                  onTap: () async {
                                    final id = numberOf(lead['id']);
                                    if (id == null) return;
                                    await Navigator.push(
                                      context,
                                      BmSlideRoute<void>(
                                        page: LeadDetail(
                                          api: widget.api,
                                          id: id,
                                          projectId: widget.projectId,
                                          employeeId: widget.supervisory
                                              ? widget.employeeId
                                              : null,
                                          permissions: widget.permissions,
                                        ),
                                      ),
                                    );
                                    if (mounted) load();
                                  },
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
                        OutlinedButton(
                          onPressed: page > 1
                              ? () {
                                  page--;
                                  load();
                                }
                              : null,
                          child: const Text('Previous'),
                        ),
                        OutlinedButton(
                          onPressed: page < last
                              ? () {
                                  page++;
                                  load();
                                }
                              : null,
                          child: const Text('Next'),
                        ),
                      ],
                    ),
                ],
              );
            },
          ),
        ),
        if (widget.permissions.contains('create lead'))
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 4, 14, 8),
            child: SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: create,
                icon: const Icon(Icons.add),
                label: const Text('New lead'),
              ),
            ),
          ),
      ],
    );
    return widget.embedded
        ? body
        : Scaffold(
            appBar: AppBar(
              title: Text(widget.supervisory ? 'Project Leads' : 'My Leads'),
            ),
            body: body,
          );
  }
}

class LeadDetail extends StatefulWidget {
  const LeadDetail({
    super.key,
    required this.api,
    required this.id,
    required this.projectId,
    required this.permissions,
    this.employeeId,
  });
  final int? employeeId;
  final ApiClient api;
  final int id;
  final int projectId;
  final Set<String> permissions;
  @override
  State<LeadDetail> createState() => _LeadDetailState();
}

class _LeadDetailState extends State<LeadDetail> {
  Future<Map<String, dynamic>>? data;
  @override
  void initState() {
    super.initState();
    load();
  }

  void load() {
    data = widget.api.call(
      'GET',
      'crm/leads/${widget.id}',
      query: employeeScopedQuery(widget.projectId, widget.employeeId),
    );
    if (mounted) {
      setState(() {});
    }
  }

  Future<void> form(Map<String, dynamic> lead, {bool followUp = false}) async {
    final saved = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => followUp
            ? FollowUpForm(
                api: widget.api,
                id: widget.id,
                projectId: widget.projectId,
              )
            : LeadForm(
                api: widget.api,
                projectId: widget.projectId,
                lead: lead,
              ),
      ),
    );
    if (saved == true) {
      load();
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Lead details')),
    body: FutureBuilder<Map<String, dynamic>>(
      future: data,
      builder: (context, snap) {
        if (snap.hasError) {
          return _Problem(message: snap.error.toString(), retry: load);
        }
        if (!snap.hasData) {
          return const Center(child: EmployeeMotionLoader());
        }
        final lead = objectOf(snap.data!['data']);
        final caps = objectOf(lead['capabilities']),
            active = lead['status'] == 'active';
        final follow =
            active &&
            caps['follow_up'] == true &&
            widget.permissions.contains('update lead');
        final edit =
            caps['update'] == true &&
            widget.permissions.contains('update lead');
        final activity =
            active &&
            (caps['conversation'] == true || caps['follow_up'] == true) &&
            widget.permissions.contains('create calllog');
        final phone = lead['phone_number']?.toString() ?? '',
            name = displayLeadName(lead);
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            BmSoftCard(
              child: Row(
                children: [
                  CircleAvatar(
                    radius: 28,
                    backgroundColor: const Color(0xFFDCEAFF),
                    child: Text(
                      _leadInitials(name),
                      style: const TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w900,
                        color: BmColors.navy,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          name,
                          style: const TextStyle(
                            fontSize: 23,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        Text(phone),
                        if (lead['follow_status_label'] != null)
                          BmStatusChip(label: '${lead['follow_status_label']}'),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            BmSoftCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Follow-up',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                  Text(displayDate(lead['follow_up'])),
                  if (lead['follow_up_status'] != null)
                    BmStatusChip(label: '${lead['follow_up_status']}'),
                  if (lead['crm_priority'] != null)
                    BmStatusChip(
                      label:
                          'Priority: ${friendlyStatus(lead['crm_priority'])}',
                      color: _leadPriorityColor(lead['crm_priority']),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            BmSoftCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Key Details',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                  ),
                  Text('Project: ${objectOf(lead['project'])['name'] ?? '—'}'),
                  if (displayLeadAssignees(lead).isNotEmpty)
                    Text('Assigned: ${displayLeadAssignees(lead)}'),
                  for (final entry in {
                    'crm_product': 'Requirement',
                    'city': 'Location',
                    'customer_notes': 'Notes',
                    'remarks': 'Remarks',
                    'mobile_number': 'Mobile',
                    'nic_number_masked': 'CNIC',
                  }.entries)
                    if (lead[entry.key] != null &&
                        lead[entry.key].toString().isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Text('${entry.value}: ${lead[entry.key]}'),
                      ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (phone.isNotEmpty)
                  OutlinedButton.icon(
                    icon: const Icon(Icons.call),
                    label: const Text('Call'),
                    onPressed: () async {
                      final clean = phone.replaceAll(RegExp(r'[^0-9+]'), '');
                      try {
                        if (clean.isEmpty ||
                            !await launchUrl(Uri(scheme: 'tel', path: clean)))
                          throw StateError('Could not open phone dialer.');
                      } catch (e) {
                        if (context.mounted)
                          await EmployeeFeedback.failure(context, e);
                      }
                    },
                  ),
                if (activity)
                  OutlinedButton.icon(
                    icon: const Icon(Icons.add_task),
                    label: const Text('Add activity'),
                    onPressed: () async {
                      final saved = await Navigator.push<bool>(
                        context,
                        BmSlideRoute<bool>(
                          page: LeadActivityForm(
                            api: widget.api,
                            id: widget.id,
                            projectId: widget.projectId,
                          ),
                        ),
                      );
                      if (saved == true && mounted) load();
                    },
                  ),
                if (edit)
                  OutlinedButton.icon(
                    icon: const Icon(Icons.edit_outlined),
                    label: const Text('Edit'),
                    onPressed: () => form(lead),
                  ),
              ],
            ),
            if (follow)
              FilledButton.icon(
                icon: const Icon(Icons.event_available),
                onPressed: () => form(lead, followUp: true),
                label: const Text('Record follow-up'),
              ),
            const SizedBox(height: 16),
            const Text(
              'Activity History',
              style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800),
            ),
            LeadHistoryContent(
              api: widget.api,
              id: widget.id,
              projectId: widget.projectId,
              employeeId: widget.employeeId,
              key: ValueKey(snap.data),
            ),
          ],
        );
      },
    ),
  );
}

class LeadHistory extends StatelessWidget {
  const LeadHistory({
    super.key,
    required this.api,
    required this.id,
    this.projectId,
  });
  final ApiClient api;
  final int id;
  final int? projectId;
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Lead activity')),
    body: ListView(
      padding: const EdgeInsets.all(16),
      children: [LeadHistoryContent(api: api, id: id, projectId: projectId)],
    ),
  );
}

class LeadHistoryContent extends StatefulWidget {
  const LeadHistoryContent({
    super.key,
    required this.api,
    required this.id,
    this.projectId,
    this.employeeId,
  });
  final int? employeeId;
  final ApiClient api;
  final int id;
  final int? projectId;
  @override
  State<LeadHistoryContent> createState() => _LeadHistoryContentState();
}

class _LeadHistoryContentState extends State<LeadHistoryContent> {
  late Future<Map<String, dynamic>> history;
  @override
  void initState() {
    super.initState();
    load();
  }

  void load() {
    history = widget.api.call(
      'GET',
      'crm/leads/${widget.id}/history',
      query: widget.projectId == null
          ? null
          : employeeScopedQuery(widget.projectId!, widget.employeeId),
    );
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<Map<String, dynamic>>(
    future: history,
    builder: (ctx, snap) {
      if (snap.hasError)
        return _Problem(message: snap.error.toString(), retry: load);
      if (!snap.hasData) return const LinearProgressIndicator();
      final rows = listOf(snap.data?['data']).map(objectOf);
      return Column(
        children: [
          if (rows.isEmpty) const Text('No activity history.'),
          for (final row in rows)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 24,
                    child: Column(
                      children: [
                        const SizedBox(height: 12),
                        const EmployeeGlassLens(
                          radius: 12,
                          child: SizedBox(width: 17, height: 17),
                        ),
                        Container(
                          height: 36,
                          width: 2,
                          color: const Color(0xFF8CADCF),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: BmSoftCard(
                      padding: EdgeInsets.zero,
                      child: ListTile(
                        title: Text(
                          row['activity_type'] == null
                              ? '${row['comment'] ?? 'Activity'}'
                              : friendlyStatus(row['activity_type']),
                        ),
                        subtitle: Text(
                          [
                            if (row['activity_type'] != null)
                              row['comment'] ?? '',
                            objectOf(row['user'])['name'] ?? '',
                            displayDate(
                              row['activity_at'] ?? row['created_at'],
                            ),
                            if (row['has_attachment'] == true)
                              'Attachment recorded',
                          ].where((e) => e.toString().isNotEmpty).join(' · '),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      );
    },
  );
}

class LeadForm extends StatefulWidget {
  const LeadForm({
    super.key,
    required this.api,
    required this.projectId,
    this.lead,
  });
  final ApiClient api;
  final int projectId;
  final Map<String, dynamic>? lead;
  @override
  State<LeadForm> createState() => _LeadFormState();
}

class _LeadFormState extends State<LeadForm> {
  final form = GlobalKey<FormState>();
  late final fields = {
    for (final key in [
      'first_name',
      'last_name',
      'phone_number',
      'mobile_number',
      'remarks',
    ])
      key: TextEditingController(text: widget.lead?[key]?.toString() ?? ''),
  };
  DateTime? followUp;
  bool busy = false;
  int attempt = 0;
  @override
  void dispose() {
    for (final field in fields.values) {
      field.dispose();
    }
    super.dispose();
  }

  Future<void> pickDate() async {
    final d = await pickPktDateTime(
      context,
      followUp ?? pktNow().add(const Duration(hours: 1)),
      future: true,
    );
    if (d != null && mounted) setState(() => followUp = d);
  }

  Future<void> save() async {
    if (busy) return;
    if (!form.currentState!.validate()) {
      setState(() => attempt++);
      await EmployeeFeedback.failure(context, 'Complete required fields.');
      return;
    }
    if (!await confirmChange(
      context,
      widget.lead == null ? 'Create this lead?' : 'Update this lead?',
    )) {
      return;
    }
    if (!mounted) {
      return;
    }
    setState(() {
      busy = true;
    });
    final body = <String, dynamic>{
      'first_name': fields['first_name']!.text.trim(),
      'last_name': fields['last_name']!.text.trim(),
      'phone_number': fields['phone_number']!.text.trim(),
      'project_id': widget.projectId,
      if (fields['mobile_number']!.text.trim().isNotEmpty)
        'mobile_number': fields['mobile_number']!.text.trim(),
      if (fields['remarks']!.text.trim().isNotEmpty)
        'remarks': fields['remarks']!.text.trim(),
      if (followUp != null) 'follow_up': pktTimestamp(followUp!),
    };
    try {
      final id = numberOf(widget.lead?['id']);
      await widget.api.call(
        id == null ? 'POST' : 'PUT',
        id == null ? 'crm/leads' : 'crm/leads/$id',
        data: body,
      );
      if (mounted) {
        EmployeeFeedback.success(context, 'Lead saved');
        Navigator.pop(context, true);
      }
    } catch (e) {
      if (mounted) {
        await EmployeeFeedback.failure(context, e);
      }
    } finally {
      if (mounted) {
        setState(() => busy = false);
      }
    }
  }

  Widget entry(
    String key,
    String label, {
    bool required = false,
    int? length,
  }) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 7),
    child: TextFormField(
      controller: fields[key],
      maxLength: length,
      autovalidateMode: AutovalidateMode.onUserInteraction,
      maxLines: key == 'remarks' ? 3 : 1,
      decoration: InputDecoration(labelText: label),
      validator: (value) {
        if (required && (value?.trim().isEmpty ?? true)) {
          return 'Required';
        }
        if (key == 'mobile_number') {
          return validateMobile(value);
        }
        return null;
      },
    ),
  );
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(widget.lead == null ? 'New lead' : 'Edit lead')),
    body: ValidationShake(
      attempt: attempt,
      child: Form(
        key: form,
        child: ListView(
          padding: const EdgeInsets.all(18),
          children: [
            entry('first_name', 'First name', required: true, length: 25),
            entry('last_name', 'Last name', required: true, length: 25),
            entry('phone_number', 'Phone', required: true, length: 25),
            entry('mobile_number', 'Mobile (optional)', length: 11),
            entry('remarks', 'Remarks'),
            OutlinedButton(
              onPressed: pickDate,
              child: Text(
                followUp == null
                    ? 'Select follow-up date/time'
                    : pktTimestamp(followUp!) + ' PKT',
              ),
            ),
            FilledButton(
              onPressed: busy ? null : save,
              child: Text(busy ? 'Saving...' : 'Save lead'),
            ),
          ],
        ),
      ),
    ),
  );
}

const followStatusOptions = <int, String>{
  1: 'Invalid Number',
  2: 'Interested',
  3: 'Schedule Later',
  4: 'Not Interested',
  5: 'Sale Done',
  6: 'New Lead',
  7: 'Town Visit',
  8: 'Outside Meeting',
};
const openFollowStatuses = {2, 3, 6, 7, 8};
DateTime pktNow() => DateTime.now().toUtc().add(const Duration(hours: 5));
String pktTimestamp(DateTime date) =>
    '${isoDate(date)} ${date.hour.toString().padLeft(2, '0')}:${date.minute.toString().padLeft(2, '0')}:00';
Future<DateTime?> pickPktDateTime(
  BuildContext context,
  DateTime initial, {
  required bool future,
}) async {
  final now = pktNow(),
      date = await showDatePicker(
        context: context,
        initialDate: DateTime(initial.year, initial.month, initial.day),
        firstDate: future
            ? DateTime(now.year, now.month, now.day)
            : DateTime(2000),
        lastDate: future
            ? DateTime(2100)
            : DateTime(now.year, now.month, now.day),
      );
  if (date == null || !context.mounted) return null;
  final time = await showTimePicker(
    context: context,
    initialTime: TimeOfDay(hour: initial.hour, minute: initial.minute),
  );
  return time == null
      ? null
      : DateTime.utc(date.year, date.month, date.day, time.hour, time.minute);
}

class FollowUpForm extends StatefulWidget {
  const FollowUpForm({
    super.key,
    required this.api,
    required this.id,
    this.projectId,
  });
  final ApiClient api;
  final int id;
  final int? projectId;
  @override
  State<FollowUpForm> createState() => _FollowUpFormState();
}

class _FollowUpFormState extends State<FollowUpForm> {
  DateTime date = pktNow().add(const Duration(hours: 1));
  final notes = TextEditingController();
  int? status;
  bool busy = false;
  @override
  void dispose() {
    notes.dispose();
    super.dispose();
  }

  Future<void> save() async {
    if (busy) return;
    if (!date.isAfter(pktNow())) {
      await EmployeeFeedback.failure(
        context,
        'Follow-up must be after current Pakistan time.',
      );
      return;
    }
    if (!await confirmChange(context, 'Record this follow-up?') || !mounted)
      return;
    setState(() => busy = true);
    try {
      await widget.api.call(
        'POST',
        'crm/leads/${widget.id}/follow-up',
        data: {
          if (widget.projectId != null) 'project_id': widget.projectId,
          'follow_up_date': pktTimestamp(date),
          if (status != null) 'status': status,
          if (notes.text.trim().isNotEmpty) 'remarks': notes.text.trim(),
        },
      );
      if (mounted) {
        EmployeeFeedback.success(context, 'Follow-up recorded');
        Navigator.pop(context, true);
      }
    } catch (e) {
      if (mounted) await EmployeeFeedback.failure(context, e);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Follow-up')),
    body: ListView(
      padding: const EdgeInsets.all(18),
      children: [
        OutlinedButton.icon(
          icon: const Icon(Icons.date_range),
          label: Text('${pktTimestamp(date)} PKT'),
          onPressed: () async {
            final d = await pickPktDateTime(context, date, future: true);
            if (d != null && mounted) setState(() => date = d);
          },
        ),
        const SizedBox(height: 10),
        DropdownButtonFormField<int>(
          initialValue: status,
          decoration: const InputDecoration(labelText: 'Status (optional)'),
          items: [
            for (final row in followStatusOptions.entries)
              DropdownMenuItem(value: row.key, child: Text(row.value)),
          ],
          onChanged: (v) => setState(() => status = v),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: notes,
          maxLines: 4,
          decoration: const InputDecoration(labelText: 'Remarks'),
        ),
        const SizedBox(height: 16),
        FilledButton(
          onPressed: busy ? null : save,
          child: Text(busy ? 'Saving…' : 'Save follow-up'),
        ),
      ],
    ),
  );
}

class LeadActivityForm extends StatefulWidget {
  const LeadActivityForm({
    super.key,
    required this.api,
    required this.id,
    required this.projectId,
  });
  final ApiClient api;
  final int id, projectId;
  @override
  State<LeadActivityForm> createState() => _LeadActivityFormState();
}

class _LeadActivityFormState extends State<LeadActivityForm> {
  final form = GlobalKey<FormState>(),
      purpose = TextEditingController(),
      response = TextEditingController(),
      comment = TextEditingController(),
      next = TextEditingController(),
      duration = TextEditingController();
  String type = 'call';
  int status = 2, attempt = 0;
  DateTime when = pktNow();
  DateTime? follow;
  PlatformFile? attachment;
  bool busy = false;
  @override
  void dispose() {
    for (final c in [purpose, response, comment, next, duration]) c.dispose();
    super.dispose();
  }

  Future<void> save() async {
    if (busy) return;
    final valid = form.currentState!.validate();
    if (!valid ||
        when.isAfter(pktNow()) ||
        openFollowStatuses.contains(status) &&
            (follow == null || !follow!.isAfter(pktNow()))) {
      setState(() => attempt++);
      await EmployeeFeedback.failure(
        context,
        'Complete required fields and select valid Pakistan activity/follow-up times.',
      );
      return;
    }
    if (!await EmployeeFeedback.confirm(context, 'Save this activity?') ||
        !mounted)
      return;
    setState(() => busy = true);
    final body = <String, dynamic>{
      'project_id': widget.projectId,
      'activity_type': type,
      'purpose': purpose.text.trim(),
      'response': response.text.trim(),
      'comment': comment.text.trim(),
      'activity_at': pktTimestamp(when),
      'call_status': status,
      if (type == 'call') 'call_duration': int.parse(duration.text),
      if (next.text.trim().isNotEmpty) 'next_action': next.text.trim(),
      if (follow != null) 'follow_up': pktTimestamp(follow!),
    };
    try {
      final endpoint = 'crm/leads/${widget.id}/activities';
      if (attachment?.path != null) {
        await widget.api.multipart(endpoint, body, attachment!.path!);
      } else {
        await widget.api.call('POST', endpoint, data: body);
      }
      if (mounted) {
        EmployeeFeedback.success(context, 'Activity saved');
        Navigator.pop(context, true);
      }
    } catch (e) {
      if (mounted) await EmployeeFeedback.failure(context, e);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Widget field(
    TextEditingController c,
    String label,
    int max, {
    bool number = false,
    bool required = true,
  }) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 6),
    child: TextFormField(
      controller: c,
      maxLength: max,
      maxLines: number
          ? 1
          : max > 160
          ? 3
          : 1,
      keyboardType: number ? TextInputType.number : TextInputType.text,
      autovalidateMode: AutovalidateMode.onUserInteraction,
      decoration: InputDecoration(labelText: label),
      validator: (v) {
        if (required && (v == null || v.trim().isEmpty)) return 'Required';
        if (number &&
            (int.tryParse(v ?? '') == null ||
                int.parse(v!) < 0 ||
                int.parse(v) > 86400))
          return 'Enter seconds from 0 to 86400';
        return null;
      },
    ),
  );
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Add activity')),
    body: ValidationShake(
      attempt: attempt,
      child: Form(
        key: form,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            DropdownButtonFormField<String>(
              initialValue: type,
              decoration: const InputDecoration(labelText: 'Activity type'),
              items: [
                for (final a in [
                  'call',
                  'whatsapp',
                  'message',
                  'meeting',
                  'email',
                  'other',
                ])
                  DropdownMenuItem(value: a, child: Text(friendlyStatus(a))),
              ],
              onChanged: busy
                  ? null
                  : (v) => setState(() => type = v ?? 'call'),
            ),
            field(purpose, 'Purpose', 160),
            field(response, 'Response', 1000),
            field(comment, 'Comment', 4000),
            if (type == 'call')
              field(duration, 'Call duration (seconds)', 5, number: true),
            OutlinedButton.icon(
              icon: const Icon(Icons.schedule),
              label: Text('Activity: ${pktTimestamp(when)} PKT'),
              onPressed: busy
                  ? null
                  : () async {
                      final d = await pickPktDateTime(
                        context,
                        when,
                        future: false,
                      );
                      if (d != null && mounted) setState(() => when = d);
                    },
            ),
            const SizedBox(height: 10),
            DropdownButtonFormField<int>(
              initialValue: status,
              decoration: const InputDecoration(labelText: 'Follow-up status'),
              items: [
                for (final row in followStatusOptions.entries)
                  DropdownMenuItem(value: row.key, child: Text(row.value)),
              ],
              onChanged: busy
                  ? null
                  : (v) => setState(() {
                      status = v ?? 2;
                      if (!openFollowStatuses.contains(status)) follow = null;
                    }),
            ),
            field(
              next,
              'Next action',
              500,
              required: openFollowStatuses.contains(status),
            ),
            if (openFollowStatuses.contains(status))
              OutlinedButton.icon(
                icon: const Icon(Icons.date_range),
                label: Text(
                  follow == null
                      ? 'Select next follow-up *'
                      : '${pktTimestamp(follow!)} PKT',
                ),
                onPressed: busy
                    ? null
                    : () async {
                        final d = await pickPktDateTime(
                          context,
                          follow ?? pktNow().add(const Duration(hours: 1)),
                          future: true,
                        );
                        if (d != null && mounted) setState(() => follow = d);
                      },
              ),
            OutlinedButton.icon(
              icon: const Icon(Icons.attach_file),
              label: Text(attachment?.name ?? 'Attach PDF or image (optional)'),
              onPressed: busy
                  ? null
                  : () async {
                      try {
                        final result = await EmployeeSystemDialogGuard.run(
                          () => FilePicker.pickFile(
                            type: FileType.custom,
                            allowedExtensions: ['pdf', 'jpg', 'jpeg', 'png'],
                          ),
                        );
                        if (result == null || !mounted) return;
                        final file = result;
                        final bytes = await file.length();
                        if (!mounted) return;
                        if (file.path == null ||
                            bytes == null ||
                            bytes > 5120 * 1024) {
                          await EmployeeFeedback.failure(
                            context,
                            'Select a PDF or image up to 5 MB.',
                          );
                          return;
                        }
                        setState(() => attachment = file);
                      } catch (e) {
                        if (mounted) await EmployeeFeedback.failure(context, e);
                      }
                    },
            ),
            if (attachment != null)
              TextButton(
                onPressed: busy
                    ? null
                    : () => setState(() => attachment = null),
                child: const Text('Remove attachment'),
              ),
            FilledButton(
              onPressed: busy ? null : save,
              child: Text(busy ? 'Saving…' : 'Save activity'),
            ),
          ],
        ),
      ),
    ),
  );
}

String isoDate(DateTime date) => [
  date.year.toString(),
  date.month.toString().padLeft(2, '0'),
  date.day.toString().padLeft(2, '0'),
].join('-');

Future<bool> confirmChange(BuildContext context, String question) =>
    EmployeeFeedback.confirm(context, question);

class _Problem extends StatelessWidget {
  const _Problem({required this.message, required this.retry});
  final String message;
  final VoidCallback retry;
  @override
  Widget build(BuildContext context) => Center(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(message, textAlign: TextAlign.center),
        FilledButton(onPressed: retry, child: const Text('Retry')),
      ],
    ),
  );
}
