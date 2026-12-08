import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:riding_time/engine/astar_pathfinder.dart';
import 'package:riding_time/engine/dynamic_astar_graph.dart';
import 'package:riding_time/engine/map_generator.dart';
import 'package:riding_time/models/road_network.dart';

void main() {
  group('Validasi Otomatis Seluruh 26 Goal State pada Graf Jalan Nyata OSM Serang (A*)', () {
    const generator = MapGenerator();
    const pathfinder = AStarPathfinder();

    test(
      'seluruh 26 Goal State ditemukan di atas jalan raya non-tol OSM nyata, bebas loop, sinkron 100%, dan berada dalam jarak optimal',
      () {
        final scenario = generator.generate(seed: 202604);
        final map = scenario.map;
        final originId = scenario.initialOriginNodeId;

        expect(originId, 'n_alun_alun');
        expect(scenario.waypoints.length, 26);
        expect(map.nodes.length, greaterThanOrEqualTo(500));
        expect(map.edges.length, greaterThanOrEqualTo(700));

        // 1. Default hambatan jalan nonaktif (semua ruas lancar) dan 0 jalan tol.
        expect(
          map.edges.every((e) => e.traffic == RoadTraffic.lancar),
          isTrue,
        );
        expect(
          map.edges.every((e) => !e.roadName.toLowerCase().contains('jalan tol')),
          isTrue,
        );

        // Acuan rentang jarak jalan raya non-tol nyata OSM dari Alun-Alun Kota Serang.
        const benchmarkRangesKm = <String, (double minKm, double maxKm)>{
          'Pasar Induk Rau': (1.8, 2.8),
          'Ciceri (Mall of Serang)': (2.8, 3.8),
          'Terminal Pakupatan': (4.5, 5.5),
          'Cipocok Jaya': (2.8, 4.2),
          'RSUD Provinsi Banten': (3.5, 5.5),
          'Ciruas': (8.5, 10.5),
          'Kramatwatu': (9.0, 11.0),
          'Walantaka': (8.0, 11.5),
          'UNTIRTA Sindangsari': (9.0, 11.5),
          'Kragilan': (14.5, 17.0),
          'Cikande': (25.5, 29.0),
          'Pulo Ampel': (22.0, 27.0),
        };

        final summaryLines = <String>[
          '| # | Goal State | Jarak OSM (km) | Estimasi (mnt) | Simpang Dicek | Ruas OSM | Status |',
          '|---:|---|---:|---:|---:|---:|:---:|',
        ];

        for (int i = 0; i < scenario.waypoints.length; i++) {
          final wp = scenario.waypoints[i];
          final result = pathfinder.findPath(
            map: map,
            originNodeId: originId,
            destinationNodeId: wp.nodeId,
          );

          expect(
            result.found,
            isTrue,
            reason: 'Goal State ${wp.name} (${wp.nodeId}) harus terjangkau pada graf OSM.',
          );
          expect(result.nodePath, isNotEmpty);
          expect(result.nodePath.first, originId);
          expect(result.nodePath.last, wp.nodeId);

          // Bebas loop/siklus (tidak ada simpul yang diulang).
          expect(
            result.nodePath.toSet().length,
            result.nodePath.length,
            reason: 'Rute ke ${wp.name} tidak boleh mengandung siklus.',
          );

          // Sinkronisasi 100% antara panjang polyline jalan OSM, Total Jarak, dan f(G) = g(G) + h(G).
          final polyKm = RoadNetworkMap.computePolylineKm(
            result.polylinePoints,
          );
          expect(result.metrics.totalDistanceKm, closeTo(polyKm, 1e-4));
          expect(result.steps.last.hScore, closeTo(0.0, 1e-6));
          expect(
            result.steps.last.gScore,
            closeTo(result.metrics.totalDistanceKm, 1e-5),
          );
          expect(
            result.steps.last.fScore,
            closeTo(result.metrics.totalDistanceKm, 1e-5),
          );
          expect(result.metrics.estimatedMinutes, greaterThan(0));

          final range = benchmarkRangesKm[wp.name];
          if (range != null) {
            expect(
              result.metrics.totalDistanceKm,
              inInclusiveRange(range.$1, range.$2),
              reason:
                  'Jarak Alun-Alun -> ${wp.name} = ${result.metrics.totalDistanceKm.toStringAsFixed(2)} km '
                  '(acuan: ${range.$1}-${range.$2} km).',
            );
          }

          summaryLines.add(
            '| ${i + 1} | ${wp.name} | ${result.metrics.totalDistanceKm.toStringAsFixed(2)} km '
            '| ${result.metrics.estimatedMinutes.toStringAsFixed(1)} mnt '
            '| ${result.metrics.evaluatedBranches} | ${result.edgePath.length} | OK |',
          );
        }

        debugPrint('\n=== VALIDASI 26 GOAL STATE PADA GRAF JALAN NYATA OSM SERANG ===');
        for (final line in summaryLines) {
          debugPrint(line);
        }
      },
    );

    test(
      'rute lintas wilayah mengikuti jalan raya non-tol OSM nyata (Ciruas->Cikande, Pakupatan->SMKN 1, UNTIRTA, RSUD Banten, Cikande->Anyer)',
      () {
        final scenario = generator.generate(seed: 202604);
        final map = scenario.map;

        String roadsOf(List<String> edgeIds) =>
            edgeIds.map((id) => map.edgeById(id)!.roadName).join(' | ');

        // 1. Ciruas -> Cikande lurus di Jalan Raya Serang Jakarta non-tol (~18.2 km).
        final ciruasToCikande = pathfinder.findPath(
          map: map,
          originNodeId: 'n_ciruas',
          destinationNodeId: 'n_cikande',
        );
        expect(ciruasToCikande.found, isTrue);
        expect(
          ciruasToCikande.metrics.totalDistanceKm,
          inInclusiveRange(17.0, 19.5),
        );
        expect(
          roadsOf(ciruasToCikande.edgePath),
          contains('Jalan Raya Serang Jakarta'),
        );

        // 2. Terminal Pakupatan -> SMKN 1 lewat Jl. Sudirman & Jl. KH. A. Fatah Hasan (~3.5 km).
        final pakupatanToSmkn = pathfinder.findPath(
          map: map,
          originNodeId: 'n_pakupatan',
          destinationNodeId: 'n_smkn1',
        );
        expect(pakupatanToSmkn.found, isTrue);
        expect(
          pakupatanToSmkn.metrics.totalDistanceKm,
          inInclusiveRange(2.8, 4.2),
        );
        expect(
          roadsOf(pakupatanToSmkn.edgePath),
          contains('Jalan KH. A. Fatah Hasan'),
        );

        // 3. Alun-Alun -> UNTIRTA Sindangsari mengikuti Jalan Raya Serang - Pandeglang.
        final toUntirta = pathfinder.findPath(
          map: map,
          originNodeId: 'n_alun_alun',
          destinationNodeId: 'n_untirta',
        );
        expect(toUntirta.found, isTrue);
        expect(
          roadsOf(toUntirta.edgePath),
          contains('Jalan Raya Serang - Pandeglang'),
        );

        // 4. Alun-Alun -> RSUD Provinsi Banten mengikuti koridor selatan nyata (bukan potong sawah).
        final toRsudBanten = pathfinder.findPath(
          map: map,
          originNodeId: 'n_alun_alun',
          destinationNodeId: 'n_rsud_banten',
        );
        expect(toRsudBanten.found, isTrue);
        expect(
          toRsudBanten.metrics.totalDistanceKm,
          inInclusiveRange(3.5, 5.5),
        );

        // 5. Alun-Alun -> Pulo Ampel mengikuti pesisir Jalan Salira Indah (bukan potong Gunung Gede).
        final toPuloAmpel = pathfinder.findPath(
          map: map,
          originNodeId: 'n_alun_alun',
          destinationNodeId: 'n_pulo_ampel',
        );
        expect(toPuloAmpel.found, isTrue);
        expect(roadsOf(toPuloAmpel.edgePath), contains('Jalan Salira Indah'));
      },
    );

    test(
      'DynamicAStarGraph meringkas rute OSM panjang dengan bobot g(G) eksak 100% dan tata letak 2D rapi',
      () {
        final scenario = generator.generate(seed: 202604);
        final res = pathfinder.findPath(
          map: scenario.map,
          originNodeId: 'n_alun_alun',
          destinationNodeId: 'n_cikande',
        );
        expect(res.found, isTrue);

        const builder = DynamicAStarGraphBuilder();
        final graph = builder.build(
          map: scenario.map,
          result: res,
          originNodeId: 'n_alun_alun',
          destinationNodeId: 'n_cikande',
          originName: 'Alun-Alun Kota Serang',
          destinationName: 'Cikande',
          destinationDistrict: 'Kab. Serang',
        );
        expect(graph.isValid, isTrue);
        expect(graph.nodes.length, lessThanOrEqualTo(24));
        expect(graph.pages.last.isGoalReached, isTrue);
        // Bobot akhir f(G) = g(G) pada graf terkompresi harus persis sama dengan jarak OSM sebenarnya.
        expect(
          graph.optimalG,
          closeTo(res.metrics.totalDistanceKm, 0.05),
        );

        final nodeById = {for (final n in graph.nodes) n.id: n};
        double prevX = -1.0;
        double minY = 1.0;
        double maxY = 0.0;
        for (final id in graph.optimalPathIds) {
          final n = nodeById[id]!;
          expect(n.normalizedPos.dx, greaterThan(prevX));
          if (n.normalizedPos.dy < minY) minY = n.normalizedPos.dy;
          if (n.normalizedPos.dy > maxY) maxY = n.normalizedPos.dy;
          prevX = n.normalizedPos.dx;
        }
        expect(maxY - minY, greaterThan(0.04));
      },
    );
  });
}
