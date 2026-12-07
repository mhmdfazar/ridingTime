import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'controllers/navigation_controller.dart';
import 'core/theme/app_theme.dart';
import 'models/ride_state.dart';
import 'screens/dashboard_screen.dart';
import 'screens/history_screen.dart';
import 'screens/home_screen.dart';
import 'screens/search_screen.dart';
import 'screens/settings_screen.dart';
import 'screens/splash_screen.dart';
import 'widgets/common/floating_glass_navbar.dart';

enum _SplashStage { loading, revealing, completed }

/// Root widget aplikasi ridingTime yang mengelola animasi splash intro,
/// transisi Circular Iris Reveal ke dashboard awal saat loading selesai,
/// state tema, serta transisi koreografis ke Dashboard Peta Rute A*.
class RidingTimeApp extends StatefulWidget {
  const RidingTimeApp({
    super.key,
    this.controller,
    this.showSplash = true,
  });

  /// Opsional untuk injeksi pengendali saat pengujian widget.
  final NavigationController? controller;

  /// Menentukan apakah animasi pembuka [SplashIntroScreen] ditampilkan di awal.
  final bool showSplash;

  @override
  State<RidingTimeApp> createState() => _RidingTimeAppState();
}

class _RidingTimeAppState extends State<RidingTimeApp>
    with SingleTickerProviderStateMixin {
  late final NavigationController _controller;
  late final bool _ownsController;
  late final AnimationController _revealController;
  late final Animation<double> _revealCurve;
  final GlobalKey _mainStageKey = GlobalKey();

  late _SplashStage _splashStage;
  Offset? _irisOrigin;
  int _lastTabIndex = 0;
  double _tabSlideDir = 1.0;

  int _tabOrder(AppViewTab tab) {
    return switch (tab) {
      AppViewTab.home => 0,
      AppViewTab.search => 1,
      AppViewTab.mapDashboard => 2,
      AppViewTab.history => 3,
      AppViewTab.settings => 4,
    };
  }

  void _trackTabDirection() {
    final nextIdx = _tabOrder(_controller.currentTab);
    if (nextIdx != _lastTabIndex) {
      _tabSlideDir = nextIdx > _lastTabIndex ? 1.0 : -1.0;
      _lastTabIndex = nextIdx;
    }
  }

  @override
  void initState() {
    super.initState();
    _ownsController = widget.controller == null;
    _controller = widget.controller ?? NavigationController();
    _lastTabIndex = _tabOrder(_controller.currentTab);
    _controller.addListener(_trackTabDirection);
    _splashStage = widget.showSplash
        ? _SplashStage.loading
        : _SplashStage.completed;

    _revealController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 780),
    );
    _revealCurve = CurvedAnimation(
      parent: _revealController,
      curve: Curves.easeInOutCubic,
    );
    _revealController.addStatusListener((status) {
      if (status == AnimationStatus.completed &&
          _splashStage == _SplashStage.revealing &&
          mounted) {
        setState(() {
          _splashStage = _SplashStage.completed;
        });
      }
    });
  }

  @override
  void dispose() {
    _controller.removeListener(_trackTabDirection);
    _revealController.dispose();
    if (_ownsController) {
      _controller.dispose();
    }
    super.dispose();
  }

  void _startIrisReveal(Offset? badgeOrigin) {
    if (_splashStage != _SplashStage.loading || !mounted) return;
    setState(() {
      _irisOrigin = badgeOrigin;
      _splashStage = _SplashStage.revealing;
    });
    _revealController.forward(from: 0.0);
  }

  double _computeMaxIrisRadius(Offset origin, Size size) {
    final corners = [
      Offset.zero,
      Offset(size.width, 0),
      Offset(0, size.height),
      Offset(size.width, size.height),
    ];
    double maxDist = 0.0;
    for (final corner in corners) {
      final d = (corner - origin).distance;
      if (d > maxDist) maxDist = d;
    }
    return maxDist + 28.0;
  }

  Widget _buildMainStage() {
    final Widget tabScreen = switch (_controller.currentTab) {
      AppViewTab.home => HomeScreen(
        key: const ValueKey('home_screen'),
        controller: _controller,
      ),
      AppViewTab.search => SearchScreen(
        key: const ValueKey('search_screen'),
        controller: _controller,
      ),
      AppViewTab.mapDashboard => DashboardScreen(
        key: const ValueKey('dashboard_screen'),
        controller: _controller,
      ),
      AppViewTab.history => HistoryScreen(
        key: const ValueKey('history_screen'),
        controller: _controller,
      ),
      AppViewTab.settings => SettingsScreen(
        key: const ValueKey('settings_screen'),
        controller: _controller,
      ),
    };

    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final activeKey = tabScreen.key;
    final dir = _tabSlideDir;
    final showBottomNavbar = _controller.currentTab != AppViewTab.mapDashboard;

    return KeyedSubtree(
      key: _mainStageKey,
      child: Stack(
        fit: StackFit.expand,
        children: [
          AnimatedSwitcher(
            duration: reduceMotion
                ? Duration.zero
                : const Duration(milliseconds: 360),
            switchInCurve: Curves.easeOutCubic,
            switchOutCurve: Curves.easeInCubic,
            transitionBuilder: (child, animation) {
              if (reduceMotion) return child;
              final isIncoming = child.key == activeKey;
              final offsetTween = Tween<Offset>(
                begin: Offset(isIncoming ? dir * 0.16 : -dir * 0.12, 0.0),
                end: Offset.zero,
              ).animate(animation);
              return FadeTransition(
                opacity: animation,
                child: SlideTransition(
                  position: offsetTween,
                  child: child,
                ),
              );
            },
            child: tabScreen,
          ),
          if (showBottomNavbar)
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: FloatingGlassNavbar(controller: _controller),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final Widget homeWidget;
        if (_splashStage == _SplashStage.completed) {
          homeWidget = _buildMainStage();
        } else {
          final mainStage = _splashStage == _SplashStage.revealing
              ? _buildMainStage()
              : null;

          homeWidget = LayoutBuilder(
            builder: (context, constraints) {
              return Stack(
                fit: StackFit.expand,
                children: [
                  AnimatedBuilder(
                    animation: _revealCurve,
                    builder: (context, splashChild) {
                      final t = _splashStage == _SplashStage.revealing
                          ? _revealCurve.value
                          : 0.0;
                      return Transform.scale(
                        scale: 1.0 + t * 0.07,
                        child: Opacity(
                          opacity: (1.0 - t * 0.45).clamp(0.0, 1.0),
                          child: splashChild,
                        ),
                      );
                    },
                    child: IgnorePointer(
                      ignoring: _splashStage == _SplashStage.revealing,
                      child: SplashIntroScreen(
                        key: const ValueKey('splash_screen'),
                        onCompletedWithOrigin: _startIrisReveal,
                      ),
                    ),
                  ),
                  if (mainStage != null)
                    AnimatedBuilder(
                      animation: _revealCurve,
                      builder: (context, child) {
                        final t = _revealCurve.value;
                        final size = Size(
                          constraints.maxWidth,
                          constraints.maxHeight,
                        );
                        final origin =
                            _irisOrigin ??
                            Offset(size.width / 2, size.height * 0.36);
                        final maxRadius = _computeMaxIrisRadius(origin, size);
                        final currentRadius =
                            24.0 + math.max(0.0, maxRadius - 24.0) * t;

                        return Stack(
                          fit: StackFit.expand,
                          children: [
                            ClipPath(
                              clipper: _CircularIrisClipper(
                                center: origin,
                                radius: currentRadius,
                              ),
                              child: Transform.scale(
                                scale: 0.93 + 0.07 * t,
                                alignment: Alignment.center,
                                child: child,
                              ),
                            ),
                            IgnorePointer(
                              child: CustomPaint(
                                size: size,
                                painter: _IrisShockwavePainter(
                                  center: origin,
                                  radius: currentRadius,
                                  progress: t,
                                ),
                              ),
                            ),
                          ],
                        );
                      },
                      child: mainStage,
                    ),
                ],
              );
            },
          );
        }

        return MaterialApp(
          title: 'ridingTime: Navigasi Rider & Rute A*',
          debugShowCheckedModeBanner: false,
          theme: AppTheme.light(),
          darkTheme: AppTheme.dark(),
          themeMode: _controller.themeMode,
          themeAnimationDuration: const Duration(milliseconds: 420),
          themeAnimationCurve: Curves.easeOutCubic,
          home: homeWidget,
        );
      },
    );
  }
}

class _CircularIrisClipper extends CustomClipper<Path> {
  const _CircularIrisClipper({
    required this.center,
    required this.radius,
  });

  final Offset center;
  final double radius;

  @override
  Path getClip(Size size) {
    return Path()
      ..addOval(Rect.fromCircle(center: center, radius: radius));
  }

  @override
  bool shouldReclip(covariant _CircularIrisClipper oldClipper) {
    return oldClipper.center != center || oldClipper.radius != radius;
  }
}

class _IrisShockwavePainter extends CustomPainter {
  const _IrisShockwavePainter({
    required this.center,
    required this.radius,
    required this.progress,
  });

  final Offset center;
  final double radius;
  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    final fade = (1.0 - math.pow(progress, 1.8)).clamp(0.0, 1.0);
    if (fade <= 0.01) return;

    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..color = const Color(0xFF014BAA).withValues(alpha: 0.44 * fade)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 18.0 * (1.0 - progress * 0.45),
    );
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..color = Colors.white.withValues(alpha: 0.72 * fade)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.6,
    );
  }

  @override
  bool shouldRepaint(covariant _IrisShockwavePainter oldDelegate) {
    return oldDelegate.center != center ||
        oldDelegate.radius != radius ||
        oldDelegate.progress != progress;
  }
}
