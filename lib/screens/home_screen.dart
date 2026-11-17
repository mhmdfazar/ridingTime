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

/// Tampilan awal (Beranda) aplikasi ridingTime yang terinspirasi dari tata letak
/// aplikasi rider modern pada referensi gambar pertama.
///
/// Menyediakan ringkasan posisi, banner ilustrasi navigasi cepat animatif,
/// kategori tujuan, kartu destinasi populer dengan efek hover glow,
/// serta pintu masuk animatif ke Dashboard Peta Jalur A*.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, required this.controller});

  final NavigationController controller;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with TickerProviderStateMixin {
  late final AnimationController _entranceController;
  late final AnimationController _heroFloatController;

  @override
  void initState() {
    super.initState();
    _entranceController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1120),
    )..forward();
    _heroFloatController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2600),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _entranceController.dispose();
    _heroFloatController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final controller = widget.controller;

    return Scaffold(
      backgroundColor: palette.canvasBg,
      extendBody: true,
      bottomNavigationBar: AnimatedBuilder(
        animation: controller,
        builder: (context, _) => FloatingGlassNavbar(controller: controller),
      ),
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
                final maxContentWidth = isWide ? 1160.0 : width;

                return Align(
                  alignment: Alignment.topCenter,
                  child: SizedBox(
                    width: maxContentWidth,
                    child: SingleChildScrollView(
                      padding: EdgeInsets.only(bottom: isCompact ? 98 : 112),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _StaggerSection(
                            controller: _entranceController,
                            start: 0.0,
                            end: 0.44,
                            child: _CurvedRiderHeader(
                              controller: controller,
                              isCompact: isCompact,
                              floatAnimation: _heroFloatController,
                            ),
                          ),
                          Padding(
                            padding: EdgeInsets.symmetric(
                              horizontal: isCompact ? 16 : 24,
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const SizedBox(height: 16),
                                _StaggerSection(
                                  controller: _entranceController,
                                  start: 0.16,
                                  end: 0.58,
                                  child: _SystemSummaryStrip(
                                    controller: controller,
                                    isCompact: isCompact,
                                  ),
                                ),
                                const SizedBox(height: 20),
                                _StaggerSection(
                                  controller: _entranceController,
                                  start: 0.28,
                                  end: 0.70,
                                  child: _CategorySection(
                                    controller: controller,
                                  ),
                                ),
                                const SizedBox(height: 20),
                                _StaggerSection(
                                  controller: _entranceController,
                                  start: 0.40,
                                  end: 0.80,
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      _SectionHeader(
                                        title: 'Destinasi Populer',
                                        actionLabel: 'Lihat Peta',
                                        onAction: () => controller.setTab(
                                          AppViewTab.mapDashboard,
                                        ),
                                      ),
                                      const SizedBox(height: 10),
                                      _PopularRoutesCarousel(
                                        controller: controller,
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(height: 22),
                                _StaggerSection(
                                  controller: _entranceController,
                                  start: 0.52,
                                  end: 0.90,
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      const _SectionHeader(
                                        title: 'Mode Simulasi & Peta',
                                      ),
                                      const SizedBox(height: 10),
                                      _HighlightDealsRow(
                                        controller: controller,
                                        isCompact: isCompact,
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(height: 22),
                                _StaggerSection(
                                  controller: _entranceController,
                                  start: 0.64,
                                  end: 1.0,
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      _SectionHeader(
                                        title:
                                            controller.homeCategoryFilter ==
                                                null
                                            ? 'Titik Tujuan Jaringan Kota'
                                            : 'Tujuan Kategori Terpilih',
                                        actionLabel:
                                            controller.homeCategoryFilter !=
                                                null
                                            ? 'Tampilkan Semua'
                                            : null,
                                        onAction:
                                            controller.homeCategoryFilter !=
                                                null
                                            ? () => controller
                                                  .setHomeCategoryFilter(null)
                                            : null,
                                      ),
                                      const SizedBox(height: 10),
                                      _WaypointDirectoryGrid(
                                        controller: controller,
                                        width: isWide
                                            ? 1112
                                            : width - (isCompact ? 32 : 48),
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
            offset: Offset(0, (1.0 - t) * 36.0),
            child: Transform.scale(
              scale: 0.94 + 0.06 * t,
              alignment: Alignment.topCenter,
              child: childWidget,
            ),
          ),
        );
      },
      child: child,
    );
  }
}

class _CurvedRiderHeader extends StatelessWidget {
  const _CurvedRiderHeader({
    required this.controller,
    required this.isCompact,
    required this.floatAnimation,
  });

  final NavigationController controller;
  final bool isCompact;
  final Animation<double> floatAnimation;

  int _countAlerts() {
    int count = 0;
    for (final edge in controller.map.edges) {
      if (edge.traffic == RoadTraffic.blocked ||
          edge.traffic == RoadTraffic.padat) {
        count++;
      }
    }
    return count.clamp(1, 9);
  }

  void _openNotificationsSheet(BuildContext context) {
    final palette = context.palette;
    final alertEdges = controller.map.edges
        .where(
          (e) =>
              e.traffic == RoadTraffic.blocked || e.traffic == RoadTraffic.padat,
        )
        .take(5)
        .toList(growable: false);

    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) {
        return Container(
          margin: const EdgeInsets.fromLTRB(14, 0, 14, 18),
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: palette.cardBg,
            borderRadius: BorderRadius.circular(26),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.22),
                blurRadius: 32,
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
                      color: palette.textMuted.withValues(alpha: 0.3),
                      borderRadius: BorderRadius.circular(99),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        color: const Color(0xFFEA580C).withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Icon(
                        Icons.notifications_active_rounded,
                        size: 20,
                        color: Color(0xFFEA580C),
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
                            style: TextStyle(
                              fontFamily: 'SpaceGrotesk',
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                              color: palette.textPrimary,
                            ),
                          ),
                          Text(
                            'Pembaruan kondisi jalan real-time dari mesin A*',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12,
                              color: palette.textMuted,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                for (final edge in alertEdges)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: InkWell(
                      onTap: () {
                        Navigator.of(ctx).pop();
                        controller.setTab(AppViewTab.mapDashboard);
                      },
                      borderRadius: BorderRadius.circular(14),
                      child: Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: palette.cardAltBg,
                          borderRadius: BorderRadius.circular(14),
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
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w700,
                                      color: palette.textPrimary,
                                    ),
                                  ),
                                  Text(
                                    edge.traffic == RoadTraffic.blocked
                                        ? 'Ruas ditutup sementara · A* aktif mengalihkan'
                                        : 'Terpantau padat merayap · Jalur alternatif siap',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      color: palette.textSecondary,
                                    ),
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
                  foregroundColor: Colors.white,
                  glowColor: palette.brandPrimary,
                  expandWidth: true,
                  onPressed: () {
                    Navigator.of(ctx).pop();
                    controller.setTab(AppViewTab.mapDashboard);
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  void _openQuickOriginSheet(BuildContext context) {
    final palette = context.palette;
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        return Container(
          margin: const EdgeInsets.fromLTRB(14, 0, 14, 18),
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: palette.cardBg,
            borderRadius: BorderRadius.circular(26),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.20),
                blurRadius: 30,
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
                Text(
                  'Lokasi Keberangkatan & Tujuan Cepat',
                  style: TextStyle(
                    fontFamily: 'SpaceGrotesk',
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: palette.textPrimary,
                  ),
                ),
                const SizedBox(height: 12),
                for (final wp in controller.waypoints.take(4))
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: InkWell(
                      onTap: () {
                        Navigator.of(ctx).pop();
                        controller.openWaypointInMap(wp);
                      },
                      borderRadius: BorderRadius.circular(14),
                      child: Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: palette.cardAltBg,
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Row(
                          children: [
                            Icon(wp.icon, size: 19, color: wp.accentColor),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                '${wp.name} · ${wp.district}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                  color: palette.textPrimary,
                                ),
                              ),
                            ),
                            Icon(
                              Icons.arrow_forward_rounded,
                              size: 16,
                              color: palette.textMuted,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final currentOriginName =
        controller.map.nodeById(controller.riderOriginNodeId)?.label ??
        'Hub Pusat';
    final alertCount = _countAlerts();

    // Latar gradien hijau membulat lembut dan selaras dengan kartu promo di dalamnya.
    final List<Color> headerGradient = palette.isDark
        ? const [Color(0xFF13382A), Color(0xFF1A3648)]
        : const [Color(0xFF285F19), Color(0xFF519127)];

    return Container(
      margin: isCompact
          ? EdgeInsets.zero
          : const EdgeInsets.fromLTRB(24, 14, 24, 0),
      padding: EdgeInsets.fromLTRB(
        isCompact ? 16 : 22,
        16,
        isCompact ? 16 : 22,
        22,
      ),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: headerGradient,
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: isCompact
            ? const BorderRadius.vertical(bottom: Radius.circular(32))
            : BorderRadius.circular(30),
        boxShadow: [
          BoxShadow(
            color: headerGradient.first.withValues(
              alpha: palette.isDark ? 0.34 : 0.20,
            ),
            blurRadius: 26,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Column(
        children: [
          // Baris Atas (sesuai area lingkaran merah pertama pada referensi):
          // Avatar kiri + label "Lokasi Rider" & alamat + satu tombol Notif Lonceng kanan.
          Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xFFA3E635), Color(0xFF16A34A)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.16),
                      blurRadius: 10,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                alignment: Alignment.center,
                child: Text(
                  controller.rider.initials,
                  style: const TextStyle(
                    fontFamily: 'SpaceGrotesk',
                    color: Colors.white,
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: InkWell(
                  onTap: () => _openQuickOriginSheet(context),
                  borderRadius: BorderRadius.circular(12),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 2),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Icon(
                              Icons.location_on_rounded,
                              size: 13,
                              color: Color(0xFFD9F99D),
                            ),
                            const SizedBox(width: 4),
                            const Expanded(
                              child: Text(
                                'Lokasi Rider',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w600,
                                  color: Color(0xFFD9F99D),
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
                                '$currentOriginName · Jakarta Pusat',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                            const SizedBox(width: 3),
                            const Icon(
                              Icons.keyboard_arrow_down_rounded,
                              size: 18,
                              color: Colors.white,
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              AnimatedThemeToggleButton(
                isDarkMode: controller.isDarkMode,
                onToggle: controller.toggleThemeMode,
                onGradientHeader: true,
                size: 40,
                iconSize: 20,
              ),
              const SizedBox(width: 8),
              _NotificationBellButton(
                badgeCount: alertCount,
                onTap: () => _openNotificationsSheet(context),
              ),
            ],
          ),

          const SizedBox(height: 16),

          // Banner Promo Utama Tanpa Border (sesuai area lingkaran merah kedua pada referensi)
          Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(24),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFF2D6A1E).withValues(
                    alpha: palette.isDark ? 0.34 : 0.24,
                  ),
                  blurRadius: 28,
                  offset: const Offset(0, 14),
                ),
              ],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(24),
              child: Container(
                padding: EdgeInsets.all(isCompact ? 16 : 20),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: palette.isDark
                        ? [const Color(0xFF1F4A37), const Color(0xFF192B48)]
                        : [const Color(0xFF83C61F), const Color(0xFF3F8A15)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                ),
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Positioned(
                      right: -28,
                      top: -36,
                      child: IgnorePointer(
                        child: Container(
                          width: 130,
                          height: 130,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: Colors.white.withValues(alpha: 0.12),
                          ),
                        ),
                      ),
                    ),
                    Row(
                      children: [
                        if (!isCompact ||
                            MediaQuery.sizeOf(context).width >= 350)
                          Padding(
                            padding: const EdgeInsets.only(right: 14),
                            child: AnimatedBuilder(
                              animation: floatAnimation,
                              builder: (context, child) {
                                final bob =
                                    math.sin(
                                      floatAnimation.value * math.pi * 2,
                                    ) *
                                    3.8;
                                return Transform.translate(
                                  offset: Offset(0, bob),
                                  child: child,
                                );
                              },
                              child: SizedBox(
                                width: isCompact ? 96 : 138,
                                height: isCompact ? 86 : 108,
                                child: const CustomPaint(
                                  painter: _HeroRiderIllustrationPainter(),
                                ),
                              ),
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
                                  color: Colors.white.withValues(alpha: 0.20),
                                  borderRadius: BorderRadius.circular(999),
                                ),
                                child: const Text(
                                  'ALGORITMA A* REAL-TIME',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 9.5,
                                    fontWeight: FontWeight.w900,
                                    letterSpacing: 0.6,
                                    color: Colors.white,
                                  ),
                                ),
                              ),
                              const SizedBox(height: 8),
                              Text(
                                'NAVIGASI RUTE TERCEPAT',
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontFamily: 'SpaceGrotesk',
                                  fontSize: isCompact ? 17 : 23,
                                  fontWeight: FontWeight.w700,
                                  height: 1.08,
                                  letterSpacing: -0.6,
                                  color: Colors.white,
                                ),
                              ),
                              const SizedBox(height: 5),
                              const Text(
                                'Peta kota luas tanpa grid, geser bebas & lacak pengendara 60fps.',
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w500,
                                  color: Color(0xFFECFCCB),
                                ),
                              ),
                              const SizedBox(height: 13),
                              GlowActionButton(
                                label: 'Buka Peta Navigasi',
                                icon: Icons.explore_rounded,
                                backgroundColor: const Color(0xFFEA580C),
                                foregroundColor: Colors.white,
                                glowColor: const Color(0xFFFB923C),
                                borderRadius: const BorderRadius.all(
                                  Radius.circular(999),
                                ),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 16,
                                  vertical: 10,
                                ),
                                textStyle: const TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w700,
                                ),
                                iconSize: 17,
                                onPressed: () =>
                                    controller.setTab(AppViewTab.mapDashboard),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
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

class _NotificationBellButton extends StatefulWidget {
  const _NotificationBellButton({
    required this.badgeCount,
    required this.onTap,
  });

  final int badgeCount;
  final VoidCallback onTap;

  @override
  State<_NotificationBellButton> createState() =>
      _NotificationBellButtonState();
}

class _NotificationBellButtonState extends State<_NotificationBellButton> {
  bool _hovered = false;
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: 'Notifikasi Lalu Lintas',
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() {
          _hovered = false;
          _pressed = false;
        }),
        child: GestureDetector(
          onTapDown: (_) => setState(() => _pressed = true),
          onTapUp: (_) => setState(() => _pressed = false),
          onTapCancel: () => setState(() => _pressed = false),
          child: AnimatedScale(
            scale: _pressed ? 0.92 : (_hovered ? 1.08 : 1.0),
            duration: const Duration(milliseconds: 160),
            child: InkWell(
              onTap: widget.onTap,
              borderRadius: BorderRadius.circular(99),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: _hovered ? 0.30 : 0.20),
                  shape: BoxShape.circle,
                  boxShadow: _hovered
                      ? [
                          BoxShadow(
                            color: const Color(
                              0xFFA3E635,
                            ).withValues(alpha: 0.44),
                            blurRadius: 14,
                          ),
                        ]
                      : const [],
                ),
                child: Stack(
                  clipBehavior: Clip.none,
                  alignment: Alignment.center,
                  children: [
                    const Icon(
                      Icons.notifications_none_rounded,
                      size: 21,
                      color: Colors.white,
                    ),
                    if (widget.badgeCount > 0)
                      Positioned(
                        top: 8,
                        right: 9,
                        child: Container(
                          width: 9,
                          height: 9,
                          decoration: const BoxDecoration(
                            color: Color(0xFFF97316),
                            shape: BoxShape.circle,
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
    );
  }
}

/// Ilustrasi vektor pengendara motor di atas garis rute yang digambar dengan CustomPainter.
class _HeroRiderIllustrationPainter extends CustomPainter {
  const _HeroRiderIllustrationPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    // Latar jalan melengkung halus & garis rute bercahaya.
    final roadPath = Path()
      ..moveTo(0, h * 0.84)
      ..quadraticBezierTo(w * 0.48, h * 0.68, w, h * 0.78);
    canvas.drawPath(
      roadPath,
      Paint()
        ..color = Colors.white.withValues(alpha: 0.25)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 10
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawPath(
      roadPath,
      Paint()
        ..color = const Color(0xFFBEF264)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..strokeCap = StrokeCap.round,
    );

    // Siluet gedung kota di belakang.
    final buildingPaint = Paint()..color = Colors.white.withValues(alpha: 0.14);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.10, h * 0.26, w * 0.18, h * 0.44),
        const Radius.circular(6),
      ),
      buildingPaint,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.32, h * 0.14, w * 0.22, h * 0.56),
        const Radius.circular(6),
      ),
      buildingPaint,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.60, h * 0.22, w * 0.24, h * 0.48),
        const Radius.circular(6),
      ),
      buildingPaint,
    );

    // Motor & pengendara bergaya skuter modern.
    final cx = w * 0.52;
    final cy = h * 0.66;
    final wheelPaint = Paint()..color = const Color(0xFF0F172A);
    final rimPaint = Paint()..color = const Color(0xFFE2E8F0);

    canvas.drawCircle(Offset(cx - 20, cy + 8), 9.5, wheelPaint);
    canvas.drawCircle(Offset(cx - 20, cy + 8), 4.2, rimPaint);
    canvas.drawCircle(Offset(cx + 22, cy + 8), 9.5, wheelPaint);
    canvas.drawCircle(Offset(cx + 22, cy + 8), 4.2, rimPaint);

    // Bodi motor.
    final scooterBody = Path()
      ..moveTo(cx - 26, cy + 4)
      ..lineTo(cx - 10, cy - 8)
      ..lineTo(cx + 8, cy - 6)
      ..lineTo(cx + 22, cy - 20)
      ..lineTo(cx + 28, cy + 4)
      ..close();
    canvas.drawPath(scooterBody, Paint()..color = const Color(0xFF15803D));
    canvas.drawPath(
      scooterBody,
      Paint()
        ..color = Colors.white.withValues(alpha: 0.7)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4,
    );

    // Jaket & helm pengendara.
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(center: Offset(cx - 2, cy - 16), width: 15, height: 18),
        const Radius.circular(6),
      ),
      Paint()..color = const Color(0xFF1E293B),
    );
    canvas.drawCircle(
      Offset(cx + 2, cy - 31),
      8.5,
      Paint()..color = Colors.white,
    );
    canvas.drawArc(
      Rect.fromCircle(center: Offset(cx + 4, cy - 31), radius: 6.5),
      -0.6,
      1.3,
      true,
      Paint()..color = const Color(0xFF0F172A),
    );

    // Sorotan lampu depan.
    canvas.drawCircle(
      Offset(cx + 25, cy - 12),
      3.5,
      Paint()..color = const Color(0xFFFEF08A),
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _SystemSummaryStrip extends StatelessWidget {
  const _SystemSummaryStrip({
    required this.controller,
    required this.isCompact,
  });

  final NavigationController controller;
  final bool isCompact;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;

    return Row(
      children: [
        Expanded(
          child: _SummaryMiniCard(
            label: 'Perjalanan Aktif',
            value: '${controller.activeTripsCount} Aktif',
            icon: Icons.sensors_rounded,
            color: controller.activeTripsCount > 0
                ? palette.statusSuccess
                : palette.brandPrimary,
            compact: isCompact,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _SummaryMiniCard(
            label: 'Total Jarak',
            value: '${controller.cumulativeDistanceKm.toStringAsFixed(2)} km',
            icon: Icons.route_rounded,
            color: palette.brandSecondary,
            compact: isCompact,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _SummaryMiniCard(
            label: 'Status Sistem',
            value: controller.systemStatusLabel,
            icon: Icons.verified_rounded,
            color: palette.statusSuccess,
            compact: isCompact,
          ),
        ),
      ],
    );
  }
}

class _SummaryMiniCard extends StatelessWidget {
  const _SummaryMiniCard({
    required this.label,
    required this.value,
    required this.icon,
    required this.color,
    required this.compact,
  });

  final String label;
  final String value;
  final IconData icon;
  final Color color;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 10 : 14,
        vertical: compact ? 10 : 12,
      ),
      decoration: BoxDecoration(
        color: palette.cardBg,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(
              alpha: palette.isDark ? 0.24 : 0.045,
            ),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Row(
        children: [
          if (!compact) ...[
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon, size: 17, color: color),
            ),
            const SizedBox(width: 10),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: compact ? 10 : 11,
                    fontWeight: FontWeight.w600,
                    color: palette.textMuted,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: compact ? 12 : 13.5,
                    fontWeight: FontWeight.w700,
                    color: palette.textPrimary,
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

class _CategorySection extends StatelessWidget {
  const _CategorySection({required this.controller});

  final NavigationController controller;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final items = <(WaypointCategory?, String, IconData)>[
      (null, 'Semua', Icons.apps_rounded),
      (WaypointCategory.transit, 'Transit', Icons.train_rounded),
      (WaypointCategory.business, 'Bisnis', Icons.apartment_rounded),
      (WaypointCategory.commercial, 'Niaga', Icons.storefront_rounded),
      (WaypointCategory.logistics, 'Logistik', Icons.local_shipping_rounded),
      (WaypointCategory.park, 'Taman', Icons.park_rounded),
      (WaypointCategory.campus, 'Kampus', Icons.school_rounded),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Kategori Tujuan',
          style: TextStyle(
            fontFamily: 'SpaceGrotesk',
            fontSize: 16,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.3,
            color: palette.textPrimary,
          ),
        ),
        const SizedBox(height: 10),
        SizedBox(
          height: 82,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: items.length,
            separatorBuilder: (_, _) => const SizedBox(width: 12),
            itemBuilder: (context, index) {
              final (cat, label, icon) = items[index];
              final isSelected = controller.homeCategoryFilter == cat;

              return Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(
                    width: 52,
                    height: 52,
                    child: HoverGlowContainer(
                      glowColor: const Color(0xFF65A30D),
                      backgroundColor: isSelected
                          ? const Color(0xFF4D7C0F)
                          : palette.cardBg,
                      borderRadius: const BorderRadius.all(Radius.circular(16)),
                      baseShadows: [
                        BoxShadow(
                          color: Colors.black.withValues(
                            alpha: palette.isDark ? 0.22 : 0.045,
                          ),
                          blurRadius: 12,
                          offset: const Offset(0, 4),
                        ),
                      ],
                      hoverScale: 1.07,
                      hoverGlowOpacity: 0.34,
                      onTap: () => controller.setHomeCategoryFilter(cat),
                      child: Center(
                        child: Icon(
                          icon,
                          size: 22,
                          color: isSelected
                              ? Colors.white
                              : palette.textPrimary,
                        ),
                      ),
                    ),
                  ),
                  GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => controller.setHomeCategoryFilter(cat),
                    child: Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Text(
                        label,
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: isSelected
                              ? FontWeight.w700
                              : FontWeight.w600,
                          color: isSelected
                              ? palette.textPrimary
                              : palette.textSecondary,
                        ),
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ],
    );
  }
}

class _PopularRoutesCarousel extends StatelessWidget {
  const _PopularRoutesCarousel({required this.controller});

  final NavigationController controller;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final featured = controller.waypoints.take(5).toList(growable: false);

    return SizedBox(
      height: 96,
      child: ListView.separated(
        clipBehavior: Clip.none,
        scrollDirection: Axis.horizontal,
        itemCount: featured.length,
        separatorBuilder: (_, _) => const SizedBox(width: 10),
        itemBuilder: (context, index) {
          final wp = featured[index];
          final distKm = controller.straightLineDistanceKm(wp);

          return SizedBox(
            width: 244,
            child: HoverGlowContainer(
              glowColor: wp.accentColor,
              backgroundColor: palette.cardBg,
              borderRadius: const BorderRadius.all(Radius.circular(18)),
              baseShadows: [
                BoxShadow(
                  color: Colors.black.withValues(
                    alpha: palette.isDark ? 0.24 : 0.045,
                  ),
                  blurRadius: 16,
                  offset: const Offset(0, 6),
                ),
              ],
              padding: const EdgeInsets.all(12),
              hoverScale: 1.02,
              hoverGlowOpacity: 0.28,
              onTap: () => controller.openWaypointInMap(wp),
              child: Row(
                children: [
                  Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      color: wp.accentColor.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(13),
                    ),
                    child: Icon(wp.icon, color: wp.accentColor, size: 22),
                  ),
                  const SizedBox(width: 11),
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          wp.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: palette.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          wp.district,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11,
                            color: palette.textMuted,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Row(
                          children: [
                            Text(
                              '~${distKm.toStringAsFixed(1)} km',
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                                color: palette.brandPrimary,
                              ),
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                '· ${wp.trafficLabel}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                  color: palette.textSecondary,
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
          );
        },
      ),
    );
  }
}

class _HighlightDealsRow extends StatelessWidget {
  const _HighlightDealsRow({required this.controller, required this.isCompact});

  final NavigationController controller;
  final bool isCompact;

  @override
  Widget build(BuildContext context) {
    final cards = [
      _DarkFeatureCard(
        badge: 'PUSAT KENDALI',
        title: 'PETA JALUR & DISPATCH A*',
        subtitle:
            'Geser peta kota secara bebas & evaluasi cabang rute real-time',
        ctaLabel: 'Buka Peta',
        ctaColor: const Color(0xFF65A30D),
        icon: Icons.alt_route_rounded,
        onTap: () => controller.setTab(AppViewTab.mapDashboard),
      ),
      _DarkFeatureCard(
        badge: 'SIMULASI LALU LINTAS',
        title: 'UJI HAMBATAN JALAN',
        subtitle: 'Tutup atau macetkan garis jalan untuk melihat A* mencari jalur alternatif',
        ctaLabel: 'Coba Mode',
        ctaColor: const Color(0xFF5B4DFF),
        icon: Icons.traffic_rounded,
        onTap: () => controller.setTab(
          AppViewTab.mapDashboard,
          enableObstacleMode: true,
        ),
      ),
    ];

    if (isCompact) {
      return Column(children: [cards[0], const SizedBox(height: 10), cards[1]]);
    }

    return Row(
      children: [
        Expanded(child: cards[0]),
        const SizedBox(width: 12),
        Expanded(child: cards[1]),
      ],
    );
  }
}

class _DarkFeatureCard extends StatelessWidget {
  const _DarkFeatureCard({
    required this.badge,
    required this.title,
    required this.subtitle,
    required this.ctaLabel,
    required this.ctaColor,
    required this.icon,
    required this.onTap,
  });

  final String badge;
  final String title;
  final String subtitle;
  final String ctaLabel;
  final Color ctaColor;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return HoverGlowContainer(
      glowColor: ctaColor,
      backgroundColor: palette.etaCardBg,
      borderRadius: const BorderRadius.all(Radius.circular(20)),
      baseShadows: [
        BoxShadow(
          color: Colors.black.withValues(alpha: 0.18),
          blurRadius: 20,
          offset: const Offset(0, 8),
        ),
      ],
      padding: const EdgeInsets.all(16),
      hoverScale: 1.016,
      hoverGlowOpacity: 0.34,
      onTap: onTap,
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  badge,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.5,
                    color: palette.etaTextSecondary,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  subtitle,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11.5,
                    color: palette.etaTextSecondary,
                  ),
                ),
                const SizedBox(height: 12),
                GlowActionButton(
                  label: ctaLabel,
                  backgroundColor: ctaColor,
                  foregroundColor: Colors.white,
                  glowColor: ctaColor,
                  borderRadius: const BorderRadius.all(Radius.circular(20)),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 7,
                  ),
                  textStyle: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                  ),
                  onPressed: onTap,
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Container(
            width: 54,
            height: 54,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(16),
            ),
            child: Icon(icon, color: Colors.white, size: 26),
          ),
        ],
      ),
    );
  }
}

class _WaypointDirectoryGrid extends StatelessWidget {
  const _WaypointDirectoryGrid({required this.controller, required this.width});

  final NavigationController controller;
  final double width;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final items = controller.filteredHomeWaypoints;
    final crossAxisCount = width >= 920
        ? 3
        : width >= 580
        ? 2
        : 1;
    final itemWidth = (width - (crossAxisCount - 1) * 10) / crossAxisCount;

    return Wrap(
      spacing: 10,
      runSpacing: 10,
      children: items.map((wp) {
        final distKm = controller.straightLineDistanceKm(wp);
        final badgeColor = switch (wp.trafficBadge) {
          TrafficBadge.lancar => palette.statusSuccess,
          TrafficBadge.sedang => palette.statusWarning,
          TrafficBadge.padat => palette.statusDanger,
        };

        return SizedBox(
          width: itemWidth,
          child: HoverGlowContainer(
            glowColor: wp.accentColor,
            backgroundColor: palette.cardBg,
            borderRadius: const BorderRadius.all(Radius.circular(18)),
            baseShadows: [
              BoxShadow(
                color: Colors.black.withValues(
                  alpha: palette.isDark ? 0.22 : 0.045,
                ),
                blurRadius: 16,
                offset: const Offset(0, 5),
              ),
            ],
            padding: const EdgeInsets.all(13),
            hoverScale: 1.015,
            hoverGlowOpacity: 0.25,
            onTap: () => controller.openWaypointInMap(wp),
            child: Row(
              children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: wp.accentColor.withValues(alpha: 0.13),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(wp.icon, color: wp.accentColor, size: 20),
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
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                          color: palette.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${wp.categoryLabel} · ${wp.district}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11,
                          color: palette.textMuted,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      '${distKm.toStringAsFixed(1)} km',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: palette.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: badgeColor.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        wp.trafficLabel,
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          color: badgeColor,
                        ),
                      ),
                    ),
                  ],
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
            style: TextStyle(
              fontFamily: 'SpaceGrotesk',
              fontSize: 16,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.3,
              color: palette.textPrimary,
            ),
          ),
        ),
        if (actionLabel != null && onAction != null)
          TextButton(
            onPressed: onAction,
            style: TextButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              minimumSize: Size.zero,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            child: Text(
              actionLabel!,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: palette.brandPrimary,
              ),
            ),
          ),
      ],
    );
  }
}
