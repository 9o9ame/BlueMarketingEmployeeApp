import 'package:flutter/material.dart';

import 'employee_alerts.dart';
import 'employee_glass.dart';

Color employeePriorityColor(EmployeeAlertPriority p) => switch (p) {
  EmployeeAlertPriority.high => EmployeeGlass.red,
  EmployeeAlertPriority.medium => EmployeeGlass.amber,
  EmployeeAlertPriority.normal => EmployeeGlass.cobalt,
};

IconData employeeNotificationIcon(EmployeeAlertPriority p, {String? module}) {
  if (p == EmployeeAlertPriority.high) return Icons.warning_amber_rounded;
  if (module == 'tasks') return Icons.assignment_outlined;
  if (module == 'crm') return Icons.calendar_month_outlined;
  if (module == 'attendance') return Icons.fingerprint;
  return Icons.notifications_outlined;
}

class EmployeeNotificationPanel extends StatelessWidget {
  const EmployeeNotificationPanel({
    super.key,
    required this.priority,
    required this.title,
    required this.message,
    this.timestamp,
    this.module,
    this.unread = false,
    this.onTap,
    this.onDismiss,
    this.trailing,
    this.compact = false,
  });
  final EmployeeAlertPriority priority;
  final String title, message;
  final String? timestamp, module;
  final bool unread, compact;
  final VoidCallback? onTap, onDismiss;
  final Widget? trailing;
  @override
  Widget build(BuildContext context) {
    final accent = employeePriorityColor(priority);
    return EmployeeGlassPanel(
      tint: Color.lerp(EmployeeGlass.ice, accent, .07)!,
      radius: compact ? 18 : 23,
      raised: true,
      blur: compact,
      child: InkWell(
        borderRadius: BorderRadius.circular(21),
        onTap: onTap,
        child: Padding(
          padding: EdgeInsets.all(compact ? 9 : 12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: compact ? 38 : 52,
                height: compact ? 38 : 55,
                child: EmployeeGlassPanel(
                  radius: 15,
                  tint: Color.lerp(EmployeeGlass.pearl, accent, .22)!,
                  raised: true,
                  child: Icon(
                    employeeNotificationIcon(priority, module: module),
                    color: accent,
                    size: compact ? 22 : 28,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            '${priority.label.toUpperCase()} PRIORITY',
                            style: TextStyle(
                              fontWeight: FontWeight.w900,
                              fontSize: 10,
                              color: accent,
                              letterSpacing: .3,
                            ),
                          ),
                        ),
                        if (unread) ...[
                          const SizedBox(width: 6),
                          const Icon(
                            Icons.circle,
                            color: EmployeeGlass.cobalt,
                            size: 8,
                            semanticLabel: 'Unread',
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      title.isEmpty ? 'Notification' : title,
                      maxLines: compact ? 2 : 3,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: EmployeeGlass.ink,
                        fontSize: 15,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    if (message.isNotEmpty)
                      Text(
                        message,
                        maxLines: compact ? 2 : 4,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: EmployeeGlass.muted,
                          fontSize: 12,
                        ),
                      ),
                    if (!compact && timestamp != null) ...[
                      const SizedBox(height: 5),
                      Text(
                        timestamp!,
                        style: const TextStyle(
                          color: EmployeeGlass.muted,
                          fontSize: 11,
                        ),
                      ),
                    ],
                    if (onTap != null)
                      TextButton(
                        style: TextButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 9),
                          minimumSize: const Size(50, 44),
                          tapTargetSize: MaterialTapTargetSize.padded,
                        ),
                        onPressed: onTap,
                        child: Text(
                          compact
                              ? 'View'
                              : module == 'tasks'
                              ? 'View task'
                              : module == 'crm'
                              ? 'View lead'
                              : 'Open',
                          style: const TextStyle(fontWeight: FontWeight.w900),
                        ),
                      ),
                  ],
                ),
              ),
              if (trailing != null) trailing!,
              if (onDismiss != null)
                IconButton(
                  tooltip: 'Dismiss banner',
                  onPressed: onDismiss,
                  icon: const Icon(
                    Icons.close,
                    color: EmployeeGlass.ink,
                    size: 19,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
