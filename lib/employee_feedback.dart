import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter/foundation.dart';

import 'employee_motion.dart';

const employeeBrand = 'Smart Developer ERP';

class EmployeeFeedback {
  static void toast(
    BuildContext context,
    String message, {
    bool error = false,
  }) {
    if (!context.mounted) return;
    ScaffoldMessenger.maybeOf(context)
      ?..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          backgroundColor: error
              ? const Color(0xFFD92737)
              : const Color(0xFF008A6D),
          content: Row(
            children: [
              Icon(
                error ? Icons.error_outline : Icons.check_circle_outline,
                color: Colors.white,
              ),
              const SizedBox(width: 10),
              Expanded(child: Text(message)),
            ],
          ),
        ),
      );
  }

  static Future<bool> confirm(BuildContext context, String message) async =>
      await _dialog(
        context,
        'Please confirm',
        message,
        Icons.help_outline,
        const Color(0xFF1259F4),
        confirm: true,
      ) ??
      false;
  static Future<void> failure(BuildContext context, Object error) async {
    if (!context.mounted) return;
    try {
      await HapticFeedback.mediumImpact();
      await SystemSound.play(
        defaultTargetPlatform == TargetPlatform.android
            ? SystemSoundType.click
            : SystemSoundType.alert,
      );
    } catch (_) {}
    if (!context.mounted) return;
    toast(context, error.toString(), error: true);
    await _dialog(
      context,
      'Please check',
      error.toString(),
      Icons.error_outline,
      const Color(0xFFD92737),
    );
  }

  static void success(BuildContext context, String message) {
    HapticFeedback.lightImpact();
    toast(context, message);
  }

  static Future<bool?> _dialog(
    BuildContext context,
    String title,
    String message,
    IconData icon,
    Color color, {
    bool confirm = false,
  }) => showGeneralDialog<bool>(
    context: context,
    barrierDismissible: false,
    barrierLabel: title,
    barrierColor: Colors.black54,
    transitionDuration: EmployeeMotion.duration(
      context,
      const Duration(milliseconds: 280),
    ),
    transitionBuilder: (ctx, a, _, child) => EmployeeMotion.reduced(ctx)
        ? child
        : FadeTransition(
            opacity: a,
            child: ScaleTransition(
              scale: Tween<double>(
                begin: .86,
                end: 1,
              ).animate(CurvedAnimation(parent: a, curve: Curves.easeOutCubic)),
              child: child,
            ),
          ),
    pageBuilder: (ctx, _, __) => AlertDialog(
      icon: Icon(icon, size: 52, color: color),
      title: Text(title),
      content: Text(message, textAlign: TextAlign.center),
      actions: [
        if (confirm)
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: color),
          onPressed: () => Navigator.pop(ctx, true),
          child: Text(confirm ? 'Confirm' : 'OK'),
        ),
      ],
    ),
  );
}

class ValidationShake extends StatefulWidget {
  const ValidationShake({
    super.key,
    required this.attempt,
    required this.child,
  });
  final int attempt;
  final Widget child;
  @override
  State<ValidationShake> createState() => _ValidationShakeState();
}

class _ValidationShakeState extends State<ValidationShake>
    with SingleTickerProviderStateMixin {
  late final controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 420),
  );
  @override
  void didUpdateWidget(covariant ValidationShake old) {
    super.didUpdateWidget(old);
    if (old.attempt != widget.attempt &&
        !MediaQuery.of(context).disableAnimations)
      controller.forward(from: 0);
  }

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: controller,
    child: widget.child,
    builder: (_, child) => Transform.translate(
      offset: Offset(
        math.sin(controller.value * 6 * math.pi) * (1 - controller.value) * 8,
        0,
      ),
      child: child,
    ),
  );
}

String friendlyStatus(dynamic raw) => (raw?.toString() ?? '—')
    .split('_')
    .where((s) => s.isNotEmpty)
    .map((s) => s[0].toUpperCase() + s.substring(1))
    .join(' ');
String displayDate(dynamic raw) {
  if (raw == null || raw.toString().isEmpty) return '—';
  final text = raw.toString(), date = DateTime.tryParse(raw.toString());
  if (date == null) return text;
  final d = date.isUtc ? date.add(const Duration(hours: 5)) : date;
  return '${d.day.toString().padLeft(2, '0')} ${const ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'][d.month - 1]} ${d.year}'
      '${text.length <= 10 ? '' : ', ${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}'}';
}
