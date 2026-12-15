import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../controllers/navigation_controller.dart';
import '../../core/theme/app_theme.dart';
import '../../models/astar_result.dart';
import '../../models/road_network.dart';

/// Panel ringkas & bersih untuk analisis keputusan rute A* yang menyatukan 3 bagian:
/// 1. **Alasan Pengambilan Rute Terpilih** (ringkas & masuk akal)
/// 2. **Perbandingan Rute** (tiap koridor punya nama & alasan pembeda unik, bisa diketuk pratinjau)
/// 3. **Kesimpulan** (1–2 kalimat padat)
class RouteDecisionAnalysisSection extends StatelessWidget {
  const RouteDecisionAnalysisSection({
    super.key,
    required this.controller,
    this.isCompact = false,
  });

  final NavigationController controller;
  final bool isCompact;

  static String _formatEta(double minutes) {
    final totalMin = math.max(1, minutes.round());
    if (totalMin < 60) return '~$totalMin mnt';
    final h = totalMin ~/ 60;
    final m = totalMin % 60;
    return m == 0 ? '~${h}j' : '~${h}j ${m}m';
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final colorScheme = Theme.of(context).colorScheme;

    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) {
        final result = controller.activeResult;
        final map = controller.map;

        if (result == null || !result.found) {
          return Container(
            padding: EdgeInsets.all(isCompact ? 12 : 14),
            decoration: BoxDecoration(
              color: palette.cardBg,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                color: palette.cardBorder.withValues(alpha: 0.78),
              ),
            ),
            child: Text(
              'Pilih Start State & Goal State untuk melihat ringkasan alasan rute A*, perbandingan koridor, dan kesimpulan.',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                height: 1.4,
              ),
            ),
          );
        }

        final originNode = map.nodeById(result.originNodeId);
        final goalNode = map.nodeById(result.destinationNodeId);
        final originName = controller.activeOriginLabel;
        final goalName =
            controller.selectedWaypoint?.name ??
            goalNode?.label ??
            'Tujuan Aktif';

        final directHaversineKm = (originNode != null && goalNode != null)
            ? map.haversineKm(originNode.position, goalNode.position)
            : 0.0;

        int congestedSegments = 0;
        for (final edgeId in result.edgePath) {
          final edge = map.edgeById(edgeId);
          if (edge != null &&
              (edge.traffic == RoadTraffic.padat ||
                  edge.traffic == RoadTraffic.sedang)) {
            congestedSegments++;
          }
        }

        final candidates = result.routeCandidates;
        final primaryCandidate = candidates.isNotEmpty
            ? candidates.first
            : null;
        final bestAlternative = candidates.length > 1 ? candidates[1] : null;

        final reasonLines = _buildConciseReasons(
          result: result,
          primary: primaryCandidate,
          bestAlt: bestAlternative,
          congestedSegments: congestedSegments,
          controller: controller,
        );

        final conclusionText = _buildConciseConclusion(
          originName: originName,
          goalName: goalName,
          result: result,
          primary: primaryCandidate,
          bestAlt: bestAlternative,
        );

        final showJalanTikusTip =
            !controller.isJalanTikusMode &&
            !result.hasNoRoadAccess &&
            result.metrics.totalDistanceKm <= 65.0;

        return Container(
          padding: EdgeInsets.all(isCompact ? 12 : 14),
          decoration: BoxDecoration(
            color: palette.cardBg,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: palette.cardBorder.withValues(alpha: 0.78),
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(
                  alpha: palette.isDark ? 0.20 : 0.04,
                ),
                blurRadius: 14,
                offset: const Offset(0, 5),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Peringatan khusus jika tujuan di laut / gunung / area tanpa jalan
              if (result.hasNoRoadAccess &&
                  result.offRoadWarningMessage != null) ...[
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF59E0B).withValues(
                      alpha: palette.isDark ? 0.20 : 0.11,
                    ),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: const Color(0xFFD97706).withValues(alpha: 0.55),
                    ),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Padding(
                        padding: EdgeInsets.only(top: 1),
                        child: Icon(
                          Icons.warning_amber_rounded,
                          size: 16,
                          color: Color(0xFFD97706),
                        ),
                      ),
                      const SizedBox(width: 7),
                      Expanded(
                        child: Text(
                          result.offRoadWarningMessage!,
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(
                                color: palette.textPrimary,
                                fontSize: 11,
                                height: 1.38,
                              ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
              ],

              // BAGIAN 1: ALASAN PENGAMBILAN RUTE TERPILIH (RINGKAS & BERSIH)
              _CompactHeading(
                icon: Icons.psychology_alt_rounded,
                title: 'Alasan Pengambilan Rute Terpilih',
                color: colorScheme.primary,
              ),
              const SizedBox(height: 7),
              Wrap(
                spacing: 6,
                runSpacing: 5,
                children: [
                  _MiniStatChip(
                    label: 'g(n)',
                    value: '${result.metrics.totalDistanceKm.toStringAsFixed(1)} km',
                    color: colorScheme.secondary,
                  ),
                  _MiniStatChip(
                    label: 'h(n)',
                    value: '${directHaversineKm.toStringAsFixed(1)} km',
                    color: palette.statusWarning,
                  ),
                  _MiniStatChip(
                    label: 'f(n)',
                    value: '${result.metrics.weightedCost.toStringAsFixed(1)} km',
                    color: palette.statusSuccess,
                    filled: true,
                  ),
                ],
              ),
              const SizedBox(height: 8),
              for (int i = 0; i < reasonLines.length; i++) ...[
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Icon(
                        reasonLines[i].icon,
                        size: 13.5,
                        color: reasonLines[i].color,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        reasonLines[i].text,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: palette.textPrimary,
                          fontSize: 11.2,
                          height: 1.38,
                        ),
                      ),
                    ),
                  ],
                ),
                if (i < reasonLines.length - 1) const SizedBox(height: 5),
              ],

              // Rekomendasi 1-ketuk untuk mengaktifkan Jalan Tikus bila relevan
              if (showJalanTikusTip) ...[
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFEA580C).withValues(
                      alpha: palette.isDark ? 0.16 : 0.08,
                    ),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: const Color(0xFFEA580C).withValues(alpha: 0.35),
                    ),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.two_wheeler_rounded,
                        size: 14,
                        color: Color(0xFFEA580C),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          'Ingin pintasan motor lebih dekat? Coba Jalan Tikus.',
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(
                                fontSize: 10.6,
                                fontWeight: FontWeight.w600,
                                color: palette.textPrimary,
                              ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      InkWell(
                        onTap: () => controller.setJalanTikusMode(true),
                        borderRadius: BorderRadius.circular(8),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3.5,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFFEA580C),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: const Text(
                            'Aktifkan',
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w800,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],

              Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Divider(
                  height: 1,
                  color: palette.cardBorder.withValues(alpha: 0.7),
                ),
              ),

              // BAGIAN 2: PERBANDINGAN RUTE (RINGKAS, ALASAN BERBEDA TIAP KANDIDAT)
              _CompactHeading(
                icon: Icons.compare_arrows_rounded,
                title: 'Perbandingan Rute',
                trailing: '${candidates.length} Opsi',
                color: palette.brandSecondary,
              ),
              const SizedBox(height: 6),
              if (candidates.isEmpty)
                Text(
                  'Belum ada koridor pembanding untuk titik ini.',
                  style: Theme.of(context).textTheme.bodySmall,
                )
              else
                for (int i = 0; i < candidates.length; i++) ...[
                  _SlimRouteCompareRow(
                    candidate: candidates[i],
                    primary: candidates.first,
                    isPreviewed: controller.previewAlternativeIndex == i,
                    onTap: candidates[i].isPrimaryOptimal
                        ? () {
                            if (controller.previewAlternativeIndex != -1) {
                              controller.selectPreviewAlternative(-1);
                            }
                          }
                        : () {
                            final next =
                                controller.previewAlternativeIndex == i
                                ? -1
                                : i;
                            controller.selectPreviewAlternative(next);
                          },
                  ),
                  if (i < candidates.length - 1) const SizedBox(height: 6),
                ],

              Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Divider(
                  height: 1,
                  color: palette.cardBorder.withValues(alpha: 0.7),
                ),
              ),

              // BAGIAN 3: KESIMPULAN (PADAT 1-2 KALIMAT)
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 9,
                ),
                decoration: BoxDecoration(
                  color: palette.statusSuccess.withValues(
                    alpha: palette.isDark ? 0.14 : 0.08,
                  ),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: palette.statusSuccess.withValues(alpha: 0.35),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _CompactHeading(
                      icon: Icons.fact_check_rounded,
                      title: 'Kesimpulan',
                      color: palette.statusSuccess,
                    ),
                    const SizedBox(height: 5),
                    Text(
                      conclusionText,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: palette.textPrimary,
                        fontSize: 11.2,
                        fontWeight: FontWeight.w600,
                        height: 1.42,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  List<_ReasonLine> _buildConciseReasons({
    required AStarResult result,
    required RouteAlternativeCandidate? primary,
    required RouteAlternativeCandidate? bestAlt,
    required int congestedSegments,
    required NavigationController controller,
  }) {
    final lines = <_ReasonLine>[];
    final primaryName = primary?.title ?? 'koridor jalan utama';

    if (bestAlt != null) {
      final savedKm = bestAlt.totalDistanceKm - result.metrics.totalDistanceKm;
      final savedMin =
          bestAlt.estimatedMinutes - result.metrics.estimatedMinutes;
      if (savedKm >= 0.15) {
        final minStr = savedMin >= 1.0 ? ' (~${savedMin.round()} mnt)' : '';
        lines.add(
          _ReasonLine(
            icon: Icons.check_circle_rounded,
            color: const Color(0xFF047857),
            text:
                '$primaryName dipilih karena paling langsung — hemat ${savedKm.toStringAsFixed(1)} km$minStr dibanding ${bestAlt.title}.',
          ),
        );
      } else {
        lines.add(
          _ReasonLine(
            icon: Icons.check_circle_rounded,
            color: const Color(0xFF047857),
            text:
                '$primaryName memiliki skor f(n) terendah (${result.metrics.weightedCost.toStringAsFixed(1)} km) dengan alur jalan lebih stabil.',
          ),
        );
      }
    } else {
      lines.add(
        _ReasonLine(
          icon: Icons.check_circle_rounded,
          color: const Color(0xFF047857),
          text:
              'Mengikuti $primaryName non-tol dengan biaya f(n) terendah (${result.metrics.weightedCost.toStringAsFixed(1)} km).',
        ),
      );
    }

    if (result.usesJalanTikus) {
      lines.add(
        const _ReasonLine(
          icon: Icons.two_wheeler_rounded,
          color: Color(0xFFEA580C),
          text:
              'Memanfaatkan jalur pintas khusus motor (Jalan Tikus) untuk memotong ruas utama.',
        ),
      );
    } else if (controller.activeTrafficObstacleCount > 0 &&
        !controller.isNoObstaclesMode) {
      lines.add(
        _ReasonLine(
          icon: Icons.traffic_rounded,
          color: const Color(0xFFD97706),
          text:
              'Otomatis menghindari ${controller.activeTrafficObstacleCount} titik hambatan/macet aktif.',
        ),
      );
    } else if (congestedSegments == 0) {
      lines.add(
        _ReasonLine(
          icon: Icons.route_rounded,
          color: const Color(0xFF0A3981),
          text:
              'Sepenuhnya di jalan raya nasional/arteri non-tol yang lancar (~${result.metrics.averageSpeedKmh.round()} km/jam).',
        ),
      );
    }

    return lines;
  }

  String _buildConciseConclusion({
    required String originName,
    required String goalName,
    required AStarResult result,
    required RouteAlternativeCandidate? primary,
    required RouteAlternativeCandidate? bestAlt,
  }) {
    if (result.hasNoRoadAccess && result.isCompletelyOffRoad) {
      return 'Tidak ada jalur motor ke $goalName (laut/gunung/non-jalan). Peta menampilkan panduan jalur titik-titik seperti jalan kaki.';
    }

    final dist = '${result.metrics.totalDistanceKm.toStringAsFixed(1)} km';
    final eta = _formatEta(result.metrics.estimatedMinutes);
    final routeTitle = primary?.title ?? 'Jalur Utama A*';

    if (result.hasNoRoadAccess) {
      return 'Dari $originName ke $goalName direkomendasikan $routeTitle ($dist, $eta) hingga jalan terdekat, lalu dilanjutkan jalur titik-titik seperti jalan kaki.';
    }

    if (bestAlt != null) {
      final savedKm = bestAlt.totalDistanceKm - result.metrics.totalDistanceKm;
      if (savedKm >= 0.15) {
        return 'Rute terbaik $originName → $goalName adalah $routeTitle ($dist, $eta), hemat ${savedKm.toStringAsFixed(1)} km dari ${bestAlt.title}.';
      }
    }

    return 'Rute terbaik $originName → $goalName adalah $routeTitle dengan jarak $dist dan estimasi $eta.';
  }
}

class _ReasonLine {
  const _ReasonLine({
    required this.icon,
    required this.color,
    required this.text,
  });

  final IconData icon;
  final Color color;
  final String text;
}

class _CompactHeading extends StatelessWidget {
  const _CompactHeading({
    required this.icon,
    required this.title,
    required this.color,
    this.trailing,
  });

  final IconData icon;
  final String title;
  final Color color;
  final String? trailing;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Icon(icon, size: 15, color: color),
        const SizedBox(width: 6),
        Expanded(
          child: Wrap(
            spacing: 6,
            runSpacing: 3,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                title,
                style: Theme.of(context).textTheme.titleSmall?.copyWith(
                  fontFamily: 'BricolageGrotesque',
                  fontSize: 13.0,
                  fontWeight: FontWeight.w800,
                ),
              ),
              if (trailing != null)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6.5,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(RidingRadius.pill),
                  ),
                  child: Text(
                    trailing!,
                    style: TextStyle(
                      fontSize: 9.5,
                      fontWeight: FontWeight.w800,
                      color: color,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _MiniStatChip extends StatelessWidget {
  const _MiniStatChip({
    required this.label,
    required this.value,
    required this.color,
    this.filled = false,
  });

  final String label;
  final String value;
  final Color color;
  final bool filled;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7.5, vertical: 3.5),
      decoration: BoxDecoration(
        color: filled ? color : palette.cardAltBg,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: color.withValues(alpha: filled ? 0.9 : 0.35),
        ),
      ),
      child: Text(
        '$label $value',
        style: TextStyle(
          fontSize: 10.3,
          fontWeight: FontWeight.w700,
          color: filled ? Colors.white : palette.textPrimary,
        ),
      ),
    );
  }
}

class _SlimRouteCompareRow extends StatelessWidget {
  const _SlimRouteCompareRow({
    required this.candidate,
    required this.primary,
    required this.isPreviewed,
    required this.onTap,
  });

  final RouteAlternativeCandidate candidate;
  final RouteAlternativeCandidate primary;
  final bool isPreviewed;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final bool isOptimal = candidate.isPrimaryOptimal;

    final Color accent = isOptimal
        ? palette.statusSuccess
        : isPreviewed
        ? const Color(0xFF0284C7)
        : candidate.usesJalanTikus
        ? const Color(0xFFEA580C)
        : palette.textSecondary;

    final String badge = isOptimal
        ? 'TERPILIH'
        : isPreviewed
        ? 'PRATINJAU'
        : candidate.usesJalanTikus
        ? 'JALAN TIKUS'
        : 'ALTERNATIF';

    final double deltaKm = candidate.totalDistanceKm - primary.totalDistanceKm;
    final String deltaText = isOptimal
        ? ''
        : (deltaKm >= 0.1
              ? ' (+${deltaKm.toStringAsFixed(1)} km)'
              : (deltaKm <= -0.1 ? ' (${deltaKm.toStringAsFixed(1)} km)' : ''));

    final etaLabel = RouteDecisionAnalysisSection._formatEta(
      candidate.estimatedMinutes,
    );

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            color: isOptimal
                ? palette.statusSuccess.withValues(
                    alpha: palette.isDark ? 0.13 : 0.06,
                  )
                : isPreviewed
                ? const Color(0xFF0284C7).withValues(
                    alpha: palette.isDark ? 0.16 : 0.08,
                  )
                : palette.cardAltBg,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: (isOptimal || isPreviewed)
                  ? accent.withValues(alpha: 0.6)
                  : palette.cardBorder,
              width: (isOptimal || isPreviewed) ? 1.3 : 1.0,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Text(
                      candidate.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        fontSize: 11.8,
                        fontWeight: FontWeight.w800,
                        color: palette.textPrimary,
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: (isOptimal || isPreviewed)
                          ? accent
                          : accent.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      badge,
                      style: TextStyle(
                        fontSize: 8.8,
                        fontWeight: FontWeight.w800,
                        color: (isOptimal || isPreviewed)
                            ? Colors.white
                            : accent,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 3),
              Text(
                '${candidate.totalDistanceKm.toStringAsFixed(1)} km$deltaText  ·  $etaLabel  ·  f=${candidate.fScore.toStringAsFixed(1)}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 10.6,
                  fontWeight: FontWeight.w700,
                  color: isOptimal ? palette.statusSuccess : palette.textPrimary,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                isPreviewed
                    ? '${candidate.comparisonReason} · Sedang dipratinjau di peta'
                    : candidate.comparisonReason,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  fontSize: 10.4,
                  color: palette.textSecondary,
                  height: 1.32,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
