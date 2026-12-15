import 'package:material_ui/material_ui.dart';

import '../../controllers/navigation_controller.dart';
import '../../core/theme/app_theme.dart';
import '../../models/astar_result.dart';
import '../../models/road_network.dart';
import '../../services/osrm_route_service.dart';
import '../common/glow_button.dart';
import 'route_analysis_section.dart';

/// Menampilkan modal penjelasan interaktif aplikasi ridingTime, konsep Start State,
/// Goal State, rumus A* Haversine `f(n) = g(n) + h(n)`, serta tabel langkah
/// penelusuran nyata untuk rute Kota & Kabupaten Serang yang sedang aktif.
Future<void> showAStarExplanationModal(
  BuildContext context,
  NavigationController controller,
) {
  return showModalBottomSheet<void>(
    context: context,
    backgroundColor: Colors.transparent,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (ctx) {
      return DraggableScrollableSheet(
        initialChildSize: 0.88,
        minChildSize: 0.50,
        maxChildSize: 0.96,
        expand: false,
        builder: (sheetCtx, scrollController) {
          final theme = Theme.of(sheetCtx);
          final colorScheme = theme.colorScheme;
          final palette = sheetCtx.palette;

          return Container(
            margin: const EdgeInsets.fromLTRB(10, 8, 10, 10),
            decoration: BoxDecoration(
              color: colorScheme.surface,
              borderRadius: BorderRadius.circular(RidingRadius.sheet),
              border: Border.all(color: palette.cardBorder),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(
                    alpha: palette.isDark ? 0.45 : 0.14,
                  ),
                  blurRadius: 28,
                  offset: const Offset(0, -4),
                ),
              ],
            ),
            clipBehavior: Clip.antiAlias,
            child: AStarExplanationSheetBody(
              controller: controller,
              scrollController: scrollController,
              onClose: () => Navigator.of(sheetCtx).pop(),
            ),
          );
        },
      );
    },
  );
}

/// Konten penjelasan interaktif Algoritma A* dinamis untuk wilayah Kota & Kab. Serang.
class AStarExplanationSheetBody extends StatelessWidget {
  const AStarExplanationSheetBody({
    super.key,
    required this.controller,
    required this.scrollController,
    required this.onClose,
  });

  final NavigationController controller;
  final ScrollController scrollController;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final palette = context.palette;

    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) {
        final result = controller.activeResult;
        final map = controller.map;
        final originId = result?.originNodeId ?? controller.riderOriginNodeId;
        final goalId =
            result?.destinationNodeId ??
            controller.selectedWaypoint?.nodeId ??
            controller.initialOriginNodeId;

        final originNode = map.nodeById(originId);
        final goalNode = map.nodeById(goalId);
        final originName = controller.activeOriginLabel;
        final goalName =
            controller.selectedWaypoint?.name ??
            goalNode?.label ??
            'Goal State Aktif';

        final optimalSet = (result?.nodePath ?? const <String>[]).toSet();
        final steps = result?.steps ?? const <AStarStep>[];
        final optimalRoadEntries = _extractOrderedRoadEntries(
          map: map,
          edgeIds: result?.edgePath ?? const <String>[],
        );
        final alternativeCorridors = (result?.routeCandidates ?? const [])
            .where((c) => !c.isPrimaryOptimal && c.edgePath.isNotEmpty)
            .toList(growable: false);
        final evaluatedRegions = <String>{};
        for (final step in steps) {
          final reg = _resolveStepRegion(map, step);
          if (reg.isNotEmpty) {
            evaluatedRegions.add(reg.split(',').first.trim());
          }
        }
        final nonOptimalExplored = _extractUniqueNonOptimalRoads(
          map: map,
          steps: steps,
          optimalSet: optimalSet,
        );

        final directHaversineKm = (originNode != null && goalNode != null)
            ? map.haversineKm(originNode.position, goalNode.position)
            : 0.0;

        return Column(
          children: [
            // Drag Handle & Header Bar
            Container(
              padding: const EdgeInsets.fromLTRB(18, 10, 12, 12),
              decoration: BoxDecoration(
                color: colorScheme.surface,
                border: Border(
                  bottom: BorderSide(
                    color: palette.cardBorder.withValues(alpha: 0.7),
                  ),
                ),
              ),
              child: Column(
                children: [
                  Container(
                    width: 42,
                    height: 4.5,
                    margin: const EdgeInsets.only(bottom: 10),
                    decoration: BoxDecoration(
                      color: palette.textMuted.withValues(alpha: 0.35),
                      borderRadius: BorderRadius.circular(RidingRadius.pill),
                    ),
                  ),
                  Row(
                    children: [
                      Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: colorScheme.primary.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Icon(
                          Icons.menu_book_rounded,
                          color: colorScheme.primary,
                          size: 20,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Penjelasan Algoritma A* & Goal State',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.titleLarge?.copyWith(
                                fontFamily: 'BricolageGrotesque',
                                fontSize: 16.5,
                              ),
                            ),
                            Text(
                              'Peta Geografis Pulau Jawa, DKI Jakarta, & Banten',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodySmall,
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: 'Tutup',
                        onPressed: onClose,
                        icon: Icon(
                          Icons.close_rounded,
                          color: palette.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),

            // Body Scrollable
            Expanded(
              child: ListView(
                controller: scrollController,
                padding: const EdgeInsets.fromLTRB(18, 16, 18, 26),
                children: [
                  // 1. Fungsi Aplikasi & Peran A*
                  _InfoSectionCard(
                    icon: Icons.two_wheeler_rounded,
                    title: '1. Fungsi Aplikasi ridingTime & Cakupan Pulau Jawa',
                    child: Text(
                      'ridingTime adalah aplikasi navigasi dan simulasi pengendara motor berbasis '
                      'Algoritma A* (A-Star) di atas peta geografis asli mencakup seluruh Pulau Jawa, DKI Jakarta, dan Banten. '
                      'Dilengkapi pencarian lokasi lengkap (kampus, fakultas, jalan, perumahan, fasilitas umum, hingga gunung & laut), '
                      'opsi Jalan Tikus khusus motor di Peta & Sistem, serta peringatan otomatis dengan jalur titik-titik ala jalan kaki untuk tujuan tanpa akses jalan kendaraan.',
                      style: theme.textTheme.bodyMedium?.copyWith(height: 1.48),
                    ),
                  ),
                  const SizedBox(height: 12),

                  // 2. Konsep Start State, Goal State & Rumus f(n) = g(n) + h(n)
                  _InfoSectionCard(
                    icon: Icons.functions_rounded,
                    title: '2. Start State, Goal State & Rumus Haversine A*',
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            _StateBadgePill(
                              prefix: 'Start State',
                              value: originName,
                              color: palette.statusSuccess,
                            ),
                            _StateBadgePill(
                              prefix: 'Goal State',
                              value: goalName,
                              color: colorScheme.primary,
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: palette.etaCardBg,
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'f(n) = g(n) + h(n)',
                                style: theme.textTheme.titleMedium?.copyWith(
                                  fontFamily: 'BricolageGrotesque',
                                  color: palette.iceBlue,
                                  fontSize: 16,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                '• g(n): akumulasi jarak Haversine (km) × bobot kelas jalan & lalu lintas dari Start State ke simpul n.\n'
                                '• h(n): jarak garis lurus Haversine (km) dari simpul n menuju Goal State (heuristik admissible).\n'
                                '• Open List: antrean kandidat simpul wilayah yang siap dievaluasi berdasarkan nilai f(n) terkecil.\n'
                                '• Closed List: himpunan simpul wilayah yang sudah selesai dicek agar tidak diproses berulang.',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: Colors.white.withValues(alpha: 0.90),
                                  height: 1.48,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),

                  // 2B. Analisis Keputusan Rute: Alasan, Perbandingan Rute, & Kesimpulan
                  RouteDecisionAnalysisSection(
                    controller: controller,
                    isCompact: false,
                  ),
                  const SizedBox(height: 12),

                  // 3. Contoh Demo Cepat Wilayah Banten & Pulau Jawa
                  _InfoSectionCard(
                    icon: Icons.explore_rounded,
                    title: '3. Uji Contoh Rute Nyata Banten & Pulau Jawa',
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Ketuk contoh di bawah untuk mengamati perubahan jalur optimal, perbandingan alternatif, Open List, dan node yang dicek:',
                          style: theme.textTheme.bodySmall?.copyWith(
                            height: 1.4,
                          ),
                        ),
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            _QuickPresetChip(
                              label: 'Alun-Alun → Ciruas',
                              active: goalId == 'n_ciruas',
                              onTap: () => controller.selectGoalByNodeId(
                                'n_ciruas',
                                resetStartToCenter: true,
                              ),
                            ),
                            _QuickPresetChip(
                              label: 'Alun-Alun → Kramatwatu',
                              active: goalId == 'n_kramatwatu',
                              onTap: () => controller.selectGoalByNodeId(
                                'n_kramatwatu',
                                resetStartToCenter: true,
                              ),
                            ),
                            _QuickPresetChip(
                              label: 'Alun-Alun → Pantai Anyer',
                              active: goalId == 'n_anyer',
                              onTap: () => controller.selectGoalByNodeId(
                                'n_anyer',
                                resetStartToCenter: true,
                              ),
                            ),
                            _QuickPresetChip(
                              label: 'Serang → Jakarta (Monas)',
                              active: goalId == 'n_jakarta',
                              onTap: () => controller.selectGoalByNodeId(
                                'n_jakarta',
                                resetStartToCenter: true,
                              ),
                            ),
                            _QuickPresetChip(
                              label: 'Serang → Bandung',
                              active: goalId == 'n_bandung',
                              onTap: () => controller.selectGoalByNodeId(
                                'n_bandung',
                                resetStartToCenter: true,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),

                  // 4. Rincian Lengkap Nama Jalan & Wilayah (Seluruh Daerah Pulau Jawa)
                  _InfoSectionCard(
                    icon: Icons.alt_route_rounded,
                    title: '4. Daftar Nama Jalan & Wilayah yang Dilalui',
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: _MiniCompareTile(
                                label: 'Jalur Dicek',
                                value: '${steps.length} ruas',
                                color: colorScheme.secondary,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: _MiniCompareTile(
                                label: 'Ruas Optimal',
                                value: '${optimalRoadEntries.length} jalan',
                                color: palette.statusSuccess,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: _MiniCompareTile(
                                label: 'Daerah Dilalui',
                                value: '${evaluatedRegions.length} kota',
                                color: colorScheme.primary,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Text(
                          'Rangkaian Jalan Optimal (${result?.metrics.totalDistanceKm.toStringAsFixed(2) ?? "0.00"} km · h=${directHaversineKm.toStringAsFixed(1)} km):',
                          style: theme.textTheme.labelLarge?.copyWith(
                            fontSize: 12,
                            color: palette.statusSuccess,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: palette.statusSuccess.withValues(
                              alpha: palette.isDark ? 0.16 : 0.08,
                            ),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: palette.statusSuccess.withValues(
                                alpha: 0.35,
                              ),
                            ),
                          ),
                          child: optimalRoadEntries.isEmpty
                              ? Text(
                                  'Belum ada rute aktif.',
                                  style: theme.textTheme.bodySmall,
                                )
                              : Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    for (int i = 0;
                                        i < optimalRoadEntries.length;
                                        i++) ...[
                                      _RoadChainItem(
                                        index: i + 1,
                                        entry: optimalRoadEntries[i],
                                        accentColor: palette.statusSuccess,
                                      ),
                                      if (i < optimalRoadEntries.length - 1)
                                        const SizedBox(height: 5),
                                    ],
                                  ],
                                ),
                        ),
                        if (alternativeCorridors.isNotEmpty) ...[
                          const SizedBox(height: 10),
                          Text(
                            'Nama Jalan pada Koridor Alternatif yang Turut Dicek:',
                            style: theme.textTheme.bodySmall?.copyWith(
                              fontWeight: FontWeight.w700,
                              color: palette.textPrimary,
                            ),
                          ),
                          const SizedBox(height: 6),
                          for (final alt in alternativeCorridors) ...[
                            _AlternativeCorridorRoadsBox(
                              candidate: alt,
                              roads: _extractOrderedRoadEntries(
                                map: map,
                                edgeIds: alt.edgePath,
                              ),
                            ),
                            const SizedBox(height: 6),
                          ],
                        ] else if (nonOptimalExplored.isNotEmpty) ...[
                          const SizedBox(height: 10),
                          Text(
                            'Ruas Lain yang Dicek (Closed List) namun f(n) Lebih Besar:',
                            style: theme.textTheme.bodySmall?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: [
                              for (final item in nonOptimalExplored.take(24))
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 4,
                                  ),
                                  decoration: BoxDecoration(
                                    color: palette.cardAltBg,
                                    borderRadius: BorderRadius.circular(8),
                                    border: Border.all(
                                      color: palette.cardBorder,
                                    ),
                                  ),
                                  child: Text(
                                    item,
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      fontSize: 10.5,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),

                  // 5. Tabel Langkah-demi-Langkah Penelusuran A* Dinamis (Filter Semua / Optimal / Dicek)
                  _StepTraceSection(
                    map: map,
                    steps: steps,
                    goalId: goalId,
                    optimalSet: optimalSet,
                  ),
                  const SizedBox(height: 16),

                  Row(
                    children: [
                      Expanded(
                        child: GlowActionButton(
                          label: 'Buka Graf Evaluasi A*',
                          icon: Icons.hub_rounded,
                          backgroundColor: colorScheme.primary,
                          foregroundColor: colorScheme.onPrimary,
                          enableGlow: false,
                          expandWidth: true,
                          onPressed: () {
                            onClose();
                            controller.openAStarUOGraph();
                          },
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  static String _resolveStepRegion(RoadNetworkMap map, AStarStep step) {
    final direct = step.regionLabel?.trim();
    if (direct != null &&
        direct.isNotEmpty &&
        !direct.startsWith('Pulau Jawa ·')) {
      return direct;
    }
    final node = map.nodeById(step.currentNodeId);
    if (node != null) {
      return OsrmRouteService.regionLabelFor(node.position);
    }
    return direct ?? '';
  }

  static List<_OrderedRoadEntry> _extractOrderedRoadEntries({
    required RoadNetworkMap map,
    required List<String> edgeIds,
  }) {
    final entries = <_OrderedRoadEntry>[];
    for (final id in edgeIds) {
      final edge = map.edgeById(id);
      if (edge == null) continue;
      final cleanRoad = edge.roadName.trim().isEmpty
          ? 'Jalan Raya'
          : edge.roadName.trim();
      final region = OsrmRouteService.regionLabelFor(edge.midpoint);
      if (entries.isNotEmpty &&
          entries.last.roadName.toLowerCase() == cleanRoad.toLowerCase() &&
          entries.last.regionLabel == region) {
        final prev = entries.removeLast();
        entries.add(
          _OrderedRoadEntry(
            roadName: prev.roadName,
            regionLabel: prev.regionLabel,
            distanceKm: prev.distanceKm + edge.distanceKm,
          ),
        );
      } else {
        entries.add(
          _OrderedRoadEntry(
            roadName: cleanRoad,
            regionLabel: region,
            distanceKm: edge.distanceKm,
          ),
        );
      }
    }
    return entries;
  }

  static List<String> _extractUniqueNonOptimalRoads({
    required RoadNetworkMap map,
    required List<AStarStep> steps,
    required Set<String> optimalSet,
  }) {
    final seen = <String>{};
    final out = <String>[];
    for (final step in steps) {
      if (optimalSet.contains(step.currentNodeId)) continue;
      final road = (step.roadName?.trim().isNotEmpty ?? false)
          ? step.roadName!.trim()
          : (step.nodeLabel ?? step.currentNodeId);
      final reg = _resolveStepRegion(map, step);
      final shortReg = reg.isNotEmpty ? reg.split(',').first.trim() : '';
      final display = shortReg.isNotEmpty ? '$road ($shortReg)' : road;
      if (seen.add(display.toLowerCase())) {
        out.add(display);
      }
    }
    return out;
  }
}

class _OrderedRoadEntry {
  const _OrderedRoadEntry({
    required this.roadName,
    required this.regionLabel,
    required this.distanceKm,
  });

  final String roadName;
  final String regionLabel;
  final double distanceKm;
}

class _RoadChainItem extends StatelessWidget {
  const _RoadChainItem({
    required this.index,
    required this.entry,
    required this.accentColor,
  });

  final int index;
  final _OrderedRoadEntry entry;
  final Color accentColor;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 20,
          height: 20,
          alignment: Alignment.center,
          margin: const EdgeInsets.only(top: 1),
          decoration: BoxDecoration(
            color: accentColor.withValues(alpha: 0.16),
            borderRadius: BorderRadius.circular(6),
          ),
          child: Text(
            '$index',
            style: TextStyle(
              fontSize: 9.8,
              fontWeight: FontWeight.w800,
              color: accentColor,
            ),
          ),
        ),
        const SizedBox(width: 7),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                entry.roadName,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: palette.textPrimary,
                  fontWeight: FontWeight.w700,
                  fontSize: 11.4,
                  height: 1.28,
                ),
              ),
              Text(
                '${entry.regionLabel} · ${entry.distanceKm.toStringAsFixed(1)} km',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: palette.textSecondary,
                  fontSize: 10.2,
                  height: 1.25,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _AlternativeCorridorRoadsBox extends StatelessWidget {
  const _AlternativeCorridorRoadsBox({
    required this.candidate,
    required this.roads,
  });

  final RouteAlternativeCandidate candidate;
  final List<_OrderedRoadEntry> roads;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final theme = Theme.of(context);
    final summaryLine = roads.isEmpty
        ? 'Tidak ada rincian ruas.'
        : roads
              .map(
                (r) => '${r.roadName} (${r.regionLabel.split(',').first.trim()})',
              )
              .join(' → ');

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(9),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: palette.cardBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  candidate.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelLarge?.copyWith(
                    fontSize: 11.4,
                    color: palette.textPrimary,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              const SizedBox(width: 6),
              Text(
                '${candidate.totalDistanceKm.toStringAsFixed(1)} km',
                style: theme.textTheme.bodySmall?.copyWith(
                  fontSize: 10.4,
                  fontWeight: FontWeight.w700,
                  color: palette.textSecondary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            summaryLine,
            style: theme.textTheme.bodySmall?.copyWith(
              fontSize: 10.6,
              color: palette.textSecondary,
              height: 1.38,
            ),
          ),
        ],
      ),
    );
  }
}

enum _StepFilterMode { all, optimal, checkedOnly }

class _StepTraceSection extends StatefulWidget {
  const _StepTraceSection({
    required this.map,
    required this.steps,
    required this.goalId,
    required this.optimalSet,
  });

  final RoadNetworkMap map;
  final List<AStarStep> steps;
  final String goalId;
  final Set<String> optimalSet;

  @override
  State<_StepTraceSection> createState() => _StepTraceSectionState();
}

class _StepTraceSectionState extends State<_StepTraceSection> {
  _StepFilterMode _filter = _StepFilterMode.all;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final steps = widget.steps;
    final optimalSet = widget.optimalSet;

    int optimalCount = 0;
    int checkedOnlyCount = 0;
    for (int i = 0; i < steps.length; i++) {
      final isOpt =
          i == 0 ||
          steps[i].currentNodeId == widget.goalId ||
          optimalSet.contains(steps[i].currentNodeId);
      if (isOpt) {
        optimalCount++;
      } else {
        checkedOnlyCount++;
      }
    }

    final indexedSteps = <(int stepNo, AStarStep step)>[];
    for (int i = 0; i < steps.length; i++) {
      final s = steps[i];
      final isOpt =
          i == 0 ||
          s.currentNodeId == widget.goalId ||
          optimalSet.contains(s.currentNodeId);
      if (_filter == _StepFilterMode.optimal && !isOpt) continue;
      if (_filter == _StepFilterMode.checkedOnly && isOpt) continue;
      indexedSteps.add((i + 1, s));
    }

    return _InfoSectionCard(
      icon: Icons.table_rows_rounded,
      title: '5. Langkah Penelusuran A* (${steps.length} Evaluasi)',
      child: steps.isEmpty
          ? Text(
              'Pilih Goal State di peta untuk melihat urutan evaluasi langkah demi langkah.',
              style: theme.textTheme.bodySmall,
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    _QuickPresetChip(
                      label: 'Semua (${steps.length})',
                      active: _filter == _StepFilterMode.all,
                      onTap: () =>
                          setState(() => _filter = _StepFilterMode.all),
                    ),
                    _QuickPresetChip(
                      label: 'Jalur Optimal ($optimalCount)',
                      active: _filter == _StepFilterMode.optimal,
                      onTap: () =>
                          setState(() => _filter = _StepFilterMode.optimal),
                    ),
                    _QuickPresetChip(
                      label: 'Alternatif Dicek ($checkedOnlyCount)',
                      active: _filter == _StepFilterMode.checkedOnly,
                      onTap: () =>
                          setState(() => _filter = _StepFilterMode.checkedOnly),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                if (indexedSteps.isEmpty)
                  Text(
                    'Tidak ada langkah pada filter ini.',
                    style: theme.textTheme.bodySmall,
                  )
                else
                  for (final item in indexedSteps)
                    _StepTraceRow(
                      stepNumber: item.$1,
                      label: item.$2.nodeLabel ?? item.$2.currentNodeId,
                      roadName: item.$2.roadName,
                      regionLabel: AStarExplanationSheetBody._resolveStepRegion(
                        widget.map,
                        item.$2,
                      ),
                      corridorLabel: item.$2.corridorLabel,
                      gScore: item.$2.gScore,
                      hScore: item.$2.hScore,
                      fScore: item.$2.fScore,
                      isStart: item.$1 == 1,
                      isGoal: item.$2.currentNodeId == widget.goalId,
                      isOnOptimalPath: optimalSet.contains(
                        item.$2.currentNodeId,
                      ),
                    ),
              ],
            ),
    );
  }
}

class _InfoSectionCard extends StatelessWidget {
  const _InfoSectionCard({
    required this.icon,
    required this.title,
    required this.child,
  });

  final IconData icon;
  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final colorScheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: palette.cardAltBg.withValues(alpha: palette.isDark ? 0.55 : 0.7),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: palette.cardBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 17, color: colorScheme.primary),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  title,
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    fontFamily: 'BricolageGrotesque',
                    fontSize: 13.8,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 9),
          child,
        ],
      ),
    );
  }
}

class _StateBadgePill extends StatelessWidget {
  const _StateBadgePill({
    required this.prefix,
    required this.value,
    required this.color,
  });

  final String prefix;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.13),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withValues(alpha: 0.40)),
      ),
      child: Text(
        '$prefix: $value',
        style: Theme.of(context).textTheme.bodySmall?.copyWith(
          fontWeight: FontWeight.w700,
          color: color,
        ),
      ),
    );
  }
}

class _QuickPresetChip extends StatelessWidget {
  const _QuickPresetChip({
    required this.label,
    required this.active,
    required this.onTap,
  });

  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final palette = context.palette;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(RidingRadius.pill),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          decoration: BoxDecoration(
            color: active ? colorScheme.primary : colorScheme.surface,
            borderRadius: BorderRadius.circular(RidingRadius.pill),
            border: Border.all(
              color: active ? colorScheme.primary : palette.cardBorder,
            ),
          ),
          child: Text(
            label,
            style: Theme.of(context).textTheme.labelLarge?.copyWith(
              fontSize: 11.5,
              color: active ? colorScheme.onPrimary : palette.textPrimary,
            ),
          ),
        ),
      ),
    );
  }
}

class _MiniCompareTile extends StatelessWidget {
  const _MiniCompareTile({
    required this.label,
    required this.value,
    required this.color,
  });

  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: palette.cardBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              fontSize: 10,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.titleSmall?.copyWith(
              fontFamily: 'BricolageGrotesque',
              color: color,
              fontSize: 13.5,
            ),
          ),
        ],
      ),
    );
  }
}

class _StepTraceRow extends StatelessWidget {
  const _StepTraceRow({
    required this.stepNumber,
    required this.label,
    required this.roadName,
    required this.regionLabel,
    required this.corridorLabel,
    required this.gScore,
    required this.hScore,
    required this.fScore,
    required this.isStart,
    required this.isGoal,
    required this.isOnOptimalPath,
  });

  final int stepNumber;
  final String label;
  final String? roadName;
  final String regionLabel;
  final String? corridorLabel;
  final double gScore;
  final double hScore;
  final double fScore;
  final bool isStart;
  final bool isGoal;
  final bool isOnOptimalPath;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final colorScheme = Theme.of(context).colorScheme;
    final statusText = isGoal
        ? 'Goal State'
        : isStart
        ? 'Start State'
        : isOnOptimalPath
        ? 'Optimal'
        : 'Dicek';
    final statusColor = isGoal || isOnOptimalPath
        ? palette.statusSuccess
        : isStart
        ? colorScheme.primary
        : palette.textMuted;

    final cleanRoad = roadName?.trim() ?? '';
    final showViaRoad =
        cleanRoad.isNotEmpty &&
        cleanRoad.toLowerCase() != label.trim().toLowerCase();
    final subParts = <String>[
      if (regionLabel.isNotEmpty) regionLabel,
      if (showViaRoad) 'via $cleanRoad',
    ];
    final subtitleText = subParts.join(' · ');

    return Container(
      margin: const EdgeInsets.only(bottom: 7),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: colorScheme.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isGoal
              ? palette.statusSuccess
              : isOnOptimalPath
              ? colorScheme.primary.withValues(alpha: 0.45)
              : palette.cardBorder,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 24,
                height: 24,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: statusColor.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(7),
                ),
                child: Text(
                  '$stepNumber',
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                    color: statusColor,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        fontSize: 12.2,
                      ),
                    ),
                    if (subtitleText.isNotEmpty)
                      Text(
                        subtitleText,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          fontSize: 10.4,
                          color: palette.textSecondary,
                        ),
                      ),
                    if (corridorLabel != null && corridorLabel!.isNotEmpty)
                      Text(
                        corridorLabel!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          fontSize: 9.8,
                          fontWeight: FontWeight.w700,
                          color: colorScheme.primary,
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: statusColor.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(RidingRadius.pill),
                ),
                child: Text(
                  statusText,
                  style: TextStyle(
                    fontSize: 9.8,
                    fontWeight: FontWeight.w800,
                    color: statusColor,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 5),
          Text(
            'g(n) = ${gScore.toStringAsFixed(2)} km  ·  h(n) = ${hScore.toStringAsFixed(2)} km  ·  f(n) = ${fScore.toStringAsFixed(2)} km',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              fontSize: 10.5,
              fontWeight: FontWeight.w600,
              color: palette.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}
