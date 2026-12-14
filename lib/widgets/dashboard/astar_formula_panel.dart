import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../controllers/navigation_controller.dart';
import '../../core/theme/app_theme.dart';
import '../../engine/dynamic_astar_graph.dart';
import '../../models/astar_result.dart';
import '../../models/ride_state.dart';
import '../../models/road_network.dart';
import '../common/glow_button.dart';
import 'astar_explanation_sheet.dart';
import 'route_analysis_section.dart';
import 'waypoint_list_panel.dart';

/// Kartu ringkas rumus penyelesaian A* untuk mode Peta Kota yang menampilkan
/// f(n) = g(n) + h(n) secara real-time saat pencarian berjalan lambat, beserta
/// pratinjau Open List dan pintasan ke tampilan Graf A* dinamis sesuai tujuan aktif.
class AStarFormulaSummaryCard extends StatelessWidget {
  const AStarFormulaSummaryCard({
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
      animation: Listenable.merge([controller, controller.searchProgress]),
      builder: (context, _) {
        final result = controller.activeResult;
        final step = controller.liveSearchStep;
        final totalSteps = result?.steps.length ?? 0;
        final stepNum = controller.liveSearchStepNumber;
        final dynamicPages = controller.activeDynamicGraph.pages.length;

        return Container(
          padding: EdgeInsets.all(isCompact ? 13 : 15),
          decoration: BoxDecoration(
            color: palette.cardBg,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: palette.cardBorder.withValues(alpha: 0.7),
            ),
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
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 30,
                    height: 30,
                    decoration: BoxDecoration(
                      color: palette.brandPrimary.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(9),
                    ),
                    child: Icon(
                      Icons.functions_rounded,
                      size: 16,
                      color: palette.brandPrimary,
                    ),
                  ),
                  const SizedBox(width: 9),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Rumus Penyelesaian A*',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.titleSmall?.copyWith(
                            fontFamily: 'BricolageGrotesque',
                            fontSize: 14,
                          ),
                        ),
                        Text(
                          totalSteps > 0
                              ? 'Evaluasi Langkah $stepNum dari $totalSteps'
                              : 'f(n) = g(n) + h(n)',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            fontSize: 11,
                          ),
                        ),
                      ],
                    ),
                  ),
                  _SearchSpeedCompactBar(controller: controller),
                ],
              ),
              const SizedBox(height: 10),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(11),
                decoration: BoxDecoration(
                  color: palette.cardAltBg,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(
                          'f(n) = g(n) + h(n)',
                          style: Theme.of(context).textTheme.titleSmall?.copyWith(
                            color: palette.brandPrimary,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(width: 8),
                        if (step != null)
                          Expanded(
                            child: Text(
                              'Simpul: ${step.nodeLabel ?? step.currentNodeId}',
                              textAlign: TextAlign.end,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                fontWeight: FontWeight.w700,
                                color: palette.textSecondary,
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    if (step != null)
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        children: [
                          _FormulaChip(
                            label: 'g(n)',
                            value: '${step.gScore.toStringAsFixed(2)} km',
                            color: palette.brandSecondary,
                          ),
                          _FormulaChip(
                            label: 'h(n)',
                            value: '${step.hScore.toStringAsFixed(2)} km',
                            color: palette.statusWarning,
                          ),
                          _FormulaChip(
                            label: 'f(n)',
                            value: '${step.fScore.toStringAsFixed(2)} km',
                            color: palette.brandPrimary,
                            highlighted: true,
                          ),
                        ],
                      )
                    else
                      Text(
                        'Ketuk titik Goal State di peta untuk melihat evaluasi g(n), h(n), dan f(n).',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    if (step != null && step.openListPreview.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Text(
                        'Kandidat Open List teratas:',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 4),
                      _CityOpenListStrip(entries: step.openListPreview),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: GlowActionButton(
                      label: dynamicPages > 0
                          ? 'Graf A* ($dynamicPages Hal.)'
                          : 'Buka Graf A*',
                      icon: Icons.hub_rounded,
                      backgroundColor: palette.brandPrimary,
                      foregroundColor: palette.onBrandPrimary,
                      enableGlow: false,
                      borderRadius: const BorderRadius.all(Radius.circular(12)),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 9,
                      ),
                      textStyle: Theme.of(context).textTheme.labelLarge?.copyWith(
                        fontSize: 11.8,
                      ),
                      iconSize: 15,
                      expandWidth: true,
                      onPressed: controller.openAStarUOGraph,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: GlowActionButton(
                      label: 'Penjelasan A*',
                      icon: Icons.menu_book_rounded,
                      backgroundColor: palette.cardAltBg,
                      foregroundColor: palette.textPrimary,
                      enableGlow: false,
                      borderRadius: const BorderRadius.all(Radius.circular(12)),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 9,
                      ),
                      textStyle: Theme.of(context).textTheme.labelLarge?.copyWith(
                        fontSize: 11.8,
                      ),
                      iconSize: 15,
                      expandWidth: true,
                      onPressed: () =>
                          showAStarExplanationModal(context, controller),
                    ),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}

class _CityOpenListStrip extends StatelessWidget {
  const _CityOpenListStrip({required this.entries});

  final List<AStarOpenEntry> entries;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (int i = 0; i < entries.length; i++) ...[
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
              decoration: BoxDecoration(
                color: i == 0
                    ? palette.brandPrimary.withValues(alpha: 0.14)
                    : palette.cardBg,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: i == 0 ? palette.brandPrimary : palette.cardBorder,
                ),
              ),
              child: Text(
                '${entries[i].label}: f=${entries[i].fScore.toStringAsFixed(2)}',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  fontSize: 10.5,
                  fontWeight: i == 0 ? FontWeight.w800 : FontWeight.w600,
                  color: i == 0 ? palette.brandPrimary : palette.textSecondary,
                ),
              ),
            ),
            if (i < entries.length - 1) const SizedBox(width: 6),
          ],
        ],
      ),
    );
  }
}

class _FormulaChip extends StatelessWidget {
  const _FormulaChip({
    required this.label,
    required this.value,
    required this.color,
    this.highlighted = false,
  });

  final String label;
  final String value;
  final Color color;
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: highlighted ? color : palette.cardBg,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withValues(alpha: 0.45)),
      ),
      child: Text(
        '$label = $value',
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: highlighted
              ? (palette.isDark ? palette.midnightNavy : Colors.white)
              : palette.textPrimary,
        ),
      ),
    );
  }
}

class _SearchSpeedCompactBar extends StatelessWidget {
  const _SearchSpeedCompactBar({required this.controller});

  final NavigationController controller;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Container(
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(
        color: palette.cardAltBg,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: SearchSpeed.values.map((spd) {
          final selected = controller.searchSpeed == spd;
          return GestureDetector(
            onTap: () => controller.setSearchSpeed(spd),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
              decoration: BoxDecoration(
                color: selected ? palette.brandPrimary : Colors.transparent,
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                spd.label,
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  color: selected
                      ? palette.onBrandPrimary
                      : palette.textSecondary,
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }
}

/// Visualisasi Graf A* Dinamis bertema Peta ridingTime (Royal Blue / Deep Sapphire /
/// Ice Blue / Emerald) yang topologi graf, ruas non-tol, tabel Open List, serta
/// jumlah halamannya berubah otomatis setiap kali pencarian atau tujuan berganti.
class DynamicAStarGraphDashboard extends StatefulWidget {
  const DynamicAStarGraphDashboard({
    super.key,
    required this.controller,
    required this.isCompact,
    required this.isMedium,
  });

  final NavigationController controller;
  final bool isCompact;
  final bool isMedium;

  @override
  State<DynamicAStarGraphDashboard> createState() =>
      _DynamicAStarGraphDashboardState();
}

class _DynamicAStarGraphDashboardState
    extends State<DynamicAStarGraphDashboard> {
  int _pageIndex = 0;
  bool _isPlaying = false;
  Timer? _playTimer;
  String _lastRouteKey = '';

  DynamicAStarGraph get _graph => widget.controller.activeDynamicGraph;

  @override
  void initState() {
    super.initState();
    _lastRouteKey = _graph.routeKey;
    widget.controller.addListener(_onControllerChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted &&
          _graph.isValid &&
          !MediaQuery.disableAnimationsOf(context)) {
        _startAutoPlay();
      }
    });
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onControllerChanged);
    _playTimer?.cancel();
    _playTimer = null;
    _isPlaying = false;
    super.dispose();
  }

  void _onControllerChanged() {
    if (!mounted) return;
    final currentKey = _graph.routeKey;
    if (currentKey != _lastRouteKey) {
      _lastRouteKey = currentKey;
      setState(() {
        _pageIndex = 0;
      });
      if (_graph.isValid && !MediaQuery.disableAnimationsOf(context)) {
        _startAutoPlay();
      } else {
        _stopAutoPlay();
      }
      return;
    }

    if (_pageIndex >= _graph.pages.length && _graph.pages.isNotEmpty) {
      setState(() => _pageIndex = _graph.pages.length - 1);
    }

    if (_isPlaying) {
      _restartTimerWithCurrentSpeed();
    }
  }

  void _startAutoPlay() {
    if (!_graph.isValid) return;
    if (_pageIndex >= _graph.pages.length - 1) {
      setState(() => _pageIndex = 0);
    }
    setState(() => _isPlaying = true);
    _restartTimerWithCurrentSpeed();
  }

  void _restartTimerWithCurrentSpeed() {
    _playTimer?.cancel();
    final stepMs = widget.controller.searchSpeed.graphStepMs;
    _playTimer = Timer.periodic(Duration(milliseconds: stepMs), (_) {
      if (!mounted) {
        _playTimer?.cancel();
        _playTimer = null;
        return;
      }
      final maxIdx = _graph.pages.length - 1;
      if (_pageIndex < maxIdx) {
        setState(() => _pageIndex++);
      } else {
        _stopAutoPlay();
      }
    });
  }

  void _stopAutoPlay() {
    _playTimer?.cancel();
    _playTimer = null;
    if (mounted && _isPlaying) {
      setState(() => _isPlaying = false);
    } else {
      _isPlaying = false;
    }
  }

  void _togglePlay() {
    if (_isPlaying) {
      _stopAutoPlay();
    } else {
      _startAutoPlay();
    }
  }

  void _prevPage() {
    _stopAutoPlay();
    if (_pageIndex > 0) {
      setState(() => _pageIndex--);
    }
  }

  void _nextPage() {
    _stopAutoPlay();
    if (_pageIndex < _graph.pages.length - 1) {
      setState(() => _pageIndex++);
    }
  }

  void _resetPages() {
    _stopAutoPlay();
    setState(() => _pageIndex = 0);
  }

  @override
  Widget build(BuildContext context) {
    final graph = _graph;
    if (!graph.isValid) {
      return const Center(
        child: Text('Pilih Goal State untuk melihat graf A*.'),
      );
    }

    final safeIdx = _pageIndex.clamp(0, graph.pages.length - 1);
    final page = graph.pages[safeIdx];

    final graphCard = _MapStyledGraphCard(
      graph: graph,
      page: page,
      controller: widget.controller,
      isPlaying: _isPlaying,
      isCompact: widget.isCompact,
      onTogglePlay: _togglePlay,
      onPrev: _prevPage,
      onNext: _nextPage,
      onReset: _resetPages,
      onSelectPage: (idx) {
        _stopAutoPlay();
        setState(() => _pageIndex = idx);
      },
    );

    final formulaCard = _DynamicFormulaAndTableCard(
      graph: graph,
      page: page,
      isCompact: widget.isCompact,
    );

    if (widget.isCompact) {
      return SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(12, 186, 12, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            WaypointQuickStrip(controller: widget.controller),
            const SizedBox(height: 10),
            SizedBox(height: 510, child: graphCard),
            const SizedBox(height: 12),
            formulaCard,
            const SizedBox(height: 12),
            RouteDecisionAnalysisSection(
              controller: widget.controller,
              isCompact: true,
            ),
          ],
        ),
      );
    }

    return Padding(
      padding: EdgeInsets.fromLTRB(
        widget.isMedium ? 14 : 16,
        88,
        widget.isMedium ? 14 : 16,
        16,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          WaypointQuickStrip(controller: widget.controller),
          const SizedBox(height: 10),
          Expanded(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(flex: 6, child: graphCard),
                const SizedBox(width: 14),
                Expanded(
                  flex: 5,
                  child: SingleChildScrollView(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        formulaCard,
                        const SizedBox(height: 12),
                        RouteDecisionAnalysisSection(
                          controller: widget.controller,
                          isCompact: widget.isMedium,
                        ),
                      ],
                    ),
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

class _MapStyledGraphCard extends StatefulWidget {
  const _MapStyledGraphCard({
    required this.graph,
    required this.page,
    required this.controller,
    required this.isPlaying,
    required this.isCompact,
    required this.onTogglePlay,
    required this.onPrev,
    required this.onNext,
    required this.onReset,
    required this.onSelectPage,
  });

  final DynamicAStarGraph graph;
  final DynamicAStarPage page;
  final NavigationController controller;
  final bool isPlaying;
  final bool isCompact;
  final VoidCallback onTogglePlay;
  final VoidCallback onPrev;
  final VoidCallback onNext;
  final VoidCallback onReset;
  final ValueChanged<int> onSelectPage;

  @override
  State<_MapStyledGraphCard> createState() => _MapStyledGraphCardState();
}

class _MapStyledGraphCardState extends State<_MapStyledGraphCard> {
  final TransformationController _transformController =
      TransformationController();
  Size _viewportSize = Size.zero;
  String _fittedRouteKey = '';

  Size get _virtualBoardSize {
    final spineCount = math.max(5, widget.graph.optimalPathIds.length);
    final w = (200.0 + spineCount * 92.0).clamp(660.0, 2180.0);
    return Size(w, 480.0);
  }

  @override
  void dispose() {
    _transformController.dispose();
    super.dispose();
  }

  void _fitGraphToViewport({Size? overrideViewport}) {
    final vp = overrideViewport ?? _viewportSize;
    if (vp.width <= 0 || vp.height <= 0) return;
    final board = _virtualBoardSize;
    final rawFit = math.min(vp.width / board.width, vp.height / board.height);
    // Untuk graf rute panjang (lebar > 1100 px), jaga skala tetap terbaca nyaman
    // lalu pengguna bisa menggeser (pan) mulus ke kanan menuju Goal State.
    final fitScale = board.width > 1100
        ? math.max(rawFit, 0.72).clamp(0.55, 1.10)
        : rawFit.clamp(0.45, 1.15);
    final scaledW = board.width * fitScale;
    final scaledH = board.height * fitScale;
    final tx = scaledW <= vp.width ? (vp.width - scaledW) / 2 : 12.0;
    final ty = (vp.height - scaledH) / 2;
    _transformController.value = Matrix4.identity()
      ..translateByDouble(tx, ty, 0.0, 1.0)
      ..scaleByDouble(fitScale, fitScale, fitScale, 1.0);
  }

  void _zoomBy(double factor) {
    if (_viewportSize.width <= 0 || _viewportSize.height <= 0) return;
    final current = _transformController.value.clone();
    final curScale = current.getMaxScaleOnAxis();
    final targetScale = (curScale * factor).clamp(0.48, 2.40);
    final applied = targetScale / curScale;
    if ((applied - 1.0).abs() < 0.01) return;
    final cx = _viewportSize.width / 2;
    final cy = _viewportSize.height / 2;
    final zoomMatrix = Matrix4.identity()
      ..translateByDouble(cx, cy, 0.0, 1.0)
      ..scaleByDouble(applied, applied, applied, 1.0)
      ..translateByDouble(-cx, -cy, 0.0, 1.0);
    _transformController.value = zoomMatrix * current;
  }

  void _openFullscreenGraph(BuildContext context) {
    final palette = context.palette;
    showDialog<void>(
      context: context,
      builder: (ctx) {
        return Dialog.fullscreen(
          backgroundColor: palette.canvasBg,
          child: SafeArea(
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 10, 12, 8),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${widget.graph.originName} → ${widget.graph.destinationName}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(ctx).textTheme.titleMedium
                                  ?.copyWith(fontFamily: 'BricolageGrotesque'),
                            ),
                            Text(
                              'Hal. ${widget.page.pageNumber}/${widget.page.totalPages} · Cubit atau geser untuk memperbesar graf',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(ctx).textTheme.bodySmall,
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: 'Tutup Layar Penuh',
                        onPressed: () => Navigator.of(ctx).pop(),
                        icon: Icon(
                          Icons.close_rounded,
                          color: palette.textPrimary,
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: Container(
                    margin: const EdgeInsets.fromLTRB(12, 0, 12, 14),
                    decoration: BoxDecoration(
                      color: palette.mapGround,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: palette.cardBorder),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: InteractiveViewer(
                      constrained: false,
                      boundaryMargin: const EdgeInsets.all(140),
                      minScale: 0.45,
                      maxScale: 2.8,
                      child: SizedBox.fromSize(
                        size: _virtualBoardSize,
                        child: CustomPaint(
                          size: _virtualBoardSize,
                          painter: _MapThemedDynamicGraphPainter(
                            graph: widget.graph,
                            page: widget.page,
                            palette: palette,
                          ),
                        ),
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
    final graph = widget.graph;
    final page = widget.page;
    final boardSize = _virtualBoardSize;

    return Container(
      padding: EdgeInsets.all(widget.isCompact ? 12 : 16),
      decoration: BoxDecoration(
        color: palette.cardBg,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: palette.cardBorder.withValues(alpha: 0.72)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(
              alpha: palette.isDark ? 0.28 : 0.05,
            ),
            blurRadius: 18,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Header Dinamis per Tujuan & Nomor Halaman
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Graf Peta A*: ${graph.originName} → ${graph.destinationName}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontFamily: 'BricolageGrotesque',
                        fontSize: widget.isCompact ? 14.5 : 16.5,
                      ),
                    ),
                    Text(
                      page.isGoalReached
                          ? 'Rute optimal: ${graph.optimalPathCodes.join(" → ")} (${graph.nodes.length} simpul)'
                          : 'Simpul ${page.selectedEntry.code} (${page.selectedEntry.label}) · f=${DynamicAStarGraphBuilder.fmt(page.selectedEntry.fCost)} km',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: page.isGoalReached
                            ? palette.statusSuccess
                            : palette.brandPrimary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: page.isGoalReached
                      ? palette.statusSuccess
                      : palette.brandPrimary,
                  borderRadius: BorderRadius.circular(RidingRadius.pill),
                ),
                child: Text(
                  'Hal. ${page.pageNumber}/${page.totalPages}',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    color: page.isGoalReached
                        ? Colors.white
                        : palette.onBrandPrimary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          // Legenda Visual & Info Non-Tol di luar area gambar graf
          Wrap(
            spacing: 12,
            runSpacing: 4,
            children: [
              _GraphLegendDot(
                color: palette.royalBlue,
                label: 'Start State (S) & Jalur A*',
              ),
              _GraphLegendDot(
                color: palette.statusSuccess,
                label: 'Goal State (G)',
              ),
              _GraphLegendDot(
                color: palette.deepNavy,
                label: 'Dievaluasi',
              ),
              _GraphLegendDot(
                color: palette.powderBlue,
                label: 'Open List (${graph.nodes.length} simpul)',
              ),
            ],
          ),
          const SizedBox(height: 8),
          // Kanvas Graf Lega yang Bisa Digeser (Pan), Di-zoom, & Layar Penuh
          Expanded(
            child: Container(
              decoration: BoxDecoration(
                color: palette.mapGround,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: palette.cardBorder.withValues(alpha: 0.72),
                ),
              ),
              clipBehavior: Clip.antiAlias,
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final vp = Size(constraints.maxWidth, constraints.maxHeight);
                  if (_viewportSize != vp || _fittedRouteKey != graph.routeKey) {
                    _viewportSize = vp;
                    _fittedRouteKey = graph.routeKey;
                    WidgetsBinding.instance.addPostFrameCallback((_) {
                      if (mounted) {
                        _fitGraphToViewport(overrideViewport: vp);
                      }
                    });
                  }

                  return Stack(
                    children: [
                      Positioned.fill(
                        child: InteractiveViewer(
                          transformationController: _transformController,
                          constrained: false,
                          boundaryMargin: const EdgeInsets.all(140),
                          minScale: 0.45,
                          maxScale: 2.5,
                          child: SizedBox.fromSize(
                            size: boardSize,
                            child: CustomPaint(
                              size: boardSize,
                              painter: _MapThemedDynamicGraphPainter(
                                graph: graph,
                                page: page,
                                palette: palette,
                              ),
                            ),
                          ),
                        ),
                      ),
                      // Kontrol Zoom & Layar Penuh Kanan Atas (kompak, tidak menutup simpul)
                      Positioned(
                        top: 8,
                        right: 8,
                        child: GlassSurface(
                          borderRadius: 10,
                          padding: const EdgeInsets.all(3),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              _GraphZoomIcon(
                                tooltip: 'Perbesar Graf',
                                icon: Icons.add_rounded,
                                onTap: () => _zoomBy(1.25),
                              ),
                              _GraphZoomIcon(
                                tooltip: 'Perkecil Graf',
                                icon: Icons.remove_rounded,
                                onTap: () => _zoomBy(0.8),
                              ),
                              _GraphZoomIcon(
                                tooltip: 'Pas di Layar',
                                icon: Icons.fit_screen_rounded,
                                onTap: _fitGraphToViewport,
                              ),
                              _GraphZoomIcon(
                                tooltip: 'Buka Layar Penuh',
                                icon: Icons.open_in_full_rounded,
                                onTap: () => _openFullscreenGraph(context),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
          ),
          const SizedBox(height: 10),
          // Kontrol Pemutaran Lambat & Navigasi Halaman Dinamis
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            alignment: WrapAlignment.spaceBetween,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _MiniControlBtn(
                    tooltip: 'Ulangi ke Halaman 1',
                    icon: Icons.replay_rounded,
                    onTap: widget.onReset,
                  ),
                  const SizedBox(width: 6),
                  _MiniControlBtn(
                    tooltip: 'Halaman Sebelumnya',
                    icon: Icons.skip_previous_rounded,
                    onTap: page.pageNumber > 1 ? widget.onPrev : null,
                  ),
                  const SizedBox(width: 6),
                  GlowActionButton(
                    label: widget.isPlaying ? 'Jeda' : 'Putar A*',
                    icon: widget.isPlaying
                        ? Icons.pause_rounded
                        : Icons.play_arrow_rounded,
                    backgroundColor: palette.brandPrimary,
                    foregroundColor: palette.onBrandPrimary,
                    enableGlow: false,
                    borderRadius: const BorderRadius.all(
                      Radius.circular(RidingRadius.pill),
                    ),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 8,
                    ),
                    textStyle: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                    iconSize: 16,
                    onPressed: widget.onTogglePlay,
                  ),
                  const SizedBox(width: 6),
                  _MiniControlBtn(
                    tooltip: 'Halaman Berikutnya',
                    icon: Icons.skip_next_rounded,
                    onTap: page.pageNumber < page.totalPages
                        ? widget.onNext
                        : null,
                  ),
                ],
              ),
              _SearchSpeedCompactBar(controller: widget.controller),
            ],
          ),
          const SizedBox(height: 8),
          // Pemilih Halaman Dinamis (1..totalPages yang berubah tiap tujuan!)
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (int i = 0; i < graph.pages.length; i++) ...[
                  GestureDetector(
                    onTap: () => widget.onSelectPage(i),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 140),
                      width: 28,
                      height: 26,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: i == page.pageNumber - 1
                            ? palette.brandPrimary
                            : (i < page.pageNumber - 1
                                  ? palette.brandPrimary.withValues(alpha: 0.14)
                                  : palette.cardAltBg),
                        borderRadius: BorderRadius.circular(7),
                      ),
                      child: Text(
                        '${i + 1}',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: i == page.pageNumber - 1
                              ? palette.onBrandPrimary
                              : palette.textSecondary,
                        ),
                      ),
                    ),
                  ),
                  if (i < graph.pages.length - 1) const SizedBox(width: 4),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _GraphZoomIcon extends StatelessWidget {
  const _GraphZoomIcon({
    required this.tooltip,
    required this.icon,
    required this.onTap,
  });

  final String tooltip;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(7),
        child: SizedBox(
          width: 28,
          height: 28,
          child: Icon(icon, size: 16, color: palette.textPrimary),
        ),
      ),
    );
  }
}

class _DynamicFormulaAndTableCard extends StatelessWidget {
  const _DynamicFormulaAndTableCard({
    required this.graph,
    required this.page,
    required this.isCompact,
  });

  final DynamicAStarGraph graph;
  final DynamicAStarPage page;
  final bool isCompact;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 1. Kartu Ringkasan Rute & Rumus Evaluasi A*
        Container(
          padding: EdgeInsets.all(isCompact ? 13 : 16),
          decoration: BoxDecoration(
            color: palette.cardBg,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: palette.cardBorder.withValues(alpha: 0.7),
            ),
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
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    Icons.functions_rounded,
                    size: 18,
                    color: palette.brandPrimary,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Penyelesaian A* · Halaman ${page.pageNumber} dari ${page.totalPages}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontFamily: 'BricolageGrotesque',
                        fontSize: 15,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xFF014BAA), Color(0xFF052659)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'f(n) = g(n) + h(n)',
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontFamily: 'BricolageGrotesque',
                        color: palette.iceBlue,
                        fontSize: 16.5,
                      ),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      '• Rute aktif: ${graph.originName} (Start State) → ${graph.destinationName} (Goal State)\n'
                      '• g(n) = Akumulasi panjang geometri jalan nyata (km) × bobot lalu lintas\n'
                      '• h(n) = Estimasi heuristik garis lurus Haversine (km) menuju Goal State ${graph.destinationName}',
                      style: TextStyle(
                        fontSize: 11.5,
                        height: 1.45,
                        color: Colors.white.withValues(alpha: 0.92),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),

        const SizedBox(height: 12),

        // 2. Tabel Evaluasi Open List Dinamis bertema Royal Blue
        Container(
          padding: EdgeInsets.all(isCompact ? 13 : 16),
          decoration: BoxDecoration(
            color: palette.cardBg,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: palette.cardBorder.withValues(alpha: 0.7),
            ),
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
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Tabel Evaluasi Open List (Hal. ${page.pageNumber})',
                style: Theme.of(context).textTheme.titleSmall?.copyWith(
                  fontFamily: 'BricolageGrotesque',
                  fontSize: 14,
                ),
              ),
              const SizedBox(height: 10),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: _DynamicOpenListTable(
                  entries: page.openList,
                  selectedNodeId: page.selectedNodeId,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Simpul terpilih pada halaman ini: ${page.selectedEntry.code} (${page.selectedEntry.label}) dengan f(n) terkecil.',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  fontSize: 11,
                  color: palette.textMuted,
                ),
              ),
            ],
          ),
        ),

        const SizedBox(height: 12),

        // 3. Penjelasan Ekspansi & Keputusan Halaman
        Container(
          padding: EdgeInsets.all(isCompact ? 13 : 16),
          decoration: BoxDecoration(
            color: page.isGoalReached
                ? palette.statusSuccess.withValues(alpha: 0.11)
                : palette.cardBg,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: page.isGoalReached
                  ? palette.statusSuccess
                  : palette.cardBorder.withValues(alpha: 0.7),
              width: page.isGoalReached ? 1.5 : 1.0,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                page.expansionFormula,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  fontSize: 12.2,
                  height: 1.45,
                  color: palette.textPrimary,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Keputusan Hal. ${page.pageNumber}: ${page.decisionText}',
                style: Theme.of(context).textTheme.titleSmall?.copyWith(
                  fontSize: 12.6,
                  height: 1.4,
                  color: page.isGoalReached
                      ? palette.statusSuccess
                      : palette.brandPrimary,
                ),
              ),
              if (page.isGoalReached) ...[
                const SizedBox(height: 10),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: palette.statusSuccess,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    'RUTE OPTIMAL A*: ${graph.optimalPathCodes.join(" → ")} · '
                    '${graph.optimalDistanceKm.toStringAsFixed(2)} km · '
                    '~${math.max(1, graph.optimalMinutes.round())} mnt · '
                    'f(G) = ${DynamicAStarGraphBuilder.fmt(graph.optimalF)}',
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      color: Colors.white,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _DynamicOpenListTable extends StatelessWidget {
  const _DynamicOpenListTable({
    required this.entries,
    required this.selectedNodeId,
  });

  final List<DynamicOpenEntry> entries;
  final String selectedNodeId;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    const headerBg = Color(0xFF052659);
    const colWidth = 74.0;
    const labelColWidth = 56.0;

    Widget buildCell(
      String text, {
      required double width,
      required Color bg,
      required Color fg,
      bool bold = false,
      bool selectedBorder = false,
    }) {
      return Container(
        width: width,
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: bg,
          border: Border.all(
            color: selectedBorder ? palette.brandPrimary : palette.cardBorder,
            width: selectedBorder ? 1.6 : 0.8,
          ),
        ),
        child: Text(
          text,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 12,
            fontWeight: bold ? FontWeight.w800 : FontWeight.w600,
            color: fg,
          ),
        ),
      );
    }

    final rows = <(String, String Function(DynamicOpenEntry))>[
      ('n', (e) => e.code),
      ('f(n)', (e) => DynamicAStarGraphBuilder.fmt(e.fCost)),
      ('h(n)', (e) => DynamicAStarGraphBuilder.fmt(e.hCost)),
      ('g(n)', (e) => DynamicAStarGraphBuilder.fmt(e.gCost)),
    ];

    return ClipRRect(
      borderRadius: BorderRadius.circular(10),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (int r = 0; r < rows.length; r++)
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                buildCell(
                  rows[r].$1,
                  width: labelColWidth,
                  bg: headerBg,
                  fg: Colors.white,
                  bold: true,
                ),
                for (final entry in entries)
                  buildCell(
                    rows[r].$2(entry),
                    width: colWidth,
                    bg: entry.nodeId == selectedNodeId
                        ? palette.brandPrimary.withValues(
                            alpha: r == 0 ? 0.22 : 0.10,
                          )
                        : (r == 0 ? palette.cardAltBg : palette.cardBg),
                    fg: entry.nodeId == selectedNodeId
                        ? palette.brandPrimary
                        : palette.textPrimary,
                    bold: r == 0 || entry.nodeId == selectedNodeId,
                    selectedBorder: entry.nodeId == selectedNodeId,
                  ),
              ],
            ),
        ],
      ),
    );
  }
}

class _GraphLegendDot extends StatelessWidget {
  const _GraphLegendDot({
    required this.color,
    required this.label,
  });

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(
            color: color,
            shape: BoxShape.circle,
          ),
        ),
        const SizedBox(width: 5),
        Flexible(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              fontSize: 10.5,
              color: palette.textSecondary,
            ),
          ),
        ),
      ],
    );
  }
}

class _MiniControlBtn extends StatelessWidget {
  const _MiniControlBtn({
    required this.tooltip,
    required this.icon,
    required this.onTap,
  });

  final String tooltip;
  final IconData icon;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Tooltip(
      message: tooltip,
      child: Material(
        color: palette.cardAltBg,
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(10),
          child: SizedBox(
            width: 36,
            height: 36,
            child: Icon(
              icon,
              size: 19,
              color: onTap == null
                  ? palette.textMuted.withValues(alpha: 0.4)
                  : palette.textPrimary,
            ),
          ),
        ),
      ),
    );
  }
}

/// CustomPainter graf A* dinamis bertema kartografi peta ridingTime
/// (kisi peta, ruas jalan ber-casing, kode lalu lintas, pin Royal Blue & Emerald).
class _MapThemedDynamicGraphPainter extends CustomPainter {
  const _MapThemedDynamicGraphPainter({
    required this.graph,
    required this.page,
    required this.palette,
  });

  final DynamicAStarGraph graph;
  final DynamicAStarPage page;
  final RidingPalette palette;

  @override
  void paint(Canvas canvas, Size size) {
    // 1. Latar kisi kartografi halus ala RoadMapPainter.
    final gridPaint = Paint()
      ..color = palette.textMuted.withValues(
        alpha: palette.isDark ? 0.07 : 0.06,
      )
      ..strokeWidth = 1.0;
    const gridStep = 44.0;
    for (double x = gridStep; x < size.width; x += gridStep) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), gridPaint);
    }
    for (double y = gridStep; y < size.height; y += gridStep) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }

    const padX = 48.0;
    const padY = 52.0;
    final w = math.max(10.0, size.width - padX * 2);
    final h = math.max(10.0, size.height - padY * 2);

    Offset toCanvas(Offset norm) =>
        Offset(padX + norm.dx * w, padY + norm.dy * h);

    final posMap = <String, Offset>{
      for (final n in graph.nodes) n.id: toCanvas(n.normalizedPos),
    };

    final openIds = page.openList.map((e) => e.nodeId).toSet();
    final optimalPairs = <String>{};
    if (page.isGoalReached) {
      for (int i = 0; i < graph.optimalPathIds.length - 1; i++) {
        final a = graph.optimalPathIds[i];
        final b = graph.optimalPathIds[i + 1];
        optimalPairs.add('$a->$b');
        optimalPairs.add('$b->$a');
      }
    }

    const nodeRadius = 17.5;

    // 2. Gambar ruas jaringan jalan mengikuti lekukan edge.geometry nyata (bukan garis lurus).
    for (final edge in graph.edges) {
      final p1 = posMap[edge.fromId];
      final p2 = posMap[edge.toId];
      if (p1 == null || p2 == null) continue;

      final curvePts = edge.normalizedGeometry.length >= 2
          ? edge.normalizedGeometry.map(toCanvas).toList(growable: false)
          : <Offset>[p1, p2];
      final edgePath = Path()..moveTo(curvePts.first.dx, curvePts.first.dy);
      for (int i = 1; i < curvePts.length; i++) {
        edgePath.lineTo(curvePts[i].dx, curvePts[i].dy);
      }

      final k1 = '${edge.fromId}->${edge.toId}';
      final k2 = '${edge.toId}->${edge.fromId}';
      final isOptimal = optimalPairs.contains(k1);
      final isActiveTree =
          page.activeTreeParents[edge.toId] == edge.fromId ||
          page.activeTreeParents[edge.fromId] == edge.toId;
      final isIgnored =
          page.ignoredEdgeKeys.contains(k1) || page.ignoredEdgeKeys.contains(k2);

      // Casing dasar jalan peta melengkung mengikuti geometri jalan asli
      canvas.drawPath(
        edgePath,
        Paint()
          ..style = PaintingStyle.stroke
          ..color = palette.mapRoadCasing.withValues(
            alpha: isOptimal ? 0.9 : 0.55,
          )
          ..strokeWidth = isOptimal ? 7.5 : (isActiveTree ? 5.6 : 4.2)
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round,
      );

      final Color coreColor;
      final double coreWidth;
      if (isOptimal) {
        coreColor = palette.statusSuccess;
        coreWidth = 4.4;
      } else if (isActiveTree) {
        coreColor = palette.routeRemaining;
        coreWidth = 3.2;
      } else if (isIgnored) {
        coreColor = palette.textMuted.withValues(alpha: 0.42);
        coreWidth = 1.8;
      } else if (edge.traffic == RoadTraffic.padat) {
        coreColor = palette.mapCongestionHigh.withValues(alpha: 0.65);
        coreWidth = 2.4;
      } else if (edge.traffic == RoadTraffic.sedang) {
        coreColor = palette.mapCongestionMedium.withValues(alpha: 0.65);
        coreWidth = 2.2;
      } else {
        coreColor = palette.mapRoad;
        coreWidth = 2.4;
      }

      if (isIgnored && !isOptimal && !isActiveTree) {
        _drawDashedPolyline(canvas, curvePts, coreColor, coreWidth);
      } else {
        canvas.drawPath(
          edgePath,
          Paint()
            ..style = PaintingStyle.stroke
            ..color = coreColor
            ..strokeWidth = coreWidth
            ..strokeCap = StrokeCap.round
            ..strokeJoin = StrokeJoin.round,
        );
      }

      // Panah arah untuk ruas satu arah (one-way) pada Graf A*
      if (edge.oneWay != OneWayDirection.none && curvePts.length >= 2) {
        final directedPts = edge.oneWay == OneWayDirection.reverse
            ? curvePts.reversed.toList(growable: false)
            : curvePts;
        final arrowIdx = ((directedPts.length - 1) * 0.62)
            .round()
            .clamp(0, directedPts.length - 2);
        final aPt = directedPts[arrowIdx];
        final bPt = directedPts[arrowIdx + 1];
        final angle = math.atan2(bPt.dy - aPt.dy, bPt.dx - aPt.dx);
        final tip = Offset((aPt.dx + bPt.dx) / 2, (aPt.dy + bPt.dy) / 2);
        const arrowLen = 6.5;
        final arrowColor = isOptimal
            ? palette.statusSuccess
            : (palette.isDark
                  ? const Color(0xFFA78BFA)
                  : const Color(0xFF7C3AED));
        final arrowPath = Path()
          ..moveTo(
            tip.dx + math.cos(angle) * arrowLen,
            tip.dy + math.sin(angle) * arrowLen,
          )
          ..lineTo(
            tip.dx + math.cos(angle + 2.45) * arrowLen,
            tip.dy + math.sin(angle + 2.45) * arrowLen,
          )
          ..lineTo(
            tip.dx + math.cos(angle - 2.45) * arrowLen,
            tip.dy + math.sin(angle - 2.45) * arrowLen,
          )
          ..close();
        canvas.drawPath(arrowPath, Paint()..color = arrowColor);
      }

      // Label bobot km ditempatkan rapi di tengah kurva tanpa bertabrakan dengan label simpul
      if (isOptimal || isActiveTree) {
        final rawMid = curvePts.length == 2
            ? Offset((curvePts.first.dx + curvePts.last.dx) / 2, (curvePts.first.dy + curvePts.last.dy) / 2)
            : curvePts[curvePts.length ~/ 2];
        final isHorizontalSpine = (curvePts.first.dy - curvePts.last.dy).abs() < 4.0;
        final mid = isHorizontalSpine ? rawMid.translate(0, -13) : rawMid;
        final tp = TextPainter(
          text: TextSpan(
            text: edge.weightedCostKm.toStringAsFixed(1),
            style: TextStyle(
              fontFamily: 'Outfit',
              fontSize: 9.4,
              fontWeight: FontWeight.w800,
              color: isOptimal ? palette.statusSuccess : palette.textPrimary,
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        final pill = RRect.fromRectAndRadius(
          Rect.fromCenter(
            center: mid,
            width: tp.width + 8,
            height: tp.height + 3,
          ),
          const Radius.circular(5),
        );
        canvas.drawRRect(
          pill,
          Paint()..color = palette.cardBg.withValues(alpha: 0.94),
        );
        tp.paint(canvas, Offset(mid.dx - tp.width / 2, mid.dy - tp.height / 2));
      }
    }

    // 3. Gambar simpul persimpangan bergaya pin peta Royal Blue / Emerald.
    for (final node in graph.nodes) {
      final center = posMap[node.id]!;
      final isSelected = node.id == page.selectedNodeId;
      final isClosed = page.closedNodeIds.contains(node.id);
      final isOpen = openIds.contains(node.id);

      Color fill;
      Color border;
      Color textColor;

      if (node.isOrigin) {
        fill = palette.royalBlue;
        border = Colors.white;
        textColor = Colors.white;
      } else if (node.isGoal) {
        fill = palette.statusSuccess;
        border = Colors.white;
        textColor = Colors.white;
      } else if (isClosed) {
        fill = palette.isDark ? palette.steelBlue : palette.deepNavy;
        border = palette.iceBlue;
        textColor = Colors.white;
      } else if (isOpen) {
        fill = palette.isDark ? palette.deepNavy : palette.cardBg;
        border = palette.brandPrimary;
        textColor = palette.brandPrimary;
      } else {
        fill = palette.cardBg;
        border = palette.cardBorder;
        textColor = palette.textMuted;
      }

      if (isSelected) {
        canvas.drawCircle(
          center,
          nodeRadius + 7,
          Paint()..color = palette.brandPrimary.withValues(alpha: 0.18),
        );
        _drawDashedCircle(
          canvas,
          center,
          nodeRadius + 4.2,
          palette.brandPrimary,
        );
      }

      canvas.drawCircle(
        center.translate(0, 1.5),
        nodeRadius,
        Paint()..color = Colors.black.withValues(alpha: 0.14),
      );
      canvas.drawCircle(center, nodeRadius, Paint()..color = fill);
      canvas.drawCircle(
        center,
        nodeRadius,
        Paint()
          ..color = border
          ..style = PaintingStyle.stroke
          ..strokeWidth = (node.isOrigin || node.isGoal || isSelected) ? 2.2 : 1.5,
      );

      final labelPainter = TextPainter(
        text: TextSpan(
          text: node.code,
          style: TextStyle(
            fontFamily: 'BricolageGrotesque',
            fontSize: (nodeRadius * 0.78).clamp(8.5, 13.0),
            fontWeight: FontWeight.w800,
            color: textColor,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      labelPainter.paint(
        canvas,
        Offset(
          center.dx - labelPainter.width / 2,
          center.dy - labelPainter.height / 2,
        ),
      );

      // Nama lokasi singkat di bawah lingkaran simpul agar graf mudah dipahami saat presentasi
      final shortName = _compactNodeLabel(node.label);
      final namePainter = TextPainter(
        text: TextSpan(
          text: shortName,
          style: TextStyle(
            fontFamily: 'Outfit',
            fontSize: 8.6,
            fontWeight: (node.isOrigin || node.isGoal || isSelected)
                ? FontWeight.w700
                : FontWeight.w600,
            color: (node.isOrigin || node.isGoal)
                ? palette.textPrimary
                : palette.textSecondary,
          ),
        ),
        maxLines: 1,
        ellipsis: '…',
        textDirection: TextDirection.ltr,
      )..layout(maxWidth: 82);
      final nameOffsetY = center.dy + nodeRadius + 5;
      final namePill = RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: Offset(center.dx, nameOffsetY + namePainter.height / 2),
          width: namePainter.width + 7,
          height: namePainter.height + 3,
        ),
        const Radius.circular(5),
      );
      canvas.drawRRect(
        namePill,
        Paint()..color = palette.cardBg.withValues(alpha: 0.88),
      );
      namePainter.paint(
        canvas,
        Offset(center.dx - namePainter.width / 2, nameOffsetY),
      );

      // Pill f(n) di atas node yang sedang dipilih pada halaman aktif
      if (isSelected) {
        final fTag = TextPainter(
          text: TextSpan(
            text: 'f=${DynamicAStarGraphBuilder.fmt(page.selectedEntry.fCost)}',
            style: const TextStyle(
              fontFamily: 'Outfit',
              fontSize: 9.5,
              fontWeight: FontWeight.w800,
              color: Colors.white,
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        final tagCenter = Offset(center.dx, center.dy - nodeRadius - 14);
        final tagRect = RRect.fromRectAndRadius(
          Rect.fromCenter(
            center: tagCenter,
            width: fTag.width + 10,
            height: fTag.height + 4,
          ),
          const Radius.circular(8),
        );
        canvas.drawRRect(
          tagRect,
          Paint()..color = const Color(0xFF021024),
        );
        fTag.paint(
          canvas,
          Offset(tagCenter.dx - fTag.width / 2, tagCenter.dy - fTag.height / 2),
        );
      }
    }
  }

  String _compactNodeLabel(String raw) {
    final cleaned = raw
        .replaceFirst('Simpang ', '')
        .replaceFirst('Terminal ', '')
        .replaceFirst('Kota Serang', '')
        .replaceAll(RegExp(r'\s*\(.*?\)'), '')
        .trim();
    if (cleaned.isEmpty) return raw;
    return cleaned.length > 13 ? '${cleaned.substring(0, 12)}…' : cleaned;
  }

  void _drawDashedPolyline(
    Canvas canvas,
    List<Offset> pts,
    Color color,
    double width,
  ) {
    if (pts.length < 2) return;
    final paint = Paint()
      ..color = color
      ..strokeWidth = width
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    const dashLen = 5.0;
    const gapLen = 4.0;
    for (int i = 0; i < pts.length - 1; i++) {
      final a = pts[i];
      final b = pts[i + 1];
      final total = (b - a).distance;
      if (total <= 0.5) continue;
      final dir = Offset((b.dx - a.dx) / total, (b.dy - a.dy) / total);
      double d = 0.0;
      while (d < total) {
        final end = math.min(d + dashLen, total);
        canvas.drawLine(a + dir * d, a + dir * end, paint);
        d += dashLen + gapLen;
      }
    }
  }

  void _drawDashedCircle(
    Canvas canvas,
    Offset center,
    double radius,
    Color color,
  ) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0
      ..strokeCap = StrokeCap.round;
    const segments = 12;
    const sweep = (math.pi * 2) / segments;
    for (int i = 0; i < segments; i++) {
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radius),
        i * sweep,
        sweep * 0.55,
        false,
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _MapThemedDynamicGraphPainter oldDelegate) {
    return oldDelegate.graph.routeKey != graph.routeKey ||
        oldDelegate.page.pageNumber != page.pageNumber ||
        oldDelegate.palette != palette;
  }
}
