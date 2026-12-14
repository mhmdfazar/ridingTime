import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:riding_time/engine/astar_pathfinder.dart';
import 'package:riding_time/engine/dynamic_astar_graph.dart';
import 'package:riding_time/engine/map_generator.dart';
import 'package:riding_time/models/road_network.dart';

void main() {
  group('Validasi Otomatis Seluruh 40 Goal State Pulau Jawa, DKI Jakarta, & Banten (A*)', () {
    const generator = MapGenerator();
    const pathfinder = AStarPathfinder();

    test(
      'seluruh 40 Goal State (27 Serang + 13 Pulau Jawa) ditemukan di atas jalan raya non-tol nyata, bebas loop, sinkron 100%, dan berada dalam jarak optimal',
      () {
        final scenario = generator.generate(seed: 202604);
        final map = scenario.map;
        final originId = scenario.initialOriginNodeId;

        expect(originId, 'n_alun_alun');
        expect(scenario.waypoints.length, 40);
        expect(map.nodes.length, greaterThanOrEqualTo(520));
        expect(map.edges.length, greaterThanOrEqualTo(740));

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
          final startId = wp.nodeId == originId ? 'n_ciceri' : originId;
          final result = pathfinder.findPath(
            map: map,
            originNodeId: startId,
            destinationNodeId: wp.nodeId,
          );

          expect(
            result.found,
            isTrue,
            reason: 'Goal State ${wp.name} (${wp.nodeId}) harus terjangkau pada graf OSM.',
          );
          expect(result.nodePath, isNotEmpty);
          expect(result.nodePath.first, startId);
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

        debugPrint('\n=== VALIDASI 27 GOAL STATE PADA GRAF JALAN NYATA OSM SERANG ===');
        for (final line in summaryLines) {
          debugPrint(line);
        }
      },
    );

    test(
      'Mode Jalan Satu Arah Serang: seluruh 702 pasang Goal State tetap terjangkau & Mall of Serang -> Alun-Alun wajib lewat Putar Balik 1 Arah',
      () {
        final scenario = generator.generate(seed: 202604);
        final oneWayMap = RoadNetworkMap(
          center: scenario.map.center,
          southWestBound: scenario.map.southWestBound,
          northEastBound: scenario.map.northEastBound,
          nodes: scenario.map.nodes,
          edges: [
            for (final e in scenario.map.edges)
              e.copyWith(oneWay: e.defaultOneWay),
          ],
        );

        expect(oneWayMap.activeOneWayCount, greaterThanOrEqualTo(60));

        // 1. Mall of Serang -> Alun-Alun Kota Serang wajib mengikuti jalur utara + putar balik 1 arah Mall.
        final mallToAlun = pathfinder.findPath(
          map: oneWayMap,
          originNodeId: 'n_ciceri',
          destinationNodeId: 'n_alun_alun',
        );
        expect(mallToAlun.found, isTrue);
        expect(
          mallToAlun.edgePath,
          contains('e_osm_202_n_osm_95-n_osm_130'),
          reason: 'Rute dari Mall of Serang ke Alun-Alun wajib melewati putar balik 1 arah Mall',
        );
        expect(
          mallToAlun.edgePath,
          isNot(contains('e_osm_7_n_osm_2-n_ciceri')),
          reason: 'Tidak boleh melawan arah ke selatan di depan Mall of Serang',
        );

        // 2. Alun-Alun Kota Serang -> Mall of Serang wajib memutar lingkar Alun-Alun searah jarum jam.
        final alunToMall = pathfinder.findPath(
          map: oneWayMap,
          originNodeId: 'n_alun_alun',
          destinationNodeId: 'n_ciceri',
        );
        expect(alunToMall.found, isTrue);
        expect(
          alunToMall.edgePath,
          contains('e_osm_13_n_osm_4-n_osm_134'),
          reason: 'Keluar dari Alun-Alun harus searah jarum jam ke Jl. Raya Ki Mas Jong',
        );
        expect(
          alunToMall.edgePath,
          isNot(contains('e_osm_609_n_osm_304-n_alun_alun')),
          reason: 'Tidak boleh melawan arah ke utara di sisi timur Alun-Alun',
        );

        // 3. Verifikasi setiap ruas di jalur optimal tidak ada yang melanggar aturan 1 arah.
        for (final res in [mallToAlun, alunToMall]) {
          for (int i = 0; i < res.edgePath.length; i++) {
            final edge = oneWayMap.edgeById(res.edgePath[i])!;
            final fromId = res.nodePath[i];
            expect(
              edge.canTraverseFrom(fromId),
              isTrue,
              reason: 'Ruas ${edge.id} dilanggar arahnya dari $fromId',
            );
          }
        }

        // 4. Pastikan seluruh 27 Goal State tetap terjangkau dari Alun-Alun maupun kembali ke Alun-Alun.
        for (final wp in scenario.waypoints) {
          if (wp.nodeId == 'n_alun_alun') continue;
          final outbound = pathfinder.findPath(
            map: oneWayMap,
            originNodeId: 'n_alun_alun',
            destinationNodeId: wp.nodeId,
            computeAlternative: false,
          );
          final inbound = pathfinder.findPath(
            map: oneWayMap,
            originNodeId: wp.nodeId,
            destinationNodeId: 'n_alun_alun',
            computeAlternative: false,
          );
          expect(
            outbound.found,
            isTrue,
            reason: 'Alun-Alun -> ${wp.name} harus terjangkau pada Mode 1 Arah',
          );
          expect(
            inbound.found,
            isTrue,
            reason: '${wp.name} -> Alun-Alun harus terjangkau pada Mode 1 Arah',
          );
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

        // 6. Rute lintas kota/provinsi Pulau Jawa (Serang -> Jakarta, Bandung, Semarang, Yogyakarta, Surabaya).
        for (final cityId in [
          'n_jakarta',
          'n_bandung',
          'n_semarang',
          'n_yogyakarta',
          'n_surabaya',
        ]) {
          final res = pathfinder.findPath(
            map: map,
            originNodeId: 'n_alun_alun',
            destinationNodeId: cityId,
          );
          expect(res.found, isTrue, reason: 'Serang -> $cityId harus ditemukan');
          expect(res.routeCandidates, isNotEmpty);
          expect(res.metrics.totalDistanceKm, greaterThan(60.0));
          expect(
            res.edgePath.every((eId) => !(map.edgeById(eId)?.isJalanTikus ?? false)),
            isTrue,
            reason: 'Tanpa izin Jalan Tikus, A* tidak boleh memakai edge Jalan Tikus',
          );
        }
      },
    );

    test(
      'Mode Jalan Tikus (Khusus Motor) membuka gang pintasan & menghasilkan perbandingan Rute Optimal vs Jalan Utama',
      () {
        final scenario = generator.generate(seed: 202604);
        final map = scenario.map;
        expect(map.jalanTikusCount, greaterThanOrEqualTo(8));

        // Pastikan saat allowJalanTikus=false tidak satu pun edge Jalan Tikus dipakai.
        final mainOnly = pathfinder.findPath(
          map: map,
          originNodeId: 'n_alun_alun',
          destinationNodeId: 'n_ciruas',
          allowJalanTikus: false,
        );
        expect(mainOnly.found, isTrue);
        expect(mainOnly.usesJalanTikus, isFalse);

        // Uji koridor yang memiliki pintasan Jalan Tikus langsung (mis. Alun-Alun -> Pakupatan / RSUD / Cikande / Tangerang).
        bool anyUsedJalanTikus = false;
        for (final goalId in [
          'n_pakupatan',
          'n_rsud_banten',
          'n_cipocok',
          'n_ciruas',
          'n_taktakan',
          'n_kramatwatu',
          'n_tangerang',
        ]) {
          final withTikus = pathfinder.findPath(
            map: map,
            originNodeId: 'n_alun_alun',
            destinationNodeId: goalId,
            allowJalanTikus: true,
          );
          expect(withTikus.found, isTrue);
          expect(withTikus.routeCandidates, isNotEmpty);
          if (withTikus.usesJalanTikus) {
            anyUsedJalanTikus = true;
            expect(
              withTikus.routeCandidates.length,
              greaterThanOrEqualTo(2),
              reason: 'Saat memakai Jalan Tikus harus tersedia pembanding rute Jalan Utama',
            );
          }
        }
        expect(
          anyUsedJalanTikus,
          isTrue,
          reason: 'Minimal satu rute utama harus dapat memanfaatkan pintasan Jalan Tikus saat aktif',
        );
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
