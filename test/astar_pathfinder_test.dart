import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';
import 'package:riding_time/controllers/navigation_controller.dart';
import 'package:riding_time/engine/astar_pathfinder.dart';
import 'package:riding_time/engine/dynamic_astar_graph.dart';
import 'package:riding_time/engine/map_generator.dart';
import 'package:riding_time/engine/min_heap.dart';
import 'package:riding_time/engine/offroad_detector.dart';
import 'package:riding_time/engine/pdf_astar_solver.dart';
import 'package:riding_time/models/ride_state.dart';
import 'package:riding_time/models/road_network.dart';
import 'package:riding_time/models/waypoint.dart';
import 'package:riding_time/services/history_storage.dart';
import 'package:riding_time/services/osrm_route_service.dart';
import 'package:riding_time/services/place_search_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

RoadNetworkMap _buildTestGraph({
  required List<RoadNode> nodes,
  required List<RoadEdge> edges,
}) {
  return RoadNetworkMap(
    nodes: nodes,
    edges: edges,
  );
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  group('MinHeap & Haversine Distance', () {
    test('pops elements in ascending priority order', () {
      final heap = MinHeap<int>((a, b) => a.compareTo(b));
      for (final val in [9, 2, 7, 1, 5, 3, 8, 4, 6]) {
        heap.push(val);
      }
      final result = <int>[];
      while (heap.isNotEmpty) {
        result.add(heap.pop());
      }
      expect(result, [1, 2, 3, 4, 5, 6, 7, 8, 9]);
    });

    test('haversineDistanceKm matches real Kota Serang -> Ciruas distance (~9.1 km)', () {
      const alunAlun = LatLng(-6.1174, 106.1537);
      const ciruas = LatLng(-6.1070, 106.2355);
      final dist = haversineDistanceKm(alunAlun, ciruas);
      expect(dist, inInclusiveRange(8.8, 9.5));
    });

    test('smoothCatmullRomPolyline produces curved intermediate points preserving endpoints', () {
      const raw = [
        LatLng(-6.1174, 106.1537),
        LatLng(-6.1191, 106.1822),
        LatLng(-6.1217, 106.1962),
        LatLng(-6.1070, 106.2355),
      ];
      final smoothed = smoothCatmullRomPolyline(raw, samplesPerSegment: 6);
      expect(smoothed.length, greaterThan(raw.length * 4));
      expect(smoothed.first.latitude, closeTo(raw.first.latitude, 1e-6));
      expect(smoothed.first.longitude, closeTo(raw.first.longitude, 1e-6));
      expect(smoothed.last.latitude, closeTo(raw.last.latitude, 1e-6));
      expect(smoothed.last.longitude, closeTo(raw.last.longitude, 1e-6));
    });
  });

  group('AStarPathfinder (Geographic Haversine Graph)', () {
    const pathfinder = AStarPathfinder();

    test('finds shortest Haversine route along connected Serang road edges', () {
      const nA = RoadNode(id: 'A', position: LatLng(-6.1174, 106.1537));
      const nB = RoadNode(id: 'B', position: LatLng(-6.1190, 106.1820));
      const nC = RoadNode(id: 'C', position: LatLng(-6.1070, 106.2355));
      const nD = RoadNode(id: 'D', position: LatLng(-6.1650, 106.1900));

      final map = _buildTestGraph(
        nodes: const [nA, nB, nC, nD],
        edges: [
          RoadEdge(
            id: 'e_ab',
            fromNodeId: 'A',
            toNodeId: 'B',
            roadClass: RoadClass.arterial,
            traffic: RoadTraffic.lancar,
            geometry: [nA.position, nB.position],
          ),
          RoadEdge(
            id: 'e_bc',
            fromNodeId: 'B',
            toNodeId: 'C',
            roadClass: RoadClass.arterial,
            traffic: RoadTraffic.lancar,
            geometry: [nB.position, nC.position],
          ),
          RoadEdge(
            id: 'e_ad',
            fromNodeId: 'A',
            toNodeId: 'D',
            roadClass: RoadClass.street,
            traffic: RoadTraffic.lancar,
            geometry: [nA.position, nD.position],
          ),
          RoadEdge(
            id: 'e_dc',
            fromNodeId: 'D',
            toNodeId: 'C',
            roadClass: RoadClass.street,
            traffic: RoadTraffic.lancar,
            geometry: [nD.position, nC.position],
          ),
        ],
      );

      final result = pathfinder.findPath(
        map: map,
        originNodeId: 'A',
        destinationNodeId: 'C',
      );

      expect(result.found, isTrue);
      expect(result.nodePath, ['A', 'B', 'C']);
      expect(result.edgePath, ['e_ab', 'e_bc']);
      expect(result.metrics.totalDistanceKm, greaterThan(8.5));
      expect(result.steps, isNotEmpty);
      expect(result.turnInstructions, isNotEmpty);
    });

    test('computes distinct alternative route when corridor has at least 3 segments', () {
      const nA = RoadNode(id: 'A', position: LatLng(-6.1174, 106.1537));
      const nB = RoadNode(id: 'B', position: LatLng(-6.1180, 106.1750));
      const nC = RoadNode(id: 'C', position: LatLng(-6.1190, 106.2050));
      const nD = RoadNode(id: 'D', position: LatLng(-6.1070, 106.2355));
      const nE = RoadNode(id: 'E', position: LatLng(-6.1450, 106.1950));

      final map = _buildTestGraph(
        nodes: const [nA, nB, nC, nD, nE],
        edges: [
          RoadEdge(
            id: 'e_ab',
            fromNodeId: 'A',
            toNodeId: 'B',
            roadClass: RoadClass.arterial,
            traffic: RoadTraffic.lancar,
            geometry: [nA.position, nB.position],
          ),
          RoadEdge(
            id: 'e_bc',
            fromNodeId: 'B',
            toNodeId: 'C',
            roadClass: RoadClass.arterial,
            traffic: RoadTraffic.lancar,
            geometry: [nB.position, nC.position],
          ),
          RoadEdge(
            id: 'e_cd',
            fromNodeId: 'C',
            toNodeId: 'D',
            roadClass: RoadClass.arterial,
            traffic: RoadTraffic.lancar,
            geometry: [nC.position, nD.position],
          ),
          RoadEdge(
            id: 'e_ae',
            fromNodeId: 'A',
            toNodeId: 'E',
            roadClass: RoadClass.avenue,
            traffic: RoadTraffic.lancar,
            geometry: [nA.position, nE.position],
          ),
          RoadEdge(
            id: 'e_ed',
            fromNodeId: 'E',
            toNodeId: 'D',
            roadClass: RoadClass.avenue,
            traffic: RoadTraffic.lancar,
            geometry: [nE.position, nD.position],
          ),
        ],
      );

      final result = pathfinder.findPath(
        map: map,
        originNodeId: 'A',
        destinationNodeId: 'D',
      );

      expect(result.found, isTrue);
      expect(result.edgePath, ['e_ab', 'e_bc', 'e_cd']);
      expect(result.hasAlternative, isTrue);
      expect(result.alternativeEdgePath, ['e_ae', 'e_ed']);
    });

    test('avoids blocked road edges via optimal detour', () {
      const nA = RoadNode(id: 'A', position: LatLng(-6.1174, 106.1537));
      const nB = RoadNode(id: 'B', position: LatLng(-6.1180, 106.1820));
      const nC = RoadNode(id: 'C', position: LatLng(-6.1070, 106.2355));
      const nD = RoadNode(id: 'D', position: LatLng(-6.1400, 106.1900));

      final map = _buildTestGraph(
        nodes: const [nA, nB, nC, nD],
        edges: [
          RoadEdge(
            id: 'e_ab',
            fromNodeId: 'A',
            toNodeId: 'B',
            roadClass: RoadClass.avenue,
            traffic: RoadTraffic.padat,
            geometry: [nA.position, nB.position],
          ),
          RoadEdge(
            id: 'e_bc',
            fromNodeId: 'B',
            toNodeId: 'C',
            roadClass: RoadClass.avenue,
            traffic: RoadTraffic.blocked,
            geometry: [nB.position, nC.position],
          ),
          RoadEdge(
            id: 'e_ad',
            fromNodeId: 'A',
            toNodeId: 'D',
            roadClass: RoadClass.arterial,
            traffic: RoadTraffic.lancar,
            geometry: [nA.position, nD.position],
          ),
          RoadEdge(
            id: 'e_dc',
            fromNodeId: 'D',
            toNodeId: 'C',
            roadClass: RoadClass.arterial,
            traffic: RoadTraffic.lancar,
            geometry: [nD.position, nC.position],
          ),
        ],
      );

      final result = pathfinder.findPath(
        map: map,
        originNodeId: 'A',
        destinationNodeId: 'C',
      );

      expect(result.found, isTrue);
      expect(result.nodePath, ['A', 'D', 'C']);
      expect(result.edgePath, ['e_ad', 'e_dc']);
    });

    test('returns found=false when Goal State node is disconnected', () {
      const nA = RoadNode(id: 'A', position: LatLng(-6.1174, 106.1537));
      const nB = RoadNode(id: 'B', position: LatLng(-6.1180, 106.1820));
      const nIsolated = RoadNode(id: 'Z', position: LatLng(-6.2045, 106.3640));

      final map = _buildTestGraph(
        nodes: const [nA, nB, nIsolated],
        edges: [
          RoadEdge(
            id: 'e_ab',
            fromNodeId: 'A',
            toNodeId: 'B',
            roadClass: RoadClass.avenue,
            traffic: RoadTraffic.lancar,
            geometry: [nA.position, nB.position],
          ),
        ],
      );

      final result = pathfinder.findPath(
        map: map,
        originNodeId: 'A',
        destinationNodeId: 'Z',
      );

      expect(result.found, isFalse);
      expect(result.nodePath, isEmpty);
      expect(result.edgePath, isEmpty);
    });

    test('computes g(n) from real edge.geometry polyline length and excludes explored-only dead ends from optimalPath', () {
      const nStart = RoadNode(id: 'S', position: LatLng(-6.1174, 106.1537));
      const nWinding = RoadNode(id: 'W', position: LatLng(-6.1180, 106.1780));
      const nDirect = RoadNode(id: 'D', position: LatLng(-6.1260, 106.1780));
      const nDeadEnd = RoadNode(id: 'X', position: LatLng(-6.1020, 106.1750));
      const nGoal = RoadNode(id: 'G', position: LatLng(-6.1174, 106.2050));

      // Jalur S -> W sangat berkelok panjang sehingga panjang geometri nyata jauh melebihi garis lurus.
      final windingGeom = <LatLng>[
        nStart.position,
        const LatLng(-6.0900, 106.1620),
        const LatLng(-6.1450, 106.1700),
        nWinding.position,
      ];

      final map = _buildTestGraph(
        nodes: const [nStart, nWinding, nDirect, nDeadEnd, nGoal],
        edges: [
          RoadEdge(
            id: 'e_sw_winding',
            fromNodeId: 'S',
            toNodeId: 'W',
            roadClass: RoadClass.arterial,
            traffic: RoadTraffic.lancar,
            geometry: windingGeom,
          ),
          RoadEdge(
            id: 'e_wg',
            fromNodeId: 'W',
            toNodeId: 'G',
            roadClass: RoadClass.arterial,
            traffic: RoadTraffic.lancar,
            geometry: [nWinding.position, nGoal.position],
          ),
          RoadEdge(
            id: 'e_sd',
            fromNodeId: 'S',
            toNodeId: 'D',
            roadClass: RoadClass.arterial,
            traffic: RoadTraffic.lancar,
            geometry: [nStart.position, nDirect.position],
          ),
          RoadEdge(
            id: 'e_dg',
            fromNodeId: 'D',
            toNodeId: 'G',
            roadClass: RoadClass.arterial,
            traffic: RoadTraffic.lancar,
            geometry: [nDirect.position, nGoal.position],
          ),
          RoadEdge(
            id: 'e_sx_dead',
            fromNodeId: 'S',
            toNodeId: 'X',
            roadClass: RoadClass.street,
            traffic: RoadTraffic.lancar,
            geometry: [nStart.position, nDeadEnd.position],
          ),
        ],
      );

      final result = pathfinder.findPath(
        map: map,
        originNodeId: 'S',
        destinationNodeId: 'G',
      );

      expect(result.found, isTrue);
      // Harus memilih D (lebih pendek secara geometri jalan nyata), bukan W yang berkelok panjang.
      expect(result.nodePath, ['S', 'D', 'G']);
      expect(result.edgePath, ['e_sd', 'e_dg']);
      expect(result.nodePath.contains('X'), isFalse);
      expect(result.nodePath.contains('W'), isFalse);

      // Total jarak dan polylinePoints persis cocok dengan panjang gabungan edge.geometry.
      final expectedKm =
          map.edgeById('e_sd')!.distanceKm + map.edgeById('e_dg')!.distanceKm;
      expect(result.metrics.totalDistanceKm, closeTo(expectedKm, 1e-6));
      expect(
        RoadNetworkMap.computePolylineKm(result.polylinePoints),
        closeTo(expectedKm, 1e-5),
      );
      // Heuristik di Goal State harus 0 dan f(G) == g(G) == totalDistanceKm saat lancar.
      expect(result.steps.last.hScore, closeTo(0.0, 1e-6));
      expect(result.steps.last.gScore, closeTo(expectedKm, 1e-6));
      expect(result.steps.last.fScore, closeTo(expectedKm, 1e-6));
    });

    test('routes direct Serang corridors without Taktakan/Kaligandu detours or branch-leaf U-turns', () {
      const generator = MapGenerator();
      final scenario = generator.generate(seed: 202604);
      final map = scenario.map;

      // 1. Koridor Barat-Utara: Alun-Alun -> Kramatwatu lewat Jalan Raya Cilegon nyata OSM, TIDAK lewat Taktakan.
      final toKramatwatu = pathfinder.findPath(
        map: map,
        originNodeId: 'n_alun_alun',
        destinationNodeId: 'n_kramatwatu',
      );
      expect(toKramatwatu.found, isTrue);
      expect(toKramatwatu.metrics.totalDistanceKm, inInclusiveRange(9.0, 11.0));
      expect(toKramatwatu.nodePath, isNot(contains('n_taktakan')));
      final kramatRoads = toKramatwatu.edgePath
          .map((id) => map.edgeById(id)!.roadName)
          .join(' | ');
      expect(kramatRoads, contains('Jalan Raya Cilegon'));

      // 2. Koridor Pusat Kota: SMKN 1 Kota Serang <-> Alun-Alun langsung lewat jalan kota nyata (< 3 km).
      final smknToAlun = pathfinder.findPath(
        map: map,
        originNodeId: 'n_smkn1',
        destinationNodeId: 'n_alun_alun',
      );
      expect(smknToAlun.found, isTrue);
      expect(smknToAlun.metrics.totalDistanceKm, lessThan(3.0));

      // 3. Koridor Timur: Alun-Alun -> Cikande lurus di Jalan Raya Serang Jakarta nyata OSM (~26-29 km, bebas tol).
      final toCikande = pathfinder.findPath(
        map: map,
        originNodeId: 'n_alun_alun',
        destinationNodeId: 'n_cikande',
      );
      expect(toCikande.found, isTrue);
      expect(toCikande.metrics.totalDistanceKm, inInclusiveRange(25.5, 29.0));
      final cikandeRoads = toCikande.edgePath
          .map((id) => map.edgeById(id)!.roadName)
          .join(' | ');
      expect(cikandeRoads, contains('Jalan Raya Serang Jakarta'));
      expect(cikandeRoads.toLowerCase(), isNot(contains('jalan tol')));
    });

    test('NavigationController.activeRouteDistanceKm stays synchronized with active A* result', () {
      final ctrl = NavigationController(storage: HistoryStorage.memory());
      addTearDown(ctrl.dispose);

      expect(ctrl.activeResult?.found, isTrue);
      expect(
        ctrl.activeRouteDistanceKm,
        closeTo(ctrl.activeResult!.metrics.totalDistanceKm, 1e-6),
      );
      expect(ctrl.activeRouteDistanceKm, greaterThan(0));

      final wpAnyer = ctrl.waypoints.firstWhere((w) => w.name == 'Pantai Anyer');
      ctrl.selectWaypoint(wpAnyer);
      expect(
        ctrl.activeRouteDistanceKm,
        closeTo(ctrl.activeResult!.metrics.totalDistanceKm, 1e-6),
      );
      expect(ctrl.activeRouteDistanceKm, greaterThan(25.0));
    });

    test('respects one-way street directions in A* pathfinder and NavigationController obstacle mode', () {
      const nA = RoadNode(id: 'A', position: LatLng(-6.1180, 106.1540));
      const nB = RoadNode(id: 'B', position: LatLng(-6.1180, 106.1640));
      const nC = RoadNode(id: 'C', position: LatLng(-6.1220, 106.1590));

      final map = _buildTestGraph(
        nodes: const [nA, nB, nC],
        edges: [
          RoadEdge(
            id: 'e_ab_oneway_rev',
            fromNodeId: 'A',
            toNodeId: 'B',
            roadClass: RoadClass.arterial,
            traffic: RoadTraffic.lancar,
            geometry: [nA.position, nB.position],
            oneWay: OneWayDirection.reverse, // Hanya B -> A
          ),
          RoadEdge(
            id: 'e_ac',
            fromNodeId: 'A',
            toNodeId: 'C',
            roadClass: RoadClass.avenue,
            traffic: RoadTraffic.lancar,
            geometry: [nA.position, nC.position],
          ),
          RoadEdge(
            id: 'e_cb',
            fromNodeId: 'C',
            toNodeId: 'B',
            roadClass: RoadClass.avenue,
            traffic: RoadTraffic.lancar,
            geometry: [nC.position, nB.position],
          ),
        ],
      );

      final aToB = pathfinder.findPath(
        map: map,
        originNodeId: 'A',
        destinationNodeId: 'B',
      );
      expect(aToB.found, isTrue);
      expect(aToB.nodePath, ['A', 'C', 'B']);

      final bToA = pathfinder.findPath(
        map: map,
        originNodeId: 'B',
        destinationNodeId: 'A',
      );
      expect(bToA.found, isTrue);
      expect(bToA.nodePath, ['B', 'A']);

      // Uji integrasi di NavigationController: pencarian "alun2", mode 1 arah, & mode bersih.
      final ctrl = NavigationController(storage: HistoryStorage.memory());
      addTearDown(ctrl.dispose);

      ctrl.setSearchQuery('alun2');
      expect(
        ctrl.filteredSearchWaypoints.any((w) => w.nodeId == 'n_alun_alun'),
        isTrue,
      );
      ctrl.clearSearchFilters();

      // Mode edit hambatan tidak memaksa Mode 1 Arah; Mode 1 Arah diatur terpusat lewat Pengaturan.
      expect(ctrl.isOneWayMode, isFalse);
      ctrl.toggleEditObstaclesMode();
      expect(ctrl.isEditObstaclesMode, isTrue);
      expect(ctrl.isOneWayMode, isFalse);

      // Aktifkan Mode 1 Arah dari pengaturan controller.
      ctrl.setOneWayMode(true);
      expect(ctrl.isOneWayMode, isTrue);
      expect(ctrl.activeOneWayEdgeCount, greaterThanOrEqualTo(60));

      // Preset Mall of Serang -> Alun-Alun wajib lewat putar balik 1 arah Mall.
      ctrl.selectPresetRoute('n_ciceri', 'n_alun_alun', enableOneWay: true);
      expect(ctrl.activeResult?.found, isTrue);
      expect(
        ctrl.activeResult!.edgePath,
        contains('e_osm_202_n_osm_95-n_osm_130'),
      );

      // Mode bersih mematikan 1 arah & mengembalikan ke rute 2 arah, lalu pulih saat dimatikan.
      ctrl.setNoObstaclesMode(true);
      expect(ctrl.isOneWayMode, isFalse);
      expect(ctrl.activeOneWayEdgeCount, 0);
      expect(
        ctrl.activeResult!.edgePath,
        isNot(contains('e_osm_202_n_osm_95-n_osm_130')),
      );

      ctrl.setNoObstaclesMode(false);
      expect(ctrl.isOneWayMode, isTrue);
      expect(ctrl.activeOneWayEdgeCount, greaterThanOrEqualTo(60));
    });

    test('persists Mode 1 Arah & Jalan Tikus settings, supports free Start/Goal, Swap, custom Java place, and PlaceSearchService categories', () async {
      final sharedStorage = HistoryStorage.memory();
      final ctrl1 = NavigationController(storage: sharedStorage);
      await ctrl1.storageReady;

      // 1. Uji persistensi Mode 1 Arah & Jalan Tikus melalui SharedPreferences.
      ctrl1.setOneWayMode(true);
      ctrl1.setJalanTikusMode(true);
      expect(ctrl1.isOneWayMode, isTrue);
      expect(ctrl1.isJalanTikusMode, isTrue);
      await Future<void>.delayed(const Duration(milliseconds: 40));

      // 2. Uji bebas pilih Start State, Goal State, dan Swap Start <-> Goal.
      final jakartaWp = ctrl1.waypoints.firstWhere(
        (w) => w.nodeId == 'n_jakarta',
      );
      final bandungWp = ctrl1.waypoints.firstWhere(
        (w) => w.nodeId == 'n_bandung',
      );
      ctrl1.setOriginWaypoint(jakartaWp);
      ctrl1.selectWaypoint(bandungWp);
      expect(ctrl1.riderOriginNodeId, 'n_jakarta');
      expect(ctrl1.selectedWaypoint?.nodeId, 'n_bandung');
      expect(ctrl1.activeResult?.found, isTrue);

      ctrl1.swapOriginAndDestination();
      expect(ctrl1.riderOriginNodeId, 'n_bandung');
      expect(ctrl1.selectedWaypoint?.nodeId, 'n_jakarta');
      expect(ctrl1.activeResult?.found, isTrue);

      // 3. Uji lokasi acak real-time se-Pulau Jawa (mis. Stasiun Depok Baru) langsung dipetakan & dihitung A*.
      const customDepok = PlaceSearchResult(
        id: 'test_depok',
        name: 'Stasiun Depok Baru',
        subtitle: 'Depok, Jawa Barat',
        position: LatLng(-6.3905, 106.8216),
        category: WaypointCategory.transit,
        categoryBadge: 'Transportasi',
        source: 'photon',
      );
      ctrl1.setCustomPlaceAsDestination(customDepok);
      expect(ctrl1.selectedWaypoint?.name, 'Stasiun Depok Baru');
      expect(ctrl1.activeResult?.found, isTrue);
      expect(ctrl1.activeResult!.routeCandidates, isNotEmpty);

      // 4. Uji klasifikasi kategori otomatis PlaceSearchService.
      expect(
        PlaceSearchService.classifyPlace(
          name: 'Jl. Margonda Raya',
          subtitle: 'Depok, Jawa Barat',
          osmKey: 'highway',
          osmValue: 'primary',
        ).$1,
        WaypointCategory.road,
      );
      expect(
        PlaceSearchService.classifyPlace(
          name: 'Perumahan Taman Graha Asri',
          subtitle: 'Kota Serang, Banten',
          osmKey: 'place',
          osmValue: 'neighbourhood',
        ).$1,
        WaypointCategory.residential,
      );
      expect(
        PlaceSearchService.classifyPlace(
          name: 'Universitas Indonesia',
          subtitle: 'Depok, Jawa Barat',
          osmKey: 'amenity',
          osmValue: 'university',
        ).$1,
        WaypointCategory.campus,
      );
      expect(
        PlaceSearchService.classifyPlace(
          name: 'SMAN 1 Bandung',
          subtitle: 'Bandung, Jawa Barat',
          osmKey: 'amenity',
          osmValue: 'school',
        ).$1,
        WaypointCategory.school,
      );
      expect(
        PlaceSearchService.classifyPlace(
          name: 'Stasiun Gambir',
          subtitle: 'Jakarta Pusat, DKI Jakarta',
          osmKey: 'railway',
          osmValue: 'station',
        ).$1,
        WaypointCategory.transit,
      );
      expect(
        PlaceSearchService.classifyPlace(
          name: 'RSUP Dr. Hasan Sadikin',
          subtitle: 'Bandung, Jawa Barat',
          osmKey: 'amenity',
          osmValue: 'hospital',
        ).$1,
        WaypointCategory.hospital,
      );

      // 5. Uji persistensi penuh (Mode 1 Arah, Jalan Tikus, kecepatan, panel, & lokasi kustom UNPAM).
      ctrl1.setSearchSpeed(SearchSpeed.fast);
      ctrl1.setSimulationSpeed(SimulationSpeed.x2);
      ctrl1.setNotificationsEnabled(false);
      await Future<void>.delayed(const Duration(milliseconds: 40));
      ctrl1.dispose();

      // Buka ulang controller baru dan pastikan seluruh data & pengaturan tetap tersimpan.
      final ctrl2 = NavigationController(storage: sharedStorage);
      await ctrl2.storageReady;
      expect(ctrl2.isOneWayMode, isTrue);
      expect(ctrl2.isJalanTikusMode, isTrue);
      expect(ctrl2.searchSpeed, SearchSpeed.fast);
      expect(ctrl2.simulationSpeed, SimulationSpeed.x2);
      expect(ctrl2.notificationsEnabled, isFalse);
      expect(ctrl2.customWaypoint?.name, 'Stasiun Depok Baru');

      // 6. Uji pencarian instan lengkap (FIKES UNIBA, kampus, daerah, laut, gunung) & deteksi tanpa jalur.
      final fikesHits = PlaceSearchService.searchInstantCatalog('fikes uniba');
      expect(fikesHits, isNotEmpty);
      expect(fikesHits.first.name.toLowerCase(), contains('fikes'));
      expect(fikesHits.first.name.toLowerCase(), contains('uniba'));

      final fikesOnlyHits = PlaceSearchService.searchInstantCatalog('fikes');
      expect(fikesOnlyHits, isNotEmpty);

      final unpamHits = PlaceSearchService.searchInstantCatalog('unpam');
      expect(unpamHits.length, greaterThanOrEqualTo(3));
      expect(
        unpamHits.any((p) => p.name.toLowerCase().contains('serang')),
        isTrue,
      );
      expect(
        unpamHits.any((p) => p.name.toLowerCase().contains('pamulang')),
        isTrue,
      );

      // Uji parsing koordinat langsung & tautan Google Maps.
      final parsedCoord = PlaceSearchService.tryParseDirectCoordinate(
        'https://maps.google.com/?q=-6.3445,106.7373',
      );
      expect(parsedCoord, isNotNull);
      expect(parsedCoord!.position.latitude, closeTo(-6.3445, 1e-4));
      expect(parsedCoord.position.longitude, closeTo(106.7373, 1e-4));

      // Uji decoder polyline6 Valhalla tidak mengalami overflow pada lintang negatif Pulau Jawa.
      final vPts = OsrmRouteService.decodePolyline6('v{_jI{vqfS?`A');
      expect(vPts.length, 2);
      expect(vPts.first.latitude.isFinite, isTrue);
      expect(vPts.first.longitude.isFinite, isTrue);

      // Uji rencana multi-koridor arteri Pulau Jawa: Yogyakarta, Surabaya, & simetri Bandung <-> Serang.
      const serangPos = LatLng(-6.1174, 106.1537);
      const jogjaPos = LatLng(-7.7928, 110.3658);
      const surabayaPos = LatLng(-7.2458, 112.7378);
      const telkomBandungPos = LatLng(-6.9733, 107.6303);

      final jogjaPlans = OsrmRouteService.buildJavaCorridorPlans(serangPos, jogjaPos);
      expect(jogjaPlans.length, 3);
      expect(jogjaPlans.any((p) => p.label.contains('Bandung')), isTrue);
      expect(jogjaPlans.any((p) => p.label.contains('Pantura')), isTrue);

      final sbyPlans = OsrmRouteService.buildJavaCorridorPlans(serangPos, surabayaPos);
      expect(sbyPlans.length, 3);
      expect(sbyPlans.any((p) => p.label.contains('Pantura')), isTrue);
      expect(sbyPlans.any((p) => p.label.contains('Solo')), isTrue);

      final goBandung = OsrmRouteService.buildJavaCorridorPlans(serangPos, telkomBandungPos);
      final backSerang = OsrmRouteService.buildJavaCorridorPlans(telkomBandungPos, serangPos);
      expect(goBandung.length, 2);
      expect(backSerang.length, 2);
      expect(goBandung.first.label, backSerang.first.label);
      expect(backSerang.first.viaPoints.reversed.toList(), goBandung.first.viaPoints);

      // Uji deteksi area tanpa jalan (Laut Jawa, Selat Sunda, Gunung Merapi, Pulau Tunda)
      // dan pastikan kota daratan pesisir tidak terkena false-positive.
      expect(
        OffRoadAreaDetector.detect(const LatLng(-5.55, 106.45), label: 'Laut Jawa').isOffRoad,
        isTrue,
      );
      expect(
        OffRoadAreaDetector.detect(const LatLng(-6.10, 105.55), label: 'Selat Sunda').isOffRoad,
        isTrue,
      );
      expect(
        OffRoadAreaDetector.detect(const LatLng(-7.5407, 110.4457), label: 'Puncak Gunung Merapi').isOffRoad,
        isTrue,
      );
      expect(
        OffRoadAreaDetector.detect(const LatLng(-6.1174, 106.1537), label: 'Alun-Alun Kota Serang').isOffRoad,
        isFalse,
      );
      expect(
        OffRoadAreaDetector.detect(const LatLng(-6.1754, 106.8272), label: 'Monas · Jakarta Pusat').isOffRoad,
        isFalse,
      );
      expect(
        OffRoadAreaDetector.detect(const LatLng(-6.12057, 106.19100), label: 'FIKES UNIBA').isOffRoad,
        isFalse,
      );

      // Uji memilih tujuan Laut Jawa & Puncak Gunung Karang menghasilkan peringatan + jalur titik-titik.
      final lautPlace = PlaceSearchService.searchInstantCatalog('laut jawa').first;
      ctrl2.setCustomPlaceAsDestination(lautPlace);
      expect(ctrl2.activeResult?.hasNoRoadAccess, isTrue);
      expect(ctrl2.activeResult?.isCompletelyOffRoad, isTrue);
      expect(ctrl2.activeResult?.offRoadWarningMessage, contains('Tidak ada jalur'));
      expect(ctrl2.activeResult?.walkingConnectorPoints.length, greaterThanOrEqualTo(2));

      final gunungPlace = PlaceSearchService.searchInstantCatalog('gunung karang').first;
      ctrl2.setCustomPlaceAsDestination(gunungPlace);
      expect(ctrl2.activeResult?.hasNoRoadAccess, isTrue);
      expect(ctrl2.activeResult?.offRoadWarningMessage, contains('Tidak ada jalur'));
      expect(ctrl2.activeResult?.walkingConnectorPoints.length, greaterThanOrEqualTo(2));

      ctrl2.dispose();
    });
  });

  group('PdfAStarSolver (Serang Haversine Reference Alun-Alun -> Anyer)', () {
    test('solves optimal Haversine path from Start State S to Goal State G', () {
      const solver = PdfAStarSolver();
      final solution = solver.solve();

      expect(solution.steps, isNotEmpty);
      expect(solution.steps.last.isGoalReached, isTrue);
      expect(solution.optimalPath.first, PdfAStarSolver.startNodeId);
      expect(solution.optimalPath.last, PdfAStarSolver.goalNodeId);
      expect(solution.optimalG, greaterThan(25.0));
      expect(solution.optimalH, closeTo(0.0, 1e-6));
      expect(solution.optimalF, closeTo(solution.optimalG, 1e-6));
    });
  });

  group('DynamicAStarGraphBuilder (Destination-Driven Serang Haversine Graph)', () {
    test('builds distinct graph topologies and dynamic page counts for different Serang Goal States', () {
      const generator = MapGenerator();
      const pathfinder = AStarPathfinder();
      const builder = DynamicAStarGraphBuilder();

      final scenario = generator.generate(seed: 202604);
      final wpNear = scenario.waypoints.firstWhere(
        (w) => w.name == 'Terminal Pakupatan',
      );
      final wpFar = scenario.waypoints.firstWhere(
        (w) => w.name == 'Pantai Anyer',
      );

      final resNear = pathfinder.findPath(
        map: scenario.map,
        originNodeId: scenario.initialOriginNodeId,
        destinationNodeId: wpNear.nodeId,
      );
      final resFar = pathfinder.findPath(
        map: scenario.map,
        originNodeId: scenario.initialOriginNodeId,
        destinationNodeId: wpFar.nodeId,
      );

      final graphNear = builder.build(
        map: scenario.map,
        result: resNear,
        originNodeId: scenario.initialOriginNodeId,
        destinationNodeId: wpNear.nodeId,
        originName: 'Alun-Alun Kota Serang',
        destinationName: wpNear.name,
        destinationDistrict: wpNear.district,
      );
      final graphFar = builder.build(
        map: scenario.map,
        result: resFar,
        originNodeId: scenario.initialOriginNodeId,
        destinationNodeId: wpFar.nodeId,
        originName: 'Alun-Alun Kota Serang',
        destinationName: wpFar.name,
        destinationDistrict: wpFar.district,
      );

      expect(graphNear.isValid, isTrue);
      expect(graphFar.isValid, isTrue);
      expect(graphNear.routeKey, isNot(graphFar.routeKey));
      expect(graphNear.pages.last.isGoalReached, isTrue);
      expect(graphFar.pages.last.isGoalReached, isTrue);
      expect(graphFar.optimalDistanceKm, greaterThan(graphNear.optimalDistanceKm));
      expect(graphNear.optimalPathIds.last, wpNear.nodeId);
      expect(graphFar.optimalPathIds.last, wpFar.nodeId);
      expect(graphFar.nodes.length, lessThanOrEqualTo(24));
      expect(graphFar.edges, isNotEmpty);
      expect(
        graphFar.edges.every((e) => e.normalizedGeometry.length >= 2),
        isTrue,
      );
    });
  });

  group('Persistent History & Delete History (Serang Goal States)', () {
    test('persists completed trips and saved Goal States across restarts and permanently honors deletions', () async {
      final sharedStorage = HistoryStorage.memory();

      final session1 = NavigationController(storage: sharedStorage);
      await session1.storageReady;

      final targetUntirta = session1.waypoints.firstWhere(
        (w) => w.name == 'UNTIRTA Sindangsari',
      );
      final targetCikande = session1.waypoints.firstWhere(
        (w) => w.name == 'Cikande',
      );

      session1.selectWaypoint(targetUntirta);
      session1.startOrResumeRide();
      session1.onRideCompleted();
      session1.toggleSaveWaypoint(targetCikande);

      expect(session1.completedRidesCount, 1);
      expect(
        session1.history.any(
          (e) =>
              e.destinationName == 'UNTIRTA Sindangsari' &&
              e.status == HistoryEntryStatus.selesai,
        ),
        isTrue,
      );
      expect(session1.isWaypointSaved(targetCikande.id), isTrue);

      await Future<void>.delayed(const Duration(milliseconds: 20));
      session1.dispose();

      final session2 = NavigationController(storage: sharedStorage);
      await session2.storageReady;

      expect(session2.completedRidesCount, 1);
      expect(session2.cumulativeDistanceKm, greaterThan(0));
      // Pastikan posisi rider menetap di tujuan terakhir (UNTIRTA Sindangsari) saat APK dibuka ulang.
      expect(session2.riderOriginNodeId, targetUntirta.nodeId);
      expect(session2.phase, RidePhase.arrived);
      expect(session2.rideProgress.value, 1.0);
      expect(session2.selectedWaypoint?.nodeId, targetUntirta.nodeId);
      expect(
        session2.history.any(
          (e) =>
              e.destinationName == 'UNTIRTA Sindangsari' &&
              e.status == HistoryEntryStatus.selesai,
        ),
        isTrue,
      );
      expect(session2.isWaypointSaved(targetCikande.id), isTrue);

      final untirtaEntry = session2.history.firstWhere(
        (e) => e.destinationName == 'UNTIRTA Sindangsari',
      );
      final removedIdx = session2.deleteHistoryEntry(untirtaEntry);
      expect(removedIdx, greaterThanOrEqualTo(0));
      expect(
        session2.history.any((e) => e.isSameRecord(untirtaEntry)),
        isFalse,
      );

      session2.restoreHistoryEntry(untirtaEntry, index: removedIdx);
      expect(
        session2.history.any((e) => e.isSameRecord(untirtaEntry)),
        isTrue,
      );

      // Uji hapus multi-select (pilih beberapa riwayat non-Cikande sekaligus).
      final multiToDelete = session2.history
          .where((e) => e.waypointId != targetCikande.id)
          .take(2)
          .toList();
      final multiRemoved = session2.deleteHistoryEntries(multiToDelete);
      expect(multiRemoved, 2);
      for (final deleted in multiToDelete) {
        expect(
          session2.history.any((e) => e.isSameRecord(deleted)),
          isFalse,
        );
      }

      final removedNonSaved = session2.clearHistory(keepSaved: true);
      expect(removedNonSaved, greaterThan(0));
      expect(
        session2.history.every((e) => e.status == HistoryEntryStatus.tersimpan),
        isTrue,
      );
      expect(session2.isWaypointSaved(targetCikande.id), isTrue);

      final removedAll = session2.clearHistory(keepSaved: false);
      expect(removedAll, greaterThan(0));
      expect(session2.history, isEmpty);
      expect(session2.savedWaypointIds, isEmpty);

      await Future<void>.delayed(const Duration(milliseconds: 20));
      session2.dispose();

      final session3 = NavigationController(storage: sharedStorage);
      await session3.storageReady;
      expect(session3.history, isEmpty);
      expect(session3.savedWaypointIds, isEmpty);
      session3.dispose();
    });
  });

  group('Multi-Region Java Road Segments & Scoped Corridor A*', () {
    test('OsrmRouteService.regionLabelFor identifies cities across all 6 Java provinces', () {
      expect(
        OsrmRouteService.regionLabelFor(const LatLng(-6.1174, 106.1537)),
        contains('Serang'),
      );
      expect(
        OsrmRouteService.regionLabelFor(const LatLng(-6.1754, 106.8272)),
        contains('DKI Jakarta'),
      );
      expect(
        OsrmRouteService.regionLabelFor(const LatLng(-6.5971, 106.8060)),
        contains('Bogor'),
      );
      expect(
        OsrmRouteService.regionLabelFor(const LatLng(-6.9175, 107.6191)),
        contains('Bandung'),
      );
      expect(
        OsrmRouteService.regionLabelFor(const LatLng(-6.8380, 107.9270)),
        contains('Sumedang'),
      );
      expect(
        OsrmRouteService.regionLabelFor(const LatLng(-6.7063, 108.5570)),
        contains('Cirebon'),
      );
      expect(
        OsrmRouteService.regionLabelFor(const LatLng(-6.9904, 110.4229)),
        contains('Semarang'),
      );
      expect(
        OsrmRouteService.regionLabelFor(const LatLng(-7.7928, 110.3658)),
        contains('Yogyakarta'),
      );
      expect(
        OsrmRouteService.regionLabelFor(const LatLng(-7.2575, 112.7521)),
        contains('Surabaya'),
      );
    });

    test('OsrmRouteService.buildMergedRoadSegments preserves full cross-Java named roads with exact continuity', () {
      const pSerang = LatLng(-6.1174, 106.1537);
      const pBogor = LatLng(-6.5971, 106.8060);
      const pPuncak = LatLng(-6.6820, 106.9420);
      const pBandung = LatLng(-6.9175, 107.6191);
      const pSumedang = LatLng(-6.8380, 107.9270);
      const pCirebon = LatLng(-6.7063, 108.5570);

      final raw = [
        const RawNamedSegment(
          points: [pSerang, LatLng(-6.35, 106.50), pBogor],
          roadName: 'Jalan Raya Bogor - Jakarta',
        ),
        // Segmen mikro tanpa nama (seperti bundaran) harus diserap tanpa memutus jalur.
        const RawNamedSegment(
          points: [pBogor, LatLng(-6.600, 106.810)],
          roadName: '',
        ),
        const RawNamedSegment(
          points: [LatLng(-6.600, 106.810), pPuncak, pBandung],
          roadName: 'Jalan Raya Puncak (Jalan Nasional 2)',
        ),
        const RawNamedSegment(
          points: [pBandung, pSumedang],
          roadName: 'Jalan Raya Bandung - Sumedang (Jalan Nasional 11)',
        ),
        const RawNamedSegment(
          points: [pSumedang, pCirebon],
          roadName: 'Jalan Nasional 11',
        ),
      ];
      final fullPoly = [pSerang, const LatLng(-6.35, 106.50), pBogor, pPuncak, pBandung, pSumedang, pCirebon];
      final totalKm = RoadNetworkMap.computePolylineKm(fullPoly);

      final merged = OsrmRouteService.buildMergedRoadSegments(
        rawSegments: raw,
        fullPolyline: fullPoly,
        totalRouteKm: totalKm,
        fallbackRoadName: 'Jalan Nasional Pulau Jawa',
      );

      expect(merged.length, greaterThanOrEqualTo(4));
      final names = merged.map((s) => s.roadName).toList();
      expect(names.any((n) => n.contains('Bogor')), isTrue);
      expect(names.any((n) => n.contains('Bandung - Sumedang')), isTrue);
      expect(names.any((n) => n.contains('Nasional 11')), isTrue);

      final regions = merged.map((s) => s.regionLabel).toList();
      expect(regions.any((r) => r.contains('Jawa Barat')), isTrue);

      // Pastikan seluruh segmen bersambung sempurna tanpa celah.
      for (int i = 1; i < merged.length; i++) {
        expect(
          merged[i].points.first.latitude,
          closeTo(merged[i - 1].points.last.latitude, 1e-6),
        );
        expect(
          merged[i].points.first.longitude,
          closeTo(merged[i - 1].points.last.longitude, 1e-6),
        );
      }
    });

    test('AStarPathfinder with allowedEdgeIds evaluates multi-corridor Java roads with region & corridor labels and skips unrelated local branches', () {
      const nStart = RoadNode(
        id: 'n_s',
        position: LatLng(-6.1174, 106.1537),
        label: 'Alun-Alun Kota Serang',
        district: 'Kota Serang, Banten',
      );
      const nLocalAnyer = RoadNode(
        id: 'n_anyer_noise',
        position: LatLng(-6.0714, 105.8878),
        label: 'Pantai Anyer',
        district: 'Anyer (Kab. Serang), Banten',
      );
      const nBogor = RoadNode(
        id: 'n_bogor',
        position: LatLng(-6.5971, 106.8060),
        label: 'Jalan Raya Bogor',
        district: 'Kota Bogor, Jawa Barat',
      );
      const nKarawang = RoadNode(
        id: 'n_karawang',
        position: LatLng(-6.3020, 107.3020),
        label: 'Jalan Nasional 1',
        district: 'Karawang, Jawa Barat',
      );
      const nGoal = RoadNode(
        id: 'n_bdg',
        position: LatLng(-6.9175, 107.6191),
        label: 'Bandung',
        district: 'Kota Bandung, Jawa Barat',
      );

      final map = _buildTestGraph(
        nodes: const [nStart, nLocalAnyer, nBogor, nKarawang, nGoal],
        edges: [
          RoadEdge(
            id: 'e_local_noise',
            fromNodeId: 'n_s',
            toNodeId: 'n_anyer_noise',
            roadClass: RoadClass.street,
            traffic: RoadTraffic.lancar,
            geometry: [nStart.position, nLocalAnyer.position],
            roadName: 'Jalan Raya Sirih Serang',
            isOsrmSnapped: true,
          ),
          RoadEdge(
            id: 'e_c1_a',
            fromNodeId: 'n_s',
            toNodeId: 'n_bogor',
            roadClass: RoadClass.arterial,
            traffic: RoadTraffic.lancar,
            geometry: [nStart.position, nBogor.position],
            roadName: 'Jalan Raya Bogor',
            isOsrmSnapped: true,
            corridorLabel: 'Jalur Utama Bogor – Puncak – Cianjur',
          ),
          RoadEdge(
            id: 'e_c1_b',
            fromNodeId: 'n_bogor',
            toNodeId: 'n_bdg',
            roadClass: RoadClass.arterial,
            traffic: RoadTraffic.lancar,
            geometry: [nBogor.position, nGoal.position],
            roadName: 'Jalan Raya Puncak',
            isOsrmSnapped: true,
            corridorLabel: 'Jalur Utama Bogor – Puncak – Cianjur',
          ),
          RoadEdge(
            id: 'e_c2_a',
            fromNodeId: 'n_s',
            toNodeId: 'n_karawang',
            roadClass: RoadClass.avenue,
            traffic: RoadTraffic.lancar,
            geometry: [nStart.position, nKarawang.position],
            roadName: 'Jalan Nasional 1',
            isOsrmSnapped: true,
            corridorLabel: 'Jalur Alternatif Utara (Karawang – Purwakarta)',
          ),
          RoadEdge(
            id: 'e_c2_b',
            fromNodeId: 'n_karawang',
            toNodeId: 'n_bdg',
            roadClass: RoadClass.avenue,
            traffic: RoadTraffic.lancar,
            geometry: [nKarawang.position, nGoal.position],
            roadName: 'Jalan Raya Purwakarta',
            isOsrmSnapped: true,
            corridorLabel: 'Jalur Alternatif Utara (Karawang – Purwakarta)',
          ),
        ],
      );

      const pathfinder = AStarPathfinder();
      final res = pathfinder.findPath(
        map: map,
        originNodeId: 'n_s',
        destinationNodeId: 'n_bdg',
        allowedEdgeIds: const {'e_c1_a', 'e_c1_b', 'e_c2_a', 'e_c2_b'},
      );

      expect(res.found, isTrue);
      // Pastikan cabang lokal Serang/Anyer yang di luar koridor TIDAK dievaluasi.
      expect(
        res.steps.any((s) => s.currentNodeId == 'n_anyer_noise'),
        isFalse,
      );
      // Pastikan wilayah Jawa Barat & label koridor tercatat di langkah evaluasi A*.
      expect(
        res.steps.any((s) => (s.regionLabel ?? '').contains('Jawa Barat')),
        isTrue,
      );
      expect(
        res.steps.any((s) => (s.corridorLabel ?? '').contains('Bogor')),
        isTrue,
      );
      // Kedua koridor tetap tersedia pada perbandingan kandidat rute.
      expect(res.routeCandidates.length, 2);
    });
  });

  group('Campus Buildings, Faculties & Dynamic Building Search', () {
    test('finds FKIP UNIBA, UNIBA campus buildings, and major Java campus buildings instantly', () {
      final fkipUniba = PlaceSearchService.searchInstantCatalog('fkip uniba');
      expect(fkipUniba, isNotEmpty);
      expect(fkipUniba.first.name, contains('FKIP UNIBA'));
      expect(fkipUniba.first.category, WaypointCategory.campus);

      final rektoratUniba = PlaceSearchService.searchInstantCatalog('gedung rektorat uniba');
      expect(rektoratUniba, isNotEmpty);
      expect(rektoratUniba.first.name.toLowerCase(), contains('rektorat'));

      final uccUniba = PlaceSearchService.searchInstantCatalog('ucc uniba');
      expect(uccUniba, isNotEmpty);
      expect(uccUniba.first.name.toLowerCase(), contains('convention center'));

      final gedungCUniba = PlaceSearchService.searchInstantCatalog('gedung c uniba');
      expect(gedungCUniba, isNotEmpty);
      expect(gedungCUniba.first.name, contains('Gedung C UNIBA'));

      final fkipUntirta = PlaceSearchService.searchInstantCatalog('fkip untirta');
      expect(fkipUntirta, isNotEmpty);
      expect(fkipUntirta.first.name, contains('FKIP UNTIRTA'));

      final ftikUin = PlaceSearchService.searchInstantCatalog('ftik uin');
      expect(ftikUin, isNotEmpty);
      expect(ftikUin.first.name, contains('UIN SMH Banten'));

      final rchUnsera = PlaceSearchService.searchInstantCatalog('rch unsera');
      expect(rchUnsera, isNotEmpty);
      expect(rchUnsera.first.name, contains('UNSERA'));

      final gkuTelkom = PlaceSearchService.searchInstantCatalog('gku telkom');
      expect(gkuTelkom, isNotEmpty);
      expect(gkuTelkom.first.name, contains('Telkom University'));

      final labtekItb = PlaceSearchService.searchInstantCatalog('labtek itb');
      expect(labtekItb, isNotEmpty);
      expect(labtekItb.first.name, contains('ITB'));

      final gspUgm = PlaceSearchService.searchInstantCatalog('gsp ugm');
      expect(gspUgm, isNotEmpty);
      expect(gspUgm.first.name, contains('UGM'));
    });

    test('resolves arbitrary internal campus buildings via contextual campus resolver & hybrid query variants', () {
      final variants = PlaceSearchService.buildSearchQueryVariants('fkip uniba');
      expect(variants, contains('fkip uniba'));
      expect(
        variants.any((v) => v.contains('fkip') && v.contains('universitas bina bangsa')),
        isTrue,
      );
      expect(
        variants.any((v) => v.contains('fakultas keguruan') && v.contains('uniba')),
        isTrue,
      );

      final gedungE = PlaceSearchService.searchInstantCatalog('gedung e uniba');
      expect(gedungE, isNotEmpty);
      expect(gedungE.first.name, contains('Gedung E'));
      expect(gedungE.first.name, contains('UNIBA'));
      expect(gedungE.first.source, 'catalog_building');

      final labKebidanan = PlaceSearchService.searchInstantCatalog('lab kebidanan faletehan');
      expect(labKebidanan, isNotEmpty);
      expect(labKebidanan.first.name.toLowerCase(), contains('lab kebidanan'));
      expect(labKebidanan.first.name, contains('Faletehan'));

      final aulaUnbaja = PlaceSearchService.searchInstantCatalog('aula unbaja');
      expect(aulaUnbaja, isNotEmpty);
      expect(aulaUnbaja.first.name, contains('Aula'));
      expect(aulaUnbaja.first.name, contains('UNBAJA'));
    });
  });

  group('Edit Hambatan (Macet, Tutup, & 1 Arah) Instant Rerouting', () {
    test('reroutes custom Serang Start -> Terminal Pakupatan immediately when active road is edited to blocked or 1-way', () async {
      final ctrl = NavigationController(storage: HistoryStorage.memory());
      await ctrl.storageReady;
      addTearDown(ctrl.dispose);

      // Replikasi persis skenario pengguna: Start titik bebas di Unyur/Lopang (-6.095, 106.142) -> Goal Terminal Pakupatan.
      ctrl.setMapTapPickTarget(SearchPickTarget.origin);
      ctrl.handleMapTap(const LatLng(-6.095, 106.142));
      final wpPakupatan = ctrl.waypoints.firstWhere(
        (w) => w.nodeId == 'n_pakupatan',
      );
      ctrl.selectWaypoint(wpPakupatan);

      expect(ctrl.activeResult?.found, isTrue);
      final initialEdges = List<String>.from(ctrl.activeResult!.edgePath);
      expect(initialEdges.length, greaterThanOrEqualTo(4));

      // Pilih ruas di tengah rute aktif (sekitar Kaligandu / Lopang).
      final midEdgeId = initialEdges[initialEdges.length ~/ 2];
      final midEdge = ctrl.map.edgeById(midEdgeId)!;
      final tapPt = midEdge.midpoint;

      // 1. Uji Edit Macet terpisah (Lancar -> Sedang -> Padat -> Lancar) dan Edit Tutup Jalan terpisah (Tutup <-> Buka).
      ctrl.toggleEditObstaclesMode();
      ctrl.setObstacleEditTool(ObstacleEditTool.traffic);

      ctrl.handleMapTap(tapPt); // Sedang
      expect(ctrl.map.edgeById(midEdgeId)!.traffic, RoadTraffic.sedang);

      ctrl.handleMapTap(tapPt); // Padat
      expect(ctrl.map.edgeById(midEdgeId)!.traffic, RoadTraffic.padat);

      // Ketukan ke-3 pada tool Macet mengembalikan ke Lancar (tidak menutup jalan).
      ctrl.handleMapTap(tapPt);
      expect(ctrl.map.edgeById(midEdgeId)!.traffic, RoadTraffic.lancar);

      // Uji tool Tutup Jalan terpisah (1 ketuk langsung menutup jalan -> rute wajib dialihkan!).
      ctrl.setObstacleEditTool(ObstacleEditTool.block);
      ctrl.handleMapTap(tapPt); // Tutup (Blocked)
      expect(ctrl.map.edgeById(midEdgeId)!.traffic, RoadTraffic.blocked);
      expect(ctrl.activeResult?.found, isTrue);
      expect(ctrl.activeResult!.edgePath, isNot(contains(midEdgeId)));
      expect(
        ctrl.lastObstacleEditNotice,
        anyOf(contains('Rute dialihkan'), contains('Rute menghindari ruas ini')),
      );

      // Ketuk ulang dengan tool Tutup Jalan membuka kembali jalan menjadi Lancar.
      ctrl.handleMapTap(tapPt);
      expect(ctrl.map.edgeById(midEdgeId)!.traffic, RoadTraffic.lancar);

      // 2. Uji Edit Arah Ruas (1 Arah): ketukan pertama pada ruas rute aktif langsung
      //    menerapkan 1 arah berlawanan arus & langsung mengalihkan rute ke jalur lain!
      ctrl.setObstacleEditTool(ObstacleEditTool.oneWay);
      final activeBeforeOneWay = List<String>.from(ctrl.activeResult!.edgePath);
      final oneWayTargetId = activeBeforeOneWay[activeBeforeOneWay.length ~/ 2];
      final oneWayTargetEdge = ctrl.map.edgeById(oneWayTargetId)!;
      final oneWayTapPt = oneWayTargetEdge.midpoint;

      ctrl.handleMapTap(oneWayTapPt); // Ketukan 1: 1 Arah Lawan -> langsung dialihkan!
      expect(ctrl.map.edgeById(oneWayTargetId)!.isOneWay, isTrue);
      expect(ctrl.activeResult?.found, isTrue);
      expect(ctrl.activeResult!.edgePath, isNot(contains(oneWayTargetId)));
      expect(ctrl.lastObstacleEditNotice, contains('1 Arah (Lawan)'));
      expect(ctrl.lastObstacleEditNotice, contains('Rute dialihkan'));

      // Ketukan 2 membalik arah 1 arah; ketukan 3 mengembalikan menjadi 2 arah.
      final firstDir = ctrl.map.edgeById(oneWayTargetId)!.oneWay;
      ctrl.handleMapTap(oneWayTapPt);
      final secondDir = ctrl.map.edgeById(oneWayTargetId)!.oneWay;
      expect(secondDir, isNot(firstDir));
      expect(secondDir, isNot(OneWayDirection.none));

      ctrl.handleMapTap(oneWayTapPt);
      expect(ctrl.map.edgeById(oneWayTargetId)!.oneWay, OneWayDirection.none);

      // 3. Uji editEdgeObstacleById langsung pada ruas aktif (seperti mengetuk ikon blokade / panah 1 arah).
      final directTargetId = ctrl.activeResult!.edgePath[
          ctrl.activeResult!.edgePath.length ~/ 2];
      ctrl.editEdgeObstacleById(directTargetId, forceTool: ObstacleEditTool.oneWay);
      expect(ctrl.map.edgeById(directTargetId)!.isOneWay, isTrue);
      expect(ctrl.activeResult!.edgePath, isNot(contains(directTargetId)));

      // Pulihkan ke 2 arah lalu uji tutup jalur langsung via blokade.
      ctrl.editEdgeObstacleById(directTargetId, forceTool: ObstacleEditTool.oneWay);
      ctrl.editEdgeObstacleById(directTargetId, forceTool: ObstacleEditTool.oneWay);
      final blockId = ctrl.activeResult!.edgePath[ctrl.activeResult!.edgePath.length ~/ 2];
      ctrl.editEdgeObstacleById(blockId, forceTool: ObstacleEditTool.block);
      expect(ctrl.map.edgeById(blockId)!.traffic, RoadTraffic.blocked);
      expect(ctrl.activeResult!.edgePath, isNot(contains(blockId)));
    });

    test('blocking a dual-carriageway OSM edge synchronously blocks its parallel twin lane (no driving under red X)', () async {
      final ctrl = NavigationController(storage: HistoryStorage.memory());
      await ctrl.storageReady;
      addTearDown(ctrl.dispose);

      // Cari pasangan edge dual-carriageway paralel berdekatan pada graf Serang OSM (e_osm_*).
      RoadEdge? twinA;
      RoadEdge? twinB;
      for (final a in ctrl.map.edges) {
        if (!a.id.startsWith('e_osm_') || a.geometry.length < 2) continue;
        final bA = bearingDegrees(a.geometry.first, a.geometry.last);
        for (final b in ctrl.map.edges) {
          if (b.id == a.id ||
              !b.id.startsWith('e_osm_') ||
              b.geometry.length < 2 ||
              b.isJalanTikus != a.isJalanTikus) {
            continue;
          }
          final bB = bearingDegrees(b.geometry.first, b.geometry.last);
          final diff = (((bB - bA + 540.0) % 360.0) - 180.0).abs();
          if (diff <= 30.0 || diff >= 150.0) {
            if (a.distanceToLatLngKm(b.midpoint) <= 0.045 &&
                a.distanceToLatLngKm(b.geometry.first) <= 0.055) {
              twinA = a;
              twinB = b;
              break;
            }
          }
        }
        if (twinA != null) break;
      }

      expect(twinA, isNotNull);
      expect(twinB, isNotNull);
      ctrl.editEdgeObstacleById(twinA!.id, forceTool: ObstacleEditTool.block);
      expect(ctrl.map.edgeById(twinA.id)!.traffic, RoadTraffic.blocked);
      expect(ctrl.map.edgeById(twinB!.id)!.traffic, RoadTraffic.blocked);

      // Aktifkan kembali: kedua jalur kembar ikut terbuka bersamaan.
      ctrl.editEdgeObstacleById(twinA.id, forceTool: ObstacleEditTool.block);
      expect(ctrl.map.edgeById(twinA.id)!.traffic, RoadTraffic.lancar);
      expect(ctrl.map.edgeById(twinB.id)!.traffic, RoadTraffic.lancar);
    });
  });

  group('Recent Searches Persistence & Tightened OSRM Snap Threshold', () {
    test('persists recent searches (Terakhir Anda Cari) across restarts and deduplicates cleanly', () async {
      final storage = HistoryStorage.memory();
      final ctrl = NavigationController(storage: storage);
      await ctrl.storageReady;

      final fkip = PlaceSearchService.searchInstantCatalog('fkip uniba').first;
      ctrl.setCustomPlaceAsDestination(fkip, openMap: false);
      expect(ctrl.recentSearches, isNotEmpty);
      expect(ctrl.recentSearches.first.id, fkip.id);

      // Duplikat tidak menumpuk.
      ctrl.recordRecentSearch(fkip);
      expect(ctrl.recentSearches.where((r) => r.id == fkip.id).length, 1);

      await Future<void>.delayed(const Duration(milliseconds: 50));
      ctrl.dispose();

      final ctrl2 = NavigationController(storage: storage);
      await ctrl2.storageReady;
      addTearDown(ctrl2.dispose);
      expect(ctrl2.recentSearches.map((r) => r.id), contains(fkip.id));

      ctrl2.removeRecentSearch(fkip);
      expect(ctrl2.recentSearches.where((r) => r.id == fkip.id), isEmpty);
    });

    test('stops motor route at road curb (> 28 m off-road) with dotted walking segment & alley probe', () async {
      // Skenario: koordinat tujuan di tengah blok permukiman 90 m dari ujung jalan utama,
      // namun Valhalla motorcycle trail dapat masuk lebih dekat.
      final mockClient = MockClient((req) async {
        final uriStr = req.url.toString();
        if (uriStr.contains('valhalla1.openstreetmap.de')) {
          final jsonParam = req.url.queryParameters['json'] ?? '';
          final isProbe = jsonParam.contains('"use_trails":0.9');
          if (isProbe) {
            return http.Response(
              jsonEncode({
                'trip': {
                  'summary': {'time': 120.0, 'has_toll': false},
                  'legs': [
                    {
                      // Encoded ~[-6.1174, 106.1537] -> [-6.0861, 106.1670] (within 15m of target)
                      'shape': OsrmRouteService.encodePolyline6ForTest([
                        const LatLng(-6.1174, 106.1537),
                        const LatLng(-6.0980, 106.1610),
                        const LatLng(-6.08605, 106.16705),
                      ]),
                      'maneuvers': [
                        {
                          'street_names': ['Gang Melati'],
                          'begin_shape_index': 0,
                          'end_shape_index': 2,
                        },
                      ],
                    },
                  ],
                },
              }),
              200,
            );
          }
          // Rute utama berhenti ~120 m selatan dari target (tidak tembus lurus ke bidang tanah).
          return http.Response(
            jsonEncode({
              'trip': {
                'summary': {'time': 240.0, 'has_toll': false},
                'legs': [
                  {
                    'shape': OsrmRouteService.encodePolyline6ForTest([
                      const LatLng(-6.1174, 106.1537),
                      const LatLng(-6.0990, 106.1605),
                      const LatLng(-6.0872, 106.1670),
                    ]),
                    'maneuvers': [
                      {
                        'street_names': ['Jalan Raya Banten'],
                        'begin_shape_index': 0,
                        'end_shape_index': 2,
                      },
                    ],
                  },
                ],
              },
            }),
            200,
          );
        }
        return http.Response('{"code":"NoRoute","routes":[]}', 400);
      });

      final service = OsrmRouteService(enabled: true, client: mockClient);
      final res = await service.fetchDynamicPointToPointRoutes(
        from: const LatLng(-6.1174, 106.1537),
        to: const LatLng(-6.0860, 106.1670),
        includeJalanTikus: false,
      );

      expect(res.paths, isNotEmpty);
      // Karena gap ~133 m (> 28 m), ujung jalan utama TIDAK boleh memaksa lurus ke koordinat tujuan!
      expect(
        haversineDistanceKm(
          res.paths.first.points.last,
          const LatLng(-6.0860, 106.1670),
        ),
        greaterThan(0.08),
      );
      expect(res.destinationOffRoadMeters, greaterThan(80.0));
      expect(res.canReachViaJalanTikus, isTrue);
    });
  });
}
