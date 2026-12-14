import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../controllers/navigation_controller.dart';
import '../core/theme/app_theme.dart';
import '../models/ride_state.dart';
import '../models/road_network.dart';
import '../models/waypoint.dart';
import '../widgets/common/animated_theme_toggle.dart';
import '../widgets/common/floating_glass_navbar.dart';
import '../widgets/common/glow_button.dart';
import '../widgets/common/top_toast.dart';
import '../widgets/dashboard/astar_explanation_sheet.dart';

/// Tampilan awal (Beranda) aplikasi ridingTime dengan desain header modern
/// Royal Blue, sapaan "Mau riding kemana hari ini?", serta kartu hero
/// mengambang keluar garis ("sedikit keluar garis") di atas kanvas Warm Ivory.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, required this.controller});

  final NavigationController controller;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _entranceController;

  @override
  void initState() {
    super.initState();
    _entranceController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 820),
    )..forward();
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
    final bottomReserve = FloatingGlassNavbar.reservedBottomSpace(context);

    return Scaffold(
      backgroundColor: palette.canvasBg,
      body: SafeArea(
        bottom: false,
        child: AnimatedBuilder(
          animation: controller,
          builder: (context, _) {
            return LayoutBuilder(
              builder: (context, constraints) {
                final width = constraints.maxWidth;
                final isWide = width >= 920;
                final isCompact = width < 600;
                final maxContentWidth = isWide ? 1120.0 : width;
                final horizontalPad = isCompact ? 16.0 : 24.0;
                final innerWidth = maxContentWidth - horizontalPad * 2;

                return Align(
                  alignment: Alignment.topCenter,
                  child: SizedBox(
                    width: maxContentWidth,
                    child: SingleChildScrollView(
                      padding: EdgeInsets.only(bottom: bottomReserve),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _StaggerSection(
                            controller: _entranceController,
                            start: 0.0,
                            end: 0.50,
                            child: _ModernBreakoutHeader(
                              controller: controller,
                              isCompact: isCompact,
                              entranceAnimation: _entranceController,
                            ),
                          ),
                          Padding(
                            padding: EdgeInsets.symmetric(
                              horizontal: horizontalPad,
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const SizedBox(height: 18),
                                _StaggerSection(
                                  controller: _entranceController,
                                  start: 0.16,
                                  end: 0.62,
                                  child: _SystemSummaryLedger(
                                    controller: controller,
                                    isCompact: isCompact,
                                  ),
                                ),
                                const SizedBox(height: 24),
                                _StaggerSection(
                                  controller: _entranceController,
                                  start: 0.28,
                                  end: 0.76,
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      _CategorySection(controller: controller),
                                      const SizedBox(height: 20),
                                      _SectionHeader(
                                        title: 'Goal State Populer Serang',
                                        actionLabel:
                                            controller.homeCategoryFilter !=
                                                null
                                            ? 'Tampilkan Semua'
                                            : 'Lihat Peta',
                                        onAction:
                                            controller.homeCategoryFilter !=
                                                null
                                            ? () => controller
                                                  .setHomeCategoryFilter(null)
                                            : () => controller.setTab(
                                                AppViewTab.mapDashboard,
                                              ),
                                      ),
                                      const SizedBox(height: 12),
                                      _WaypointDirectoryGrid(
                                        controller: controller,
                                        width: innerWidth,
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(height: 26),
                                _StaggerSection(
                                  controller: _entranceController,
                                  start: 0.44,
                                  end: 1.0,
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      const _SectionHeader(
                                        title: 'Mode Simulasi & Peta',
                                      ),
                                      const SizedBox(height: 12),
                                      _HighlightModesRow(
                                        controller: controller,
                                        isCompact: isCompact,
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            );
          },
        ),
      ),
    );
  }
}

class _StaggerSection extends StatelessWidget {
  const _StaggerSection({
    required this.controller,
    required this.start,
    required this.end,
    required this.child,
  });

  final Animation<double> controller;
  final double start;
  final double end;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) {
      return child;
    }
    final curved = CurvedAnimation(
      parent: controller,
      curve: Interval(start, end, curve: Curves.easeOutCubic),
    );
    return AnimatedBuilder(
      animation: curved,
      builder: (context, childWidget) {
        final t = curved.value;
        return Opacity(
          opacity: t,
          child: Transform.translate(
            offset: Offset(0, (1.0 - t) * 20.0),
            child: childWidget,
          ),
        );
      },
      child: child,
    );
  }
}

/// Header modern dengan latar gradien Royal Blue dan kartu hero gelap yang
/// menonjol keluar 34px melewati garis bawah header ("sedikit keluar garis").
class _ModernBreakoutHeader extends StatelessWidget {
  const _ModernBreakoutHeader({
    required this.controller,
    required this.isCompact,
    required this.entranceAnimation,
  });

  final NavigationController controller;
  final bool isCompact;
  final Animation<double> entranceAnimation;

  int _countAlerts() {
    int count = 0;
    for (final edge in controller.map.edges) {
      if (edge.traffic == RoadTraffic.blocked ||
          edge.traffic == RoadTraffic.padat) {
        count++;
      }
    }
    return count;
  }

  void _openNotificationsSheet(BuildContext context) {
    final palette = context.palette;
    final alertEdges = controller.map.edges
        .where(
          (e) =>
              e.traffic == RoadTraffic.blocked ||
              e.traffic == RoadTraffic.padat,
        )
        .take(5)
        .toList(growable: false);

    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) {
        return _HomeModalShell(
          header: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: palette.brandPrimary.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(RidingRadius.control),
                ),
                child: Icon(
                  Icons.notifications_active_rounded,
                  size: 20,
                  color: palette.brandPrimary,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Notifikasi Lalu Lintas & Rute',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(ctx).textTheme.titleLarge?.copyWith(
                        fontSize: 16,
                      ),
                    ),
                    Text(
                      'Pembaruan kondisi jalan dari mesin perutean A*',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(ctx).textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              IconButton(
                onPressed: () => Navigator.of(ctx).pop(),
                tooltip: 'Tutup',
                icon: Icon(
                  Icons.close_rounded,
                  color: palette.textSecondary,
                ),
              ),
            ],
          ),
          bodyChildren: [
            if (alertEdges.isEmpty)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: palette.cardAltBg,
                  borderRadius: BorderRadius.circular(RidingRadius.card),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.check_circle_outline_rounded,
                      color: palette.statusSuccess,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        'Semua ruas terpantau lancar. Tidak ada penutupan jalan saat ini.',
                        style: Theme.of(ctx).textTheme.bodyMedium,
                      ),
                    ),
                  ],
                ),
              )
            else
              for (final edge in alertEdges)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: InkWell(
                    onTap: () {
                      Navigator.of(ctx).pop();
                      controller.setTab(AppViewTab.mapDashboard);
                    },
                    borderRadius: BorderRadius.circular(RidingRadius.card),
                    child: Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: palette.cardAltBg,
                        borderRadius: BorderRadius.circular(RidingRadius.card),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            edge.traffic == RoadTraffic.blocked
                                ? Icons.block_rounded
                                : Icons.traffic_rounded,
                            size: 18,
                            color: edge.traffic == RoadTraffic.blocked
                                ? palette.statusDanger
                                : palette.statusWarning,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  edge.roadName,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: Theme.of(ctx).textTheme.titleSmall,
                                ),
                                Text(
                                  edge.traffic == RoadTraffic.blocked
                                      ? 'Ruas ditutup sementara, jalur alternatif disiapkan'
                                      : 'Terpantau padat merayap, cek rute tercepat',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: Theme.of(ctx).textTheme.bodySmall,
                                ),
                              ],
                            ),
                          ),
                          Icon(
                            Icons.chevron_right_rounded,
                            size: 18,
                            color: palette.textMuted,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
            const SizedBox(height: 6),
            GlowActionButton(
              label: 'Pantau di Peta Langsung',
              icon: Icons.map_rounded,
              backgroundColor: palette.brandPrimary,
              foregroundColor: palette.onBrandPrimary,
              enableGlow: false,
              borderRadius: const BorderRadius.all(
                Radius.circular(RidingRadius.pill),
              ),
              expandWidth: true,
              onPressed: () {
                Navigator.of(ctx).pop();
                controller.setTab(AppViewTab.mapDashboard);
              },
            ),
          ],
        );
      },
    );
  }

  void _openQuickOriginSheet(BuildContext context) {
    final palette = context.palette;
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) {
        return _HomeModalShell(
          header: Row(
            children: [
              Expanded(
                child: Text(
                  'Pilih Goal State Cepat',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(ctx).textTheme.titleLarge?.copyWith(
                    fontSize: 16.5,
                  ),
                ),
              ),
              IconButton(
                onPressed: () => Navigator.of(ctx).pop(),
                tooltip: 'Tutup',
                icon: Icon(
                  Icons.close_rounded,
                  color: palette.textSecondary,
                ),
              ),
            ],
          ),
          bodyChildren: [
            for (final wp in controller.waypoints.take(4))
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: InkWell(
                  onTap: () {
                    Navigator.of(ctx).pop();
                    controller.openWaypointInMap(wp);
                  },
                  borderRadius: BorderRadius.circular(RidingRadius.card),
                  child: Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: palette.cardAltBg,
                      borderRadius: BorderRadius.circular(RidingRadius.card),
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 36,
                          height: 36,
                          decoration: BoxDecoration(
                            color: palette.brandPrimary.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(
                              RidingRadius.control,
                            ),
                          ),
                          child: Icon(
                            wp.icon,
                            size: 18,
                            color: palette.brandPrimary,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                wp.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(ctx).textTheme.titleSmall,
                              ),
                              Text(
                                wp.district,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(ctx).textTheme.bodySmall,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final currentOriginName =
        controller.map.nodeById(controller.riderOriginNodeId)?.label ??
        'Alun-Alun Kota Serang';
    final alertCount = _countAlerts();
    final isDark = palette.isDark;

    final List<Color> headerGradient = isDark
        ? const [Color(0xFF052659), Color(0xFF031733)]
        : const [Color(0xFF014BAA), Color(0xFF052659)];

    final List<Color> heroCardGradient = isDark
        ? const [Color(0xFF062A60), Color(0xFF021024)]
        : const [Color(0xFF04204D), Color(0xFF021024)];

    const Color onHeaderPrimary = Colors.white;
    const Color onHeaderSecondary = Color(0xFFC1E8FF);

    final double sideMargin = isCompact ? 0 : 24;
    final double innerPad = isCompact ? 16 : 26;
    const double breakoutOverlap = 34.0;

    return Padding(
      padding: EdgeInsets.fromLTRB(sideMargin, isCompact ? 0 : 14, sideMargin, 0),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          // Latar Royal Blue yang berhenti 34px di atas tepi bawah kartu hero
          // sehingga kartu hero tampak mengambang & sedikit keluar garis modern.
          Positioned.fill(
            bottom: breakoutOverlap,
            child: ClipRRect(
              borderRadius: isCompact
                  ? const BorderRadius.vertical(
                      bottom: Radius.circular(32),
                    )
                  : BorderRadius.circular(32),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: headerGradient,
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                ),
                child: Stack(
                  children: [
                    Positioned(
                      right: -42,
                      top: -48,
                      child: Container(
                        width: 190,
                        height: 190,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: const Color(0xFFC1E8FF).withValues(alpha: 0.08),
                        ),
                      ),
                    ),
                    Positioned(
                      left: -36,
                      bottom: -36,
                      child: Container(
                        width: 140,
                        height: 140,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: const Color(0xFF7DA0CA).withValues(alpha: 0.09),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),

          // Konten Header + Kartu Hero Keluar Garis
          Padding(
            padding: EdgeInsets.fromLTRB(innerPad, 16, innerPad, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Baris Identitas Rider & Aksi Kanan
                Row(
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: palette.iceBlue,
                        shape: BoxShape.circle,
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        controller.rider.initials,
                        style: Theme.of(context).textTheme.titleSmall?.copyWith(
                          fontFamily: 'Syne',
                          color: palette.midnightNavy,
                          fontSize: 14,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Semantics(
                        button: true,
                        label: 'Ubah lokasi keberangkatan $currentOriginName',
                        child: InkWell(
                          onTap: () => _openQuickOriginSheet(context),
                          borderRadius: BorderRadius.circular(
                            RidingRadius.control,
                          ),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              vertical: 4,
                              horizontal: 4,
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    const Icon(
                                      Icons.location_on_rounded,
                                      size: 13,
                                      color: onHeaderSecondary,
                                    ),
                                    const SizedBox(width: 4),
                                    Expanded(
                                      child: Text(
                                        'Lokasi Rider',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: Theme.of(context)
                                            .textTheme
                                            .bodySmall
                                            ?.copyWith(
                                              fontWeight: FontWeight.w700,
                                              color: onHeaderSecondary,
                                            ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 1),
                                Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Flexible(
                                      child: Text(
                                        '$currentOriginName, Serang',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: Theme.of(context)
                                            .textTheme
                                            .titleMedium
                                            ?.copyWith(
                                              fontSize: 14.5,
                                              fontWeight: FontWeight.w700,
                                              color: onHeaderPrimary,
                                            ),
                                      ),
                                    ),
                                    const SizedBox(width: 2),
                                    const Icon(
                                      Icons.keyboard_arrow_down_rounded,
                                      size: 19,
                                      color: onHeaderPrimary,
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    AnimatedThemeToggleButton(
                      isDarkMode: controller.isDarkMode,
                      onToggle: controller.toggleThemeMode,
                      onGradientHeader: true,
                      size: 44,
                      iconSize: 20,
                    ),
                    const SizedBox(width: 8),
                    _NotificationBellButton(
                      badgeCount: alertCount,
                      isDark: isDark,
                      iconColor: onHeaderPrimary,
                      onTap: () => _openNotificationsSheet(context),
                    ),
                  ],
                ),

                const SizedBox(height: 18),

                // Sapaan Utama: "Mau riding kemana hari ini?" dengan font BricolageGrotesque modern
                Text(
                  'Mau riding kemana hari ini?',
                  style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                    fontFamily: 'BricolageGrotesque',
                    fontFamilyFallback: const ['SpaceGrotesk', 'Outfit'],
                    fontSize: isCompact ? 23.5 : 30,
                    fontWeight: FontWeight.w800,
                    height: 1.14,
                    letterSpacing: -0.65,
                    color: onHeaderPrimary,
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  'Peta asli Kota & Kab. Serang dengan evaluasi A* Haversine ke Goal State.',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    fontSize: isCompact ? 12.5 : 13.5,
                    color: onHeaderSecondary,
                  ),
                ),

                const SizedBox(height: 16),

                // Kartu Hero Modern Mengambang & Sedikit Keluar Garis Header
                Container(
                  padding: EdgeInsets.all(isCompact ? 16 : 22),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: heroCardGradient,
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.circular(26),
                    border: Border.all(
                      color: palette.iceBlue.withValues(
                        alpha: isDark ? 0.22 : 0.34,
                      ),
                      width: 1.2,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: const Color(0xFF014BAA).withValues(
                          alpha: isDark ? 0.36 : 0.24,
                        ),
                        blurRadius: 28,
                        offset: const Offset(0, 14),
                      ),
                    ],
                  ),
                  child: Row(
                    children: [
                      if (!isCompact || MediaQuery.sizeOf(context).width >= 350)
                        Padding(
                          padding: const EdgeInsets.only(right: 14),
                          child: _AnimatedHeroRiderArt(
                            width: isCompact ? 102 : 150,
                            height: isCompact ? 88 : 112,
                            isDark: isDark,
                            entranceAnimation: entranceAnimation,
                            onTap: () =>
                                controller.setTab(AppViewTab.mapDashboard),
                          ),
                        ),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 9,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: palette.iceBlue.withValues(alpha: 0.16),
                                borderRadius: BorderRadius.circular(
                                  RidingRadius.pill,
                                ),
                              ),
                              child: Text(
                                'MESIN RUTE A* · f(n) = g(n) + h(n)',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context)
                                    .textTheme
                                    .bodySmall
                                    ?.copyWith(
                                      fontSize: 10,
                                      fontWeight: FontWeight.w800,
                                      letterSpacing: 0.4,
                                      color: palette.iceBlue,
                                    ),
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              'Jalur tercepat dengan perhitungan langkah demi langkah.',
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context)
                                  .textTheme
                                  .titleMedium
                                  ?.copyWith(
                                    fontFamily: 'BricolageGrotesque',
                                    fontSize: isCompact ? 15.5 : 19,
                                    height: 1.18,
                                    color: onHeaderPrimary,
                                  ),
                            ),
                            const SizedBox(height: 12),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                GlowActionButton(
                                  label: 'Buka Peta Navigasi',
                                  icon: Icons.explore_rounded,
                                  backgroundColor: palette.iceBlue,
                                  foregroundColor: palette.midnightNavy,
                                  glowColor: palette.iceBlue,
                                  enableGlow: true,
                                  elevationGlow: 0.65,
                                  borderRadius: const BorderRadius.all(
                                    Radius.circular(RidingRadius.pill),
                                  ),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 15,
                                    vertical: 10,
                                  ),
                                  textStyle: Theme.of(context)
                                      .textTheme
                                      .labelLarge
                                      ?.copyWith(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w700,
                                      ),
                                  iconSize: 16,
                                  onPressed: () => controller
                                      .setTab(AppViewTab.mapDashboard),
                                ),
                                OutlinedButton.icon(
                                  onPressed: controller.openAStarUOGraph,
                                  style: OutlinedButton.styleFrom(
                                    foregroundColor: palette.iceBlue,
                                    side: BorderSide(
                                      color: palette.iceBlue.withValues(
                                        alpha: 0.45,
                                      ),
                                    ),
                                    shape: const StadiumBorder(),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 13,
                                      vertical: 10,
                                    ),
                                    minimumSize: const Size(44, 40),
                                  ),
                                  icon: const Icon(
                                    Icons.hub_rounded,
                                    size: 15,
                                  ),
                                  label: const Text(
                                    'Graf Rute A*',
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                                OutlinedButton.icon(
                                  onPressed: () => showAStarExplanationModal(
                                    context,
                                    controller,
                                  ),
                                  style: OutlinedButton.styleFrom(
                                    foregroundColor: palette.iceBlue,
                                    side: BorderSide(
                                      color: palette.iceBlue.withValues(
                                        alpha: 0.45,
                                      ),
                                    ),
                                    shape: const StadiumBorder(),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 13,
                                      vertical: 10,
                                    ),
                                    minimumSize: const Size(44, 40),
                                  ),
                                  icon: const Icon(
                                    Icons.menu_book_rounded,
                                    size: 15,
                                  ),
                                  label: const Text(
                                    'Penjelasan A*',
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _HomeModalShell extends StatelessWidget {
  const _HomeModalShell({
    required this.header,
    required this.bodyChildren,
  });

  final Widget header;
  final List<Widget> bodyChildren;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final maxSheetHeight = MediaQuery.sizeOf(context).height * 0.82;

    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: maxSheetHeight),
      child: Container(
        margin: const EdgeInsets.fromLTRB(14, 0, 14, 18),
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: palette.cardBg,
          borderRadius: BorderRadius.circular(RidingRadius.sheet),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.20),
              blurRadius: 28,
              offset: const Offset(0, 12),
            ),
          ],
        ),
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: palette.textMuted.withValues(alpha: 0.35),
                    borderRadius: BorderRadius.circular(RidingRadius.pill),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              header,
              const SizedBox(height: 14),
              Flexible(
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: bodyChildren,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _NotificationBellButton extends StatefulWidget {
  const _NotificationBellButton({
    required this.badgeCount,
    required this.isDark,
    required this.iconColor,
    required this.onTap,
  });

  final int badgeCount;
  final bool isDark;
  final Color iconColor;
  final VoidCallback onTap;

  @override
  State<_NotificationBellButton> createState() =>
      _NotificationBellButtonState();
}

class _NotificationBellButtonState extends State<_NotificationBellButton> {
  bool _hovered = false;
  bool _pressed = false;
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final animDuration =
        reduceMotion ? Duration.zero : const Duration(milliseconds: 160);

    final bgColor = Colors.white.withValues(
      alpha: widget.isDark
          ? (_hovered ? 0.22 : 0.14)
          : (_hovered ? 0.28 : 0.18),
    );

    return Semantics(
      button: true,
      label: widget.badgeCount > 0
          ? 'Notifikasi lalu lintas, ${widget.badgeCount} peringatan aktif'
          : 'Notifikasi lalu lintas',
      child: Tooltip(
        message: 'Notifikasi Lalu Lintas',
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          onEnter: (_) => setState(() => _hovered = true),
          onExit: (_) => setState(() {
            _hovered = false;
            _pressed = false;
          }),
          child: AnimatedScale(
            scale: reduceMotion
                ? 1.0
                : _pressed
                    ? 0.92
                    : (_hovered ? 1.05 : 1.0),
            duration: animDuration,
            child: AnimatedContainer(
              duration: animDuration,
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: bgColor,
                shape: BoxShape.circle,
                border: _focused
                    ? Border.all(color: widget.iconColor, width: 2.0)
                    : null,
              ),
              child: Material(
                color: Colors.transparent,
                shape: const CircleBorder(),
                child: InkWell(
                  onTap: widget.onTap,
                  onFocusChange: (focused) =>
                      setState(() => _focused = focused),
                  onHighlightChanged: (pressed) =>
                      setState(() => _pressed = pressed),
                  customBorder: const CircleBorder(),
                  child: Stack(
                    clipBehavior: Clip.none,
                    alignment: Alignment.center,
                    children: [
                      Icon(
                        Icons.notifications_none_rounded,
                        size: 21,
                        color: widget.iconColor,
                      ),
                      if (widget.badgeCount > 0)
                        Positioned(
                          top: 8,
                          right: 8,
                          child: Container(
                            width: 10,
                            height: 10,
                            decoration: BoxDecoration(
                              color: palette.statusDanger,
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: Colors.white,
                                width: 1.4,
                              ),
                            ),
                          ),
                        ),
                    ],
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

class _AnimatedHeroRiderArt extends StatefulWidget {
  const _AnimatedHeroRiderArt({
    required this.width,
    required this.height,
    required this.isDark,
    required this.entranceAnimation,
    required this.onTap,
  });

  final double width;
  final double height;
  final bool isDark;
  final Animation<double> entranceAnimation;
  final VoidCallback onTap;

  @override
  State<_AnimatedHeroRiderArt> createState() => _AnimatedHeroRiderArtState();
}

class _AnimatedHeroRiderArtState extends State<_AnimatedHeroRiderArt>
    with SingleTickerProviderStateMixin {
  late final AnimationController _leanController;

  @override
  void initState() {
    super.initState();
    _leanController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 260),
    );
  }

  @override
  void dispose() {
    _leanController.dispose();
    super.dispose();
  }

  void _setActive(bool active) {
    if (MediaQuery.disableAnimationsOf(context)) return;
    if (active) {
      _leanController.forward();
    } else {
      _leanController.reverse();
    }
  }

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final merged = Listenable.merge([
      widget.entranceAnimation,
      _leanController,
    ]);

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => _setActive(true),
      onExit: (_) => _setActive(false),
      child: GestureDetector(
        onTapDown: (_) => _setActive(true),
        onTapUp: (_) {
          _setActive(false);
          widget.onTap();
        },
        onTapCancel: () => _setActive(false),
        child: SizedBox(
          width: widget.width,
          height: widget.height,
          child: AnimatedBuilder(
            animation: merged,
            builder: (context, _) {
              final arrival = reduceMotion
                  ? 1.0
                  : Curves.easeOutCubic.transform(
                      widget.entranceAnimation.value.clamp(0.0, 1.0),
                    );
              final lean = reduceMotion
                  ? 0.0
                  : Curves.easeOutCubic.transform(_leanController.value);
              return CustomPaint(
                painter: _HeroRiderIllustrationPainter(
                  isDark: widget.isDark,
                  arrivalProgress: arrival,
                  leanAmount: lean,
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

class _HeroRiderIllustrationPainter extends CustomPainter {
  const _HeroRiderIllustrationPainter({
    required this.isDark,
    required this.arrivalProgress,
    required this.leanAmount,
  });

  final bool isDark;
  final double arrivalProgress;
  final double leanAmount;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    const ink = Color(0xFF021024);
    const cream = Colors.white;
    const bodyFill = Color(0xFF5483B3);
    const jacketFill = Color(0xFFC1E8FF);
    const visorTint = Color(0xFF021024);
    const helmetShell = Colors.white;

    final buildingPaint = Paint()
      ..color = const Color(0xFFC1E8FF).withValues(alpha: 0.12);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.08, h * 0.28, w * 0.17, h * 0.48),
        const Radius.circular(6),
      ),
      buildingPaint,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.29, h * 0.14, w * 0.21, h * 0.62),
        const Radius.circular(6),
      ),
      buildingPaint,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.56, h * 0.22, w * 0.22, h * 0.54),
        const Radius.circular(6),
      ),
      buildingPaint,
    );

    final roadPath = Path()
      ..moveTo(w * 0.02, h * 0.85)
      ..cubicTo(w * 0.34, h * 0.72, w * 0.68, h * 0.86, w * 0.98, h * 0.78);
    canvas.drawPath(
      roadPath,
      Paint()
        ..color = const Color(0xFF7DA0CA).withValues(alpha: 0.28)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 9
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawPath(
      roadPath,
      Paint()
        ..color = const Color(0xFFC1E8FF)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.4
        ..strokeCap = StrokeCap.round,
    );

    final s = math.min(w / 146.0, h / 110.0);
    final slideX = (1.0 - arrivalProgress) * -18.0 + leanAmount * 3.5;
    final settleY =
        math.sin(arrivalProgress * math.pi) * -2.2 + leanAmount * -1.0;
    final pitch = (1.0 - arrivalProgress) * -0.04 + leanAmount * -0.045;

    canvas.save();
    canvas.translate(w * 0.52 + slideX, h * 0.66 + settleY);
    canvas.scale(s);

    canvas.drawOval(
      Rect.fromCenter(center: const Offset(0, 21), width: 66, height: 7),
      Paint()..color = ink.withValues(alpha: 0.16),
    );

    final slipAlpha =
        ((1.0 - arrivalProgress) * 0.65 + leanAmount * 0.55).clamp(0.0, 0.75);
    if (slipAlpha > 0.05) {
      final slipPaint = Paint()
        ..color = cream.withValues(alpha: slipAlpha)
        ..strokeWidth = 1.8
        ..strokeCap = StrokeCap.round;
      canvas.drawLine(const Offset(-54, -8), const Offset(-38, -8), slipPaint);
      canvas.drawLine(const Offset(-50, -1), const Offset(-36, -1), slipPaint);
      canvas.drawLine(const Offset(-46, 6), const Offset(-34, 6), slipPaint);
    }

    canvas.rotate(pitch);

    final wheelSpin = arrivalProgress * math.pi * 4.0 + leanAmount * 1.4;
    _drawDetailedWheel(
      canvas,
      const Offset(-22, 11.5),
      10.5,
      wheelSpin,
      ink,
      cream,
    );
    _drawDetailedWheel(
      canvas,
      const Offset(24, 11.5),
      10.5,
      wheelSpin,
      ink,
      cream,
    );

    canvas.drawLine(
      const Offset(24, 11.5),
      const Offset(18, -19),
      Paint()
        ..color = ink
        ..strokeWidth = 3.2
        ..strokeCap = StrokeCap.round,
    );
    final frontFender = Path()
      ..moveTo(14, 4)
      ..quadraticBezierTo(24, -4, 34.5, 5)
      ..quadraticBezierTo(25, 2, 14, 4)
      ..close();
    canvas.drawPath(frontFender, Paint()..color = bodyFill);

    final chassis = Path()
      ..moveTo(-34, 6)
      ..cubicTo(-35, -7, -23, -12, -8, -11)
      ..lineTo(5, -7)
      ..cubicTo(11, -7, 15, -15, 17, -25)
      ..quadraticBezierTo(22.5, -26, 24, -18)
      ..cubicTo(25, -9, 27, -2, 29, 7)
      ..cubicTo(21, 3, 14, 5, 11, 10)
      ..lineTo(-11, 10)
      ..cubicTo(-15, 3, -24, 2, -34, 6)
      ..close();
    canvas.drawPath(chassis, Paint()..color = bodyFill);
    canvas.drawPath(
      chassis,
      Paint()
        ..color = cream.withValues(alpha: 0.45)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2,
    );

    canvas.drawArc(
      const Rect.fromLTWH(-29, -8, 18, 12),
      3.1,
      2.3,
      false,
      Paint()
        ..color = cream.withValues(alpha: 0.65)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5
        ..strokeCap = StrokeCap.round,
    );

    const headlightCenter = Offset(24.5, -20.5);
    canvas.drawPath(
      Path()
        ..moveTo(headlightCenter.dx, headlightCenter.dy - 3)
        ..lineTo(
          headlightCenter.dx + 22 + leanAmount * 8,
          headlightCenter.dy - 10,
        )
        ..lineTo(
          headlightCenter.dx + 22 + leanAmount * 8,
          headlightCenter.dy + 6,
        )
        ..lineTo(headlightCenter.dx, headlightCenter.dy + 3)
        ..close(),
      Paint()
        ..color = const Color(
          0xFFC1E8FF,
        ).withValues(alpha: 0.28 + leanAmount * 0.16),
    );
    canvas.drawOval(
      Rect.fromCenter(center: headlightCenter, width: 5.5, height: 7.5),
      Paint()..color = const Color(0xFFC1E8FF),
    );

    canvas.drawLine(
      const Offset(18, -24),
      const Offset(11.5, -26.5),
      Paint()
        ..color = ink
        ..strokeWidth = 3.2
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawCircle(
      const Offset(11, -26.5),
      2.2,
      Paint()..color = cream,
    );

    final saddle = Path()
      ..moveTo(-26, -10.5)
      ..quadraticBezierTo(-15, -14.5, -3, -11.5)
      ..lineTo(-5, -8.5)
      ..lineTo(-24, -8.5)
      ..close();
    canvas.drawPath(saddle, Paint()..color = ink);

    final leg = Path()
      ..moveTo(-14, -10)
      ..quadraticBezierTo(-2, -11, 2, -2)
      ..lineTo(5.5, 7.5)
      ..lineTo(-0.5, 7.5)
      ..quadraticBezierTo(-4, 0, -10, -5)
      ..close();
    canvas.drawPath(leg, Paint()..color = const Color(0xFF052659));
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(-0.5, 5.8, 9.5, 4.0),
        const Radius.circular(2.0),
      ),
      Paint()..color = ink,
    );

    final riderJacket = Path()
      ..moveTo(-16, -11)
      ..cubicTo(-16, -24, -10, -32, -2, -31)
      ..cubicTo(3, -30, 5, -23, 1.5, -16)
      ..quadraticBezierTo(-5, -10, -16, -11)
      ..close();
    canvas.drawPath(riderJacket, Paint()..color = jacketFill);

    canvas.drawOval(
      Rect.fromCenter(
        center: const Offset(-2.5, -31.5),
        width: 7.5,
        height: 3.4,
      ),
      Paint()..color = const Color(0xFF5483B3),
    );

    final armPath = Path()
      ..moveTo(-1, -27)
      ..quadraticBezierTo(3.5, -21, 10.5, -26);
    canvas.drawPath(
      armPath,
      Paint()
        ..color = jacketFill
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4.6
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawCircle(const Offset(11, -26.2), 2.5, Paint()..color = ink);

    canvas.save();
    canvas.translate(-1.5, -39.5);
    canvas.rotate(0.10);
    final helmetPath = Path()
      ..addOval(
        Rect.fromCenter(center: Offset.zero, width: 17.5, height: 15.5),
      );
    canvas.drawPath(helmetPath, Paint()..color = helmetShell);
    canvas.drawPath(
      Path()
        ..moveTo(1.5, -3.8)
        ..quadraticBezierTo(9.2, -3.4, 8.8, 2.2)
        ..quadraticBezierTo(4.0, 2.6, 1.0, 0.8)
        ..close(),
      Paint()..color = visorTint,
    );
    canvas.drawArc(
      const Rect.fromLTWH(-6.2, -5.8, 10, 5),
      3.5,
      1.8,
      false,
      Paint()
        ..color = Colors.white.withValues(alpha: 0.72)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.3
        ..strokeCap = StrokeCap.round,
    );
    canvas.restore();

    canvas.restore();
  }

  void _drawDetailedWheel(
    Canvas canvas,
    Offset center,
    double radius,
    double spin,
    Color tireColor,
    Color rimColor,
  ) {
    canvas.drawCircle(center, radius, Paint()..color = tireColor);
    canvas.drawCircle(center, radius * 0.56, Paint()..color = rimColor);
    final spokePaint = Paint()
      ..color = tireColor.withValues(alpha: 0.72)
      ..strokeWidth = 1.2
      ..strokeCap = StrokeCap.round;
    for (int i = 0; i < 3; i++) {
      final a = spin + (i * math.pi / 3);
      final dx = math.cos(a) * (radius * 0.48);
      final dy = math.sin(a) * (radius * 0.48);
      canvas.drawLine(
        center - Offset(dx, dy),
        center + Offset(dx, dy),
        spokePaint,
      );
    }
    canvas.drawCircle(center, radius * 0.18, Paint()..color = tireColor);
  }

  @override
  bool shouldRepaint(covariant _HeroRiderIllustrationPainter oldDelegate) {
    return oldDelegate.isDark != isDark ||
        oldDelegate.arrivalProgress != arrivalProgress ||
        oldDelegate.leanAmount != leanAmount;
  }
}

class _SystemSummaryLedger extends StatelessWidget {
  const _SystemSummaryLedger({
    required this.controller,
    required this.isCompact,
  });

  final NavigationController controller;
  final bool isCompact;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;

    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: isCompact ? 14 : 20,
        vertical: isCompact ? 12 : 14,
      ),
      decoration: BoxDecoration(
        color: palette.cardBg,
        borderRadius: BorderRadius.circular(RidingRadius.card),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(
              alpha: palette.isDark ? 0.24 : 0.045,
            ),
            blurRadius: 14,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        children: [
          Expanded(
            child: _LedgerMetricCell(
              label: 'Perjalanan Aktif',
              value: '${controller.activeTripsCount} Aktif',
              icon: Icons.sensors_rounded,
              iconColor: controller.activeTripsCount > 0
                  ? palette.statusSuccess
                  : palette.brandPrimary,
              compact: isCompact,
            ),
          ),
          _VerticalLedgerDivider(color: palette.cardBorder),
          Expanded(
            child: _LedgerMetricCell(
              label: 'Total Jarak',
              value:
                  '${controller.activeRouteDistanceKm.toStringAsFixed(2)} km',
              icon: Icons.route_rounded,
              iconColor: palette.brandPrimary,
              compact: isCompact,
            ),
          ),
          _VerticalLedgerDivider(color: palette.cardBorder),
          Expanded(
            child: _LedgerMetricCell(
              label: 'Status Sistem',
              value: controller.systemStatusLabel,
              icon: Icons.verified_rounded,
              iconColor: palette.statusSuccess,
              compact: isCompact,
            ),
          ),
        ],
      ),
    );
  }
}

class _VerticalLedgerDivider extends StatelessWidget {
  const _VerticalLedgerDivider({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 1,
      height: 30,
      margin: const EdgeInsets.symmetric(horizontal: 10),
      color: color,
    );
  }
}

class _LedgerMetricCell extends StatelessWidget {
  const _LedgerMetricCell({
    required this.label,
    required this.value,
    required this.icon,
    required this.iconColor,
    required this.compact,
  });

  final String label;
  final String value;
  final IconData icon;
  final Color iconColor;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        if (!compact) ...[
          Icon(icon, size: 17, color: iconColor),
          const SizedBox(width: 9),
        ],
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  fontSize: compact ? 10.5 : 11.5,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                value,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.titleSmall?.copyWith(
                  fontSize: compact ? 12.5 : 14,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _CategorySection extends StatelessWidget {
  const _CategorySection({required this.controller});

  final NavigationController controller;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final items = <(WaypointCategory?, String, IconData)>[
      (null, 'Semua', Icons.apps_rounded),
      (WaypointCategory.hub, 'Pusat', Icons.location_city_rounded),
      (WaypointCategory.transit, 'Transit', Icons.train_rounded),
      (WaypointCategory.campus, 'Kampus', Icons.school_rounded),
      (WaypointCategory.school, 'Sekolah', Icons.menu_book_rounded),
      (WaypointCategory.hospital, 'Kesehatan', Icons.local_hospital_rounded),
      (WaypointCategory.business, 'Bisnis', Icons.apartment_rounded),
      (WaypointCategory.commercial, 'Niaga', Icons.storefront_rounded),
      (WaypointCategory.logistics, 'Logistik', Icons.local_shipping_rounded),
      (WaypointCategory.park, 'Taman', Icons.park_rounded),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Kategori Goal State',
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const SizedBox(height: 12),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (int i = 0; i < items.length; i++) ...[
                _CategoryChipTile(
                  label: items[i].$2,
                  icon: items[i].$3,
                  selected: controller.homeCategoryFilter == items[i].$1,
                  palette: palette,
                  onTap: () => controller.setHomeCategoryFilter(items[i].$1),
                ),
                if (i < items.length - 1) const SizedBox(width: 10),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _CategoryChipTile extends StatefulWidget {
  const _CategoryChipTile({
    required this.label,
    required this.icon,
    required this.selected,
    required this.palette,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final RidingPalette palette;
  final VoidCallback onTap;

  @override
  State<_CategoryChipTile> createState() => _CategoryChipTileState();
}

class _CategoryChipTileState extends State<_CategoryChipTile> {
  bool _focused = false;
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final palette = widget.palette;
    final selected = widget.selected;
    final bg = selected
        ? palette.brandPrimary
        : (_hovered ? palette.cardAltBg : palette.cardBg);
    final fg = selected ? palette.onBrandPrimary : palette.textPrimary;

    return Semantics(
      button: true,
      selected: selected,
      label: 'Filter kategori ${widget.label}',
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: Material(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(RidingRadius.card),
          child: InkWell(
            onTap: widget.onTap,
            onFocusChange: (f) => setState(() => _focused = f),
            borderRadius: BorderRadius.circular(RidingRadius.card),
            child: AnimatedContainer(
              duration: MediaQuery.disableAnimationsOf(context)
                  ? Duration.zero
                  : const Duration(milliseconds: 160),
              constraints: const BoxConstraints(minWidth: 66, minHeight: 74),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: bg,
                borderRadius: BorderRadius.circular(RidingRadius.card),
                border: _focused
                    ? Border.all(color: palette.brandPrimary, width: 2.0)
                    : null,
                boxShadow: selected
                    ? null
                    : [
                        BoxShadow(
                          color: Colors.black.withValues(
                            alpha: palette.isDark ? 0.20 : 0.04,
                          ),
                          blurRadius: 10,
                          offset: const Offset(0, 3),
                        ),
                      ],
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(widget.icon, size: 21, color: fg),
                  const SizedBox(height: 6),
                  Text(
                    widget.label,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      fontSize: 11.5,
                      fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                      color: selected
                          ? palette.onBrandPrimary
                          : palette.textSecondary,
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

class _HighlightModesRow extends StatelessWidget {
  const _HighlightModesRow({
    required this.controller,
    required this.isCompact,
  });

  final NavigationController controller;
  final bool isCompact;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;

    final primaryCard = _ModeSpotlightCard(
      eyebrow: 'Visualisasi Dinamis',
      title: 'Graf & Rumus Rute A*',
      subtitle:
          'Graf, halaman langkah, dan tabel Open List berubah otomatis sesuai Goal State yang dipilih.',
      ctaLabel: 'Buka Graf A*',
      isPrimaryContrast: true,
      ctaBg: palette.iceBlue,
      ctaFg: palette.midnightNavy,
      icon: Icons.hub_rounded,
      onTap: controller.openAStarUOGraph,
    );

    final secondaryCard = _ModeSpotlightCard(
      eyebrow: 'Simulasi Lalu Lintas & 1 Arah',
      title: 'Uji Hambatan Jalan',
      subtitle:
          'Uji kemacetan, penutupan, & aturan jalan 1 arah (putar balik Mall of Serang & Alun-Alun).',
      ctaLabel: 'Coba Mode',
      isPrimaryContrast: false,
      ctaBg: palette.textPrimary,
      ctaFg: palette.cardBg,
      icon: Icons.traffic_rounded,
      onTap: () => controller.setTab(
        AppViewTab.mapDashboard,
        enableObstacleMode: true,
      ),
    );

    if (isCompact) {
      return Column(
        children: [
          primaryCard,
          const SizedBox(height: 12),
          secondaryCard,
        ],
      );
    }

    return Row(
      children: [
        Expanded(flex: 6, child: primaryCard),
        const SizedBox(width: 14),
        Expanded(flex: 5, child: secondaryCard),
      ],
    );
  }
}

class _ModeSpotlightCard extends StatelessWidget {
  const _ModeSpotlightCard({
    required this.eyebrow,
    required this.title,
    required this.subtitle,
    required this.ctaLabel,
    required this.isPrimaryContrast,
    required this.ctaBg,
    required this.ctaFg,
    required this.icon,
    required this.onTap,
  });

  final String eyebrow;
  final String title;
  final String subtitle;
  final String ctaLabel;
  final bool isPrimaryContrast;
  final Color ctaBg;
  final Color ctaFg;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final bg = isPrimaryContrast ? palette.etaCardBg : palette.cardBg;
    final titleColor =
        isPrimaryContrast ? palette.etaTextPrimary : palette.textPrimary;
    final subColor =
        isPrimaryContrast ? palette.etaTextSecondary : palette.textSecondary;
    final eyebrowColor =
        isPrimaryContrast ? palette.iceBlue : palette.brandPrimary;

    return HoverGlowContainer(
      glowColor: palette.royalBlue,
      backgroundColor: bg,
      borderRadius: const BorderRadius.all(Radius.circular(RidingRadius.card)),
      enableGlow: false,
      semanticLabel: '$title, $ctaLabel',
      baseShadows: [
        BoxShadow(
          color: Colors.black.withValues(
            alpha: isPrimaryContrast ? 0.16 : 0.045,
          ),
          blurRadius: 16,
          offset: const Offset(0, 6),
        ),
      ],
      padding: const EdgeInsets.all(18),
      onTap: onTap,
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  eyebrow,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: eyebrowColor,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontFamily: 'BricolageGrotesque',
                    fontSize: 16.5,
                    color: titleColor,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  subtitle,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    fontSize: 12,
                    color: subColor,
                  ),
                ),
                const SizedBox(height: 14),
                GlowActionButton(
                  label: ctaLabel,
                  backgroundColor: ctaBg,
                  foregroundColor: ctaFg,
                  enableGlow: false,
                  borderRadius: const BorderRadius.all(
                    Radius.circular(RidingRadius.pill),
                  ),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 15,
                    vertical: 9,
                  ),
                  textStyle: Theme.of(context).textTheme.labelLarge?.copyWith(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                  onPressed: onTap,
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Container(
            width: 50,
            height: 50,
            decoration: BoxDecoration(
              color: isPrimaryContrast
                  ? Colors.white.withValues(alpha: 0.12)
                  : palette.brandPrimary.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(RidingRadius.control),
            ),
            child: Icon(
              icon,
              color: isPrimaryContrast
                  ? palette.iceBlue
                  : palette.brandPrimary,
              size: 24,
            ),
          ),
        ],
      ),
    );
  }
}

class _WaypointDirectoryGrid extends StatelessWidget {
  const _WaypointDirectoryGrid({
    required this.controller,
    required this.width,
  });

  final NavigationController controller;
  final double width;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final items = controller.filteredHomeWaypoints;

    if (items.isEmpty) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: palette.cardBg,
          borderRadius: BorderRadius.circular(RidingRadius.card),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Belum ada Goal State pada kategori ini.',
              style: Theme.of(context).textTheme.titleSmall,
            ),
            const SizedBox(height: 4),
            Text(
              'Pilih kategori lain atau tampilkan semua Goal State wilayah Serang.',
              style: Theme.of(context).textTheme.bodyMedium,
            ),
            const SizedBox(height: 12),
            GlowActionButton(
              label: 'Tampilkan Semua',
              backgroundColor: palette.brandPrimary,
              foregroundColor: palette.onBrandPrimary,
              enableGlow: false,
              onPressed: () => controller.setHomeCategoryFilter(null),
            ),
          ],
        ),
      );
    }

    final crossAxisCount = width >= 920
        ? 3
        : width >= 580
        ? 2
        : 1;
    const spacing = 12.0;
    final itemWidth =
        (width - (crossAxisCount - 1) * spacing) / crossAxisCount;

    return Wrap(
      spacing: spacing,
      runSpacing: spacing,
      children: items.map((wp) {
        final distKm = controller.straightLineDistanceKm(wp);
        final isSaved = controller.isWaypointSaved(wp.id);
        final (badgeColor, badgeIcon) = switch (wp.trafficBadge) {
          TrafficBadge.lancar => (
            palette.statusSuccess,
            Icons.check_circle_rounded,
          ),
          TrafficBadge.sedang => (
            palette.statusWarning,
            Icons.schedule_rounded,
          ),
          TrafficBadge.padat => (
            palette.statusDanger,
            Icons.warning_amber_rounded,
          ),
        };

        return SizedBox(
          width: itemWidth,
          child: HoverGlowContainer(
            glowColor: palette.royalBlue,
            backgroundColor: palette.cardBg,
            borderRadius: const BorderRadius.all(
              Radius.circular(RidingRadius.card),
            ),
            enableGlow: false,
            semanticLabel:
                '${wp.name}, ${wp.categoryLabel}, estimasi ${distKm.toStringAsFixed(1)} kilometer, lalu lintas ${wp.trafficLabel}',
            baseShadows: [
              BoxShadow(
                color: Colors.black.withValues(
                  alpha: palette.isDark ? 0.22 : 0.04,
                ),
                blurRadius: 14,
                offset: const Offset(0, 4),
              ),
            ],
            padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
            onTap: () => controller.openWaypointInMap(wp),
            child: Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: palette.cardAltBg,
                    borderRadius: BorderRadius.circular(RidingRadius.control),
                  ),
                  child: Icon(
                    wp.icon,
                    color: palette.brandPrimary,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        wp.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.titleSmall?.copyWith(
                          fontSize: 13.5,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${wp.categoryLabel} · ${wp.district}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 6),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      '${distKm.toStringAsFixed(1)} km',
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        fontSize: 12.5,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(badgeIcon, size: 12, color: badgeColor),
                        const SizedBox(width: 4),
                        Text(
                          wp.trafficLabel,
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: badgeColor,
                              ),
                        ),
                      ],
                    ),
                  ],
                ),
                IconButton(
                  tooltip: isSaved ? 'Hapus Simpanan' : 'Simpan ke Riwayat',
                  onPressed: () {
                    final saved = controller.toggleSaveWaypoint(wp);
                    TopToast.show(
                      context,
                      message: saved
                          ? 'Berhasil tersimpan: "${wp.name}"'
                          : 'Berhasil terhapus dari simpanan: "${wp.name}"',
                      type: saved ? TopToastType.success : TopToastType.deleted,
                    );
                  },
                  constraints: const BoxConstraints(
                    minWidth: 38,
                    minHeight: 38,
                  ),
                  padding: EdgeInsets.zero,
                  icon: Icon(
                    isSaved
                        ? Icons.bookmark_rounded
                        : Icons.bookmark_border_rounded,
                    size: 19,
                    color: isSaved ? palette.brandPrimary : palette.textMuted,
                  ),
                ),
              ],
            ),
          ),
        );
      }).toList(),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({required this.title, this.actionLabel, this.onAction});

  final String title;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Row(
      children: [
        Expanded(
          child: Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.titleLarge,
          ),
        ),
        if (actionLabel != null && onAction != null)
          TextButton(
            onPressed: onAction,
            style: TextButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              minimumSize: const Size(44, 44),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            child: Text(
              actionLabel!,
              style: Theme.of(context).textTheme.labelLarge?.copyWith(
                fontSize: 12.5,
                color: palette.brandPrimary,
              ),
            ),
          ),
      ],
    );
  }
}
