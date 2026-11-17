import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../core/theme/app_theme.dart';

/// Layar pembuka animasi (Splash Intro) saat aplikasi `ridingTime` pertama dibuka.
/// Menampilkan penggambar jalur kurva A* real-time, motor rider melaju,
/// persentase kesiapan, pendaran cincin neon, serta melaporkan titik koordinat
/// lencana logo agar transisi Circular Iris Reveal mekar tepat dari logo tersebut.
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
      curve: const Interval(0.0, 0.42, curve: Curves.easeOutCubic),
    );
    _logoScale = Tween<double>(begin: 0.86, end: 1.0).animate(
      CurvedAnimation(
        parent: _controller,
        curve: const Interval(0.0, 0.48, curve: Curves.easeOutBack),
      ),
    );
    _routeProgress = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0.14, 0.90, curve: Curves.easeInOutCubic),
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
    final palette = context.palette;
    final darkGradientTop =
        palette.isDark ? const Color(0xFF061A10) : const Color(0xFF0B3B1E);
    final darkGradientBottom =
        palette.isDark ? const Color(0xFF090F1A) : const Color(0xFF145A32);

    return Scaffold(
      body: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              darkGradientTop,
              darkGradientBottom,
              const Color(0xFF0B1220),
            ],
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
                                  width: 78,
                                  height: 78,
                                  decoration: BoxDecoration(
                                    gradient: const LinearGradient(
                                      begin: Alignment.topLeft,
                                      end: Alignment.bottomRight,
                                      colors: [
                                        Color(0xFF84CC16),
                                        Color(0xFF16A34A),
                                      ],
                                    ),
                                    borderRadius: BorderRadius.circular(24),
                                    border: Border.all(
                                      color: Colors.white.withValues(
                                        alpha: 0.22 + readyBurst * 0.48,
                                      ),
                                      width: 1.5 + readyBurst * 1.0,
                                    ),
                                    boxShadow: [
                                      BoxShadow(
                                        color: const Color(0xFF22C55E)
                                            .withValues(
                                              alpha: 0.44 + readyBurst * 0.35,
                                            ),
                                        blurRadius: 28 + readyBurst * 18,
                                        spreadRadius: 2 + readyBurst * 5,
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
                                color: Colors.white,
                              ),
                            ),
                            const SizedBox(height: 18),
                            const Text(
                              'ridingTime',
                              style: TextStyle(
                                fontFamily: 'SpaceGrotesk',
                                fontSize: 34,
                                fontWeight: FontWeight.w700,
                                color: Colors.white,
                                letterSpacing: -0.9,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              'Navigasi Rute Motor A* · Live Urban Maps',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w500,
                                color: Colors.white.withValues(alpha: 0.78),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 28),
                    // Kanvas animasi kurva jalur rute A* & pergerakan motor
                    SizedBox(
                      height: 88,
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
                    const SizedBox(height: 20),
                    AnimatedBuilder(
                      animation: _controller,
                      builder: (context, _) {
                        final pct =
                            (_controller.value * 100).round().clamp(0, 100);
                        final statusLabel = _controller.value >= 0.88
                            ? 'Rute siap! Membuka dashboard...'
                            : 'Menyiapkan jaringan jalan & heuristik A*...';
                        return Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            ClipRRect(
                              borderRadius: BorderRadius.circular(999),
                              child: LinearProgressIndicator(
                                value: _controller.value.clamp(0.05, 1.0),
                                minHeight: 5,
                                backgroundColor:
                                    Colors.white.withValues(alpha: 0.14),
                                valueColor: const AlwaysStoppedAnimation<Color>(
                                  Color(0xFFA3E635),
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
                                  size: 14,
                                  color: _controller.value >= 0.88
                                      ? const Color(0xFFA3E635)
                                      : Colors.white.withValues(alpha: 0.72),
                                ),
                                const SizedBox(width: 6),
                                Flexible(
                                  child: Text(
                                    statusLabel,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w500,
                                      color:
                                          Colors.white.withValues(alpha: 0.80),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  '$pct%',
                                  style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w800,
                                    color: Color(0xFFBEF264),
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
  const _SplashRoutePainter({required this.progress, required this.rawTime});

  final double progress;
  final double rawTime;

  @override
  void paint(Canvas canvas, Size size) {
    final start = Offset(24, size.height * 0.72);
    final end = Offset(size.width - 24, size.height * 0.28);
    final routePath = ui.Path()
      ..moveTo(start.dx, start.dy)
      ..cubicTo(
        size.width * 0.34,
        size.height * 0.92,
        size.width * 0.60,
        size.height * 0.10,
        end.dx,
        end.dy,
      );

    // Garis pratinjau jalur gelap halus.
    canvas.drawPath(
      routePath,
      Paint()
        ..color = Colors.white.withValues(alpha: 0.16)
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
          ..color = const Color(0xFFA3E635).withValues(alpha: 0.32)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 14.0
          ..strokeCap = StrokeCap.round,
      );
      canvas.drawPath(
        active,
        Paint()
          ..color = const Color(0xFFBEF264)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 5.0
          ..strokeCap = StrokeCap.round,
      );
    }

    // Titik awal.
    canvas.drawCircle(start, 6.5, Paint()..color = Colors.white);
    canvas.drawCircle(start, 4.0, Paint()..color = const Color(0xFF16A34A));

    // Titik tujuan dengan denyut konsentris.
    final pulse = (rawTime * 2.2) % 1.0;
    canvas.drawCircle(
      end,
      8.0 + pulse * 12.0,
      Paint()..color = const Color(0xFF38BDF8).withValues(alpha: 1.0 - pulse),
    );
    canvas.drawCircle(end, 7.5, Paint()..color = Colors.white);
    canvas.drawCircle(end, 4.5, Paint()..color = const Color(0xFF0EA5E9));

    // Penanda rider melaju mulus di ujung jalur aktif.
    final tangent = metric.getTangentForOffset(revealedLen);
    if (tangent != null) {
      final angle = math.atan2(tangent.vector.dy, tangent.vector.dx);
      canvas.save();
      canvas.translate(tangent.position.dx, tangent.position.dy);
      canvas.rotate(angle);
      canvas.drawCircle(
        Offset.zero,
        11,
        Paint()..color = const Color(0xFFA3E635).withValues(alpha: 0.42),
      );
      canvas.drawCircle(Offset.zero, 6.5, Paint()..color = Colors.white);
      canvas.drawCircle(
        const Offset(2.5, 0),
        2.6,
        Paint()..color = const Color(0xFF15803D),
      );
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(covariant _SplashRoutePainter oldDelegate) {
    return oldDelegate.progress != progress || oldDelegate.rawTime != rawTime;
  }
}
