import 'package:material_ui/material_ui.dart';

import '../../controllers/navigation_controller.dart';
import '../../core/theme/app_theme.dart';
import '../../models/waypoint.dart';
import '../common/glow_button.dart';

/// Panel sidebar daftar titik tujuan (waypoints) & riwayat perjalanan selesai.
class WaypointListPanel extends StatelessWidget {
  const WaypointListPanel({
    super.key,
    required this.controller,
  });

  final NavigationController controller;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;

    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) {
        final waypoints = controller.waypoints;
        final history = controller.history;

        return Container(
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
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 10),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Daftar Goal State Serang',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: 'SpaceGrotesk',
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: palette.textPrimary,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: palette.brandPrimary.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        '${waypoints.length} Titik',
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                          color: palette.brandPrimary,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Text(
                  'Ketuk Goal State di bawah atau langsung pada peta Serang untuk mencari jalur A*.',
                  style: TextStyle(
                    fontSize: 11,
                    color: palette.textMuted,
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                  children: [
                    for (final wp in waypoints)
                      _WaypointTile(
                        waypoint: wp,
                        isSelected: controller.selectedWaypoint?.id == wp.id,
                        directDistanceKm: controller.straightLineDistanceKm(wp),
                        onTap: () => controller.selectWaypoint(wp),
                      ),
                    if (history.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 4,
                          vertical: 6,
                        ),
                        child: Text(
                          'RIWAYAT RUTE TERAKHIR',
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.5,
                            color: palette.textMuted,
                          ),
                        ),
                      ),
                      for (final item in history.take(4))
                        Container(
                          margin: const EdgeInsets.only(bottom: 6),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            color: palette.cardAltBg,
                            borderRadius: BorderRadius.circular(11),
                          ),
                          child: Row(
                            children: [
                              Icon(
                                Icons.check_circle_rounded,
                                size: 15,
                                color: palette.statusSuccess,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  item.destinationName,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w600,
                                    color: palette.textPrimary,
                                  ),
                                ),
                              ),
                              Text(
                                '${item.distanceKm.toStringAsFixed(1)} km',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: palette.textSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _WaypointTile extends StatelessWidget {
  const _WaypointTile({
    required this.waypoint,
    required this.isSelected,
    required this.directDistanceKm,
    required this.onTap,
  });

  final Waypoint waypoint;
  final bool isSelected;
  final double directDistanceKm;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;

    final badgeColor = switch (waypoint.trafficBadge) {
      TrafficBadge.lancar => palette.statusSuccess,
      TrafficBadge.sedang => palette.statusWarning,
      TrafficBadge.padat => palette.statusDanger,
    };

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: HoverGlowContainer(
        glowColor: waypoint.accentColor,
        backgroundColor: isSelected
            ? palette.brandPrimary.withValues(
                alpha: palette.isDark ? 0.16 : 0.07,
              )
            : palette.cardAltBg,
        borderColor: isSelected ? palette.brandPrimary : palette.cardBorder,
        borderRadius: const BorderRadius.all(Radius.circular(14)),
        padding: const EdgeInsets.all(11),
        hoverScale: 1.015,
        hoverGlowOpacity: 0.24,
        onTap: onTap,
        child: Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: waypoint.accentColor.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  waypoint.icon,
                  size: 18,
                  color: waypoint.accentColor,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      waypoint.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: palette.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      waypoint.district,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 10.5,
                        color: palette.textMuted,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    '~${directDistanceKm.toStringAsFixed(1)} km',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: isSelected
                          ? palette.brandPrimary
                          : palette.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: badgeColor.withValues(alpha: 0.13),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      waypoint.trafficLabel,
                      style: TextStyle(
                        fontSize: 9.5,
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
  }
}

/// Strip pilihan cepat waypoint horizontal untuk tata letak Tablet dan Seluler.
class WaypointQuickStrip extends StatelessWidget {
  const WaypointQuickStrip({
    super.key,
    required this.controller,
  });

  final NavigationController controller;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;

    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) {
        return SizedBox(
          height: 44,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: controller.waypoints.length,
            separatorBuilder: (_, _) => const SizedBox(width: 8),
            itemBuilder: (context, index) {
              final wp = controller.waypoints[index];
              final selected = controller.selectedWaypoint?.id == wp.id;

              return HoverGlowContainer(
                glowColor: selected ? palette.brandPrimary : wp.accentColor,
                backgroundColor:
                    selected ? palette.brandPrimary : palette.cardBg,
                borderColor:
                    selected ? palette.brandPrimary : palette.cardBorder,
                borderRadius: const BorderRadius.all(Radius.circular(12)),
                padding: const EdgeInsets.symmetric(
                  horizontal: 11,
                  vertical: 7,
                ),
                hoverScale: 1.03,
                hoverGlowOpacity: 0.25,
                onTap: () => controller.selectWaypoint(wp),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      wp.icon,
                      size: 15,
                      color: selected ? Colors.white : wp.accentColor,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      wp.name,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: selected ? Colors.white : palette.textPrimary,
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        );
      },
    );
  }
}
