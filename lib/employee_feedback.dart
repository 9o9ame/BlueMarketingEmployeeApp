import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter/foundation.dart';

import 'employee_motion.dart';
import 'employee_glass.dart';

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
          margin: const EdgeInsets.fromLTRB(12, 8, 12, 10),
          backgroundColor: Colors.transparent,
          elevation: 0,
          padding: EdgeInsets.zero,
          content: EmployeeGlassLens(
            radius: 20,
            gradient: LinearGradient(
              colors: error
                  ? const [Color(0xFFAC2436), Color(0xFF88182D)]
                  : const [Color(0xFF00765F), Color(0xFF005B48)],
            ),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(13, 7, 5, 7),
              child: Row(
                children: [
                  Icon(
                    error ? Icons.error_outline : Icons.check_circle_rounded,
                    color: Colors.white,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      message,
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Dismiss message',
                    onPressed: () =>
                        ScaffoldMessenger.maybeOf(context)
                            ?.hideCurrentSnackBar(),
                    icon: const Icon(
                      Icons.close,
                      color: Colors.white,
                      size: 20,
                    ),
                  ),
                ],
              ),
            ),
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
        EmployeeGlass.cobalt,
        confirm: true,
      ) ??
      false;
  static Future<void> failure(BuildContext context, Object error) async {
    if (!context.mounted) return;
    try {
      await HapticFeedback.mediumImpact();
      if (defaultTargetPlatform == TargetPlatform.android) {
        final played = await const MethodChannel('smart_erp/employee_feedback')
            .invokeMethod<bool>('playError');
        if (played != true) await SystemSound.play(SystemSoundType.alert);
      } else {
        await SystemSound.play(SystemSoundType.alert);
      }
    } catch (_) {}
    if (!context.mounted) return;
    toast(context, error.toString(), error: true);
    await _dialog(
      context,
      'Please check',
      error.toString(),
      Icons.error_outline,
      EmployeeGlass.red,
    );
  }

  static void success(BuildContext context, String message) {
    HapticFeedback.lightImpact();
    toast(context, message);
  }

  static Future<void> completion(BuildContext context, String message) async {
    if (!context.mounted) return;
    success(context, message);
    await _dialog(
      context,
      'Task completed',
      message,
      Icons.check_circle_rounded,
      EmployeeGlass.green,
    );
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
    pageBuilder: (ctx, _, __) => Dialog(
      elevation: 0,
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 22, vertical: 22),
      child: EmployeeGlassPanel(
        radius: 30,
        blur: true,
        raised: true,
        tint: Color.lerp(EmployeeGlass.ice, color, .10)!,
        padding: const EdgeInsets.all(21),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: 79,
                height: 79,
                child: EmployeeGlassLens(
                  radius: 40,
                  gradient: RadialGradient(
                    center: const Alignment(-.55, -.5),
                    colors: [
                      Color.lerp(color, Colors.white, .38)!,
                      color,
                      Color.lerp(color, EmployeeGlass.ink, .32)!,
                    ],
                  ),
                  child: Icon(icon, size: 45, color: Colors.white),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                title,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 23,
                  fontWeight: FontWeight.w900,
                  color: EmployeeGlass.ink,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                message,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 15, color: EmployeeGlass.ink),
              ),
              const SizedBox(height: 20),
              Row(
                children: [
                  if (confirm) ...[
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => Navigator.pop(ctx, false),
                        child: const Text('Cancel'),
                      ),
                    ),
                    const SizedBox(width: 8),
                  ],
                  Expanded(
                    child: EmployeeGlassLens(
                      radius: 22,
                      gradient: LinearGradient(
                        colors: [
                          color,
                          Color.lerp(color, EmployeeGlass.ink, .20)!,
                        ],
                      ),
                      child: TextButton(
                        style: TextButton.styleFrom(
                          foregroundColor: Colors.white,
                          minimumSize: const Size(0, 48),
                        ),
                        onPressed: () => Navigator.pop(ctx, true),
                        child: Text(
                          confirm ? 'Confirm' : 'OK',
                          style: const TextStyle(fontWeight: FontWeight.w900),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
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
