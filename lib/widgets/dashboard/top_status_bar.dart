import 'package:material_ui/material_ui.dart';

import '../../controllers/navigation_controller.dart';
import '../../core/theme/app_theme.dart';
import '../../models/ride_state.dart';
import '../common/animated_theme_toggle.dart';
import '../common/glow_button.dart';

/// Bilah navigasi atas responsif yang menampilkan identitas ridingTime,
/// statistik sistem langsung (Perjalanan Aktif, Total Jarak, Status Sistem),
/// serta kontrol cepat peta dan tema.
class TopStatusBar extends StatelessWidget {
  const TopStatusBar({
    super.key,
    required this.controller,
    required this.isCompact,
    required this.isMedium,
  });

  final NavigationController controller;
  final bool isCompact;
  final bool isMedium;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;

    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) {
        final statusColor = _statusColor(palette, controller.phase);

        if (isCompact) {
          return _GlassTopBarShell(
            compact: true,
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    _HeaderIconButton(
                      tooltip: 'Kembali ke Beranda',
                      icon: Icons.arrow_back_rounded,
                      onPressed: () => controller.setTab(AppViewTab.home),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _BrandLogo(palette: palette, compact: true),
                    ),
                    const SizedBox(width: 6),
                    _HeaderIconButton(
                      tooltip: 'Acak Peta & Lalu Lintas',
                      icon: Icons.shuffle_rounded,
                      onPressed: controller.regenerateMap,
                    ),
                    const SizedBox(width: 6),
                    AnimatedThemeToggleButton(
                      isDarkMode: controller.isDarkMode,
                      onToggle: controller.toggleThemeMode,
                      size: 36,
                      iconSize: 18,
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: _MapModeTogglePill(
                        controller: controller,
                        compact: true,
                        expandSegments: true,
                      ),
                    ),
                    const SizedBox(width: 6),
                    _SpeedSelector(controller: controller, compact: true),
                  ],
                ),
                const SizedBox(height: 8),
                ValueListenableBuilder<double>(
                  valueListenable: controller.rideProgress,
                  builder: (context, _, _) {
                    return Row(
                      children: [
                        Expanded(
                          child: _StatPill(
                            label: 'Perjalanan Aktif',
                            value: '${controller.activeTripsCount} Aktif',
                            dotColor: controller.activeTripsCount > 0
                                ? palette.statusSuccess
                                : palette.textMuted,
                            compact: true,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: _StatPill(
                            label: 'Total Jarak',
                            value:
                                '${controller.activeRouteDistanceKm.toStringAsFixed(2)} km',
                            dotColor: palette.brandSecondary,
                            compact: true,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: _StatPill(
                            label: 'Status Sistem',
                            value: controller.systemStatusLabel,
                            dotColor: statusColor,
                            compact: true,
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ],
            ),
          );
        }

        return _GlassTopBarShell(
          compact: false,
          height: 68,
          padding: EdgeInsets.symmetric(horizontal: isMedium ? 12 : 16),
          child: Row(
            children: [
              _HeaderIconButton(
                tooltip: 'Kembali ke Beranda Awal',
                icon: Icons.home_rounded,
                onPressed: () => controller.setTab(AppViewTab.home),
              ),
              SizedBox(width: isMedium ? 8 : 10),
              _BrandLogo(palette: palette, compact: isMedium),
              SizedBox(width: isMedium ? 8 : 14),
              Expanded(
                child: ValueListenableBuilder<double>(
                  valueListenable: controller.rideProgress,
                  builder: (context, _, _) {
                    return SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          _StatPill(
                            label: 'Perjalanan Aktif',
                            value:
                                '${controller.activeTripsCount} Aktif · ${controller.completedRidesCount} Selesai',
                            dotColor: controller.activeTripsCount > 0
                                ? palette.statusSuccess
                                : palette.textMuted,
                          ),
                          const SizedBox(width: 8),
                          _StatPill(
                            label: 'Total Jarak',
                            value:
                                '${controller.activeRouteDistanceKm.toStringAsFixed(2)} km',
                            dotColor: palette.brandSecondary,
                          ),
                          const SizedBox(width: 8),
                          _StatPill(
                            label: 'Status Sistem',
                            value: controller.systemStatusLabel,
                            dotColor: statusColor,
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(width: 8),
              _MapModeTogglePill(controller: controller, compact: isMedium),
              const SizedBox(width: 8),
              _SpeedSelector(controller: controller, compact: isMedium),
              const SizedBox(width: 8),
              if (!isMedium) ...[
                _ActionPillButton(
                  icon: Icons.restart_alt_rounded,
                  label: 'Reset',
                  onPressed: controller.resetToHub,
                ),
                const SizedBox(width: 6),
                GlowActionButton(
                  label: 'Acak Peta',
                  icon: Icons.shuffle_rounded,
                  backgroundColor: palette.brandPrimary,
                  foregroundColor: Colors.white,
                  glowColor: palette.brandPrimary,
                  borderRadius: const BorderRadius.all(Radius.circular(11)),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 9,
                  ),
                  textStyle: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                  iconSize: 16,
                  onPressed: controller.regenerateMap,
                ),
                const SizedBox(width: 6),
              ] else ...[
                _HeaderIconButton(
                  tooltip: 'Reset Posisi ke Hub Awal',
                  icon: Icons.restart_alt_rounded,
                  onPressed: controller.resetToHub,
                ),
                const SizedBox(width: 6),
                _HeaderIconButton(
                  tooltip: 'Acak Peta & Lalu Lintas',
                  icon: Icons.shuffle_rounded,
                  onPressed: controller.regenerateMap,
                ),
                const SizedBox(width: 6),
              ],
              AnimatedThemeToggleButton(
                isDarkMode: controller.isDarkMode,
                onToggle: controller.toggleThemeMode,
                size: 36,
                iconSize: 18,
              ),
              const SizedBox(width: 6),
              _HeaderIconButton(
                tooltip: 'Settings & Pengaturan',
                icon: Icons.settings_rounded,
                onPressed: () => controller.setTab(AppViewTab.settings),
              ),
            ],
          ),
        );
      },
    );
  }

  Color _statusColor(RidingPalette palette, RidePhase phase) {
    if (controller.activeResult != null && !controller.activeResult!.found) {
      return palette.statusDanger;
    }
    switch (phase) {
      case RidePhase.idle:
        return palette.textMuted;
      case RidePhase.searchingPath:
        return palette.statusWarning;
      case RidePhase.routeReady:
        return palette.brandPrimary;
      case RidePhase.riding:
        return palette.statusSuccess;
      case RidePhase.paused:
        return palette.statusWarning;
      case RidePhase.arrived:
        return palette.statusSuccess;
    }
  }
}

class _GlassTopBarShell extends StatelessWidget {
  const _GlassTopBarShell({
    required this.compact,
    required this.padding,
    required this.child,
    this.height,
  });

  final bool compact;
  final EdgeInsetsGeometry padding;
  final Widget child;
  final double? height;

  @override
  Widget build(BuildContext context) {
    final radius = compact ? 18.0 : 22.0;

    return Padding(
      padding: EdgeInsets.fromLTRB(compact ? 10 : 16, 10, compact ? 10 : 16, 2),
      child: AdaptiveGlassBar(
        borderRadius: radius,
        height: height,
        padding: padding,
        child: child,
      ),
    );
  }
}

class _BrandLogo extends StatelessWidget {
  const _BrandLogo({required this.palette, required this.compact});

  final RidingPalette palette;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: compact ? 34 : 38,
          height: compact ? 34 : 38,
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [palette.brandPrimary, palette.brandSecondary],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(11),
            boxShadow: [
              BoxShadow(
                color: palette.brandPrimary.withValues(alpha: 0.28),
                blurRadius: 10,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Icon(
            Icons.two_wheeler_rounded,
            color: palette.onBrandPrimary,
            size: 20,
          ),
        ),
        const SizedBox(width: 10),
        Flexible(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Flexible(
                    child: Text(
                      'ridingTime',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: 'Syne',
                        fontFamilyFallback: const ['BricolageGrotesque', 'Outfit'],
                        fontSize: compact ? 15.5 : 18.5,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.45,
                        color: palette.textPrimary,
                      ),
                    ),
                  ),
                  if (!compact) ...[
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: palette.brandPrimary.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        'A* NAV',
                        style: TextStyle(
                          fontSize: 9.5,
                          fontWeight: FontWeight.w800,
                          color: palette.brandPrimary,
                          letterSpacing: 0.4,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
              if (!compact)
                Text(
                  'Peta Kota & Kab. Serang · Navigasi A*',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w500,
                    color: palette.textMuted,
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _StatPill extends StatelessWidget {
  const _StatPill({
    required this.label,
    required this.value,
    required this.dotColor,
    this.compact = false,
  });

  final String label;
  final String value;
  final Color dotColor;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 8 : 12,
        vertical: compact ? 6 : 7,
      ),
      decoration: BoxDecoration(
        color: palette.cardAltBg,
        borderRadius: BorderRadius.circular(11),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 7,
            height: 7,
            decoration: BoxDecoration(
              color: dotColor,
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: dotColor.withValues(alpha: 0.45),
                  blurRadius: 6,
                ),
              ],
            ),
          ),
          const SizedBox(width: 7),
          Flexible(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: compact ? 9.5 : 10,
                    fontWeight: FontWeight.w600,
                    color: palette.textMuted,
                  ),
                ),
                Text(
                  value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: compact ? 11.5 : 12.5,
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

class _MapModeTogglePill extends StatelessWidget {
  const _MapModeTogglePill({
    required this.controller,
    required this.compact,
    this.expandSegments = false,
  });

  final NavigationController controller;
  final bool compact;
  final bool expandSegments;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final isGraph = controller.mapViewMode == MapViewMode.astarGraphUO;

    final citySegment = _ModeSegment(
      label: (compact && !expandSegments) ? 'Peta' : 'Peta Serang',
      selected: !isGraph,
      onTap: () => controller.setMapViewMode(MapViewMode.cityMap),
    );
    final graphSegment = _ModeSegment(
      label: (compact && !expandSegments) ? 'Graf' : 'Graf A*',
      selected: isGraph,
      onTap: () => controller.setMapViewMode(MapViewMode.astarGraphUO),
    );

    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: palette.cardAltBg,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        mainAxisSize: expandSegments ? MainAxisSize.max : MainAxisSize.min,
        children: expandSegments
            ? [
                Expanded(child: citySegment),
                Expanded(child: graphSegment),
              ]
            : [citySegment, graphSegment],
      ),
    );
  }
}

class _ModeSegment extends StatelessWidget {
  const _ModeSegment({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected ? palette.brandPrimary : Colors.transparent,
          borderRadius: BorderRadius.circular(7),
        ),
        child: Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w700,
            color: selected ? palette.onBrandPrimary : palette.textSecondary,
          ),
        ),
      ),
    );
  }
}

class _SpeedSelector extends StatelessWidget {
  const _SpeedSelector({required this.controller, required this.compact});

  final NavigationController controller;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: palette.cardAltBg,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: SimulationSpeed.values.map((speed) {
          final selected = controller.simulationSpeed == speed;
          return GestureDetector(
            onTap: () => controller.setSimulationSpeed(speed),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 160),
              padding: EdgeInsets.symmetric(
                horizontal: compact ? 7 : 9,
                vertical: 5,
              ),
              decoration: BoxDecoration(
                color: selected ? palette.cardBg : Colors.transparent,
                borderRadius: BorderRadius.circular(7),
                boxShadow: selected
                    ? [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.06),
                          blurRadius: 4,
                        ),
                      ]
                    : null,
              ),
              child: Text(
                speed.label,
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                  color: selected ? palette.brandPrimary : palette.textSecondary,
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }
}

class _ActionPillButton extends StatelessWidget {
  const _ActionPillButton({
    required this.icon,
    required this.label,
    required this.onPressed,
  });

  final IconData icon;
  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return HoverGlowContainer(
      glowColor: palette.brandPrimary,
      backgroundColor: palette.cardAltBg,
      borderColor: palette.cardBorder,
      borderRadius: const BorderRadius.all(Radius.circular(11)),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      hoverScale: 1.03,
      hoverGlowOpacity: 0.28,
      onTap: onPressed,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16, color: palette.textSecondary),
          const SizedBox(width: 6),
          Text(
            label,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: palette.textPrimary,
            ),
          ),
        ],
      ),
    );
  }
}

class _HeaderIconButton extends StatelessWidget {
  const _HeaderIconButton({
    required this.tooltip,
    required this.icon,
    required this.onPressed,
  });

  final String tooltip;
  final IconData icon;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return GlowIconButton(
      tooltip: tooltip,
      icon: icon,
      onPressed: onPressed,
      backgroundColor: palette.cardAltBg,
      foregroundColor: palette.textPrimary,
      borderColor: palette.cardBorder,
      glowColor: palette.brandPrimary,
      size: 36,
      iconSize: 18,
    );
  }
}
