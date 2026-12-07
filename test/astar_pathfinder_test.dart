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
            distanceKm: haversineDistanceKm(nA.position, nB.position),
          ),
          RoadEdge(
            id: 'e_bc',
            fromNodeId: 'B',
            toNodeId: 'C',
            roadClass: RoadClass.arterial,
            traffic: RoadTraffic.lancar,
            distanceKm: haversineDistanceKm(nB.position, nC.position),
          ),
          RoadEdge(
            id: 'e_ad',
            fromNodeId: 'A',
            toNodeId: 'D',
            roadClass: RoadClass.street,
            traffic: RoadTraffic.lancar,
            distanceKm: haversineDistanceKm(nA.position, nD.position),
          ),
          RoadEdge(
            id: 'e_dc',
            fromNodeId: 'D',
            toNodeId: 'C',
            roadClass: RoadClass.street,
            traffic: RoadTraffic.lancar,
            distanceKm: haversineDistanceKm(nD.position, nC.position),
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
            distanceKm: haversineDistanceKm(nA.position, nB.position),
          ),
          RoadEdge(
            id: 'e_bc',
            fromNodeId: 'B',
            toNodeId: 'C',
            roadClass: RoadClass.arterial,
            traffic: RoadTraffic.lancar,
            distanceKm: haversineDistanceKm(nB.position, nC.position),
          ),
          RoadEdge(
            id: 'e_cd',
            fromNodeId: 'C',
            toNodeId: 'D',
            roadClass: RoadClass.arterial,
            traffic: RoadTraffic.lancar,
            distanceKm: haversineDistanceKm(nC.position, nD.position),
          ),
          RoadEdge(
            id: 'e_ae',
            fromNodeId: 'A',
            toNodeId: 'E',
            roadClass: RoadClass.avenue,
            traffic: RoadTraffic.lancar,
            distanceKm: haversineDistanceKm(nA.position, nE.position),
          ),
          RoadEdge(
            id: 'e_ed',
            fromNodeId: 'E',
            toNodeId: 'D',
            roadClass: RoadClass.avenue,
            traffic: RoadTraffic.lancar,
            distanceKm: haversineDistanceKm(nE.position, nD.position),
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
            distanceKm: haversineDistanceKm(nA.position, nB.position),
          ),
          RoadEdge(
            id: 'e_bc',
            fromNodeId: 'B',
            toNodeId: 'C',
            roadClass: RoadClass.avenue,
            traffic: RoadTraffic.blocked,
            distanceKm: haversineDistanceKm(nB.position, nC.position),
          ),
          RoadEdge(
            id: 'e_ad',
            fromNodeId: 'A',
            toNodeId: 'D',
            roadClass: RoadClass.arterial,
            traffic: RoadTraffic.lancar,
            distanceKm: haversineDistanceKm(nA.position, nD.position),
          ),
          RoadEdge(
            id: 'e_dc',
            fromNodeId: 'D',
            toNodeId: 'C',
            roadClass: RoadClass.arterial,
            traffic: RoadTraffic.lancar,
            distanceKm: haversineDistanceKm(nD.position, nC.position),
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
            distanceKm: haversineDistanceKm(nA.position, nB.position),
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
      expect(graphFar.pages.length, greaterThan(graphNear.pages.length));
      expect(graphNear.optimalPathIds.last, wpNear.nodeId);
      expect(graphFar.optimalPathIds.last, wpFar.nodeId);
      expect(graphFar.nodes.length, lessThanOrEqualTo(22));
      expect(graphFar.edges, isNotEmpty);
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
