import 'package:material_ui/material_ui.dart';

import '../../controllers/navigation_controller.dart';
import '../../core/theme/app_theme.dart';
import '../../models/ride_state.dart';

/// Panel metrik analitis real-time untuk menampilkan hasil perhitungan algoritma A*:
/// Total Jarak, Jalur yang Dicek, dan Durasi Pencarian.
class MetricsPanel extends StatelessWidget {
  const MetricsPanel({
    super.key,
    required this.controller,
    this.isCompact = false,
  });

  final NavigationController controller;
  final bool isCompact;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;

    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) {
        final result = controller.activeResult;
        final metrics = (result != null && result.found) ? result.metrics : null;

        return ValueListenableBuilder<double>(
          valueListenable: controller.searchProgress,
          builder: (context, searchVal, _) {
            final evaluatedCount = result == null
                ? 0
                : controller.liveEvaluatedBranchesCount;
            final coveragePct = metrics != null
                ? (metrics.networkCoverageRatio * 100).toStringAsFixed(1)
                : '0.0';

            final distanceTitle = metrics != null
                ? '${metrics.totalDistanceKm.toStringAsFixed(2)} km'
                : '-- km';
            final distanceSub = metrics != null
                ? '${metrics.segmentCount} ruas jalan · ${_formatCompactEta(metrics.estimatedMinutes)}'
                : 'Pilih titik Goal State';

            final checkedTitle = result == null
                ? '-- ruas'
                : '$evaluatedCount ruas';
            final checkedSub = controller.phase == RidePhase.searchingPath
                ? 'Menelusuri cabang jalan...'
                : metrics != null
                ? '$coveragePct% jaringan jalan'
                : 'Menunggu rute';

            final durationTitle = result == null
                ? '-- ms'
                : '${result.metrics.searchDurationMs.toStringAsFixed(2)} ms';
            final durationSub = metrics != null
                ? 'Bobot rute ${metrics.weightedCost.toStringAsFixed(0)}'
                : 'Stopwatch A* Graf';

            final cards = [
              _MetricCard(
                icon: Icons.route_rounded,
                accentColor: palette.brandSecondary,
                label: 'Total Jarak',
                value: distanceTitle,
                subtitle: distanceSub,
                compact: isCompact,
              ),
              _MetricCard(
                icon: Icons.hub_rounded,
                accentColor: palette.brandPrimary,
                label: 'Jalur yang Dicek',
                value: checkedTitle,
                subtitle: checkedSub,
                compact: isCompact,
              ),
              _MetricCard(
                icon: Icons.timer_outlined,
                accentColor: palette.statusSuccess,
                label: 'Durasi Pencarian',
                value: durationTitle,
                subtitle: durationSub,
                compact: isCompact,
              ),
            ];

            if (isCompact) {
              return Row(
                children: [
                  Expanded(child: cards[0]),
                  const SizedBox(width: 8),
                  Expanded(child: cards[1]),
                  const SizedBox(width: 8),
                  Expanded(child: cards[2]),
                ],
              );
            }

            return Row(
              children: [
                Expanded(child: cards[0]),
                const SizedBox(width: 12),
                Expanded(child: cards[1]),
                const SizedBox(width: 12),
                Expanded(child: cards[2]),
              ],
            );
          },
        );
      },
    );
  }

  static String _formatCompactEta(double minutes) {
    final totalMin = minutes.round().clamp(1, 9999);
    if (totalMin < 60) return '~$totalMin mnt';
    final h = totalMin ~/ 60;
    final m = totalMin % 60;
    return m == 0 ? '~${h}j' : '~${h}j ${m}m';
  }
}

class _MetricCard extends StatelessWidget {
  const _MetricCard({
    required this.icon,
    required this.accentColor,
    required this.label,
    required this.value,
    required this.subtitle,
    required this.compact,
  });

  final IconData icon;
  final Color accentColor;
  final String label;
  final String value;
  final String subtitle;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;

    return Container(
      padding: EdgeInsets.all(compact ? 10 : 14),
      decoration: BoxDecoration(
        color: palette.cardBg,
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: palette.isDark ? 0.24 : 0.045),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          if (!compact) ...[
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: accentColor.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(icon, color: accentColor, size: 20),
            ),
            const SizedBox(width: 12),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    if (compact) ...[
                      Icon(icon, color: accentColor, size: 13),
                      const SizedBox(width: 4),
                    ],
                    Expanded(
                      child: Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: compact ? 10.5 : 11.5,
                          fontWeight: FontWeight.w600,
                          color: palette.textSecondary,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 3),
                Text(
                  value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    fontFamily: 'BricolageGrotesque',
                    fontSize: compact ? 15 : 18.5,
                    color: palette.textPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: compact ? 9.5 : 11,
                    fontWeight: FontWeight.w500,
                    color: palette.textMuted,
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
