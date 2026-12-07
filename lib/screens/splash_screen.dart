import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../core/theme/app_theme.dart';

/// Layar pembuka animasi (Splash Intro) bernuansa Royal Cobalt (#014BAA),
/// Deep Navy (#052659), Midnight (#021024), dan Ice Blue (#C1E8FF)
/// dengan skuter mulus yang melaju sepanjang kurva A*.
class SplashIntroScreen extends StatefulWidget {
  const SplashIntroScreen({
    super.key,
    this.onCompleted,
    this.onCompletedWithOrigin,
    this.duration = const Duration(milliseconds: 1350),
  });

  final VoidCallback? onCompleted;
  final ValueChanged<Offset?>? onCompletedWithOrigin;
  final Duration duration;

  @override
  State<SplashIntroScreen> createState() => _SplashIntroScreenState();
}

class _SplashIntroScreenState extends State<SplashIntroScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _logoFade;
  late final Animation<double> _logoScale;
  late final Animation<double> _routeProgress;
  final GlobalKey _badgeKey = GlobalKey();
  bool _notifiedComplete = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: widget.duration,
    );

    _logoFade = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0.0, 0.40, curve: Curves.easeOutCubic),
    );
    _logoScale = Tween<double>(begin: 0.88, end: 1.0).animate(
      CurvedAnimation(
        parent: _controller,
        curve: const Interval(0.0, 0.48, curve: Curves.easeOutBack),
      ),
    );
    _routeProgress = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0.12, 0.92, curve: Curves.easeInOutCubic),
    );

    _controller.addStatusListener((status) {
      if (status == AnimationStatus.completed && !_notifiedComplete) {
        _notifiedComplete = true;
        if (!mounted) return;
        Offset? badgeOrigin;
        final renderObject = _badgeKey.currentContext?.findRenderObject();
        if (renderObject is RenderBox && renderObject.hasSize) {
          badgeOrigin = renderObject.localToGlobal(
            renderObject.size.center(Offset.zero),
          );
        }
        widget.onCompletedWithOrigin?.call(badgeOrigin);
        widget.onCompleted?.call();
      }
    });

    _controller.forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = context.palette.isDark;
    final List<Color> bgColors = isDark
        ? const [
            Color(0xFF052659),
            Color(0xFF031838),
            Color(0xFF021024),
          ]
        : const [
            Color(0xFF014BAA),
            Color(0xFF052659),
            Color(0xFF021024),
          ];

    const Color onBgPrimary = Colors.white;
    const Color onBgSecondary = Color(0xFFC1E8FF);
    const Color accentPowder = Color(0xFF7DA0CA);

    return Scaffold(
      body: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: bgColors,
          ),
        ),
        child: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 28),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    FadeTransition(
                      opacity: _logoFade,
                      child: ScaleTransition(
                        scale: _logoScale,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            AnimatedBuilder(
                              animation: _controller,
                              builder: (context, child) {
                                final readyBurst =
                                    ((_controller.value - 0.78) / 0.22)
                                        .clamp(0.0, 1.0);
                                return Container(
                                  key: _badgeKey,
                                  width: 82,
                                  height: 82,
                                  decoration: BoxDecoration(
                                    gradient: const LinearGradient(
                                      begin: Alignment.topLeft,
                                      end: Alignment.bottomRight,
                                      colors: [
                                        Colors.white,
                                        Color(0xFFC1E8FF),
                                      ],
                                    ),
                                    borderRadius: BorderRadius.circular(
                                      RidingRadius.hero,
                                    ),
                                    border: Border.all(
                                      color: Colors.white.withValues(
                                        alpha: 0.45 + readyBurst * 0.40,
                                      ),
                                      width: 1.5 + readyBurst * 0.8,
                                    ),
                                    boxShadow: [
                                      BoxShadow(
                                        color: const Color(0xFF021024)
                                            .withValues(
                                              alpha: 0.36 + readyBurst * 0.14,
                                            ),
                                        blurRadius: 24 + readyBurst * 12,
                                        offset: const Offset(0, 10),
                                      ),
                                    ],
                                  ),
                                  child: child,
                                );
                              },
                              child: const Icon(
                                Icons.two_wheeler_rounded,
                                size: 42,
                                color: Color(0xFF014BAA),
                              ),
                            ),
                            const SizedBox(height: 18),
                            Text(
                              'ridingTime',
                              style: Theme.of(context).textTheme.displayLarge
                                  ?.copyWith(
                                    fontFamily: 'Syne',
                                    fontSize: 34,
                                    fontWeight: FontWeight.w800,
                                    color: onBgPrimary,
                                    letterSpacing: -0.6,
                                  ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              'Navigasi Rute Motor · Peta Kota Langsung',
                              textAlign: TextAlign.center,
                              style: Theme.of(context).textTheme.bodyMedium
                                  ?.copyWith(
                                    fontFamily: 'Outfit',
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w500,
                                    color: onBgSecondary,
                                  ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 28),
                    SizedBox(
                      height: 96,
                      width: double.infinity,
                      child: AnimatedBuilder(
                        animation: _controller,
                        builder: (context, _) {
                          return CustomPaint(
                            painter: _SplashRoutePainter(
                              progress: _routeProgress.value,
                              rawTime: _controller.value,
                            ),
                          );
                        },
                      ),
                    ),
                    const SizedBox(height: 18),
                    AnimatedBuilder(
                      animation: _controller,
                      builder: (context, _) {
                        final pct =
                            (_controller.value * 100).round().clamp(0, 100);
                        final statusLabel = _controller.value >= 0.88
                            ? 'Rute siap, membuka dashboard...'
                            : 'Menyiapkan jaringan jalan & rute A*...';
                        return Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            ClipRRect(
                              borderRadius: BorderRadius.circular(
                                RidingRadius.pill,
                              ),
                              child: LinearProgressIndicator(
                                value: _controller.value.clamp(0.05, 1.0),
                                minHeight: 6,
                                backgroundColor:
                                    accentPowder.withValues(alpha: 0.28),
                                valueColor: const AlwaysStoppedAnimation<Color>(
                                  Color(0xFFC1E8FF),
                                ),
                              ),
                            ),
                            const SizedBox(height: 10),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(
                                  _controller.value >= 0.88
                                      ? Icons.check_circle_rounded
                                      : Icons.route_rounded,
                                  size: 15,
                                  color: onBgSecondary,
                                ),
                                const SizedBox(width: 6),
                                Flexible(
                                  child: Text(
                                    statusLabel,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: Theme.of(context)
                                        .textTheme
                                        .bodySmall
                                        ?.copyWith(
                                          fontFamily: 'Outfit',
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w500,
                                          color: onBgSecondary,
                                        ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  '$pct%',
                                  style: Theme.of(context).textTheme.labelLarge
                                      ?.copyWith(
                                        fontFamily: 'Outfit',
                                        fontSize: 13,
                                        fontWeight: FontWeight.w800,
                                        color: onBgPrimary,
                                      ),
                                ),
                              ],
                            ),
                          ],
                        );
                      },
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SplashRoutePainter extends CustomPainter {
  const _SplashRoutePainter({
    required this.progress,
    required this.rawTime,
  });

  final double progress;
  final double rawTime;

  @override
  void paint(Canvas canvas, Size size) {
    const midnight = Color(0xFF021024);
    const royal = Color(0xFF014BAA);
    const steel = Color(0xFF5483B3);
    const powder = Color(0xFF7DA0CA);
    const ice = Color(0xFFC1E8FF);
    const ivory = Colors.white;

    final start = Offset(26, size.height * 0.72);
    final end = Offset(size.width - 26, size.height * 0.30);
    final routePath = ui.Path()
      ..moveTo(start.dx, start.dy)
      ..cubicTo(
        size.width * 0.34,
        size.height * 0.90,
        size.width * 0.62,
        size.height * 0.12,
        end.dx,
        end.dy,
      );

    canvas.drawPath(
      routePath,
      Paint()
        ..color = powder.withValues(alpha: 0.28)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 6.0
        ..strokeCap = StrokeCap.round,
    );

    final metrics = routePath.computeMetrics().toList();
    if (metrics.isEmpty) return;
    final metric = metrics.first;
    final revealedLen = metric.length * progress.clamp(0.0, 1.0);

    if (revealedLen > 1) {
      final active = metric.extractPath(0.0, revealedLen);
      canvas.drawPath(
        active,
        Paint()
          ..color = steel.withValues(alpha: 0.45)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 11.0
          ..strokeCap = StrokeCap.round,
      );
      canvas.drawPath(
        active,
        Paint()
          ..color = ice
          ..style = PaintingStyle.stroke
          ..strokeWidth = 4.6
          ..strokeCap = StrokeCap.round,
      );
    }

    canvas.drawCircle(start, 6.5, Paint()..color = ivory);
    canvas.drawCircle(start, 3.8, Paint()..color = royal);

    final pulse = (rawTime * 2.0) % 1.0;
    canvas.drawCircle(
      end,
      8.0 + pulse * 11.0,
      Paint()..color = ice.withValues(alpha: 0.65 * (1.0 - pulse)),
    );
    canvas.drawCircle(end, 7.5, Paint()..color = ivory);
    canvas.drawCircle(end, 4.2, Paint()..color = steel);

    final tangent = metric.getTangentForOffset(revealedLen);
    if (tangent != null) {
      final angle = math.atan2(tangent.vector.dy, tangent.vector.dx);
      final leanBounce = math.sin(progress * math.pi * 4.0) * 0.04;
      canvas.save();
      canvas.translate(tangent.position.dx, tangent.position.dy - 6.0);
      canvas.rotate(angle * 0.72 + leanBounce);

      final beam = ui.Path()
        ..moveTo(12, -5)
        ..lineTo(30, -10)
        ..lineTo(30, 1)
        ..close();
      canvas.drawPath(
        beam,
        Paint()..color = ice.withValues(alpha: 0.35),
      );

      canvas.drawLine(
        const Offset(-23, -6),
        const Offset(-14, -6),
        Paint()
          ..color = ice.withValues(alpha: 0.85)
          ..strokeWidth = 1.6
          ..strokeCap = StrokeCap.round,
      );
      canvas.drawLine(
        const Offset(-20, -2),
        const Offset(-13, -2),
        Paint()
          ..color = powder.withValues(alpha: 0.70)
          ..strokeWidth = 1.3
          ..strokeCap = StrokeCap.round,
      );

      final spin = progress * math.pi * 6.0;
      _drawSplashWheel(canvas, const Offset(-9.5, 4.5), 4.6, spin, midnight, ice);
      _drawSplashWheel(canvas, const Offset(10.0, 4.5), 4.6, spin, midnight, ice);

      final body = ui.Path()
        ..moveTo(-13, 2.5)
        ..quadraticBezierTo(-13, -4.5, -5.5, -4.5)
        ..lineTo(2.5, -3.5)
        ..quadraticBezierTo(6.5, -4.5, 8.5, -10.5)
        ..quadraticBezierTo(11.5, -11.0, 12.2, -7.0)
        ..lineTo(13.2, 2.5)
        ..quadraticBezierTo(7.5, 1.0, 4.0, 2.8)
        ..lineTo(-5.0, 2.8)
        ..close();
      canvas.drawPath(body, Paint()..color = ivory);

      canvas.drawRRect(
        RRect.fromRectAndRadius(
          const Rect.fromLTWH(-9.5, -6.2, 7.5, 2.2),
          const Radius.circular(1.1),
        ),
        Paint()..color = midnight,
      );
      final torso = ui.Path()
        ..moveTo(-6.5, -6.0)
        ..quadraticBezierTo(-3.5, -14.5, 1.5, -13.0)
        ..lineTo(6.8, -9.2)
        ..quadraticBezierTo(2.0, -7.2, -3.0, -5.8)
        ..close();
      canvas.drawPath(torso, Paint()..color = ice);
      canvas.drawCircle(
        const Offset(1.0, -16.5),
        4.0,
        Paint()..color = ivory,
      );
      canvas.drawArc(
        const Rect.fromLTWH(0.5, -18.5, 5.2, 4.0),
        -0.5,
        1.1,
        true,
        Paint()..color = midnight,
      );

      canvas.restore();
    }
  }

  void _drawSplashWheel(
    Canvas canvas,
    Offset center,
    double radius,
    double spin,
    Color tireColor,
    Color rimColor,
  ) {
    canvas.drawCircle(center, radius, Paint()..color = tireColor);
    canvas.drawCircle(center, radius * 0.52, Paint()..color = rimColor);
    final spokePaint = Paint()
      ..color = tireColor
      ..strokeWidth = 1.0;
    final dx = math.cos(spin) * (radius * 0.48);
    final dy = math.sin(spin) * (radius * 0.48);
    canvas.drawLine(center - Offset(dx, dy), center + Offset(dx, dy), spokePaint);
  }

  @override
  bool shouldRepaint(covariant _SplashRoutePainter oldDelegate) {
    return oldDelegate.progress != progress || oldDelegate.rawTime != rawTime;
  }
}
