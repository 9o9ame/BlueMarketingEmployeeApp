import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'live_employee_app.dart';
import 'task_notifications_screen.dart';
import 'api_diagnostics_screen.dart';
import 'employee_feedback.dart';
import 'employee_motion.dart';
import 'employee_glass.dart';
import 'employee_scope.dart';
import 'employee_profile.dart';
import 'employee_tasks.dart';
import 'employee_attendance.dart';
import 'employee_inbox_sync.dart';
import 'employee_alerts.dart';
import 'employee_launcher_branding.dart';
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
  Widget build(BuildContext context) {
    final uploaded = EmployeeBrandingMedia.logoOf(context);
    if (uploaded != null) {
      return SizedBox.square(
        dimension: size,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(size * .15),
          child: Image.memory(
            uploaded,
            fit: BoxFit.contain,
            gaplessPlayback: true,
            errorBuilder: (_, _, _) => _bundled(),
          ),
        ),
      );
    }
    return _bundled();
  }

  Widget _bundled() => SizedBox(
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
    this.onLock,
    required this.biometricsEnabled,
    required this.onBiometricsChanged,
    this.onProfileChanged,
    this.onPasswordChanged,
  });
  final ProfileSave? onProfileChanged;
  final PasswordSave? onPasswordChanged;
  final ApiClient api;
  final Map<String, dynamic> profile;
  final int? projectId;
  final List<ModuleLink> modules;
  final ValueChanged<ModuleLink> onModule;
  final ValueChanged<int?> onProject;
  final Future<void> Function() onLogout;
  final VoidCallback? onLock;
  final bool biometricsEnabled;
  final Future<void> Function(bool) onBiometricsChanged;

  @override
  State<BmDashboard> createState() => _BmDashboardState();
}

class _BmDashboardState extends State<BmDashboard> with WidgetsBindingObserver {
  int? employeeId;
  String employeeName = EmployeeDirectoryChoice.all.name;
  int _scopeGeneration = 0;
  bool _menuOpen = false, _employeePickerOpen = false;
  EmployeeSupervision get supervision =>
      EmployeeSupervision.fromProfile(widget.profile);
  bool get filtered => supervision.any && employeeId != null;
  int? get tasksEmployee => supervision.tasks ? employeeId : null;
  int? get crmEmployee => supervision.crm ? employeeId : null;
  int? get attendanceEmployee => supervision.attendance ? employeeId : null;
  bool get canScopeTasks => canTasks && (!filtered || supervision.tasks);
  bool get canScopeLeads => canLeads && (!filtered || supervision.crm);
  bool get canScopeAttendance => !filtered || supervision.attendance;
  String get taskLabel => supervision.tasks ? 'Project Tasks' : 'My Tasks';
  String get leadLabel => supervision.crm ? 'Project Leads' : 'My Leads';
  String get scopeKey =>
      '${widget.projectId}:$employeeId:${supervision.signature}:$_scopeGeneration';

  Future<void> chooseEmployee() async {
    final project = widget.projectId;
    if (project == null || !supervision.any || _employeePickerOpen) return;
    final generation = _scopeGeneration;
    _employeePickerOpen = true;
    EmployeeDirectoryChoice? choice;
    try {
      choice = await showModalBottomSheet<EmployeeDirectoryChoice>(
        context: context,
        isScrollControlled: true,
        backgroundColor: Colors.transparent,
        builder: (ctx) => FractionallySizedBox(
          heightFactor: .87,
          child: EmployeeDirectoryPicker(
            api: widget.api,
            projectId: project,
            selectedId: employeeId,
          ),
        ),
      );
    } finally {
      _employeePickerOpen = false;
    }
    if (!mounted ||
        choice == null ||
        project != widget.projectId ||
        generation != _scopeGeneration ||
        !supervision.any)
      return;
    if (employeeId == choice.id) return;
    setState(() {
      employeeId = choice!.id;
      employeeName = choice.name;
      _scopeGeneration++;
      if (tab == 1 && !canScopeTasks ||
          tab == 2 && !canScopeAttendance ||
          tab == 3 && !canScopeLeads)
        tab = 0;
    });
    reload();
  }

  Future<void> _openMenu() async {
    if (_menuOpen || !mounted) return;
    _menuOpen = true;
    final navigator = Navigator.of(context);
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final duration = EmployeeMotion.duration(
      context,
      const Duration(milliseconds: 480),
    );
    final route = RawDialogRoute<VoidCallback>(
      barrierDismissible: true,
      barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
      barrierColor: const Color(0x350D315E),
      transitionDuration: duration,
      pageBuilder: (dialog, animation, secondary) {
        return Align(
          alignment: rtl ? Alignment.centerRight : Alignment.centerLeft,
          child: SizedBox(
            width:
                MediaQuery.sizeOf(dialog).width.clamp(0, 420).toDouble() * .90,
            height: double.infinity,
            child: AnimatedBuilder(
              animation: animation,
              child: Material(
                type: MaterialType.transparency,
                child: EmployeeDrawerSwipe(
                  onDismiss: () => Navigator.pop(dialog),
                  child: _menuContent(dialog),
                ),
              ),
              builder: (_, child) => EmployeeCurvedDrawer(
                progress: EmployeeMotion.reduced(dialog)
                    ? 1
                    : Curves.easeInOutCubic.transform(animation.value),
                child: child!,
              ),
            ),
          ),
        );
      },
      transitionBuilder: (ctx, animation, secondary, child) =>
          EmployeeMotion.reduced(ctx)
          ? child
          : SlideTransition(
              position:
                  Tween<Offset>(
                    begin: Offset(rtl ? 1 : -1, 0),
                    end: Offset.zero,
                  ).animate(
                    CurvedAnimation(
                      parent: animation,
                      curve: Curves.easeOutCubic,
                      reverseCurve: Curves.easeInCubic,
                    ),
                  ),
              child: child,
            ),
    );
    VoidCallback? selected;
    try {
      selected = await navigator.push(route);
      await route.completed;
    } finally {
      _menuOpen = false;
    }
    if (mounted) {
      selected?.call();
      if (selected == null) _maybeOpenPush();
    }
  }

  Widget _menuContent(BuildContext dialog) {
    final user = objectOf(widget.profile['user']),
        name = user['name']?.toString() ?? 'Employee';
    void choose(VoidCallback action) => Navigator.pop(dialog, action);
    Widget tile(
      IconData icon,
      String label,
      VoidCallback action, {
      bool selected = false,
      Color? color,
    }) => ListTile(
      leading: Icon(icon, color: color),
      title: Text(label),
      selected: selected,
      selectedTileColor: Colors.transparent,
      selectedColor: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
      onTap: () => choose(action),
    );
    final entries = <Widget>[
      tile(
        Icons.home_outlined,
        'Dashboard',
        () => select(0),
        selected: tab == 0,
      ),
      if (canScopeTasks)
        tile(
          Icons.assignment_outlined,
          taskLabel,
          () => select(1),
          selected: tab == 1,
        ),
      if (canScopeAttendance)
        tile(
          Icons.access_time,
          'Attendance',
          () => select(2),
          selected: tab == 2,
        ),
      if (canScopeLeads)
        tile(
          Icons.people_outline,
          leadLabel,
          () => select(3),
          selected: tab == 3,
        ),
      tile(Icons.notifications_none, 'Notifications', notifications),
      for (final item in widget.modules.where((m) => m.route != 'crm/leads'))
        if (item.route != 'crm/summary' || !filtered || supervision.crm)
          tile(item.icon, item.title, () => _openModule(item)),
      const Divider(),
      tile(
        Icons.fact_check_outlined,
        'API Diagnostics',
        () => Navigator.push(
          context,
          BmSlideRoute<void>(
            page: ApiDiagnosticsScreen(
              api: widget.api,
              projectId: widget.projectId,
            ),
          ),
        ),
      ),
      tile(Icons.settings_outlined, 'Settings', settings),
      if (!loggingOut && widget.onLock != null)
        tile(Icons.lock_outline, 'Lock app', widget.onLock!),
      if (!loggingOut) tile(Icons.logout, 'Logout', logout, color: Colors.red),
    ];
    return Semantics(
      scopesRoute: true,
      explicitChildNodes: true,
      namesRoute: true,
      label: 'Navigation menu',
      child: Column(
        children: [
          Container(
            margin: const EdgeInsets.fromLTRB(8, 9, 8, 12),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 13),
            decoration: EmployeeGlass.surface(radius: 21, strong: true),
            child: Row(
              children: [
                EmployeeAvatar(api: widget.api, user: user, size: 42),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Tooltip(
                        message: name,
                        child: Text(
                          name,
                          key: const ValueKey('drawer-full-name'),
                          maxLines: 1,
                          softWrap: false,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: BmColors.navy,
                            fontWeight: FontWeight.w900,
                            fontSize: 16,
                          ),
                        ),
                      ),
                      const SizedBox(height: 4),
                      const Row(
                        children: [
                          BmLogo(size: 16),
                          SizedBox(width: 4),
                          Expanded(
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerLeft,
                              child: Text(
                                employeeBrand,
                                key: ValueKey('drawer-app-name'),
                                maxLines: 1,
                                softWrap: false,
                                style: TextStyle(
                                  color: BmColors.muted,
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(4, 0, 6, 8),
              children: entries.indexed
                  .map(
                    (entry) => EmployeeMenuEntrance(
                      index: entry.$1,
                      child:
                          entry.$2 is ListTile &&
                              (entry.$2 as ListTile).selected
                          ? EmployeeGlassLens(radius: 25, child: entry.$2)
                          : entry.$2,
                    ),
                  )
                  .toList(),
            ),
          ),
        ],
      ),
    );
  }

  void _openModule(ModuleLink module) {
    if (module.route == 'crm/leads') {
      select(3);
      return;
    }
    if (module.route == 'crm/summary' && widget.projectId != null) {
      Navigator.push(
        context,
        BmSlideRoute<void>(
          page: DataScreen(
            api: widget.api,
            title: module.title,
            path: module.route,
            projectId: widget.projectId,
            employeeId: crmEmployee,
          ),
        ),
      );
      return;
    }
    widget.onModule(module);
  }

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
      supervision.tasks ||
      permissions.contains('read employee task') ||
      isSuperadmin;
  bool get canLeads =>
      supervision.crm || widget.modules.any((m) => m.route == 'crm/leads');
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
    if (old.projectId != widget.projectId ||
        EmployeeSupervision.fromProfile(old.profile).signature !=
            supervision.signature ||
        objectOf(old.profile['user'])['id'] !=
            objectOf(widget.profile['user'])['id']) {
      tab = 0;
      employeeId = null;
      employeeName = EmployeeDirectoryChoice.all.name;
      _scopeGeneration++;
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
    if (!mounted ||
        !resumed ||
        pushNavigating ||
        _menuOpen ||
        _employeePickerOpen ||
        widget.projectId == null)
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
    final project = widget.projectId!;
    final q = employeeScopedQuery(project, supervision.any ? employeeId : null);
    summary = widget.api.call('GET', 'dashboard', query: q);
    today = canScopeAttendance
        ? widget.api.call(
            'GET',
            'attendance/staff/today',
            query: employeeScopedQuery(project, attendanceEmployee),
          )
        : null;
    upcoming = canScopeTasks
        ? widget.api.call(
            'GET',
            'tasks',
            query: {
              ...employeeScopedQuery(project, tasksEmployee),
              'status': 'due_today',
              'per_page': '3',
            },
          )
        : null;
    leads = canScopeLeads
        ? widget.api.call(
            'GET',
            'crm/leads',
            query: {
              ...employeeScopedQuery(project, crmEmployee),
              'follow_up_scope': 'due_today',
              'per_page': '3',
            },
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
        api: widget.api,
        onProfileChanged: widget.onProfileChanged,
        onPasswordChanged: widget.onPasswordChanged,
        onSignOut: logout,
        onLock: widget.onLock,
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
          'Sign out completely and stop notifications on this device?',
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
      _openMenu();
      return;
    }
    if (index == 1 && !canScopeTasks ||
        index == 2 && !canScopeAttendance ||
        index == 3 && !canScopeLeads)
      return;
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
            enabled:
                projects.length > 1 &&
                EmployeeSupervision.canSwitchProject(widget.profile),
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
                  if (projects.length > 1 &&
                      EmployeeSupervision.canSwitchProject(widget.profile))
                    const Icon(Icons.expand_more),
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
        Text(
          filtered
              ? 'Viewing authorized records for $employeeName. Your own account remains signed in.'
              : supervision.any
              ? 'Project overview · authorized modules show employee data; other modules remain your own.'
              : 'Here’s your workspace overview for today.',
        ),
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
                if (canScopeTasks)
                  Row(
                    children: [
                      stat(
                        supervision.any && !supervision.tasks
                            ? 'My pending tasks'
                            : 'Pending tasks',
                        tasks['pending'],
                        Icons.assignment_outlined,
                        BmColors.blue,
                        canScopeTasks ? () => select(1) : null,
                      ),
                      const SizedBox(width: 8),
                      stat(
                        supervision.any && !supervision.tasks
                            ? 'My in progress'
                            : 'In progress',
                        tasks['in_progress'],
                        Icons.timelapse,
                        BmColors.cyan,
                        canScopeTasks ? () => select(1) : null,
                      ),
                    ],
                  ),
                const SizedBox(height: 8),
                if (canScopeLeads)
                  Row(
                    children: [
                      stat(
                        supervision.crm ? 'Project leads' : 'My leads',
                        crm['total_leads'],
                        Icons.people_alt_outlined,
                        BmColors.teal,
                        canScopeLeads ? () => select(3) : null,
                      ),
                      const SizedBox(width: 8),
                      stat(
                        'Overdue follow-ups',
                        crm['overdue_followups'],
                        Icons.event_busy,
                        Colors.red.shade700,
                        canScopeLeads ? () => select(3) : null,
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
        if (canScopeAttendance)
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
                          if (data['status'] == 'project_summary')
                            Text(
                              'Recorded employees: ${data['recorded_employees'] ?? '—'} · Open: ${data['open_punches'] ?? '—'}',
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
        if (canScopeTasks) ...[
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
                              employeeId: tasksEmployee,
                              supervisory: supervision.tasks,
                            ),
                          ),
                        );
                        if (mounted) reload();
                      }, showAssignee: supervision.tasks),
                    ),
                ],
              );
            },
          ),
        ],
        if (canScopeLeads) ...[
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
                                  employeeId: crmEmployee,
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
          heading('Explore modules', () => _openMenu()),
          for (final item
              in widget.modules
                  .where(
                    (item) =>
                        !filtered ||
                        supervision.crm ||
                        !item.route.startsWith('crm/'),
                  )
                  .take(4))
            Padding(
              padding: const EdgeInsets.only(bottom: 7),
              child: BmSoftCard(
                padding: EdgeInsets.zero,
                child: ListTile(
                  leading: Icon(item.icon, color: BmColors.blue),
                  title: Text(item.title),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => _openModule(item),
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
        ? EmployeeTasks(
            api: widget.api,
            projectId: project,
            embedded: true,
            employeeId: tasksEmployee,
            supervisory: supervision.tasks,
          )
        : tab == 2
        ? EmployeeAttendance(
            api: widget.api,
            projectId: project,
            embedded: true,
            employeeId: attendanceEmployee,
            supervisory: supervision.attendance,
          )
        : CrmScreen(
            api: widget.api,
            projectId: project,
            permissions: crmPermissions,
            embedded: true,
            employeeId: crmEmployee,
            supervisory: supervision.crm,
          );
    return Scaffold(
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
          onPressed: () => _openMenu(),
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
            icon: EmployeeAvatar(api: widget.api, user: user, size: 32),
          ),
        ],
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
            enabled: canScopeTasks,
          ),
          EmployeeNavDestination(
            label: 'Leads',
            icon: Icons.people_outline,
            selectedIcon: Icons.people_rounded,
            enabled: canScopeLeads,
          ),
          EmployeeNavDestination(
            enabled: canScopeAttendance,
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
            if (supervision.any && project != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
                child: EmployeeGlassPanel(
                  radius: 18,
                  raised: true,
                  child: ListTile(
                    key: const ValueKey('employee-scope-picker'),
                    dense: true,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 12),
                    leading: const Icon(
                      Icons.groups_outlined,
                      color: BmColors.blue,
                    ),
                    title: Text(
                      employeeName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: BmColors.navy,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    subtitle: const Text(
                      'Employee scope · authorized modules only',
                      style: TextStyle(color: BmColors.muted, fontSize: 11),
                    ),
                    trailing: const Icon(
                      Icons.expand_more,
                      color: BmColors.blue,
                    ),
                    onTap: chooseEmployee,
                  ),
                ),
              ),

            if (loggingOut) const LinearProgressIndicator(),
            Expanded(
              child: AnimatedSwitcher(
                key: ValueKey(scopeKey),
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
                  key: ValueKey('$scopeKey:$tab'),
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
    this.onLock,
    this.projectName,
    this.api,
    this.onProfileChanged,
    this.onPasswordChanged,
  });
  final ApiClient? api;
  final ProfileSave? onProfileChanged;
  final PasswordSave? onPasswordChanged;
  final Map<String, dynamic> profile;
  final VoidCallback? onSignOut, onLock;
  final String? projectName;
  final bool enabled;
  final Future<void> Function(bool) onChanged;
  @override
  State<BmSettings> createState() => _BmSettingsState();
}

class _BmSettingsState extends State<BmSettings> {
  late bool enabled = widget.enabled;
  late Map<String, dynamic> user = widget.profile;
  bool busy = false;
  Future<void> editProfile() async {
    final api = widget.api, save = widget.onProfileChanged;
    if (api == null || save == null) return;
    final updated = await Navigator.push<Map<String, dynamic>>(
      context,
      BmSlideRoute(
        page: EmployeeProfileEditScreen(api: api, profile: user, onSave: save),
      ),
    );
    if (mounted && updated != null) setState(() => user = updated);
  }

  Future<void> changePassword() async {
    final change = widget.onPasswordChanged;
    if (change == null) return;
    await Navigator.push<bool>(
      context,
      BmSlideRoute(
        page: EmployeePasswordScreen(
          onSave: (current, password, confirmation) async {
            try {
              await change(current, password, confirmation);
            } finally {
              if (mounted) setState(() => enabled = false);
            }
          },
        ),
      ),
    );
  }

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
        if (user.isNotEmpty)
          BmSoftCard(
            child: Row(
              children: [
                EmployeeAvatar(api: widget.api, user: user, size: 56),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${user['name'] ?? 'Employee'}',
                        style: const TextStyle(
                          fontSize: 19,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      if (user['email'] != null)
                        Text(
                          '${user['email']}',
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
        if (widget.onProfileChanged != null) ...[
          const SizedBox(height: 10),
          BmSoftCard(
            padding: EdgeInsets.zero,
            child: ListTile(
              leading: const Icon(Icons.edit_outlined, color: BmColors.blue),
              title: const Text(
                'Edit my profile',
                style: TextStyle(fontWeight: FontWeight.w900),
              ),
              subtitle: const Text(
                'Update name, gender, phone and profile photo',
              ),
              trailing: const Icon(Icons.chevron_right),
              onTap: editProfile,
            ),
          ),
        ],
        if (widget.onPasswordChanged != null) ...[
          const SizedBox(height: 10),
          BmSoftCard(
            padding: EdgeInsets.zero,
            child: ListTile(
              leading: const Icon(
                Icons.lock_reset_outlined,
                color: BmColors.blue,
              ),
              title: const Text(
                'Change password',
                style: TextStyle(fontWeight: FontWeight.w900),
              ),
              subtitle: const Text('Verify current password before changing'),
              trailing: const Icon(Icons.chevron_right),
              onTap: changePassword,
            ),
          ),
        ],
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
              'Unlock after closing or locking the app. '
              'Notifications stay active until complete sign-out.',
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
        if (widget.onLock != null) ...[
          const SizedBox(height: 10),
          BmSoftCard(
            padding: EdgeInsets.zero,
            child: ListTile(
              leading: const Icon(Icons.lock_outline, color: BmColors.blue),
              title: const Text(
                'Lock app',
                style: TextStyle(fontWeight: FontWeight.w900),
              ),
              subtitle: const Text(
                'Require sign-in again, keep notifications active',
              ),
              onTap: widget.onLock,
            ),
          ),
        ],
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
