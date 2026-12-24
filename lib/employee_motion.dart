import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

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
    backgroundColor: const Color(0xFF122D58),
    body: Semantics(
      label: 'Smart Developer ERP is starting',
      liveRegion: true,
      child: ExcludeSemantics(
        child: DecoratedBox(
          decoration: const BoxDecoration(
            gradient: RadialGradient(
              center: Alignment(0, -.38),
              radius: 1.25,
              colors: [Color(0xFF214E93), Color(0xFF122D58), Color(0xFF0B2045)],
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
                            final sweepX = 12 + (width - 24) * sweep;
                            final dotX = sweepX + (width / 2 - sweepX) * settle;
                            final sweepY =
                                145 -
                                55 * (1 - _part(0, .18, Curves.easeInQuad));
                            final dotY = sweepY + (11 - sweepY) * settle;
                            return SizedBox(
                              width: width,
                              child: Stack(
                                alignment: Alignment.topCenter,
                                children: [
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
                                    ],
                                  ),
                                  Positioned(
                                    left: dotX - 7.5,
                                    top: dotY,
                                    child: Transform.scale(
                                      scale: 1.18 - .40 * settle,
                                      child: Container(
                                        height: 15,
                                        width: 15,
                                        decoration: BoxDecoration(
                                          shape: BoxShape.circle,
                                          gradient: const RadialGradient(
                                            colors: [
                                              Colors.white,
                                              Color(0xFF2CE7D1),
                                              Color(0xFF00BBE8),
                                            ],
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
    opacity: .16 + .84 * progress,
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
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(9, 2, 9, 7),
        child: Material(
          color: Colors.white,
          elevation: 7,
          shadowColor: const Color(0xFF122D58).withValues(alpha: .16),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(23),
            side: const BorderSide(color: Color(0xFFDCE7F7)),
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(3, 5, 3, 4),
            child: LayoutBuilder(
              builder: (ctx, constraints) {
                final cell = constraints.maxWidth / destinations.length;
                final width = (cell - 10).clamp(24.0, 66.0).toDouble();
                final position = isRtl
                    ? destinations.length - 1 - selectedIndex
                    : selectedIndex;
                return Stack(
                  children: [
                    AnimatedPositioned(
                      duration: duration,
                      curve: Curves.easeOutQuart,
                      left: cell * position + (cell - width) / 2,
                      width: width,
                      top: 1,
                      height: 37,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            colors: [Color(0xFFE8F5FF), Color(0xFFD6E5FF)],
                          ),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: const Color(0xFFC5D9FC)),
                          boxShadow: const [
                            BoxShadow(
                              color: Color(0x2200BBE8),
                              blurRadius: 9,
                              spreadRadius: 1,
                            ),
                          ],
                        ),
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
        ? const Color(0xFF8B9AB1)
        : selected
        ? const Color(0xFF1259F4)
        : const Color(0xFF677892);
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
            constraints: const BoxConstraints(minHeight: 58),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 5, horizontal: 1),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  AnimatedScale(
                    scale: selected ? 1.13 : 1,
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
                      color: color,
                      fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                    ),
                    child: Text(destination.label, textAlign: TextAlign.center),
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
    final center = size.center(Offset.zero);
    final radius = size.shortestSide * .29;
    for (int i = 0; i < 12; i++) {
      final angle = i * math.pi / 6;
      final opacity = .18 + .82 * i / 11;
      final color = Color.lerp(
        const Color(0xFF1259F4),
        const Color(0xFF05B99C),
        i / 11,
      )!;
      final paint = Paint()
        ..color = color.withValues(alpha: opacity)
        ..strokeWidth = size.shortestSide * .095
        ..strokeCap = StrokeCap.round;
      final start = center + Offset(math.cos(angle), math.sin(angle)) * radius;
      final end =
          center +
          Offset(math.cos(angle + .22), math.sin(angle + .22)) * radius * 1.37;
      canvas.drawLine(start, end, paint);
    }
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
