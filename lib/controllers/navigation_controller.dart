import 'dart:async';
import 'dart:convert';

import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import '../engine/astar_pathfinder.dart';
import '../engine/dynamic_astar_graph.dart';
import '../engine/map_generator.dart';
import '../engine/pdf_astar_solver.dart';
import '../models/astar_result.dart';
import '../models/ride_state.dart';
import '../models/road_network.dart';
import '../models/waypoint.dart';
import '../services/history_storage.dart';
import '../services/osrm_route_service.dart';

/// Pengendali utama navigasi, transisi antar 5 tab tampilan (Beranda, Cari,
/// Peta A*, Riwayat/Save, Settings), algoritma A* peta Kota & Kab. Serang,
/// serta pelacakan rider simulasi 60fps.
class NavigationController extends ChangeNotifier {
  NavigationController({
    MapGenerator? mapGenerator,
    AStarPathfinder? pathfinder,
    PdfAStarSolver? pdfSolver,
    HistoryStorage? storage,
    OsrmRouteService? osrmService,
    AppViewTab initialTab = AppViewTab.home,
    bool autoSelectInitialRoute = true,
  }) : _mapGenerator = mapGenerator ?? const MapGenerator(),
       _pathfinder = pathfinder ?? const AStarPathfinder(),
       _pdfSolution = (pdfSolver ?? const PdfAStarSolver()).solve(),
       _storage = storage ?? HistoryStorage.platform(),
       _osrmService =
           osrmService ?? OsrmRouteService(enabled: !_isRunningInTest()),
       _currentTab = initialTab {
    _initializeScenario(seed: 202604, autoSelect: autoSelectInitialRoute);
    _seedInitialHistory();
    _hydrationFuture = _loadPersistedHistory();
  }

  static bool _isRunningInTest() {
    try {
      return WidgetsBinding.instance.runtimeType.toString().contains('Test');
    } catch (_) {
      return true;
    }
  }

  static const String _storageKey = 'riding_time_history_payload_v1';

  final MapGenerator _mapGenerator;
  final AStarPathfinder _pathfinder;
  final DynamicAStarGraphBuilder _dynamicGraphBuilder =
      const DynamicAStarGraphBuilder();
  final PdfAStarSolution _pdfSolution;
  final HistoryStorage _storage;
  final OsrmRouteService _osrmService;
  late final Future<void> _hydrationFuture;
  bool _userMutatedHistory = false;
  bool _disposed = false;

  /// Selesai saat pemuatan awal riwayat tersimpan dari penyimpanan lokal tuntas.
  Future<void> get storageReady => _hydrationFuture;

  DynamicAStarGraph? _cachedDynamicGraph;
  String? _cachedGraphKey;

  late RoadNetworkMap _map;
  late String _initialOriginNodeId;
  late String _riderOriginNodeId;
  late List<Waypoint> _waypoints;

  AppViewTab _currentTab;
  MapViewMode _mapViewMode = MapViewMode.cityMap;
  WaypointCategory? _homeCategoryFilter;
  String _searchQuery = '';
  WaypointCategory? _searchCategoryFilter;
  TrafficBadge? _searchTrafficFilter;

  Waypoint? _customWaypoint;
  Waypoint? _selectedWaypoint;
  AStarResult? _activeResult;

  RidePhase _phase = RidePhase.idle;
  ThemeMode _themeMode = ThemeMode.light;
  SimulationSpeed _simulationSpeed = SimulationSpeed.x1;
  SearchSpeed _searchSpeed = SearchSpeed.slow;
  bool _isEditObstaclesMode = false;
  bool _isNoObstaclesMode = false;
  Map<String, RoadTraffic> _savedTrafficSnapshot = const {};
  bool _showSearchOverlay = true;
  bool _showFormulaPanel = true;
  bool _notificationsEnabled = true;
  bool _isFollowingRider = true;

  double _completedDistanceKm = 0.0;
  int _completedRidesCount = 0;
  int _historySeq = 2605;
  final List<RideHistoryEntry> _history = <RideHistoryEntry>[];
  final Set<String> _savedWaypointIds = <String>{};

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
  PdfAStarSolution get pdfAStarSolution => _pdfSolution;

  /// Graf A* dinamis (topologi, bobot ruas jalan, dan jumlah halaman) yang
  /// selalu berubah mengikuti asal, tujuan, dan kondisi jalan aktif.
  DynamicAStarGraph get activeDynamicGraph {
    final res = _activeResult;
    final target =
        _selectedWaypoint ?? (_waypoints.isNotEmpty ? _waypoints.first : null);
    final effectiveOriginId = (res != null && res.found)
        ? res.originNodeId
        : _riderOriginNodeId;
    final effectiveDestId = (res != null && res.found)
        ? res.destinationNodeId
        : (target?.nodeId ?? _riderOriginNodeId);
    final destName =
        target?.name ??
        _map.nodeById(effectiveDestId)?.label ??
        'Goal State Aktif';
    final destDistrict = target?.district ?? 'Kota & Kab. Serang';
    final originName =
        _map.nodeById(effectiveOriginId)?.label ?? 'Alun-Alun Kota Serang';
    final key =
        '$effectiveOriginId->$effectiveDestId#$_searchTriggerId#${res?.metrics.weightedCost.toStringAsFixed(2) ?? "none"}#$_isNoObstaclesMode';

    if (_cachedDynamicGraph != null && _cachedGraphKey == key) {
      return _cachedDynamicGraph!;
    }
    _cachedGraphKey = key;
    _cachedDynamicGraph = _dynamicGraphBuilder.build(
      map: _map,
      result: res,
      originNodeId: effectiveOriginId,
      destinationNodeId: effectiveDestId,
      originName: originName,
      destinationName: destName,
      destinationDistrict: destDistrict,
    );
    return _cachedDynamicGraph!;
  }
  String get initialOriginNodeId => _initialOriginNodeId;
  String get riderOriginNodeId => _riderOriginNodeId;
  LatLng get riderOriginPosition =>
      _map.nodeById(_riderOriginNodeId)?.position ?? SerangGeoBounds.center;
  List<Waypoint> get waypoints => List.unmodifiable(_waypoints);
  Waypoint? get customWaypoint => _customWaypoint;
  Waypoint? get selectedWaypoint => _selectedWaypoint;
  AStarResult? get activeResult => _activeResult;
  AppViewTab get currentTab => _currentTab;
  MapViewMode get mapViewMode => _mapViewMode;
  WaypointCategory? get homeCategoryFilter => _homeCategoryFilter;
  String get searchQuery => _searchQuery;
  WaypointCategory? get searchCategoryFilter => _searchCategoryFilter;
  TrafficBadge? get searchTrafficFilter => _searchTrafficFilter;
  RidePhase get phase => _phase;
  ThemeMode get themeMode => _themeMode;
  bool get isDarkMode => _themeMode == ThemeMode.dark;
  SimulationSpeed get simulationSpeed => _simulationSpeed;
  SearchSpeed get searchSpeed => _searchSpeed;
  bool get isEditObstaclesMode => _isEditObstaclesMode;
  bool get isNoObstaclesMode => _isNoObstaclesMode;
  bool get showSearchOverlay => _showSearchOverlay;
  bool get showFormulaPanel => _showFormulaPanel;
  bool get notificationsEnabled => _notificationsEnabled;
  bool get isFollowingRider => _isFollowingRider;
  int get searchTriggerId => _searchTriggerId;
  int get rideActionNonce => _rideActionNonce;
  int get cameraFocusNonce => _cameraFocusNonce;
  RiderProfile get rider => defaultRider;
  List<RideHistoryEntry> get history => List.unmodifiable(_history);
  Set<String> get savedWaypointIds => Set.unmodifiable(_savedWaypointIds);

  bool isWaypointSaved(String waypointId) =>
      _savedWaypointIds.contains(waypointId);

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

  /// Daftar waypoint terfilter untuk halaman Pencarian (Search).
  List<Waypoint> get filteredSearchWaypoints {
    final q = _searchQuery.trim().toLowerCase();
    return _waypoints.where((wp) {
      if (_searchCategoryFilter != null &&
          wp.category != _searchCategoryFilter) {
        return false;
      }
      if (_searchTrafficFilter != null &&
          wp.trafficBadge != _searchTrafficFilter) {
        return false;
      }
      if (q.isEmpty) return true;
      return wp.name.toLowerCase().contains(q) ||
          wp.district.toLowerCase().contains(q) ||
          wp.categoryLabel.toLowerCase().contains(q) ||
          wp.trafficLabel.toLowerCase().contains(q);
    }).toList(growable: false);
  }

  /// Total jarak sebenarnya (km) dari rute optimal A* yang sedang aktif/dipilih.
  /// Digunakan oleh indikator "Total Jarak" pada bilah atas & ringkasan beranda
  /// agar selalu 100% sinkron dengan hasil pencarian A*.
  double get activeRouteDistanceKm {
    final res = _activeResult;
    if (res == null || !res.found) return 0.0;
    return res.metrics.totalDistanceKm;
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

  /// Instruksi manuver berikutnya untuk ditampilkan sebagai pratinjau HUD.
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
        return 'Tiba di Goal State';
    }
  }

  /// Langkah evaluasi A* yang sedang aktif pada frame animasi pencarian.
  AStarStep? get liveSearchStep {
    final res = _activeResult;
    if (res == null || res.steps.isEmpty) return null;
    if (_phase != RidePhase.searchingPath) {
      return res.steps.last;
    }
    final waveFrac = (searchProgress.value / 0.80).clamp(0.0, 1.0);
    final stepIdx = (waveFrac * (res.steps.length - 1)).round().clamp(
      0,
      res.steps.length - 1,
    );
    return res.steps[stepIdx];
  }

  /// Indeks 1-based langkah A* yang sedang dievaluasi pada animasi peta kota.
  int get liveSearchStepNumber {
    final res = _activeResult;
    if (res == null || res.steps.isEmpty) return 0;
    if (_phase != RidePhase.searchingPath) return res.steps.length;
    final waveFrac = (searchProgress.value / 0.80).clamp(0.0, 1.0);
    return (waveFrac * (res.steps.length - 1)).round().clamp(
          0,
          res.steps.length - 1,
        ) +
        1;
  }

  /// Jumlah cabang/persimpangan yang sedang dievaluasi pada frame animasi saat ini.
  int get liveEvaluatedBranchesCount {
    final res = _activeResult;
    if (res == null) return 0;
    if (_phase != RidePhase.searchingPath) {
      return res.metrics.evaluatedBranches;
    }
    return liveSearchStep?.evaluatedCount ?? 0;
  }

  void _initializeScenario({int? seed, bool autoSelect = true}) {
    final scenario = _mapGenerator.generate(seed: seed);
    _savedTrafficSnapshot = {
      for (final edge in scenario.map.edges) edge.id: edge.traffic,
    };
    _map = _isNoObstaclesMode
        ? _buildCleanTrafficMap(scenario.map)
        : scenario.map;
    _applyCachedOsrmGeometries();
    _initialOriginNodeId = scenario.initialOriginNodeId;
    _riderOriginNodeId = scenario.initialOriginNodeId;
    _waypoints = _isNoObstaclesMode
        ? _recomputeWaypointBadges(scenario.waypoints, _map)
        : scenario.waypoints;
    _customWaypoint = null;
    _selectedWaypoint = null;
    _activeResult = null;
    _cachedDynamicGraph = null;
    _cachedGraphKey = null;
    _phase = RidePhase.idle;
    searchProgress.value = 0.0;
    rideProgress.value = 0.0;

    if (autoSelect && _waypoints.isNotEmpty) {
      selectWaypoint(_waypoints.first, focusCamera: true);
    } else {
      _cameraFocusNonce++;
      notifyListeners();
    }
  }

  RoadNetworkMap _buildCleanTrafficMap(RoadNetworkMap source) {
    return RoadNetworkMap(
      center: source.center,
      southWestBound: source.southWestBound,
      northEastBound: source.northEastBound,
      nodes: source.nodes,
      edges: [
        for (final e in source.edges) e.copyWith(traffic: RoadTraffic.lancar),
      ],
    );
  }

  List<Waypoint> _recomputeWaypointBadges(
    List<Waypoint> sourceWaypoints,
    RoadNetworkMap currentMap,
  ) {
    return sourceWaypoints
        .map((wp) {
          final connected = currentMap.edgesFrom(wp.nodeId);
          int score = 0;
          int count = 0;
          for (final e in connected) {
            if (!e.isTraversable) continue;
            count++;
            score += switch (e.traffic) {
              RoadTraffic.lancar => 0,
              RoadTraffic.sedang => 1,
              RoadTraffic.padat => 2,
              RoadTraffic.blocked => 3,
            };
          }
          final badge = count == 0
              ? TrafficBadge.lancar
              : (score / count) >= 1.15
              ? TrafficBadge.padat
              : (score / count) >= 0.55
              ? TrafficBadge.sedang
              : TrafficBadge.lancar;
          return Waypoint(
            id: wp.id,
            name: wp.name,
            district: wp.district,
            nodeId: wp.nodeId,
            position: wp.position,
            category: wp.category,
            trafficBadge: badge,
            accentColor: wp.accentColor,
            isCustomPin: wp.isCustomPin,
          );
        })
        .toList(growable: false);
  }

  void _seedInitialHistory() {
    if (_history.isNotEmpty) return;
    final now = DateTime.now();

    // Riwayat & rute tersimpan awal berbasis jaringan jalan nyata Kota & Kab. Serang.
    if (_waypoints.length >= 4) {
      final wpCiruas = _waypoints[0];
      final wpPakupatan = _waypoints[1];
      final wpKramatwatu = _waypoints[2];
      final wpAnyer = _waypoints[3];
      _savedWaypointIds.add(wpAnyer.id);

      final sampleGraph = _pathfinder.findPath(
        map: _map,
        originNodeId: _initialOriginNodeId,
        destinationNodeId: wpKramatwatu.nodeId,
      );
      final sampleLastStep = sampleGraph.steps.isNotEmpty
          ? sampleGraph.steps.last
          : null;

      _history.addAll([
        RideHistoryEntry(
          idCode: 'AST-2605',
          originLabel: 'Alun-Alun Kota Serang',
          destinationName: 'Graf A* · ${wpKramatwatu.name}',
          subtitle: 'Alun-Alun Kota Serang → ${wpKramatwatu.name} · Haversine A*',
          distanceKm: sampleGraph.found
              ? sampleGraph.metrics.totalDistanceKm
              : straightLineDistanceKm(wpKramatwatu) * 1.18,
          estimatedMinutes: sampleGraph.found
              ? sampleGraph.metrics.estimatedMinutes
              : 14.0,
          evaluatedBranches: sampleGraph.metrics.evaluatedBranches,
          searchDurationMs: sampleGraph.metrics.searchDurationMs,
          completedAt: now.subtract(const Duration(hours: 2)),
          originNodeId: _initialOriginNodeId,
          destinationNodeId: wpKramatwatu.nodeId,
          status: HistoryEntryStatus.grafAStar,
          waypointId: wpKramatwatu.id,
          formulaSummary: sampleLastStep != null
              ? 'g=${sampleLastStep.gScore.toStringAsFixed(2)} · h=${sampleLastStep.hScore.toStringAsFixed(2)} · f=${sampleLastStep.fScore.toStringAsFixed(2)} km'
              : 'f(n) = g(n) + h(n) · Graf A* Dinamis',
          isAStarGraph: true,
        ),
        RideHistoryEntry(
          idCode: 'RT-2604',
          originLabel: 'Alun-Alun Kota Serang',
          destinationName: wpAnyer.name,
          subtitle: 'Alun-Alun Kota Serang → ${wpAnyer.name} · ${wpAnyer.district}',
          distanceKm: straightLineDistanceKm(wpAnyer) * 1.22,
          estimatedMinutes: 46.0,
          evaluatedBranches: 18,
          searchDurationMs: 0.72,
          completedAt: now.subtract(const Duration(days: 1)),
          originNodeId: _initialOriginNodeId,
          destinationNodeId: wpAnyer.nodeId,
          status: HistoryEntryStatus.tersimpan,
          waypointId: wpAnyer.id,
          formulaSummary: 'f(n) = g(n) + h(n) · Goal State Favorit',
        ),
        RideHistoryEntry(
          idCode: 'RT-2603',
          originLabel: 'Alun-Alun Kota Serang',
          destinationName: wpCiruas.name,
          subtitle: 'Alun-Alun Kota Serang → ${wpCiruas.name} · ${wpCiruas.district}',
          distanceKm: straightLineDistanceKm(wpCiruas) * 1.16,
          estimatedMinutes: 16.0,
          evaluatedBranches: 14,
          searchDurationMs: 0.58,
          completedAt: now.subtract(const Duration(days: 3)),
          originNodeId: _initialOriginNodeId,
          destinationNodeId: wpCiruas.nodeId,
          status: HistoryEntryStatus.selesai,
          waypointId: wpCiruas.id,
          formulaSummary: 'f(n) = g(n) + h(n) · Koridor Timur Serang',
        ),
        RideHistoryEntry(
          idCode: 'RT-2602',
          originLabel: 'Alun-Alun Kota Serang',
          destinationName: wpPakupatan.name,
          subtitle: 'Alun-Alun Kota Serang → ${wpPakupatan.name} · ${wpPakupatan.district}',
          distanceKm: straightLineDistanceKm(wpPakupatan) * 1.15,
          estimatedMinutes: 10.0,
          evaluatedBranches: 11,
          searchDurationMs: 0.45,
          completedAt: now.subtract(const Duration(days: 5)),
          originNodeId: _initialOriginNodeId,
          destinationNodeId: wpPakupatan.nodeId,
          status: HistoryEntryStatus.selesai,
          waypointId: wpPakupatan.id,
          formulaSummary: 'f(n) = g(n) + h(n) · Koridor Transit',
        ),
      ]);
    }
  }

  /// Berpindah antar 5 tab tampilan utama.
  void setTab(AppViewTab tab, {bool enableObstacleMode = false}) {
    _currentTab = tab;
    if (enableObstacleMode) {
      _isEditObstaclesMode = true;
      _mapViewMode = MapViewMode.cityMap;
    }
    if (tab == AppViewTab.mapDashboard) {
      _cameraFocusNonce++;
    }
    notifyListeners();
  }

  /// Berpindah antara mode Peta Kota dan mode Graf A* (Titik U -> Titik O).
  void setMapViewMode(MapViewMode mode) {
    if (_mapViewMode == mode) return;
    _mapViewMode = mode;
    if (mode == MapViewMode.cityMap) {
      _cameraFocusNonce++;
    }
    notifyListeners();
  }

  /// Membuka halaman Peta langsung pada mode Graf A* Titik U -> Titik O.
  void openAStarUOGraph() {
    _mapViewMode = MapViewMode.astarGraphUO;
    _currentTab = AppViewTab.mapDashboard;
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

  /// Memperbarui kata kunci pencarian pada halaman Cari.
  void setSearchQuery(String query) {
    if (_searchQuery == query) return;
    _searchQuery = query;
    notifyListeners();
  }

  /// Memilih filter kategori pada halaman Cari.
  void setSearchCategoryFilter(WaypointCategory? category) {
    _searchCategoryFilter = _searchCategoryFilter == category ? null : category;
    notifyListeners();
  }

  /// Memilih filter kepadatan lalu lintas pada halaman Cari.
  void setSearchTrafficFilter(TrafficBadge? badge) {
    _searchTrafficFilter = _searchTrafficFilter == badge ? null : badge;
    notifyListeners();
  }

  /// Mereset semua filter pencarian.
  void clearSearchFilters() {
    _searchQuery = '';
    _searchCategoryFilter = null;
    _searchTrafficFilter = null;
    notifyListeners();
  }

  Future<void> _loadPersistedHistory() async {
    unawaited(_hydratePersistedOsrmCache());
    try {
      final raw = await _storage.read(_storageKey);
      if (_disposed || _userMutatedHistory || raw == null || raw.isEmpty) {
        return;
      }
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) return;
      if (decoded['initialized'] != true) return;

      final rawHistory = decoded['history'];
      final loadedEntries = <RideHistoryEntry>[];
      if (rawHistory is List) {
        for (final item in rawHistory) {
          if (item is Map<String, dynamic>) {
            loadedEntries.add(RideHistoryEntry.fromJson(item));
          } else if (item is Map) {
            loadedEntries.add(
              RideHistoryEntry.fromJson(
                item.map((k, v) => MapEntry(k.toString(), v)),
              ),
            );
          }
        }
      }

      final rawSaved = decoded['savedWaypointIds'];
      final loadedSaved = <String>{};
      if (rawSaved is List) {
        for (final id in rawSaved) {
          if (id != null) loadedSaved.add(id.toString());
        }
      }

      _history
        ..clear()
        ..addAll(loadedEntries);
      _savedWaypointIds
        ..clear()
        ..addAll(loadedSaved);
      final savedSeq = (decoded['historySeq'] as num?)?.toInt();
      if (savedSeq != null && savedSeq > 0) {
        _historySeq = savedSeq;
      }
      final savedRides = (decoded['completedRidesCount'] as num?)?.toInt();
      if (savedRides != null && savedRides >= 0) {
        _completedRidesCount = savedRides;
      }
      final savedDist = (decoded['completedDistanceKm'] as num?)?.toDouble();
      if (savedDist != null && savedDist >= 0.0) {
        _completedDistanceKm = savedDist;
      }

      final savedTheme = decoded['themeMode']?.toString();
      if (savedTheme == ThemeMode.dark.name) {
        _themeMode = ThemeMode.dark;
      } else if (savedTheme == ThemeMode.light.name) {
        _themeMode = ThemeMode.light;
      }

      // Pulihkan posisi terakhir pengendara & status tiba di Goal State agar saat APK
      // ditutup/dibuka kembali, pengendara tetap menetap di tujuan terakhir (tidak reset ke Alun-Alun).
      final savedOriginId = decoded['riderOriginNodeId']?.toString();
      final savedLastPhase = decoded['lastPhase']?.toString();
      final savedRouteOriginId = decoded['lastRouteOriginNodeId']?.toString();
      final savedRouteDestId = decoded['lastRouteDestinationNodeId']?.toString();
      final savedWpId = decoded['selectedWaypointId']?.toString();

      if (savedOriginId != null && _map.nodeById(savedOriginId) != null) {
        _riderOriginNodeId = savedOriginId;
      }

      Waypoint? findSavedWaypoint(String? wpId, String? nodeId) {
        for (final wp in _waypoints) {
          if ((wpId != null && wp.id == wpId) ||
              (nodeId != null && wp.nodeId == nodeId)) {
            return wp;
          }
        }
        if (nodeId != null) {
          final node = _map.nodeById(nodeId);
          if (node != null) {
            return Waypoint(
              id: wpId ?? 'wp_custom_${node.id}',
              name: node.label ?? node.id,
              district: node.district ?? 'Kota & Kab. Serang',
              nodeId: node.id,
              position: node.position,
              category: WaypointCategory.custom,
              trafficBadge: TrafficBadge.lancar,
              accentColor: const Color(0xFF014BAA),
              isCustomPin: true,
            );
          }
        }
        return null;
      }

      if (savedLastPhase == RidePhase.arrived.name &&
          savedRouteOriginId != null &&
          savedRouteDestId != null &&
          _map.nodeById(savedRouteOriginId) != null &&
          _map.nodeById(savedRouteDestId) != null) {
        final targetWp = findSavedWaypoint(savedWpId, savedRouteDestId);
        if (targetWp != null) {
          _selectedWaypoint = targetWp;
          if (targetWp.isCustomPin) _customWaypoint = targetWp;
        }
        _riderOriginNodeId = savedRouteDestId;
        _activeResult = _pathfinder.findPath(
          map: _map,
          originNodeId: savedRouteOriginId,
          destinationNodeId: savedRouteDestId,
        );
        _phase = RidePhase.arrived;
        searchProgress.value = 1.0;
        rideProgress.value = 1.0;
        _isFollowingRider = false;
        _cachedDynamicGraph = null;
        _cachedGraphKey = null;
        _cameraFocusNonce++;
      } else if (savedOriginId != null &&
          _map.nodeById(savedOriginId) != null &&
          savedOriginId != _initialOriginNodeId) {
        final targetWp = findSavedWaypoint(savedWpId, savedRouteDestId);
        if (targetWp != null && targetWp.nodeId != _riderOriginNodeId) {
          _selectedWaypoint = targetWp;
          if (targetWp.isCustomPin) _customWaypoint = targetWp;
          _activeResult = _pathfinder.findPath(
            map: _map,
            originNodeId: _riderOriginNodeId,
            destinationNodeId: targetWp.nodeId,
          );
          _phase = (_activeResult?.found ?? false)
              ? RidePhase.routeReady
              : RidePhase.idle;
          searchProgress.value = 1.0;
          rideProgress.value = 0.0;
        } else {
          final originWp = findSavedWaypoint(savedWpId, _riderOriginNodeId);
          if (originWp != null) {
            _selectedWaypoint = originWp;
          }
          _activeResult = null;
          _phase = RidePhase.idle;
          searchProgress.value = 1.0;
          rideProgress.value = 0.0;
        }
        _cachedDynamicGraph = null;
        _cachedGraphKey = null;
        _cameraFocusNonce++;
      }

      if (!_disposed) {
        notifyListeners();
      }
    } catch (_) {
      // Pertahankan riwayat sesi jika data lokal tidak tersedia atau rusak.
    }
  }

  Future<void> _persistHistory() async {
    try {
      final payload = <String, dynamic>{
        'initialized': true,
        'historySeq': _historySeq,
        'completedRidesCount': _completedRidesCount,
        'completedDistanceKm': _completedDistanceKm,
        'riderOriginNodeId': _riderOriginNodeId,
        'selectedWaypointId': _selectedWaypoint?.id,
        'lastRouteOriginNodeId': _activeResult?.originNodeId,
        'lastRouteDestinationNodeId': _activeResult?.destinationNodeId,
        'lastPhase': _phase.name,
        'themeMode': _themeMode.name,
        'savedWaypointIds': _savedWaypointIds.toList(growable: false),
        'history': [for (final entry in _history) entry.toJson()],
      };
      await _storage.write(_storageKey, jsonEncode(payload));
    } catch (_) {
      // Abaikan kegagalan I/O lokal agar navigasi tetap responsif.
    }
  }

  /// Menghapus beberapa catatan riwayat sekaligus (multi-select) dan menyimpan permanen.
  int deleteHistoryEntries(List<RideHistoryEntry> entries) {
    if (entries.isEmpty) return 0;
    final before = _history.length;
    for (final entry in entries) {
      _history.removeWhere((item) => item.isSameRecord(entry));
      if (entry.status == HistoryEntryStatus.tersimpan &&
          entry.waypointId != null) {
        final stillSaved = _history.any(
          (item) =>
              item.status == HistoryEntryStatus.tersimpan &&
              item.waypointId == entry.waypointId,
        );
        if (!stillSaved) {
          _savedWaypointIds.remove(entry.waypointId);
        }
      }
    }
    final removed = before - _history.length;
    if (removed > 0) {
      _userMutatedHistory = true;
      unawaited(_persistHistory());
      notifyListeners();
    }
    return removed;
  }

  /// Menghapus satu catatan riwayat dan menyimpan perubahan secara permanen.
  /// Mengembalikan indeks posisi sebelum dihapus (atau -1 jika tidak ditemukan).
  int deleteHistoryEntry(RideHistoryEntry entry) {
    final idx = _history.indexWhere((item) => item.isSameRecord(entry));
    if (idx < 0) return -1;

    _history.removeAt(idx);
    if (entry.status == HistoryEntryStatus.tersimpan &&
        entry.waypointId != null) {
      final stillSaved = _history.any(
        (item) =>
            item.status == HistoryEntryStatus.tersimpan &&
            item.waypointId == entry.waypointId,
      );
      if (!stillSaved) {
        _savedWaypointIds.remove(entry.waypointId);
      }
    }
    _userMutatedHistory = true;
    unawaited(_persistHistory());
    notifyListeners();
    return idx;
  }

  /// Mengembalikan satu entri riwayat yang baru dihapus (untuk aksi Urungkan).
  void restoreHistoryEntry(RideHistoryEntry entry, {int index = 0}) {
    if (_history.any((item) => item.isSameRecord(entry))) return;
    final safeIdx = index.clamp(0, _history.length);
    _history.insert(safeIdx, entry);
    if (entry.status == HistoryEntryStatus.tersimpan &&
        entry.waypointId != null) {
      _savedWaypointIds.add(entry.waypointId!);
    }
    _userMutatedHistory = true;
    unawaited(_persistHistory());
    notifyListeners();
  }

  /// Menghapus riwayat penjelajahan secara permanen.
  /// Jika [keepSaved] true, rute berstatus Tersimpan tetap dipertahankan.
  int clearHistory({bool keepSaved = false}) {
    final before = _history.length;
    if (keepSaved) {
      _history.removeWhere(
        (entry) => entry.status != HistoryEntryStatus.tersimpan,
      );
    } else {
      _history.clear();
      _savedWaypointIds.clear();
    }
    final removed = before - _history.length;
    _userMutatedHistory = true;
    unawaited(_persistHistory());
    notifyListeners();
    return removed;
  }

  /// Menyimpan atau menghapus simpanan sebuah waypoint ke daftar Riwayat / Save.
  /// Mengembalikan `true` jika kini tersimpan, atau `false` jika dihapus dari simpanan.
  bool toggleSaveWaypoint(Waypoint wp) {
    final bool nowSaved;
    if (_savedWaypointIds.contains(wp.id)) {
      _savedWaypointIds.remove(wp.id);
      _history.removeWhere(
        (entry) =>
            entry.waypointId == wp.id &&
            entry.status == HistoryEntryStatus.tersimpan,
      );
      nowSaved = false;
    } else {
      _savedWaypointIds.add(wp.id);
      final distKm = straightLineDistanceKm(wp) * 1.24;
      final estMin = (distKm / 26.0 * 60.0).clamp(4.0, 55.0);
      _history.insert(
        0,
        RideHistoryEntry(
          idCode: 'RT-${_historySeq++}',
          originLabel:
              _map.nodeById(_riderOriginNodeId)?.label ??
              'Alun-Alun Kota Serang',
          destinationName: wp.name,
          subtitle:
              '${_map.nodeById(_riderOriginNodeId)?.label ?? "Alun-Alun Kota Serang"} → ${wp.name} · ${wp.district}',
          distanceKm: distKm,
          estimatedMinutes: estMin,
          evaluatedBranches: 18,
          searchDurationMs: 0.72,
          completedAt: DateTime.now(),
          originNodeId: _riderOriginNodeId,
          destinationNodeId: wp.nodeId,
          status: HistoryEntryStatus.tersimpan,
          waypointId: wp.id,
          formulaSummary: 'f(n) = g(n) + h(n) · Disimpan',
        ),
      );
      nowSaved = true;
    }
    _userMutatedHistory = true;
    unawaited(_persistHistory());
    notifyListeners();
    return nowSaved;
  }

  /// Membuka sebuah entri riwayat / rute tersimpan kembali di halaman Peta atau Graf A*.
  void openHistoryEntryInMap(RideHistoryEntry entry) {
    Waypoint? target;
    for (final wp in _waypoints) {
      if (wp.id == entry.waypointId || wp.nodeId == entry.destinationNodeId) {
        target = wp;
        break;
      }
    }
    if (target == null) {
      final node = _map.nodeById(entry.destinationNodeId);
      if (node != null) {
        final custom = Waypoint(
          id: entry.waypointId ?? 'wp_hist_${node.id}',
          name: entry.destinationName,
          district: 'Riwayat Penjelajahan',
          nodeId: node.id,
          position: node.position,
          category: WaypointCategory.custom,
          trafficBadge: TrafficBadge.lancar,
          accentColor: const Color(0xFF014BAA),
          isCustomPin: true,
        );
        _customWaypoint = custom;
        target = custom;
      }
    }
    if (entry.isAStarGraph) {
      if (target != null) {
        selectWaypoint(target, focusCamera: true);
      }
      openAStarUOGraph();
      return;
    }
    if (target != null) {
      openWaypointInMap(target);
    } else {
      _mapViewMode = MapViewMode.cityMap;
      _currentTab = AppViewTab.mapDashboard;
      notifyListeners();
    }
  }

  /// Membuka Dashboard Peta langsung menuju sebuah waypoint dan menjalankan A*.
  void openWaypointInMap(Waypoint waypoint) {
    _mapViewMode = MapViewMode.cityMap;
    _currentTab = AppViewTab.mapDashboard;
    selectWaypoint(waypoint, focusCamera: true);
  }

  /// Mengacak ulang jaringan jalan, lalu lintas, dan lokasi tujuan.
  void regenerateMap() {
    final seed = DateTime.now().microsecondsSinceEpoch & 0x7FFFFFFF;
    _initializeScenario(seed: seed, autoSelect: true);
  }

  /// Mengembalikan posisi pengendara ke Alun-Alun Kota Serang dan membersihkan hambatan jalan.
  void resetToHub() {
    _riderOriginNodeId = _initialOriginNodeId;
    _isFollowingRider = true;
    _isEditObstaclesMode = false;
    _map = _buildCleanTrafficMap(_map);
    _waypoints = _recomputeWaypointBadges(_waypoints, _map);
    _cachedDynamicGraph = null;
    _cachedGraphKey = null;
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
    _userMutatedHistory = true;
    unawaited(_persistHistory());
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

  /// Mengubah tema antara terang dan gelap dan menyimpannya ke penyimpanan lokal.
  void toggleThemeMode() {
    _themeMode = _themeMode == ThemeMode.light
        ? ThemeMode.dark
        : ThemeMode.light;
    unawaited(_persistHistory());
    notifyListeners();
  }

  /// Mengubah kecepatan animasi simulasi perjalanan rider.
  void setSimulationSpeed(SimulationSpeed speed) {
    if (_simulationSpeed == speed) return;
    _simulationSpeed = speed;
    notifyListeners();
  }

  /// Mengubah kecepatan animasi pencarian langkah A*.
  void setSearchSpeed(SearchSpeed speed) {
    if (_searchSpeed == speed) return;
    _searchSpeed = speed;
    notifyListeners();
  }

  /// Mengaktifkan atau menonaktifkan mode ubah hambatan ruas garis jalan.
  void toggleEditObstaclesMode() {
    if (!_isEditObstaclesMode && _isNoObstaclesMode) {
      setNoObstaclesMode(false);
    }
    _isEditObstaclesMode = !_isEditObstaclesMode;
    notifyListeners();
  }

  /// Mengaktifkan atau menonaktifkan mode bersih (hambatan jalan mati sepenuhnya).
  void toggleNoObstaclesMode() {
    setNoObstaclesMode(!_isNoObstaclesMode);
  }

  /// Mengatur mode bersih (clean): bila true, seluruh macet dan blokade dihapus
  /// sehingga semua ruas jalan bersih lancar; bila false, kondisi lalu lintas dipulihkan.
  void setNoObstaclesMode(bool clean) {
    if (_isNoObstaclesMode == clean) return;
    _isNoObstaclesMode = clean;

    if (clean) {
      _savedTrafficSnapshot = {
        for (final edge in _map.edges) edge.id: edge.traffic,
      };
      _isEditObstaclesMode = false;
      _map = _buildCleanTrafficMap(_map);
    } else {
      _map = RoadNetworkMap(
        center: _map.center,
        southWestBound: _map.southWestBound,
        northEastBound: _map.northEastBound,
        nodes: _map.nodes,
        edges: [
          for (final e in _map.edges)
            e.copyWith(
              traffic: _savedTrafficSnapshot[e.id] ?? RoadTraffic.lancar,
            ),
        ],
      );
    }

    _waypoints = _recomputeWaypointBadges(_waypoints, _map);
    _cachedDynamicGraph = null;
    _cachedGraphKey = null;

    if (_selectedWaypoint != null) {
      if (_phase == RidePhase.arrived && _activeResult != null) {
        _riderOriginNodeId = _activeResult!.originNodeId;
      }
      _runSearchTo(_selectedWaypoint!);
    } else {
      notifyListeners();
    }
  }

  /// Menampilkan atau menyembunyikan visualisasi cabang evaluasi A*.
  void toggleSearchOverlay() {
    _showSearchOverlay = !_showSearchOverlay;
    notifyListeners();
  }

  /// Menampilkan atau menyembunyikan panel rumus penyelesaian A*.
  void toggleFormulaPanel() {
    _showFormulaPanel = !_showFormulaPanel;
    notifyListeners();
  }

  /// Mengaktifkan atau menonaktifkan notifikasi lalu lintas.
  void setNotificationsEnabled(bool enabled) {
    if (_notificationsEnabled == enabled) return;
    _notificationsEnabled = enabled;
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

  /// Memilih Goal State berdasarkan ID simpul (misal untuk demo langsung di modal penjelasan A*).
  void selectGoalByNodeId(String nodeId, {bool resetStartToCenter = false}) {
    if (resetStartToCenter) {
      _riderOriginNodeId = _initialOriginNodeId;
    }
    for (final wp in _waypoints) {
      if (wp.nodeId == nodeId) {
        selectWaypoint(wp, focusCamera: true);
        return;
      }
    }
    final node = _map.nodeById(nodeId);
    if (node != null) {
      final custom = Waypoint(
        id: 'wp_custom_${node.id}',
        name: node.label ?? node.id,
        district: node.district ?? 'Kota & Kab. Serang',
        nodeId: node.id,
        position: node.position,
        category: WaypointCategory.custom,
        trafficBadge: TrafficBadge.lancar,
        accentColor: const Color(0xFF014BAA),
        isCustomPin: true,
      );
      _customWaypoint = custom;
      selectWaypoint(custom, focusCamera: true);
    }
  }

  /// Menangani sentuhan/ketukan di koordinat geografis [LatLng] pada peta Serang.
  void handleMapTap(LatLng tapPos) {
    if (!SerangGeoBounds.contains(tapPos)) return;

    if (_isEditObstaclesMode) {
      RoadEdge? hitEdge;
      double bestEdgeKm = 0.85;
      for (final edge in _map.edges) {
        final d = edge.distanceToLatLngKm(tapPos);
        if (d <= bestEdgeKm) {
          bestEdgeKm = d;
          hitEdge = edge;
        }
      }
      if (hitEdge != null) {
        _cycleEdgeTraffic(hitEdge);
        return;
      }
    }

    Waypoint? hitWaypoint;
    double bestWpKm = 1.65;
    for (final wp in _waypoints) {
      final d = haversineDistanceKm(tapPos, wp.position);
      if (d <= bestWpKm) {
        bestWpKm = d;
        hitWaypoint = wp;
      }
    }
    if (hitWaypoint != null) {
      selectWaypoint(hitWaypoint);
      return;
    }

    RoadNode? hitNode;
    double bestNodeKm = 2.6;
    for (final node in _map.nodes) {
      if (node.id == _riderOriginNodeId) continue;
      final d = haversineDistanceKm(tapPos, node.position);
      if (d <= bestNodeKm) {
        bestNodeKm = d;
        hitNode = node;
      }
    }

    if (hitNode != null) {
      final nodeLabel =
          hitNode.label ??
          'Simpul (${hitNode.position.latitude.toStringAsFixed(3)}, ${hitNode.position.longitude.toStringAsFixed(3)})';
      final custom = Waypoint(
        id: 'wp_custom_${hitNode.id}',
        name: nodeLabel,
        district: hitNode.district ?? 'Goal State Kustom Serang',
        nodeId: hitNode.id,
        position: hitNode.position,
        category: WaypointCategory.custom,
        trafficBadge: TrafficBadge.sedang,
        accentColor: const Color(0xFF014BAA),
        isCustomPin: true,
      );
      _customWaypoint = custom;
      selectWaypoint(custom);
    }
  }

  void _cycleEdgeTraffic(RoadEdge edge) {
    if (_phase == RidePhase.riding) return;

    final nextTraffic = switch (edge.traffic) {
      RoadTraffic.lancar => RoadTraffic.sedang,
      RoadTraffic.sedang => RoadTraffic.padat,
      RoadTraffic.padat => RoadTraffic.blocked,
      RoadTraffic.blocked => RoadTraffic.lancar,
    };

    _map = _map.withUpdatedEdge(edge.copyWith(traffic: nextTraffic));
    _waypoints = _recomputeWaypointBadges(_waypoints, _map);
    _cachedDynamicGraph = null;
    _cachedGraphKey = null;
    if (_selectedWaypoint != null) {
      _runSearchTo(_selectedWaypoint!);
    } else {
      notifyListeners();
    }
  }

  void _runSearchTo(Waypoint target, {bool focusCamera = false}) {
    // Jika pengendara sudah tiba dan menetap di Goal State yang sama, pertahankan
    // bekas rute perjalanannya agar tidak reset ke 0 km saat dibuka ulang.
    if (target.nodeId == _riderOriginNodeId &&
        _phase == RidePhase.arrived &&
        _activeResult != null &&
        _activeResult!.found &&
        _activeResult!.destinationNodeId == target.nodeId) {
      if (focusCamera) {
        _cameraFocusNonce++;
      }
      notifyListeners();
      return;
    }

    rideProgress.value = 0.0;
    searchProgress.value = 0.0;

    final result = _pathfinder.findPath(
      map: _map,
      originNodeId: _riderOriginNodeId,
      destinationNodeId: target.nodeId,
    );

    _activeResult = result;
    _phase = result.found ? RidePhase.searchingPath : RidePhase.idle;
    final triggerId = ++_searchTriggerId;
    if (focusCamera) {
      _cameraFocusNonce++;
    }
    notifyListeners();

    if (result.found && result.edgePath.isNotEmpty) {
      unawaited(_hydrateActiveEdgesWithOsrm(result, triggerId));
    }
  }

  /// Memeriksa kecocokan ujung geometri cache dengan posisi simpul graf saat ini
  /// agar cache geometri lama tidak pernah merusak topologi graf yang baru.
  bool _isGeometryEndpointConsistent(RoadEdge edge, List<LatLng> pts) {
    if (pts.length < 2) return false;
    final fromNode = _map.nodeById(edge.fromNodeId);
    final toNode = _map.nodeById(edge.toNodeId);
    if (fromNode == null || toNode == null) return false;
    final startErr = haversineDistanceKm(pts.first, fromNode.position);
    final endErr = haversineDistanceKm(pts.last, toNode.position);
    return startErr <= 0.12 && endErr <= 0.12;
  }

  void _applyCachedOsrmGeometries() {
    final updates = <String, RoadEdge>{};
    for (final edge in _map.edges) {
      if (edge.isOsrmSnapped) continue;
      final cached = _osrmService.cachedGeometryFor(edge.id);
      if (cached != null && _isGeometryEndpointConsistent(edge, cached)) {
        updates[edge.id] = edge.copyWith(geometry: cached, isOsrmSnapped: true);
      }
    }
    if (updates.isNotEmpty) {
      _map = _map.withUpdatedEdges(updates);
    }
  }

  Future<void> _hydratePersistedOsrmCache() async {
    final loaded = await _osrmService.loadPersistedCache(_storage);
    if (_disposed || loaded.isEmpty) return;

    final updates = <String, RoadEdge>{};
    for (final edge in _map.edges) {
      if (edge.isOsrmSnapped) continue;
      final pts = loaded[edge.id];
      if (pts != null && _isGeometryEndpointConsistent(edge, pts)) {
        updates[edge.id] = edge.copyWith(geometry: pts, isOsrmSnapped: true);
      }
    }
    if (updates.isEmpty || _disposed) return;

    _map = _map.withUpdatedEdges(updates);
    _cachedDynamicGraph = null;
    _cachedGraphKey = null;
    if (_selectedWaypoint != null &&
        (_phase == RidePhase.idle ||
            _phase == RidePhase.searchingPath ||
            _phase == RidePhase.routeReady)) {
      _activeResult = _pathfinder.findPath(
        map: _map,
        originNodeId: _riderOriginNodeId,
        destinationNodeId: _selectedWaypoint!.nodeId,
      );
    }
    notifyListeners();
  }

  /// Menyelaraskan geometri jalan raya nyata melalui OSRM:
  /// - Fase 1: 1 request multi-leg untuk SELURUH rute optimal A* agar semua ruas
  ///   langsung mengikuti jalan raya OSM (tanpa garis lurus "ngeblong" atau rate-limit).
  /// - Fase 2: 1 request multi-leg untuk rute alternatif pembanding.
  /// - Fase 3: penyelarasan bertahap ruas eksplorasi ("Dicek") agar ikut menempel di jalan asli.
  Future<void> _hydrateActiveEdgesWithOsrm(
    AStarResult baseResult,
    int triggerId, {
    int followUpDepth = 0,
  }) async {
    if (!_osrmService.enabled) return;

    // Fase 1: Hydrate seluruh rute optimal A* dalam 1-2 request multi-leg.
    final primaryRaw = await _osrmService.fetchCorridorEdgeGeometries(
      map: _map,
      nodePath: baseResult.nodePath,
      edgePath: baseResult.edgePath,
    );
    if (_disposed || triggerId != _searchTriggerId) return;

    final primaryUpdates = <String, RoadEdge>{};
    for (final entry in primaryRaw.entries) {
      final edge = _map.edgeById(entry.key);
      if (edge != null && _isGeometryEndpointConsistent(edge, entry.value)) {
        primaryUpdates[edge.id] = edge.copyWith(
          geometry: entry.value,
          isOsrmSnapped: true,
        );
      }
    }
    if (primaryUpdates.isNotEmpty) {
      _applySnappedEdgeUpdates(primaryUpdates, triggerId);
    }

    // Jika pembaruan panjang jalan nyata mengubah urutan rute optimal A* ke cabang
    // lain yang belum di-snap OSRM, langsung hydrate cabang baru tersebut (maks 2x).
    final updatedRes = _activeResult;
    if (followUpDepth < 2 &&
        updatedRes != null &&
        updatedRes.found &&
        updatedRes.edgePath.any(
          (id) => !(_map.edgeById(id)?.isOsrmSnapped ?? true),
        )) {
      await _hydrateActiveEdgesWithOsrm(
        updatedRes,
        triggerId,
        followUpDepth: followUpDepth + 1,
      );
      return;
    }

    // Fase 2: Hydrate seluruh rute alternatif dalam 1 request multi-leg.
    final activeForAlt = _activeResult ?? baseResult;
    if (activeForAlt.hasAlternative) {
      final altRaw = await _osrmService.fetchCorridorEdgeGeometries(
        map: _map,
        nodePath: activeForAlt.alternativeNodePath,
        edgePath: activeForAlt.alternativeEdgePath,
      );
      if (_disposed || triggerId != _searchTriggerId) return;
      final altUpdates = <String, RoadEdge>{};
      for (final entry in altRaw.entries) {
        final edge = _map.edgeById(entry.key);
        if (edge != null &&
            !edge.isOsrmSnapped &&
            _isGeometryEndpointConsistent(edge, entry.value)) {
          altUpdates[edge.id] = edge.copyWith(
            geometry: entry.value,
            isOsrmSnapped: true,
          );
        }
      }
      if (altUpdates.isNotEmpty) {
        _applySnappedEdgeUpdates(altUpdates, triggerId);
      }
    }

    // Fase 3: Hydrate seluruh ruas eksplorasi ("Dicek") secara berkelompok (multi-leg trail)
    // agar garis pengecekan cabang A* langsung menempel pada jalan raya nyata di peta.
    final alreadyIncluded = <String>{
      ...activeForAlt.edgePath,
      ...activeForAlt.alternativeEdgePath,
    };
    final exploredIds = <String>[];
    final seenExplored = <String>{};
    for (final step in activeForAlt.steps) {
      final stepEdges = <String>[
        if (step.arrivedEdgeId != null) step.arrivedEdgeId!,
        ...step.newlyOpenedEdgeIds,
      ];
      for (final edgeId in stepEdges) {
        if (!alreadyIncluded.contains(edgeId) && seenExplored.add(edgeId)) {
          exploredIds.add(edgeId);
        }
      }
    }
    if (exploredIds.isNotEmpty) {
      final exploredRaw = await _osrmService.fetchExploredEdgesBatched(
        map: _map,
        edgeIds: exploredIds,
        maxEdges: 24,
      );
      if (_disposed || triggerId != _searchTriggerId) return;
      final exploredUpdates = <String, RoadEdge>{};
      for (final entry in exploredRaw.entries) {
        final edge = _map.edgeById(entry.key);
        if (edge != null &&
            !edge.isOsrmSnapped &&
            _isGeometryEndpointConsistent(edge, entry.value)) {
          exploredUpdates[edge.id] = edge.copyWith(
            geometry: entry.value,
            isOsrmSnapped: true,
          );
        }
      }
      if (exploredUpdates.isNotEmpty) {
        _applySnappedEdgeUpdates(exploredUpdates, triggerId);
      }
    }
  }

  void _applySnappedEdgeUpdates(
    Map<String, RoadEdge> updates,
    int triggerId,
  ) {
    if (_disposed || updates.isEmpty) return;
    _map = _map.withUpdatedEdges(updates);
    _cachedDynamicGraph = null;
    _cachedGraphKey = null;
    unawaited(_osrmService.savePersistedCache(_storage));

    if (triggerId == _searchTriggerId &&
        _selectedWaypoint != null &&
        (_phase == RidePhase.searchingPath ||
            _phase == RidePhase.routeReady ||
            _phase == RidePhase.idle)) {
      _activeResult = _pathfinder.findPath(
        map: _map,
        originNodeId: _riderOriginNodeId,
        destinationNodeId: _selectedWaypoint!.nodeId,
      );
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
    // Matikan auto-follow & picu zoom-out otomatis agar seluruh bekas rute perjalanan terlihat jelas.
    _isFollowingRider = false;
    _cameraFocusNonce++;

    final result = _activeResult;
    final dest = _selectedWaypoint;
    if (result != null && result.found) {
      _completedDistanceKm += result.metrics.totalDistanceKm;
      _completedRidesCount++;
      // Tetapkan posisi pengendara di Goal State tujuan SEBELUM menyimpan ke database lokal.
      _riderOriginNodeId = result.destinationNodeId;
      if (dest != null) {
        final originName =
            _map.nodeById(result.originNodeId)?.label ??
            'Alun-Alun Kota Serang';
        final finalStep = result.steps.isNotEmpty ? result.steps.last : null;
        final formulaText = finalStep != null
            ? 'g=${finalStep.gScore.toStringAsFixed(2)} · h=${finalStep.hScore.toStringAsFixed(2)} · f=${finalStep.fScore.toStringAsFixed(2)}'
            : 'f(n) = g(n) + h(n)';
        _history.insert(
          0,
          RideHistoryEntry(
            idCode: 'RT-${_historySeq++}',
            originLabel: originName,
            destinationName: dest.name,
            subtitle: '$originName → ${dest.name} · ${dest.district}',
            distanceKm: result.metrics.totalDistanceKm,
            estimatedMinutes: result.metrics.estimatedMinutes,
            evaluatedBranches: result.metrics.evaluatedBranches,
            searchDurationMs: result.metrics.searchDurationMs,
            completedAt: DateTime.now(),
            originNodeId: result.originNodeId,
            destinationNodeId: result.destinationNodeId,
            status: HistoryEntryStatus.selesai,
            waypointId: dest.id,
            formulaSummary: formulaText,
          ),
        );
        if (_history.length > 60) {
          _history.removeLast();
        }
      }
      _userMutatedHistory = true;
      unawaited(_persistHistory());
    }

    notifyListeners();
  }

  /// Menghitung jarak garis lurus Haversine (km) dari posisi rider saat ini ke Goal State.
  double straightLineDistanceKm(Waypoint waypoint) {
    return haversineDistanceKm(riderOriginPosition, waypoint.position);
  }

  @override
  void dispose() {
    _disposed = true;
    searchProgress.dispose();
    rideProgress.dispose();
    super.dispose();
  }
}
