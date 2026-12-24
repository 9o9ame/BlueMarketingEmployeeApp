import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'employee_glass.dart';

/// Local-only receipt metadata. Stamp every task response at the HTTP
/// boundary, not when a lazy list tile first becomes visible. Never sent to
/// the server; server timestamps remain authoritative. Monotonic elapsed is
/// shared across list, detail and dashboard snapshots.
abstract final class EmployeeTaskReceipt {
  static final Stopwatch _clock = Stopwatch()..start();
  static const _tickKey = '_local_task_receipt_us';
  static const _wallKey = '_local_task_receipt_wall';
  static void stamp(Map<String, dynamic> response) {
    final tick = _clock.elapsedMicroseconds,
        wall = DateTime.now().toUtc().toIso8601String();
    void apply(dynamic row) {
      if (row is Map && row['id'] != null) {
        row[_tickKey] = tick;
        row[_wallKey] = wall;
      }
    }

    final data = response['data'];
    if (data is List) {
      for (final row in data) {
        apply(row);
      }
    } else {
      apply(data);
    }
  }

  static Duration? age(Map<String, dynamic> row) {
    final received = row[_tickKey];
    if (received is! int || received < 0) return null;
    return Duration(
      microseconds: math.max(0, _clock.elapsedMicroseconds - received),
    );
  }

  static DateTime? wall(Map<String, dynamic> row) =>
      DateTime.tryParse(row[_wallKey]?.toString() ?? '')?.toUtc();
}

/// Snapshot from the API. Server time plus monotonic elapsed time means
/// clock changes, Android locale/time-zone and background/resume don't reset
/// or change the duration. Date-only legacy due dates mean next midnight PKT.
class EmployeeTaskTiming {
  EmployeeTaskTiming(Map<String, dynamic> row, {DateTime? localNow})
    : serverNow =
          _instant(row['server_now']) ??
          EmployeeTaskReceipt.wall(row) ??
          (localNow ?? DateTime.now()).toUtc(),
      deadline =
          _instant(row['deadline_at']) ?? _legacyDeadline(row['due_date']),
      terminal = _terminal(row['status']) || _terminal(row['display_status']),
      started = _instant(row['timer_started_at']),
      tracked = math.max(0, _int(row['tracked_seconds']) ?? 0),
      elapsedSnapshot = _int(row['elapsed_seconds']);

  final DateTime serverNow;
  final DateTime? deadline, started;
  final bool terminal;
  final int tracked;
  final int? elapsedSnapshot;
  bool get running => !terminal && started != null;

  static DateTime? _instant(dynamic value) {
    // Accept only explicitly offset timestamps from server. Local date/time
    // strings would depend on phone timezone and are not trustworthy.
    final raw = value?.toString() ?? '';
    if (!RegExp(r'(Z|[+-]\d{2}:?\d{2})$', caseSensitive: false).hasMatch(raw))
      return null;
    return DateTime.tryParse(raw)?.toUtc();
  }

  static DateTime? _legacyDeadline(dynamic value) {
    final raw = value?.toString() ?? '';
    final m = RegExp(r'^(\d{4})-(\d{2})-(\d{2})(?:$|T)').firstMatch(raw);
    if (m == null) return null;
    final year = int.parse(m[1]!),
        month = int.parse(m[2]!),
        day = int.parse(m[3]!);
    final date = DateTime.utc(year, month, day);
    if (date.year != year || date.month != month || date.day != day)
      return null;
    return date.add(const Duration(days: 1, hours: -5));
  }

  static int? _int(dynamic v) =>
      v is int ? v : int.tryParse(v?.toString() ?? '');
  static bool _terminal(dynamic v) => const {
    'completed',
    'complete',
    'cancelled',
    'canceled',
    'done',
  }.contains(v?.toString().toLowerCase());
  static String fingerprint(Map<String, dynamic> row) => [
    row['id'],
    row['status'],
    row['display_status'],
    row['timer_started_at'],
    row['tracked_seconds'],
    row['elapsed_seconds'],
    row['deadline_at'],
    row['due_date'],
    row['server_now'],
    row[EmployeeTaskReceipt._tickKey],
  ].join('|');

  int elapsed(Duration since) {
    final base = running
        ? math.max(
            0,
            elapsedSnapshot ??
                (tracked +
                    math.max(0, serverNow.difference(started!).inSeconds)),
          )
        : tracked; // terminal/pause ignores stale running elapsed and start
    return base + (running ? math.max(0, since.inSeconds) : 0);
  }

  Duration? remaining(Duration since) {
    if (terminal || deadline == null) return null;
    return deadline!.difference(serverNow.add(since));
  }

  bool overdue(Duration since) {
    final left = remaining(since);
    return left != null && left <= Duration.zero;
  }

  bool showDeadline(Duration since) {
    final left = remaining(since);
    return left != null && left <= const Duration(hours: 24);
  }

  static String format(int seconds) {
    seconds = math.max(0, seconds);
    return [
      seconds ~/ 3600,
      seconds ~/ 60 % 60,
      seconds % 60,
    ].map((n) => n.toString().padLeft(2, '0')).join(':');
  }

  String remainingText(Duration since) {
    final left = remaining(since);
    if (left == null) return '';
    // Ceil positive fractions of a second; only zero truly means due.
    return format((left.inMilliseconds / 1000).ceil());
  }
}

/// Exactly one shared clock per isolate. Every visible UI subscribes to the
/// same one-second pulse; no network requests, and it goes idle when the last
/// widget unmounts. Each snapshot has its own monotonic anchor.
class _TaskPulse {
  static final _TaskPulse instance = _TaskPulse();
  final Set<VoidCallback> _listeners = {};
  Timer? _timer;
  void listen(VoidCallback cb) {
    _listeners.add(cb);
    _timer ??= Timer.periodic(const Duration(seconds: 1), (_) {
      for (final c in List<VoidCallback>.from(_listeners)) {
        c();
      }
    });
  }

  void remove(VoidCallback cb) {
    _listeners.remove(cb);
    if (_listeners.isEmpty) {
      _timer?.cancel();
      _timer = null;
    }
  }
}

class EmployeeTaskCounters extends StatefulWidget {
  const EmployeeTaskCounters({
    super.key,
    required this.row,
    this.large = false,
    this.elapsedSince,
  });
  final Map<String, dynamic> row;
  final bool large;

  /// Injectable only for deterministic widget tests.
  final Duration Function()? elapsedSince;
  @override
  State<EmployeeTaskCounters> createState() => _EmployeeTaskCountersState();
}

class _EmployeeTaskCountersState extends State<EmployeeTaskCounters>
    with WidgetsBindingObserver {
  late EmployeeTaskTiming _snapshot;
  late String _fingerprint;
  final Stopwatch _watch = Stopwatch();
  bool _subscribed = false;

  void _anchor() {
    _snapshot = EmployeeTaskTiming(widget.row);
    _fingerprint = EmployeeTaskTiming.fingerprint(widget.row);
    _watch
      ..reset()
      ..start();
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _anchor();
    _subscribe();
  }

  void _subscribe() {
    final wants =
        _snapshot.running ||
        (!_snapshot.terminal && _snapshot.deadline != null);
    if (wants && !_subscribed) {
      _TaskPulse.instance.listen(_tick);
      _subscribed = true;
    } else if (!wants && _subscribed) {
      _TaskPulse.instance.remove(_tick);
      _subscribed = false;
    }
  }

  @override
  void didUpdateWidget(covariant EmployeeTaskCounters oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_fingerprint != EmployeeTaskTiming.fingerprint(widget.row)) {
      _anchor();
      _subscribe();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _subscribe();
      _tick();
    } else if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      if (_subscribed) {
        _TaskPulse.instance.remove(_tick);
        _subscribed = false;
      }
    }
  }

  void _tick() {
    if (mounted && TickerMode.valuesOf(context).enabled) setState(() {});
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _TaskPulse.instance.remove(_tick);
    _watch.stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final since =
        widget.elapsedSince?.call() ??
        EmployeeTaskReceipt.age(widget.row) ??
        _watch.elapsed;
    final running = _snapshot.running,
        close = _snapshot.showDeadline(since),
        overdue = _snapshot.overdue(since);
    final showElapsed = widget.large || running || _snapshot.elapsed(since) > 0;
    if (!showElapsed && !close) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (showElapsed)
          _clock(
            running ? 'Running timer' : 'Tracked time',
            EmployeeTaskTiming.format(_snapshot.elapsed(since)),
            running ? Icons.timer_outlined : Icons.history_toggle_off,
            running ? EmployeeGlass.darkCyan : EmployeeGlass.muted,
          ),
        if (showElapsed && close) const SizedBox(height: 6),
        if (close)
          _clock(
            overdue ? 'Deadline passed · Overdue' : 'Deadline remaining',
            overdue ? '00:00:00' : _snapshot.remainingText(since),
            overdue ? Icons.event_busy : Icons.hourglass_bottom,
            overdue ? EmployeeGlass.red : EmployeeGlass.amber,
          ),
      ],
    );
  }

  Widget _clock(String label, String value, IconData icon, Color accent) =>
      EmployeeGlassPanel(
        tint: Color.lerp(EmployeeGlass.ice, accent, widget.large ? .16 : .10)!,
        radius: widget.large ? 23 : 12,
        raised: widget.large,
        padding: EdgeInsets.symmetric(
          horizontal: widget.large ? 14 : 8,
          vertical: widget.large ? 13 : 5,
        ),
        child: Row(
          children: [
            if (widget.large)
              SizedBox(
                width: 52,
                height: 52,
                child: EmployeeGlassPanel(
                  radius: 26,
                  tint: Color.lerp(EmployeeGlass.ice, accent, .25)!,
                  child: Icon(
                    icon,
                    color: EmployeeGlass.readableAccent(accent),
                    size: 28,
                  ),
                ),
              )
            else
              Icon(icon, color: EmployeeGlass.readableAccent(accent), size: 16),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: TextStyle(
                      fontSize: widget.large ? 13 : 10,
                      fontWeight: FontWeight.w800,
                      color: EmployeeGlass.readableAccent(accent),
                    ),
                  ),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      value,
                      style: TextStyle(
                        fontSize: widget.large ? 34 : 15,
                        fontWeight: FontWeight.w900,
                        color: EmployeeGlass.ink,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
}
