import 'package:material_ui/material_ui.dart';

import '../controllers/navigation_controller.dart';
import '../core/theme/app_theme.dart';
import '../models/ride_state.dart';
import '../widgets/common/animated_theme_toggle.dart';
import '../widgets/common/floating_glass_navbar.dart';
import '../widgets/common/glow_button.dart';

/// Halaman Pengaturan (Settings) untuk mengatur tema gelap/terang,
/// kecepatan simulasi A*, visualisasi cabang rute, serta utilitas jaringan kota.
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({
    super.key,
    required this.controller,
  });

  final NavigationController controller;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _entranceController;

  @override
  void initState() {
    super.initState();
    _entranceController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 640),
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
    final ctrl = widget.controller;

    return Scaffold(
      backgroundColor: palette.canvasBg,
      extendBody: true,
      bottomNavigationBar: AnimatedBuilder(
        animation: ctrl,
        builder: (context, _) => FloatingGlassNavbar(controller: ctrl),
      ),
      body: SafeArea(
        bottom: false,
        child: AnimatedBuilder(
          animation: ctrl,
          builder: (context, _) {
            return LayoutBuilder(
              builder: (context, constraints) {
                final width = constraints.maxWidth;
                final isCompact = width < 600;
                final maxW = width >= 920 ? 960.0 : width;

                return Align(
                  alignment: Alignment.topCenter,
                  child: SizedBox(
                    width: maxW,
                    child: SingleChildScrollView(
                      padding: EdgeInsets.fromLTRB(
                        isCompact ? 16 : 24,
                        18,
                        isCompact ? 16 : 24,
                        108,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _StaggerCard(
                            controller: _entranceController,
                            start: 0.0,
                            end: 0.48,
                            child: _SettingsHeaderBanner(
                              controller: ctrl,
                              isCompact: isCompact,
                            ),
                          ),
                          const SizedBox(height: 18),
                          _StaggerCard(
                            controller: _entranceController,
                            start: 0.14,
                            end: 0.65,
                            child: _AppearanceThemeCard(controller: ctrl),
                          ),
                          const SizedBox(height: 16),
                          _StaggerCard(
                            controller: _entranceController,
                            start: 0.28,
                            end: 0.80,
                            child: _SimulationPreferencesCard(controller: ctrl),
                          ),
                          const SizedBox(height: 16),
                          _StaggerCard(
                            controller: _entranceController,
                            start: 0.42,
                            end: 0.96,
                            child: _RiderAndMapActionsCard(
                              controller: ctrl,
                              isCompact: isCompact,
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

class _StaggerCard extends StatelessWidget {
  const _StaggerCard({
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
    final curve = CurvedAnimation(
      parent: controller,
      curve: Interval(start, end, curve: Curves.easeOutCubic),
    );
    return AnimatedBuilder(
      animation: curve,
      builder: (context, childWidget) {
        final t = curve.value;
        return Opacity(
          opacity: t,
          child: Transform.translate(
            offset: Offset(0, (1.0 - t) * 24.0),
            child: Transform.scale(
              scale: 0.96 + 0.04 * t,
              child: childWidget,
            ),
          ),
        );
      },
      child: child,
    );
  }
}

class _SettingsHeaderBanner extends StatelessWidget {
  const _SettingsHeaderBanner({
    required this.controller,
    required this.isCompact,
  });

  final NavigationController controller;
  final bool isCompact;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final gradient = palette.isDark
        ? const [Color(0xFF143A2F), Color(0xFF1E293B)]
        : const [Color(0xFF1E3A8A), Color(0xFF5B4DFF)];

    return Container(
      padding: EdgeInsets.all(isCompact ? 18 : 22),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: gradient,
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
            color: gradient.last.withValues(alpha: 0.25),
            blurRadius: 22,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            width: 50,
            height: 50,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(16),
            ),
            child: const Icon(
              Icons.tune_rounded,
              size: 26,
              color: Colors.white,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Pengaturan ridingTime',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: 'SpaceGrotesk',
                    fontSize: isCompact ? 19 : 22,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                    letterSpacing: -0.5,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  'Sesuaikan tema visual, simulasi rute A*, serta kendali pelacakan.',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    color: Colors.white.withValues(alpha: 0.80),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          AnimatedThemeToggleButton(
            isDarkMode: controller.isDarkMode,
            onToggle: controller.toggleThemeMode,
            onGradientHeader: true,
            size: 42,
            iconSize: 21,
          ),
        ],
      ),
    );
  }
}

class _AppearanceThemeCard extends StatelessWidget {
  const _AppearanceThemeCard({required this.controller});

  final NavigationController controller;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final isDark = controller.isDarkMode;

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: palette.cardBg,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(
              alpha: palette.isDark ? 0.24 : 0.045,
            ),
            blurRadius: 18,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              AnimatedThemeToggleButton(
                isDarkMode: isDark,
                onToggle: controller.toggleThemeMode,
                size: 46,
                iconSize: 23,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      isDark ? 'Mode Gelap Aktif' : 'Mode Terang Aktif',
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
                    const SizedBox(height: 2),
                    Text(
                      isDark
                          ? 'Tampilan malam kontras tinggi dengan garis rute neon.'
                          : 'Tampilan siang cerah ala peta kota Google Maps.',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        color: palette.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Switch.adaptive(
                value: isDark,
                onChanged: (_) => controller.toggleThemeMode(),
                activeTrackColor: palette.brandPrimary,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _SimulationPreferencesCard extends StatelessWidget {
  const _SimulationPreferencesCard({required this.controller});

  final NavigationController controller;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: palette.cardBg,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(
              alpha: palette.isDark ? 0.24 : 0.045,
            ),
            blurRadius: 18,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Preferensi Mesin A* & Peta',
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
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: Text(
                  'Kecepatan Simulasi Rider',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    color: palette.textPrimary,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(
                  color: palette.cardAltBg,
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: SimulationSpeed.values.map((speed) {
                    final selected = controller.simulationSpeed == speed;
                    return InkWell(
                      onTap: () => controller.setSimulationSpeed(speed),
                      borderRadius: BorderRadius.circular(8),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 180),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: selected
                              ? palette.brandPrimary
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          speed.label,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: selected
                                ? Colors.white
                                : palette.textSecondary,
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ),
            ],
          ),
          const Divider(height: 24),
          _PreferenceSwitchTile(
            icon: Icons.alt_route_rounded,
            accent: palette.brandSecondary,
            title: 'Tampilkan Cabang Evaluasi A*',
            subtitle: 'Visualisasikan garis kandidat & frontier pencarian rute.',
            value: controller.showSearchOverlay,
            onChanged: (_) => controller.toggleSearchOverlay(),
          ),
          const SizedBox(height: 12),
          _PreferenceSwitchTile(
            icon: Icons.gps_fixed_rounded,
            accent: palette.statusSuccess,
            title: 'Kamera Otomatis Ikuti Rider',
            subtitle: 'Peta mengunci pergerakan motor selama perjalanan aktif.',
            value: controller.isFollowingRider,
            onChanged: controller.setFollowingRider,
          ),
          const SizedBox(height: 12),
          _PreferenceSwitchTile(
            icon: Icons.traffic_rounded,
            accent: palette.statusWarning,
            title: 'Mode Edit Hambatan Jalan',
            subtitle: 'Ketuk ruas jalan di peta untuk simulasi macet/blokade.',
            value: controller.isEditObstaclesMode,
            onChanged: (_) => controller.toggleEditObstaclesMode(),
          ),
        ],
      ),
    );
  }
}

class _PreferenceSwitchTile extends StatelessWidget {
  const _PreferenceSwitchTile({
    required this.icon,
    required this.accent,
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onChanged,
  });

  final IconData icon;
  final Color accent;
  final String title;
  final String subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Row(
      children: [
        Container(
          width: 38,
          height: 38,
          decoration: BoxDecoration(
            color: accent.withValues(alpha: 0.13),
            borderRadius: BorderRadius.circular(11),
          ),
          child: Icon(icon, size: 19, color: accent),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                  color: palette.textPrimary,
                ),
              ),
              Text(
                subtitle,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11.5,
                  color: palette.textMuted,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        Switch.adaptive(
          value: value,
          onChanged: onChanged,
          activeTrackColor: accent,
        ),
      ],
    );
  }
}

class _RiderAndMapActionsCard extends StatelessWidget {
  const _RiderAndMapActionsCard({
    required this.controller,
    required this.isCompact,
  });

  final NavigationController controller;
  final bool isCompact;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final rider = controller.rider;

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: palette.cardBg,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(
              alpha: palette.isDark ? 0.24 : 0.045,
            ),
            blurRadius: 18,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [palette.brandSecondary, palette.brandPrimary],
                  ),
                  borderRadius: BorderRadius.circular(13),
                ),
                alignment: Alignment.center,
                child: Text(
                  rider.initials,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      rider.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w700,
                        color: palette.textPrimary,
                      ),
                    ),
                    Text(
                      '${rider.vehicleModel} · ${rider.plateNumber} · ${controller.completedRidesCount} selesai',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        color: palette.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          if (isCompact)
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                GlowActionButton(
                  label: 'Reset ke Hub Awal',
                  icon: Icons.restart_alt_rounded,
                  backgroundColor: palette.cardAltBg,
                  foregroundColor: palette.textPrimary,
                  glowColor: palette.brandSecondary,
                  borderColor: palette.cardBorder,
                  expandWidth: true,
                  onPressed: controller.resetToHub,
                ),
                const SizedBox(height: 10),
                GlowActionButton(
                  label: 'Acak Jaringan & Buka Peta',
                  icon: Icons.shuffle_rounded,
                  backgroundColor: palette.brandPrimary,
                  foregroundColor: Colors.white,
                  glowColor: palette.brandPrimary,
                  expandWidth: true,
                  onPressed: () {
                    controller.regenerateMap();
                    controller.setTab(AppViewTab.mapDashboard);
                  },
                ),
              ],
            )
          else
            Row(
              children: [
                Expanded(
                  child: GlowActionButton(
                    label: 'Reset ke Hub Awal',
                    icon: Icons.restart_alt_rounded,
                    backgroundColor: palette.cardAltBg,
                    foregroundColor: palette.textPrimary,
                    glowColor: palette.brandSecondary,
                    borderColor: palette.cardBorder,
                    expandWidth: true,
                    onPressed: controller.resetToHub,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: GlowActionButton(
                    label: 'Acak Jaringan & Buka Peta',
                    icon: Icons.shuffle_rounded,
                    backgroundColor: palette.brandPrimary,
                    foregroundColor: Colors.white,
                    glowColor: palette.brandPrimary,
                    expandWidth: true,
                    onPressed: () {
                      controller.regenerateMap();
                      controller.setTab(AppViewTab.mapDashboard);
                    },
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }
}
