import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

/// Liquid Glass 2027 visual tokens. Text and glyphs remain high-contrast on
/// the lightest AND deepest ice-blue surfaces; colour never carries meaning alone.
abstract final class EmployeeGlass {
  static const ink = Color(0xFF091D43);
  static const muted = Color(0xFF334E71);
  static const cobalt = Color(0xFF0643BE);
  static const ice = Color(0xFFDCEBFA);
  static const pearl = Color(0xFFF7FCFF);
  static const red = Color(0xFF9D192F);
  static const amber = Color(0xFF805000);
  static const green = Color(0xFF006B59);
  static const darkCyan = Color(0xFF005F86);
  static const positive = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFF0867CB), Color(0xFF0643BE), Color(0xFF07348A)],
  );
  static const sapphire = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [Color(0xFF0562BA), Color(0xFF063BAE), Color(0xFF084FA9)],
  );

  static List<BoxShadow> shadows({
    Color accent = cobalt,
    bool strong = false,
  }) => [
    BoxShadow(
      color: accent.withValues(alpha: strong ? .22 : .12),
      blurRadius: strong ? 23 : 12,
      offset: Offset(0, strong ? 9 : 5),
    ),
    const BoxShadow(
      color: Color(0xDFFFFFFF),
      blurRadius: 2,
      offset: Offset(-1, -1),
    ),
  ];

  static BoxDecoration surface({
    double radius = 20,
    Color tint = ice,
    bool strong = false,
  }) => BoxDecoration(
    borderRadius: BorderRadius.circular(radius),
    gradient: LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [
        const Color(0xE8FFFFFF),
        tint.withValues(alpha: .67),
        const Color(0xB9EEF7FF),
      ],
      stops: const [0, .56, 1],
    ),
    border: Border.all(color: const Color(0xF4FFFFFF), width: 1.4),
    boxShadow: shadows(strong: strong),
  );

  static Color readableAccent(Color accent, {double minimum = 4.5}) {
    // All accents are used on light surfaces. Darken arbitrary legacy
    // component colours until readable even over the deepest glass tint.
    var color = accent.withValues(alpha: 1);
    const floor = Color(0xFFD4E5F5);
    for (var i = 0; i < 16 && contrast(color, floor) < minimum; i++) {
      color = Color.lerp(color, ink, .17)!;
    }
    return color;
  }

  static double contrast(Color one, Color two) {
    final a = one.computeLuminance(), b = two.computeLuminance();
    return (math.max(a, b) + .05) / (math.min(a, b) + .05);
  }
}

/// Static ice/aurora backdrop. RepaintBoundary means it never redraws with
/// one-second counters. All decorative caustics are behind readable surfaces.
class EmployeeGlassBackdrop extends StatelessWidget {
  const EmployeeGlassBackdrop({super.key});
  @override
  Widget build(BuildContext context) => const RepaintBoundary(
    child: CustomPaint(painter: _IcePainter(), size: Size.infinite),
  );
}

class _IcePainter extends CustomPainter {
  const _IcePainter();
  @override
  void paint(Canvas canvas, Size size) {
    final r = Offset.zero & size;
    canvas.drawRect(
      r,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color(0xFFF2F8FE),
            Color(0xFFD8E8F9),
            Color(0xFFD3E7F9),
            Color(0xFFEAF5FF),
          ],
          stops: [0, .38, .78, 1],
        ).createShader(r),
    );
    final w = size.width, h = size.height;
    void orb(Offset center, double radius, Color color) {
      canvas.drawCircle(
        center,
        radius,
        Paint()
          ..shader = RadialGradient(
            colors: [color.withValues(alpha: .6), color.withValues(alpha: 0)],
          ).createShader(Rect.fromCircle(center: center, radius: radius)),
      );
    }

    orb(Offset(w * .99, h * .22), w * .65, const Color(0xFF8EC9E9));
    orb(Offset(w * .06, h * .72), w * .48, const Color(0xFF9DDBDE));
    orb(Offset(w * .93, h * .95), w * .67, const Color(0xFF8FB7ED));
    void wave(double y, double bend, Color tone) {
      final path = Path()
        ..moveTo(-w * .12, h * y)
        ..cubicTo(
          w * .33,
          h * (y + bend),
          w * .57,
          h * (y - bend),
          w * 1.12,
          h * (y + .035),
        );
      final fill = Path.from(path)
        ..lineTo(w * 1.12, h * (y + .12))
        ..cubicTo(
          w * .58,
          h * (y - bend + .09),
          w * .31,
          h * (y + bend + .09),
          -w * .12,
          h * (y + .09),
        )
        ..close();
      canvas.drawPath(
        fill,
        Paint()
          ..shader = LinearGradient(
            colors: [
              Colors.white.withValues(alpha: .18),
              tone.withValues(alpha: .27),
              Colors.white.withValues(alpha: .02),
            ],
          ).createShader(r),
      );
      canvas.drawPath(
        path,
        Paint()
          ..color = const Color(0x9AFFFFFF)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6,
      );
      canvas.drawPath(
        path.shift(const Offset(0, 3)),
        Paint()
          ..color = tone.withValues(alpha: .22)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
      );
    }

    wave(.16, .11, const Color(0xFF61BBEC));
    wave(.80, -.12, const Color(0xFF6DBDDC));
    wave(.92, .09, const Color(0xFF87B1ED));
  }

  @override
  bool shouldRepaint(_IcePainter oldDelegate) => false;
}

/// Frosted surface with double optical rim, inset highlight and layered depth.
/// Blur only floating controls (not every list tile) for efficient rendering.
class EmployeeGlassPanel extends StatelessWidget {
  const EmployeeGlassPanel({
    super.key,
    required this.child,
    this.padding = EdgeInsets.zero,
    this.radius = 20,
    this.tint = EmployeeGlass.ice,
    this.blur = false,
    this.raised = false,
  });
  final Widget child;
  final EdgeInsetsGeometry padding;
  final double radius;
  final Color tint;
  final bool blur, raised;
  @override
  Widget build(BuildContext context) {
    final corners = BorderRadius.circular(radius);
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: corners,
        boxShadow: EmployeeGlass.shadows(strong: raised),
      ),
      child: ClipRRect(
        borderRadius: corners,
        child: Stack(
          fit: StackFit.passthrough,
          children: [
            if (blur)
              Positioned.fill(
                child: BackdropFilter(
                  filter: ui.ImageFilter.blur(sigmaX: 14, sigmaY: 14),
                  child: const SizedBox.expand(),
                ),
              ),
            DecoratedBox(
              decoration: EmployeeGlass.surface(
                radius: radius,
                tint: tint,
                strong: raised,
              ).copyWith(boxShadow: const []),
              child: Material(
                type: MaterialType.transparency,
                child: Padding(padding: padding, child: child),
              ),
            ),
            Positioned.fill(
              child: IgnorePointer(
                child: Padding(
                  padding: const EdgeInsets.all(2.5),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(
                        math.max(1, radius - 2.5),
                      ),
                      border: Border.all(
                        color: const Color(0x6F85B1D6),
                        width: .8,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Raised cobalt lens used by active tabs, primary actions and selected menu.
class EmployeeGlassLens extends StatelessWidget {
  const EmployeeGlassLens({
    super.key,
    required this.child,
    this.radius = 26,
    this.gradient = EmployeeGlass.sapphire,
  });
  final Widget child;
  final double radius;
  final Gradient gradient;
  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(radius),
      gradient: gradient,
      border: Border.all(color: const Color(0xFFBDEBFF), width: 1.8),
      boxShadow: const [
        BoxShadow(
          color: Color(0x66004CC3),
          blurRadius: 13,
          offset: Offset(0, 5),
        ),
        BoxShadow(color: Color(0x997ADFFF), blurRadius: 7, spreadRadius: 1),
      ],
    ),
    child: Stack(
      fit: StackFit.passthrough,
      children: [
        Positioned.fill(
          child: IgnorePointer(
            child: Padding(
              padding: const EdgeInsets.all(2.5),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(
                    math.max(1, radius - 2.5),
                  ),
                  border: Border.all(color: const Color(0xA5D9F8FF), width: 1),
                ),
              ),
            ),
          ),
        ),
        child,
      ],
    ),
  );
}

/// Sculpted asymmetric S-edge, animated with the navigator-owned drawer route.
class EmployeeCurvedDrawer extends StatelessWidget {
  const EmployeeCurvedDrawer({
    super.key,
    required this.child,
    this.progress = 1,
  });
  final Widget child;
  final double progress;
  @override
  Widget build(BuildContext context) {
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final clip = _DrawerCurve(rtl, progress.clamp(0.0, 1.0));
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: PhysicalShape(
        clipper: clip,
        elevation: 12,
        shadowColor: const Color(0x66335386),
        color: Colors.transparent,
        clipBehavior: Clip.antiAlias,
        child: ClipPath(
          clipper: clip,
          child: BackdropFilter(
            filter: ui.ImageFilter.blur(sigmaX: 17, sigmaY: 17),
            child: CustomPaint(
              foregroundPainter: _DrawerRim(clip),
              child: DecoratedBox(
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      Color(0xCCFFFFFF),
                      Color(0xADD7E8FA),
                      Color(0xC9F0F8FF),
                    ],
                  ),
                ),
                child: SafeArea(
                  child: Padding(
                    padding: EdgeInsetsDirectional.fromSTEB(8, 6, 56, 6),
                    child: child,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _DrawerCurve extends CustomClipper<Path> {
  const _DrawerCurve(this.rtl, this.progress);
  final bool rtl;
  final double progress;
  @override
  Path getClip(Size s) {
    final w = s.width, h = s.height;
    double edge(double fraction) => w * (1 - (1 - fraction) * progress);
    final path = Path()
      ..moveTo(0, 0)
      ..lineTo(edge(.76), 0)
      ..cubicTo(edge(.94), 0, w, h * .065, edge(.96), h * .17)
      ..cubicTo(edge(.93), h * .30, edge(.79), h * .33, edge(.84), h * .46)
      ..cubicTo(edge(.89), h * .60, edge(.99), h * .66, edge(.98), h * .79)
      ..cubicTo(edge(.97), h * .92, edge(.89), h, edge(.72), h)
      ..lineTo(0, h)
      ..close();
    if (!rtl) return path;
    return path.transform(
      (Matrix4.identity()
            ..translateByDouble(w, 0, 0, 1)
            ..scaleByDouble(-1, 1, 1, 1))
          .storage,
    );
  }

  @override
  bool shouldReclip(_DrawerCurve oldClipper) =>
      oldClipper.rtl != rtl || oldClipper.progress != progress;
}

class _DrawerRim extends CustomPainter {
  const _DrawerRim(this.curve);
  final _DrawerCurve curve;
  @override
  void paint(Canvas canvas, Size s) {
    final path = curve.getClip(s);
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 7
        ..shader = const LinearGradient(
          colors: [
            Color(0xFF89B1D8),
            Colors.white,
            Color(0xAB75D5F6),
            Colors.white,
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ).createShader(Offset.zero & s),
    );
    canvas.drawPath(
      path.shift(Offset(curve.rtl ? 3 : -3, 0)),
      Paint()
        ..color = const Color(0xA8FFFFFF)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.4,
    );
  }

  @override
  bool shouldRepaint(_DrawerRim oldDelegate) =>
      oldDelegate.curve.rtl != curve.rtl ||
      oldDelegate.curve.progress != curve.progress;
}

/// Closing swipe is an explicit navigation action on the clipped glass pane;
/// system back and modal barrier remain owned by Navigator's dialog route.
class EmployeeDrawerSwipe extends StatefulWidget {
  const EmployeeDrawerSwipe({
    super.key,
    required this.child,
    required this.onDismiss,
  });
  final Widget child;
  final VoidCallback onDismiss;
  @override
  State<EmployeeDrawerSwipe> createState() => _EmployeeDrawerSwipeState();
}

class _EmployeeDrawerSwipeState extends State<EmployeeDrawerSwipe> {
  double dx = 0;
  @override
  Widget build(BuildContext context) {
    final sign = Directionality.of(context) == TextDirection.rtl ? 1 : -1;
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onHorizontalDragStart: (_) => dx = 0,
      onHorizontalDragUpdate: (d) => dx += d.delta.dx,
      onHorizontalDragEnd: (d) {
        if (dx * sign > 52 || (d.primaryVelocity ?? 0) * sign > 380)
          widget.onDismiss();
        dx = 0;
      },
      onHorizontalDragCancel: () => dx = 0,
      child: widget.child,
    );
  }
}
