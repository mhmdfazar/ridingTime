import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:riding_time/engine/astar_pathfinder.dart';
import 'package:riding_time/engine/min_heap.dart';
import 'package:riding_time/models/road_network.dart';

RoadNetworkMap _buildTestGraph({
  required List<RoadNode> nodes,
  required List<RoadEdge> edges,
}) {
  return RoadNetworkMap(
    worldSize: const Size(500, 500),
    nodes: nodes,
    edges: edges,
    parksAndBlocks: const [],
    riverPath: const [],
    districts: const [],
  );
}

void main() {
  group('MinHeap', () {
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
  });

  group('AStarPathfinder (Road Network Graph)', () {
    const pathfinder = AStarPathfinder();

    test('finds shortest route along connected road lines', () {
      const nA = RoadNode(id: 'A', position: Offset(0, 0));
      const nB = RoadNode(id: 'B', position: Offset(100, 0));
      const nC = RoadNode(id: 'C', position: Offset(200, 0));
      const nD = RoadNode(id: 'D', position: Offset(100, 120));

      final map = _buildTestGraph(
        nodes: const [nA, nB, nC, nD],
        edges: const [
          RoadEdge(
            id: 'e_ab',
            fromNodeId: 'A',
            toNodeId: 'B',
            roadClass: RoadClass.avenue,
            traffic: RoadTraffic.lancar,
            lengthUnits: 100,
          ),
          RoadEdge(
            id: 'e_bc',
            fromNodeId: 'B',
            toNodeId: 'C',
            roadClass: RoadClass.avenue,
            traffic: RoadTraffic.lancar,
            lengthUnits: 100,
          ),
          RoadEdge(
            id: 'e_ad',
            fromNodeId: 'A',
            toNodeId: 'D',
            roadClass: RoadClass.street,
            traffic: RoadTraffic.lancar,
            lengthUnits: 156,
          ),
          RoadEdge(
            id: 'e_dc',
            fromNodeId: 'D',
            toNodeId: 'C',
            roadClass: RoadClass.street,
            traffic: RoadTraffic.lancar,
            lengthUnits: 156,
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
      expect(result.metrics.totalDistanceKm, greaterThan(0));
      expect(result.metrics.searchDurationMs, greaterThan(0));
      expect(result.steps, isNotEmpty);
      expect(result.turnInstructions, isNotEmpty);
    });

    test('computes distinct alternative route when corridor has at least 3 segments', () {
      const nA = RoadNode(id: 'A', position: Offset(0, 0));
      const nB = RoadNode(id: 'B', position: Offset(100, 0));
      const nC = RoadNode(id: 'C', position: Offset(200, 0));
      const nD = RoadNode(id: 'D', position: Offset(300, 0));
      const nE = RoadNode(id: 'E', position: Offset(150, 110));

      final map = _buildTestGraph(
        nodes: const [nA, nB, nC, nD, nE],
        edges: const [
          RoadEdge(
            id: 'e_ab',
            fromNodeId: 'A',
            toNodeId: 'B',
            roadClass: RoadClass.expressway,
            traffic: RoadTraffic.lancar,
            lengthUnits: 100,
          ),
          RoadEdge(
            id: 'e_bc',
            fromNodeId: 'B',
            toNodeId: 'C',
            roadClass: RoadClass.expressway,
            traffic: RoadTraffic.lancar,
            lengthUnits: 100,
          ),
          RoadEdge(
            id: 'e_cd',
            fromNodeId: 'C',
            toNodeId: 'D',
            roadClass: RoadClass.expressway,
            traffic: RoadTraffic.lancar,
            lengthUnits: 100,
          ),
          RoadEdge(
            id: 'e_ae',
            fromNodeId: 'A',
            toNodeId: 'E',
            roadClass: RoadClass.arterial,
            traffic: RoadTraffic.lancar,
            lengthUnits: 186,
          ),
          RoadEdge(
            id: 'e_ed',
            fromNodeId: 'E',
            toNodeId: 'D',
            roadClass: RoadClass.arterial,
            traffic: RoadTraffic.lancar,
            lengthUnits: 186,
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

    test('avoids blocked or heavily congested road edges via optimal detour', () {
      const nA = RoadNode(id: 'A', position: Offset(0, 0));
      const nB = RoadNode(id: 'B', position: Offset(100, 0));
      const nC = RoadNode(id: 'C', position: Offset(200, 0));
      const nD = RoadNode(id: 'D', position: Offset(100, 90));

      final map = _buildTestGraph(
        nodes: const [nA, nB, nC, nD],
        edges: const [
          RoadEdge(
            id: 'e_ab',
            fromNodeId: 'A',
            toNodeId: 'B',
            roadClass: RoadClass.avenue,
            traffic: RoadTraffic.padat,
            lengthUnits: 100,
          ),
          RoadEdge(
            id: 'e_bc',
            fromNodeId: 'B',
            toNodeId: 'C',
            roadClass: RoadClass.avenue,
            traffic: RoadTraffic.blocked,
            lengthUnits: 100,
          ),
          RoadEdge(
            id: 'e_ad',
            fromNodeId: 'A',
            toNodeId: 'D',
            roadClass: RoadClass.arterial,
            traffic: RoadTraffic.lancar,
            lengthUnits: 135,
          ),
          RoadEdge(
            id: 'e_dc',
            fromNodeId: 'D',
            toNodeId: 'C',
            roadClass: RoadClass.arterial,
            traffic: RoadTraffic.lancar,
            lengthUnits: 135,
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

    test('returns found=false when destination node is disconnected', () {
      const nA = RoadNode(id: 'A', position: Offset(0, 0));
      const nB = RoadNode(id: 'B', position: Offset(100, 0));
      const nIsolated = RoadNode(id: 'Z', position: Offset(400, 400));

      final map = _buildTestGraph(
        nodes: const [nA, nB, nIsolated],
        edges: const [
          RoadEdge(
            id: 'e_ab',
            fromNodeId: 'A',
            toNodeId: 'B',
            roadClass: RoadClass.avenue,
            traffic: RoadTraffic.lancar,
            lengthUnits: 100,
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
}
