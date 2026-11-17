import 'package:material_ui/material_ui.dart';

import '../engine/astar_pathfinder.dart';
import '../engine/map_generator.dart';
import '../models/astar_result.dart';
import '../models/ride_state.dart';
import '../models/road_network.dart';
import '../models/waypoint.dart';

/// Pengendali utama navigasi, transisi tampilan Beranda -> Peta,
/// algoritma A* berbasis graf jaringan garis jalan, serta pelacakan rider 60fps.
class NavigationController extends ChangeNotifier {
  NavigationController({
    MapGenerator? mapGenerator,
    AStarPathfinder? pathfinder,
    AppViewTab initialTab = AppViewTab.home,
    bool autoSelectInitialRoute = true,
  }) : _mapGenerator = mapGenerator ?? const MapGenerator(),
       _pathfinder = pathfinder ?? const AStarPathfinder(),
       _currentTab = initialTab {
    _initializeScenario(seed: 202604, autoSelect: autoSelectInitialRoute);
  }

  final MapGenerator _mapGenerator;
  final AStarPathfinder _pathfinder;

  late RoadNetworkMap _map;
  late String _initialOriginNodeId;
  late String _riderOriginNodeId;
  late List<Waypoint> _waypoints;

  AppViewTab _currentTab;
  WaypointCategory? _homeCategoryFilter;

  Waypoint? _customWaypoint;
  Waypoint? _selectedWaypoint;
  AStarResult? _activeResult;

  RidePhase _phase = RidePhase.idle;
  ThemeMode _themeMode = ThemeMode.light;
  SimulationSpeed _simulationSpeed = SimulationSpeed.x1;
  bool _isEditObstaclesMode = false;
  bool _showSearchOverlay = true;
  bool _isFollowingRider = true;

  double _completedDistanceKm = 0.0;
  int _completedRidesCount = 0;
  final List<RideHistoryEntry> _history = <RideHistoryEntry>[];

  /// Notifier 60fps untuk progres animasi pencarian A* (0.0 -> 1.0).
  final ValueNotifier<double> searchProgress = ValueNotifier<double>(0.0);

  /// Notifier 60fps untuk progres pergerakan rider di sepanjang polyline (0.0 -> 1.0).
  final ValueNotifier<double> rideProgress = ValueNotifier<double>(0.0);

  int _searchTriggerId = 0;
  int _rideActionNonce = 0;
  int _cameraFocusNonce = 0;

  static const RiderProfile defaultRider = RiderProfile(
    name: 'rayyan blukutuk',
    initials: 'RP',
    vehicleModel: 'Honda ADV 160',
    plateNumber: 'B 4829 RDT',
    rating: 4.9,
    completedTrips: 1284,
  );

  // Getters publik
  RoadNetworkMap get map => _map;
  String get initialOriginNodeId => _initialOriginNodeId;
  String get riderOriginNodeId => _riderOriginNodeId;
  Offset get riderOriginPosition =>
      _map.nodeById(_riderOriginNodeId)?.position ?? Offset.zero;
  List<Waypoint> get waypoints => List.unmodifiable(_waypoints);
  Waypoint? get customWaypoint => _customWaypoint;
  Waypoint? get selectedWaypoint => _selectedWaypoint;
  AStarResult? get activeResult => _activeResult;
  AppViewTab get currentTab => _currentTab;
  WaypointCategory? get homeCategoryFilter => _homeCategoryFilter;
  RidePhase get phase => _phase;
  ThemeMode get themeMode => _themeMode;
  bool get isDarkMode => _themeMode == ThemeMode.dark;
  SimulationSpeed get simulationSpeed => _simulationSpeed;
  bool get isEditObstaclesMode => _isEditObstaclesMode;
  bool get showSearchOverlay => _showSearchOverlay;
  bool get isFollowingRider => _isFollowingRider;
  int get searchTriggerId => _searchTriggerId;
  int get rideActionNonce => _rideActionNonce;
  int get cameraFocusNonce => _cameraFocusNonce;
  RiderProfile get rider => defaultRider;
  List<RideHistoryEntry> get history => List.unmodifiable(_history);

  int get activeTripsCount =>
      (_phase == RidePhase.riding || _phase == RidePhase.paused) ? 1 : 0;

  int get completedRidesCount => _completedRidesCount;

  /// Daftar waypoint terfilter untuk tampilan beranda awal.
  List<Waypoint> get filteredHomeWaypoints {
    if (_homeCategoryFilter == null) return _waypoints;
    return _waypoints
        .where((w) => w.category == _homeCategoryFilter)
        .toList(growable: false);
  }

  /// Total jarak yang sudah ditempuh pada sesi (termasuk progres perjalanan aktif).
  double get cumulativeDistanceKm {
    if (_phase == RidePhase.riding || _phase == RidePhase.paused) {
      final activeKm = _activeResult?.metrics.totalDistanceKm ?? 0.0;
      return _completedDistanceKm + (activeKm * rideProgress.value);
    }
    return _completedDistanceKm;
  }

  /// Jarak tersisa pada perjalanan aktif dalam kilometer.
  double get remainingDistanceKm {
    final total = _activeResult?.metrics.totalDistanceKm ?? 0.0;
    if (_phase == RidePhase.arrived) return 0.0;
    if (_phase == RidePhase.riding || _phase == RidePhase.paused) {
      return (total * (1.0 - rideProgress.value)).clamp(0.0, total);
    }
    return total;
  }

  /// Estimasi sisa waktu tempuh (menit) yang menurun selama perjalanan berjalan.
  double get remainingMinutes {
    final totalMin = _activeResult?.metrics.estimatedMinutes ?? 0.0;
    if (_phase == RidePhase.arrived) return 0.0;
    if (_phase == RidePhase.riding || _phase == RidePhase.paused) {
      return (totalMin * (1.0 - rideProgress.value)).clamp(0.0, totalMin);
    }
    return totalMin;
  }

  /// Kecepatan sesaat pengendara berdasarkan ruas garis jalan yang sedang dilalui.
  double get currentRiderSpeedKmh {
    final res = _activeResult;
    if (res == null || !res.found || res.edgePath.isEmpty) return 0.0;
    if (_phase == RidePhase.paused ||
        _phase == RidePhase.idle ||
        _phase == RidePhase.arrived) {
      return 0.0;
    }
    if (_phase == RidePhase.searchingPath || _phase == RidePhase.routeReady) {
      return res.metrics.averageSpeedKmh;
    }
    final idx = ((res.edgePath.length - 1) * rideProgress.value).round().clamp(
      0,
      res.edgePath.length - 1,
    );
    final edge = _map.edgeById(res.edgePath[idx]);
    return edge?.estimatedSpeedKmh ?? res.metrics.averageSpeedKmh;
  }

  /// Instruksi navigasi turn-by-turn aktif berdasarkan progres perjalanan rider.
  TurnInstruction? get currentTurnInstruction {
    final res = _activeResult;
    if (res == null || !res.found || res.turnInstructions.isEmpty) {
      return null;
    }
    final list = res.turnInstructions;
    if (_phase == RidePhase.arrived) return list.last;
    if (_phase == RidePhase.idle ||
        _phase == RidePhase.searchingPath ||
        _phase == RidePhase.routeReady) {
      return list.first;
    }
    final p = rideProgress.value.clamp(0.0, 1.0);
    for (final inst in list) {
      if (p <= inst.endProgress) {
        return inst;
      }
    }
    return list.last;
  }

  /// Instruksi manuver berikutnya untuk ditampilkan sebagai pratinjau Google-Maps HUD.
  TurnInstruction? get nextTurnInstruction {
    final res = _activeResult;
    if (res == null || !res.found || res.turnInstructions.isEmpty) {
      return null;
    }
    final current = currentTurnInstruction;
    if (current == null) return null;
    final idx = res.turnInstructions.indexOf(current);
    if (idx < 0 || idx >= res.turnInstructions.length - 1) return null;
    return res.turnInstructions[idx + 1];
  }

  /// Perkiraan jarak tersisa (km) sebelum manuver berikutnya di rute aktif.
  double get distanceToNextTurnKm {
    final res = _activeResult;
    final current = currentTurnInstruction;
    if (res == null || !res.found || current == null) return 0.0;
    if (_phase == RidePhase.arrived) return 0.0;
    if (_phase == RidePhase.riding || _phase == RidePhase.paused) {
      final fracRemaining = (current.endProgress - rideProgress.value).clamp(
        0.0,
        1.0,
      );
      return fracRemaining * res.metrics.totalDistanceKm;
    }
    return current.segmentDistanceKm;
  }

  String get systemStatusLabel {
    if (_activeResult != null && !_activeResult!.found) {
      return 'Jalur Terputus';
    }
    switch (_phase) {
      case RidePhase.idle:
        return 'Siaga Navigasi';
      case RidePhase.searchingPath:
        return 'Mencari Rute A*';
      case RidePhase.routeReady:
        return 'Rute Optimal Siap';
      case RidePhase.riding:
        return 'Dalam Perjalanan';
      case RidePhase.paused:
        return 'Perjalanan Dijeda';
      case RidePhase.arrived:
        return 'Tiba di Tujuan';
    }
  }

  /// Jumlah cabang/persimpangan yang sedang dievaluasi pada frame animasi saat ini.
  int get liveEvaluatedBranchesCount {
    final res = _activeResult;
    if (res == null) return 0;
    if (_phase != RidePhase.searchingPath) {
      return res.metrics.evaluatedBranches;
    }
    if (res.steps.isEmpty) return 0;
    final waveFrac = (searchProgress.value / 0.78).clamp(0.0, 1.0);
    final stepIdx = (waveFrac * (res.steps.length - 1)).round().clamp(
      0,
      res.steps.length - 1,
    );
    return res.steps[stepIdx].evaluatedCount;
  }

  void _initializeScenario({int? seed, bool autoSelect = true}) {
    final scenario = _mapGenerator.generate(seed: seed);
    _map = scenario.map;
    _initialOriginNodeId = scenario.initialOriginNodeId;
    _riderOriginNodeId = scenario.initialOriginNodeId;
    _waypoints = scenario.waypoints;
    _customWaypoint = null;
    _selectedWaypoint = null;
    _activeResult = null;
    _phase = RidePhase.idle;
    searchProgress.value = 0.0;
    rideProgress.value = 0.0;

    if (autoSelect && _waypoints.length >= 4) {
      // Siapkan rute awal ke Bundaran Senayan agar metrik & jalur langsung aktif.
      selectWaypoint(_waypoints[3], focusCamera: true);
    } else {
      _cameraFocusNonce++;
      notifyListeners();
    }
  }

  /// Berpindah antara tampilan awal Beranda (Home) dan Dashboard Peta A*.
  void setTab(AppViewTab tab, {bool enableObstacleMode = false}) {
    _currentTab = tab;
    if (enableObstacleMode) {
      _isEditObstaclesMode = true;
    }
    if (tab == AppViewTab.mapDashboard) {
      _cameraFocusNonce++;
    }
    notifyListeners();
  }

  /// Memilih kategori filter pada beranda awal.
  void setHomeCategoryFilter(WaypointCategory? category) {
    if (_homeCategoryFilter == category) {
      _homeCategoryFilter = null;
    } else {
      _homeCategoryFilter = category;
    }
    notifyListeners();
  }

  /// Membuka Dashboard Peta langsung menuju sebuah waypoint dan menjalankan A*.
  void openWaypointInMap(Waypoint waypoint) {
    _currentTab = AppViewTab.mapDashboard;
    selectWaypoint(waypoint, focusCamera: true);
  }

  /// Mengacak ulang jaringan jalan, lalu lintas, dan lokasi tujuan.
  void regenerateMap() {
    final seed = DateTime.now().microsecondsSinceEpoch & 0x7FFFFFFF;
    _initializeScenario(seed: seed, autoSelect: true);
  }

  /// Mengembalikan posisi pengendara ke Hub Pusat awal.
  void resetToHub() {
    _riderOriginNodeId = _initialOriginNodeId;
    _isFollowingRider = true;
    rideProgress.value = 0.0;
    if (_selectedWaypoint != null) {
      _runSearchTo(_selectedWaypoint!, focusCamera: true);
    } else {
      _activeResult = null;
      _phase = RidePhase.idle;
      searchProgress.value = 0.0;
      _cameraFocusNonce++;
      notifyListeners();
    }
  }

  /// Meminta kamera peta memfokuskan tampilan ke rute atau posisi rider aktif.
  void requestCameraFocus() {
    _cameraFocusNonce++;
    notifyListeners();
  }

  /// Mengatur mode kamera auto-follow rider ala Google Maps.
  void setFollowingRider(bool value) {
    if (_isFollowingRider == value) return;
    _isFollowingRider = value;
    notifyListeners();
  }

  /// Mengaktifkan kembali auto-follow dan memusatkan kamera ke rider/rute.
  void recenterOnRider() {
    _isFollowingRider = true;
    _cameraFocusNonce++;
    notifyListeners();
  }

  /// Mengubah tema antara terang dan gelap.
  void toggleThemeMode() {
    _themeMode = _themeMode == ThemeMode.light
        ? ThemeMode.dark
        : ThemeMode.light;
    notifyListeners();
  }

  /// Mengubah kecepatan animasi simulasi perjalanan.
  void setSimulationSpeed(SimulationSpeed speed) {
    if (_simulationSpeed == speed) return;
    _simulationSpeed = speed;
    notifyListeners();
  }

  /// Mengaktifkan atau menonaktifkan mode ubah hambatan ruas garis jalan.
  void toggleEditObstaclesMode() {
    _isEditObstaclesMode = !_isEditObstaclesMode;
    notifyListeners();
  }

  /// Menampilkan atau menyembunyikan visualisasi cabang evaluasi A*.
  void toggleSearchOverlay() {
    _showSearchOverlay = !_showSearchOverlay;
    notifyListeners();
  }

  /// Memilih waypoint dan langsung menjalankan pencarian rute A*.
  void selectWaypoint(Waypoint waypoint, {bool focusCamera = false}) {
    _selectedWaypoint = waypoint;
    if (!waypoint.isCustomPin) {
      _customWaypoint = null;
    }
    if (focusCamera) {
      _isFollowingRider = true;
    }
    _runSearchTo(waypoint, focusCamera: focusCamera);
  }

  /// Menangani sentuhan/ketukan di koordinat dunia peta vektor (tanpa grid).
  void handleMapTap(Offset worldPos) {
    // 1. Cek ketukan pada salah satu pin waypoint (radius ramah sentuh).
    Waypoint? hitWaypoint;
    double bestWpDist = 44.0;
    for (final wp in _waypoints) {
      final d = (worldPos - wp.position).distance;
      if (d <= bestWpDist) {
        bestWpDist = d;
        hitWaypoint = wp;
      }
    }
    if (hitWaypoint != null) {
      selectWaypoint(hitWaypoint);
      return;
    }

    // 2. Jika Mode Edit Hambatan aktif, deteksi ruas garis jalan terdekat untuk diubah kondisinya.
    if (_isEditObstaclesMode) {
      RoadEdge? hitEdge;
      double bestEdgeDist = 28.0;
      for (final edge in _map.edges) {
        final fromNode = _map.nodeById(edge.fromNodeId);
        final toNode = _map.nodeById(edge.toNodeId);
        if (fromNode == null || toNode == null) continue;
        final d = edge.distanceToPoint(
          worldPos,
          fromNode.position,
          toNode.position,
        );
        if (d <= bestEdgeDist) {
          bestEdgeDist = d;
          hitEdge = edge;
        }
      }
      if (hitEdge != null) {
        _cycleEdgeTraffic(hitEdge);
        return;
      }
    }

    // 3. Jika mengetuk persimpangan jalan lain, jadikan tujuan kustom & cari rute A*.
    RoadNode? hitNode;
    double bestNodeDist = 38.0;
    for (final node in _map.nodes) {
      if (node.id == _riderOriginNodeId) continue;
      final d = (worldPos - node.position).distance;
      if (d <= bestNodeDist) {
        bestNodeDist = d;
        hitNode = node;
      }
    }

    if (hitNode != null) {
      final nodeLabel =
          hitNode.label ??
          'Simpul Jalan (${hitNode.position.dx.round()}, ${hitNode.position.dy.round()})';
      final custom = Waypoint(
        id: 'wp_custom_${hitNode.id}',
        name: nodeLabel,
        district: 'Titik Persimpangan Pilihan',
        nodeId: hitNode.id,
        position: hitNode.position,
        category: WaypointCategory.custom,
        trafficBadge: TrafficBadge.sedang,
        accentColor: const Color(0xFFEC4899),
        isCustomPin: true,
      );
      _customWaypoint = custom;
      selectWaypoint(custom);
    }
  }

  void _cycleEdgeTraffic(RoadEdge edge) {
    if (_phase == RidePhase.riding) return;

    final nextTraffic = switch (edge.traffic) {
      RoadTraffic.lancar => RoadTraffic.padat,
      RoadTraffic.sedang => RoadTraffic.padat,
      RoadTraffic.padat => RoadTraffic.blocked,
      RoadTraffic.blocked => RoadTraffic.lancar,
    };

    _map = _map.withUpdatedEdge(edge.copyWith(traffic: nextTraffic));
    if (_selectedWaypoint != null) {
      _runSearchTo(_selectedWaypoint!);
    } else {
      notifyListeners();
    }
  }

  void _runSearchTo(Waypoint target, {bool focusCamera = false}) {
    rideProgress.value = 0.0;
    searchProgress.value = 0.0;

    final result = _pathfinder.findPath(
      map: _map,
      originNodeId: _riderOriginNodeId,
      destinationNodeId: target.nodeId,
    );

    _activeResult = result;
    _phase = result.found ? RidePhase.searchingPath : RidePhase.idle;
    _searchTriggerId++;
    if (focusCamera) {
      _cameraFocusNonce++;
    }
    notifyListeners();
  }

  /// Dipanggil kanvas peta ketika animasi penelusuran garis A* selesai.
  void onSearchAnimationCompleted() {
    if (_phase != RidePhase.searchingPath) return;
    searchProgress.value = 1.0;
    _phase = (_activeResult?.found ?? false)
        ? RidePhase.routeReady
        : RidePhase.idle;
    notifyListeners();
  }

  /// Memulai, melanjutkan, atau mengulangi perjalanan rider di sepanjang garis A*.
  void startOrResumeRide() {
    final result = _activeResult;
    if (result == null || !result.found || result.polylinePoints.length < 2) {
      return;
    }

    if (_phase == RidePhase.searchingPath) {
      searchProgress.value = 1.0;
      _isFollowingRider = true;
      _phase = RidePhase.riding;
      _rideActionNonce++;
      notifyListeners();
      return;
    }

    if (_phase == RidePhase.arrived) {
      _riderOriginNodeId = result.originNodeId;
      rideProgress.value = 0.0;
      _isFollowingRider = true;
      _phase = RidePhase.riding;
      _rideActionNonce++;
      notifyListeners();
      return;
    }

    if (_phase == RidePhase.routeReady || _phase == RidePhase.paused) {
      _isFollowingRider = true;
      _phase = RidePhase.riding;
      _rideActionNonce++;
      notifyListeners();
    }
  }

  /// Menjeda animasi perjalanan rider sementara.
  void pauseRide() {
    if (_phase != RidePhase.riding) return;
    _phase = RidePhase.paused;
    _rideActionNonce++;
    notifyListeners();
  }

  /// Dipanggil saat pengendara tiba di akhir garis rute A*.
  void onRideCompleted() {
    if (_phase != RidePhase.riding) return;
    rideProgress.value = 1.0;
    _phase = RidePhase.arrived;

    final result = _activeResult;
    final dest = _selectedWaypoint;
    if (result != null && result.found) {
      _completedDistanceKm += result.metrics.totalDistanceKm;
      _completedRidesCount++;
      if (dest != null) {
        _history.insert(
          0,
          RideHistoryEntry(
            destinationName: dest.name,
            distanceKm: result.metrics.totalDistanceKm,
            evaluatedBranches: result.metrics.evaluatedBranches,
            searchDurationMs: result.metrics.searchDurationMs,
            completedAt: DateTime.now(),
            originNodeId: result.originNodeId,
            destinationNodeId: result.destinationNodeId,
          ),
        );
        if (_history.length > 8) {
          _history.removeLast();
        }
      }
      _riderOriginNodeId = result.destinationNodeId;
    }

    notifyListeners();
  }

  /// Menghitung jarak garis lurus (km) dari posisi rider saat ini ke sebuah waypoint.
  double straightLineDistanceKm(Waypoint waypoint) {
    final d = (waypoint.position - riderOriginPosition).distance;
    return _map.unitsToKm(d);
  }

  @override
  void dispose() {
    searchProgress.dispose();
    rideProgress.dispose();
    super.dispose();
  }
}
