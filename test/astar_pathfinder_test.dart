import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:riding_time/controllers/navigation_controller.dart';
import 'package:riding_time/engine/astar_pathfinder.dart';
import 'package:riding_time/engine/dynamic_astar_graph.dart';
import 'package:riding_time/engine/map_generator.dart';
import 'package:riding_time/engine/min_heap.dart';
import 'package:riding_time/engine/pdf_astar_solver.dart';
import 'package:riding_time/models/ride_state.dart';
import 'package:riding_time/models/road_network.dart';
import 'package:riding_time/services/history_storage.dart';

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
}
