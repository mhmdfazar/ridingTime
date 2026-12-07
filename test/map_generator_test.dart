import 'package:flutter_test/flutter_test.dart';
import 'package:riding_time/engine/astar_pathfinder.dart';
import 'package:riding_time/engine/map_generator.dart';
import 'package:riding_time/models/road_network.dart';
import 'package:riding_time/models/waypoint.dart';

void main() {
  test(
    'MapGenerator builds real geographic Kota & Kab. Serang graph inside SerangGeoBounds with 24 reachable Goal States',
    () {
      const generator = MapGenerator();
      const pathfinder = AStarPathfinder();

      for (final seed in [1, 42, 777, 202604, 999991]) {
        final scenario = generator.generate(seed: seed);
        expect(scenario.initialOriginNodeId, 'n_alun_alun');
        expect(scenario.map.center, SerangGeoBounds.center);
        expect(scenario.map.nodes.length, greaterThanOrEqualTo(68));
        expect(scenario.waypoints.length, 24);
        expect(scenario.map.edges.length, greaterThanOrEqualTo(125));

        // Default hambatan jalan harus nonaktif (semua ruas lancar, 0 blokade default).
        expect(
          scenario.map.edges.every((e) => e.traffic == RoadTraffic.lancar),
          isTrue,
          reason: 'Tidak boleh ada hambatan/blokir jalan aktif secara default',
        );

        // Pastikan seluruh simpul dan titik bentuk berada di dalam batas Kota & Kab. Serang.
        for (final node in scenario.map.nodes) {
          expect(
            SerangGeoBounds.contains(node.position),
            isTrue,
            reason: 'Node ${node.id} (${node.label}) berada di luar batas Serang',
          );
        }
        for (final edge in scenario.map.edges) {
          expect(edge.distanceKm, greaterThan(0.05));
          for (final pt in edge.shapePoints) {
            expect(SerangGeoBounds.contains(pt), isTrue);
          }
        }

        // Pastikan koridor utama Serang & akses tol tersedia di graf.
        final roadNamesJoined =
            scenario.map.edges.map((e) => e.roadName).join(' | ');
        expect(roadNamesJoined, contains('Jl. Jend. Ahmad Yani'));
        expect(roadNamesJoined, contains('Jl. Raya Serang - Cilegon'));
        expect(roadNamesJoined, contains('Jl. Raya Jakarta'));
        expect(roadNamesJoined, contains('Jl. Lingkar Selatan'));
        expect(roadNamesJoined, contains('Jl. KH. Abdul Fatah Hasan'));
        expect(roadNamesJoined, contains('Akses Gerbang Tol'));

        // Pastikan wilayah penting Kota & Kab. Serang hadir sebagai Goal State.
        final wpNames = scenario.waypoints.map((w) => w.name).toSet();
        for (final requiredName in [
          'Ciruas',
          'Terminal Pakupatan',
          'Kramatwatu',
          'Pantai Anyer',
          'Ciceri (Mall of Serang)',
          'Cipocok Jaya',
          'Taktakan',
          'Kasemen & Banten Lama',
          'Walantaka',
          'Curug (KP3B Banten)',
          'Kragilan',
          'Cikande',
          'Bojonegara',
          'Baros',
          'Petir',
          'Pamarayan',
        ]) {
          expect(
            wpNames.contains(requiredName),
            isTrue,
            reason: 'Goal State wajib "$requiredName" harus tersedia',
          );
        }

        expect(
          scenario.waypoints.any((w) => w.category == WaypointCategory.school),
          isTrue,
        );
        expect(
          scenario.waypoints.any(
            (w) => w.category == WaypointCategory.hospital,
          ),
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
            reason: 'Goal State ${wp.name} tidak terjangkau untuk seed $seed',
          );
          expect(result.nodePath.length, greaterThanOrEqualTo(2));
          expect(result.polylinePoints.length, greaterThanOrEqualTo(2));
          expect(result.metrics.totalDistanceKm, greaterThan(0.1));
          expect(result.turnInstructions, isNotEmpty);
        }
      }
    },
  );
}
