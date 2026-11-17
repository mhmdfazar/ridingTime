import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../../controllers/navigation_controller.dart';
import '../../core/theme/app_theme.dart';
import '../../models/astar_result.dart';
import '../../models/ride_state.dart';
import '../../models/waypoint.dart';
import '../common/glow_button.dart';
import 'road_map_painter.dart';

/// Kanvas peta jaringan jalan vektor yang luas (2800 x 1900) dan dapat digeser-geser (pan)
/// serta di-zoom secara bebas, lengkap dengan navigasi turn-by-turn, kamera follow rider,
/// animasi pencarian garis A*, dan pelacakan rider 60fps.
class RoadMapCanvas extends StatefulWidget {
  const RoadMapCanvas({
    super.key,
    required this.controller,
    this.isCompact = false,
    this.topOverlayInset = 0.0,
  });

  final NavigationController controller;
  final bool isCompact;
  final double topOverlayInset;

  @override
  State<RoadMapCanvas> createState() => _RoadMapCanvasState();
}

class _RoadMapCanvasState extends State<RoadMapCanvas>
    with TickerProviderStateMixin {
  late final AnimationController _searchController;
  late final AnimationController _rideController;
  late final AnimationController _pulseController;
  late final AnimationController _cameraController;
  late final TransformationController _transformController;

  Animation<Matrix4>? _cameraAnimation;
  Size _viewportSize = Size.zero;
  bool _hasInitialFocus = false;

  AStarResult? _cachedFollowResult;
  ui.PathMetric? _cachedFollowMetric;
  final RoadMapRenderCache _renderCache = RoadMapRenderCache();

  int _lastSearchTriggerId = -1;
  int _lastRideActionNonce = -1;
  int _lastCameraFocusNonce = -1;
  SimulationSpeed _lastSpeed = SimulationSpeed.x1;

  @override
  void initState() {
    super.initState();
    _transformController = TransformationController();

    _searchController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 950),
    )..addListener(() {
        if (widget.controller.searchProgress.value != _searchController.value) {
          widget.controller.searchProgress.value = _searchController.value;
        }
      })
      ..addStatusListener((status) {
        if (status == AnimationStatus.completed) {
          widget.controller.onSearchAnimationCompleted();
        }
      });

    _rideController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 7000),
    )..addListener(() {
        if (widget.controller.rideProgress.value != _rideController.value) {
          widget.controller.rideProgress.value = _rideController.value;
        }
        _followRiderCameraTick();
      })
      ..addStatusListener((status) {
        if (status == AnimationStatus.completed) {
          widget.controller.onRideCompleted();
        }
      });

    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1800),
    )..repeat();

    _cameraController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 480),
    )..addListener(() {
        final anim = _cameraAnimation;
        if (anim != null) {
          _transformController.value = anim.value;
        }
      });

    _lastSpeed = widget.controller.simulationSpeed;
    widget.controller.addListener(_handleControllerChange);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _syncAnimations();
        _focusOnActiveRoute(animate: false);
      }
    });
  }

  @override
  void didUpdateWidget(covariant RoadMapCanvas oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_handleControllerChange);
      widget.controller.addListener(_handleControllerChange);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _syncAnimations();
          _focusOnActiveRoute(animate: false);
        }
      });
    }
  }

  void _handleControllerChange() {
    _syncAnimations();
  }

  void _syncAnimations() {
    final ctrl = widget.controller;

    if (ctrl.searchTriggerId != _lastSearchTriggerId) {
      _lastSearchTriggerId = ctrl.searchTriggerId;
      _rideController.stop(canceled: false);
      _rideController.value = 0.0;

      final stepsCount = ctrl.activeResult?.steps.length ?? 0;
      if (stepsCount > 0 && ctrl.phase == RidePhase.searchingPath) {
        final durationMs = (560 + stepsCount * 22).clamp(650, 1450);
        _searchController.duration = Duration(milliseconds: durationMs);
        _searchController.forward(from: 0.0);
      } else {
        _searchController.value = 0.0;
      }
    }

    if (ctrl.cameraFocusNonce != _lastCameraFocusNonce) {
      _lastCameraFocusNonce = ctrl.cameraFocusNonce;
      if (_viewportSize.width > 0 && _viewportSize.height > 0) {
        _focusOnActiveRoute(animate: _hasInitialFocus);
      }
    }

    if (ctrl.simulationSpeed != _lastSpeed) {
      _lastSpeed = ctrl.simulationSpeed;
      if (ctrl.phase == RidePhase.riding) {
        final progress = _rideController.value;
        _rideController.duration = _computeRideDuration();
        _rideController.forward(from: progress);
      }
    }

    if (ctrl.rideActionNonce != _lastRideActionNonce) {
      _lastRideActionNonce = ctrl.rideActionNonce;

      if (ctrl.phase == RidePhase.riding) {
        if (_searchController.isAnimating) {
          _searchController.stop(canceled: false);
          _searchController.value = 1.0;
        }
        _rideController.duration = _computeRideDuration();
        final startFrom = ctrl.rideProgress.value.clamp(0.0, 0.999);
        _rideController.forward(from: startFrom);
      } else if (ctrl.phase == RidePhase.paused) {
        _rideController.stop(canceled: false);
      } else if (ctrl.phase == RidePhase.idle) {
        _rideController.stop(canceled: false);
        _rideController.value = 0.0;
      }
    }
  }

  Duration _computeRideDuration() {
    final distKm = widget.controller.activeResult?.metrics.totalDistanceKm ?? 4.0;
    final baseMs = (3800 + distKm * 1200).round().clamp(4500, 14500);
    final scaledMs = (baseMs / widget.controller.simulationSpeed.multiplier)
        .round()
        .clamp(1200, 14500);
    return Duration(milliseconds: scaledMs);
  }

  /// Menempatkan kamera ke sekitar rute/rider aktif sambil menyisakan ruang peta
  /// yang luas agar pengguna dapat langsung menggeser-geser ke seluruh penjuru kota.
  void _focusOnActiveRoute({required bool animate}) {
    if (_viewportSize.width <= 0 || _viewportSize.height <= 0) return;

    final ctrl = widget.controller;
    final worldSize = ctrl.map.worldSize;
    final res = ctrl.activeResult;

    double minX;
    double maxX;
    double minY;
    double maxY;

    if (res != null && res.found && res.polylinePoints.length >= 2) {
      minX = double.infinity;
      maxX = -double.infinity;
      minY = double.infinity;
      maxY = -double.infinity;
      for (final pt in res.polylinePoints) {
        if (pt.dx < minX) minX = pt.dx;
        if (pt.dx > maxX) maxX = pt.dx;
        if (pt.dy < minY) minY = pt.dy;
        if (pt.dy > maxY) maxY = pt.dy;
      }
    } else {
      final center = ctrl.riderOriginPosition;
      minX = center.dx - 320;
      maxX = center.dx + 320;
      minY = center.dy - 240;
      maxY = center.dy + 240;
    }

    const padding = 240.0;
    final boxW = math.max(360.0, (maxX - minX) + padding * 2);
    final boxH = math.max(280.0, (maxY - minY) + padding * 2);

    final fitScale = math.min(
      _viewportSize.width / boxW,
      _viewportSize.height / boxH,
    );
    // Jaga zoom default di rentang nyaman sehingga area kota di luar layar tetap luas & siap digeser.
    final targetScale = fitScale.clamp(
      widget.isCompact ? 0.52 : 0.65,
      widget.isCompact ? 0.86 : 1.02,
    );

    final focusCenter = Offset((minX + maxX) / 2, (minY + maxY) / 2);
    final targetMatrix = _matrixCenteredAt(
      worldPoint: focusCenter,
      scale: targetScale,
      worldSize: worldSize,
    );

    _hasInitialFocus = true;
    _animateCameraTo(targetMatrix, animate: animate);
  }

  /// Menampilkan keseluruhan wilayah peta vektor kota (2800 x 1900).
  void _fitWholeCity() {
    if (_viewportSize.width <= 0 || _viewportSize.height <= 0) return;
    final worldSize = widget.controller.map.worldSize;
    final scale = math
        .min(
          _viewportSize.width / worldSize.width,
          _viewportSize.height / worldSize.height,
        )
        .clamp(0.34, 1.2);
    final matrix = _matrixCenteredAt(
      worldPoint: Offset(worldSize.width / 2, worldSize.height / 2),
      scale: scale,
      worldSize: worldSize,
    );
    _animateCameraTo(matrix, animate: true);
  }

  Offset? _sampleActiveRiderPosition(double progress) {
    final res = widget.controller.activeResult;
    if (res == null || !res.found || res.nodePath.isEmpty) return null;
    if (!identical(_cachedFollowResult, res)) {
      _cachedFollowResult = res;
      final path = ui.Path();
      final map = widget.controller.map;
      final origin = map.nodeById(res.nodePath.first);
      if (origin == null) {
        _cachedFollowMetric = null;
        return null;
      }
      path.moveTo(origin.position.dx, origin.position.dy);
      for (int i = 0; i < res.edgePath.length && i + 1 < res.nodePath.length; i++) {
        final edge = map.edgeById(res.edgePath[i]);
        final toNode = map.nodeById(res.nodePath[i + 1]);
        if (edge == null || toNode == null) continue;
        if (edge.controlPoint != null) {
          path.quadraticBezierTo(
            edge.controlPoint!.dx,
            edge.controlPoint!.dy,
            toNode.position.dx,
            toNode.position.dy,
          );
        } else {
          path.lineTo(toNode.position.dx, toNode.position.dy);
        }
      }
      final metrics = path.computeMetrics().toList();
      _cachedFollowMetric = metrics.isNotEmpty ? metrics.first : null;
    }
    final metric = _cachedFollowMetric;
    if (metric == null || metric.length <= 0) return null;
    final tangent = metric.getTangentForOffset(
      metric.length * progress.clamp(0.0, 1.0),
    );
    return tangent?.position;
  }

  void _followRiderCameraTick() {
    final ctrl = widget.controller;
    if (!ctrl.isFollowingRider ||
        ctrl.phase != RidePhase.riding ||
        _viewportSize.width <= 0 ||
        _viewportSize.height <= 0 ||
        _cameraController.isAnimating) {
      return;
    }
    final pos = _sampleActiveRiderPosition(_rideController.value);
    if (pos == null) return;

    final current = _transformController.value;
    final currentScale = current.getMaxScaleOnAxis().clamp(0.34, 2.50);
    final desiredMinScale = widget.isCompact ? 0.72 : 0.78;
    final nextScale = currentScale < desiredMinScale
        ? currentScale + (desiredMinScale - currentScale) * 0.08
        : currentScale;

    final target = _matrixCenteredAt(
      worldPoint: pos,
      scale: nextScale,
      worldSize: ctrl.map.worldSize,
    );

    final blended = Matrix4Tween(begin: current, end: target).lerp(0.14);
    _transformController.value = blended;
  }

  Matrix4 _matrixCenteredAt({
    required Offset worldPoint,
    required double scale,
    required Size worldSize,
  }) {
    final tx = _viewportSize.width / 2 - worldPoint.dx * scale;
    final ty = _viewportSize.height / 2 - worldPoint.dy * scale;
    return Matrix4.identity()
      ..translateByDouble(tx, ty, 0.0, 1.0)
      ..scaleByDouble(scale, scale, 1.0, 1.0);
  }

  void _animateCameraTo(Matrix4 target, {required bool animate}) {
    if (!animate) {
      _cameraController.stop();
      _transformController.value = target;
      return;
    }
    _cameraAnimation = Matrix4Tween(
      begin: _transformController.value.clone(),
      end: target,
    ).animate(
      CurvedAnimation(parent: _cameraController, curve: Curves.easeOutCubic),
    );
    _cameraController.forward(from: 0.0);
  }

  void _zoomBy(double factor) {
    if (_viewportSize.width <= 0 || _viewportSize.height <= 0) return;
    final current = _transformController.value.clone();
    final currentScale = current.getMaxScaleOnAxis();
    final targetScale = (currentScale * factor).clamp(0.34, 2.50);
    final appliedFactor = targetScale / currentScale;
    if ((appliedFactor - 1.0).abs() < 0.01) return;

    final focal = Offset(_viewportSize.width / 2, _viewportSize.height / 2);
    final zoomMatrix = Matrix4.identity()
      ..translateByDouble(focal.dx, focal.dy, 0.0, 1.0)
      ..scaleByDouble(appliedFactor, appliedFactor, 1.0, 1.0)
      ..translateByDouble(-focal.dx, -focal.dy, 0.0, 1.0);

    _animateCameraTo(zoomMatrix * current, animate: true);
  }

  @override
  void dispose() {
    widget.controller.removeListener(_handleControllerChange);
    _searchController.dispose();
    _rideController.dispose();
    _pulseController.dispose();
    _cameraController.dispose();
    _transformController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final ctrl = widget.controller;

    return Container(
      decoration: BoxDecoration(
        color: palette.mapGround,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: palette.isDark ? 0.28 : 0.05),
            blurRadius: 22,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final nextViewport = Size(constraints.maxWidth, constraints.maxHeight);
          if (_viewportSize != nextViewport) {
            _viewportSize = nextViewport;
            if (!_hasInitialFocus &&
                nextViewport.width > 0 &&
                nextViewport.height > 0) {
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (mounted && !_hasInitialFocus) {
                  _focusOnActiveRoute(animate: false);
                }
              });
            }
          }

          return Stack(
            children: [
              // Peta Vektor Luas (2800 x 1900) yang dapat digeser bebas & di-zoom.
              Positioned.fill(
                child: InteractiveViewer(
                  transformationController: _transformController,
                  constrained: false,
                  minScale: 0.34,
                  maxScale: 2.50,
                  boundaryMargin: const EdgeInsets.all(280),
                  onInteractionStart: (_) => ctrl.setFollowingRider(false),
                  child: MouseRegion(
                    cursor: SystemMouseCursors.grab,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTapUp: (details) =>
                          ctrl.handleMapTap(details.localPosition),
                      child: AnimatedBuilder(
                        animation: ctrl,
                        builder: (context, _) {
                          return SizedBox.fromSize(
                            size: ctrl.map.worldSize,
                            child: Stack(
                              fit: StackFit.expand,
                              children: [
                                RepaintBoundary(
                                  child: CustomPaint(
                                    size: ctrl.map.worldSize,
                                    isComplex: true,
                                    willChange: false,
                                    painter: StaticRoadMapPainter(
                                      palette: palette,
                                      map: ctrl.map,
                                      waypoints: ctrl.waypoints,
                                      selectedWaypointId:
                                          ctrl.selectedWaypoint?.id,
                                      customWaypoint: ctrl.customWaypoint,
                                    ),
                                  ),
                                ),
                                CustomPaint(
                                  size: ctrl.map.worldSize,
                                  willChange: true,
                                  painter: RoadMapPainter(
                                    palette: palette,
                                    map: ctrl.map,
                                    cache: _renderCache,
                                    riderOriginNodeId: ctrl.riderOriginNodeId,
                                    selectedWaypoint: ctrl.selectedWaypoint,
                                    activeResult: ctrl.activeResult,
                                    phase: ctrl.phase,
                                    showSearchOverlay: ctrl.showSearchOverlay,
                                    searchProgress: ctrl.searchProgress,
                                    rideProgress: ctrl.rideProgress,
                                    pulseAnimation: _pulseController,
                                    repaint: Listenable.merge([
                                      ctrl,
                                      ctrl.searchProgress,
                                      ctrl.rideProgress,
                                      _pulseController,
                                    ]),
                                  ),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                ),
              ),

              // HUD Navigasi Turn-by-Turn ala Google Maps atau Pill Interaksi (Kiri Atas)
              Positioned(
                top: 12 + widget.topOverlayInset,
                left: 12,
                right: widget.isCompact ? 196 : 268,
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: AnimatedBuilder(
                    animation: Listenable.merge([ctrl, ctrl.rideProgress]),
                    builder: (context, _) {
                      final isBlocked =
                          ctrl.activeResult != null && !ctrl.activeResult!.found;
                      final turnInst = ctrl.currentTurnInstruction;
                      final showTurnHud = !isBlocked &&
                          !ctrl.isEditObstaclesMode &&
                          turnInst != null &&
                          (ctrl.phase == RidePhase.routeReady ||
                              ctrl.phase == RidePhase.riding ||
                              ctrl.phase == RidePhase.paused ||
                              ctrl.phase == RidePhase.arrived);

                      if (showTurnHud) {
                        return _TurnByTurnHudCard(
                          instruction: turnInst,
                          nextInstruction: ctrl.nextTurnInstruction,
                          distanceKm: ctrl.distanceToNextTurnKm,
                          isRiding: ctrl.phase == RidePhase.riding,
                          isArrived: ctrl.phase == RidePhase.arrived,
                          isCompact: widget.isCompact,
                        );
                      }

                      final icon = isBlocked
                          ? Icons.warning_amber_rounded
                          : ctrl.isEditObstaclesMode
                          ? Icons.construction_rounded
                          : Icons.open_with_rounded;
                      final accent = isBlocked
                          ? palette.statusDanger
                          : ctrl.isEditObstaclesMode
                          ? palette.statusWarning
                          : palette.brandPrimary;
                      final label = isBlocked
                          ? 'Jalur terputus! Ketuk ruas jalan merah untuk membuka rute.'
                          : ctrl.isEditObstaclesMode
                          ? 'Mode Hambatan: Ketuk garis jalan untuk ubah Macet / Tutup'
                          : widget.isCompact
                          ? 'Geser peta & ketuk titik tujuan'
                          : 'Geser peta bebas · Ketuk waypoint atau persimpangan untuk rute A*';

                      return GlassSurface(
                        borderRadius: 12,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 7,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 22,
                              height: 22,
                              decoration: BoxDecoration(
                                color: accent.withValues(alpha: 0.14),
                                borderRadius: BorderRadius.circular(7),
                              ),
                              child: Icon(icon, size: 14, color: accent),
                            ),
                            const SizedBox(width: 8),
                            Flexible(
                              child: Text(
                                label,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w600,
                                  color: palette.textPrimary,
                                ),
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
              ),

              // Klaster Kontrol Peta Kanan Atas
              Positioned(
                top: 12 + widget.topOverlayInset,
                right: 12,
                child: AnimatedBuilder(
                  animation: ctrl,
                  builder: (context, _) {
                    return GlassSurface(
                      borderRadius: 12,
                      padding: const EdgeInsets.all(4),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _MapIconButton(
                            tooltip: ctrl.showSearchOverlay
                                ? 'Sembunyikan Cabang A*'
                                : 'Tampilkan Cabang A*',
                            icon: Icons.alt_route_rounded,
                            isActive: ctrl.showSearchOverlay,
                            onPressed: ctrl.toggleSearchOverlay,
                          ),
                          const SizedBox(width: 2),
                          _MapIconButton(
                            tooltip: ctrl.isEditObstaclesMode
                                ? 'Matikan Mode Edit Hambatan'
                                : 'Edit Hambatan Ruas Jalan',
                            icon: Icons.traffic_rounded,
                            isActive: ctrl.isEditObstaclesMode,
                            activeColor: palette.statusWarning,
                            onPressed: ctrl.toggleEditObstaclesMode,
                          ),
                          const SizedBox(width: 2),
                          _MapIconButton(
                            tooltip: 'Perbesar Peta',
                            icon: Icons.add_rounded,
                            onPressed: () => _zoomBy(1.25),
                          ),
                          _MapIconButton(
                            tooltip: 'Perkecil Peta',
                            icon: Icons.remove_rounded,
                            onPressed: () => _zoomBy(0.8),
                          ),
                          _MapIconButton(
                            tooltip: 'Fokus Rute Aktif',
                            icon: Icons.my_location_rounded,
                            onPressed: () => _focusOnActiveRoute(animate: true),
                          ),
                          _MapIconButton(
                            tooltip: 'Lihat Seluruh Kota',
                            icon: Icons.zoom_out_map_rounded,
                            onPressed: _fitWholeCity,
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),

              // Legenda Peta Kiri Bawah
              Positioned(
                bottom: 12,
                left: 12,
                child: GlassSurface(
                  borderRadius: 12,
                  padding: EdgeInsets.symmetric(
                    horizontal: widget.isCompact ? 8 : 11,
                    vertical: 6,
                  ),
                  child: Wrap(
                    spacing: widget.isCompact ? 8 : 12,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      _LegendItem(
                        color: palette.routeRemaining,
                        label: 'Rute A*',
                      ),
                      _LegendItem(
                        color: palette.routeTraveled,
                        label: 'Ditempuh',
                      ),
                      _LegendItem(
                        color: palette.astarOpenEdge,
                        label: 'Cabang Dicek',
                      ),
                      if (!widget.isCompact) ...[
                        _LegendItem(
                          color: palette.mapCongestionMedium,
                          label: 'Sedang',
                        ),
                        _LegendItem(
                          color: palette.mapCongestionHigh,
                          label: 'Macet / Tutup',
                        ),
                      ],
                    ],
                  ),
                ),
              ),

              // Tombol melayang Pusatkan Rider saat pengguna menggeser peta manual ketika riding
              Positioned(
                bottom: 52,
                left: 12,
                child: AnimatedBuilder(
                  animation: ctrl,
                  builder: (context, _) {
                    final showRecenter =
                        ctrl.phase == RidePhase.riding && !ctrl.isFollowingRider;
                    return AnimatedSwitcher(
                      duration: const Duration(milliseconds: 220),
                      transitionBuilder: (child, anim) => FadeTransition(
                        opacity: anim,
                        child: ScaleTransition(
                          scale: Tween(begin: 0.9, end: 1.0).animate(anim),
                          child: child,
                        ),
                      ),
                      child: showRecenter
                          ? GlowActionButton(
                              key: const ValueKey('recenter-rider-btn'),
                              label: 'Pusatkan Rider',
                              icon: Icons.gps_fixed_rounded,
                              backgroundColor: palette.brandPrimary,
                              foregroundColor: Colors.white,
                              glowColor: palette.brandPrimary,
                              borderRadius: const BorderRadius.all(
                                Radius.circular(999),
                              ),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 8,
                              ),
                              iconSize: 15,
                              onPressed: ctrl.recenterOnRider,
                            )
                          : const SizedBox.shrink(),
                    );
                  },
                ),
              ),

              // Kartu Ringkasan Rute Melayang (Desktop & Tablet)
              if (!widget.isCompact)
                Positioned(
                  bottom: 12,
                  right: 12,
                  child: AnimatedBuilder(
                    animation: ctrl,
                    builder: (context, _) {
                      final res = ctrl.activeResult;
                      final wp = ctrl.selectedWaypoint;
                      if (res == null || wp == null || !res.found) {
                        return const SizedBox.shrink();
                      }
                      return _FloatingRouteAgentCard(
                        controller: ctrl,
                        waypoint: wp,
                      );
                    },
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _TurnByTurnHudCard extends StatelessWidget {
  const _TurnByTurnHudCard({
    required this.instruction,
    required this.nextInstruction,
    required this.distanceKm,
    required this.isRiding,
    required this.isArrived,
    required this.isCompact,
  });

  final TurnInstruction instruction;
  final TurnInstruction? nextInstruction;
  final double distanceKm;
  final bool isRiding;
  final bool isArrived;
  final bool isCompact;

  IconData _iconForDirection(TurnDirection dir) {
    switch (dir) {
      case TurnDirection.straight:
        return Icons.straight_rounded;
      case TurnDirection.slightRight:
        return Icons.turn_slight_right_rounded;
      case TurnDirection.right:
        return Icons.turn_right_rounded;
      case TurnDirection.slightLeft:
        return Icons.turn_slight_left_rounded;
      case TurnDirection.left:
        return Icons.turn_left_rounded;
      case TurnDirection.arrive:
        return Icons.flag_circle_rounded;
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final hudColor = isArrived
        ? palette.statusSuccess
        : isRiding
        ? const Color(0xFF0F766E)
        : (palette.isDark ? const Color(0xFF1E293B) : const Color(0xFF0F172A));

    final distLabel = distanceKm < 1.0
        ? '${math.max(20, (distanceKm * 1000).round())} m'
        : '${distanceKm.toStringAsFixed(1)} km';

    return AnimatedContainer(
      duration: const Duration(milliseconds: 240),
      curve: Curves.easeOutCubic,
      padding: EdgeInsets.symmetric(
        horizontal: isCompact ? 10 : 12,
        vertical: isCompact ? 8 : 9,
      ),
      decoration: BoxDecoration(
        color: hudColor.withValues(alpha: 0.94),
        borderRadius: BorderRadius.circular(14),
        boxShadow: [
          BoxShadow(
            color: hudColor.withValues(alpha: 0.34),
            blurRadius: 18,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: isCompact ? 30 : 34,
            height: isCompact ? 30 : 34,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.18),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(
              _iconForDirection(instruction.direction),
              size: isCompact ? 18 : 20,
              color: Colors.white,
            ),
          ),
          const SizedBox(width: 9),
          Flexible(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (!isArrived) ...[
                      Text(
                        distLabel,
                        style: const TextStyle(
                          color: Color(0xFFA7F3D0),
                          fontSize: 11.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(width: 6),
                    ],
                    Flexible(
                      child: Text(
                        instruction.instructionTitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 12.2,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
                if (!isCompact && nextInstruction != null && !isArrived) ...[
                  const SizedBox(height: 2),
                  Text(
                    'Berikutnya: ${nextInstruction!.instructionTitle}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.74),
                      fontSize: 10.2,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _MapIconButton extends StatefulWidget {
  const _MapIconButton({
    required this.tooltip,
    required this.icon,
    required this.onPressed,
    this.isActive = false,
    this.activeColor,
  });

  final String tooltip;
  final IconData icon;
  final VoidCallback onPressed;
  final bool isActive;
  final Color? activeColor;

  @override
  State<_MapIconButton> createState() => _MapIconButtonState();
}

class _MapIconButtonState extends State<_MapIconButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final tint = widget.isActive
        ? (widget.activeColor ?? palette.brandPrimary)
        : (_hovered ? palette.brandPrimary : palette.textSecondary);

    return Tooltip(
      message: widget.tooltip,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: InkWell(
          onTap: widget.onPressed,
          borderRadius: BorderRadius.circular(8),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            width: 30,
            height: 30,
            decoration: BoxDecoration(
              color: widget.isActive
                  ? tint.withValues(alpha: 0.16)
                  : (_hovered
                        ? palette.brandPrimary.withValues(alpha: 0.10)
                        : Colors.transparent),
              borderRadius: BorderRadius.circular(8),
              boxShadow: _hovered
                  ? [
                      BoxShadow(
                        color: tint.withValues(alpha: 0.28),
                        blurRadius: 10,
                      ),
                    ]
                  : const [],
            ),
            child: Icon(widget.icon, size: 17, color: tint),
          ),
        ),
      ),
    );
  }
}

class _LegendItem extends StatelessWidget {
  const _LegendItem({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 12,
          height: 4,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(3),
          ),
        ),
        const SizedBox(width: 5),
        Text(
          label,
          style: TextStyle(
            fontSize: 10.5,
            fontWeight: FontWeight.w600,
            color: palette.textSecondary,
          ),
        ),
      ],
    );
  }
}

class _FloatingRouteAgentCard extends StatelessWidget {
  const _FloatingRouteAgentCard({
    required this.controller,
    required this.waypoint,
  });

  final NavigationController controller;
  final Waypoint waypoint;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final res = controller.activeResult!;
    final directKm = controller.straightLineDistanceKm(waypoint);
    final etaMinutes = math.max(1, res.metrics.estimatedMinutes.round());

    return GlassSurface(
      borderRadius: 14,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: SizedBox(
        width: 230,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  Icons.auto_awesome_rounded,
                  size: 13,
                  color: palette.brandPrimary,
                ),
                const SizedBox(width: 5),
                Expanded(
                  child: Text(
                    'MESIN A* · JALUR GARIS',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.4,
                      color: palette.brandPrimary,
                    ),
                  ),
                ),
                Text(
                  '~$etaMinutes mnt',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: palette.textPrimary,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              waypoint.name,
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
              'Jalur ${res.metrics.totalDistanceKm.toStringAsFixed(2)} km · Garis lurus ${directKm.toStringAsFixed(2)} km',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11,
                color: palette.textSecondary,
              ),
            ),
            if (res.hasAlternative &&
                res.alternativeEstimatedMinutes != null &&
                res.alternativeDistanceKm != null) ...[
              const SizedBox(height: 5),
              Row(
                children: [
                  Container(
                    width: 8,
                    height: 3,
                    decoration: BoxDecoration(
                      color: palette.routeAlternative,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'Alternatif +${math.max(1, (res.alternativeEstimatedMinutes! - res.metrics.estimatedMinutes).round())} mnt (${res.alternativeDistanceKm!.toStringAsFixed(1)} km)',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 10.2,
                        fontWeight: FontWeight.w600,
                        color: palette.textMuted,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}
