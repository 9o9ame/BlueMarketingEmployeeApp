import 'package:flutter/material.dart';

import 'employee_glass.dart';
import 'employee_motion.dart';
import 'live_employee_app.dart';

/// Only server-issued capabilities turn on the employee directory/filter.
/// Never infer supervisory access from a role label, selected project or ID.
class EmployeeSupervision {
  const EmployeeSupervision({
    this.tasks = false,
    this.attendance = false,
    this.crm = false,
  });
  final bool tasks, attendance, crm;
  bool get any => tasks || attendance || crm;
  static EmployeeSupervision fromProfile(Map<String, dynamic> profile) {
    final data = objectOf(profile['supervision']);
    return EmployeeSupervision(
      tasks: data['tasks'] == true,
      attendance: data['attendance'] == true,
      crm: data['crm'] == true,
    );
  }

  static bool canSwitchProject(Map<String, dynamic> profile) =>
      profile['can_switch_project'] is bool
      ? profile['can_switch_project'] == true
      : listOf(profile['projects']).length >
            1; // older API authorized list only
  String get signature => '$tasks:$attendance:$crm';
}

Map<String, String> employeeScopedQuery(int projectId, int? employeeId) => {
  'project_id': '$projectId',
  if (employeeId != null && employeeId > 0) 'employee_id': '$employeeId',
};

class EmployeeDirectoryChoice {
  const EmployeeDirectoryChoice(this.id, this.name);
  final int? id;
  final String name;
  static const all = EmployeeDirectoryChoice(null, 'All project employees');
}

/// Search/paginate on the server. The dashboard's selected project/capability
/// is checked again after selection; no client search can widen project scope.
class EmployeeDirectoryPicker extends StatefulWidget {
  const EmployeeDirectoryPicker({
    super.key,
    required this.api,
    required this.projectId,
    required this.selectedId,
  });
  final ApiClient api;
  final int projectId;
  final int? selectedId;
  @override
  State<EmployeeDirectoryPicker> createState() =>
      _EmployeeDirectoryPickerState();
}

class _EmployeeDirectoryPickerState extends State<EmployeeDirectoryPicker> {
  final controller = TextEditingController();
  late Future<Map<String, dynamic>> data;
  int page = 1;
  String search = '';
  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  void load() {
    data = widget.api.call(
      'GET',
      'employees',
      query: {
        'project_id': '${widget.projectId}',
        'page': '$page',
        'per_page': '40',
        if (search.isNotEmpty) 'search': search,
      },
    );
    if (mounted) setState(() {});
  }

  void applySearch() {
    search = controller.text.trim();
    page = 1;
    load();
  }

  @override
  Widget build(BuildContext context) => SafeArea(
    child: EmployeeGlassPanel(
      radius: 28,
      raised: true,
      blur: true,
      padding: const EdgeInsets.all(14),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text(
            'Choose employee',
            style: TextStyle(
              fontSize: 21,
              fontWeight: FontWeight.w900,
              color: EmployeeGlass.ink,
            ),
          ),
          const SizedBox(height: 5),
          const Text(
            'Read authorized records in this project only.',
            textAlign: TextAlign.center,
            style: TextStyle(color: EmployeeGlass.muted),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: controller,
            textInputAction: TextInputAction.search,
            onSubmitted: (_) => applySearch(),
            decoration: InputDecoration(
              labelText: 'Search employees',
              prefixIcon: const Icon(Icons.search),
              suffixIcon: IconButton(
                tooltip: 'Search employees',
                onPressed: applySearch,
                icon: const Icon(Icons.arrow_forward),
              ),
            ),
          ),
          const SizedBox(height: 8),
          ListTile(
            leading: const Icon(
              Icons.groups_outlined,
              color: EmployeeGlass.cobalt,
            ),
            title: const Text(
              'All project employees',
              style: TextStyle(fontWeight: FontWeight.w900),
            ),
            trailing: widget.selectedId == null
                ? const Icon(Icons.check, color: EmployeeGlass.green)
                : null,
            onTap: () => Navigator.pop(context, EmployeeDirectoryChoice.all),
          ),
          Flexible(
            child: FutureBuilder<Map<String, dynamic>>(
              future: data,
              builder: (ctx, snap) {
                if (snap.connectionState == ConnectionState.waiting)
                  return const Center(child: EmployeeMotionLoader());
                if (snap.hasError)
                  return ErrorPanel(
                    message: snap.error.toString(),
                    retry: load,
                  );
                final rows = listOf(snap.data?['data'])
                    .map(objectOf)
                    .where((r) => (numberOf(r['id']) ?? 0) > 0)
                    .toList();
                final last =
                    numberOf(objectOf(snap.data?['meta'])['last_page']) ?? 1;
                return Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Flexible(
                      child: ListView(
                        shrinkWrap: true,
                        children: [
                          if (rows.isEmpty)
                            const Padding(
                              padding: EdgeInsets.all(12),
                              child: Text('No authorized employees found.'),
                            ),
                          for (final row in rows)
                            ListTile(
                              leading: const CircleAvatar(
                                backgroundColor: EmployeeGlass.ice,
                                child: Icon(
                                  Icons.person_outline,
                                  color: EmployeeGlass.ink,
                                ),
                              ),
                              title: Text(
                                '${row['name'] ?? 'Employee'}',
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                              trailing: widget.selectedId == numberOf(row['id'])
                                  ? const Icon(
                                      Icons.check,
                                      color: EmployeeGlass.green,
                                    )
                                  : null,
                              onTap: () => Navigator.pop(
                                context,
                                EmployeeDirectoryChoice(
                                  numberOf(row['id']),
                                  '${row['name'] ?? 'Employee'}',
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                    if (last > 1)
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          IconButton(
                            tooltip: 'Previous employee page',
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
                            tooltip: 'Next employee page',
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
    ),
  );
}
