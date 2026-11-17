import 'package:material_ui/material_ui.dart';

import '../controllers/navigation_controller.dart';
import '../core/theme/app_theme.dart';
import '../widgets/dashboard/live_ride_card.dart';
import '../widgets/dashboard/metrics_panel.dart';
import '../widgets/dashboard/route_status_stepper.dart';
import '../widgets/dashboard/top_status_bar.dart';
import '../widgets/dashboard/waypoint_list_panel.dart';
import '../widgets/map/road_map_canvas.dart';

/// Halaman utama dashboard navigasi interaktif dan simulasi rute A* ridingTime.
///
/// Menyesuaikan tata letak secara otomatis untuk layar seluler, tablet, dan desktop,
/// dengan animasi masuk koreografis serta kanvas peta vektor garis luas.
class DashboardScreen extends StatefulWidget {
  const DashboardScreen({
    super.key,
    required this.controller,
  });

  final NavigationController controller;

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _entranceController;
  late final Animation<double> _bodyFade;
  late final Animation<Offset> _bodySlide;

  @override
  void initState() {
    super.initState();
    _entranceController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 520),
    )..forward();
    _bodyFade = CurvedAnimation(
      parent: _entranceController,
      curve: const Interval(0.08, 1.0, curve: Curves.easeOutCubic),
    );
    _bodySlide = Tween<Offset>(
      begin: const Offset(0.0, 0.024),
      end: Offset.zero,
    ).animate(
      CurvedAnimation(
        parent: _entranceController,
        curve: Curves.easeOutCubic,
      ),
    );
  }

  @override
  void dispose() {
    _entranceController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final controller = widget.controller;

    return Scaffold(
      backgroundColor: palette.canvasBg,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final width = constraints.maxWidth;
            final height = constraints.maxHeight;
            final isCompact = width < 720;
            final isMedium = width >= 720 && width < 1140;

            return Stack(
              children: [
                Positioned.fill(
                  child: FadeTransition(
                    opacity: _bodyFade,
                    child: SlideTransition(
                      position: _bodySlide,
                      child: isCompact
                          ? _MobileLayout(
                              controller: controller,
                              availableHeight: height,
                            )
                          : isMedium
                          ? _TabletLayout(controller: controller)
                          : _DesktopLayout(controller: controller),
                    ),
                  ),
                ),
                Positioned(
                  top: 0,
                  left: 0,
                  right: 0,
                  child: FadeTransition(
                    opacity: _entranceController,
                    child: TopStatusBar(
                      controller: controller,
                      isCompact: isCompact,
                      isMedium: isMedium,
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _DesktopLayout extends StatelessWidget {
  const _DesktopLayout({required this.controller});

  final NavigationController controller;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 78),
            child: SizedBox(
              width: 286,
              child: WaypointListPanel(controller: controller),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              children: [
                Expanded(
                  child: RoadMapCanvas(
                    controller: controller,
                    topOverlayInset: 78,
                  ),
                ),
                const SizedBox(height: 12),
                MetricsPanel(controller: controller),
              ],
            ),
          ),
          const SizedBox(width: 14),
          Padding(
            padding: const EdgeInsets.only(top: 78),
            child: SizedBox(
              width: 342,
              child: SingleChildScrollView(
                child: Column(
                  children: [
                    LiveRideCard(controller: controller),
                    const SizedBox(height: 12),
                    RouteStatusStepper(controller: controller),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _TabletLayout extends StatelessWidget {
  const _TabletLayout({required this.controller});

  final NavigationController controller;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: Column(
              children: [
                Expanded(
                  child: RoadMapCanvas(
                    controller: controller,
                    topOverlayInset: 78,
                  ),
                ),
                const SizedBox(height: 10),
                WaypointQuickStrip(controller: controller),
                const SizedBox(height: 10),
                MetricsPanel(controller: controller),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Padding(
            padding: const EdgeInsets.only(top: 78),
            child: SizedBox(
              width: 312,
              child: SingleChildScrollView(
                child: Column(
                  children: [
                    LiveRideCard(controller: controller),
                    const SizedBox(height: 12),
                    RouteStatusStepper(controller: controller),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _MobileLayout extends StatelessWidget {
  const _MobileLayout({
    required this.controller,
    required this.availableHeight,
  });

  final NavigationController controller;
  final double availableHeight;

  @override
  Widget build(BuildContext context) {
    final bool shortViewport = availableHeight < 560;

    if (shortViewport) {
      return SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(12, 126, 12, 14),
        child: Column(
          children: [
            SizedBox(
              height: 290,
              child: RoadMapCanvas(controller: controller, isCompact: true),
            ),
            const SizedBox(height: 10),
            WaypointQuickStrip(controller: controller),
            const SizedBox(height: 10),
            LiveRideCard(controller: controller, isCompact: true),
            const SizedBox(height: 10),
            MetricsPanel(controller: controller, isCompact: true),
            const SizedBox(height: 10),
            RouteStatusStepper(controller: controller),
          ],
        ),
      );
    }

    return Column(
      children: [
        Expanded(
          flex: 54,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
            child: RoadMapCanvas(
              controller: controller,
              isCompact: true,
              topOverlayInset: 116,
            ),
          ),
        ),
        Expanded(
          flex: 46,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(12, 2, 12, 16),
            child: Column(
              children: [
                WaypointQuickStrip(controller: controller),
                const SizedBox(height: 10),
                LiveRideCard(controller: controller, isCompact: true),
                const SizedBox(height: 10),
                MetricsPanel(controller: controller, isCompact: true),
                const SizedBox(height: 10),
                RouteStatusStepper(controller: controller),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
