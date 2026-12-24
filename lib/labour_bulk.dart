import 'employee_feedback.dart';
import 'package:flutter/material.dart';
import 'live_employee_app.dart';

/// Mark a selected group of labourers for one date. No automatic submission:
/// user must review each selected status and confirm the server write.
class LabourBulkMark extends StatefulWidget {
  const LabourBulkMark({super.key, required this.api, required this.projectId});
  final ApiClient api;
  final int projectId;
  @override
  State<LabourBulkMark> createState() => _LabourBulkMarkState();
}

class _LabourBulkMarkState extends State<LabourBulkMark> {
  Future<Map<String, dynamic>>? labour;
  final selections = <int, String>{};
  final hours = TextEditingController(text: '8');
  DateTime date = DateTime.now();
  bool saving = false;
  int validationAttempt = 0;
  bool invalidHours = false;
  int page = 1;

  @override
  void dispose() {
    hours.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    loadPage();
  }

  void loadPage() {
    labour = widget.api.call(
      'GET',
      'attendance/labour',
      query: {
        'project_id': widget.projectId.toString(),
        'status': 'active',
        'per_page': '100',
        'page': page.toString(),
      },
    );
    if (mounted) {
      setState(() {});
    }
  }

  Future<void> submit() async {
    if (saving) return;
    if (selections.isEmpty) {
      await EmployeeFeedback.failure(context, 'Select at least one labourer.');
      return;
    }
    final regularHours = double.tryParse(hours.text.trim());
    if (regularHours == null || regularHours < 0 || regularHours > 24) {
      setState(() {
        invalidHours = true;
        validationAttempt++;
      });
      await EmployeeFeedback.failure(
        context,
        'Hours must be between 0 and 24.',
      );
      return;
    }
    final confirm = await EmployeeFeedback.confirm(
      context,
      'Submit attendance for ${selections.length} selected workers on ${bulkDate(date)}? Present workers: $regularHours hours each. Existing entries may require update permission.',
    );
    if (confirm != true || !mounted) {
      return;
    }
    setState(() {
      saving = true;
    });
    try {
      await widget.api.call(
        'POST',
        'attendance/labour/mark',
        data: {
          'project_id': widget.projectId,
          'date': bulkDate(date),
          'records': selections.entries
              .map(
                (entry) => {
                  'labour_id': entry.key,
                  'status': entry.value,
                  if (entry.value == 'present') 'hours': regularHours,
                },
              )
              .toList(),
        },
      );
      if (mounted) {
        EmployeeFeedback.success(context, 'Attendance saved');
        Navigator.pop(context, true);
      }
    } catch (e) {
      if (mounted) {
        await EmployeeFeedback.failure(context, e);
      }
    } finally {
      if (mounted) {
        setState(() => saving = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Bulk labour attendance')),
    body: FutureBuilder<Map<String, dynamic>>(
      future: labour,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Center(child: Text('${snapshot.error}'));
        }
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final rows = listOf(snapshot.data!['data']).map(objectOf).toList();
        final meta = objectOf(snapshot.data!['meta']);
        final more = (numberOf(meta['last_page']) ?? 1) > 1;
        return Column(
          children: [
            ListTile(
              title: const Text('Attendance date'),
              subtitle: Text(bulkDate(date)),
              trailing: const Icon(Icons.calendar_month),
              onTap: () async {
                final next = await showDatePicker(
                  context: context,
                  initialDate: date,
                  firstDate: DateTime(2020),
                  lastDate: DateTime(2100),
                );
                if (next != null) {
                  setState(() => date = next);
                }
              },
            ),
            if (more)
              const Card(
                child: ListTile(
                  leading: Icon(Icons.info_outline),
                  title: Text('Select workers across pages'),
                  subtitle: Text(
                    'Selections remain saved while navigating pages. '
                    'Only explicitly selected workers are submitted.',
                  ),
                ),
              ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: ValidationShake(
                attempt: validationAttempt,
                child: TextField(
                  controller: hours,
                  onChanged: (_) => setState(() => invalidHours = false),
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: InputDecoration(
                    labelText: 'Hours for all selected present workers (0–24)',
                    errorText: invalidHours ? 'Enter hours from 0 to 24' : null,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 10),
            Expanded(
              child: ListView.builder(
                itemCount: rows.length,
                itemBuilder: (context, index) {
                  final worker = rows[index];
                  final id = numberOf(worker['id']);
                  if (id == null) {
                    return const SizedBox.shrink();
                  }
                  return Card(
                    child: Column(
                      children: [
                        ListTile(
                          title: Text('${worker['name'] ?? 'Worker'}'),
                          subtitle: Text('${worker['role'] ?? ''}'),
                          trailing: selections.containsKey(id)
                              ? const Icon(
                                  Icons.check_circle,
                                  color: Colors.green,
                                )
                              : null,
                        ),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                          children: [
                            ChoiceChip(
                              label: const Text('Present'),
                              selected: selections[id] == 'present',
                              onSelected: (selected) => setState(() {
                                if (selected) {
                                  selections[id] = 'present';
                                } else {
                                  selections.remove(id);
                                }
                              }),
                            ),
                            ChoiceChip(
                              label: const Text('Absent'),
                              selected: selections[id] == 'absent',
                              onSelected: (selected) => setState(() {
                                if (selected) {
                                  selections[id] = 'absent';
                                } else {
                                  selections.remove(id);
                                }
                              }),
                            ),
                            TextButton(
                              onPressed: () => setState(() {
                                selections.remove(id);
                              }),
                              child: const Text('Clear'),
                            ),
                          ],
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
            if (more)
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  OutlinedButton(
                    onPressed: page > 1
                        ? () {
                            page--;
                            loadPage();
                          }
                        : null,
                    child: const Text('Previous'),
                  ),
                  Text('Page $page / ${numberOf(meta['last_page']) ?? 1}'),
                  OutlinedButton(
                    onPressed: page < (numberOf(meta['last_page']) ?? 1)
                        ? () {
                            page++;
                            loadPage();
                          }
                        : null,
                    child: const Text('Next'),
                  ),
                ],
              ),
            Padding(
              padding: const EdgeInsets.all(12),
              child: FilledButton(
                onPressed: saving ? null : submit,
                child: Text(
                  saving
                      ? 'Saving...'
                      : 'Submit ${selections.length} selected attendance records',
                ),
              ),
            ),
          ],
        );
      },
    ),
  );
}

String bulkDate(DateTime date) =>
    "${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}";
