import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../controllers/navigation_controller.dart';
import '../../core/theme/app_theme.dart';
import '../../models/ride_state.dart';
import '../common/glow_button.dart';

/// Kartu status langsung (Estimasi Kedatangan/ETA, progres perjalanan,
/// profil pengendara) serta tombol kontrol utama "Mulai Perjalanan".
class LiveRideCard extends StatelessWidget {
  const LiveRideCard({
    super.key,
    required this.controller,
    this.isCompact = false,
  });

  final NavigationController controller;
  final bool isCompact;

  String _formatClockTime(DateTime dt) {
    final hh = dt.hour.toString().padLeft(2, '0');
    final mm = dt.minute.toString().padLeft(2, '0');
    return '$hh:$mm';
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;

    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) {
        final result = controller.activeResult;
        final hasValidRoute =
            result != null && result.found && result.nodePath.length >= 2;
        final isSameOriginGoal =
            controller.selectedWaypoint != null &&
            controller.selectedWaypoint!.nodeId ==
                controller.riderOriginNodeId &&
            !hasValidRoute;
        final phase = controller.phase;
        final destName =
            controller.selectedWaypoint?.name ?? 'Belum ada Goal State dipilih';

        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Kartu Gelap Kontras Tinggi: Estimasi Kedatangan (ETA) & Progres Live
            ValueListenableBuilder<double>(
              valueListenable: controller.rideProgress,
              builder: (context, progressVal, _) {
                final now = DateTime.now();
                final remMinutes = controller.remainingMinutes;
                final etaMin = now.add(
                  Duration(seconds: (remMinutes * 60).round()),
                );
                final etaMax = etaMin.add(const Duration(minutes: 2));

                final etaTitle = !hasValidRoute
                    ? '--:-- WIB'
                    : phase == RidePhase.arrived
                    ? 'Tiba (${_formatClockTime(now)} WIB)'
                    : '${_formatClockTime(etaMin)} - ${_formatClockTime(etaMax)}';

                final remainingMinsLabel = isSameOriginGoal
                    ? 'Start & tujuan sama di $destName · Uji dari Mall of Serang'
                    : !hasValidRoute
                    ? 'Ketuk Goal State di peta untuk menghitung ETA'
                    : phase == RidePhase.arrived
                    ? 'Perjalanan selesai · ${result.metrics.totalDistanceKm.toStringAsFixed(2)} km ditempuh'
                    : '~${math.max(1, remMinutes.ceil())} mnt lagi · ${controller.remainingDistanceKm.toStringAsFixed(2)} km tersisa';

                final pct = phase == RidePhase.arrived
                    ? 100
                    : (phase == RidePhase.riding || phase == RidePhase.paused)
                    ? (progressVal * 100).round().clamp(0, 100)
                    : 0;

                final speed = controller.currentRiderSpeedKmh.round();

                final (badgeText, badgeColor) = switch (phase) {
                  RidePhase.riding => ('LIVE', palette.statusSuccess),
                  RidePhase.paused => ('JEDA', palette.statusWarning),
                  RidePhase.arrived => ('TIBA', palette.statusSuccess),
                  RidePhase.searchingPath => ('PROSES', palette.statusWarning),
                  RidePhase.routeReady => ('SIAP', palette.brandPrimary),
                  RidePhase.idle => ('SIAGA', palette.textMuted),
                };

                return Container(
                  padding: EdgeInsets.all(isCompact ? 14 : 16),
                  decoration: BoxDecoration(
                    color: palette.etaCardBg,
                    borderRadius: BorderRadius.circular(20),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.18),
                        blurRadius: 20,
                        offset: const Offset(0, 8),
                      ),
                    ],
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 40,
                            height: 40,
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.08),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: const Icon(
                              Icons.two_wheeler_rounded,
                              color: Colors.white,
                              size: 20,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Estimasi Kedatangan',
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w500,
                                    color: palette.etaTextSecondary,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  etaTitle,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: Theme.of(context)
                                      .textTheme
                                      .headlineSmall
                                      ?.copyWith(
                                        fontFamily: 'BricolageGrotesque',
                                        fontSize: isCompact ? 17 : 19,
                                        color: palette.etaTextPrimary,
                                      ),
                                ),
                              ],
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 9,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: badgeColor,
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Container(
                                  width: 6,
                                  height: 6,
                                  decoration: const BoxDecoration(
                                    color: Colors.white,
                                    shape: BoxShape.circle,
                                  ),
                                ),
                                const SizedBox(width: 5),
                                Text(
                                  badgeText,
                                  style: const TextStyle(
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w800,
                                    color: Colors.white,
                                    letterSpacing: 0.4,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Text(
                        remainingMinsLabel,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          color: palette.etaTextSecondary,
                        ),
                      ),
                      const SizedBox(height: 12),
                      // Bar Progres Perjalanan & Telemetri Kecepatan
                      ClipRRect(
                        borderRadius: BorderRadius.circular(99),
                        child: LinearProgressIndicator(
                          value: phase == RidePhase.arrived
                              ? 1.0
                              : (phase == RidePhase.riding ||
                                    phase == RidePhase.paused)
                              ? progressVal
                              : 0.0,
                          minHeight: 7,
                          backgroundColor: Colors.white.withValues(alpha: 0.10),
                          valueColor: AlwaysStoppedAnimation<Color>(
                            phase == RidePhase.arrived ||
                                    phase == RidePhase.riding
                                ? palette.statusSuccess
                                : palette.brandPrimary,
                          ),
                        ),
                      ),
                      const SizedBox(height: 9),
                      Row(
                        children: [
                          Icon(
                            Icons.flag_rounded,
                            size: 13,
                            color: palette.etaTextSecondary,
                          ),
                          const SizedBox(width: 5),
                          Expanded(
                            child: Text(
                              destName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                                color: palette.etaTextPrimary,
                              ),
                            ),
                          ),
                          Text(
                            '$speed km/jam · $pct%',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: palette.statusSuccess,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                );
              },
            ),

            const SizedBox(height: 12),

            // Tombol Kontrol Utama: "Mulai Perjalanan"
            _PrimaryRideActionRow(
              controller: controller,
              hasValidRoute: hasValidRoute,
              isSameOriginGoal: isSameOriginGoal,
              phase: phase,
            ),

            const SizedBox(height: 12),

            // Kartu Info Pengendara (Rider Profile Card)
            _RiderInfoCard(controller: controller),
          ],
        );
      },
    );
  }
}

class _PrimaryRideActionRow extends StatelessWidget {
  const _PrimaryRideActionRow({
    required this.controller,
    required this.hasValidRoute,
    required this.isSameOriginGoal,
    required this.phase,
  });

  final NavigationController controller;
  final bool hasValidRoute;
  final bool isSameOriginGoal;
  final RidePhase phase;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;

    final String buttonLabel;
    final IconData buttonIcon;
    final Color buttonColor;
    final VoidCallback? onPressed;

    if (isSameOriginGoal) {
      final targetId = controller.selectedWaypoint?.nodeId ?? 'n_alun_alun';
      final demoOrigin = targetId == 'n_alun_alun' ? 'n_ciceri' : 'n_alun_alun';
      buttonLabel = targetId == 'n_alun_alun'
          ? 'Tes Mall → Alun-Alun (1 Arah)'
          : 'Mulai dari Alun-Alun Serang';
      buttonIcon = Icons.u_turn_right_rounded;
      buttonColor = palette.isDark
          ? const Color(0xFF7C3AED)
          : const Color(0xFF6D28D9);
      onPressed = () => controller.selectPresetRoute(
        demoOrigin,
        targetId,
        enableOneWay: targetId == 'n_alun_alun',
      );
    } else if (!hasValidRoute) {
      buttonLabel = 'Mulai Perjalanan';
      buttonIcon = Icons.navigation_rounded;
      buttonColor = palette.brandPrimary;
      onPressed = null;
    } else if (phase == RidePhase.riding) {
      buttonLabel = 'Jeda Perjalanan';
      buttonIcon = Icons.pause_rounded;
      buttonColor = palette.statusWarning;
      onPressed = controller.pauseRide;
    } else if (phase == RidePhase.paused) {
      buttonLabel = 'Lanjutkan Perjalanan';
      buttonIcon = Icons.play_arrow_rounded;
      buttonColor = palette.statusSuccess;
      onPressed = controller.startOrResumeRide;
    } else if (phase == RidePhase.arrived) {
      buttonLabel = 'Ulangi Perjalanan';
      buttonIcon = Icons.replay_rounded;
      buttonColor = palette.brandPrimary;
      onPressed = controller.startOrResumeRide;
    } else {
      buttonLabel = 'Mulai Perjalanan';
      buttonIcon = Icons.navigation_rounded;
      buttonColor = palette.brandPrimary;
      onPressed = controller.startOrResumeRide;
    }

    return Row(
      children: [
        Expanded(
          child: SizedBox(
            height: 48,
            child: GlowActionButton(
              label: buttonLabel,
              icon: buttonIcon,
              backgroundColor: buttonColor,
              foregroundColor: Colors.white,
              glowColor: buttonColor,
              borderRadius: const BorderRadius.all(Radius.circular(14)),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              textStyle: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.1,
              ),
              iconSize: 20,
              expandWidth: true,
              elevationGlow: 1.25,
              onPressed: onPressed,
            ),
          ),
        ),
        if (phase == RidePhase.arrived || phase == RidePhase.paused) ...[
          const SizedBox(width: 8),
          Tooltip(
            message: 'Kembali ke Start State Alun-Alun Serang',
            child: SizedBox(
              height: 48,
              width: 48,
              child: GlowIconButton(
                icon: Icons.home_rounded,
                tooltip: 'Kembali ke Start State Alun-Alun Serang',
                onPressed: controller.resetToHub,
                backgroundColor: palette.cardBg,
                foregroundColor: palette.textPrimary,
                borderColor: Colors.transparent,
                glowColor: palette.brandPrimary,
                size: 48,
                iconSize: 20,
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _RiderInfoCard extends StatelessWidget {
  const _RiderInfoCard({required this.controller});

  final NavigationController controller;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final rider = controller.rider;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: palette.cardBg,
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(
              alpha: palette.isDark ? 0.22 : 0.045,
            ),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [palette.brandSecondary, palette.brandPrimary],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(13),
            ),
            alignment: Alignment.center,
            child: Text(
              rider.initials,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 15,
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
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: palette.textPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '${rider.vehicleModel} · ${rider.plateNumber}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w500,
                    color: palette.textSecondary,
                  ),
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    Icon(
                      Icons.star_rounded,
                      size: 14,
                      color: palette.statusWarning,
                    ),
                    const SizedBox(width: 3),
                    Expanded(
                      child: Text(
                        '${rider.rating} · ${rider.completedTrips + controller.completedRidesCount} perjalanan',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: palette.textMuted,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
            decoration: BoxDecoration(
              color: palette.cardAltBg,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.gps_fixed_rounded,
                  size: 13,
                  color: palette.statusSuccess,
                ),
                const SizedBox(width: 4),
                Text(
                  'GPS Aktif',
                  style: TextStyle(
                    fontSize: 10.5,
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
