import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../engine/astar_pathfinder.dart';
import '../engine/dynamic_astar_graph.dart';
import '../engine/map_generator.dart';
import '../engine/offroad_detector.dart';
import '../engine/pdf_astar_solver.dart';
import '../models/astar_result.dart';
import '../models/ride_state.dart';
import '../models/road_network.dart';
import '../models/waypoint.dart';
import '../services/history_storage.dart';
import '../services/osrm_route_service.dart';
import '../services/place_search_service.dart';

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
    PlaceSearchService? placeSearchService,
    AppViewTab initialTab = AppViewTab.home,
    bool autoSelectInitialRoute = true,
  }) : _mapGenerator = mapGenerator ?? const MapGenerator(),
       _pathfinder = pathfinder ?? const AStarPathfinder(),
       _pdfSolution = (pdfSolver ?? const PdfAStarSolver()).solve(),
       _storage = storage ?? HistoryStorage.platform(),
       _osrmService =
           osrmService ?? OsrmRouteService(enabled: !_isRunningInTest()),
       _placeSearchService =
           placeSearchService ??
           PlaceSearchService(enabled: !_isRunningInTest()),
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
  static const String _prefOneWayKey = 'riding_time_pref_one_way_mode_v1';
  static const String _prefJalanTikusKey = 'riding_time_pref_jalan_tikus_v1';

  final MapGenerator _mapGenerator;
  final AStarPathfinder _pathfinder;
  final DynamicAStarGraphBuilder _dynamicGraphBuilder =
      const DynamicAStarGraphBuilder();
  final PdfAStarSolution _pdfSolution;
  final HistoryStorage _storage;
  final OsrmRouteService _osrmService;
  final PlaceSearchService _placeSearchService;
  late final Future<void> _hydrationFuture;
  bool _userMutatedHistory = false;
  bool _userMutatedRoutingPrefs = false;
  bool _disposed = false;

  /// Selesai saat pemuatan awal riwayat tersimpan dari penyimpanan lokal tuntas.
  Future<void> get storageReady => _hydrationFuture;

  DynamicAStarGraph? _cachedDynamicGraph;
  String? _cachedGraphKey;
  final Map<String, Set<String>> _scopedCorridorEdgeIdsByPair =
      <String, Set<String>>{};
  final Map<String, OneWayDirection> _oneWayCycleFirstDir =
      <String, OneWayDirection>{};
  String _lastObstacleEditNotice = '';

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

  Waypoint? _customOriginWaypoint;
  Waypoint? _customWaypoint;
  Waypoint? _selectedWaypoint;
  AStarResult? _activeResult;
  int _previewAlternativeIndex = -1;
  SearchPickTarget? _mapTapPickTarget;

  RidePhase _phase = RidePhase.idle;
  ThemeMode _themeMode = ThemeMode.light;
  SimulationSpeed _simulationSpeed = SimulationSpeed.x1;
  SearchSpeed _searchSpeed = SearchSpeed.slow;
  bool _isEditObstaclesMode = false;
  bool _isNoObstaclesMode = false;
  bool _isOneWayMode = false;
  bool _isJalanTikusMode = false;
  bool _savedOneWayMode = false;
  ObstacleEditTool _obstacleEditTool = ObstacleEditTool.traffic;
  Map<String, RoadTraffic> _savedTrafficSnapshot = const {};
  Map<String, OneWayDirection> _savedOneWaySnapshot = const {};
  bool _showSearchOverlay = true;
  bool _showFormulaPanel = true;
  bool _notificationsEnabled = true;
  bool _isFollowingRider = true;

  double _completedDistanceKm = 0.0;
  int _completedRidesCount = 0;
  int _historySeq = 2605;
  final List<RideHistoryEntry> _history = <RideHistoryEntry>[];
  final Set<String> _savedWaypointIds = <String>{};
  static const int _maxRecentSearches = 8;
  final List<PlaceSearchResult> _recentSearches = <PlaceSearchResult>[];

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
        '$effectiveOriginId->$effectiveDestId#$_searchTriggerId#${res?.metrics.weightedCost.toStringAsFixed(2) ?? "none"}#$_isNoObstaclesMode#$_isOneWayMode#$_isJalanTikusMode#${_map.activeOneWayCount}';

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
      allowJalanTikus: _isJalanTikusMode,
    );
    return _cachedDynamicGraph!;
  }
  PlaceSearchService get placeSearchService => _placeSearchService;
  String get initialOriginNodeId => _initialOriginNodeId;
  String get riderOriginNodeId => _riderOriginNodeId;
  LatLng get riderOriginPosition =>
      _map.nodeById(_riderOriginNodeId)?.position ?? SerangGeoBounds.center;
  String get activeOriginLabel =>
      _customOriginWaypoint?.nodeId == _riderOriginNodeId
      ? _customOriginWaypoint!.name
      : (_map.nodeById(_riderOriginNodeId)?.label ?? 'Alun-Alun Kota Serang');
  Waypoint get activeOriginWaypoint {
    if (_customOriginWaypoint != null &&
        _customOriginWaypoint!.nodeId == _riderOriginNodeId) {
      return _customOriginWaypoint!;
    }
    for (final wp in _waypoints) {
      if (wp.nodeId == _riderOriginNodeId) return wp;
    }
    final node = _map.nodeById(_riderOriginNodeId);
    return Waypoint(
      id: 'wp_origin_$_riderOriginNodeId',
      name: node?.label ?? 'Alun-Alun Kota Serang',
      district: node?.district ?? 'Banten · Pulau Jawa',
      nodeId: _riderOriginNodeId,
      position: node?.position ?? SerangGeoBounds.center,
      category: WaypointCategory.hub,
      trafficBadge: TrafficBadge.lancar,
      accentColor: const Color(0xFF047857),
    );
  }
  List<Waypoint> get waypoints => List.unmodifiable(_waypoints);

  /// Daftar landmark representatif yang tampil secara default di peta agar tampilan
  /// peta Pulau Jawa tetap bersih, lega, dan tidak penuh pin.
  List<Waypoint> get mapVisibleWaypoints => _waypoints
      .where((w) => w.showOnDefaultMap)
      .toList(growable: false);

  Waypoint? get customOriginWaypoint => _customOriginWaypoint;
  Waypoint? get customWaypoint => _customWaypoint;
  Waypoint? get selectedWaypoint => _selectedWaypoint;
  AStarResult? get activeResult => _activeResult;
  int get previewAlternativeIndex => _previewAlternativeIndex;
  SearchPickTarget? get mapTapPickTarget => _mapTapPickTarget;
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
  bool get isOneWayMode => _isOneWayMode;
  bool get isJalanTikusMode => _isJalanTikusMode;
  ObstacleEditTool get obstacleEditTool => _obstacleEditTool;
  String? get lastObstacleEditNotice =>
      _lastObstacleEditNotice.isEmpty ? null : _lastObstacleEditNotice;
  int get activeOneWayEdgeCount => _map.activeOneWayCount;
  int get activeTrafficObstacleCount => _map.activeTrafficObstacleCount;
  int get jalanTikusEdgeCount => _map.jalanTikusCount;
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
  List<PlaceSearchResult> get recentSearches =>
      List.unmodifiable(_recentSearches);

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

  /// Memeriksa kecocokan kata kunci pencarian terhadap [Waypoint], termasuk
  /// singkatan umum seperti "alun2" -> "alun alun" dan "mos" -> "mall of serang".
  static bool matchesWaypointQuery(Waypoint wp, String rawQuery) {
    final trimmed = rawQuery.trim().toLowerCase();
    if (trimmed.isEmpty) return true;

    String normalize(String text) {
      return text
          .toLowerCase()
          .replaceAll('alun2', 'alun alun')
          .replaceAll('alun-alun', 'alun alun')
          .replaceAll(RegExp(r'[^a-z0-9\s]'), ' ')
          .replaceAll(RegExp(r'\s+'), ' ')
          .trim();
    }

    final normQuery = normalize(trimmed);
    if (normQuery.isEmpty) return true;

    final haystack = normalize(
      '${wp.name} ${wp.district} ${wp.categoryLabel} ${wp.trafficLabel}',
    );
    if (haystack.contains(normQuery)) return true;
    if (normQuery == 'mos' && haystack.contains('mall of serang')) return true;
    return false;
  }

  /// Daftar waypoint terfilter untuk halaman Pencarian (Search).
  List<Waypoint> get filteredSearchWaypoints {
    return _waypoints.where((wp) {
      if (_searchCategoryFilter != null &&
          wp.category != _searchCategoryFilter) {
        return false;
      }
      if (_searchTrafficFilter != null &&
          wp.trafficBadge != _searchTrafficFilter) {
        return false;
      }
      return matchesWaypointQuery(wp, _searchQuery);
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
    _savedOneWaySnapshot = {
      for (final edge in scenario.map.edges) edge.id: edge.oneWay,
    };
    _savedOneWayMode = false;
    _isOneWayMode = false;
    _isJalanTikusMode = false;
    _obstacleEditTool = ObstacleEditTool.traffic;
    _previewAlternativeIndex = -1;
    _mapTapPickTarget = null;
    _customOriginWaypoint = null;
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
    _scopedCorridorEdgeIdsByPair.clear();
    _oneWayCycleFirstDir.clear();
    _lastObstacleEditNotice = '';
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
        for (final e in source.edges)
          e.copyWith(
            traffic: RoadTraffic.lancar,
            oneWay: OneWayDirection.none,
          ),
      ],
    );
  }

  RoadNetworkMap _applySerangOneWayMap(
    RoadNetworkMap source, {
    required bool enabled,
    bool preserveCustom = false,
  }) {
    return RoadNetworkMap(
      center: source.center,
      southWestBound: source.southWestBound,
      northEastBound: source.northEastBound,
      nodes: source.nodes,
      edges: [
        for (final e in source.edges)
          e.copyWith(
            oneWay: enabled
                ? (e.hasDefaultOneWay
                      ? e.defaultOneWay
                      : (preserveCustom ? e.oneWay : OneWayDirection.none))
                : OneWayDirection.none,
          ),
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
            showOnDefaultMap: wp.showOnDefaultMap,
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
      if (_isNoObstaclesMode) {
        _isNoObstaclesMode = false;
      }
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
    await _loadRoutingPreferences();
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

      final rawRecent = decoded['recentSearches'];
      final loadedRecent = <PlaceSearchResult>[];
      if (rawRecent is List) {
        for (final item in rawRecent) {
          if (item is Map) {
            final parsed = _placeFromJson(
              item.map((k, v) => MapEntry(k.toString(), v)),
            );
            if (parsed != null) {
              loadedRecent.add(parsed);
            }
          }
        }
      }

      _history
        ..clear()
        ..addAll(loadedEntries);
      _savedWaypointIds
        ..clear()
        ..addAll(loadedSaved);
      _recentSearches
        ..clear()
        ..addAll(loadedRecent.take(_maxRecentSearches));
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

      final savedSearchSpd = decoded['searchSpeed']?.toString();
      for (final spd in SearchSpeed.values) {
        if (spd.name == savedSearchSpd) _searchSpeed = spd;
      }
      final savedSimSpd = decoded['simulationSpeed']?.toString();
      for (final spd in SimulationSpeed.values) {
        if (spd.name == savedSimSpd) _simulationSpeed = spd;
      }
      if (decoded['showFormulaPanel'] is bool) {
        _showFormulaPanel = decoded['showFormulaPanel'] as bool;
      }
      if (decoded['showSearchOverlay'] is bool) {
        _showSearchOverlay = decoded['showSearchOverlay'] as bool;
      }
      if (decoded['notificationsEnabled'] is bool) {
        _notificationsEnabled = decoded['notificationsEnabled'] as bool;
      }
      if (decoded['isFollowingRider'] is bool) {
        _isFollowingRider = decoded['isFollowingRider'] as bool;
      }

      // Pulihkan waypoint kustom hasil pencarian / ketukan peta (mis. FIKES UNIBA, UNPAM, dll.)
      final rawCustomOrigin = decoded['customOriginWaypoint'];
      if (rawCustomOrigin is Map) {
        final restored = _waypointFromJson(
          rawCustomOrigin.map((k, v) => MapEntry(k.toString(), v)),
        );
        if (restored != null) {
          _customOriginWaypoint = restored;
          if (_map.nodeById(restored.nodeId) == null) {
            _injectDynamicNode(
              nodeId: restored.nodeId,
              position: restored.position,
              label: restored.name,
              district: restored.district,
            );
          }
        }
      }
      final rawCustomGoal = decoded['customWaypoint'];
      if (rawCustomGoal is Map) {
        final restored = _waypointFromJson(
          rawCustomGoal.map((k, v) => MapEntry(k.toString(), v)),
        );
        if (restored != null) {
          _customWaypoint = restored;
          if (_map.nodeById(restored.nodeId) == null) {
            _injectDynamicNode(
              nodeId: restored.nodeId,
              position: restored.position,
              label: restored.name,
              district: restored.district,
            );
          }
        }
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
        if (_customWaypoint != null &&
            ((wpId != null && _customWaypoint!.id == wpId) ||
                (nodeId != null && _customWaypoint!.nodeId == nodeId))) {
          return _customWaypoint;
        }
        if (_customOriginWaypoint != null &&
            ((wpId != null && _customOriginWaypoint!.id == wpId) ||
                (nodeId != null && _customOriginWaypoint!.nodeId == nodeId))) {
          return _customOriginWaypoint;
        }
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
          allowJalanTikus: _isJalanTikusMode,
          excludeUnsnappedApprox: _osrmService.enabled,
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
            allowJalanTikus: _isJalanTikusMode,
            excludeUnsnappedApprox: _osrmService.enabled,
          );
          _phase = (_activeResult?.found ?? false)
              ? RidePhase.routeReady
              : RidePhase.idle;
          searchProgress.value = 1.0;
          rideProgress.value = 0.0;
          final needsHydrate =
              _osrmService.enabled &&
              (!(_activeResult?.found ?? false) ||
                  (_activeResult?.edgePath.any(
                        (id) => !(_map.edgeById(id)?.isOsrmSnapped ?? false),
                      ) ??
                      false) ||
                  targetWp.isCustomPin);
          if (needsHydrate) {
            final tid = ++_searchTriggerId;
            unawaited(
              _hydrateDynamicPointToPointOsrm(
                originNodeId: _riderOriginNodeId,
                destinationNodeId: targetWp.nodeId,
                destinationName: targetWp.name,
                triggerId: tid,
              ),
            );
          }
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

  Future<void> _loadRoutingPreferences() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (_disposed || _userMutatedRoutingPrefs) return;
      final savedOneWay = prefs.getBool(_prefOneWayKey);
      final savedJalanTikus = prefs.getBool(_prefJalanTikusKey);
      bool changed = false;
      if (savedOneWay != null && savedOneWay != _isOneWayMode) {
        _isOneWayMode = savedOneWay;
        _map = _applySerangOneWayMap(
          _map,
          enabled: savedOneWay,
          preserveCustom: true,
        );
        changed = true;
      }
      if (savedJalanTikus != null && savedJalanTikus != _isJalanTikusMode) {
        _isJalanTikusMode = savedJalanTikus;
        changed = true;
      }
      if (changed && !_disposed) {
        _cachedDynamicGraph = null;
        _cachedGraphKey = null;
        if (_selectedWaypoint != null && _phase != RidePhase.riding) {
          _activeResult = _pathfinder.findPath(
            map: _map,
            originNodeId: _riderOriginNodeId,
            destinationNodeId: _selectedWaypoint!.nodeId,
            allowJalanTikus: _isJalanTikusMode,
            excludeUnsnappedApprox: _osrmService.enabled,
          );
        }
        notifyListeners();
      }
    } catch (_) {
      // Abaikan bila SharedPreferences tidak tersedia pada lingkungan pengujian.
    }
  }

  Future<void> _persistRoutingPreferences() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_prefOneWayKey, _isOneWayMode);
      await prefs.setBool(_prefJalanTikusKey, _isJalanTikusMode);
    } catch (_) {
      // Abaikan kegagalan I/O preferensi lokal.
    }
  }

  static Map<String, dynamic> _waypointToJson(Waypoint wp) {
    return <String, dynamic>{
      'id': wp.id,
      'name': wp.name,
      'district': wp.district,
      'nodeId': wp.nodeId,
      'lat': wp.position.latitude,
      'lng': wp.position.longitude,
      'category': wp.category.name,
      'accentColor': wp.accentColor.toARGB32(),
      'isCustomPin': wp.isCustomPin,
    };
  }

  static Waypoint? _waypointFromJson(Map<String, dynamic> json) {
    final id = json['id']?.toString();
    final name = json['name']?.toString();
    final nodeId = json['nodeId']?.toString();
    final lat = (json['lat'] as num?)?.toDouble();
    final lng = (json['lng'] as num?)?.toDouble();
    if (id == null || name == null || nodeId == null || lat == null || lng == null) {
      return null;
    }
    final pos = LatLng(lat, lng);
    if (!SerangGeoBounds.isValidJavaCoord(pos)) return null;
    final catName = json['category']?.toString();
    final cat = WaypointCategory.values.firstWhere(
      (c) => c.name == catName,
      orElse: () => WaypointCategory.custom,
    );
    final colorVal = (json['accentColor'] as num?)?.toInt() ?? 0xFF014BAA;
    return Waypoint(
      id: id,
      name: name,
      district: json['district']?.toString() ?? 'Pulau Jawa',
      nodeId: nodeId,
      position: pos,
      category: cat,
      trafficBadge: TrafficBadge.lancar,
      accentColor: Color(colorVal),
      isCustomPin: json['isCustomPin'] == true,
      showOnDefaultMap: false,
    );
  }

  static Map<String, dynamic> _placeToJson(PlaceSearchResult place) {
    return <String, dynamic>{
      'id': place.id,
      'name': place.name,
      'subtitle': place.subtitle,
      'lat': place.position.latitude,
      'lng': place.position.longitude,
      'category': place.category.name,
      'categoryBadge': place.categoryBadge,
      'source': place.source,
      'keywords': place.keywords,
    };
  }

  static PlaceSearchResult? _placeFromJson(Map<String, dynamic> json) {
    final id = json['id']?.toString();
    final name = json['name']?.toString();
    final lat = (json['lat'] as num?)?.toDouble();
    final lng = (json['lng'] as num?)?.toDouble();
    if (id == null ||
        id.isEmpty ||
        name == null ||
        name.isEmpty ||
        lat == null ||
        lng == null) {
      return null;
    }
    final pos = LatLng(lat, lng);
    if (!SerangGeoBounds.isValidJavaCoord(pos)) return null;
    final catName = json['category']?.toString();
    final cat = WaypointCategory.values.firstWhere(
      (c) => c.name == catName,
      orElse: () => WaypointCategory.custom,
    );
    return PlaceSearchResult(
      id: id,
      name: name,
      subtitle: json['subtitle']?.toString() ?? 'Pulau Jawa',
      position: pos,
      category: cat,
      categoryBadge: json['categoryBadge']?.toString() ?? 'Lokasi',
      source: json['source']?.toString() ?? 'Riwayat',
      keywords: json['keywords']?.toString() ?? '',
    );
  }

  /// Mencatat lokasi yang dipilih pengguna ke daftar "Terakhir Anda Cari".
  void recordRecentSearch(PlaceSearchResult place) {
    if (!SerangGeoBounds.isValidJavaCoord(place.position)) return;
    final normName = place.name.trim().toLowerCase();
    _recentSearches.removeWhere(
      (existing) =>
          existing.id == place.id ||
          (existing.name.trim().toLowerCase() == normName &&
              haversineDistanceKm(existing.position, place.position) <= 0.15),
    );
    _recentSearches.insert(0, place);
    if (_recentSearches.length > _maxRecentSearches) {
      _recentSearches.removeRange(_maxRecentSearches, _recentSearches.length);
    }
    _userMutatedHistory = true;
    unawaited(_persistHistory());
    notifyListeners();
  }

  /// Mencatat [Waypoint] dari daftar pencarian ke daftar "Terakhir Anda Cari".
  void recordRecentSearchFromWaypoint(Waypoint wp) {
    if (!SerangGeoBounds.isValidJavaCoord(wp.position)) return;
    recordRecentSearch(
      PlaceSearchResult(
        id: wp.id.startsWith('wp_search_')
            ? wp.id.substring('wp_search_'.length)
            : wp.id,
        name: wp.name,
        subtitle: wp.district,
        position: wp.position,
        category: wp.category,
        categoryBadge: wp.categoryLabel,
        source: wp.isCustomPin ? 'Pencarian' : 'Katalog',
      ),
    );
  }

  /// Menghapus satu item dari daftar "Terakhir Anda Cari".
  void removeRecentSearch(PlaceSearchResult place) {
    final before = _recentSearches.length;
    _recentSearches.removeWhere(
      (item) =>
          item.id == place.id &&
          haversineDistanceKm(item.position, place.position) <= 0.05,
    );
    if (_recentSearches.length != before) {
      _userMutatedHistory = true;
      unawaited(_persistHistory());
      notifyListeners();
    }
  }

  /// Mengosongkan seluruh daftar "Terakhir Anda Cari".
  void clearRecentSearches() {
    if (_recentSearches.isEmpty) return;
    _recentSearches.clear();
    _userMutatedHistory = true;
    unawaited(_persistHistory());
    notifyListeners();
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
        'searchSpeed': _searchSpeed.name,
        'simulationSpeed': _simulationSpeed.name,
        'showFormulaPanel': _showFormulaPanel,
        'showSearchOverlay': _showSearchOverlay,
        'notificationsEnabled': _notificationsEnabled,
        'isFollowingRider': _isFollowingRider,
        'isOneWayMode': _isOneWayMode,
        'isJalanTikusMode': _isJalanTikusMode,
        if (_customOriginWaypoint != null)
          'customOriginWaypoint': _waypointToJson(_customOriginWaypoint!),
        if (_customWaypoint != null)
          'customWaypoint': _waypointToJson(_customWaypoint!),
        'savedWaypointIds': _savedWaypointIds.toList(growable: false),
        'recentSearches': [for (final r in _recentSearches) _placeToJson(r)],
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
    _customOriginWaypoint = null;
    _previewAlternativeIndex = -1;
    _mapTapPickTarget = null;
    _isFollowingRider = true;
    _isEditObstaclesMode = false;
    _isNoObstaclesMode = false;
    _map = _buildCleanTrafficMap(_map);
    if (_isOneWayMode) {
      _map = _applySerangOneWayMap(_map, enabled: true);
    }
    _waypoints = _recomputeWaypointBadges(_waypoints, _map);
    _cachedDynamicGraph = null;
    _cachedGraphKey = null;
    rideProgress.value = 0.0;
    if (_selectedWaypoint != null &&
        _selectedWaypoint!.nodeId == _initialOriginNodeId &&
        _waypoints.isNotEmpty) {
      _selectedWaypoint = _waypoints.firstWhere(
        (w) => w.nodeId != _initialOriginNodeId,
        orElse: () => _waypoints.first,
      );
    }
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
    unawaited(_persistHistory());
    notifyListeners();
  }

  /// Mengubah kecepatan animasi pencarian langkah A*.
  void setSearchSpeed(SearchSpeed speed) {
    if (_searchSpeed == speed) return;
    _searchSpeed = speed;
    unawaited(_persistHistory());
    notifyListeners();
  }

  /// Memilih indeks rute pembanding untuk dipratinjau garisnya di atas peta.
  void selectPreviewAlternative(int index) {
    final next = _previewAlternativeIndex == index ? -1 : index;
    if (_previewAlternativeIndex == next) return;
    _previewAlternativeIndex = next;
    notifyListeners();
  }

  /// Mengaktifkan mode pilih titik langsung pada peta untuk Start State atau Goal State.
  void setMapTapPickTarget(SearchPickTarget? target) {
    if (_mapTapPickTarget == target) return;
    _mapTapPickTarget = target;
    if (target != null) {
      _isEditObstaclesMode = false;
      _mapViewMode = MapViewMode.cityMap;
      _currentTab = AppViewTab.mapDashboard;
    }
    notifyListeners();
  }

  /// Mengubah alat pengeditan saat Mode Edit Hambatan Jalan aktif (Macet vs Tutup Jalan vs Edit 1 Arah).
  void setObstacleEditTool(ObstacleEditTool tool) {
    if (_obstacleEditTool == tool) return;
    _obstacleEditTool = tool;
    notifyListeners();
  }

  /// Mengaktifkan atau menonaktifkan Mode 1 Arah (One-Way Routing) secara permanen via SharedPreferences.
  void toggleOneWayMode() {
    setOneWayMode(!_isOneWayMode);
  }

  /// Mengatur Mode 1 Arah (One-Way Routing) secara langsung dan menyimpannya ke SharedPreferences.
  void setOneWayMode(bool enabled) {
    _userMutatedRoutingPrefs = true;
    if (_isOneWayMode == enabled && (!enabled || _map.activeOneWayCount > 0)) {
      unawaited(_persistRoutingPreferences());
      return;
    }
    if (enabled && _isNoObstaclesMode) {
      _isNoObstaclesMode = false;
    }
    _isOneWayMode = enabled;
    _map = _applySerangOneWayMap(_map, enabled: enabled, preserveCustom: true);
    _cachedDynamicGraph = null;
    _cachedGraphKey = null;
    unawaited(_persistRoutingPreferences());

    if (_selectedWaypoint != null && _phase != RidePhase.riding) {
      if (_phase == RidePhase.arrived && _activeResult != null) {
        _riderOriginNodeId = _activeResult!.originNodeId;
      }
      _runSearchTo(_selectedWaypoint!, preserveObstacleEdits: true);
    } else {
      notifyListeners();
    }
  }

  /// Mengaktifkan atau menonaktifkan opsi **Jalan Tikus (Rute Alternatif Khusus Motor)**
  /// secara permanen via SharedPreferences dan langsung menghitung ulang A*.
  void toggleJalanTikusMode() {
    setJalanTikusMode(!_isJalanTikusMode);
  }

  void setJalanTikusMode(bool enabled) {
    _userMutatedRoutingPrefs = true;
    if (_isJalanTikusMode == enabled) {
      unawaited(_persistRoutingPreferences());
      return;
    }
    _isJalanTikusMode = enabled;
    _cachedDynamicGraph = null;
    _cachedGraphKey = null;
    unawaited(_persistRoutingPreferences());

    if (_selectedWaypoint != null && _phase != RidePhase.riding) {
      if (_phase == RidePhase.arrived && _activeResult != null) {
        _riderOriginNodeId = _activeResult!.originNodeId;
      }
      _runSearchTo(_selectedWaypoint!);
    } else {
      notifyListeners();
    }
  }

  /// Mengaktifkan atau menonaktifkan mode ubah hambatan ruas garis jalan di peta.
  void toggleEditObstaclesMode() {
    if (!_isEditObstaclesMode && _isNoObstaclesMode) {
      setNoObstaclesMode(false);
    }
    _isEditObstaclesMode = !_isEditObstaclesMode;
    if (_isEditObstaclesMode) {
      _mapTapPickTarget = null;
    } else {
      _lastObstacleEditNotice = '';
    }
    notifyListeners();
  }

  /// Mengaktifkan atau menonaktifkan mode bersih (hambatan jalan mati sepenuhnya).
  void toggleNoObstaclesMode() {
    setNoObstaclesMode(!_isNoObstaclesMode);
  }

  /// Mengatur mode bersih (clean): bila true, seluruh macet, blokade, dan aturan 1 arah
  /// dihapus sehingga semua ruas jalan bersih 2 arah lancar; bila false, kondisi sebelumnya dipulihkan.
  void setNoObstaclesMode(bool clean) {
    if (_isNoObstaclesMode == clean) return;
    _isNoObstaclesMode = clean;

    if (clean) {
      _savedTrafficSnapshot = {
        for (final edge in _map.edges) edge.id: edge.traffic,
      };
      _savedOneWaySnapshot = {
        for (final edge in _map.edges) edge.id: edge.oneWay,
      };
      _savedOneWayMode = _isOneWayMode;
      _isEditObstaclesMode = false;
      _isOneWayMode = false;
      _oneWayCycleFirstDir.clear();
      _lastObstacleEditNotice = '';
      _map = _buildCleanTrafficMap(_map);
    } else {
      _isOneWayMode = _savedOneWayMode;
      _map = RoadNetworkMap(
        center: _map.center,
        southWestBound: _map.southWestBound,
        northEastBound: _map.northEastBound,
        nodes: _map.nodes,
        edges: [
          for (final e in _map.edges)
            e.copyWith(
              traffic: _savedTrafficSnapshot[e.id] ?? RoadTraffic.lancar,
              oneWay: _savedOneWaySnapshot[e.id] ?? OneWayDirection.none,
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
      _runSearchTo(_selectedWaypoint!, preserveObstacleEdits: true);
    } else {
      notifyListeners();
    }
  }

  /// Menampilkan atau menyembunyikan visualisasi cabang evaluasi A*.
  void toggleSearchOverlay() {
    _showSearchOverlay = !_showSearchOverlay;
    unawaited(_persistHistory());
    notifyListeners();
  }

  /// Menampilkan atau menyembunyikan panel rumus penyelesaian A*.
  void toggleFormulaPanel() {
    _showFormulaPanel = !_showFormulaPanel;
    unawaited(_persistHistory());
    notifyListeners();
  }

  /// Mengaktifkan atau menonaktifkan notifikasi lalu lintas.
  void setNotificationsEnabled(bool enabled) {
    if (_notificationsEnabled == enabled) return;
    _notificationsEnabled = enabled;
    unawaited(_persistHistory());
    notifyListeners();
  }

  /// Mengatur titik awal (**Start State**) secara bebas oleh pengguna.
  void setOriginWaypoint(
    Waypoint origin, {
    bool focusCamera = true,
    bool openMap = false,
  }) {
    if (_map.nodeById(origin.nodeId) == null) {
      _injectDynamicNode(
        nodeId: origin.nodeId,
        position: origin.position,
        label: origin.name,
        district: origin.district,
      );
    }
    _riderOriginNodeId = origin.nodeId;
    _customOriginWaypoint = origin;
    _previewAlternativeIndex = -1;
    _mapTapPickTarget = null;
    if (openMap) {
      _mapViewMode = MapViewMode.cityMap;
      _currentTab = AppViewTab.mapDashboard;
    }
    if (focusCamera) {
      _isFollowingRider = true;
    }
    if (_selectedWaypoint != null) {
      _runSearchTo(_selectedWaypoint!, focusCamera: focusCamera);
    } else {
      _cameraFocusNonce++;
      notifyListeners();
    }
    unawaited(_persistHistory());
  }

  /// Menukar langsung posisi **Start State ↔ Goal State** dalam sekali klik.
  void swapOriginAndDestination() {
    final currentDest = _selectedWaypoint;
    if (currentDest == null) return;
    final previousOrigin = activeOriginWaypoint;
    if (previousOrigin.nodeId == currentDest.nodeId) return;

    _riderOriginNodeId = currentDest.nodeId;
    _customOriginWaypoint = currentDest;
    _selectedWaypoint = previousOrigin;
    if (previousOrigin.isCustomPin) {
      _customWaypoint = previousOrigin;
    } else {
      _customWaypoint = null;
    }
    _previewAlternativeIndex = -1;
    _isFollowingRider = true;
    _runSearchTo(previousOrigin, focusCamera: true);
    unawaited(_persistHistory());
  }

  /// Menetapkan hasil pencarian real-time (Photon/Nominatim) sebagai **Start State**.
  void setCustomPlaceAsOrigin(
    PlaceSearchResult place, {
    bool openMap = true,
  }) {
    recordRecentSearch(place);
    final nodeId = _ensurePlaceNodeInGraph(place);
    final wp = place.toWaypoint(nodeId: nodeId);
    setOriginWaypoint(wp, focusCamera: true, openMap: openMap);
  }

  /// Menetapkan hasil pencarian real-time (Photon/Nominatim) sebagai **Goal State**.
  void setCustomPlaceAsDestination(
    PlaceSearchResult place, {
    bool openMap = true,
  }) {
    recordRecentSearch(place);
    final nodeId = _ensurePlaceNodeInGraph(place);
    final wp = place.toWaypoint(nodeId: nodeId);
    _customWaypoint = wp;
    if (openMap) {
      openWaypointInMap(wp);
    } else {
      selectWaypoint(wp, focusCamera: true);
    }
    unawaited(_persistHistory());
  }

  String _ensurePlaceNodeInGraph(PlaceSearchResult place) {
    // Jika sangat dekat (< 80 m) dengan simpul graf eksisting, sambungkan via simpul dinamis
    // tetap memakai koordinat asli agar pin muncul tepat di lokasi yang dicari pengguna.
    final safeId =
        'n_dyn_${place.id.replaceAll(RegExp(r'[^a-zA-Z0-9_]'), '_')}';
    _injectDynamicNode(
      nodeId: safeId,
      position: place.position,
      label: place.name,
      district: place.subtitle,
    );
    return safeId;
  }

  /// Menyisipkan simpul lokasi dinamis ke dalam graf jalan Pulau Jawa dan menghubungkannya
  /// ke 2 simpul jaringan terdekat (plus 1 konektor Jalan Tikus jika dekat permukiman)
  /// agar A* langsung dapat mengevaluasi `g(n)`, `h(n)`, dan `f(n)` secara instan.
  void _injectDynamicNode({
    required String nodeId,
    required LatLng position,
    required String label,
    required String district,
  }) {
    if (!SerangGeoBounds.isValidJavaCoord(position)) return;

    final existing = _map.nodeById(nodeId);
    if (existing != null && _map.edgesFrom(nodeId).isNotEmpty) return;

    final nearest = <(RoadNode node, double distKm, bool isSerangOsm)>[];
    for (final n in _map.nodes) {
      if (n.id == nodeId) continue;
      if (n.id.startsWith('n_osrm_mid_')) continue;
      if (!SerangGeoBounds.isValidJavaCoord(n.position)) continue;
      final d = haversineDistanceKm(position, n.position);
      final isSerangOsm = _isRawSerangOsmNode(n.id);
      nearest.add((n, d, isSerangOsm));
    }
    nearest.sort((a, b) => a.$2.compareTo(b.$2));

    final anchors = nearest.take(math.min(3, nearest.length)).toList();
    final newNode = RoadNode(
      id: nodeId,
      position: position,
      label: label,
      district: district,
      isMajorIntersection: true,
    );

    final newEdges = <RoadEdge>[];
    for (int i = 0; i < anchors.length; i++) {
      final anchor = anchors[i].$1;
      final dKm = anchors[i].$2;
      final isSerangOsmAnchor = anchors[i].$3;
      final mid = lerpLatLng(position, anchor.position, 0.5);
      final geom = <LatLng>[position, mid, anchor.position];
      // Pada mode nyata (OSRM aktif), garis sambung lurus mentah HANYA dianggap ter-snap
      // bila berjarak <= 28 m (menyentuh badan jalan); sisanya wajib diselaraskan ke jalan
      // raya asli via OSRM agar tidak pernah memotong blok rumah/sawah/sungai secara lurus.
      final snapDirectlyToOsm = _osrmService.enabled
          ? dKm <= 0.028
          : (isSerangOsmAnchor && dKm <= 0.35);
      newEdges.add(
        RoadEdge(
          id: 'e_dyn_conn_${nodeId}_${anchor.id}',
          fromNodeId: nodeId,
          toNodeId: anchor.id,
          roadClass: dKm <= 2.5 ? RoadClass.street : RoadClass.arterial,
          traffic: RoadTraffic.lancar,
          geometry: geom,
          roadName: 'Akses menuju $label',
          isOsrmSnapped: snapDirectlyToOsm,
        ),
      );
    }

    _map = _map.withAppendedGraph(
      extraNodes: [newNode],
      extraEdges: newEdges,
    );
    _cachedDynamicGraph = null;
    _cachedGraphKey = null;
  }

  /// Memilih waypoint dan langsung menjalankan pencarian rute A*.
  void selectWaypoint(Waypoint waypoint, {bool focusCamera = false}) {
    if (_map.nodeById(waypoint.nodeId) == null) {
      _injectDynamicNode(
        nodeId: waypoint.nodeId,
        position: waypoint.position,
        label: waypoint.name,
        district: waypoint.district,
      );
    }
    _selectedWaypoint = waypoint;
    _previewAlternativeIndex = -1;
    _mapTapPickTarget = null;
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

  /// Memilih pasangan Start State & Goal State tertentu (misal demo Mall of Serang -> Alun-Alun 1 Arah).
  void selectPresetRoute(
    String originNodeId,
    String destinationNodeId, {
    bool enableOneWay = false,
    bool openMap = false,
  }) {
    if (_map.nodeById(originNodeId) != null) {
      _riderOriginNodeId = originNodeId;
    }
    if (enableOneWay) {
      _isNoObstaclesMode = false;
      _isOneWayMode = true;
      _map = _applySerangOneWayMap(_map, enabled: true, preserveCustom: true);
      _cachedDynamicGraph = null;
      _cachedGraphKey = null;
    }
    if (openMap) {
      _mapViewMode = MapViewMode.cityMap;
      _currentTab = AppViewTab.mapDashboard;
    }
    selectGoalByNodeId(destinationNodeId);
  }

  /// Menangani sentuhan/ketukan di koordinat geografis [LatLng] pada peta Pulau Jawa.
  void handleMapTap(LatLng tapPos) {
    if (!SerangGeoBounds.contains(tapPos)) return;

    final tapOffRoad = OffRoadAreaDetector.detect(tapPos);

    // Jika sedang memilih Start State atau Goal State secara bebas lewat ketukan peta:
    if (_mapTapPickTarget != null) {
      final targetMode = _mapTapPickTarget!;
      _mapTapPickTarget = null;
      final nearestNode = tapOffRoad.isOffRoad
          ? null
          : _findNearestNodeWithin(tapPos, maxKm: 0.28);
      final pickedWp = nearestNode != null
          ? Waypoint(
              id: 'wp_pick_${nearestNode.id}',
              name: nearestNode.label ?? 'Titik Peta',
              district: nearestNode.district ?? 'Titik Pilihan Peta',
              nodeId: nearestNode.id,
              position: nearestNode.position,
              category: WaypointCategory.custom,
              trafficBadge: TrafficBadge.lancar,
              accentColor: const Color(0xFF014BAA),
              isCustomPin: true,
            )
          : Waypoint(
              id: 'wp_pick_${tapPos.latitude.toStringAsFixed(4)}_${tapPos.longitude.toStringAsFixed(4)}',
              name: tapOffRoad.isOffRoad && tapOffRoad.reasonLabel != null
                  ? '${tapOffRoad.reasonLabel} (${tapPos.latitude.toStringAsFixed(3)}, ${tapPos.longitude.toStringAsFixed(3)})'
                  : 'Titik Peta (${tapPos.latitude.toStringAsFixed(3)}, ${tapPos.longitude.toStringAsFixed(3)})',
              district: tapOffRoad.isOffRoad
                  ? 'Area Tanpa Jalur Motor'
                  : OsrmRouteService.regionLabelFor(tapPos),
              nodeId:
                  'n_pick_${(tapPos.latitude * 10000).round().abs()}_${(tapPos.longitude * 10000).round().abs()}',
              position: tapPos,
              category: WaypointCategory.custom,
              trafficBadge: TrafficBadge.lancar,
              accentColor: const Color(0xFF014BAA),
              isCustomPin: true,
            );
      if (targetMode == SearchPickTarget.origin) {
        setOriginWaypoint(pickedWp, focusCamera: true);
      } else {
        _customWaypoint = pickedWp;
        selectWaypoint(pickedWp, focusCamera: true);
      }
      return;
    }

    if (_isEditObstaclesMode) {
      final hitEdge = _pickObstacleEdgeForTap(tapPos);
      if (hitEdge != null) {
        switch (_obstacleEditTool) {
          case ObstacleEditTool.traffic:
            _cycleEdgeTraffic(hitEdge);
            break;
          case ObstacleEditTool.block:
            _toggleEdgeBlocked(hitEdge);
            break;
          case ObstacleEditTool.oneWay:
            _cycleEdgeOneWay(hitEdge);
            break;
        }
        return;
      }
    }

    if (!tapOffRoad.isOffRoad) {
      Waypoint? hitWaypoint;
      double bestWpKm = 1.15;
      for (final wp in mapVisibleWaypoints) {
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

      final hitNode = _findNearestNodeWithin(tapPos, maxKm: 0.25);
      if (hitNode != null && hitNode.id != _riderOriginNodeId) {
        final nodeLabel =
            hitNode.label ??
            'Simpul (${hitNode.position.latitude.toStringAsFixed(3)}, ${hitNode.position.longitude.toStringAsFixed(3)})';
        final custom = Waypoint(
          id: 'wp_custom_${hitNode.id}',
          name: nodeLabel,
          district: hitNode.district ?? 'Lokasi Pilihan Peta',
          nodeId: hitNode.id,
          position: hitNode.position,
          category: WaypointCategory.custom,
          trafficBadge: TrafficBadge.lancar,
          accentColor: const Color(0xFF014BAA),
          isCustomPin: true,
        );
        _customWaypoint = custom;
        selectWaypoint(custom);
        return;
      }
    }

    // Bebas ketuk titik mana saja di peta (termasuk laut/gunung untuk peringatan tanpa jalur)!
    final freeNodeId =
        'n_tap_${(tapPos.latitude * 10000).round().abs()}_${(tapPos.longitude * 10000).round().abs()}';
    final freeCustom = Waypoint(
      id: 'wp_$freeNodeId',
      name: tapOffRoad.isOffRoad && tapOffRoad.reasonLabel != null
          ? '${tapOffRoad.reasonLabel} (${tapPos.latitude.toStringAsFixed(3)}, ${tapPos.longitude.toStringAsFixed(3)})'
          : 'Lokasi (${tapPos.latitude.toStringAsFixed(3)}, ${tapPos.longitude.toStringAsFixed(3)})',
      district: tapOffRoad.isOffRoad
          ? 'Area Tanpa Jalur Motor'
          : OsrmRouteService.regionLabelFor(tapPos),
      nodeId: freeNodeId,
      position: tapPos,
      category: WaypointCategory.custom,
      trafficBadge: TrafficBadge.lancar,
      accentColor: const Color(0xFF014BAA),
      isCustomPin: true,
    );
    _customWaypoint = freeCustom;
    selectWaypoint(freeCustom);
  }

  RoadNode? _findNearestNodeWithin(LatLng tapPos, {required double maxKm}) {
    RoadNode? best;
    double bestKm = maxKm;
    for (final node in _map.nodes) {
      final d = haversineDistanceKm(tapPos, node.position);
      if (d <= bestKm) {
        bestKm = d;
        best = node;
      }
    }
    return best;
  }

  /// Memilih ruas jalan yang paling akurat saat pengguna mengetuk peta di Mode Edit Hambatan:
  /// 1. Ruas yang sudah pernah diedit (macet/tutup/1 arah) bila ketukan sangat dekat (<= 85 m),
  ///    sehingga ketukan berulang pada ruas yang sama tetap melanjutkannya (Sedang -> Padat -> Tutup -> Lancar).
  /// 2. Ruas pada rute aktif biru (`_activeResult.edgePath`) dalam radius 380 m agar mengetuk garis rute
  ///    tidak pernah salah mengenai gang/ruas duplikat di bawahnya.
  /// 3. Ruas jalan terlihat terdekat lainnya dalam radius 750 m.
  RoadEdge? _pickObstacleEdgeForTap(LatLng tapPos) {
    final activeEdgeIds = (_activeResult != null && _activeResult!.found)
        ? _activeResult!.edgePath.toSet()
        : const <String>{};
    final activeDynPrefix = _selectedWaypoint != null
        ? 'e_osrm_dyn_${_riderOriginNodeId}_${_selectedWaypoint!.nodeId}_'
        : null;

    RoadEdge? bestEdited;
    double bestEditedKm = 0.085;
    RoadEdge? bestActive;
    double bestActiveKm = 0.38;
    RoadEdge? bestAny;
    double bestAnyKm = 0.75;

    for (final edge in _map.edges) {
      if (edge.isJalanTikus && !_isJalanTikusMode) continue;
      // Abaikan edge dinamis bekas pasangan Start->Goal lain yang tidak relevan.
      if (edge.id.startsWith('e_osrm_dyn_') &&
          !activeEdgeIds.contains(edge.id) &&
          (activeDynPrefix == null || !edge.id.startsWith(activeDynPrefix)) &&
          edge.traffic == RoadTraffic.lancar &&
          !edge.isOneWay) {
        continue;
      }

      final d = edge.distanceToLatLngKm(tapPos);
      final isEdited = edge.traffic != RoadTraffic.lancar || edge.isOneWay;
      if (isEdited && d <= bestEditedKm) {
        bestEditedKm = d;
        bestEdited = edge;
      }
      if (activeEdgeIds.contains(edge.id) && d <= bestActiveKm) {
        bestActiveKm = d;
        bestActive = edge;
      }
      if (d <= bestAnyKm) {
        bestAnyKm = d;
        bestAny = edge;
      }
    }

    if (bestEdited != null &&
        (bestActive == null || bestEditedKm <= bestActiveKm + 0.015)) {
      return bestEdited;
    }
    return bestActive ?? bestAny;
  }

  /// Mengedit langsung ruas tertentu berdasarkan [edgeId] (mis. saat mengetuk ikon
  /// blokade merah atau panah 1 arah ungu di atas peta).
  void editEdgeObstacleById(String edgeId, {ObstacleEditTool? forceTool}) {
    final edge = _map.edgeById(edgeId);
    if (edge == null) return;
    final tool = forceTool ?? _obstacleEditTool;
    switch (tool) {
      case ObstacleEditTool.traffic:
        _cycleEdgeTraffic(edge);
        break;
      case ObstacleEditTool.block:
        _toggleEdgeBlocked(edge);
        break;
      case ObstacleEditTool.oneWay:
        _cycleEdgeOneWay(edge);
        break;
    }
  }

  static String _normalizeStreetTitle(String raw) {
    return raw
        .toLowerCase()
        .replaceAll('jalan ', 'jl ')
        .replaceAll('raya ', '')
        .replaceAll(RegExp(r'[^a-z0-9\s]'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }

  /// Menemukan ruas jalan lain yang berhimpit di badan jalan fisik yang sama
  /// (termasuk jalur kembar dual-carriageway `e_osm_` seperti Jalan Raya Petir dan
  /// ruas dinamis `e_osrm_dyn_*`) agar pengeditan macet/tutup/1 arah berlaku
  /// konsisten tanpa "bocor" lewat jalur sebelahnya — namun tidak menutup Jalan Tikus.
  List<RoadEdge> _findCoLocatedRoadEdges(RoadEdge source) {
    if (source.geometry.length < 2) return const [];
    final overlaps = <RoadEdge>[];
    final sourcePts = source.geometry;
    final srcP25 = sourcePts[
        (sourcePts.length * 0.25).floor().clamp(0, sourcePts.length - 1)];
    final srcMid = source.midpoint;
    final srcP75 = sourcePts[
        (sourcePts.length * 0.75).floor().clamp(0, sourcePts.length - 1)];
    final sourceIsDyn = source.id.startsWith('e_osrm_dyn_');
    final normSourceName = _normalizeStreetTitle(source.roadName);

    for (final other in _map.edges) {
      if (other.id == source.id || other.geometry.length < 2) continue;
      if (other.isJalanTikus && !_isJalanTikusMode) continue;
      if (source.isJalanTikus != other.isJalanTikus) continue;

      final otherIsDyn = other.id.startsWith('e_osrm_dyn_');
      final oPts = other.geometry;
      final oP25 = oPts[(oPts.length * 0.25).floor().clamp(0, oPts.length - 1)];
      final oMid = other.midpoint;
      final oP75 = oPts[(oPts.length * 0.75).floor().clamp(0, oPts.length - 1)];

      if (!sourceIsDyn && !otherIsDyn) {
        final srcBearing = bearingDegrees(sourcePts.first, sourcePts.last);
        final othBearing = bearingDegrees(oPts.first, oPts.last);
        final bearingDiff =
            (((othBearing - srcBearing + 540.0) % 360.0) - 180.0).abs();
        final isParallel = bearingDiff <= 30.0 || bearingDiff >= 150.0;
        if (!isParallel) continue;

        final sameStreetName =
            normSourceName.isNotEmpty &&
            normSourceName == _normalizeStreetTitle(other.roadName);
        final maxMidKm = sameStreetName ? 0.055 : 0.040;
        final maxQuartKm = sameStreetName ? 0.068 : 0.048;

        final oOnSrcTwin =
            source.distanceToLatLngKm(oMid) <= maxMidKm &&
            (source.distanceToLatLngKm(oP25) <= maxQuartKm ||
                source.distanceToLatLngKm(oP75) <= maxQuartKm);
        final srcOnOTwin =
            other.distanceToLatLngKm(srcMid) <= maxMidKm &&
            (other.distanceToLatLngKm(srcP25) <= maxQuartKm ||
                other.distanceToLatLngKm(srcP75) <= maxQuartKm);

        if (oOnSrcTwin || srcOnOTwin) {
          overlaps.add(other);
        }
        continue;
      }

      final otherOnSource =
          source.distanceToLatLngKm(oP25) <= 0.11 &&
          source.distanceToLatLngKm(oMid) <= 0.11 &&
          source.distanceToLatLngKm(oP75) <= 0.11;
      final sourceOnOther =
          other.distanceToLatLngKm(srcP25) <= 0.11 &&
          other.distanceToLatLngKm(srcMid) <= 0.11 &&
          other.distanceToLatLngKm(srcP75) <= 0.11;

      if (otherOnSource || sourceOnOther) {
        overlaps.add(other);
      }
    }
    return overlaps;
  }

  static OneWayDirection _alignOneWayDirection({
    required RoadEdge referenceEdge,
    required OneWayDirection referenceDir,
    required RoadEdge targetEdge,
  }) {
    if (referenceDir == OneWayDirection.none) return OneWayDirection.none;
    final refGeom = referenceEdge.geometryForDirection(
      reversed: referenceDir == OneWayDirection.reverse,
    );
    final tgtGeom = targetEdge.geometry;
    if (refGeom.length < 2 || tgtGeom.length < 2) return referenceDir;
    final refBearing = bearingDegrees(refGeom.first, refGeom.last);
    final tgtBearing = bearingDegrees(tgtGeom.first, tgtGeom.last);
    final diff = (((tgtBearing - refBearing + 540.0) % 360.0) - 180.0).abs();
    return diff <= 90.0 ? OneWayDirection.forward : OneWayDirection.reverse;
  }

  bool _isRawSerangOsmNode(String nodeId) {
    if (nodeId.startsWith('n_java_') ||
        nodeId.startsWith('n_osrm_') ||
        nodeId.startsWith('n_dyn_') ||
        nodeId.startsWith('n_pick_') ||
        nodeId.startsWith('n_tap_')) {
      return false;
    }
    return _map.edgesFrom(nodeId).any((e) => e.id.startsWith('e_osm_'));
  }

  void _cycleEdgeTraffic(RoadEdge edge) {
    final nextTraffic = switch (edge.traffic) {
      RoadTraffic.lancar => RoadTraffic.sedang,
      RoadTraffic.sedang => RoadTraffic.padat,
      RoadTraffic.padat => RoadTraffic.lancar,
      RoadTraffic.blocked => RoadTraffic.sedang,
    };
    _applyTrafficEdit(edge, nextTraffic);
  }

  void _toggleEdgeBlocked(RoadEdge edge) {
    final nextTraffic = edge.traffic == RoadTraffic.blocked
        ? RoadTraffic.lancar
        : RoadTraffic.blocked;
    _applyTrafficEdit(edge, nextTraffic);
  }

  void _applyTrafficEdit(RoadEdge edge, RoadTraffic nextTraffic) {
    if (_phase == RidePhase.riding) return;

    final prevEdgePath = _activeResult?.edgePath.join('|') ?? '';
    final updatedEdge = edge.copyWith(traffic: nextTraffic);
    final trafficText = updatedEdge.trafficLabel;
    final updates = <String, RoadEdge>{
      edge.id: updatedEdge,
    };
    for (final overlap in _findCoLocatedRoadEdges(edge)) {
      updates[overlap.id] = overlap.copyWith(traffic: nextTraffic);
    }

    _map = _map.withUpdatedEdges(updates);
    _waypoints = _recomputeWaypointBadges(_waypoints, _map);
    _cachedDynamicGraph = null;
    _cachedGraphKey = null;

    if (_selectedWaypoint != null) {
      if (_phase == RidePhase.arrived && _activeResult != null) {
        _riderOriginNodeId = _activeResult!.originNodeId;
      }
      _runSearchTo(_selectedWaypoint!, preserveObstacleEdits: true);
      final nextRes = _activeResult;
      final rerouted =
          nextRes != null &&
          nextRes.found &&
          nextRes.edgePath.join('|') != prevEdgePath;
      final avoidsBlocked =
          nextRes != null &&
          nextRes.found &&
          nextTraffic != RoadTraffic.lancar &&
          !nextRes.edgePath.contains(edge.id);
      _lastObstacleEditNotice = nextRes != null && !nextRes.found
          ? (nextRes.recommendJalanTikus
                ? '${edge.roadName} → $trafficText · Aktifkan Jalan Tikus untuk pintas motor'
                : '${edge.roadName} → $trafficText · Tidak ada jalur alternatif')
          : rerouted
          ? '${edge.roadName} → $trafficText · Rute dialihkan'
          : avoidsBlocked
          ? '${edge.roadName} → $trafficText · Rute menghindari ruas ini'
          : '${edge.roadName} → $trafficText';
      notifyListeners();
    } else {
      _lastObstacleEditNotice = '${edge.roadName} → $trafficText';
      notifyListeners();
    }
  }

  void _cycleEdgeOneWay(RoadEdge edge) {
    if (_phase == RidePhase.riding) return;

    // Jika ruas sedang dilalui rute aktif & masih 2 arah, ketukan pertama langsung
    // menerapkan 1 arah BERLAWANAN arus rute agar A* segera mengalihkan rute ke jalur lain!
    OneWayDirection? opposingActiveDir;
    final res = _activeResult;
    if (res != null && res.found && res.edgePath.isNotEmpty) {
      final idx = res.edgePath.indexOf(edge.id);
      if (idx >= 0 && idx < res.nodePath.length - 1) {
        final traversedFrom = res.nodePath[idx];
        opposingActiveDir = edge.fromNodeId == traversedFrom
            ? OneWayDirection.reverse
            : OneWayDirection.forward;
      }
    }

    final OneWayDirection nextOneWay;
    if (edge.oneWay == OneWayDirection.none) {
      final firstDir =
          opposingActiveDir ??
          (edge.defaultOneWay == OneWayDirection.reverse
              ? OneWayDirection.reverse
              : OneWayDirection.forward);
      _oneWayCycleFirstDir[edge.id] = firstDir;
      nextOneWay = firstDir;
    } else {
      final firstDir =
          _oneWayCycleFirstDir[edge.id] ??
          (edge.defaultOneWay == OneWayDirection.reverse
              ? OneWayDirection.reverse
              : OneWayDirection.forward);
      final secondDir = firstDir == OneWayDirection.forward
          ? OneWayDirection.reverse
          : OneWayDirection.forward;
      if (edge.oneWay == firstDir) {
        nextOneWay = secondDir;
      } else {
        _oneWayCycleFirstDir.remove(edge.id);
        nextOneWay = OneWayDirection.none;
      }
    }

    final prevEdgePath = _activeResult?.edgePath.join('|') ?? '';
    final updates = <String, RoadEdge>{
      edge.id: edge.copyWith(oneWay: nextOneWay),
    };
    for (final overlap in _findCoLocatedRoadEdges(edge)) {
      updates[overlap.id] = overlap.copyWith(
        oneWay: _alignOneWayDirection(
          referenceEdge: edge,
          referenceDir: nextOneWay,
          targetEdge: overlap,
        ),
      );
    }

    _map = _map.withUpdatedEdges(updates);
    _isOneWayMode = _map.activeOneWayCount > 0;
    _cachedDynamicGraph = null;
    _cachedGraphKey = null;

    final dirText = nextOneWay == OneWayDirection.none
        ? '2 Arah'
        : (opposingActiveDir != null && nextOneWay == opposingActiveDir
              ? '1 Arah (Lawan)'
              : '1 Arah');

    if (_selectedWaypoint != null) {
      if (_phase == RidePhase.arrived && _activeResult != null) {
        _riderOriginNodeId = _activeResult!.originNodeId;
      }
      _runSearchTo(_selectedWaypoint!, preserveObstacleEdits: true);
      final nextRes = _activeResult;
      final rerouted =
          nextRes != null &&
          nextRes.found &&
          nextRes.edgePath.join('|') != prevEdgePath;
      _lastObstacleEditNotice = nextRes != null && !nextRes.found
          ? (nextRes.recommendJalanTikus
                ? '${edge.roadName} → $dirText · Aktifkan Jalan Tikus untuk pintas motor'
                : '${edge.roadName} → $dirText · Tidak ada jalur alternatif')
          : rerouted
          ? '${edge.roadName} → $dirText · Rute dialihkan'
          : '${edge.roadName} → $dirText';
      notifyListeners();
    } else {
      _lastObstacleEditNotice = '${edge.roadName} → $dirText';
      notifyListeners();
    }
  }

  void _runSearchTo(
    Waypoint target, {
    bool focusCamera = false,
    bool preserveObstacleEdits = false,
  }) {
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

    final originPos = riderOriginPosition;
    final destOffRoad = OffRoadAreaDetector.detect(
      target.position,
      label: target.name,
    );
    final originOffRoad = OffRoadAreaDetector.detect(
      originPos,
      label: activeOriginLabel,
    );

    // Jika rute sudah punya segmen OSRM/OSM asli yang menghubungkan origin -> target,
    // prioritaskan evaluasi hanya di atas ruas asli agar tidak melenceng keluar jalur.
    final bool hasRoadClosures = _map.edges.any(
      (e) =>
          e.traffic == RoadTraffic.blocked ||
          e.oneWay != OneWayDirection.none,
    );
    final scopedPairEdges =
        _scopedCorridorEdgeIdsByPair['$_riderOriginNodeId->${target.nodeId}'];
    AStarResult result = _pathfinder.findPath(
      map: _map,
      originNodeId: _riderOriginNodeId,
      destinationNodeId: target.nodeId,
      allowJalanTikus: _isJalanTikusMode,
      excludeUnsnappedApprox: true,
      allowedEdgeIds: scopedPairEdges,
    );
    if (!result.found && scopedPairEdges != null) {
      result = _pathfinder.findPath(
        map: _map,
        originNodeId: _riderOriginNodeId,
        destinationNodeId: target.nodeId,
        allowJalanTikus: _isJalanTikusMode,
        excludeUnsnappedApprox: true,
      );
    }
    final bool allowUnsnappedFallback =
        !_osrmService.enabled || (!preserveObstacleEdits && !hasRoadClosures);
    if (!result.found && allowUnsnappedFallback) {
      result = _pathfinder.findPath(
        map: _map,
        originNodeId: _riderOriginNodeId,
        destinationNodeId: target.nodeId,
        allowJalanTikus: _isJalanTikusMode,
        excludeUnsnappedApprox: false,
      );
    }

    final usesApproxEdge =
        result.found &&
        result.edgePath.any(
          (id) => !(_map.edgeById(id)?.isOsrmSnapped ?? false),
        );
    final involvesDynamic =
        _riderOriginNodeId.startsWith('n_dyn_') ||
        _riderOriginNodeId.startsWith('n_pick_') ||
        _riderOriginNodeId.startsWith('n_tap_') ||
        target.nodeId.startsWith('n_dyn_') ||
        target.nodeId.startsWith('n_pick_') ||
        target.nodeId.startsWith('n_tap_');
    final bool hasEditedDynamicForPair = _map.edges.any(
      (e) =>
          e.id.startsWith(
            'e_osrm_dyn_${_riderOriginNodeId}_${target.nodeId}_',
          ) &&
          (e.traffic != RoadTraffic.lancar || e.oneWay != OneWayDirection.none),
    );
    final needsTikusRefresh =
        _isJalanTikusMode &&
        !preserveObstacleEdits &&
        !hasEditedDynamicForPair &&
        haversineDistanceKm(originPos, target.position) <= 65.0 &&
        !_map.edges.any(
          (e) =>
              e.isJalanTikus &&
              e.isOsrmSnapped &&
              e.id.startsWith(
                'e_osrm_dyn_${_riderOriginNodeId}_${target.nodeId}_',
              ),
        );
    final hasAnySnappedDynForPair =
        involvesDynamic &&
        _map.edges.any(
          (e) =>
              e.isOsrmSnapped &&
              e.id.startsWith(
                'e_osrm_dyn_${_riderOriginNodeId}_${target.nodeId}_',
              ),
        );
    final needsDynamicOsrm =
        _osrmService.enabled &&
        !preserveObstacleEdits &&
        !hasEditedDynamicForPair &&
        (!result.found ||
            usesApproxEdge ||
            (involvesDynamic && !hasAnySnappedDynForPair) ||
            needsTikusRefresh ||
            destOffRoad.isOffRoad ||
            originOffRoad.isOffRoad);

    // Jika jalur utama tertutup / tidak tersambung via jalan raya dan mode Jalan Tikus belum aktif,
    // periksa apakah rute motor Jalan Tikus masih dapat mencapai tujuan agar dapat direkomendasikan.
    if (!result.found &&
        !_isJalanTikusMode &&
        !destOffRoad.isOffRoad &&
        !originOffRoad.isOffRoad &&
        !needsDynamicOsrm) {
      final tikusProbe = _pathfinder.findPath(
        map: _map,
        originNodeId: _riderOriginNodeId,
        destinationNodeId: target.nodeId,
        allowJalanTikus: true,
        excludeUnsnappedApprox: true,
      );
      if (tikusProbe.found) {
        result = result.copyWith(
          hasNoRoadAccess: true,
          isCompletelyOffRoad: true,
          recommendJalanTikus: true,
          offRoadWarningMessage:
              'Jalan utama menuju ${target.name} tidak dapat dilalui/tertutup. '
              'Aktifkan Jalan Tikus (khusus motor) untuk menggunakan rute alternatif gang.',
        );
      } else if (preserveObstacleEdits || hasRoadClosures) {
        result = result.copyWith(
          hasNoRoadAccess: true,
          isCompletelyOffRoad: true,
          offRoadWarningMessage:
              'Tidak ada jalur motor yang tersisa menuju ${target.name} karena penutupan jalan. '
              'Buka kembali salah satu ruas atau periksa rute alternatif.',
        );
      }
    }

    // Terapkan peringatan & jalur titik-titik (gaya jalan kaki) secara instan jika
    // titik berada di laut, pulau terpisah, atau puncak gunung.
    if (destOffRoad.isOffRoad || originOffRoad.isOffRoad) {
      final warningMsg = destOffRoad.isOffRoad
          ? destOffRoad.buildWarningMessage(target.name)
          : originOffRoad.buildWarningMessage(activeOriginLabel);
      final completelyOffRoad =
          destOffRoad.isCompletelyUnreachableByRoad ||
          originOffRoad.isCompletelyUnreachableByRoad ||
          !result.found;

      if (completelyOffRoad) {
        result = result.copyWith(
          hasNoRoadAccess: true,
          isCompletelyOffRoad: true,
          offRoadWarningMessage: warningMsg,
          walkingConnectorPoints: [originPos, target.position],
          isSnappingPending: needsDynamicOsrm,
        );
      } else {
        // Jika puncak gunung/non-jalan dan offline, ubah segmen konektor terakhir jadi titik-titik jalan kaki.
        final roadPts = <LatLng>[];
        List<LatLng> walkPts = const [];
        if (result.edgePath.length >= 2) {
          final lastEdge = _map.edgeById(result.edgePath.last);
          if (lastEdge != null && !lastEdge.isOsrmSnapped) {
            final lastFromId = result.nodePath[result.nodePath.length - 2];
            final lastFromPos = _map.nodeById(lastFromId)?.position;
            if (lastFromPos != null) {
              for (int i = 0; i < result.edgePath.length - 1; i++) {
                final e = _map.edgeById(result.edgePath[i]);
                if (e == null) continue;
                final geom = e.geometryForDirection(
                  reversed: e.fromNodeId != result.nodePath[i],
                );
                for (final p in geom) {
                  if (roadPts.isEmpty ||
                      (roadPts.last.latitude - p.latitude).abs() > 1e-7 ||
                      (roadPts.last.longitude - p.longitude).abs() > 1e-7) {
                    roadPts.add(p);
                  }
                }
              }
              walkPts = [lastFromPos, target.position];
            }
          }
        }
        result = result.copyWith(
          polylinePoints: roadPts.length >= 2 ? roadPts : null,
          hasNoRoadAccess: true,
          isCompletelyOffRoad: walkPts.isEmpty && roadPts.length < 2,
          offRoadWarningMessage: warningMsg,
          walkingConnectorPoints: walkPts.isNotEmpty
              ? walkPts
              : [originPos, target.position],
          isSnappingPending: needsDynamicOsrm,
        );
      }
    } else if (needsDynamicOsrm && (usesApproxEdge || !result.found)) {
      result = result.copyWith(isSnappingPending: true);
    }

    _activeResult = result;
    _previewAlternativeIndex = -1;
    _phase = result.found ? RidePhase.searchingPath : RidePhase.idle;
    final triggerId = ++_searchTriggerId;
    if (focusCamera) {
      _cameraFocusNonce++;
    }
    notifyListeners();

    if (result.found && result.edgePath.isNotEmpty) {
      if (needsDynamicOsrm) {
        unawaited(
          _hydrateDynamicPointToPointOsrm(
            originNodeId: _riderOriginNodeId,
            destinationNodeId: target.nodeId,
            destinationName: target.name,
            triggerId: triggerId,
          ),
        );
      } else {
        unawaited(_hydrateActiveEdgesWithOsrm(result, triggerId));
      }
    }
  }

  /// Menghubungkan titik Start/Goal dinamis atau lintas kota Pulau Jawa ke geometri
  /// jalan raya nyata OSRM (non-tol + alternatif Jalan Tikus saat aktif), lalu menghitung
  /// ulang A* hanya di atas ruas jalan asli agar tidak pernah ada jalur yang keluar jalan.
  /// Jika tujuan berada di laut, gunung, atau jauh dari jalan (> 180 m), jalur motor
  /// dihentikan di titik jalan terdekat dan disambung dengan jalur titik-titik seperti jalan kaki.
  Future<void> _hydrateDynamicPointToPointOsrm({
    required String originNodeId,
    required String destinationNodeId,
    required String destinationName,
    required int triggerId,
  }) async {
    if (!_osrmService.enabled) return;
    final fromNode = _map.nodeById(originNodeId);
    final toNode = _map.nodeById(destinationNodeId);
    if (fromNode == null || toNode == null) return;

    final destDetect = OffRoadAreaDetector.detect(
      toNode.position,
      label: destinationName,
    );
    final originDetect = OffRoadAreaDetector.detect(
      fromNode.position,
      label: activeOriginLabel,
    );

    // Siapkan petunjuk simpul arteri nasional non-tol (Jalan Raya Serang-Jakarta, Pantura,
    // Bogor-Puncak-Cianjur-Bandung) untuk membantu fallback router bila Valhalla sibuk.
    final arterialViaHints = <LatLng>[];
    if (haversineDistanceKm(fromNode.position, toNode.position) >= 24.0 &&
        !destDetect.isOffRoad &&
        !originDetect.isOffRoad) {
      final backboneRef = _pathfinder.findPath(
        map: _map,
        originNodeId: originNodeId,
        destinationNodeId: destinationNodeId,
        computeAlternative: false,
        allowJalanTikus: false,
      );
      if (backboneRef.found && backboneRef.nodePath.length >= 4) {
        final majorMids = <LatLng>[];
        for (int i = 1; i < backboneRef.nodePath.length - 1; i++) {
          final n = _map.nodeById(backboneRef.nodePath[i]);
          if (n != null && n.isMajorIntersection) {
            if (haversineDistanceKm(n.position, fromNode.position) > 8.0 &&
                haversineDistanceKm(n.position, toNode.position) > 8.0) {
              majorMids.add(n.position);
            }
          }
        }
        if (majorMids.isNotEmpty) {
          final step = math.max(1, (majorMids.length / 3).ceil());
          for (int i = 0; i < majorMids.length && arterialViaHints.length < 3; i += step) {
            arterialViaHints.add(majorMids[i]);
          }
        }
      }
    }

    final pendingConnectors = <({String id, LatLng from, LatLng to})>[];
    final removableConnIds = <String>{};
    if (!destDetect.isOffRoad && !originDetect.isOffRoad) {
      for (final dynId in [originNodeId, destinationNodeId]) {
        for (final e in _map.edgesFrom(dynId)) {
          if (e.id.startsWith('e_dyn_conn_') && !e.isOsrmSnapped) {
            final fN = _map.nodeById(e.fromNodeId);
            final tN = _map.nodeById(e.toNodeId);
            if (fN != null && tN != null) {
              pendingConnectors.add((
                id: e.id,
                from: fN.position,
                to: tN.position,
              ));
              removableConnIds.add(e.id);
            }
          }
        }
      }
    }

    final routeFuture = _osrmService.fetchDynamicPointToPointRoutes(
      from: fromNode.position,
      to: toNode.position,
      includeJalanTikus: _isJalanTikusMode,
      arterialViaHints: arterialViaHints,
    );
    final connFuture = pendingConnectors.isNotEmpty
        ? _osrmService.fetchSnappedConnectors(
            connectors: pendingConnectors,
            includeJalanTikus: _isJalanTikusMode,
          )
        : Future.value(const <String, List<LatLng>>{});

    final fetchRes = await routeFuture;
    final snappedConnMap = await connFuture;
    if (_disposed || triggerId != _searchTriggerId) return;

    const double walkingGapThresholdM = 28.0;
    const double noAccessWarningThresholdM = 55.0;
    final bool destOffRoad =
        destDetect.isOffRoad ||
        fetchRes.noRouteFound ||
        fetchRes.destinationOffRoadMeters > noAccessWarningThresholdM;
    final bool originOffRoad =
        originDetect.isOffRoad ||
        fetchRes.originOffRoadMeters > noAccessWarningThresholdM;

    // Jika OSRM tidak menemukan jalur jalan raya sama sekali (mis. laut lepas / pulau terisolasi)
    if (fetchRes.paths.isEmpty) {
      final hasOffRoad =
          destOffRoad ||
          originOffRoad ||
          fetchRes.noRouteFound ||
          fetchRes.canReachViaJalanTikus;
      if (_activeResult != null) {
        final effectiveDetect = destDetect.isOffRoad
            ? destDetect
            : (originDetect.isOffRoad
                  ? originDetect
                  : const OffRoadDetection(
                      isOffRoad: true,
                      kind: OffRoadAreaKind.offRoadGeneral,
                      isCompletelyUnreachableByRoad: true,
                    ));
        final msg = fetchRes.canReachViaJalanTikus && !_isJalanTikusMode
            ? 'Jalan utama tidak dapat menembus menuju $destinationName. '
                  'Aktifkan Jalan Tikus (khusus motor) untuk mencoba rute gang.'
            : effectiveDetect.buildWarningMessage(
                destinationName,
                offRoadDistanceMeters: fetchRes.destinationOffRoadMeters,
              );
        _activeResult = _activeResult!.copyWith(
          isSnappingPending: false,
          hasNoRoadAccess: hasOffRoad,
          isCompletelyOffRoad: hasOffRoad,
          recommendJalanTikus: fetchRes.canReachViaJalanTikus && !_isJalanTikusMode,
          offRoadWarningMessage: hasOffRoad ? msg : null,
          walkingConnectorPoints: hasOffRoad
              ? [fromNode.position, toNode.position]
              : const [],
        );
        notifyListeners();
      }
      return;
    }

    final firstPath = fetchRes.paths.first;
    final double actualDestGapM =
        haversineDistanceKm(firstPath.snappedTo, toNode.position) * 1000.0;
    final double actualOriginGapM =
        haversineDistanceKm(fromNode.position, firstPath.snappedFrom) * 1000.0;
    final bool hasRealDestGap = actualDestGapM > walkingGapThresholdM;
    final bool hasRealOriginGap = actualOriginGapM > walkingGapThresholdM;
    final bool needsDestWarning =
        destOffRoad || actualDestGapM > noAccessWarningThresholdM;
    final bool needsOriginWarning =
        originOffRoad || actualOriginGapM > noAccessWarningThresholdM;
    final bool recommendTikus =
        fetchRes.canReachViaJalanTikus && !_isJalanTikusMode;
    final bool effectiveDestOffRoad = needsDestWarning;
    final bool effectiveOriginOffRoad = needsOriginWarning;

    // Jika jarak ke jalan terdekat terlalu ekstrem (> 20 km di tengah laut/hutan tanpa jalan),
    // tandai sepenuhnya tidak ada jalur motor & tampilkan garis titik-titik dari Start -> Goal.
    final bool tooFarForRoadApproach =
        (destDetect.kind == OffRoadAreaKind.seaOrWater &&
            fetchRes.destinationOffRoadMeters > 15000.0) ||
        fetchRes.destinationOffRoadMeters > 35000.0;

    if (tooFarForRoadApproach) {
      if (_activeResult != null) {
        final d = destDetect.isOffRoad
            ? destDetect
            : const OffRoadDetection(
                isOffRoad: true,
                kind: OffRoadAreaKind.seaOrWater,
                isCompletelyUnreachableByRoad: true,
              );
        _activeResult = _activeResult!.copyWith(
          isSnappingPending: false,
          hasNoRoadAccess: true,
          isCompletelyOffRoad: true,
          offRoadWarningMessage: d.buildWarningMessage(
            destinationName,
            offRoadDistanceMeters: fetchRes.destinationOffRoadMeters,
          ),
          walkingConnectorPoints: [fromNode.position, toNode.position],
        );
        notifyListeners();
      }
      return;
    }

    final extraNodes = <RoadNode>[];
    final extraEdges = <RoadEdge>[];

    // Jika tujuan berada di area tanpa jalan (atau jauh dari tepi jalan > 28 m),
    // hentikan ujung jalur motor TEPAT di titik jalan terakhir (`snappedTo`)!
    String effectiveTargetId = destinationNodeId;
    if (hasRealDestGap) {
      effectiveTargetId =
          'n_osrm_road_end_${originNodeId}_$destinationNodeId';
      extraNodes.add(
        RoadNode(
          id: effectiveTargetId,
          position: firstPath.snappedTo,
          label: 'Ujung Jalan Terdekat ($destinationName)',
          district: 'Akses Jalan Terakhir',
          isMajorIntersection: true,
        ),
      );
    }

    String effectiveOriginId = originNodeId;
    if (hasRealOriginGap) {
      effectiveOriginId =
          'n_osrm_road_start_${originNodeId}_$destinationNodeId';
      extraNodes.add(
        RoadNode(
          id: effectiveOriginId,
          position: firstPath.snappedFrom,
          label: 'Ujung Jalan Terdekat ($activeOriginLabel)',
          district: 'Akses Jalan Awal',
          isMajorIntersection: true,
        ),
      );
    }

    final primaryDuration = firstPath.durationSeconds > 0
        ? firstPath.durationSeconds
        : (firstPath.distanceKm / 48.0 * 3600.0);
    final builtEdgeIds = <String>{};

    for (int rIdx = 0; rIdx < fetchRes.paths.length; rIdx++) {
      final path = fetchRes.paths[rIdx];
      if (!SerangGeoBounds.isValidJavaPolyline(path.points)) continue;

      final segments = path.roadSegments.isNotEmpty
          ? path.roadSegments
          : <DynamicRoadSegment>[
              DynamicRoadSegment(
                points: path.points,
                roadName: path.roadName,
                regionLabel: OsrmRouteService.regionLabelFor(
                  path.points[path.points.length ~/ 2],
                ),
              ),
            ];

      // Gunakan bobot murni (1.0) untuk semua koridor arteri utama agar perbandingan
      // pergi-pulang 100% simetris dan A* selalu memilih rute terpendek & paling masuk akal.
      final pathDuration = path.durationSeconds > 0
          ? path.durationSeconds
          : (path.distanceKm / 46.0 * 3600.0);
      final double arterialWeight = (rIdx == 0 || path.isJalanTikus)
          ? 1.0
          : (pathDuration > primaryDuration * 1.12
                ? (pathDuration / math.max(1.0, primaryDuration))
                    .clamp(1.02, 1.18)
                : 1.0);

      String prevId = effectiveOriginId;
      for (int s = 0; s < segments.length; s++) {
        final seg = segments[s];
        if (seg.points.length < 2) continue;
        final isLast = s == segments.length - 1;
        final nextId = isLast
            ? effectiveTargetId
            : 'n_osrm_mid_${effectiveOriginId}_${effectiveTargetId}_${rIdx}_$s';
        final edgeId =
            'e_osrm_dyn_${effectiveOriginId}_${effectiveTargetId}_${rIdx}_$s';
        if (!isLast) {
          extraNodes.add(
            RoadNode(
              id: nextId,
              position: seg.points.last,
              label: path.isJalanTikus
                  ? 'Pintas Motor · ${seg.roadName}'
                  : seg.roadName,
              district: seg.regionLabel,
            ),
          );
        }
        extraEdges.add(
          RoadEdge(
            id: edgeId,
            fromNodeId: prevId,
            toNodeId: nextId,
            roadClass: path.isJalanTikus
                ? RoadClass.alley
                : (rIdx == 0 ? RoadClass.arterial : RoadClass.avenue),
            traffic: RoadTraffic.lancar,
            geometry: seg.points,
            roadName: seg.roadName,
            isOsrmSnapped: true,
            isMotorcycleShortcut: path.isJalanTikus,
            arterialCostFactor: arterialWeight,
            corridorLabel: path.corridorLabel,
          ),
        );
        builtEdgeIds.add(edgeId);
        prevId = nextId;
      }
    }

    if (extraEdges.isEmpty || _disposed || triggerId != _searchTriggerId) {
      return;
    }

    final staleNodePrefix =
        'n_osrm_mid_${effectiveOriginId}_${effectiveTargetId}_';
    final staleEdgePrefix =
        'e_osrm_dyn_${effectiveOriginId}_${effectiveTargetId}_';
    final connUpdates = <String, RoadEdge>{};
    final connRemovals = <String>[];
    for (final cid in removableConnIds) {
      final snappedGeom = snappedConnMap[cid];
      final origEdge = _map.edgeById(cid);
      if (snappedGeom != null && origEdge != null && snappedGeom.length >= 2) {
        connUpdates[cid] = origEdge.copyWith(
          geometry: snappedGeom,
          isOsrmSnapped: true,
        );
      } else {
        connRemovals.add(cid);
      }
    }
    if (connUpdates.isNotEmpty) {
      _map = _map.withUpdatedEdges(connUpdates);
    }
    _map = _map.withAppendedGraph(
      extraNodes: extraNodes,
      extraEdges: extraEdges,
      removeNodePrefixes: [staleNodePrefix],
      removeEdgePrefixes: [staleEdgePrefix, ...connRemovals],
    );
    _cachedDynamicGraph = null;
    _cachedGraphKey = null;

    final bool useCorridorScope =
        builtEdgeIds.isNotEmpty &&
        _shouldUseCorridorScope(fromNode.position, toNode.position);
    if (useCorridorScope) {
      if (_scopedCorridorEdgeIdsByPair.length >= 24) {
        _scopedCorridorEdgeIdsByPair.remove(
          _scopedCorridorEdgeIdsByPair.keys.first,
        );
      }
      _scopedCorridorEdgeIdsByPair['$effectiveOriginId->$effectiveTargetId'] =
          Set<String>.unmodifiable(builtEdgeIds);
    }

    if (_selectedWaypoint != null &&
        (_phase == RidePhase.searchingPath ||
            _phase == RidePhase.routeReady ||
            _phase == RidePhase.idle)) {
      // Untuk rute lintas kota/provinsi Pulau Jawa, fokuskan evaluasi A* pada seluruh
      // koridor jalan raya nyata (Optimal + Alternatif) lintas daerah agar "Jalur yang Dicek"
      // menampilkan nama jalan asli dari Banten, Jakarta, Bogor, Bandung, Sumedang, Pantura,
      // Jateng, DIY, hingga Jatim — bukan 500 simpang lokal Serang/Anyer yang tidak relevan.
      AStarResult snappedRes = _pathfinder.findPath(
        map: _map,
        originNodeId: effectiveOriginId,
        destinationNodeId: effectiveTargetId,
        allowJalanTikus: _isJalanTikusMode,
        excludeUnsnappedApprox: true,
        allowedEdgeIds: useCorridorScope ? builtEdgeIds : null,
      );
      if (!snappedRes.found && useCorridorScope) {
        snappedRes = _pathfinder.findPath(
          map: _map,
          originNodeId: effectiveOriginId,
          destinationNodeId: effectiveTargetId,
          allowJalanTikus: _isJalanTikusMode,
          excludeUnsnappedApprox: true,
        );
      }

      if (!snappedRes.found && !_isJalanTikusMode) {
        final tikusCheck = _pathfinder.findPath(
          map: _map,
          originNodeId: effectiveOriginId,
          destinationNodeId: effectiveTargetId,
          allowJalanTikus: true,
          excludeUnsnappedApprox: true,
        );
        if (tikusCheck.found) {
          snappedRes = snappedRes.copyWith(
            hasNoRoadAccess: true,
            isCompletelyOffRoad: true,
            recommendJalanTikus: true,
            offRoadWarningMessage:
                'Jalan utama terhalang/tidak tersambung menuju $destinationName. '
                'Aktifkan Jalan Tikus (khusus motor) untuk mencoba rute gang.',
          );
        }
      }

      final destWalkPts = hasRealDestGap || destDetect.isOffRoad
          ? <LatLng>[firstPath.snappedTo, toNode.position]
          : const <LatLng>[];
      final originWalkPts = hasRealOriginGap
          ? <LatLng>[fromNode.position, firstPath.snappedFrom]
          : const <LatLng>[];

      if (effectiveDestOffRoad ||
          effectiveOriginOffRoad ||
          recommendTikus ||
          destWalkPts.isNotEmpty ||
          originWalkPts.isNotEmpty) {
        final showBanner =
            effectiveDestOffRoad || effectiveOriginOffRoad || recommendTikus;
        final effectiveDetect = destDetect.isOffRoad
            ? destDetect
            : (originDetect.isOffRoad
                  ? originDetect
                  : const OffRoadDetection(
                      isOffRoad: true,
                      kind: OffRoadAreaKind.offRoadGeneral,
                      isCompletelyUnreachableByRoad: false,
                    ));
        final offRoadMeters = effectiveDestOffRoad
            ? math.max(fetchRes.destinationOffRoadMeters, actualDestGapM)
            : math.max(fetchRes.originOffRoadMeters, actualOriginGapM);
        final warningMsg = recommendTikus
            ? 'Jalan utama menuju $destinationName berhenti ±${actualDestGapM.round()} m dari lokasi. '
                  'Aktifkan Jalan Tikus (khusus motor) untuk masuk melalui jalur alternatif.'
            : effectiveDetect.buildWarningMessage(
                effectiveDestOffRoad ? destinationName : activeOriginLabel,
                offRoadDistanceMeters: offRoadMeters,
              );

        snappedRes = snappedRes.copyWith(
          hasNoRoadAccess: showBanner || snappedRes.hasNoRoadAccess,
          isCompletelyOffRoad: !snappedRes.found,
          recommendJalanTikus: recommendTikus || snappedRes.recommendJalanTikus,
          offRoadWarningMessage: showBanner
              ? (snappedRes.offRoadWarningMessage ?? warningMsg)
              : null,
          walkingConnectorPoints: destWalkPts,
          originWalkingConnectorPoints: originWalkPts,
          isSnappingPending: false,
        );
      } else {
        snappedRes = snappedRes.copyWith(isSnappingPending: false);
      }

      _activeResult = snappedRes;
      _cameraFocusNonce++;
    }
    notifyListeners();
  }

  /// Menentukan apakah rute merupakan perjalanan antarkota/lintas wilayah Pulau Jawa
  /// (di luar jaringan lokal Kota & Kab. Serang) sehingga evaluasi A* difokuskan pada
  /// graf koridor jalan raya nyata lintas provinsi (Optimal + Alternatif).
  static bool _shouldUseCorridorScope(LatLng from, LatLng to) {
    if (haversineDistanceKm(from, to) >= 18.0) return true;
    bool outsideSerang(LatLng p) =>
        p.latitude < -6.32 ||
        p.latitude > -5.92 ||
        p.longitude < 105.82 ||
        p.longitude > 106.42;
    return outsideSerang(from) || outsideSerang(to);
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
        allowJalanTikus: _isJalanTikusMode,
        excludeUnsnappedApprox: _osrmService.enabled,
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
        allowJalanTikus: _isJalanTikusMode,
        excludeUnsnappedApprox: _osrmService.enabled,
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
        _customOriginWaypoint = dest;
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
