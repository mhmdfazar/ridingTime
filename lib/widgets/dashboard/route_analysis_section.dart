import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../controllers/navigation_controller.dart';
import '../../core/theme/app_theme.dart';
import '../../models/astar_result.dart';
import '../../models/road_network.dart';

/// Panel analisis keputusan rute A* yang terstruktur dalam 3 bagian:
/// 1. **Alasan Pengambilan Rute Terpilih** (`g(n)`, `h(n)`, `f(n)`, kelas jalan, & pengaturan aktif)
/// 2. **Perbandingan Rute** (Rute Optimal A* vs 1–2 Rute Alternatif yang dapat dipratinjau di peta)
/// 3. **Kesimpulan** (ringkasan 2–3 kalimat padat tentang rekomendasi rute & penghematannya)
class RouteDecisionAnalysisSection extends StatelessWidget {
  const RouteDecisionAnalysisSection({
    super.key,
    required this.controller,
    this.isCompact = false,
  });

  final NavigationController controller;
  final bool isCompact;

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
          return _SectionShell(
            palette: palette,
            isCompact: isCompact,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _SectionHeaderRow(
                  icon: Icons.analytics_rounded,
                  title: 'Analisis Keputusan Rute A*',
                  accentColor: colorScheme.primary,
                ),
                const SizedBox(height: 8),
                Text(
                  'Pilih Start State dan Goal State untuk melihat alasan pemilihan rute A*, perbandingan rute alternatif, serta kesimpulan.',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    height: 1.45,
                  ),
                ),
              ],
            ),
          );
        }

        final originNode = map.nodeById(result.originNodeId);
        final goalNode = map.nodeById(result.destinationNodeId);
        final originName = controller.activeOriginLabel;
        final goalName =
            controller.selectedWaypoint?.name ??
            goalNode?.label ??
            'Goal State Aktif';

        final directHaversineKm = (originNode != null && goalNode != null)
            ? map.haversineKm(originNode.position, goalNode.position)
            : 0.0;

        // Ringkasan kelas jalan & kelancaran pada jalur optimal terpilih
        int smoothSegments = 0;
        int congestedSegments = 0;
        int jalanTikusSegments = 0;
        int arterialOrMainSegments = 0;

        for (final edgeId in result.edgePath) {
          final edge = map.edgeById(edgeId);
          if (edge == null) continue;
          if (edge.traffic == RoadTraffic.lancar) smoothSegments++;
          if (edge.traffic == RoadTraffic.padat ||
              edge.traffic == RoadTraffic.sedang) {
            congestedSegments++;
          }
          if (edge.isJalanTikus) jalanTikusSegments++;
          if (edge.roadClass == RoadClass.arterial ||
              edge.roadClass == RoadClass.avenue) {
            arterialOrMainSegments++;
          }
        }

        final candidates = result.routeCandidates;
        final primaryCandidate = candidates.isNotEmpty
            ? candidates.first
            : null;
        final bestAlternative = candidates.length > 1 ? candidates[1] : null;

        final reasonBullets = _buildReasonBullets(
          result: result,
          directHaversineKm: directHaversineKm,
          smoothSegments: smoothSegments,
          congestedSegments: congestedSegments,
          jalanTikusSegments: jalanTikusSegments,
          arterialOrMainSegments: arterialOrMainSegments,
          controller: controller,
        );

        final conclusionText = _buildConclusionText(
          originName: originName,
          goalName: goalName,
          result: result,
          primary: primaryCandidate,
          bestAlternative: bestAlternative,
          controller: controller,
        );

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (result.hasNoRoadAccess &&
                result.offRoadWarningMessage != null) ...[
              Container(
                padding: EdgeInsets.all(isCompact ? 11 : 13),
                decoration: BoxDecoration(
                  color: const Color(0xFFF59E0B).withValues(
                    alpha: palette.isDark ? 0.20 : 0.12,
                  ),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: const Color(0xFFD97706).withValues(alpha: 0.65),
                  ),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Padding(
                      padding: EdgeInsets.only(top: 1),
                      child: Icon(
                        Icons.warning_amber_rounded,
                        size: 18,
                        color: Color(0xFFD97706),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Peringatan: Tidak Ada Jalur Motor Langsung',
                            style: Theme.of(context).textTheme.titleSmall
                                ?.copyWith(
                                  fontFamily: 'BricolageGrotesque',
                                  fontSize: 12.6,
                                  fontWeight: FontWeight.w800,
                                  color: palette.isDark
                                      ? const Color(0xFFFDE68A)
                                      : const Color(0xFF92400E),
                                ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            result.offRoadWarningMessage!,
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(
                                  color: palette.textPrimary,
                                  fontSize: 11.2,
                                  height: 1.42,
                                ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              SizedBox(height: isCompact ? 10 : 12),
            ],

            // BAGIAN 1: ALASAN PENGAMBILAN RUTE TERPILIH
            _SectionShell(
              palette: palette,
              isCompact: isCompact,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _SectionHeaderRow(
                    icon: Icons.psychology_alt_rounded,
                    title: 'Alasan Pengambilan Rute Terpilih',
                    badgeText: 'Skor f(n) Terendah',
                    accentColor: colorScheme.primary,
                  ),
                  const SizedBox(height: 9),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      _MetricPill(
                        label: 'g(n) Nyata',
                        value:
                            '${result.metrics.totalDistanceKm.toStringAsFixed(2)} km',
                        color: colorScheme.secondary,
                      ),
                      _MetricPill(
                        label: 'h(Start) Haversine',
                        value: '${directHaversineKm.toStringAsFixed(2)} km',
                        color: palette.statusWarning,
                      ),
                      _MetricPill(
                        label: 'f(n) Akhir',
                        value:
                            '${result.metrics.weightedCost.toStringAsFixed(2)} km',
                        color: palette.statusSuccess,
                        emphasized: true,
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  for (int i = 0; i < reasonBullets.length; i++) ...[
                    _ReasonBulletRow(
                      icon: reasonBullets[i].icon,
                      color: reasonBullets[i].color,
                      text: reasonBullets[i].text,
                    ),
                    if (i < reasonBullets.length - 1) const SizedBox(height: 6),
                  ],
                ],
              ),
            ),

            SizedBox(height: isCompact ? 10 : 12),

            // BAGIAN 2: PERBANDINGAN RUTE (OPTIMAL VS ALTERNATIF)
            _SectionShell(
              palette: palette,
              isCompact: isCompact,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _SectionHeaderRow(
                    icon: Icons.compare_arrows_rounded,
                    title: 'Perbandingan Rute',
                    badgeText: '${candidates.length} Kandidat',
                    accentColor: palette.brandSecondary,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    candidates.length > 1
                        ? 'Ketuk kartu rute alternatif untuk melihat pratinjau jalurnya langsung di peta.'
                        : 'Hanya tersedia satu koridor jalan legal sesuai pengaturan aktif saat ini.',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      fontSize: 11,
                      height: 1.38,
                    ),
                  ),
                  const SizedBox(height: 9),
                  if (candidates.isEmpty)
                    Text(
                      'Belum ada rute pembanding untuk titik yang sama.',
                      style: Theme.of(context).textTheme.bodySmall,
                    )
                  else
                    for (int i = 0; i < candidates.length; i++) ...[
                      _RouteCandidateCompareCard(
                        candidate: candidates[i],
                        primary: candidates.first,
                        isPreviewed: controller.previewAlternativeIndex == i,
                        isCompact: isCompact,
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
                      if (i < candidates.length - 1) const SizedBox(height: 8),
                    ],
                ],
              ),
            ),

            SizedBox(height: isCompact ? 10 : 12),

            // BAGIAN 3: KESIMPULAN
            Container(
              padding: EdgeInsets.all(isCompact ? 12 : 14),
              decoration: BoxDecoration(
                color: palette.statusSuccess.withValues(
                  alpha: palette.isDark ? 0.16 : 0.08,
                ),
                borderRadius: BorderRadius.circular(18),
                border: Border.all(
                  color: palette.statusSuccess.withValues(alpha: 0.42),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _SectionHeaderRow(
                    icon: Icons.fact_check_rounded,
                    title: 'Kesimpulan',
                    badgeText: 'Rekomendasi A*',
                    accentColor: palette.statusSuccess,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    conclusionText,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: palette.textPrimary,
                      fontSize: isCompact ? 11.8 : 12.2,
                      fontWeight: FontWeight.w600,
                      height: 1.5,
                    ),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  List<_ReasonItem> _buildReasonBullets({
    required AStarResult result,
    required double directHaversineKm,
    required int smoothSegments,
    required int congestedSegments,
    required int jalanTikusSegments,
    required int arterialOrMainSegments,
    required NavigationController controller,
  }) {
    final items = <_ReasonItem>[];
    final totalSegs = math.max(1, result.edgePath.length);
    final smoothPct = ((smoothSegments / totalSegs) * 100).round();

    items.add(
      _ReasonItem(
        icon: Icons.functions_rounded,
        color: const Color(0xFF0A3981),
        text:
            'Memiliki skor akhir f(n) terendah (${result.metrics.weightedCost.toStringAsFixed(2)} km) '
            'dari ${result.metrics.evaluatedBranches} simpul yang dievaluasi, dengan jarak tempuh nyata '
            'g(n) = ${result.metrics.totalDistanceKm.toStringAsFixed(2)} km dan heuristik Haversine awal '
            'h(n) = ${directHaversineKm.toStringAsFixed(2)} km.',
      ),
    );

    final roadQualityText = congestedSegments == 0
        ? '$smoothSegments dari $totalSegs ruas ($smoothPct%) berstatus lancar (didominasi $arterialOrMainSegments ruas jalan utama/arteri) '
              'dengan estimasi kecepatan rata-rata ${result.metrics.averageSpeedKmh.toStringAsFixed(0)} km/jam.'
        : '$smoothSegments ruas lancar dan $congestedSegments ruas berarus sedang/padat; A* tetap memilih jalur ini karena biaya total f(n) paling hemat dibanding koridor memutar.';
    items.add(
      _ReasonItem(
        icon: Icons.route_rounded,
        color: const Color(0xFF047857),
        text: roadQualityText,
      ),
    );

    final activeObstacles = controller.activeTrafficObstacleCount;
    if (activeObstacles > 0 && !controller.isNoObstaclesMode) {
      items.add(
        _ReasonItem(
          icon: Icons.warning_amber_rounded,
          color: const Color(0xFFD97706),
          text:
              'Memperhitungkan $activeObstacles ruas berhambatan/padat pada jaringan sehingga A* otomatis menghindari titik macet berat atau jalan ditutup.',
        ),
      );
    }

    final tikusStatus = controller.isJalanTikusMode
        ? (result.usesJalanTikus
              ? 'Jalan Tikus Motor AKTIF — A* memanfaatkan $jalanTikusSegments segmen pintasan khusus motor untuk memangkas jarak/hambatan jalan utama.'
              : 'Jalan Tikus Motor AKTIF — namun jalan utama pada rute ini sudah lebih cepat & optimal daripada jalur gang pintasan.')
        : 'Jalan Tikus Motor NONAKTIF — A* dibatasi hanya memakai jalan raya utama/umum tanpa masuk gang permukiman.';
    items.add(
      _ReasonItem(
        icon: Icons.two_wheeler_rounded,
        color: const Color(0xFFEA580C),
        text: tikusStatus,
      ),
    );

    return items;
  }

  String _buildConclusionText({
    required String originName,
    required String goalName,
    required AStarResult result,
    required RouteAlternativeCandidate? primary,
    required RouteAlternativeCandidate? bestAlternative,
    required NavigationController controller,
  }) {
    if (result.hasNoRoadAccess && result.isCompletelyOffRoad) {
      return 'Tidak ditemukan jalur kendaraan bermotor menuju $goalName karena berada di area laut, pulau terpisah, atau kawasan tanpa akses jalan. '
          'Peta menampilkan jalur titik-titik seperti jalur jalan kaki sebagai panduan arah lurus dari $originName.';
    }

    final distText = '${result.metrics.totalDistanceKm.toStringAsFixed(2)} km';
    final etaMin = math.max(1, result.metrics.estimatedMinutes.round());
    final routeLabel = primary?.routeTypeLabel ?? 'Jalan Utama';

    final sentence1 =
        'Untuk perjalanan dari $originName menuju $goalName, rute paling direkomendasikan adalah '
        'Rute Optimal A* ($routeLabel) dengan jarak $distText dan estimasi waktu ~$etaMin menit '
        '(skor f(n) = ${result.metrics.weightedCost.toStringAsFixed(2)} km).';

    final String sentence2;
    if (result.hasNoRoadAccess) {
      sentence2 =
          ' Karena titik akhir berada di luar jalan kendaraan (laut/gunung/non-jalan), jalur motor berhenti di jalan terdekat lalu dilanjutkan dengan jalur titik-titik seperti jalan kaki.';
    } else if (bestAlternative != null) {
      final savedKm =
          bestAlternative.totalDistanceKm - result.metrics.totalDistanceKm;
      final savedMin =
          bestAlternative.estimatedMinutes - result.metrics.estimatedMinutes;
      final savedF =
          bestAlternative.fScore - result.metrics.weightedCost;
      if (savedKm >= 0.08) {
        final minPhrase = savedMin >= 0.8
            ? ' dan ~${savedMin.round()} menit lebih cepat'
            : '';
        sentence2 =
            ' Dibandingkan ${bestAlternative.title}, rute ini menghemat ${savedKm.toStringAsFixed(2)} km$minPhrase.';
      } else if (savedF >= 0.08) {
        sentence2 =
            ' Dibandingkan ${bestAlternative.title}, rute ini menghemat biaya berbobot f(n) sebesar ${savedF.toStringAsFixed(2)} km karena kelancaran ruas lebih baik.';
      } else {
        sentence2 =
            ' Rute ini tetap menjadi opsi paling stabil dibandingkan ${bestAlternative.title} (${bestAlternative.totalDistanceKm.toStringAsFixed(2)} km).';
      }
    } else {
      sentence2 =
          ' Koridor ini merupakan satu-satunya jalur terhubung paling efisien pada graf jalan saat ini.';
    }

    final tikusNote = controller.isJalanTikusMode
        ? (result.usesJalanTikus ? 'Aktif (dipakai)' : 'Aktif')
        : 'Nonaktif';
    final sentence3 = ' Status Jalan Tikus Motor: $tikusNote.';

    return '$sentence1$sentence2$sentence3';
  }
}

class _ReasonItem {
  const _ReasonItem({
    required this.icon,
    required this.color,
    required this.text,
  });

  final IconData icon;
  final Color color;
  final String text;
}

class _SectionShell extends StatelessWidget {
  const _SectionShell({
    required this.palette,
    required this.isCompact,
    required this.child,
  });

  final RidingPalette palette;
  final bool isCompact;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.all(isCompact ? 12 : 14),
      decoration: BoxDecoration(
        color: palette.cardBg,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: palette.cardBorder.withValues(alpha: 0.78)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(
              alpha: palette.isDark ? 0.22 : 0.04,
            ),
            blurRadius: 14,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: child,
    );
  }
}

class _SectionHeaderRow extends StatelessWidget {
  const _SectionHeaderRow({
    required this.icon,
    required this.title,
    required this.accentColor,
    this.badgeText,
  });

  final IconData icon;
  final String title;
  final Color accentColor;
  final String? badgeText;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 26,
          height: 26,
          decoration: BoxDecoration(
            color: accentColor.withValues(alpha: 0.14),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(icon, size: 15, color: accentColor),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Wrap(
            spacing: 6,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                title,
                style: Theme.of(context).textTheme.titleSmall?.copyWith(
                  fontFamily: 'BricolageGrotesque',
                  fontSize: 13.6,
                  fontWeight: FontWeight.w800,
                ),
              ),
              if (badgeText != null)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 2.5,
                  ),
                  decoration: BoxDecoration(
                    color: accentColor.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(RidingRadius.pill),
                  ),
                  child: Text(
                    badgeText!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 9.8,
                      fontWeight: FontWeight.w800,
                      color: accentColor,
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

class _MetricPill extends StatelessWidget {
  const _MetricPill({
    required this.label,
    required this.value,
    required this.color,
    this.emphasized = false,
  });

  final String label;
  final String value;
  final Color color;
  final bool emphasized;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4.5),
      decoration: BoxDecoration(
        color: emphasized ? color : palette.cardAltBg,
        borderRadius: BorderRadius.circular(9),
        border: Border.all(
          color: color.withValues(alpha: emphasized ? 0.9 : 0.4),
        ),
      ),
      child: Text(
        '$label: $value',
        style: TextStyle(
          fontSize: 10.6,
          fontWeight: FontWeight.w700,
          color: emphasized ? Colors.white : palette.textPrimary,
        ),
      ),
    );
  }
}

class _ReasonBulletRow extends StatelessWidget {
  const _ReasonBulletRow({
    required this.icon,
    required this.color,
    required this.text,
  });

  final IconData icon;
  final Color color;
  final String text;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 2),
          child: Icon(icon, size: 14, color: color),
        ),
        const SizedBox(width: 7),
        Expanded(
          child: Text(
            text,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: palette.textPrimary,
              fontSize: 11.4,
              height: 1.44,
            ),
          ),
        ),
      ],
    );
  }
}

class _RouteCandidateCompareCard extends StatelessWidget {
  const _RouteCandidateCompareCard({
    required this.candidate,
    required this.primary,
    required this.isPreviewed,
    required this.isCompact,
    required this.onTap,
  });

  final RouteAlternativeCandidate candidate;
  final RouteAlternativeCandidate primary;
  final bool isPreviewed;
  final bool isCompact;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final colorScheme = Theme.of(context).colorScheme;
    final bool isOptimal = candidate.isPrimaryOptimal;

    final Color accent = isOptimal
        ? palette.statusSuccess
        : isPreviewed
        ? const Color(0xFF7C3AED)
        : candidate.usesJalanTikus
        ? const Color(0xFFEA580C)
        : palette.textSecondary;

    final String statusLabel = isOptimal
        ? 'TERPILIH'
        : isPreviewed
        ? 'PRATINJAU PETA'
        : 'ALTERNATIF';

    final double deltaKm = candidate.totalDistanceKm - primary.totalDistanceKm;
    final String distSub = isOptimal
        ? 'Terpendek'
        : deltaKm >= 0.05
        ? '+${deltaKm.toStringAsFixed(2)} km'
        : deltaKm <= -0.05
        ? '${deltaKm.toStringAsFixed(2)} km'
        : 'Setara';

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: EdgeInsets.all(isCompact ? 10 : 12),
          decoration: BoxDecoration(
            color: isOptimal
                ? palette.statusSuccess.withValues(
                    alpha: palette.isDark ? 0.14 : 0.06,
                  )
                : isPreviewed
                ? const Color(0xFF7C3AED).withValues(
                    alpha: palette.isDark ? 0.18 : 0.08,
                  )
                : palette.cardAltBg,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: isOptimal
                  ? palette.statusSuccess.withValues(alpha: 0.55)
                  : isPreviewed
                  ? const Color(0xFF7C3AED)
                  : palette.cardBorder,
              width: (isOptimal || isPreviewed) ? 1.4 : 1.0,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          candidate.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.titleSmall
                              ?.copyWith(
                                fontSize: 12.4,
                                fontWeight: FontWeight.w800,
                                color: palette.textPrimary,
                              ),
                        ),
                        const SizedBox(height: 3),
                        Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6.5,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: accent.withValues(alpha: 0.14),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                candidate.routeTypeLabel,
                                style: TextStyle(
                                  fontSize: 9.8,
                                  fontWeight: FontWeight.w700,
                                  color: accent,
                                ),
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6.5,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: (isOptimal || isPreviewed)
                                    ? accent
                                    : colorScheme.surface,
                                borderRadius: BorderRadius.circular(6),
                                border: Border.all(
                                  color: accent.withValues(alpha: 0.4),
                                ),
                              ),
                              child: Text(
                                statusLabel,
                                style: TextStyle(
                                  fontSize: 9.4,
                                  fontWeight: FontWeight.w800,
                                  color: (isOptimal || isPreviewed)
                                      ? Colors.white
                                      : accent,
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
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: _CompareCell(
                      label: 'Jarak',
                      value: '${candidate.totalDistanceKm.toStringAsFixed(2)} km',
                      sub: distSub,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: _CompareCell(
                      label: 'Estimasi',
                      value:
                          '~${math.max(1, candidate.estimatedMinutes.round())} mnt',
                      sub: '${candidate.edgePath.length} ruas',
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: _CompareCell(
                      label: 'Skor f(n)',
                      value: '${candidate.fScore.toStringAsFixed(2)} km',
                      sub: isOptimal ? 'Terendah' : 'Lebih tinggi',
                      valueColor: isOptimal
                          ? palette.statusSuccess
                          : palette.textPrimary,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 7),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    isOptimal
                        ? Icons.check_circle_rounded
                        : isPreviewed
                        ? Icons.visibility_rounded
                        : Icons.info_outline_rounded,
                    size: 13.5,
                    color: accent,
                  ),
                  const SizedBox(width: 5),
                  Expanded(
                    child: Text(
                      isPreviewed
                          ? '${candidate.comparisonReason} (Sedang dipratinjau di peta — ketuk lagi untuk tutup)'
                          : candidate.comparisonReason,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        fontSize: 10.8,
                        color: palette.textSecondary,
                        height: 1.38,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CompareCell extends StatelessWidget {
  const _CompareCell({
    required this.label,
    required this.value,
    required this.sub,
    this.valueColor,
  });

  final String label;
  final String value;
  final String sub;
  final Color? valueColor;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 6),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: palette.cardBorder.withValues(alpha: 0.75)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 9.5,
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
              fontFamily: 'BricolageGrotesque',
              fontSize: 11.6,
              fontWeight: FontWeight.w800,
              color: valueColor ?? palette.textPrimary,
            ),
          ),
          Text(
            sub,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 9.3,
              fontWeight: FontWeight.w600,
              color: palette.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}
