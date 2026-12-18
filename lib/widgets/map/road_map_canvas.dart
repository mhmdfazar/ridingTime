import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import '../../controllers/navigation_controller.dart';
import '../../core/theme/app_theme.dart';
import '../../models/astar_result.dart';
import '../../models/ride_state.dart';
import '../../models/road_network.dart';
import '../common/top_toast.dart';
import '../dashboard/astar_explanation_sheet.dart';

/// TileProvider ringan khusus lingkungan pengujian widget agar `flutter test`
/// tidak gagal saat mencoba mengunduh gambar ubin jaringan asli.
class _TestTransparentTileProvider extends TileProvider {
  _TestTransparentTileProvider();

  static final Uint8List _transparentPng = Uint8List.fromList(<int>[
    0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00, 0x00, 0x00, 0x0D,
    0x49, 0x48, 0x44, 0x52, 0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
    0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4, 0x89, 0x00, 0x00, 0x00,
    0x0A, 0x49, 0x44, 0x41, 0x54, 0x78, 0x9C, 0x63, 0x00, 0x01, 0x00, 0x00,
    0x05, 0x00, 0x01, 0x0D, 0x0A, 0x2D, 0xB4, 0x00, 0x00, 0x00, 0x00, 0x49,
    0x45, 0x4E, 0x44, 0xAE, 0x42, 0x60, 0x82,
  ]);

  @override
  ImageProvider getImage(TileCoordinates coordinates, TileLayer options) {
    return MemoryImage(_transparentPng);
  }
}

/// Peta asli detail berbasis [FlutterMap] khusus wilayah **Kota Serang & Kabupaten Serang**
/// (gratis tanpa API Key, tanpa watermark), mendukung OSRM real-road geometry,
/// kurva Catmull-Rom Spline halus, serta marker motor top-down versi asli ridingTime.
class RoadMapCanvas extends StatefulWidget {
  const RoadMapCanvas({
    super.key,
    required this.controller,
    this.isCompact = false,
    this.fullBleed = false,
    this.topOverlayInset = 0.0,
    this.bottomOverlayInset = 0.0,
  });

  final NavigationController controller;
  final bool isCompact;
  final bool fullBleed;
  final double topOverlayInset;
  final double bottomOverlayInset;

  @override
  State<RoadMapCanvas> createState() => _RoadMapCanvasState();
}

class _RoadMapCanvasState extends State<RoadMapCanvas>
    with TickerProviderStateMixin {
  /// OpenStreetMap Standard (100% gratis, tanpa API Key, tanpa watermark):
  /// digunakan pada Light Mode maupun Dark Mode (dengan matriks gelap berpresisi
  /// agar nama jalan tetap putih tajam tanpa pernah muncul watermark API KEY REQUIRED).
  static const String _osmTileUrl =
      'https://tile.openstreetmap.org/{z}/{x}/{y}.png';

  /// Matriks warna Dark Cartography (invert luminansi + rotasi hue 180° + sentuhan navy)
  /// sehingga daratan menjadi midnight navy (#151921), sungai/laut tetap biru tua,
  /// taman tetap hijau gelap, dan label nama jalan OSM menjadi putih bersih tajam.
  static const List<double> _darkOsmTileMatrix = <double>[
    0.517, -1.287, -0.130, 0.0, 234.0,
    -0.383, -0.387, -0.130, 0.0, 240.0,
    -0.383, -1.287, 0.770, 0.0, 254.0,
    0.0, 0.0, 0.0, 1.0, 0.0,
  ];

  static const String _userAgentPackage = 'com.ridingtime.riding_time';

  static final LatLngBounds _cameraBounds = LatLngBounds(
    SerangGeoBounds.cameraSouthWest,
    SerangGeoBounds.cameraNorthEast,
  );

  late final MapController _mapController;
  late final AnimationController _searchController;
  late final AnimationController _rideController;
  late final AnimationController _pulseController;
  late final AnimationController _cameraController;
  late final TileProvider _tileProvider;

  LatLng _camFromCenter = SerangGeoBounds.center;
  LatLng _camToCenter = SerangGeoBounds.center;
  double _camFromZoom = SerangGeoBounds.initialZoom;
  double _camToZoom = SerangGeoBounds.initialZoom;
  double _mapRotationDeg = 0.0;

  bool _mapReady = false;
  int _lastSearchTriggerId = -1;
  int _lastRideActionNonce = -1;
  int _lastCameraFocusNonce = -1;
  SimulationSpeed _lastSpeed = SimulationSpeed.x1;

  List<LatLng>? _cachedPolyPoints;
  List<double> _cachedCumulativeKm = const [];
  double _cachedTotalPolyKm = 0.0;

  @override
  void initState() {
    super.initState();
    _mapController = MapController();
    final isWidgetTest = WidgetsBinding.instance.runtimeType
        .toString()
        .contains('Test');
    _tileProvider = isWidgetTest
        ? _TestTransparentTileProvider()
        : NetworkTileProvider();

    _searchController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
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
          final destName = widget.controller.selectedWaypoint?.name;
          widget.controller.onRideCompleted();
          if (mounted && destName != null && destName.isNotEmpty) {
            TopToast.show(
              context,
              message: 'Tiba di $destName · Riwayat berhasil tersimpan.',
              type: TopToastType.success,
            );
          }
        }
      });

    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1800),
    )..repeat();

    _cameraController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 440),
    )..addListener(_onCameraAnimationTick);

    _lastSpeed = widget.controller.simulationSpeed;
    widget.controller.addListener(_handleControllerChange);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _syncAnimations();
      }
    });
  }

  void _onCameraAnimationTick() {
    if (!_mapReady) return;
    final t = Curves.easeOutCubic.transform(_cameraController.value);
    final nextCenter = lerpLatLng(_camFromCenter, _camToCenter, t);
    final nextZoom = (_camFromZoom + (_camToZoom - _camFromZoom) * t).clamp(
      SerangGeoBounds.minZoom,
      SerangGeoBounds.maxZoom,
    );
    _mapController.move(nextCenter, nextZoom);
  }

  void _animateCameraTo(
    LatLng targetCenter,
    double targetZoom, {
    bool animate = true,
  }) {
    if (!_mapReady) return;
    final clampedZoom = targetZoom.clamp(
      SerangGeoBounds.minZoom,
      SerangGeoBounds.maxZoom,
    );
    final clampedCenter = LatLng(
      targetCenter.latitude.clamp(
        SerangGeoBounds.cameraSouthWest.latitude + 0.02,
        SerangGeoBounds.cameraNorthEast.latitude - 0.02,
      ),
      targetCenter.longitude.clamp(
        SerangGeoBounds.cameraSouthWest.longitude + 0.02,
        SerangGeoBounds.cameraNorthEast.longitude - 0.02,
      ),
    );
    if (!animate) {
      _cameraController.stop();
      _mapController.move(clampedCenter, clampedZoom);
      return;
    }
    _camFromCenter = _mapController.camera.center;
    _camFromZoom = _mapController.camera.zoom;
    _camToCenter = clampedCenter;
    _camToZoom = clampedZoom;
    _cameraController.duration = widget.controller.phase == RidePhase.arrived
        ? const Duration(milliseconds: 620)
        : const Duration(milliseconds: 440);
    _cameraController.forward(from: 0.0);
  }

  void _handleControllerChange() {
    if (!mounted) return;
    _syncAnimations();
  }

  void _syncAnimations() {
    final ctrl = widget.controller;

    if (ctrl.searchTriggerId != _lastSearchTriggerId) {
      _lastSearchTriggerId = ctrl.searchTriggerId;

      if (ctrl.phase == RidePhase.arrived) {
        // Pertahankan posisi tiba & bekas rute hijau penuh saat kembali ke halaman Peta.
        _searchController.stop();
        _searchController.value = 1.0;
        _rideController.stop();
        _rideController.value = 1.0;
      } else if (ctrl.phase == RidePhase.routeReady ||
          ctrl.phase == RidePhase.paused) {
        _searchController.stop();
        _searchController.value = 1.0;
        _rideController.stop();
        _rideController.value = ctrl.rideProgress.value.clamp(0.0, 1.0);
      } else if (ctrl.phase == RidePhase.riding) {
        _searchController.stop();
        _searchController.value = 1.0;
        _rideController.duration = _computeRideDuration();
        _rideController.forward(
          from: ctrl.rideProgress.value.clamp(0.0, 0.999),
        );
      } else {
        _rideController.stop();
        _rideController.value = 0.0;

        final res = ctrl.activeResult;
        if (res != null && res.found && ctrl.phase == RidePhase.searchingPath) {
          final stepCount = res.steps.length;
          final baseMs = (1800 + stepCount * 14).clamp(1800, 3800);
          final scaledMs = (baseMs * ctrl.searchSpeed.durationFactor)
              .round()
              .clamp(700, 4200);
          _searchController.duration = Duration(milliseconds: scaledMs);
          _searchController.forward(from: 0.0);
        } else {
          _searchController.stop();
          _searchController.value = 1.0;
        }
      }
    }

    if (ctrl.cameraFocusNonce != _lastCameraFocusNonce) {
      _lastCameraFocusNonce = ctrl.cameraFocusNonce;
      if (_mapReady) {
        _focusOnActiveRoute(animate: true);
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
    final distKm = widget.controller.activeResult?.metrics.totalDistanceKm ?? 6.0;
    final baseMs = (3600 + distKm * 450).round().clamp(4400, 14500);
    final scaledMs = (baseMs / widget.controller.simulationSpeed.multiplier)
        .round()
        .clamp(1200, 14500);
    return Duration(milliseconds: scaledMs);
  }

  void _focusOnActiveRoute({required bool animate}) {
    if (!_mapReady) return;
    final ctrl = widget.controller;
    final res = ctrl.activeResult;

    if (res != null &&
        (res.polylinePoints.length >= 2 ||
            res.walkingConnectorPoints.length >= 2)) {
      double minLat = double.infinity;
      double maxLat = -double.infinity;
      double minLng = double.infinity;
      double maxLng = -double.infinity;
      final allPts = <LatLng>[
        if (!res.isCompletelyOffRoad) ...res.polylinePoints,
        ...res.walkingConnectorPoints,
        ...res.originWalkingConnectorPoints,
        ctrl.riderOriginPosition,
        if (ctrl.selectedWaypoint != null) ctrl.selectedWaypoint!.position,
      ];
      for (final pt in allPts) {
        if (!_isValidLatLng(pt)) continue;
        if (pt.latitude < minLat) minLat = pt.latitude;
        if (pt.latitude > maxLat) maxLat = pt.latitude;
        if (pt.longitude < minLng) minLng = pt.longitude;
        if (pt.longitude > maxLng) maxLng = pt.longitude;
      }
      if (minLat.isFinite &&
          maxLat.isFinite &&
          minLng.isFinite &&
          maxLng.isFinite) {
        final bool isArrivedOverview = ctrl.phase == RidePhase.arrived;
        try {
          final cam = _mapController.camera;
          final vw = cam.nonRotatedSize.width;
          final vh = cam.nonRotatedSize.height;
          if (vw > 120 && vh > 160) {
            final latSpan = math.max(0.004, maxLat - minLat);
            final lngSpan = math.max(0.004, maxLng - minLng);
            final padLat = latSpan * (isArrivedOverview ? 0.16 : 0.10);
            final padLng = lngSpan * (isArrivedOverview ? 0.16 : 0.10);
            final routeBounds = LatLngBounds(
              LatLng(minLat - padLat, minLng - padLng),
              LatLng(maxLat + padLat, maxLng + padLng),
            );
            final rawTop = widget.topOverlayInset + (isArrivedOverview ? 58 : 42);
            final rawBottom = widget.isCompact
                ? math.max(widget.bottomOverlayInset + 135, 220.0)
                : 54.0;
            final maxVertPad = vh * 0.64;
            final vertSum = rawTop + rawBottom;
            final vertScale = vertSum > maxVertPad ? maxVertPad / vertSum : 1.0;
            final leftPad = math.min(34.0, vw * 0.14);
            final rightPad = math.min(widget.isCompact ? 56.0 : 68.0, vw * 0.22);

            final fitted = CameraFit.bounds(
              bounds: routeBounds,
              padding: EdgeInsets.fromLTRB(
                leftPad,
                rawTop * vertScale,
                rightPad,
                rawBottom * vertScale,
              ),
              minZoom: SerangGeoBounds.minZoom,
              maxZoom: isArrivedOverview ? 14.2 : 15.0,
            ).fit(cam);

            _animateCameraTo(fitted.center, fitted.zoom, animate: animate);
            return;
          }
        } catch (_) {
          // Fallback perhitungan zoom berbasis jarak jika viewport belum terukur penuh.
        }

        final center = LatLng((minLat + maxLat) / 2, (minLng + maxLng) / 2);
        final spanKm = math.max(
          1.2,
          haversineDistanceKm(LatLng(minLat, minLng), LatLng(maxLat, maxLng)),
        );
        final double targetZoom;
        if (spanKm < 3.5) {
          targetZoom = isArrivedOverview ? 13.8 : 14.3;
        } else if (spanKm < 7.0) {
          targetZoom = isArrivedOverview ? 12.9 : 13.4;
        } else if (spanKm < 11.5) {
          targetZoom = isArrivedOverview ? 12.1 : 12.6;
        } else if (spanKm < 18.0) {
          targetZoom = isArrivedOverview ? 11.4 : 11.9;
        } else if (spanKm < 26.0) {
          targetZoom = isArrivedOverview ? 10.7 : 11.2;
        } else if (spanKm < 65.0) {
          targetZoom = isArrivedOverview ? 9.6 : 10.0;
        } else if (spanKm < 160.0) {
          targetZoom = isArrivedOverview ? 8.5 : 8.9;
        } else if (spanKm < 380.0) {
          targetZoom = isArrivedOverview ? 7.5 : 7.8;
        } else {
          targetZoom = 6.7;
        }
        _animateCameraTo(center, targetZoom, animate: animate);
        return;
      }
    }

    _animateCameraTo(
      ctrl.riderOriginPosition,
      SerangGeoBounds.initialZoom,
      animate: animate,
    );
  }

  void _fitWholeJava() {
    _animateCameraTo(SerangGeoBounds.javaCenter, 6.8, animate: true);
  }

  void _zoomBy(double deltaZoom) {
    if (!_mapReady) return;
    final current = _mapController.camera;
    _animateCameraTo(
      current.center,
      (current.zoom + deltaZoom).clamp(
        SerangGeoBounds.minZoom,
        SerangGeoBounds.maxZoom,
      ),
      animate: true,
    );
  }

  void _rotateBy(double deltaDeg) {
    if (!_mapReady) return;
    final next = ((_mapController.camera.rotation + deltaDeg) % 360.0);
    _mapController.rotate(next);
    if (mounted) {
      setState(() => _mapRotationDeg = next);
    }
  }

  void _resetNorth() {
    if (!_mapReady) return;
    _mapController.rotate(0.0);
    if (mounted) {
      setState(() => _mapRotationDeg = 0.0);
    }
  }

  /// Menghitung posisi dan sudut rotasi (dalam radian terhadap sumbu +X untuk
  /// marker motor top-down) secara mulus mengikuti tiap titik kurva OSRM/Catmull-Rom.
  (LatLng position, double canvasRotationRad)? _sampleRiderState(
    AStarResult? res,
    double progress,
  ) {
    if (res == null || !res.found || res.polylinePoints.length < 2) {
      return null;
    }
    final pts = res.polylinePoints;
    if (!identical(_cachedPolyPoints, pts)) {
      _cachedPolyPoints = pts;
      final cum = <double>[0.0];
      double total = 0.0;
      for (int i = 0; i < pts.length - 1; i++) {
        total += haversineDistanceKm(pts[i], pts[i + 1]);
        cum.add(total);
      }
      _cachedCumulativeKm = cum;
      _cachedTotalPolyKm = math.max(0.001, total);
    }

    final targetDist = _cachedTotalPolyKm * progress.clamp(0.0, 1.0);
    int segIdx = 0;
    for (int i = 0; i < _cachedCumulativeKm.length - 1; i++) {
      if (targetDist <= _cachedCumulativeKm[i + 1] ||
          i == _cachedCumulativeKm.length - 2) {
        segIdx = i;
        break;
      }
    }

    final segStart = _cachedCumulativeKm[segIdx];
    final segEnd = _cachedCumulativeKm[segIdx + 1];
    final segLen = math.max(1e-6, segEnd - segStart);
    final localT = ((targetDist - segStart) / segLen).clamp(0.0, 1.0);

    final a = pts[segIdx];
    final b = pts[segIdx + 1];
    final pos = lerpLatLng(a, b, localT);

    // Gunakan lookahead singkat di sepanjang kurva agar sudut belok motor super halus.
    final prevIdx = math.max(0, segIdx - 1);
    final nextIdx = math.min(pts.length - 1, segIdx + 2);
    final bearingDeg = bearingDegrees(pts[prevIdx], pts[nextIdx]);
    // Motor top-down menghadap sumbu +X (Timur = 90° kompas), sehingga rotasi kanvas = bearing - 90°.
    final canvasRad = (bearingDeg - 90.0) * math.pi / 180.0;
    return (pos, canvasRad);
  }

  /// Memastikan koordinat tunggal valid di batas ketat Pulau Jawa (`-9.2..-5.5`, `104.8..115.0`)
  /// untuk mencegah error `LatLngBounds` / `NaN` pada [FlutterMap].
  static bool _isValidLatLng(LatLng p) {
    return SerangGeoBounds.isValidJavaCoord(p);
  }

  /// Cek cepat tanpa alokasi tambahan agar setiap polyline aman dari error
  /// `LatLngBounds` / red screen pada [FlutterMap].
  static bool _hasValidPolylineCoords(List<LatLng> pts) {
    return SerangGeoBounds.isValidJavaPolyline(pts);
  }

  /// Mengambil potongan kontinu `0.0 -> fraction` sepanjang sebuah polyline jalan nyata
  /// sehingga gelombang eksplorasi A* & rute optimal mengalir mulus 60fps di atas jalan OSM
  /// tanpa loncatan titik-titik kaku.
  List<LatLng> _slicePolylineByFraction(List<LatLng> pts, double fraction) {
    if (pts.length < 2) return pts;
    final f = fraction.clamp(0.0, 1.0);
    if (f <= 0.001) return const [];
    if (f >= 0.999) return pts;

    double total = 0.0;
    final segLens = <double>[];
    for (int i = 0; i < pts.length - 1; i++) {
      final d = haversineDistanceKm(pts[i], pts[i + 1]);
      segLens.add(d);
      total += d;
    }
    if (total <= 1e-7) return pts;

    final target = total * f;
    final out = <LatLng>[pts.first];
    double acc = 0.0;
    for (int i = 0; i < segLens.length; i++) {
      final seg = segLens[i];
      if (acc + seg <= target) {
        out.add(pts[i + 1]);
        acc += seg;
      } else {
        final localT = seg > 1e-7 ? ((target - acc) / seg).clamp(0.0, 1.0) : 0.0;
        out.add(lerpLatLng(pts[i], pts[i + 1], localT));
        break;
      }
    }
    return out;
  }

  List<LatLng> _traveledPoints(AStarResult res, double progress) {
    final pts = res.polylinePoints;
    if (pts.length < 2 || progress <= 0.001) return const [];
    if (progress >= 0.999) return pts;

    final state = _sampleRiderState(res, progress);
    if (state == null) return const [];
    final targetDist = _cachedTotalPolyKm * progress.clamp(0.0, 1.0);
    final out = <LatLng>[pts.first];
    for (int i = 1; i < pts.length; i++) {
      if (_cachedCumulativeKm[i] < targetDist) {
        out.add(pts[i]);
      } else {
        break;
      }
    }
    out.add(state.$1);
    return out;
  }

  void _followRiderCameraTick() {
    final ctrl = widget.controller;
    if (!_mapReady ||
        !ctrl.isFollowingRider ||
        ctrl.phase != RidePhase.riding ||
        _cameraController.isAnimating) {
      return;
    }
    final state = _sampleRiderState(ctrl.activeResult, _rideController.value);
    if (state == null) return;
    final curr = _mapController.camera;
    final blended = lerpLatLng(curr.center, state.$1, 0.14);
    final nextZoom = curr.zoom < 13.8
        ? curr.zoom + (13.8 - curr.zoom) * 0.06
        : curr.zoom;
    _mapController.move(blended, nextZoom);
  }

  @override
  void dispose() {
    widget.controller.removeListener(_handleControllerChange);
    _searchController.dispose();
    _rideController.dispose();
    _pulseController.dispose();
    _cameraController.dispose();
    _mapController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final palette = context.palette;
    final ctrl = widget.controller;

    return Container(
      decoration: BoxDecoration(
        color: theme.scaffoldBackgroundColor,
        borderRadius: widget.fullBleed
            ? BorderRadius.zero
            : BorderRadius.circular(22),
        boxShadow: widget.fullBleed
            ? const []
            : [
                BoxShadow(
                  color: Colors.black.withValues(
                    alpha: palette.isDark ? 0.30 : 0.06,
                  ),
                  blurRadius: 22,
                  offset: const Offset(0, 8),
                ),
              ],
      ),
      clipBehavior: Clip.antiAlias,
      child: AnimatedBuilder(
        animation: Listenable.merge([
          ctrl,
          ctrl.searchProgress,
          ctrl.rideProgress,
          _pulseController,
        ]),
        builder: (context, _) {
          final isDark = palette.isDark;
          final isDarkTiles = ctrl.isDarkMode;
          final map = ctrl.map;
          final res = ctrl.activeResult;
          final phase = ctrl.phase;
          final searchProg = ctrl.searchProgress.value;
          final rideProg = ctrl.rideProgress.value;

          // 1. Lapisan graf jalan tampil ketika pengguna menyalakan Mode Edit Hambatan,
          //    Mode 1 Arah, Mode Jalan Tikus (khusus motor), atau menambahkan blokade.
          final oneWayColor = isDark
              ? const Color(0xFFA78BFA)
              : const Color(0xFF7C3AED);
          final jalanTikusColor = isDark
              ? const Color(0xFFFB923C)
              : const Color(0xFFEA580C);
          final baseRoadPolylines = <Polyline>[];
          final obstacleHighlightPolylines = <Polyline>[];
          final oneWayMarkers = <Marker>[];
          final jalanTikusMarkers = <Marker>[];
          final blockedMarkers = <Marker>[];
          final optimalEdgeSet = (res != null && res.found)
              ? res.edgePath.toSet()
              : const <String>{};

          for (final edge in map.edges) {
            final hasObstacle = edge.traffic != RoadTraffic.lancar;
            final hasOneWay = edge.isOneWay;
            final showJalanTikus = edge.isJalanTikus && ctrl.isJalanTikusMode;
            if (!hasObstacle &&
                !hasOneWay &&
                !showJalanTikus &&
                !ctrl.isEditObstaclesMode) {
              continue;
            }
            if (edge.isJalanTikus && !ctrl.isJalanTikusMode) continue;

            final pts = edge.geometry;
            if (pts.length < 2) continue;

            if (showJalanTikus) {
              final usedInOptimal = optimalEdgeSet.contains(edge.id);
              baseRoadPolylines.add(
                Polyline(
                  points: pts,
                  strokeWidth: usedInOptimal ? 5.2 : 3.2,
                  strokeCap: StrokeCap.round,
                  strokeJoin: StrokeJoin.round,
                  color: jalanTikusColor.withValues(
                    alpha: usedInOptimal ? 0.94 : 0.62,
                  ),
                  pattern: StrokePattern.dashed(segments: const [7, 5]),
                ),
              );
              if (usedInOptimal) {
                jalanTikusMarkers.add(
                  Marker(
                    point: edge.midpoint,
                    width: 146,
                    height: 24,
                    alignment: Alignment.center,
                    child: IgnorePointer(
                      child: Center(
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 2.5,
                          ),
                          decoration: BoxDecoration(
                            color: jalanTikusColor,
                            borderRadius: BorderRadius.circular(
                              RidingRadius.pill,
                            ),
                            border: Border.all(
                              color: colorScheme.surface,
                              width: 1.2,
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: jalanTikusColor.withValues(alpha: 0.35),
                                blurRadius: 6,
                              ),
                            ],
                          ),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.two_wheeler_rounded,
                                size: 11,
                                color: Colors.white,
                              ),
                              SizedBox(width: 4),
                              Text(
                                'Jalur Motor / Jalan Tikus',
                                style: TextStyle(
                                  fontSize: 8.8,
                                  fontWeight: FontWeight.w800,
                                  color: Colors.white,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              }
            }

            if (hasOneWay) {
              obstacleHighlightPolylines.add(
                Polyline(
                  points: edge.directedGeometry,
                  strokeWidth: hasObstacle ? 6.2 : 4.2,
                  strokeCap: StrokeCap.round,
                  strokeJoin: StrokeJoin.round,
                  color: oneWayColor.withValues(
                    alpha: hasObstacle ? 0.50 : (isDark ? 0.88 : 0.82),
                  ),
                ),
              );
              if (edge.distanceKm >= 0.045) {
                final mid = edge.midpoint;
                final arrowAngleRad =
                    edge.oneWayBearingDegrees * math.pi / 180.0;
                oneWayMarkers.add(
                  Marker(
                    point: mid,
                    width: 22,
                    height: 22,
                    alignment: Alignment.center,
                    child: GestureDetector(
                      onTap: ctrl.isEditObstaclesMode
                          ? () => ctrl.editEdgeObstacleById(edge.id)
                          : null,
                      child: Container(
                        decoration: BoxDecoration(
                          color: oneWayColor,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: colorScheme.surface,
                            width: 1.4,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: oneWayColor.withValues(alpha: 0.35),
                              blurRadius: 4,
                            ),
                          ],
                        ),
                        child: Transform.rotate(
                          angle: arrowAngleRad,
                          child: const Icon(
                            Icons.navigation_rounded,
                            size: 10.5,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              }
            }

            if (edge.traffic == RoadTraffic.blocked) {
              obstacleHighlightPolylines.add(
                Polyline(
                  points: pts,
                  strokeWidth: 4.8,
                  strokeCap: StrokeCap.round,
                  strokeJoin: StrokeJoin.round,
                  color: colorScheme.error.withValues(alpha: 0.95),
                  pattern: StrokePattern.dashed(segments: const [8, 6]),
                ),
              );
              final mid = edge.midpoint;
              blockedMarkers.add(
                Marker(
                  point: mid,
                  width: 26,
                  height: 26,
                  child: GestureDetector(
                    onTap: () => ctrl.editEdgeObstacleById(
                      edge.id,
                      forceTool: ObstacleEditTool.block,
                    ),
                    child: Container(
                      decoration: BoxDecoration(
                        color: colorScheme.error,
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: colorScheme.surface,
                          width: 1.6,
                        ),
                      ),
                      child: const Icon(
                        Icons.block_rounded,
                        size: 13,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
              );
            } else if (edge.traffic == RoadTraffic.padat) {
              obstacleHighlightPolylines.add(
                Polyline(
                  points: pts,
                  strokeWidth: 4.6,
                  strokeCap: StrokeCap.round,
                  strokeJoin: StrokeJoin.round,
                  color: palette.mapCongestionHigh.withValues(alpha: 0.90),
                ),
              );
            } else if (edge.traffic == RoadTraffic.sedang) {
              obstacleHighlightPolylines.add(
                Polyline(
                  points: pts,
                  strokeWidth: 4.0,
                  strokeCap: StrokeCap.round,
                  strokeJoin: StrokeJoin.round,
                  color: palette.mapCongestionMedium.withValues(alpha: 0.84),
                ),
              );
            } else if (ctrl.isEditObstaclesMode && !hasOneWay) {
              baseRoadPolylines.add(
                Polyline(
                  points: pts,
                  strokeWidth: 2.6,
                  strokeCap: StrokeCap.round,
                  strokeJoin: StrokeJoin.round,
                  color: colorScheme.primary.withValues(alpha: 0.34),
                ),
              );
            }
          }

          // 2. Lapisan pengecekan cabang A* ("Dicek") REALTIME mengalir halus di sepanjang
          //    jalan raya nyata OSM (TANPA titik-titik lingkaran & TANPA garis lurus).
          final exploredPolylines = <Polyline>[];
          if (ctrl.showSearchOverlay && res != null && res.steps.isNotEmpty) {
            final isSearching = phase == RidePhase.searchingPath;
            final totalSteps = res.steps.length;
            final waveFrac = isSearching
                ? (searchProg / 0.82).clamp(0.0, 1.0)
                : 1.0;
            final continuousStep = waveFrac * totalSteps;
            final visibleCount = continuousStep.ceil().clamp(1, totalSteps);
            final seenEdgeIds = <String>{};

            for (int i = 0; i < visibleCount; i++) {
              final step = res.steps[i];
              // Fraksi pertumbuhan kontinu untuk langkah i agar garis jalan mengalir 60fps.
              final stepGrow = isSearching
                  ? (continuousStep - i).clamp(0.0, 1.0)
                  : 1.0;
              if (stepGrow <= 0.01) continue;

              final isWavefront =
                  isSearching && (continuousStep - i) <= 2.6;

              // A. Ruas kedatangan (parent -> currentNode)
              if (step.arrivedEdgeId != null &&
                  seenEdgeIds.add(step.arrivedEdgeId!)) {
                final edge = map.edgeById(step.arrivedEdgeId!);
                if (edge != null &&
                    edge.isOsrmSnapped &&
                    edge.geometry.length >= 2) {
                  // Arah aliran menuju step.currentNodeId
                  final oriented = edge.geometryForDirection(
                    reversed: edge.toNodeId != step.currentNodeId,
                  );
                  final sliced = stepGrow >= 0.99
                      ? oriented
                      : _slicePolylineByFraction(oriented, stepGrow);
                  if (sliced.length >= 2) {
                    if (isWavefront) {
                      exploredPolylines.add(
                        Polyline(
                          points: sliced,
                          strokeWidth: 6.2,
                          strokeCap: StrokeCap.round,
                          strokeJoin: StrokeJoin.round,
                          color: colorScheme.primary.withValues(alpha: 0.20),
                        ),
                      );
                    }
                    exploredPolylines.add(
                      Polyline(
                        points: sliced,
                        strokeWidth: isWavefront ? 3.6 : (isSearching ? 2.4 : 2.0),
                        strokeCap: StrokeCap.round,
                        strokeJoin: StrokeJoin.round,
                        color: isWavefront
                            ? colorScheme.primary.withValues(alpha: 0.84)
                            : colorScheme.secondary.withValues(
                                alpha: isSearching ? 0.46 : 0.34,
                              ),
                      ),
                    );
                  }
                }
              }

              // B. Cabang baru yang diperiksa dari step.currentNodeId -> tetangga
              for (final eId in step.newlyOpenedEdgeIds) {
                if (!seenEdgeIds.add(eId)) continue;
                final edge = map.edgeById(eId);
                if (edge == null ||
                    !edge.isOsrmSnapped ||
                    edge.geometry.length < 2) {
                  continue;
                }
                final oriented = edge.geometryForDirection(
                  reversed: edge.fromNodeId != step.currentNodeId,
                );
                final sliced = stepGrow >= 0.99
                    ? oriented
                    : _slicePolylineByFraction(oriented, stepGrow);
                if (sliced.length < 2) continue;

                if (isWavefront) {
                  exploredPolylines.add(
                    Polyline(
                      points: sliced,
                      strokeWidth: 5.6,
                      strokeCap: StrokeCap.round,
                      strokeJoin: StrokeJoin.round,
                      color: colorScheme.primary.withValues(alpha: 0.16),
                    ),
                  );
                }
                exploredPolylines.add(
                  Polyline(
                    points: sliced,
                    strokeWidth: isWavefront ? 3.2 : (isSearching ? 2.1 : 1.8),
                    strokeCap: StrokeCap.round,
                    strokeJoin: StrokeJoin.round,
                    color: isWavefront
                        ? colorScheme.primary.withValues(alpha: 0.76)
                        : colorScheme.secondary.withValues(
                            alpha: isSearching ? 0.40 : 0.28,
                          ),
                  ),
                );
              }
            }
          }

          // 3. Lapisan rute alternatif & rute optimal A* (gabungan eksak edge.geometry).
          final routePolylines = <Polyline>[];
          if (res != null && res.found) {
            if (res.hasAlternative) {
              final altPts = <LatLng>[];
              for (int i = 0; i < res.alternativeEdgePath.length; i++) {
                final edge = map.edgeById(res.alternativeEdgePath[i]);
                if (edge == null || edge.geometry.length < 2) continue;
                final fromId = res.alternativeNodePath[i];
                final pts = edge.geometryForDirection(
                  reversed: edge.fromNodeId != fromId,
                );
                for (final pt in pts) {
                  if (altPts.isEmpty) {
                    altPts.add(pt);
                  } else {
                    final prev = altPts.last;
                    if ((prev.latitude - pt.latitude).abs() > 1e-7 ||
                        (prev.longitude - pt.longitude).abs() > 1e-7) {
                      altPts.add(pt);
                    }
                  }
                }
              }
              if (altPts.length >= 2) {
                routePolylines.add(
                  Polyline(
                    points: altPts,
                    strokeWidth: 4.0,
                    strokeCap: StrokeCap.round,
                    strokeJoin: StrokeJoin.round,
                    color: colorScheme.secondary.withValues(alpha: 0.62),
                    pattern: StrokePattern.dashed(segments: const [9, 6]),
                  ),
                );
              }
            }

            // Pratinjau garis rute alternatif yang diketuk pengguna dari panel Perbandingan Rute
            final previewIdx = ctrl.previewAlternativeIndex;
            if (previewIdx >= 0 &&
                previewIdx < res.routeCandidates.length &&
                !res.routeCandidates[previewIdx].isPrimaryOptimal) {
              final previewCand = res.routeCandidates[previewIdx];
              if (previewCand.polylinePoints.length >= 2) {
                final previewColor = previewCand.usesJalanTikus
                    ? jalanTikusColor
                    : (isDark
                          ? const Color(0xFF38BDF8)
                          : const Color(0xFF0284C7));
                routePolylines.add(
                  Polyline(
                    points: previewCand.polylinePoints,
                    strokeWidth: 9.5,
                    strokeCap: StrokeCap.round,
                    strokeJoin: StrokeJoin.round,
                    color: previewColor.withValues(alpha: 0.24),
                  ),
                );
                routePolylines.add(
                  Polyline(
                    points: previewCand.polylinePoints,
                    strokeWidth: 5.0,
                    strokeCap: StrokeCap.round,
                    strokeJoin: StrokeJoin.round,
                    color: previewColor,
                    pattern: StrokePattern.dashed(segments: const [10, 6]),
                  ),
                );
              }
            }

            final showOptimalRoute =
                phase != RidePhase.searchingPath || searchProg >= 0.65;
            if (showOptimalRoute &&
                !res.isCompletelyOffRoad &&
                res.polylinePoints.length >= 2) {
              final revealFrac = phase == RidePhase.searchingPath
                  ? ((searchProg - 0.65) / 0.35).clamp(0.0, 1.0)
                  : 1.0;
              final optimalPts = revealFrac >= 0.999
                  ? res.polylinePoints
                  : _slicePolylineByFraction(res.polylinePoints, revealFrac);
              if (optimalPts.length >= 2) {
                if (res.isSnappingPending) {
                  // Saat menunggu OSRM menyelaraskan jalan raya asli, hanya gambar pratinjau
                  // putus-putus pada ruas jalan yang memang sudah ter-snap (hindari garis lurus).
                  for (int ei = 0; ei < res.edgePath.length; ei++) {
                    final e = map.edgeById(res.edgePath[ei]);
                    if (e != null && e.isOsrmSnapped && e.geometry.length >= 2) {
                      final rev = ei < res.nodePath.length - 1 &&
                          e.fromNodeId != res.nodePath[ei];
                      routePolylines.add(
                        Polyline(
                          points: e.geometryForDirection(reversed: rev),
                          strokeWidth: 4.0,
                          strokeCap: StrokeCap.round,
                          strokeJoin: StrokeJoin.round,
                          color: colorScheme.primary.withValues(alpha: 0.45),
                          pattern: StrokePattern.dashed(segments: const [8, 8]),
                        ),
                      );
                    }
                  }
                } else {
                  // Halo luar rute optimal A*
                  routePolylines.add(
                    Polyline(
                      points: optimalPts,
                      strokeWidth: 11.0,
                      strokeCap: StrokeCap.round,
                      strokeJoin: StrokeJoin.round,
                      color: colorScheme.primary.withValues(
                        alpha: isDark ? 0.30 : 0.22,
                      ),
                    ),
                  );
                  // Garis inti rute optimal A* melengkung mulus di atas jalan nyata
                  routePolylines.add(
                    Polyline(
                      points: optimalPts,
                      strokeWidth: 5.4,
                      strokeCap: StrokeCap.round,
                      strokeJoin: StrokeJoin.round,
                      color: colorScheme.primary,
                      borderStrokeWidth: 1.5,
                      borderColor: colorScheme.surface.withValues(alpha: 0.90),
                    ),
                  );

                  // Garis segmen yang sudah ditempuh simulasi rider
                  if (phase == RidePhase.riding ||
                      phase == RidePhase.paused ||
                      phase == RidePhase.arrived) {
                    final traveled = _traveledPoints(
                      res,
                      phase == RidePhase.arrived ? 1.0 : rideProg,
                    );
                    if (traveled.length >= 2) {
                      routePolylines.add(
                        Polyline(
                          points: traveled,
                          strokeWidth: 5.8,
                          strokeCap: StrokeCap.round,
                          strokeJoin: StrokeJoin.round,
                          color: palette.statusSuccess,
                        ),
                      );
                    }
                  }
                }
              }
            }
          }

          if (res != null) {
            // Jalur titik-titik gaya jalan kaki Google Maps untuk segmen tanpa jalan motor
            // (area laut, gunung, gang sempit > 28 m, atau di luar jaringan jalan utama).
            const walkingDotColor = Color(0xFF0284C7);
            for (final walkSeg in [
              res.originWalkingConnectorPoints,
              res.walkingConnectorPoints,
            ]) {
              if (walkSeg.length >= 2 && _hasValidPolylineCoords(walkSeg)) {
                routePolylines.add(
                  Polyline(
                    points: walkSeg,
                    strokeWidth: 6.4,
                    strokeCap: StrokeCap.round,
                    strokeJoin: StrokeJoin.round,
                    color: walkingDotColor,
                    borderStrokeWidth: 1.8,
                    borderColor: colorScheme.surface.withValues(alpha: 0.95),
                    pattern: const StrokePattern.dotted(spacingFactor: 2.3),
                  ),
                );
              }
            }
          }

          // Marker badge ikon pejalan kaki di tengah segmen titik-titik (jika ada area non-jalan >= 50 m)
          final walkingMarkers = <Marker>[];
          if (res != null &&
              res.hasNoRoadAccess &&
              res.walkingConnectorPoints.length >= 2 &&
              haversineDistanceKm(
                    res.walkingConnectorPoints.first,
                    res.walkingConnectorPoints.last,
                  ) >=
                  0.05) {
            final wpPts = res.walkingConnectorPoints;
            final midWalk = lerpLatLng(wpPts.first, wpPts.last, 0.5);
            if (_isValidLatLng(midWalk)) {
              walkingMarkers.add(
                Marker(
                  point: midWalk,
                  width: 156,
                  height: 28,
                  alignment: Alignment.center,
                  rotate: true,
                  child: IgnorePointer(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3.5,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFF0284C7),
                        borderRadius: BorderRadius.circular(RidingRadius.pill),
                        border: Border.all(
                          color: colorScheme.surface,
                          width: 1.4,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.22),
                            blurRadius: 6,
                            offset: const Offset(0, 2),
                          ),
                        ],
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.directions_walk_rounded,
                            size: 12,
                            color: Colors.white,
                          ),
                          SizedBox(width: 4),
                          Flexible(
                            child: Text(
                              'Jalur Titik (Jalan Kaki)',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 9.2,
                                fontWeight: FontWeight.w800,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            }
          }

          // 4. Marker Start State, Goal State, Landmark Representatif Pulau Jawa (bersih), & Rider.
          final markers = <Marker>[
            ...oneWayMarkers,
            ...jalanTikusMarkers,
            ...walkingMarkers,
            ...blockedMarkers,
          ];
          final activeOriginNodeId = (res != null && res.found)
              ? res.originNodeId
              : ctrl.riderOriginNodeId;
          final originPos =
              (res != null && res.found
                  ? map.nodeById(res.originNodeId)?.position
                  : null) ??
              ctrl.riderOriginPosition;
          final originName =
              (res != null && res.found
                  ? map.nodeById(res.originNodeId)?.label
                  : null) ??
              ctrl.activeOriginLabel;

          // Tampilkan HANYA beberapa landmark utama representatif (Banten, Jakarta, kota besar Jawa)
          // agar peta default tetap bersih dan tidak penuh pin.
          for (final wp in ctrl.mapVisibleWaypoints) {
            final isSelected = ctrl.selectedWaypoint?.id == wp.id;
            if (isSelected || wp.nodeId == activeOriginNodeId) continue;
            markers.add(
              Marker(
                point: wp.position,
                width: 116,
                height: 30,
                alignment: Alignment.center,
                rotate: true,
                child: GestureDetector(
                  onTap: () => ctrl.selectWaypoint(wp),
                  child: Center(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 3.5,
                      ),
                      decoration: BoxDecoration(
                        color: colorScheme.surface.withValues(alpha: 0.94),
                        borderRadius: BorderRadius.circular(RidingRadius.pill),
                        border: Border.all(
                          color: colorScheme.primary.withValues(alpha: 0.35),
                          width: 1.0,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(
                              alpha: isDark ? 0.32 : 0.12,
                            ),
                            blurRadius: 6,
                            offset: const Offset(0, 2),
                          ),
                        ],
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(wp.icon, size: 11.5, color: colorScheme.primary),
                          const SizedBox(width: 4),
                          Flexible(
                            child: Text(
                              wp.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 9.5,
                                fontWeight: FontWeight.w700,
                                color: palette.textPrimary,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            );
          }

          // Marker Start State
          markers.add(
            Marker(
              point: originPos,
              width: 138,
              height: 44,
              alignment: Alignment.topCenter,
              rotate: true,
              child: _StartStateMarkerBadge(
                label: originName,
                color: palette.statusSuccess,
                surfaceColor: colorScheme.surface,
              ),
            ),
          );

          // Marker Goal State Aktif (ring berdenyut)
          final selectedGoal = ctrl.selectedWaypoint;
          if (selectedGoal != null) {
            markers.add(
              Marker(
                point: selectedGoal.position,
                width: 162,
                height: 54,
                alignment: Alignment.topCenter,
                rotate: true,
                child: _GoalStateMarkerBadge(
                  name: selectedGoal.name,
                  pulseValue: _pulseController.value,
                  primaryColor: colorScheme.primary,
                  onPrimaryColor: colorScheme.onPrimary,
                  surfaceColor: colorScheme.surface,
                ),
              ),
            );
          }

          // Marker Motor Top-Down Rider Versi Sebelumnya (dari riwayat Git HEAD)
          final riderSample = _sampleRiderState(
            res,
            (phase == RidePhase.riding || phase == RidePhase.paused)
                ? rideProg
                : (phase == RidePhase.arrived ? 1.0 : 0.0),
          );
          final riderPos = riderSample?.$1 ?? ctrl.riderOriginPosition;
          final riderRotationRad = riderSample?.$2 ?? (-math.pi / 6);

          markers.add(
            Marker(
              point: riderPos,
              width: 84,
              height: 84,
              alignment: Alignment.center,
              child: IgnorePointer(
                child: _LegacyMotorcycleRiderMarker(
                  rotationRad: riderRotationRad,
                  pulseValue: _pulseController.value,
                  palette: palette,
                  phase: phase,
                ),
              ),
            ),
          );

          return Stack(
            children: [
              Positioned.fill(
                child: FlutterMap(
                  mapController: _mapController,
                  options: MapOptions(
                    initialCenter: SerangGeoBounds.center,
                    initialZoom: SerangGeoBounds.initialZoom,
                    minZoom: SerangGeoBounds.minZoom,
                    maxZoom: SerangGeoBounds.maxZoom,
                    backgroundColor: theme.scaffoldBackgroundColor,
                    // containCenter memberi kebebasan penuh menggeser peta ke atas,
                    // bawah, kiri, dan kanan pada seluruh tingkat zoom.
                    cameraConstraint: CameraConstraint.containCenter(
                      bounds: _cameraBounds,
                    ),
                    // Aktifkan interaksi penuh termasuk rotasi 2-jari / mouse agar peta bisa diputar bebas.
                    interactionOptions: const InteractionOptions(
                      flags: InteractiveFlag.all,
                    ),
                    onMapReady: () {
                      _mapReady = true;
                      _focusOnActiveRoute(animate: false);
                    },
                    onTap: (_, latLng) => ctrl.handleMapTap(latLng),
                    onPositionChanged: (camera, hasGesture) {
                      if ((camera.rotation - _mapRotationDeg).abs() > 0.3) {
                        setState(() => _mapRotationDeg = camera.rotation);
                      }
                      if (hasGesture) {
                        if (_cameraController.isAnimating) {
                          _cameraController.stop();
                        }
                        ctrl.setFollowingRider(false);
                      }
                    },
                  ),
                  children: [
                    TileLayer(
                      key: ValueKey(
                        isDarkTiles ? 'serang_osm_dark_v3' : 'serang_osm_light',
                      ),
                      urlTemplate: _osmTileUrl,
                      userAgentPackageName: _userAgentPackage,
                      tileProvider: _tileProvider,
                      maxNativeZoom: 19,
                      // Light Mode murni OSM tajam 100%; Dark Mode memakai matriks
                      // dark-cartography pada ubin OSM asli (bebas API Key & watermark).
                      tileBuilder: isDarkTiles
                          ? (tileCtx, tileWidget, tile) => ColorFiltered(
                              colorFilter: const ColorFilter.matrix(
                                _darkOsmTileMatrix,
                              ),
                              child: tileWidget,
                            )
                          : null,
                    ),
                    if (baseRoadPolylines.isNotEmpty)
                      PolylineLayer(
                        polylines: [
                          for (final pl in baseRoadPolylines)
                            if (_hasValidPolylineCoords(pl.points)) pl,
                        ],
                      ),
                    if (exploredPolylines.isNotEmpty)
                      PolylineLayer(
                        polylines: [
                          for (final pl in exploredPolylines)
                            if (_hasValidPolylineCoords(pl.points)) pl,
                        ],
                      ),
                    if (obstacleHighlightPolylines.isNotEmpty)
                      PolylineLayer(
                        polylines: [
                          for (final pl in obstacleHighlightPolylines)
                            if (_hasValidPolylineCoords(pl.points)) pl,
                        ],
                      ),
                    if (routePolylines.isNotEmpty)
                      PolylineLayer(
                        polylines: [
                          for (final pl in routePolylines)
                            if (_hasValidPolylineCoords(pl.points)) pl,
                        ],
                      ),
                    MarkerLayer(
                      markers: [
                        for (final m in markers)
                          if (_isValidLatLng(m.point)) m,
                      ],
                    ),
                  ],
                ),
              ),

              // Banner HUD Turn-by-Turn & Evaluasi A* Ringkas
              Positioned(
                top: widget.topOverlayInset + (widget.isCompact ? 6 : 10),
                left: 10,
                right: widget.isCompact ? 58 : 74,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (ctrl.activeResult != null &&
                        ctrl.activeResult!.found &&
                        ctrl.currentTurnInstruction != null &&
                        ctrl.phase != RidePhase.searchingPath)
                      _TurnByTurnHudCard(
                        controller: ctrl,
                        isCompact: widget.isCompact,
                      ),
                    if (ctrl.phase == RidePhase.searchingPath &&
                        ctrl.liveSearchStep != null)
                      _LiveAStarSearchHud(
                        controller: ctrl,
                        isCompact: widget.isCompact,
                      ),
                    if (ctrl.activeResult != null &&
                        ctrl.activeResult!.hasNoRoadAccess &&
                        ctrl.activeResult!.offRoadWarningMessage != null) ...[
                      const SizedBox(height: 6),
                      _NoRoadAccessWarningBanner(
                        message: ctrl.activeResult!.offRoadWarningMessage!,
                        isCompact: widget.isCompact,
                        recommendJalanTikus:
                            ctrl.activeResult!.recommendJalanTikus &&
                            !ctrl.isJalanTikusMode,
                        onEnableJalanTikus: () =>
                            ctrl.setJalanTikusMode(true),
                      ),
                    ] else if (ctrl.activeResult != null &&
                        ctrl.activeResult!.isSnappingPending) ...[
                      const SizedBox(height: 6),
                      _SnappingRoutePill(isCompact: widget.isCompact),
                    ],
                    if (ctrl.mapTapPickTarget != null) ...[
                      const SizedBox(height: 6),
                      _MapPickBanner(
                        target: ctrl.mapTapPickTarget!,
                        onCancel: () => ctrl.setMapTapPickTarget(null),
                      ),
                    ] else if (ctrl.isEditObstaclesMode) ...[
                      const SizedBox(height: 6),
                      _ObstacleModeBanner(
                        controller: ctrl,
                        isCompact: widget.isCompact,
                        oneWayColor: oneWayColor,
                        onClose: ctrl.toggleEditObstaclesMode,
                      ),
                    ] else if (ctrl.isNoObstaclesMode) ...[
                      const SizedBox(height: 6),
                      _CleanModeBanner(onTurnOff: ctrl.toggleNoObstaclesMode),
                    ],
                  ],
                ),
              ),

              // Bilah Kontrol Vertikal Melayang di Sisi Kanan
              Positioned(
                top: widget.topOverlayInset + (widget.isCompact ? 6 : 10),
                right: 10,
                child: _FloatingRightControlRail(
                  controller: ctrl,
                  isCompact: widget.isCompact,
                  onOpenExplanation: () =>
                      showAStarExplanationModal(context, ctrl),
                  onZoomIn: () => _zoomBy(0.9),
                  onZoomOut: () => _zoomBy(-0.9),
                  onRecenter: () {
                    ctrl.recenterOnRider();
                    _focusOnActiveRoute(animate: true);
                  },
                  onFitJava: _fitWholeJava,
                ),
              ),

              // Tombol Pusatkan Rider saat Auto-Follow Mati
              if (!ctrl.isFollowingRider && ctrl.phase == RidePhase.riding)
                Positioned(
                  bottom: widget.bottomOverlayInset + 48,
                  right: 12,
                  child: Material(
                    color: Colors.transparent,
                    child: InkWell(
                      onTap: () {
                        ctrl.recenterOnRider();
                        _focusOnActiveRoute(animate: true);
                      },
                      borderRadius: BorderRadius.circular(RidingRadius.pill),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: colorScheme.primary,
                          borderRadius: BorderRadius.circular(
                            RidingRadius.pill,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: colorScheme.primary.withValues(
                                alpha: 0.36,
                              ),
                              blurRadius: 12,
                              offset: const Offset(0, 4),
                            ),
                          ],
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.my_location_rounded,
                              size: 15,
                              color: colorScheme.onPrimary,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              'Pusatkan Rider',
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                                color: colorScheme.onPrimary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),

              // Kontrol Putar Peta & Kompas Utara di Bawah Kanan
              Positioned(
                right: 10,
                bottom: widget.bottomOverlayInset + 10,
                child: _MapRotationCompassPill(
                  rotationDeg: _mapRotationDeg,
                  compact: widget.isCompact,
                  onRotateLeft: () => _rotateBy(-30.0),
                  onResetNorth: _resetNorth,
                  onRotateRight: () => _rotateBy(30.0),
                ),
              ),

              // Legenda Peta Ringkas di Bawah Kiri
              Positioned(
                left: 10,
                bottom: widget.bottomOverlayInset + 10,
                child: GlassSurface(
                  borderRadius: 14,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  child: Wrap(
                    spacing: 10,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      _LegendDot(color: colorScheme.primary, label: 'Rute A*'),
                      _LegendDot(
                        color: palette.statusSuccess,
                        label: 'Ditempuh',
                      ),
                      _LegendDot(
                        color: colorScheme.secondary,
                        label: 'Dicek',
                      ),
                      if (ctrl.isJalanTikusMode)
                        _LegendDot(
                          color: jalanTikusColor,
                          label: 'Jalan Tikus',
                        ),
                      if (res != null && res.hasNoRoadAccess)
                        const _LegendDot(
                          color: Color(0xFF0284C7),
                          label: 'Jalan Kaki (Titik)',
                        ),
                      Text(
                        'Pulau Jawa',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          color: palette.textMuted,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// Marker motor top-down versi asli ridingTime (diambil dari `_paintRider` sebelum migrasi
/// ke `flutter_map`): ban depan/belakang, bodi aerodinamis, stang krom, jaket rider,
/// helm putih + visor gelap, lampu depan dengan sorotan beam, bayangan, serta ring pulsa.
class _LegacyMotorcycleRiderMarker extends StatelessWidget {
  const _LegacyMotorcycleRiderMarker({
    required this.rotationRad,
    required this.pulseValue,
    required this.palette,
    required this.phase,
  });

  final double rotationRad;
  final double pulseValue;
  final RidingPalette palette;
  final RidePhase phase;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: const Size(84, 84),
      painter: _LegacyMotorcyclePainter(
        rotationRad: rotationRad,
        pulseValue: pulseValue,
        palette: palette,
        phase: phase,
      ),
    );
  }
}

class _LegacyMotorcyclePainter extends CustomPainter {
  const _LegacyMotorcyclePainter({
    required this.rotationRad,
    required this.pulseValue,
    required this.palette,
    required this.phase,
  });

  final double rotationRad;
  final double pulseValue;
  final RidingPalette palette;
  final RidePhase phase;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);

    // Ring pulsa halus saat rider berjalan atau rute siap
    if (phase == RidePhase.riding || phase == RidePhase.routeReady) {
      final ringColor = phase == RidePhase.riding
          ? palette.statusSuccess
          : palette.brandPrimary;
      canvas.drawCircle(
        center,
        15.0 + pulseValue * 18.0,
        Paint()..color = ringColor.withValues(alpha: (1.0 - pulseValue) * 0.34),
      );
    }

    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.rotate(rotationRad);
    canvas.scale(1.18, 1.18);

    // Sorotan lampu depan saat melaju atau mode malam
    if (phase == RidePhase.riding || palette.isDark) {
      final beamPath = ui.Path()
        ..moveTo(10, 0)
        ..lineTo(34, -12)
        ..lineTo(34, 12)
        ..close();
      canvas.drawPath(
        beamPath,
        Paint()
          ..shader = ui.Gradient.linear(
            const Offset(10, 0),
            const Offset(34, 0),
            [
              const Color(0xFFFDE047).withValues(alpha: 0.45),
              const Color(0xFFFDE047).withValues(alpha: 0.0),
            ],
          ),
      );
    }

    // Bayangan oval di bawah motor
    canvas.drawOval(
      Rect.fromCenter(center: const Offset(0, 3), width: 26, height: 14),
      Paint()..color = Colors.black.withValues(alpha: 0.28),
    );

    // Ban belakang & depan
    final tirePaint = Paint()..color = const Color(0xFF0F172A);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(-12.5, -2.5, 6, 5),
        const Radius.circular(2),
      ),
      tirePaint,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(6.5, -2.5, 6, 5),
        const Radius.circular(2),
      ),
      tirePaint,
    );

    // Bodi motor dengan garis tepi putih tajam
    final bodyPath = ui.Path()
      ..moveTo(-10.5, -4.8)
      ..lineTo(4.5, -5.2)
      ..quadraticBezierTo(11.5, 0, 4.5, 5.2)
      ..lineTo(-10.5, 4.8)
      ..quadraticBezierTo(-13, 0, -10.5, -4.8)
      ..close();
    canvas.drawPath(bodyPath, Paint()..color = const Color(0xFF1E293B));
    canvas.drawPath(
      bodyPath,
      Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.25,
    );

    // Stang kemudi krom
    canvas.drawLine(
      const Offset(4.8, -7.8),
      const Offset(4.8, 7.8),
      Paint()
        ..color = const Color(0xFFE2E8F0)
        ..strokeWidth = 2.3
        ..strokeCap = StrokeCap.round,
    );

    // Bahu & jaket pengendara
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(-6, -5.6, 7.5, 11.2),
        const Radius.circular(3.5),
      ),
      Paint()..color = palette.brandPrimary,
    );

    // Helm putih + visor gelap menghadap arah laju
    canvas.drawCircle(
      const Offset(-0.4, 0),
      4.5,
      Paint()..color = Colors.white,
    );
    canvas.drawArc(
      Rect.fromCircle(center: const Offset(0.0, 0), radius: 3.5),
      -0.85,
      1.7,
      true,
      Paint()..color = const Color(0xFF0F172A),
    );

    // Titik lampu depan kuning terang
    canvas.drawCircle(
      const Offset(9.5, 0),
      1.7,
      Paint()..color = const Color(0xFFFEF08A),
    );

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _LegacyMotorcyclePainter oldDelegate) {
    return oldDelegate.rotationRad != rotationRad ||
        oldDelegate.pulseValue != pulseValue ||
        oldDelegate.palette != palette ||
        oldDelegate.phase != phase;
  }
}

class _StartStateMarkerBadge extends StatelessWidget {
  const _StartStateMarkerBadge({
    required this.label,
    required this.color,
    required this.surfaceColor,
  });

  final String label;
  final Color color;
  final Color surfaceColor;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(RidingRadius.pill),
            boxShadow: [
              BoxShadow(
                color: color.withValues(alpha: 0.35),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Text(
            'Start · $label',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 9.5,
              fontWeight: FontWeight.w800,
              color: Colors.white,
            ),
          ),
        ),
        const SizedBox(height: 3),
        Container(
          width: 12,
          height: 12,
          decoration: BoxDecoration(
            color: color,
            shape: BoxShape.circle,
            border: Border.all(color: surfaceColor, width: 2.2),
          ),
        ),
      ],
    );
  }
}

class _GoalStateMarkerBadge extends StatelessWidget {
  const _GoalStateMarkerBadge({
    required this.name,
    required this.pulseValue,
    required this.primaryColor,
    required this.onPrimaryColor,
    required this.surfaceColor,
  });

  final String name;
  final double pulseValue;
  final Color primaryColor;
  final Color onPrimaryColor;
  final Color surfaceColor;

  @override
  Widget build(BuildContext context) {
    final pulseRadius = 8.0 + pulseValue * 10.0;
    final pulseAlpha = (1.0 - pulseValue) * 0.42;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          decoration: BoxDecoration(
            color: primaryColor,
            borderRadius: BorderRadius.circular(RidingRadius.pill),
            border: Border.all(color: surfaceColor, width: 1.4),
            boxShadow: [
              BoxShadow(
                color: primaryColor.withValues(alpha: 0.38),
                blurRadius: 10,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.flag_rounded, size: 11, color: onPrimaryColor),
              const SizedBox(width: 4),
              Flexible(
                child: Text(
                  'Goal: $name',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 9.8,
                    fontWeight: FontWeight.w800,
                    color: onPrimaryColor,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 2),
        SizedBox(
          width: 24,
          height: 24,
          child: Stack(
            alignment: Alignment.center,
            children: [
              Container(
                width: pulseRadius * 1.4,
                height: pulseRadius * 1.4,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: primaryColor.withValues(alpha: pulseAlpha),
                ),
              ),
              Container(
                width: 13,
                height: 13,
                decoration: BoxDecoration(
                  color: primaryColor,
                  shape: BoxShape.circle,
                  border: Border.all(color: surfaceColor, width: 2.4),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _TurnByTurnHudCard extends StatelessWidget {
  const _TurnByTurnHudCard({
    required this.controller,
    required this.isCompact,
  });

  final NavigationController controller;
  final bool isCompact;

  IconData _turnIcon(TurnDirection dir) {
    return switch (dir) {
      TurnDirection.straight => Icons.straight_rounded,
      TurnDirection.slightRight => Icons.turn_slight_right_rounded,
      TurnDirection.right => Icons.turn_right_rounded,
      TurnDirection.slightLeft => Icons.turn_slight_left_rounded,
      TurnDirection.left => Icons.turn_left_rounded,
      TurnDirection.arrive => Icons.flag_rounded,
    };
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final inst = controller.currentTurnInstruction!;
    final isArrived = controller.phase == RidePhase.arrived;
    final distKm = controller.distanceToNextTurnKm;
    final distLabel = isArrived
        ? 'Tiba'
        : distKm < 1.0
        ? '${(distKm * 1000).round()} m'
        : '${distKm.toStringAsFixed(1)} km';

    return ConstrainedBox(
      constraints: BoxConstraints(maxWidth: isCompact ? 268 : 340),
      child: Container(
        padding: EdgeInsets.symmetric(
          horizontal: isCompact ? 9 : 11,
          vertical: isCompact ? 6 : 8,
        ),
        decoration: BoxDecoration(
          color: isArrived ? palette.statusSuccess : palette.etaCardBg,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: Colors.white.withValues(alpha: 0.14),
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.20),
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: isCompact ? 24 : 28,
              height: isCompact ? 24 : 28,
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(
                _turnIcon(inst.direction),
                size: isCompact ? 14 : 16,
                color: Colors.white,
              ),
            ),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                isArrived
                    ? 'Tiba di Goal State: ${controller.selectedWaypoint?.name ?? ""}'
                    : '$distLabel · ${inst.instructionTitle}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: isCompact ? 10.6 : 11.6,
                  fontWeight: FontWeight.w700,
                  color: Colors.white,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _LiveAStarSearchHud extends StatelessWidget {
  const _LiveAStarSearchHud({
    required this.controller,
    required this.isCompact,
  });

  final NavigationController controller;
  final bool isCompact;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final step = controller.liveSearchStep!;
    final stepNum = controller.liveSearchStepNumber;
    final total = controller.activeResult?.steps.length ?? stepNum;

    return ConstrainedBox(
      constraints: BoxConstraints(maxWidth: isCompact ? 268 : 360),
      child: Container(
        padding: EdgeInsets.symmetric(
          horizontal: isCompact ? 9 : 12,
          vertical: isCompact ? 6 : 8,
        ),
        decoration: BoxDecoration(
          color: palette.etaCardBg,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: palette.iceBlue.withValues(alpha: 0.32),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.hub_rounded, size: 15, color: palette.iceBlue),
            const SizedBox(width: 7),
            Flexible(
              child: Text(
                'A* ($stepNum/$total) ${step.nodeLabel ?? step.currentNodeId} · f=${step.fScore.toStringAsFixed(2)} km',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: isCompact ? 10.4 : 11.4,
                  fontWeight: FontWeight.w700,
                  color: Colors.white,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ObstacleModeBanner extends StatelessWidget {
  const _ObstacleModeBanner({
    required this.controller,
    required this.isCompact,
    required this.oneWayColor,
    required this.onClose,
  });

  final NavigationController controller;
  final bool isCompact;
  final Color oneWayColor;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final tool = controller.obstacleEditTool;
    final isTrafficTool = tool == ObstacleEditTool.traffic;
    final isBlockTool = tool == ObstacleEditTool.block;
    final isOneWayTool = tool == ObstacleEditTool.oneWay;
    final hintText = switch (tool) {
      ObstacleEditTool.traffic => 'Ketuk ruas: Lancar → Sedang → Padat',
      ObstacleEditTool.block => 'Ketuk ruas: Tutup Jalan ↔ Buka Kembali',
      ObstacleEditTool.oneWay =>
        'Ketuk ruas: 1 Arah (Lawan) → Balik Arah → 2 Arah',
    };
    final bannerColor = switch (tool) {
      ObstacleEditTool.traffic => const Color(0xFFB45309),
      ObstacleEditTool.block => colorScheme.error,
      ObstacleEditTool.oneWay => oneWayColor,
    };
    final headerIcon = switch (tool) {
      ObstacleEditTool.traffic => Icons.traffic_rounded,
      ObstacleEditTool.block => Icons.block_rounded,
      ObstacleEditTool.oneWay => Icons.u_turn_right_rounded,
    };
    final notice = controller.lastObstacleEditNotice;

    return ConstrainedBox(
      constraints: BoxConstraints(maxWidth: isCompact ? 278 : 408),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        decoration: BoxDecoration(
          color: bannerColor,
          borderRadius: BorderRadius.circular(12),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.20),
              blurRadius: 10,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  headerIcon,
                  size: 14,
                  color: Colors.white,
                ),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    hintText,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 10.3,
                      fontWeight: FontWeight.w700,
                      color: Colors.white,
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                GestureDetector(
                  onTap: onClose,
                  child: const Icon(
                    Icons.close_rounded,
                    size: 15,
                    color: Colors.white,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 5,
              children: [
                _ObstacleModeChip(
                  label: 'Macet',
                  selected: isTrafficTool,
                  icon: Icons.traffic_rounded,
                  onTap: () =>
                      controller.setObstacleEditTool(ObstacleEditTool.traffic),
                ),
                _ObstacleModeChip(
                  label: 'Tutup Jalan',
                  selected: isBlockTool,
                  icon: Icons.block_rounded,
                  onTap: () =>
                      controller.setObstacleEditTool(ObstacleEditTool.block),
                ),
                _ObstacleModeChip(
                  label: 'Edit Arah Ruas',
                  selected: isOneWayTool,
                  icon: Icons.swap_calls_rounded,
                  onTap: () =>
                      controller.setObstacleEditTool(ObstacleEditTool.oneWay),
                ),
              ],
            ),
            if (notice != null && notice.isNotEmpty) ...[
              const SizedBox(height: 5),
              Text(
                notice,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 9.8,
                  fontWeight: FontWeight.w700,
                  color: Colors.white.withValues(alpha: 0.92),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _MapPickBanner extends StatelessWidget {
  const _MapPickBanner({
    required this.target,
    required this.onCancel,
  });

  final SearchPickTarget target;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final bg = target == SearchPickTarget.origin
        ? palette.statusSuccess
        : palette.brandPrimary;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(11),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.touch_app_rounded, size: 14, color: Colors.white),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              target == SearchPickTarget.origin
                  ? 'Ketuk titik mana saja di peta sebagai Start State'
                  : 'Ketuk titik mana saja di peta sebagai Goal State',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w700,
                color: Colors.white,
              ),
            ),
          ),
          const SizedBox(width: 6),
          GestureDetector(
            onTap: onCancel,
            child: const Icon(
              Icons.close_rounded,
              size: 14,
              color: Colors.white,
            ),
          ),
        ],
      ),
    );
  }
}

class _ObstacleModeChip extends StatelessWidget {
  const _ObstacleModeChip({
    required this.label,
    required this.selected,
    required this.icon,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3.5),
        decoration: BoxDecoration(
          color: selected
              ? Colors.white
              : Colors.white.withValues(alpha: 0.18),
          borderRadius: BorderRadius.circular(RidingRadius.pill),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 11.5,
              color: selected ? const Color(0xFF021024) : Colors.white,
            ),
            const SizedBox(width: 4),
            Text(
              label,
              style: TextStyle(
                fontSize: 9.8,
                fontWeight: FontWeight.w800,
                color: selected ? const Color(0xFF021024) : Colors.white,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CleanModeBanner extends StatelessWidget {
  const _CleanModeBanner({required this.onTurnOff});

  final VoidCallback onTurnOff;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: palette.statusSuccess,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.verified_rounded, size: 14, color: Colors.white),
          const SizedBox(width: 6),
          const Flexible(
            child: Text(
              'Mode Bersih: Semua hambatan jalan mati',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w700,
                color: Colors.white,
              ),
            ),
          ),
          const SizedBox(width: 6),
          GestureDetector(
            onTap: onTurnOff,
            child: const Icon(
              Icons.close_rounded,
              size: 14,
              color: Colors.white,
            ),
          ),
        ],
      ),
    );
  }
}

class _FloatingRightControlRail extends StatelessWidget {
  const _FloatingRightControlRail({
    required this.controller,
    required this.isCompact,
    required this.onOpenExplanation,
    required this.onZoomIn,
    required this.onZoomOut,
    required this.onRecenter,
    required this.onFitJava,
  });

  final NavigationController controller;
  final bool isCompact;
  final VoidCallback onOpenExplanation;
  final VoidCallback onZoomIn;
  final VoidCallback onZoomOut;
  final VoidCallback onRecenter;
  final VoidCallback onFitJava;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final palette = context.palette;

    return GlassSurface(
      borderRadius: 16,
      padding: EdgeInsets.symmetric(
        horizontal: isCompact ? 3 : 4,
        vertical: isCompact ? 4 : 6,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _RailIconButton(
            tooltip: 'Penjelasan Algoritma A* & Goal State',
            icon: Icons.menu_book_rounded,
            active: true,
            activeColor: colorScheme.primary,
            compact: isCompact,
            onTap: onOpenExplanation,
          ),
          _RailIconButton(
            tooltip: controller.isNoObstaclesMode
                ? 'Hambatan Mati (Bersih)'
                : 'Bersihkan Semua Hambatan Jalan',
            icon: Icons.verified_rounded,
            active: controller.isNoObstaclesMode,
            activeColor: palette.statusSuccess,
            compact: isCompact,
            onTap: controller.toggleNoObstaclesMode,
          ),
          _RailIconButton(
            tooltip: 'Mode Tambah/Edit Hambatan Jalan',
            icon: Icons.traffic_rounded,
            active: controller.isEditObstaclesMode,
            activeColor: colorScheme.error,
            compact: isCompact,
            onTap: controller.toggleEditObstaclesMode,
          ),
          _RailIconButton(
            tooltip: 'Tampilkan/Sembunyikan Cabang Evaluasi A*',
            icon: Icons.alt_route_rounded,
            active: controller.showSearchOverlay,
            activeColor: colorScheme.primary,
            compact: isCompact,
            onTap: controller.toggleSearchOverlay,
          ),
          _RailIconButton(
            tooltip: 'Panel Rumus A*',
            icon: Icons.functions_rounded,
            active: controller.showFormulaPanel,
            activeColor: colorScheme.primary,
            compact: isCompact,
            onTap: controller.toggleFormulaPanel,
          ),
          Divider(
            height: isCompact ? 6 : 8,
            thickness: 1,
            color: palette.cardBorder.withValues(alpha: 0.7),
          ),
          _RailIconButton(
            tooltip: 'Perbesar Peta',
            icon: Icons.add_rounded,
            compact: isCompact,
            onTap: onZoomIn,
          ),
          _RailIconButton(
            tooltip: 'Perkecil Peta',
            icon: Icons.remove_rounded,
            compact: isCompact,
            onTap: onZoomOut,
          ),
          _RailIconButton(
            tooltip: 'Fokus ke Rute Aktif',
            icon: Icons.gps_fixed_rounded,
            compact: isCompact,
            onTap: onRecenter,
          ),
          _RailIconButton(
            tooltip: 'Lihat Seluruh Pulau Jawa',
            icon: Icons.fit_screen_rounded,
            compact: isCompact,
            onTap: onFitJava,
          ),
        ],
      ),
    );
  }
}

class _RailIconButton extends StatelessWidget {
  const _RailIconButton({
    required this.tooltip,
    required this.icon,
    required this.onTap,
    this.active = false,
    this.activeColor,
    this.compact = false,
  });

  final String tooltip;
  final IconData icon;
  final VoidCallback onTap;
  final bool active;
  final Color? activeColor;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final color = active
        ? (activeColor ?? Theme.of(context).colorScheme.primary)
        : palette.textSecondary;
    final btnSize = compact ? 30.0 : 34.0;

    return Tooltip(
      message: tooltip,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(10),
          child: Container(
            width: btnSize,
            height: btnSize,
            margin: EdgeInsets.symmetric(vertical: compact ? 1.0 : 1.5),
            decoration: BoxDecoration(
              color: active ? color.withValues(alpha: 0.16) : Colors.transparent,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, size: compact ? 16 : 17, color: color),
          ),
        ),
      ),
    );
  }
}

class _LegendDot extends StatelessWidget {
  const _LegendDot({required this.color, required this.label});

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
          height: 3.5,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(99),
          ),
        ),
        const SizedBox(width: 4),
        Text(
          label,
          style: TextStyle(
            fontSize: 10,
            fontWeight: FontWeight.w700,
            color: palette.textSecondary,
          ),
        ),
      ],
    );
  }
}

/// Banner peringatan prominen ketika tujuan berada di laut, gunung, pulau terpisah,
/// atau area yang tidak memiliki jalur kendaraan bermotor.
class _NoRoadAccessWarningBanner extends StatelessWidget {
  const _NoRoadAccessWarningBanner({
    required this.message,
    required this.isCompact,
    this.recommendJalanTikus = false,
    this.onEnableJalanTikus,
  });

  final String message;
  final bool isCompact;
  final bool recommendJalanTikus;
  final VoidCallback? onEnableJalanTikus;

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: BoxConstraints(maxWidth: isCompact ? 286 : 420),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
        decoration: BoxDecoration(
          color: const Color(0xFFB45309),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: const Color(0xFFFDE68A).withValues(alpha: 0.7),
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.24),
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Padding(
              padding: EdgeInsets.only(top: 1),
              child: Icon(
                Icons.warning_amber_rounded,
                size: 16,
                color: Color(0xFFFEF3C7),
              ),
            ),
            const SizedBox(width: 7),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    recommendJalanTikus
                        ? 'Jalur Utama Terhalang · Coba Jalan Tikus'
                        : 'Tidak Ada Jalur Motor Langsung',
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    message,
                    style: TextStyle(
                      fontSize: isCompact ? 10.0 : 10.6,
                      fontWeight: FontWeight.w600,
                      color: Colors.white.withValues(alpha: 0.94),
                      height: 1.35,
                    ),
                  ),
                  if (recommendJalanTikus && onEnableJalanTikus != null) ...[
                    const SizedBox(height: 7),
                    Material(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(999),
                      child: InkWell(
                        onTap: onEnableJalanTikus,
                        borderRadius: BorderRadius.circular(999),
                        child: const Padding(
                          padding: EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 5,
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.alt_route_rounded,
                                size: 13,
                                color: Color(0xFF92400E),
                              ),
                              SizedBox(width: 5),
                              Text(
                                'Aktifkan Jalan Tikus (Motor)',
                                style: TextStyle(
                                  fontSize: 10.4,
                                  fontWeight: FontWeight.w800,
                                  color: Color(0xFF92400E),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SnappingRoutePill extends StatelessWidget {
  const _SnappingRoutePill({required this.isCompact});

  final bool isCompact;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: palette.etaCardBg,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: palette.iceBlue.withValues(alpha: 0.35)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: 12,
            height: 12,
            child: CircularProgressIndicator(
              strokeWidth: 1.8,
              color: palette.iceBlue,
            ),
          ),
          const SizedBox(width: 7),
          Text(
            'Menyelaraskan jalur jalan raya nyata...',
            style: TextStyle(
              fontSize: isCompact ? 10.2 : 11.0,
              fontWeight: FontWeight.w700,
              color: Colors.white,
            ),
          ),
        ],
      ),
    );
  }
}

/// Kontrol kompas hidup + putar peta kiri/kanan agar peta dapat diputar bebas
/// baik lewat gestur sentuh 2 jari maupun klik mouse/desktop, dan reset Utara sekali ketuk.
class _MapRotationCompassPill extends StatelessWidget {
  const _MapRotationCompassPill({
    required this.rotationDeg,
    required this.compact,
    required this.onRotateLeft,
    required this.onResetNorth,
    required this.onRotateRight,
  });

  final double rotationDeg;
  final bool compact;
  final VoidCallback onRotateLeft;
  final VoidCallback onResetNorth;
  final VoidCallback onRotateRight;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final colorScheme = Theme.of(context).colorScheme;
    final normalizedDeg = ((rotationDeg % 360) + 360) % 360;
    final isRotated = normalizedDeg > 1.0 && normalizedDeg < 359.0;
    final btnSize = compact ? 26.0 : 30.0;

    return GlassSurface(
      borderRadius: 14,
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 3),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Tooltip(
            message: 'Putar Peta ke Kiri',
            child: InkWell(
              onTap: onRotateLeft,
              borderRadius: BorderRadius.circular(9),
              child: SizedBox(
                width: btnSize,
                height: btnSize,
                child: Icon(
                  Icons.rotate_left_rounded,
                  size: compact ? 15 : 17,
                  color: palette.textSecondary,
                ),
              ),
            ),
          ),
          Tooltip(
            message: isRotated
                ? 'Reset Arah Utara (${normalizedDeg.round()}°)'
                : 'Kompas Utara (Putar peta dengan 2 jari / tombol)',
            child: InkWell(
              onTap: onResetNorth,
              borderRadius: BorderRadius.circular(9),
              child: Container(
                height: btnSize,
                padding: const EdgeInsets.symmetric(horizontal: 6),
                decoration: BoxDecoration(
                  color: isRotated
                      ? colorScheme.primary.withValues(alpha: 0.16)
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(9),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Transform.rotate(
                      angle: rotationDeg * math.pi / 180.0,
                      child: Icon(
                        Icons.navigation_rounded,
                        size: compact ? 14 : 16,
                        color: isRotated
                            ? colorScheme.primary
                            : palette.statusDanger,
                      ),
                    ),
                    const SizedBox(width: 3),
                    Text(
                      isRotated ? '${normalizedDeg.round()}°' : 'U',
                      style: TextStyle(
                        fontSize: compact ? 9.6 : 10.5,
                        fontWeight: FontWeight.w800,
                        color: isRotated
                            ? colorScheme.primary
                            : palette.textPrimary,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          Tooltip(
            message: 'Putar Peta ke Kanan',
            child: InkWell(
              onTap: onRotateRight,
              borderRadius: BorderRadius.circular(9),
              child: SizedBox(
                width: btnSize,
                height: btnSize,
                child: Icon(
                  Icons.rotate_right_rounded,
                  size: compact ? 15 : 17,
                  color: palette.textSecondary,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
