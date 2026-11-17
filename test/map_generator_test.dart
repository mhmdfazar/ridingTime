import 'package:flutter_test/flutter_test.dart';
import 'package:riding_time/engine/astar_pathfinder.dart';
import 'package:riding_time/engine/map_generator.dart';
import 'package:riding_time/models/road_network.dart';

void main() {
  test('MapGenerator builds expansive 2800x1900 road graph with 12 reachable waypoints', () {
    const generator = MapGenerator();
    const pathfinder = AStarPathfinder();

    for (final seed in [1, 42, 777, 202604, 999991]) {
      final scenario = generator.generate(seed: seed);
      expect(scenario.map.worldSize.width, 2800);
      expect(scenario.map.worldSize.height, 1900);
      expect(scenario.waypoints.length, 12);
      expect(scenario.map.edges.length, greaterThan(120));
      expect(
        scenario.map.edges.any((e) => e.roadClass == RoadClass.expressway),
        isTrue,
      );

      for (final wp in scenario.waypoints) {
        final result = pathfinder.findPath(
          map: scenario.map,
          originNodeId: scenario.initialOriginNodeId,
          destinationNodeId: wp.nodeId,
        );
        expect(
          result.found,
          isTrue,
          reason: 'Waypoint ${wp.name} unreachable for seed $seed',
        );
        expect(result.nodePath.length, greaterThanOrEqualTo(2));
        expect(result.polylinePoints.length, greaterThanOrEqualTo(2));
        expect(result.turnInstructions, isNotEmpty);
      }
    }
  });
}
