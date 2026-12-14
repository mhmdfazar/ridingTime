import 'package:material_ui/material_ui.dart';

import '../controllers/navigation_controller.dart';
import '../core/theme/app_theme.dart';
import '../models/ride_state.dart';
import '../widgets/dashboard/astar_formula_panel.dart';
import '../widgets/dashboard/live_ride_card.dart';
import '../widgets/dashboard/metrics_panel.dart';
import '../widgets/dashboard/route_analysis_section.dart';
import '../widgets/dashboard/route_status_stepper.dart';
import '../widgets/dashboard/top_status_bar.dart';
import '../widgets/dashboard/waypoint_list_panel.dart';
import '../widgets/map/road_map_canvas.dart';

/// Halaman utama dashboard navigasi interaktif dan simulasi rute A* ridingTime.
/// Mendukung dua mode terintegrasi: Peta Kota Jakarta (pencarian A* diperlambat
/// + rumus f=g+h) dan Graf Penyelesaian A* (Titik U -> Titik O, 15 langkah).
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
        child: AnimatedBuilder(
          animation: controller,
          builder: (context, _) {
            return LayoutBuilder(
              builder: (context, constraints) {
                final width = constraints.maxWidth;
                final height = constraints.maxHeight;
                final isCompact = width < 720;
                final isMedium = width >= 720 && width < 1140;
                final isGraphMode =
                    controller.mapViewMode == MapViewMode.astarGraphUO;

                final Widget mainBody = isGraphMode
                    ? DynamicAStarGraphDashboard(
                        key: const ValueKey('dynamic_astar_graph_mode'),
                        controller: controller,
                        isCompact: isCompact,
                        isMedium: isMedium,
                      )
                    : KeyedSubtree(
                        key: const ValueKey('city_map_mode'),
                        child: isCompact
                            ? _MobileLayout(
                                controller: controller,
                                availableHeight: height,
                              )
                            : isMedium
                            ? _TabletLayout(controller: controller)
                            : _DesktopLayout(controller: controller),
                      );

                return Stack(
                  children: [
                    Positioned.fill(
                      child: FadeTransition(
                        opacity: _bodyFade,
                        child: SlideTransition(
                          position: _bodySlide,
                          child: AnimatedSwitcher(
                            duration: const Duration(milliseconds: 280),
                            child: mainBody,
                          ),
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
              width: 346,
              child: SingleChildScrollView(
                child: Column(
                  children: [
                    LiveRideCard(controller: controller),
                    if (controller.showFormulaPanel) ...[
                      const SizedBox(height: 12),
                      AStarFormulaSummaryCard(controller: controller),
                    ],
                    const SizedBox(height: 12),
                    RouteDecisionAnalysisSection(controller: controller),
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
              width: 316,
              child: SingleChildScrollView(
                child: Column(
                  children: [
                    LiveRideCard(controller: controller),
                    if (controller.showFormulaPanel) ...[
                      const SizedBox(height: 12),
                      AStarFormulaSummaryCard(
                        controller: controller,
                        isCompact: true,
                      ),
                    ],
                    const SizedBox(height: 12),
                    RouteDecisionAnalysisSection(
                      controller: controller,
                      isCompact: true,
                    ),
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
    final palette = context.palette;
    final bool shortViewport = availableHeight < 560;
    final double minFraction = shortViewport ? 0.18 : 0.13;
    final double initialFraction = shortViewport ? 0.36 : 0.34;
    final double bottomLegendInset = (availableHeight * minFraction)
        .clamp(78.0, 128.0);

    return Stack(
      children: [
        // Peta Kota Full-Screen & Lega dari tepi ke tepi di layar mobile
        Positioned.fill(
          child: RoadMapCanvas(
            controller: controller,
            isCompact: true,
            fullBleed: true,
            topOverlayInset: 174,
            bottomOverlayInset: bottomLegendInset,
          ),
        ),
        // Panel Bawah yang Dapat Digeser ke Bawah & ke Atas (Draggable Sheet)
        DraggableScrollableSheet(
          initialChildSize: initialFraction,
          minChildSize: minFraction,
          maxChildSize: 0.85,
          snap: true,
          snapSizes: [minFraction, initialFraction, 0.85],
          builder: (context, scrollController) {
            return Container(
              decoration: BoxDecoration(
                color: palette.canvasBg,
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(26),
                ),
                border: Border(
                  top: BorderSide(
                    color: palette.cardBorder.withValues(alpha: 0.85),
                    width: 1.0,
                  ),
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(
                      alpha: palette.isDark ? 0.44 : 0.14,
                    ),
                    blurRadius: 24,
                    offset: const Offset(0, -6),
                  ),
                ],
              ),
              clipBehavior: Clip.antiAlias,
              child: ListView(
                controller: scrollController,
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 22),
                children: [
                  // Pegangan geser (drag handle) + petunjuk singkat
                  Center(
                    child: Container(
                      width: 44,
                      height: 5,
                      margin: const EdgeInsets.only(bottom: 8),
                      decoration: BoxDecoration(
                        color: palette.textMuted.withValues(alpha: 0.38),
                        borderRadius: BorderRadius.circular(RidingRadius.pill),
                      ),
                    ),
                  ),
                  WaypointQuickStrip(controller: controller),
                  const SizedBox(height: 10),
                  LiveRideCard(controller: controller, isCompact: true),
                  if (controller.showFormulaPanel) ...[
                    const SizedBox(height: 10),
                    AStarFormulaSummaryCard(
                      controller: controller,
                      isCompact: true,
                    ),
                  ],
                  const SizedBox(height: 10),
                  RouteDecisionAnalysisSection(
                    controller: controller,
                    isCompact: true,
                  ),
                  const SizedBox(height: 10),
                  MetricsPanel(controller: controller, isCompact: true),
                  const SizedBox(height: 10),
                  RouteStatusStepper(controller: controller),
                ],
              ),
            );
          },
        ),
      ],
    );
  }
}
