import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'live_employee_app.dart';
import 'task_notifications_screen.dart';
import 'api_diagnostics_screen.dart';
import 'employee_feedback.dart';
import 'employee_motion.dart';
import 'employee_glass.dart';
import 'employee_tasks.dart';
import 'employee_attendance.dart';
import 'employee_inbox_sync.dart';
import 'employee_alerts.dart';
import 'employee_notification_glass.dart';
import 'crm_screens.dart';

class BmColors {
  static const navy = EmployeeGlass.ink;
  static const blue = EmployeeGlass.cobalt;
  static const cyan = EmployeeGlass.darkCyan;
  static const teal = EmployeeGlass.green;
  static const purple = Color(0xFF5235AA);
  static const background = EmployeeGlass.ice;
  static const muted = EmployeeGlass.muted;
}

class BmLogo extends StatelessWidget {
  const BmLogo({super.key, this.size = 48});
  final double size;
  @override
  Widget build(BuildContext context) => SizedBox(
    height: size,
    width: size,
    child: EmployeeGlassLens(
      radius: size * .26,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Icon(
            Icons.apartment_rounded,
            color: const Color(0xFFBDEBFF),
            size: size * .69,
          ),
          Positioned(
            left: size * .11,
            bottom: size * .055,
            child: Text(
              'S',
              style: TextStyle(
                fontSize: size * .65,
                fontStyle: FontStyle.italic,
                fontWeight: FontWeight.w900,
                height: 1,
                color: Colors.white,
                shadows: const [
                  Shadow(
                    color: Color(0xAA003D90),
                    blurRadius: 3,
                    offset: Offset(1, 2),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

class BmSoftCard extends StatelessWidget {
  const BmSoftCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
  });
  final Widget child;
  final EdgeInsetsGeometry padding;
  @override
  Widget build(BuildContext context) =>
      EmployeeGlassPanel(padding: padding, radius: 19, child: child);
}

class BmPrimaryButton extends StatelessWidget {
  const BmPrimaryButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon = Icons.arrow_forward_rounded,
  });
  final String label;
  final VoidCallback? onPressed;
  final IconData icon;
  @override
  Widget build(BuildContext context) => Opacity(
    opacity: onPressed == null ? .56 : 1,
    child: EmployeeGlassLens(
      radius: 26,
      child: EmployeePressable(
        radius: BorderRadius.circular(26),
        onTap: onPressed,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 52),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Flexible(
                  child: Text(
                    label,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      fontSize: 15,
                    ),
                  ),
                ),
                const SizedBox(width: 9),
                Icon(icon, color: Colors.white),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

class BmModuleHero extends StatelessWidget {
  const BmModuleHero({
    super.key,
    required this.title,
    required this.subtitle,
    required this.icon,
    this.accent = BmColors.blue,
  });
  final String title;
  final String subtitle;
  final IconData icon;
  final Color accent;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(14, 8, 14, 15),
    child: EmployeeGlassPanel(
      radius: 23,
      raised: true,
      padding: const EdgeInsets.all(18),
      child: Row(
        children: [
          SizedBox(
            width: 54,
            height: 54,
            child: EmployeeGlassPanel(
              tint: Color.lerp(EmployeeGlass.ice, accent, .22)!,
              radius: 16,
              child: Icon(
                icon,
                size: 29,
                color: EmployeeGlass.readableAccent(accent),
              ),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    color: BmColors.navy,
                    fontWeight: FontWeight.w900,
                    fontSize: 19,
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  subtitle,
                  maxLines: 3,
                  style: const TextStyle(color: BmColors.muted, fontSize: 12),
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

class BmStatusChip extends StatelessWidget {
  const BmStatusChip({
    super.key,
    required this.label,
    this.color = BmColors.blue,
  });
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(20),
      gradient: LinearGradient(
        colors: [
          Colors.white,
          Color.alphaBlend(color.withValues(alpha: .16), EmployeeGlass.pearl),
        ],
      ),
      border: Border.all(color: Colors.white, width: 1),
      boxShadow: [
        BoxShadow(
          color: color.withValues(alpha: .09),
          blurRadius: 5,
          offset: const Offset(0, 2),
        ),
      ],
    ),
    child: Text(
      label,
      style: TextStyle(
        fontSize: 11,
        fontWeight: FontWeight.w800,
        color: EmployeeGlass.readableAccent(color),
      ),
    ),
  );
}

class BmSlideRoute<T> extends PageRouteBuilder<T> {
  BmSlideRoute({required Widget page})
    : super(
        transitionDuration: EmployeeMotion.page,
        reverseTransitionDuration: EmployeeMotion.reversePage,
        pageBuilder: (_, _, _) => page,
        transitionsBuilder: EmployeeMotion.pageTransition,
      );
}

class BmDashboard extends StatefulWidget {
  const BmDashboard({
    super.key,
    required this.api,
    required this.profile,
    required this.projectId,
    required this.modules,
    required this.onModule,
    required this.onProject,
    required this.onLogout,
    required this.biometricsEnabled,
    required this.onBiometricsChanged,
  });
  final ApiClient api;
  final Map<String, dynamic> profile;
  final int? projectId;
  final List<ModuleLink> modules;
  final ValueChanged<ModuleLink> onModule;
  final ValueChanged<int?> onProject;
  final Future<void> Function() onLogout;
  final bool biometricsEnabled;
  final Future<void> Function(bool) onBiometricsChanged;

  @override
  State<BmDashboard> createState() => _BmDashboardState();
}

class _BmDashboardState extends State<BmDashboard> with WidgetsBindingObserver {
  final shell = GlobalKey<ScaffoldState>();
  Future<Map<String, dynamic>>? summary, today, upcoming, leads;
  late final inbox = EmployeeInboxSync(widget.api, onBanner: _showBanner);
  final alerts = EmployeeNativeAlerts.instance;
  String? _alertSession;
  late final push = EmployeePushBridge(
    widget.api,
    onWake: () => inbox.refresh(changed: true),
    onTap: _pushTap,
    onBanner: _showBanner,
  );
  int tab = 0;
  bool resumed = true, pushNavigating = false, loggingOut = false;
  String? pendingNotification;
  EmployeeAlertHint? _banner;
  String? _bannerModule;
  Timer? _bannerTimer;

  void _clearBanner() {
    _bannerTimer?.cancel();
    _bannerTimer = null;
    _banner = null;
    _bannerModule = null;
  }

  void _showBanner(EmployeeAlertHint hint, Map<String, dynamic> row) {
    if (!mounted ||
        !resumed ||
        widget.api.sessionClosing ||
        hint.project != widget.projectId ||
        ModalRoute.of(context)?.isCurrent != true)
      return;
    _bannerTimer?.cancel();
    setState(() {
      _banner = hint;
      _bannerModule = row['module']?.toString();
    });
    _bannerTimer = Timer(const Duration(seconds: 8), () {
      if (mounted) setState(_clearBanner);
    });
  }

  void _openBanner() {
    final hint = _banner;
    if (hint == null) return;
    setState(_clearBanner);
    _pushTap(hint.id, hint.project);
  }

  int? pendingProject;
  Set<String> get permissions =>
      listOf(widget.profile['permissions']).map((e) => e.toString()).toSet();
  bool get isSuperadmin =>
      listOf(widget.profile['role_names'])
          .any((r) => ['superadmin', 'super-admin'].contains('$r'));
  bool get canTasks =>
      permissions.contains('read employee task') || isSuperadmin;
  bool get canLeads => widget.modules.any((m) => m.route == 'crm/leads');
  Set<String> get crmPermissions => isSuperadmin
      ? {...permissions, 'create lead', 'update lead', 'create calllog'}
      : permissions;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    reload();
    inbox.addListener(_updateInbox);
    _activateAlerts();
    inbox.start(widget.projectId);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _startAlertDelivery();
        _maybeOpenPush();
      }
    });
  }

  void _activateAlerts() {
    final session = widget.api.token;
    _alertSession = session;
    if (session != null)
      alerts.activate(session, () {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _maybeOpenPush();
        });
        WidgetsBinding.instance.ensureVisualUpdate();
      });
  }

  Future<void> _startAlertDelivery() async {
    await alerts.requestPermission();
    if (!mounted || !resumed) return;
    await push.start();
    if (mounted) _maybeOpenPush();
  }

  void _updateInbox() {
    if (mounted) setState(() {});
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      resumed = false;
      _clearBanner();
      inbox.stop();
      alerts.pause(_alertSession);
      push.pause();
      if (mounted) setState(() {});
    } else if (state == AppLifecycleState.resumed)
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        resumed = true;
        _activateAlerts();
        inbox.start(widget.projectId);
        _startAlertDelivery();
        if (tab == 0) reload();
        _maybeOpenPush();
      });
  }

  @override
  void didUpdateWidget(covariant BmDashboard old) {
    super.didUpdateWidget(old);
    if (old.projectId != widget.projectId || old.profile != widget.profile) {
      tab = 0;
      _clearBanner();
      reload();
      _activateAlerts();
      inbox.start(widget.projectId);
      _startAlertDelivery();
      _maybeOpenPush();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _clearBanner();
    inbox.removeListener(_updateInbox);
    inbox.dispose();
    alerts.pause(_alertSession);
    push.dispose();
    super.dispose();
  }

  void _pushTap(String id, int project) {
    pendingNotification = id;
    pendingProject = project;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _maybeOpenPush();
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  Future<void> _maybeOpenPush() async {
    if (!mounted || !resumed || pushNavigating || widget.projectId == null)
      return;
    final pending = EmployeePushBridge.pendingTap;
    if (pendingNotification == null &&
        pending != null &&
        pending.token == widget.api.token) {
      pendingNotification = pending.id;
      pendingProject = pending.project;
    }
    final local = alerts.takePending(widget.api.token);
    if (pendingNotification == null && local != null) {
      pendingNotification = local.id;
      pendingProject = local.project;
    }
    if (pendingNotification == null) return;
    EmployeePushBridge.pendingTap = null;
    final project = pendingProject, id = pendingNotification!;
    pendingNotification = null;
    pendingProject = null;
    if (project != widget.projectId) {
      EmployeeFeedback.toast(
        context,
        'Switch to the notification’s project to view its inbox.',
      );
      return;
    }
    pushNavigating = true;
    try {
      await openEmployeeNotification(
        context,
        api: widget.api,
        projectId: widget.projectId!,
        notificationId: id,
        permissions: crmPermissions,
        onChanged: () => inbox.refresh(changed: true),
      );
    } catch (e) {
      if (mounted) await EmployeeFeedback.failure(context, e);
    } finally {
      pushNavigating = false;
    }
  }

  void reload() {
    if (widget.projectId == null) {
      summary = null;
      today = null;
      upcoming = null;
      leads = null;
      return;
    }
    final q = {'project_id': '${widget.projectId}'};
    summary = widget.api.call('GET', 'dashboard', query: q);
    today = widget.api.call('GET', 'attendance/staff/today', query: q);
    upcoming = canTasks
        ? widget.api.call(
            'GET',
            'tasks',
            query: {...q, 'status': 'due_today', 'per_page': '3'},
          )
        : null;
    leads = canLeads
        ? widget.api.call(
            'GET',
            'crm/leads',
            query: {...q, 'follow_up_scope': 'due_today', 'per_page': '3'},
          )
        : null;
    for (final future in [
      summary,
      today,
      upcoming,
      leads,
    ].whereType<Future<Map<String, dynamic>>>()) {
      future.then<void>((_) {}, onError: (Object _, StackTrace __) {});
    }
    if (mounted) setState(() {});
  }

  void settings() => Navigator.push(
    context,
    BmSlideRoute<void>(
      page: BmSettings(
        enabled: widget.biometricsEnabled,
        onChanged: widget.onBiometricsChanged,
        profile: objectOf(widget.profile['user']),
        onSignOut: logout,
        projectName: listOf(widget.profile['projects'])
            .map(objectOf)
            .where((p) => numberOf(p['id']) == widget.projectId)
            .map((p) => p['name'].toString())
            .firstOrNull,
      ),
    ),
  );
  Future<void> logout() async {
    if (loggingOut ||
        !await EmployeeFeedback.confirm(
          context,
          'Sign out of Smart Developer ERP?',
        ) ||
        !mounted)
      return;
    setState(() {
      loggingOut = true;
      _clearBanner();
    });
    inbox.stop();
    push.pause();
    await widget.onLogout();
    if (mounted) {
      setState(() => loggingOut = false);
      if (widget.api.token != null) {
        _activateAlerts();
        inbox.start(widget.projectId);
        await _startAlertDelivery();
      }
    }
  }

  Future<void> notifications() async {
    if (widget.projectId == null) {
      await EmployeeFeedback.failure(context, 'Select a project first.');
      return;
    }
    await Navigator.push(
      context,
      BmSlideRoute<void>(
        page: TaskNotificationsScreen(
          api: widget.api,
          projectId: widget.projectId!,
          permissions: crmPermissions,
          onChanged: () => inbox.refresh(changed: true),
          refreshSignal: inbox,
        ),
      ),
    );
    if (mounted) inbox.refresh(changed: true);
  }

  void select(int index) {
    if (index == 4) {
      shell.currentState?.openDrawer();
      return;
    }
    if (index == 1 && !canTasks || index == 3 && !canLeads) return;
    if (widget.projectId == null && index != 0) {
      EmployeeFeedback.failure(context, 'Select a project first.');
      return;
    }
    setState(() => tab = index);
    if (index == 0) reload();
    inbox.refresh();
  }

  Widget title(String text) => Text(
    text,
    style: const TextStyle(
      fontWeight: FontWeight.w900,
      fontSize: 19,
      color: BmColors.navy,
    ),
  );
  Widget stat(
    String label,
    dynamic count,
    IconData icon,
    Color color,
    VoidCallback? action,
  ) => Expanded(
    child: EmployeeGlassPanel(
      radius: 20,
      tint: Color.lerp(EmployeeGlass.ice, color, .12)!,
      raised: true,
      child: InkWell(
        onTap: action,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: EmployeeGlass.surface(
                  radius: 12,
                  tint: Color.lerp(EmployeeGlass.ice, color, .19)!,
                ),
                child: Icon(icon, color: EmployeeGlass.readableAccent(color)),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    AnimatedSwitcher(
                      duration: const Duration(milliseconds: 220),
                      child: Text(
                        '${count ?? '—'}',
                        key: ValueKey(count),
                        style: const TextStyle(
                          fontSize: 24,
                          fontWeight: FontWeight.w900,
                          color: BmColors.navy,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
  Widget heading(String text, VoidCallback? action) => Row(
    children: [
      Expanded(child: title(text)),
      if (action != null)
        TextButton(onPressed: action, child: const Text('View all')),
    ],
  );
  Widget projectPicker(List<Map<String, dynamic>> projects, String name) =>
      Padding(
        padding: const EdgeInsets.fromLTRB(14, 5, 14, 8),
        child: EmployeeGlassPanel(
          radius: 18,
          raised: true,
          child: PopupMenuButton<int>(
            tooltip: 'Switch project',
            enabled: projects.length > 1,
            onSelected: widget.onProject,
            itemBuilder: (_) => [
              for (final p in projects)
                PopupMenuItem<int>(
                  value: numberOf(p['id']),
                  child: Text('${p['name'] ?? 'Project'}'),
                ),
            ],
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
              child: Row(
                children: [
                  const Icon(Icons.layers_outlined, color: BmColors.blue),
                  const SizedBox(width: 8),
                  const Text('Active Project: '),
                  Expanded(
                    child: Text(
                      name,
                      style: const TextStyle(fontWeight: FontWeight.w800),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (projects.length > 1) const Icon(Icons.expand_more),
                ],
              ),
            ),
          ),
        ),
      );
  Widget dashboard(String name) => RefreshIndicator(
    onRefresh: () async {
      reload();
      try {
        await Future.wait(
          [
            summary,
            today,
            upcoming,
            leads,
          ].whereType<Future<Map<String, dynamic>>>(),
        );
      } catch (_) {}
    },
    child: ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(14, 5, 14, 16),
      children: [
        Text(
          'Welcome, $name',
          style: const TextStyle(
            fontSize: 24,
            fontWeight: FontWeight.w900,
            color: BmColors.navy,
          ),
        ),
        const Text('Here’s your workspace overview for today.'),
        const SizedBox(height: 14),
        title('Performance snapshot'),
        const SizedBox(height: 8),
        FutureBuilder<Map<String, dynamic>>(
          future: summary,
          builder: (ctx, snap) {
            final data = objectOf(snap.data?['data']),
                tasks = objectOf(data['tasks']),
                crm = objectOf(data['crm']);
            return Column(
              children: [
                Row(
                  children: [
                    stat(
                      'Pending tasks',
                      tasks['pending'],
                      Icons.assignment_outlined,
                      BmColors.blue,
                      canTasks ? () => select(1) : null,
                    ),
                    const SizedBox(width: 8),
                    stat(
                      'In progress',
                      tasks['in_progress'],
                      Icons.timelapse,
                      BmColors.cyan,
                      canTasks ? () => select(1) : null,
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    stat(
                      'My leads',
                      crm['total_leads'],
                      Icons.people_alt_outlined,
                      BmColors.teal,
                      canLeads ? () => select(3) : null,
                    ),
                    const SizedBox(width: 8),
                    stat(
                      'Overdue follow-ups',
                      crm['overdue_followups'],
                      Icons.event_busy,
                      Colors.red.shade700,
                      canLeads ? () => select(3) : null,
                    ),
                  ],
                ),
                if (snap.hasError)
                  const Text('Statistics unavailable. Pull down to retry.'),
              ],
            );
          },
        ),
        const SizedBox(height: 12),
        FutureBuilder<Map<String, dynamic>>(
          future: today,
          builder: (ctx, snap) {
            final data = objectOf(snap.data?['data']);
            return BmSoftCard(
              child: Row(
                children: [
                  const CircleAvatar(
                    backgroundColor: Color(0xFFD6F8ED),
                    child: Icon(Icons.fingerprint, color: BmColors.teal),
                  ),
                  const SizedBox(width: 9),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Attendance',
                          style: TextStyle(fontWeight: FontWeight.w800),
                        ),
                        Text(
                          snap.hasError
                              ? 'Attendance unavailable'
                              : attendanceMachineStatus(data['status']),
                        ),
                        if (data['check_in_time'] != null)
                          Text(
                            'In: ${displayDate(data['check_in_time'])}',
                            style: const TextStyle(fontSize: 11),
                          ),
                        if (data['check_out_time'] != null)
                          Text(
                            'Out: ${displayDate(data['check_out_time'])}',
                            style: const TextStyle(fontSize: 11),
                          ),
                      ],
                    ),
                  ),
                  OutlinedButton(
                    onPressed: () => select(2),
                    child: const Text('View records'),
                  ),
                ],
              ),
            );
          },
        ),
        if (canTasks) ...[
          const SizedBox(height: 8),
          heading('Upcoming Tasks', () => select(1)),
          FutureBuilder<Map<String, dynamic>>(
            future: upcoming,
            builder: (ctx, snap) {
              if (snap.connectionState == ConnectionState.waiting)
                return const LinearProgressIndicator();
              if (snap.hasError)
                return const Text('Tasks unavailable. Open My Tasks to retry.');
              final rows = listOf(snap.data?['data']).map(objectOf);
              return Column(
                children: [
                  if (rows.isEmpty)
                    const BmSoftCard(child: Text('No tasks due today.')),
                  for (final row in rows)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 7),
                      child: taskRow(row, () async {
                        final id = numberOf(row['id']);
                        if (id == null || widget.projectId == null) return;
                        await Navigator.push(
                          context,
                          BmSlideRoute<void>(
                            page: EmployeeTaskDetail(
                              api: widget.api,
                              projectId: widget.projectId!,
                              id: id,
                            ),
                          ),
                        );
                        if (mounted) reload();
                      }),
                    ),
                ],
              );
            },
          ),
        ],
        if (canLeads) ...[
          const SizedBox(height: 8),
          heading('Lead Follow-up', () => select(3)),
          FutureBuilder<Map<String, dynamic>>(
            future: leads,
            builder: (ctx, snap) {
              if (snap.connectionState == ConnectionState.waiting)
                return const LinearProgressIndicator();
              if (snap.hasError)
                return const Text(
                  'Follow-ups unavailable. Open My Leads to retry.',
                );
              final rows = listOf(snap.data?['data']).map(objectOf);
              return Column(
                children: [
                  if (rows.isEmpty)
                    const BmSoftCard(child: Text('No follow-ups due today.')),
                  for (final row in rows)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 7),
                      child: BmSoftCard(
                        padding: EdgeInsets.zero,
                        child: ListTile(
                          leading: const Icon(
                            Icons.people_outline,
                            color: BmColors.blue,
                          ),
                          title: Text(displayLeadName(row)),
                          subtitle: Text(
                            'Follow-up: ${displayDate(row['follow_up'])}',
                          ),
                          trailing: const Icon(Icons.chevron_right),
                          onTap: () async {
                            final id = numberOf(row['id']);
                            if (id == null || widget.projectId == null) return;
                            await Navigator.push(
                              context,
                              BmSlideRoute<void>(
                                page: LeadDetail(
                                  api: widget.api,
                                  id: id,
                                  projectId: widget.projectId!,
                                  permissions: crmPermissions,
                                ),
                              ),
                            );
                            if (mounted) reload();
                          },
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
        ],
        if (widget.modules.isNotEmpty) ...[
          const SizedBox(height: 12),
          heading('Explore modules', () => shell.currentState?.openDrawer()),
          for (final item in widget.modules.take(4))
            Padding(
              padding: const EdgeInsets.only(bottom: 7),
              child: BmSoftCard(
                padding: EdgeInsets.zero,
                child: ListTile(
                  leading: Icon(item.icon, color: BmColors.blue),
                  title: Text(item.title),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => widget.onModule(item),
                ),
              ),
            ),
        ],
      ],
    ),
  );
  @override
  Widget build(BuildContext context) {
    final user = objectOf(widget.profile['user']),
        name = user['name']?.toString() ?? 'Employee';
    final projects = listOf(widget.profile['projects'])
        .map(objectOf)
        .where((p) => numberOf(p['id']) != null)
        .toList();
    final current = projects.where(
          (p) => numberOf(p['id']) == widget.projectId,
        ),
        project = widget.projectId;
    final projectName = current.isEmpty
        ? 'Select project'
        : '${current.first['name'] ?? 'Project'}';
    final Widget body = project == null || tab == 0
        ? dashboard(name)
        : tab == 1
        ? EmployeeTasks(api: widget.api, projectId: project, embedded: true)
        : tab == 2
        ? EmployeeAttendance(
            api: widget.api,
            projectId: project,
            embedded: true,
          )
        : CrmScreen(
            api: widget.api,
            projectId: project,
            permissions: crmPermissions,
            embedded: true,
          );
    return Scaffold(
      key: shell,
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        title: const Row(
          children: [
            BmLogo(size: 30),
            SizedBox(width: 7),
            Expanded(
              child: Text(
                employeeBrand,
                maxLines: 2,
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900),
              ),
            ),
          ],
        ),
        leading: IconButton(
          tooltip: 'Open menu',
          icon: const Icon(Icons.menu),
          onPressed: () => shell.currentState?.openDrawer(),
        ),
        actions: [
          IconButton(
            tooltip: 'Notifications',
            onPressed: notifications,
            icon: Badge(
              isLabelVisible: (inbox.unread ?? 0) > 0,
              label: Text(
                (inbox.unread ?? 0) > 99 ? '99+' : '${inbox.unread ?? 0}',
              ),
              child: const Icon(Icons.notifications_none),
            ),
          ),
          IconButton(
            tooltip: 'Settings',
            onPressed: settings,
            icon: CircleAvatar(
              radius: 15,
              backgroundColor: const Color(0xFFDCE6F5),
              child: Text(
                _initials(name),
                style: const TextStyle(
                  fontSize: 11,
                  color: BmColors.navy,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ),
        ],
      ),
      drawerScrimColor: const Color(0x350D315E),
      drawer: Drawer(
        width: MediaQuery.sizeOf(context).width.clamp(0, 420).toDouble() * .90,
        backgroundColor: Colors.transparent,
        elevation: 0,
        shape: const RoundedRectangleBorder(),
        child: EmployeeCurvedDrawer(
          child: Column(
            children: [
              Container(
                margin: const EdgeInsets.fromLTRB(12, 9, 12, 12),
                decoration: EmployeeGlass.surface(radius: 21, strong: true),
                child: ListTile(
                  leading: CircleAvatar(
                    backgroundColor: EmployeeGlass.ice,
                    child: Text(
                      _initials(name),
                      style: const TextStyle(
                        color: BmColors.navy,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                  title: Text(
                    name,
                    style: const TextStyle(fontWeight: FontWeight.w900),
                  ),
                  subtitle: const Text(employeeBrand),
                  trailing: IconButton(
                    tooltip: 'Close menu',
                    icon: const Icon(Icons.close),
                    onPressed: () => Navigator.pop(context),
                  ),
                ),
              ),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(4, 0, 6, 8),
                  children:
                      <Widget>[
                            ListTile(
                              leading: const Icon(Icons.home_outlined),
                              title: const Text('Dashboard'),
                              selected: tab == 0,
                              selectedTileColor: Colors.transparent,
                              selectedColor: Colors.white,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(13),
                              ),
                              onTap: () {
                                Navigator.pop(context);
                                select(0);
                              },
                            ),
                            if (canTasks)
                              ListTile(
                                leading: const Icon(Icons.assignment_outlined),
                                title: const Text('My Tasks'),
                                selected: tab == 1,
                                selectedTileColor: Colors.transparent,
                                selectedColor: Colors.white,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(13),
                                ),
                                onTap: () {
                                  Navigator.pop(context);
                                  select(1);
                                },
                              ),
                            ListTile(
                              leading: const Icon(Icons.access_time),
                              title: const Text('Attendance'),
                              selected: tab == 2,
                              selectedTileColor: Colors.transparent,
                              selectedColor: Colors.white,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(13),
                              ),
                              onTap: () {
                                Navigator.pop(context);
                                select(2);
                              },
                            ),
                            if (canLeads)
                              ListTile(
                                leading: const Icon(Icons.people_outline),
                                title: const Text('My Leads'),
                                selected: tab == 3,
                                selectedColor: Colors.white,
                                onTap: () {
                                  Navigator.pop(context);
                                  select(3);
                                },
                              ),
                            ListTile(
                              leading: const Icon(Icons.notifications_none),
                              title: const Text('Notifications'),
                              onTap: () {
                                Navigator.pop(context);
                                notifications();
                              },
                            ),
                            for (final item in widget.modules.where(
                              (item) => item.route != 'crm/leads',
                            ))
                              ListTile(
                                leading: Icon(item.icon),
                                title: Text(item.title),
                                onTap: () {
                                  Navigator.pop(context);
                                  widget.onModule(item);
                                },
                              ),
                            const Divider(),
                            ListTile(
                              leading: const Icon(Icons.fact_check_outlined),
                              title: const Text('API Diagnostics'),
                              onTap: () {
                                Navigator.pop(context);
                                Navigator.push(
                                  context,
                                  BmSlideRoute<void>(
                                    page: ApiDiagnosticsScreen(
                                      api: widget.api,
                                      projectId: project,
                                    ),
                                  ),
                                );
                              },
                            ),
                            ListTile(
                              leading: const Icon(Icons.settings_outlined),
                              title: const Text('Settings'),
                              onTap: () {
                                Navigator.pop(context);
                                settings();
                              },
                            ),
                            ListTile(
                              leading: const Icon(
                                Icons.logout,
                                color: Colors.red,
                              ),
                              title: const Text('Logout'),
                              onTap: loggingOut
                                  ? null
                                  : () {
                                      Navigator.pop(context);
                                      logout();
                                    },
                            ),
                          ]
                          .asMap()
                          .entries
                          .map(
                            (entry) => EmployeeMenuEntrance(
                              index: entry.key,
                              child:
                                  entry.value is ListTile &&
                                      (entry.value as ListTile).selected
                                  ? EmployeeGlassLens(
                                      radius: 25,
                                      child: entry.value,
                                    )
                                  : entry.value,
                            ),
                          )
                          .toList(),
                ),
              ),
            ],
          ),
        ),
      ),
      bottomNavigationBar: EmployeeAnimatedNavigation(
        selectedIndex: tab == 2
            ? 3
            : tab == 3
            ? 2
            : tab,
        onSelected: (i) => select(
          i == 2
              ? 3
              : i == 3
              ? 2
              : i,
        ),
        destinations: [
          const EmployeeNavDestination(
            label: 'Home',
            icon: Icons.home_outlined,
            selectedIcon: Icons.home_rounded,
          ),
          EmployeeNavDestination(
            label: 'Tasks',
            icon: Icons.assignment_outlined,
            selectedIcon: Icons.assignment_rounded,
            enabled: canTasks,
          ),
          EmployeeNavDestination(
            label: 'Leads',
            icon: Icons.people_outline,
            selectedIcon: Icons.people_rounded,
            enabled: canLeads,
          ),
          const EmployeeNavDestination(
            label: 'Attendance',
            icon: Icons.access_time,
            selectedIcon: Icons.watch_later_rounded,
          ),
          const EmployeeNavDestination(label: 'More', icon: Icons.more_horiz),
        ],
      ),
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            AnimatedSwitcher(
              duration: EmployeeMotion.duration(
                context,
                const Duration(milliseconds: 220),
              ),
              transitionBuilder: (child, animation) => SizeTransition(
                sizeFactor: animation,
                alignment: Alignment.topCenter,
                child: FadeTransition(opacity: animation, child: child),
              ),
              child: _banner == null
                  ? const SizedBox.shrink()
                  : Padding(
                      key: ValueKey(_banner!.key),
                      padding: const EdgeInsets.fromLTRB(12, 5, 12, 4),
                      child: EmployeeNotificationPanel(
                        priority: _banner!.priority,
                        title: _banner!.title,
                        message: _banner!.message,
                        module: _bannerModule,
                        compact: true,
                        unread: true,
                        onTap: _openBanner,
                        onDismiss: () => setState(_clearBanner),
                      ),
                    ),
            ),
            projectPicker(projects, projectName),
            if (loggingOut) const LinearProgressIndicator(),
            Expanded(
              child: AnimatedSwitcher(
                duration: EmployeeMotion.duration(context, EmployeeMotion.page),
                switchInCurve: EmployeeMotion.curve,
                switchOutCurve: Curves.easeInCubic,
                transitionBuilder: (child, a) => EmployeeMotion.reduced(context)
                    ? child
                    : FadeTransition(
                        opacity: a,
                        child: SlideTransition(
                          position: Tween<Offset>(
                            begin: const Offset(.035, .015),
                            end: Offset.zero,
                          ).animate(a),
                          child: child,
                        ),
                      ),
                child: KeyedSubtree(
                  key: ValueKey('$project:$tab'),
                  child: body,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class BmSettings extends StatefulWidget {
  const BmSettings({
    super.key,
    required this.enabled,
    required this.onChanged,
    this.profile = const {},
    this.onSignOut,
    this.projectName,
  });
  final Map<String, dynamic> profile;
  final VoidCallback? onSignOut;
  final String? projectName;
  final bool enabled;
  final Future<void> Function(bool) onChanged;
  @override
  State<BmSettings> createState() => _BmSettingsState();
}

class _BmSettingsState extends State<BmSettings> {
  late bool enabled = widget.enabled;
  bool busy = false;
  Future<void> update(bool next) async {
    if (busy) {
      return;
    }
    setState(() => busy = true);
    try {
      await widget.onChanged(next);
      if (mounted) {
        setState(() => enabled = next);
      }
    } catch (error) {
      if (mounted) {
        await EmployeeFeedback.failure(context, error);
      }
    } finally {
      if (mounted) {
        setState(() => busy = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: Colors.transparent,
    appBar: AppBar(title: const Text('Settings')),
    body: ListView(
      padding: const EdgeInsets.all(18),
      children: [
        if (widget.profile.isNotEmpty)
          BmSoftCard(
            child: Row(
              children: [
                CircleAvatar(
                  radius: 28,
                  backgroundColor: EmployeeGlass.ice,
                  child: Text(
                    _initials('${widget.profile['name'] ?? 'Employee'}'),
                    style: const TextStyle(
                      fontSize: 19,
                      fontWeight: FontWeight.w900,
                      color: BmColors.navy,
                    ),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${widget.profile['name'] ?? 'Employee'}',
                        style: const TextStyle(
                          fontSize: 19,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      if (widget.profile['email'] != null)
                        Text(
                          '${widget.profile['email']}',
                          style: const TextStyle(color: BmColors.muted),
                        ),
                      if (widget.projectName != null)
                        Text(
                          'Project: ${widget.projectName}',
                          style: const TextStyle(color: BmColors.muted),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        const SizedBox(height: 12),
        const Text(
          'Security & sign in',
          style: TextStyle(
            color: BmColors.navy,
            fontSize: 20,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 14),
        BmSoftCard(
          child: SwitchListTile.adaptive(
            contentPadding: EdgeInsets.zero,
            secondary: const Icon(
              Icons.fingerprint_rounded,
              color: BmColors.purple,
              size: 32,
            ),
            title: const Text(
              'Fingerprint / Face sign-in',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
            subtitle: const Text(
              'Use fingerprint or face to sign in again after logout. '
              'Closing the app keeps you signed in.',
            ),
            value: enabled,
            onChanged: busy ? null : update,
          ),
        ),
        const SizedBox(height: 14),
        const BmSoftCard(
          child: Row(
            children: [
              Icon(Icons.lock_outline_rounded, color: BmColors.teal),
              SizedBox(width: 12),
              Expanded(
                child: Text(
                  'Recent account emails are remembered. '
                  'Passwords are stored encrypted only after you opt in '
                  'and verify biometrics. Turning biometric sign-in off '
                  'deletes those saved passwords.',
                  style: TextStyle(color: BmColors.muted),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        BmSoftCard(
          padding: EdgeInsets.zero,
          child: ListTile(
            leading: const Icon(
              Icons.notifications_outlined,
              color: BmColors.blue,
            ),
            title: const Text(
              'Notifications',
              style: TextStyle(fontWeight: FontWeight.w900),
            ),
            subtitle: const Text(
              'Manage priority, sound and vibration in device settings.',
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: () async {
              try {
                final opened = await const MethodChannel(
                  'smart_erp/employee_feedback',
                ).invokeMethod<bool>('openNotificationSettings');
                if (opened == true) return;
              } catch (_) {}
              if (mounted)
                EmployeeFeedback.toast(
                  context,
                  'Open Smart ERP notification settings on your device.',
                );
            },
          ),
        ),
        const SizedBox(height: 10),
        const BmSoftCard(
          padding: EdgeInsets.zero,
          child: ListTile(
            leading: Icon(Icons.auto_awesome_outlined, color: BmColors.blue),
            title: Text(
              'Liquid Glass',
              style: TextStyle(fontWeight: FontWeight.w900),
            ),
            subtitle: Text(
              'High contrast · Reduced motion follows device settings',
            ),
          ),
        ),
        if (widget.onSignOut != null) ...[
          const SizedBox(height: 18),
          EmployeeGlassPanel(
            tint: const Color(0xFFF8DEE4),
            child: TextButton.icon(
              onPressed: widget.onSignOut,
              icon: const Icon(Icons.logout, color: EmployeeGlass.red),
              label: const Text(
                'Sign out',
                style: TextStyle(
                  color: EmployeeGlass.red,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ),
        ],
        const SizedBox(height: 26),
        const Center(
          child: Text(
            'Smart ERP',
            style: TextStyle(fontWeight: FontWeight.w900, color: BmColors.navy),
          ),
        ),
      ],
    ),
  );
}

String _initials(String name) {
  final parts = name.trim().split(RegExp(r'\s+'));
  if (parts.isEmpty || parts.first.isEmpty) {
    return 'BM';
  }
  if (parts.length == 1) {
    return parts.first.substring(0, 1).toUpperCase();
  }
  return ('${parts.first[0]}${parts.last[0]}').toUpperCase();
}
