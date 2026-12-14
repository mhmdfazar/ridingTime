import 'package:flutter_test/flutter_test.dart';
import 'package:riding_time/engine/astar_pathfinder.dart';
import 'package:riding_time/engine/map_generator.dart';
import 'package:riding_time/engine/serang_osm_graph_data.dart';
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
        expect(scenario.map.nodes.length, greaterThanOrEqualTo(520));
        expect(scenario.waypoints.length, greaterThanOrEqualTo(40));
        expect(scenario.map.edges.length, greaterThanOrEqualTo(740));
        expect(
          scenario.map.edges.where((e) => e.hasDefaultOneWay).length,
          greaterThanOrEqualTo(60),
        );
        expect(
          scenario.map.jalanTikusCount,
          greaterThanOrEqualTo(8),
          reason: 'Graf motor harus menyediakan ruas Jalan Tikus alternatif',
        );
        expect(
          scenario.waypoints.where((w) => w.showOnDefaultMap).length,
          inInclusiveRange(6, 12),
          reason: 'Pin default di peta harus tetap ringkas dan tidak penuh',
        );

        // Default hambatan jalan harus nonaktif (semua ruas lancar, 0 blokade default).
        expect(
          scenario.map.edges.every((e) => e.traffic == RoadTraffic.lancar),
          isTrue,
          reason: 'Tidak boleh ada hambatan/blokir jalan aktif secara default',
        );

        // Pastikan seluruh simpul & setiap titik edge.geometry berada di dalam batas Kota & Kab. Serang,
        // memiliki label jalan/simpang ramah dibaca (tidak ada ID mentah `n_osm_`),
        // edge.distanceKm == panjang polyline nyata OSM, dan 0 ruas Jalan Tol.
        for (final node in scenario.map.nodes) {
          expect(
            SerangGeoBounds.contains(node.position),
            isTrue,
            reason: 'Node ${node.id} (${node.label}) berada di luar batas Serang',
          );
          expect(
            node.label != null &&
                node.label!.trim().isNotEmpty &&
                !node.label!.startsWith('n_osm_'),
            isTrue,
            reason: 'Node ${node.id} harus memiliki label jalan yang ramah dibaca',
          );
        }
        for (final edge in scenario.map.edges) {
          final fromNode = scenario.map.nodeById(edge.fromNodeId)!;
          final toNode = scenario.map.nodeById(edge.toNodeId)!;
          expect(edge.geometry.length, greaterThanOrEqualTo(2));
          if (edge.id.startsWith('e_osm_')) {
            expect(edge.isOsrmSnapped, isTrue);
          } else {
            expect(edge.isOsrmSnapped, isFalse);
          }
          expect(
            haversineDistanceKm(edge.geometry.first, fromNode.position),
            lessThan(0.02),
          );
          expect(
            haversineDistanceKm(edge.geometry.last, toNode.position),
            lessThan(0.02),
          );
          expect(
            edge.distanceKm,
            closeTo(RoadNetworkMap.computePolylineKm(edge.geometry), 1e-6),
          );
          expect(edge.distanceKm, greaterThan(0.0));
          expect(
            edge.roadName.toLowerCase().contains('jalan tol'),
            isFalse,
            reason: 'Graf motor tidak boleh mengandung ruas Jalan Tol: ${edge.roadName}',
          );
          for (final pt in edge.geometry) {
            expect(SerangGeoBounds.contains(pt), isTrue);
          }
        }

        // Pastikan nama jalan raya nyata OpenStreetMap Kota & Kab. Serang hadir di graf.
        final roadNamesJoined =
            scenario.map.edges.map((e) => e.roadName).join(' | ');
        expect(roadNamesJoined, contains('Jalan Jenderal Ahmad Yani'));
        expect(roadNamesJoined, contains('Jalan Jenderal Sudirman'));
        expect(roadNamesJoined, contains('Jalan Raya Serang Jakarta'));
        expect(roadNamesJoined, contains('Jalan Raya Cilegon'));
        expect(roadNamesJoined, contains('Jalan Raya Serang - Pandeglang'));
        expect(roadNamesJoined, contains('Jalan KH. A. Fatah Hasan'));

        // Pastikan wilayah penting Kota & Kab. Serang hadir sebagai Goal State.
        final wpNames = scenario.waypoints.map((w) => w.name).toSet();
        for (final requiredName in [
          'Alun-Alun Kota Serang',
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
          'Monas · Jakarta Pusat',
          'Bandung (Gedung Sate)',
          'Semarang (Simpang Lima)',
          'Yogyakarta (Malioboro)',
          'Surabaya (Tugu Pahlawan)',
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
          final startId = wp.nodeId == scenario.initialOriginNodeId
              ? 'n_ciceri'
              : scenario.initialOriginNodeId;
          final result = pathfinder.findPath(
            map: scenario.map,
            originNodeId: startId,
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

  test(
    'decodeSerangPolyline decodes negative Serang latitudes accurately without bitwise overflow',
    () {
      // Sample polyline dari n_osm_4 -> n_alun_alun (-6.11825, 106.15406) -> (-6.11811, 106.15406)
      final pts = decodeSerangPolyline(r'`~id@{e|fS[?');
      expect(pts.length, 2);
      expect(pts.first.latitude, closeTo(-6.11825, 1e-4));
      expect(pts.first.longitude, closeTo(106.15406, 1e-4));
      expect(pts.last.latitude, closeTo(-6.11811, 1e-4));
      expect(pts.last.longitude, closeTo(106.15406, 1e-4));

      for (final edge in kSerangOsmEdges) {
        final decoded = decodeSerangPolyline(edge.$5);
        expect(decoded.length, greaterThanOrEqualTo(2));
        for (final p in decoded) {
          expect(
            p.latitude,
            inInclusiveRange(-6.35, -5.90),
            reason: 'Latitude keluar batas Serang pada ${edge.$1}-${edge.$2}',
          );
          expect(
            p.longitude,
            inInclusiveRange(105.82, 106.45),
            reason: 'Longitude keluar batas Serang pada ${edge.$1}-${edge.$2}',
          );
        }
      }
    },
  );
}
