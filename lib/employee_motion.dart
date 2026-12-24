import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'employee_glass.dart';

/// Shared motion tokens. Disable non-essential animation when the operating
/// system requests reduced motion; transitions never gate authentication.
class EmployeeMotion {
  static const navigation = Duration(milliseconds: 360);
  static const page = Duration(milliseconds: 300);
  static const reversePage = Duration(milliseconds: 230);
  static const press = Duration(milliseconds: 115);
  static const curve = Curves.easeOutCubic;

  static bool reduced(BuildContext context) =>
      MediaQuery.maybeOf(context)?.disableAnimations ?? false;

  static Duration duration(BuildContext context, Duration value) =>
      reduced(context) ? Duration.zero : value;

  static Widget pageTransition(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    if (reduced(context)) return child;
    final direction = Directionality.of(context) == TextDirection.rtl
        ? -1.0
        : 1.0;
    return AnimatedBuilder(
      animation: Listenable.merge([animation, secondaryAnimation]),
      child: child,
      builder: (context, child) {
        final incoming = curve.transform(animation.value);
        final outgoing = curve.transform(secondaryAnimation.value);
        return FractionalTranslation(
          translation: Offset(
            (1 - incoming) * .07 * direction - outgoing * .025 * direction,
            0,
          ),
          child: Transform.scale(
            scale: .985 + incoming * .015 - outgoing * .012,
            child: Opacity(opacity: incoming, child: child),
          ),
        );
      },
    );
  }
}

/// The same light slide/fade for Material routes and custom module routes.
class EmployeePageTransitionsBuilder extends PageTransitionsBuilder {
  const EmployeePageTransitionsBuilder();

  @override
  Duration get transitionDuration => EmployeeMotion.page;

  @override
  Duration get reverseTransitionDuration => EmployeeMotion.reversePage;

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) => EmployeeMotion.pageTransition(
    context,
    animation,
    secondaryAnimation,
    child,
  );
}

/// A cold-launch only gate. Authentication restoration can finish behind the
/// gate but the real app screen is not mounted until the reveal is complete.
/// Subsequent login, logout and project changes do not replay the startup.
class EmployeeStartupGate extends StatefulWidget {
  const EmployeeStartupGate({
    super.key,
    required this.logo,
    required this.child,
  });

  final Widget logo;
  final Widget child;

  @override
  State<EmployeeStartupGate> createState() => _EmployeeStartupGateState();
}

class _EmployeeStartupGateState extends State<EmployeeStartupGate>
    with SingleTickerProviderStateMixin {
  late final AnimationController _timeline = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1950),
  )..addStatusListener(_status);
  bool _completed = false;
  bool _started = false;

  void _status(AnimationStatus status) {
    if (mounted && status == AnimationStatus.completed && !_completed) {
      setState(() => _completed = true);
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (EmployeeMotion.reduced(context)) {
      _timeline.stop();
      _completed = true;
    } else if (!_started && !_completed) {
      _started = true;
      _timeline.forward();
    }
  }

  @override
  void dispose() {
    _timeline.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _completed
      ? widget.child
      : _BrandReveal(timeline: _timeline, logo: widget.logo);
}

class _BrandReveal extends StatelessWidget {
  const _BrandReveal({required this.timeline, required this.logo});
  final Animation<double> timeline;
  final Widget logo;

  double _part(double start, double end, Curve curve) => curve.transform(
    ((timeline.value - start) / (end - start)).clamp(0.0, 1.0).toDouble(),
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: const Color(0xFF0A234E),
    body: Semantics(
      label: 'Smart Developer ERP is starting',
      liveRegion: true,
      child: ExcludeSemantics(
        child: DecoratedBox(
          decoration: const BoxDecoration(
            gradient: RadialGradient(
              center: Alignment(0, -.38),
              radius: 1.25,
              colors: [Color(0xFF245C9F), Color(0xFF0C2C60), Color(0xFF081B3C)],
              stops: [0, .58, 1],
            ),
          ),
          child: SafeArea(
            child: Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: AnimatedBuilder(
                  animation: timeline,
                  builder: (context, _) {
                    final logoEntrance = _part(.08, .48, Curves.easeOutBack);
                    final sweep = _part(.10, .70, Curves.easeInOutCubic);
                    final settle = _part(.70, .87, Curves.easeOutCubic);
                    final first = _part(.20, .44, Curves.easeOutCubic);
                    final second = _part(.38, .65, Curves.easeOutCubic);
                    final last = _part(.58, .76, Curves.easeOutCubic);
                    final outro = 1 - _part(.90, 1, Curves.easeInCubic);
                    return Opacity(
                      opacity: outro,
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 430),
                        child: LayoutBuilder(
                          builder: (context, constraints) {
                            final width = constraints.maxWidth;
                            // A luminous orb sweeps the title, then settles as
                            // the accent above the existing brand mark.
                            final sweepX = 18 + (width - 36) * sweep;
                            final dotX = sweepX + (width / 2 - sweepX) * settle;
                            final sweepY =
                                95 + 47 * math.sin(sweep * math.pi * 2.1);
                            final dotY = sweepY + (11 - sweepY) * settle;
                            return SizedBox(
                              width: width,
                              child: Stack(
                                alignment: Alignment.topCenter,
                                children: [
                                  Positioned.fill(
                                    child: CustomPaint(
                                      painter: _SplashRibbon(sweep, settle),
                                    ),
                                  ),
                                  Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      SizedBox(
                                        height: 120,
                                        child: Center(
                                          child: Opacity(
                                            opacity: logoEntrance
                                                .clamp(0.0, 1.0)
                                                .toDouble(),
                                            child: Transform.scale(
                                              scale: .76 + .24 * logoEntrance,
                                              child: logo,
                                            ),
                                          ),
                                        ),
                                      ),
                                      const SizedBox(height: 12),
                                      Wrap(
                                        alignment: WrapAlignment.center,
                                        spacing: 8,
                                        runSpacing: 2,
                                        children: [
                                          _word('Smart', first),
                                          _word('Developer', second),
                                          _word('ERP', last, accent: true),
                                        ],
                                      ),
                                      const SizedBox(height: 12),
                                      Opacity(
                                        opacity: last,
                                        child: const Text(
                                          'Employee workspace',
                                          style: TextStyle(
                                            color: Color(0xFFCFDDF6),
                                            fontSize: 13,
                                            fontWeight: FontWeight.w500,
                                            letterSpacing: 1.6,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(height: 20),
                                      Opacity(
                                        opacity: last,
                                        child: SizedBox(
                                          width: 32,
                                          height: 32,
                                          child: CircularProgressIndicator(
                                            value: .1 + .85 * timeline.value,
                                            color: const Color(0xFF80D8FF),
                                            strokeWidth: 3,
                                            backgroundColor: const Color(
                                              0x665E9CC6,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  Positioned(
                                    left: dotX - 10.5,
                                    top: dotY,
                                    child: Transform.scale(
                                      scale: 1.35 - .75 * settle,
                                      child: Container(
                                        height: 21,
                                        width: 21,
                                        decoration: BoxDecoration(
                                          shape: BoxShape.circle,
                                          border: Border.all(
                                            color: const Color(0xFFD4F5FF),
                                            width: 1,
                                          ),
                                          gradient: const RadialGradient(
                                            center: Alignment(-.34, -.38),
                                            colors: [
                                              Colors.white,
                                              Color(0xFFACEAFF),
                                              Color(0xFF1B7BCB),
                                              Color(0xFF123D90),
                                            ],
                                            stops: [0, .22, .65, 1],
                                          ),
                                          boxShadow: [
                                            BoxShadow(
                                              color: const Color(0xFF05B99C)
                                                  .withValues(
                                                    alpha: (.72 - .45 * settle)
                                                        .clamp(0.0, 1.0)
                                                        .toDouble(),
                                                  ),
                                              blurRadius: 20,
                                              spreadRadius: 2,
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );

  Widget _word(String word, double progress, {bool accent = false}) => Opacity(
    opacity: progress,
    child: Transform.translate(
      offset: Offset(0, 16 * (1 - progress)),
      child: Text(
        word,
        style: TextStyle(
          color: accent ? const Color(0xFF79E2FF) : Colors.white,
          fontSize: 29,
          fontWeight: FontWeight.w900,
          letterSpacing: -.9,
        ),
      ),
    ),
  );
}

class _SplashRibbon extends CustomPainter {
  const _SplashRibbon(this.sweep, this.settle);
  final double sweep, settle;
  @override
  void paint(Canvas canvas, Size size) {
    final path = Path();
    final end = (sweep * 60).floor();
    for (var i = 0; i <= end; i++) {
      final p = i / 60;
      final x = 18 + (size.width - 36) * p;
      final y = 95 + 47 * math.sin(p * math.pi * 2.1);
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    final opacity = (1 - settle * .65).clamp(0.0, 1.0);
    canvas.drawPath(
      path,
      Paint()
        ..color = const Color(0xFF46CFFF).withValues(alpha: .32 * opacity)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 13
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 7),
    );
    canvas.drawPath(
      path,
      Paint()
        ..shader = LinearGradient(
          colors: [
            const Color(0x002476D9),
            const Color(0xFF6AD6FF).withValues(alpha: opacity),
            const Color(0xFFF1FCFF).withValues(alpha: opacity),
          ],
        ).createShader(Offset.zero & size)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.4
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(_SplashRibbon oldDelegate) =>
      oldDelegate.sweep != sweep || oldDelegate.settle != settle;
}

class EmployeeNavDestination {
  const EmployeeNavDestination({
    required this.label,
    required this.icon,
    this.selectedIcon,
    this.enabled = true,
  });
  final String label;
  final IconData icon;
  final IconData? selectedIcon;
  final bool enabled;
}

/// Shared navigation surface: the indicator travels between destinations,
/// the selected glyph lifts and scales, and labels never disappear.
class EmployeeAnimatedNavigation extends StatelessWidget {
  const EmployeeAnimatedNavigation({
    super.key,
    required this.selectedIndex,
    required this.destinations,
    required this.onSelected,
  }) : assert(destinations.length > 1),
       assert(selectedIndex >= 0 && selectedIndex < destinations.length);
  final int selectedIndex;
  final List<EmployeeNavDestination> destinations;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    final duration = EmployeeMotion.duration(
      context,
      EmployeeMotion.navigation,
    );
    final isRtl = Directionality.of(context) == TextDirection.rtl;
    final position = isRtl
        ? destinations.length - 1 - selectedIndex
        : selectedIndex;
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(10, 7, 10, 9),
        child: EmployeeGlassPanel(
          radius: 33,
          blur: true,
          raised: true,
          padding: const EdgeInsets.fromLTRB(5, 4, 5, 4),
          child: LayoutBuilder(
            builder: (ctx, constraints) {
              final cell = constraints.maxWidth / destinations.length;
              final width = (cell - 2).clamp(24.0, 81.0).toDouble();
              return Stack(
                clipBehavior: Clip.none,
                children: [
                  AnimatedPositioned(
                    duration: duration,
                    curve: Curves.easeOutQuart,
                    left: cell * position + (cell - width) / 2,
                    width: width,
                    top: -2,
                    bottom: -2,
                    child: TweenAnimationBuilder<double>(
                      key: ValueKey(position),
                      tween: Tween<double>(
                        begin: EmployeeMotion.reduced(context) ? 1 : 1.14,
                        end: 1,
                      ),
                      duration: duration,
                      curve: Curves.easeOutQuart,
                      child: const EmployeeGlassLens(
                        radius: 29,
                        child: SizedBox.expand(),
                      ),
                      builder: (context, scale, child) =>
                          Transform.scale(scaleX: scale, child: child),
                    ),
                  ),
                  Row(
                    children: [
                      for (var i = 0; i < destinations.length; i++)
                        Expanded(
                          child: _NavDestinationTile(
                            destination: destinations[i],
                            selected: i == selectedIndex,
                            duration: duration,
                            onTap: () => onSelected(i),
                          ),
                        ),
                    ],
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class _NavDestinationTile extends StatelessWidget {
  const _NavDestinationTile({
    required this.destination,
    required this.selected,
    required this.duration,
    required this.onTap,
  });
  final EmployeeNavDestination destination;
  final bool selected;
  final Duration duration;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final enabled = destination.enabled;
    final color = !enabled
        ? const Color(0xFF536881)
        : selected
        ? Colors.white
        : EmployeeGlass.ink;
    return Semantics(
      button: true,
      selected: selected,
      enabled: enabled,
      label: destination.label,
      onTap: enabled
          ? () {
              HapticFeedback.selectionClick();
              onTap();
            }
          : null,
      child: ExcludeSemantics(
        child: InkWell(
          onTap: enabled
              ? () {
                  HapticFeedback.selectionClick();
                  onTap();
                }
              : null,
          borderRadius: BorderRadius.circular(14),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 62),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 5, horizontal: 1),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  AnimatedScale(
                    scale: selected ? 1.10 : 1,
                    duration: duration,
                    curve: Curves.easeOutBack,
                    child: AnimatedSlide(
                      offset: selected ? const Offset(0, -.045) : Offset.zero,
                      duration: duration,
                      curve: EmployeeMotion.curve,
                      child: Icon(
                        selected
                            ? destination.selectedIcon ?? destination.icon
                            : destination.icon,
                        size: 23,
                        color: color,
                      ),
                    ),
                  ),
                  const SizedBox(height: 7),
                  AnimatedDefaultTextStyle(
                    duration: duration,
                    style: TextStyle(
                      fontSize: 10.5,
                      fontFamily: 'Roboto',
                      color: color,
                      fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                    ),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        destination.label,
                        textAlign: TextAlign.center,
                        maxLines: 1,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The standard accessible Drawer handles focus/back/swipe; this adds a
/// one-shot cascade to its contents, without changing its navigation logic.
class EmployeeMenuEntrance extends StatelessWidget {
  const EmployeeMenuEntrance({
    super.key,
    required this.index,
    required this.child,
  });
  final int index;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (EmployeeMotion.reduced(context)) return child;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: 240 + index.clamp(0, 7).toInt() * 28),
      curve: EmployeeMotion.curve,
      child: child,
      builder: (context, value, child) => Opacity(
        opacity: value,
        child: Transform.translate(
          offset: Offset(-16 * (1 - value), 0),
          child: child,
        ),
      ),
    );
  }
}

/// Local button feedback: physical press compresses briefly, with native
/// ink/focus semantics and no change to the action callback.
class EmployeePressable extends StatefulWidget {
  const EmployeePressable({
    super.key,
    required this.onTap,
    required this.child,
    this.radius = const BorderRadius.all(Radius.circular(16)),
  });
  final VoidCallback? onTap;
  final Widget child;
  final BorderRadius radius;

  @override
  State<EmployeePressable> createState() => _EmployeePressableState();
}

class _EmployeePressableState extends State<EmployeePressable> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) => AnimatedScale(
    scale: _pressed && widget.onTap != null && !EmployeeMotion.reduced(context)
        ? .975
        : 1,
    duration: EmployeeMotion.duration(context, EmployeeMotion.press),
    curve: EmployeeMotion.curve,
    child: Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: widget.radius,
        onHighlightChanged: (pressed) {
          if (mounted && _pressed != pressed)
            setState(() => _pressed = pressed);
        },
        onTap: widget.onTap,
        child: widget.child,
      ),
    ),
  );
}

/// A small gradient radial progress indicator inspired by the reference's
/// spiral ring. No external assets, and a stationary original mark if the
/// platform disables animations.
class EmployeeMotionLoader extends StatefulWidget {
  const EmployeeMotionLoader({super.key, this.size = 44});
  final double size;

  @override
  State<EmployeeMotionLoader> createState() => _EmployeeMotionLoaderState();
}

class _EmployeeMotionLoaderState extends State<EmployeeMotionLoader>
    with SingleTickerProviderStateMixin {
  late final AnimationController _rotation = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1150),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (EmployeeMotion.reduced(context)) {
      _rotation.stop();
    } else if (!_rotation.isAnimating) {
      _rotation.repeat();
    }
  }

  @override
  void dispose() {
    _rotation.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Loading',
    child: RotationTransition(
      turns: _rotation,
      child: SizedBox.square(
        dimension: widget.size,
        child: const CustomPaint(painter: _EmployeeSpinnerPainter()),
      ),
    ),
  );
}

class _EmployeeSpinnerPainter extends CustomPainter {
  const _EmployeeSpinnerPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero), radius = size.shortestSide * .34;
    final rect = Rect.fromCircle(center: center, radius: radius);
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..color = const Color(0x77ACCFEA)
        ..style = PaintingStyle.stroke
        ..strokeWidth = size.shortestSide * .16,
    );
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..color = const Color(0xEFFFFFFF)
        ..style = PaintingStyle.stroke
        ..strokeWidth = size.shortestSide * .075,
    );
    canvas.drawArc(
      rect,
      -math.pi * .75,
      math.pi * 1.25,
      false,
      Paint()
        ..shader = const SweepGradient(
          colors: [
            Color(0xFFB6E7FF),
            Color(0xFF0B5AD1),
            Color(0xFF0643BE),
            Color(0xFF0B5AD1),
          ],
          startAngle: 0,
          endAngle: math.pi * 2,
        ).createShader(rect)
        ..style = PaintingStyle.stroke
        ..strokeWidth = size.shortestSide * .12
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawCircle(
      center,
      radius + size.shortestSide * .075,
      Paint()
        ..color = const Color(0xAFFFFFFF)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.1,
    );
  }

  @override
  bool shouldRepaint(covariant _EmployeeSpinnerPainter oldDelegate) => false;
}

/// Login illumination follows the actual form focus, not a decorative toggle.
/// It provides tactile visual feedback without changing credentials or focus order.
class EmployeeFocusGlow extends StatefulWidget {
  const EmployeeFocusGlow({super.key, required this.child});
  final Widget child;
  @override
  State<EmployeeFocusGlow> createState() => _EmployeeFocusGlowState();
}

class _EmployeeFocusGlowState extends State<EmployeeFocusGlow> {
  bool _focused = false;
  @override
  Widget build(BuildContext context) => Focus(
    canRequestFocus: false,
    onFocusChange: (focused) {
      if (mounted && _focused != focused) setState(() => _focused = focused);
    },
    child: AnimatedContainer(
      duration: EmployeeMotion.duration(
        context,
        const Duration(milliseconds: 270),
      ),
      curve: EmployeeMotion.curve,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF00BBE8)
                .withValues(alpha: _focused ? .24 : 0),
            blurRadius: _focused ? 24 : 0,
            spreadRadius: _focused ? 1 : 0,
          ),
        ],
      ),
      child: widget.child,
    ),
  );
}
