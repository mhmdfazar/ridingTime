import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/foundation.dart';

import '../models/astar_result.dart';
import '../models/road_network.dart';
import 'min_heap.dart';

/// Simpul pada graf A* dinamis yang diturunkan langsung dari jaringan jalan Serang
/// untuk pasangan Start State dan Goal State yang sedang dipilih.
@immutable
class DynamicGraphNode {
  const DynamicGraphNode({
    required this.id,
    required this.code,
    required this.label,
    required this.normalizedPos,
    required this.isOrigin,
    required this.isGoal,
  });

  final String id;
  final String code;
  final String label;
  final Offset normalizedPos;
  final bool isOrigin;
  final bool isGoal;
}

/// Ruas pada graf A* dinamis dengan geometri jalan raya terproyeksi, jarak aktual (km),
/// estimasi waktu, dan status lalu lintas nyata.
@immutable
class DynamicGraphEdge {
  const DynamicGraphEdge({
    required this.id,
    required this.fromId,
    required this.toId,
    required this.roadName,
    required this.distanceKm,
    required this.weightedCostKm,
    required this.estimatedMinutes,
    required this.traffic,
    this.oneWay = OneWayDirection.none,
    this.normalizedGeometry = const [],
  });

  final String id;
  final String fromId;
  final String toId;
  final String roadName;
  final double distanceKm;
  final double weightedCostKm;
  final double estimatedMinutes;
  final RoadTraffic traffic;
  final OneWayDirection oneWay;

  /// Titik kurva ruas jalan raya asli yang diproyeksikan ke ruang (0..1) graf A*,
  /// sehingga mode "Graf A*" merender lekukan jalan nyata bukan garis lurus.
  final List<Offset> normalizedGeometry;
}

/// Satu entri kandidat pada Tabel Evaluasi Open List untuk sebuah halaman langkah A*.
@immutable
class DynamicOpenEntry {
  const DynamicOpenEntry({
    required this.nodeId,
    required this.code,
    required this.label,
    required this.gCost,
    required this.hCost,
    required this.fCost,
    required this.pathCodes,
    this.viaRoadName,
    this.trafficTag,
  });

  final String nodeId;
  final String code;
  final String label;
  final double gCost;
  final double hCost;
  final double fCost;
  final List<String> pathCodes;
  final String? viaRoadName;
  final String? trafficTag;
}

/// Satu halaman evaluasi algoritma A* (Halaman 1..N) yang jumlah dan isinya
/// berubah dinamis mengikuti Start State serta Goal State yang dipilih pengguna.
@immutable
class DynamicAStarPage {
  const DynamicAStarPage({
    required this.pageNumber,
    required this.totalPages,
    required this.expandedFromCode,
    required this.expandedFromLabel,
    required this.selectedNodeId,
    required this.selectedEntry,
    required this.closedNodeIds,
    required this.openList,
    required this.expansionFormula,
    required this.decisionText,
    required this.activeTreeParents,
    required this.ignoredEdgeKeys,
    required this.isGoalReached,
  });

  final int pageNumber;
  final int totalPages;
  final String expandedFromCode;
  final String expandedFromLabel;
  final String selectedNodeId;
  final DynamicOpenEntry selectedEntry;
  final Set<String> closedNodeIds;
  final List<DynamicOpenEntry> openList;
  final String expansionFormula;
  final String decisionText;
  final Map<String, String> activeTreeParents;
  final Set<String> ignoredEdgeKeys;
  final bool isGoalReached;
}

/// Paket graf A* dinamis lengkap beserta seluruh halaman evaluasi untuk satu rute aktif.
@immutable
class DynamicAStarGraph {
  const DynamicAStarGraph({
    required this.routeKey,
    required this.originName,
    required this.destinationName,
    required this.destinationDistrict,
    required this.nodes,
    required this.edges,
    required this.pages,
    required this.optimalPathIds,
    required this.optimalPathCodes,
    required this.optimalDistanceKm,
    required this.optimalMinutes,
    required this.optimalG,
    required this.optimalH,
    required this.optimalF,
  });

  final String routeKey;
  final String originName;
  final String destinationName;
  final String destinationDistrict;
  final List<DynamicGraphNode> nodes;
  final List<DynamicGraphEdge> edges;
  final List<DynamicAStarPage> pages;
  final List<String> optimalPathIds;
  final List<String> optimalPathCodes;
  final double optimalDistanceKm;
  final double optimalMinutes;
  final double optimalG;
  final double optimalH;
  final double optimalF;

  bool get isValid => nodes.isNotEmpty && pages.isNotEmpty;
}

class _OpenState {
  const _OpenState({
    required this.nodeId,
    required this.g,
    required this.h,
    required this.f,
    required this.pathIds,
    this.viaRoadName,
    this.trafficTag,
  });

  final String nodeId;
  final double g;
  final double h;
  final double f;
  final List<String> pathIds;
  final String? viaRoadName;
  final String? trafficTag;
}

/// Membangun graf A* dinamis berbasis koordinat geografis Serang dan rumus Haversine (km),
/// dengan topologi, bobot ruas, tabel Open List, serta jumlah halaman yang berubah
/// otomatis untuk setiap Goal State berbeda.
class DynamicAStarGraphBuilder {
  const DynamicAStarGraphBuilder();

  static String fmt(double val) => val.toStringAsFixed(2);

  DynamicAStarGraph build({
    required RoadNetworkMap map,
    required AStarResult? result,
    required String originNodeId,
    required String destinationNodeId,
    required String originName,
    required String destinationName,
    required String destinationDistrict,
    bool allowJalanTikus = false,
  }) {
    final originNode = map.nodeById(originNodeId);
    final goalNode = map.nodeById(destinationNodeId);
    if (originNode == null || goalNode == null) {
      return DynamicAStarGraph(
        routeKey: '$originNodeId->$destinationNodeId',
        originName: originName,
        destinationName: destinationName,
        destinationDistrict: destinationDistrict,
        nodes: const [],
        edges: const [],
        pages: const [],
        optimalPathIds: const [],
        optimalPathCodes: const [],
        optimalDistanceKm: 0,
        optimalMinutes: 0,
        optimalG: 0,
        optimalH: 0,
        optimalF: 0,
      );
    }

    // 1. Pilih & ringkas koridor utama dari graf jalan OSM nyata (505 simpul):
    //    Bila jalur optimal memiliki > 12 persimpangan kecil berurutan, gabungkan menjadi
    //    8-12 persimpangan kunci dengan jarak km & bobot eksak yang identik 100%,
    //    lalu tambahkan cabang alternatif pembanding agar Graf A* selalu rapi & mudah dibaca.
    final rawOptimalSpine =
        (result != null && result.found && result.nodePath.isNotEmpty)
        ? result.nodePath
        : <String>[
            originNodeId,
            if (destinationNodeId != originNodeId) destinationNodeId,
          ];
    final rawOptimalEdges =
        (result != null && result.found) ? result.edgePath : const <String>[];

    // Tentukan indeks simpul kunci pada jalur optimal (maks 12 simpul agar rapi).
    final List<int> spineKeyIndices;
    if (rawOptimalSpine.length <= 12) {
      spineKeyIndices = [for (int i = 0; i < rawOptimalSpine.length; i++) i];
    } else {
      const targetSpines = 11;
      final picked = <int>{0, rawOptimalSpine.length - 1};
      for (int k = 1; k < targetSpines - 1; k++) {
        final idx =
            ((k * (rawOptimalSpine.length - 1)) / (targetSpines - 1)).round();
        picked.add(idx.clamp(1, rawOptimalSpine.length - 2));
      }
      spineKeyIndices = picked.toList()..sort();
    }

    final optimalSpine = [
      for (final idx in spineKeyIndices) rawOptimalSpine[idx],
    ];
    final involvedNodeIds = <String>{...optimalSpine};

    // Bangun daftar ruas terkompresi (edge makro) sepanjang jalur optimal dengan bobot eksak.
    final macroEdgeSpecs =
        <(
          String id,
          String fromId,
          String toId,
          String roadName,
          double distKm,
          double weightedKm,
          double mins,
          RoadTraffic traffic,
          OneWayDirection oneWay,
        )>[];

    final optimalSpineEdgeIds = <String>{};
    if (rawOptimalEdges.length == rawOptimalSpine.length - 1) {
      for (int k = 0; k < spineKeyIndices.length - 1; k++) {
        final startI = spineKeyIndices[k];
        final endI = spineKeyIndices[k + 1];
        double sumDist = 0.0;
        double sumWeighted = 0.0;
        double sumMins = 0.0;
        String bestRoadName = 'Jalan Utama Serang';
        double longestSeg = -1.0;
        RoadTraffic worstTraffic = RoadTraffic.lancar;
        bool hasOneWay = false;
        for (int eIdx = startI; eIdx < endI; eIdx++) {
          final e = map.edgeById(rawOptimalEdges[eIdx]);
          if (e == null) continue;
          optimalSpineEdgeIds.add(e.id);
          sumDist += e.distanceKm;
          final mult = e.isTraversable ? e.costMultiplier : 1.0;
          sumWeighted += e.distanceKm * mult;
          final speed = math.max(12.0, e.estimatedSpeedKmh);
          sumMins += (e.distanceKm / speed) * 60.0;
          if (e.distanceKm > longestSeg && e.roadName.isNotEmpty) {
            longestSeg = e.distanceKm;
            bestRoadName = e.roadName;
          }
          if (e.traffic.index > worstTraffic.index) {
            worstTraffic = e.traffic;
          }
          if (e.isOneWay) {
            hasOneWay = true;
          }
        }
        macroEdgeSpecs.add((
          'macro_opt_$k',
          rawOptimalSpine[startI],
          rawOptimalSpine[endI],
          bestRoadName,
          sumDist,
          sumWeighted,
          sumMins,
          worstTraffic,
          hasOneWay ? OneWayDirection.forward : OneWayDirection.none,
        ));
      }
    }

    // Tambahkan jalur alternatif terkompresi (2-4 simpul paralel) jika ada,
    // sehingga poligon 2D pembanding tampak nyata pada Graf A*.
    int altAddedCount = 0;
    if (result != null &&
        result.hasAlternative &&
        result.alternativeNodePath.length >= 3 &&
        result.alternativeEdgePath.length ==
            result.alternativeNodePath.length - 1) {
      final altNodes = result.alternativeNodePath;
      final altEdges = result.alternativeEdgePath;
      // Cari segmen divergen dari optimalSpine.
      int? divStartSpine;
      for (int i = 0; i < altNodes.length; i++) {
        if (involvedNodeIds.contains(altNodes[i])) {
          divStartSpine = i;
        } else {
          break;
        }
      }
      int? divEndSpine;
      for (int i = altNodes.length - 1; i >= 0; i--) {
        if (involvedNodeIds.contains(altNodes[i])) {
          divEndSpine = i;
        } else {
          break;
        }
      }
      if (divStartSpine != null &&
          divEndSpine != null &&
          divEndSpine - divStartSpine >= 2) {
        final midSpan = divEndSpine - divStartSpine;
        final altPickCount = math.min(3, midSpan - 1);
        final altKeyIndices = <int>[divStartSpine];
        for (int k = 1; k <= altPickCount; k++) {
          final idx =
              divStartSpine + ((k * midSpan) / (altPickCount + 1)).round();
          if (idx > altKeyIndices.last && idx < divEndSpine) {
            altKeyIndices.add(idx);
          }
        }
        altKeyIndices.add(divEndSpine);

        for (final idx in altKeyIndices) {
          if (involvedNodeIds.add(altNodes[idx])) {
            altAddedCount++;
          }
        }
        for (int k = 0; k < altKeyIndices.length - 1; k++) {
          final sI = altKeyIndices[k];
          final eI = altKeyIndices[k + 1];
          double sumDist = 0.0;
          double sumWeighted = 0.0;
          double sumMins = 0.0;
          String roadName = 'Jalur Alternatif Serang';
          double longest = -1.0;
          RoadTraffic worstTraffic = RoadTraffic.lancar;
          bool hasOneWay = false;
          for (int eIdx = sI; eIdx < eI; eIdx++) {
            final e = map.edgeById(altEdges[eIdx]);
            if (e == null) continue;
            sumDist += e.distanceKm;
            final mult = e.isTraversable ? e.costMultiplier : 1.0;
            sumWeighted += e.distanceKm * mult;
            sumMins += (e.distanceKm / math.max(12.0, e.estimatedSpeedKmh)) * 60.0;
            if (e.distanceKm > longest && e.roadName.isNotEmpty) {
              longest = e.distanceKm;
              roadName = e.roadName;
            }
            if (e.traffic.index > worstTraffic.index) {
              worstTraffic = e.traffic;
            }
            if (e.isOneWay) {
              hasOneWay = true;
            }
          }
          macroEdgeSpecs.add((
            'macro_alt_$k',
            altNodes[sI],
            altNodes[eI],
            roadName,
            sumDist,
            sumWeighted,
            sumMins,
            worstTraffic,
            hasOneWay ? OneWayDirection.forward : OneWayDirection.none,
          ));
        }
      }
    }

    // Tambahkan hingga 6 cabang terevaluasi terdekat yang terhubung ke simpul kunci.
    const int maxBranchAdditions = 8;
    int addedBranches = altAddedCount;
    final seenPairKeys = <String>{
      for (final m in macroEdgeSpecs) '${m.$2}|${m.$3}',
      for (final m in macroEdgeSpecs) '${m.$3}|${m.$2}',
    };
    if (result != null && addedBranches < maxBranchAdditions) {
      final candidates = result.steps
          .where((s) => !involvedNodeIds.contains(s.currentNodeId))
          .toList()
        ..sort((a, b) => a.fScore.compareTo(b.fScore));

      for (final step in candidates) {
        if (addedBranches >= maxBranchAdditions) break;
        final id = step.currentNodeId;
        final incident = map.edgesFrom(id).where(
          (e) =>
              e.isTraversable &&
              (!e.isJalanTikus || allowJalanTikus) &&
              !optimalSpineEdgeIds.contains(e.id) &&
              involvedNodeIds.contains(map.otherNodeId(e, id)),
        );
        if (incident.isNotEmpty && involvedNodeIds.add(id)) {
          addedBranches++;
          for (final e in incident) {
            final pk = '${e.fromNodeId}|${e.toNodeId}';
            if (!seenPairKeys.add(pk)) continue;
            seenPairKeys.add('${e.toNodeId}|${e.fromNodeId}');
            final mult = e.isTraversable ? e.costMultiplier : 1.0;
            macroEdgeSpecs.add((
              e.id,
              e.fromNodeId,
              e.toNodeId,
              e.roadName,
              e.distanceKm,
              e.distanceKm * mult,
              (e.distanceKm / math.max(12.0, e.estimatedSpeedKmh)) * 60.0,
              e.traffic,
              e.oneWay,
            ));
          }
        }
      }
    }

    // Sertakan pula ruas silang langsung antar simpul yang sudah terlibat.
    for (final edge in map.edges) {
      if (!edge.isTraversable ||
          (edge.isJalanTikus && !allowJalanTikus) ||
          optimalSpineEdgeIds.contains(edge.id)) {
        continue;
      }
      if (involvedNodeIds.contains(edge.fromNodeId) &&
          involvedNodeIds.contains(edge.toNodeId)) {
        final pk = '${edge.fromNodeId}|${edge.toNodeId}';
        if (!seenPairKeys.add(pk)) continue;
        seenPairKeys.add('${edge.toNodeId}|${edge.fromNodeId}');
        macroEdgeSpecs.add((
          edge.id,
          edge.fromNodeId,
          edge.toNodeId,
          edge.roadName,
          edge.distanceKm,
          edge.distanceKm * edge.costMultiplier,
          (edge.distanceKm / math.max(12.0, edge.estimatedSpeedKmh)) * 60.0,
          edge.traffic,
          edge.oneWay,
        ));
      }
    }

    // 2. Tata letak jaringan 2D alami berbasis orientasi geografis (S -> G kiri ke kanan):
    //    - Jalur optimal tetap mengalir teratur kiri->kanan NAMUN mempertahankan kontur
    //      lekukan 2D geografis alami (tidak kaku melurus rata di satu garis datar).
    //    - Cabang alternatif & tetangga Open List membentuk poligon jaringan 2D di sisi
    //      utara/selatan koridor dengan pemisahan bersih tanpa tumpang tindih.
    final involvedNodes = involvedNodeIds
        .map(map.nodeById)
        .whereType<RoadNode>()
        .toList(growable: false);

    final spineIndex = <String, int>{
      for (int i = 0; i < optimalSpine.length; i++) optimalSpine[i]: i,
    };
    final normMap = <String, Offset>{};
    final spineLen = optimalSpine.length;

    final sLat = originNode.position.latitude;
    final sLng = originNode.position.longitude;
    final gLat = goalNode.position.latitude;
    final gLng = goalNode.position.longitude;
    final dLng = gLng - sLng;
    final dLat = gLat - sLat;
    final sgLen = math.max(1e-5, math.sqrt(dLng * dLng + dLat * dLat));
    final ux = dLng / sgLen;
    final uy = dLat / sgLen;
    // Vektor tegak lurus terhadap koridor S -> G (positif = sisi kiri/utara gerak).
    final vx = -uy;
    final vy = ux;

    double perpOf(String nodeId) {
      final n = map.nodeById(nodeId);
      if (n == null) return 0.0;
      final rx = n.position.longitude - sLng;
      final ry = n.position.latitude - sLat;
      return rx * vx + ry * vy;
    }

    double alongOf(String nodeId) {
      final n = map.nodeById(nodeId);
      if (n == null) return 0.5;
      final rx = n.position.longitude - sLng;
      final ry = n.position.latitude - sLat;
      return (rx * ux + ry * uy) / sgLen;
    }

    double maxAbsSpinePerp = 0.0;
    for (final id in optimalSpine) {
      final p = perpOf(id).abs();
      if (p > maxAbsSpinePerp) maxAbsSpinePerp = p;
    }

    if (spineLen == 1) {
      normMap[optimalSpine.first] = const Offset(0.50, 0.50);
    } else {
      for (int i = 0; i < spineLen; i++) {
        final t = i / (spineLen - 1);
        final x = 0.06 + t * 0.88;
        // Gabungkan offset geografis tegak lurus asli + kontur organik lembut
        // sehingga jalur optimal membentuk kurva jaringan 2D alami (tidak garis datar kaku).
        final geoTerm = maxAbsSpinePerp > 0.0025
            ? -(perpOf(optimalSpine[i]) / maxAbsSpinePerp) * 0.13
            : 0.0;
        final waveTerm = math.sin(t * math.pi * 1.35) * 0.085 * (1.0 - (t - 0.5).abs() * 0.6);
        final y = (0.50 + geoTerm * 0.65 + waveTerm).clamp(0.34, 0.66);
        normMap[optimalSpine[i]] = Offset(x, y);
      }
    }

    double spineYAtX(double x) {
      if (spineLen <= 1) return 0.50;
      final frac = ((x - 0.06) / 0.88).clamp(0.0, 1.0);
      final idxF = frac * (spineLen - 1);
      final i0 = idxF.floor().clamp(0, spineLen - 1);
      final i1 = math.min(spineLen - 1, i0 + 1);
      final localT = idxF - i0;
      final y0 = normMap[optimalSpine[i0]]!.dy;
      final y1 = normMap[optimalSpine[i1]]!.dy;
      return y0 + (y1 - y0) * localT;
    }

    // Tempatkan simpul cabang & jalur alternatif membentuk jaringan 2D di atas/bawah koridor.
    final branchIds = involvedNodeIds
        .where((id) => !spineIndex.containsKey(id))
        .toList(growable: false);

    final topLane = <(String id, double anchorX, double mag)>[];
    final bottomLane = <(String id, double anchorX, double mag)>[];

    double maxBranchPerp = 0.004;
    for (final id in branchIds) {
      final p = perpOf(id).abs();
      if (p > maxBranchPerp) maxBranchPerp = p;
    }

    for (final id in branchIds) {
      final connectedSpineXs = <double>[];
      for (final e in macroEdgeSpecs) {
        if (e.$2 == id && normMap.containsKey(e.$3)) {
          connectedSpineXs.add(normMap[e.$3]!.dx);
        } else if (e.$3 == id && normMap.containsKey(e.$2)) {
          connectedSpineXs.add(normMap[e.$2]!.dx);
        }
      }
      final double anchorX;
      if (connectedSpineXs.isNotEmpty) {
        final avgSpine =
            connectedSpineXs.reduce((a, b) => a + b) / connectedSpineXs.length;
        final geoX = 0.08 + alongOf(id).clamp(0.0, 1.0) * 0.84;
        anchorX = (avgSpine * 0.65 + geoX * 0.35).clamp(0.10, 0.90);
      } else {
        anchorX = (0.10 + alongOf(id).clamp(0.0, 1.0) * 0.80).clamp(0.10, 0.90);
      }

      final perp = perpOf(id);
      final normMag = (perp.abs() / maxBranchPerp).clamp(0.25, 1.0);
      final preferTop = perp >= 0;

      if (preferTop && topLane.length <= bottomLane.length + 2) {
        topLane.add((id, anchorX, normMag));
      } else if (!preferTop && bottomLane.length <= topLane.length + 2) {
        bottomLane.add((id, anchorX, normMag));
      } else if (topLane.length <= bottomLane.length) {
        topLane.add((id, anchorX, normMag));
      } else {
        bottomLane.add((id, anchorX, normMag));
      }
    }

    void placeLane(
      List<(String id, double anchorX, double mag)> lane, {
      required bool isTop,
    }) {
      if (lane.isEmpty) return;
      lane.sort((a, b) => a.$2.compareTo(b.$2));
      final count = lane.length;
      final minGap = math.min(0.15, 0.78 / math.max(count, 1));
      final xs = <double>[for (final item in lane) item.$2];

      for (int i = 1; i < count; i++) {
        if (xs[i] < xs[i - 1] + minGap) {
          xs[i] = xs[i - 1] + minGap;
        }
      }
      if (xs.last > 0.92) {
        final overflow = xs.last - 0.92;
        for (int i = 0; i < count; i++) {
          xs[i] = (xs[i] - overflow).clamp(0.08, 0.92);
        }
        for (int i = count - 2; i >= 0; i--) {
          if (xs[i] > xs[i + 1] - minGap) {
            xs[i] = (xs[i + 1] - minGap).clamp(0.08, 0.92);
          }
        }
      }

      for (int i = 0; i < count; i++) {
        final x = xs[i].clamp(0.08, 0.92);
        final baseY = spineYAtX(x);
        final depth = 0.20 + lane[i].$3 * 0.14 + (i.isOdd ? 0.04 : 0.0);
        final y = isTop
            ? (baseY - depth).clamp(0.11, 0.30)
            : (baseY + depth).clamp(0.70, 0.89);
        normMap[lane[i].$1] = Offset(x, y);
      }
    }

    placeLane(topLane, isTop: true);
    placeLane(bottomLane, isTop: false);

    List<Offset> sampleQuadBezier(Offset p0, Offset ctrl, Offset p2) {
      const steps = 12;
      final pts = <Offset>[];
      for (int s = 0; s <= steps; s++) {
        final t = s / steps;
        final omt = 1.0 - t;
        final x = omt * omt * p0.dx + 2 * omt * t * ctrl.dx + t * t * p2.dx;
        final y = omt * omt * p0.dy + 2 * omt * t * ctrl.dy + t * t * p2.dy;
        pts.add(Offset(x, y));
      }
      return List<Offset>.unmodifiable(pts);
    }

    int skipArchToggle = 0;
    final subEdges = <DynamicGraphEdge>[];
    for (final spec in macroEdgeSpecs) {
      final (
        id,
        fromId,
        toId,
        roadName,
        distKm,
        weightedKm,
        mins,
        traffic,
        oneWay,
      ) = spec;

      final pA = normMap[fromId] ?? const Offset(0.5, 0.5);
      final pB = normMap[toId] ?? const Offset(0.5, 0.5);
      final idxA = spineIndex[fromId];
      final idxB = spineIndex[toId];

      final List<Offset> curveGeom;
      if (idxA != null && idxB != null) {
        if ((idxA - idxB).abs() == 1) {
          final midX = (pA.dx + pB.dx) / 2;
          final midY = (pA.dy + pB.dy) / 2;
          curveGeom = sampleQuadBezier(pA, Offset(midX, midY), pB);
        } else {
          final archUp = (skipArchToggle++).isEven;
          final midX = (pA.dx + pB.dx) / 2;
          final ctrlY = archUp ? 0.24 : 0.76;
          curveGeom = sampleQuadBezier(pA, Offset(midX, ctrlY), pB);
        }
      } else {
        final midX = (pA.dx + pB.dx) / 2;
        final avgY = (pA.dy + pB.dy) / 2;
        final bend = avgY < 0.50 ? -0.055 : 0.055;
        final ctrlY = (avgY + bend).clamp(0.06, 0.94);
        curveGeom = sampleQuadBezier(pA, Offset(midX, ctrlY), pB);
      }

      subEdges.add(
        DynamicGraphEdge(
          id: id,
          fromId: fromId,
          toId: toId,
          roadName: roadName,
          distanceKm: distKm,
          weightedCostKm: weightedKm,
          estimatedMinutes: mins,
          traffic: traffic,
          oneWay: oneWay,
          normalizedGeometry: curveGeom,
        ),
      );
    }

    // 3. Beri kode simpul urut & intuitif (S -> A -> B -> ... -> G di jalur optimal, lalu cabang).
    final codeMap = <String, String>{
      originNodeId: 'S',
      destinationNodeId: 'G',
    };
    final orderedDiscovery = <String>[
      ...optimalSpine,
      ...topLane.map((e) => e.$1),
      ...bottomLane.map((e) => e.$1),
      ...involvedNodeIds,
    ];

    int codeCounter = 0;
    String nextCode() {
      const letters = 'ABCDEFHIJKLMNPRTUVWXYZ';
      if (codeCounter < letters.length) {
        return letters[codeCounter++];
      }
      final idx = codeCounter - letters.length + 1;
      codeCounter++;
      return 'P$idx';
    }

    for (final id in orderedDiscovery) {
      if (!codeMap.containsKey(id) && normMap.containsKey(id)) {
        codeMap[id] = nextCode();
      }
    }

    final labelMap = <String, String>{
      originNodeId: originName,
      destinationNodeId: destinationName,
    };
    final adj = <String, List<DynamicGraphEdge>>{
      for (final id in normMap.keys) id: <DynamicGraphEdge>[],
    };
    for (final edge in subEdges) {
      if (edge.oneWay != OneWayDirection.reverse) {
        adj[edge.fromId]?.add(edge);
      }
      if (edge.oneWay != OneWayDirection.forward) {
        adj[edge.toId]?.add(edge);
      }
    }
    for (final n in involvedNodes) {
      if (labelMap.containsKey(n.id)) continue;
      if (n.label != null && n.label!.isNotEmpty) {
        labelMap[n.id] = n.label!;
      } else {
        final incident = adj[n.id];
        labelMap[n.id] = (incident != null && incident.isNotEmpty)
            ? 'Simpang ${incident.first.roadName}'
            : 'Simpul ${codeMap[n.id]}';
      }
    }

    final graphNodes = involvedNodes
        .map(
          (n) => DynamicGraphNode(
            id: n.id,
            code: codeMap[n.id] ?? '?',
            label: labelMap[n.id] ?? n.id,
            normalizedPos: normMap[n.id] ?? const Offset(0.5, 0.5),
            isOrigin: n.id == originNodeId,
            isGoal: n.id == destinationNodeId,
          ),
        )
        .toList(growable: false);

    // 4. Jalankan replay A* dengan jarak geometri jalan nyata (g) & heuristik Haversine murni (h)
    //    sehingga 100% konsisten dengan AStarPathfinder.
    double heuristicKm(String nodeId) {
      final n = map.nodeById(nodeId);
      if (n == null) return 0.0;
      return haversineDistanceKm(n.position, goalNode.position);
    }

    final closed = <String>{originNodeId};
    final closedBestF = <String, double>{
      originNodeId: heuristicKm(originNodeId),
    };
    final openMap = <String, _OpenState>{};
    final activeParents = <String, String>{};
    final ignoredEdges = <String>{};
    final rawPages = <DynamicAStarPage>[];

    final initNotes = <String>[];
    for (final edge in adj[originNodeId] ?? const <DynamicGraphEdge>[]) {
      final nextId = edge.fromId == originNodeId ? edge.toId : edge.fromId;
      if (nextId == originNodeId) continue;
      final g = edge.weightedCostKm;
      final h = heuristicKm(nextId);
      final f = g + h;
      final existing = openMap[nextId];
      if (existing == null || f < existing.f) {
        openMap[nextId] = _OpenState(
          nodeId: nextId,
          g: g,
          h: h,
          f: f,
          pathIds: [originNodeId, nextId],
          viaRoadName: edge.roadName,
          trafficTag: edge.traffic.name,
        );
        activeParents[nextId] = originNodeId;
        initNotes.add(
          '${codeMap[nextId]} (${edge.roadName}): g=${fmt(g)}, h=${fmt(h)}, f=${fmt(f)}',
        );
      }
    }

    String expansionHeader = initNotes.isEmpty
        ? 'Start State S ($originName) sudah berada di Goal State $destinationName.'
        : 'Ekspansi Awal dari Start State S ($originName): ${initNotes.take(3).join(' | ')}${initNotes.length > 3 ? ' (+${initNotes.length - 3} cabang)' : ''}';
    String expandedFromCode = 'S';
    String expandedFromLabel = originName;

    _OpenState? goalState;

    if (originNodeId == destinationNodeId) {
      final entry = DynamicOpenEntry(
        nodeId: destinationNodeId,
        code: 'G',
        label: destinationName,
        gCost: 0.0,
        hCost: 0.0,
        fCost: 0.0,
        pathCodes: const ['S'],
      );
      rawPages.add(
        DynamicAStarPage(
          pageNumber: 1,
          totalPages: 1,
          expandedFromCode: 'S',
          expandedFromLabel: originName,
          selectedNodeId: destinationNodeId,
          selectedEntry: entry,
          closedNodeIds: {originNodeId},
          openList: [entry],
          expansionFormula: expansionHeader,
          decisionText: 'Pengendara sudah berada di Goal State $destinationName.',
          activeTreeParents: const {},
          ignoredEdgeKeys: const {},
          isGoalReached: true,
        ),
      );
    } else {
      int pageNum = 0;
      final heap = MinHeap<_OpenState>((a, b) {
        final cmp = a.f.compareTo(b.f);
        if (cmp != 0) return cmp;
        return a.h.compareTo(b.h);
      });
      for (final st in openMap.values) {
        heap.push(st);
      }

      while (openMap.isNotEmpty) {
        pageNum++;
        final openListSorted = openMap.values.toList()
          ..sort((a, b) {
            final cmp = a.f.compareTo(b.f);
            if (cmp != 0) return cmp;
            return (codeMap[a.nodeId] ?? '').compareTo(codeMap[b.nodeId] ?? '');
          });

        final selected = openListSorted.first;
        final isGoal = selected.nodeId == destinationNodeId;

        DynamicOpenEntry toEntry(_OpenState st) => DynamicOpenEntry(
          nodeId: st.nodeId,
          code: codeMap[st.nodeId] ?? '?',
          label: labelMap[st.nodeId] ?? st.nodeId,
          gCost: st.g,
          hCost: st.h,
          fCost: st.f,
          pathCodes: st.pathIds.map((id) => codeMap[id] ?? '?').toList(),
          viaRoadName: st.viaRoadName,
          trafficTag: st.trafficTag,
        );

        final selectedEntry = toEntry(selected);
        final openEntries = openListSorted.take(7).map(toEntry).toList();
        final pathStr = selectedEntry.pathCodes.join(' → ');

        final decisionText = isGoal
            ? 'Goal State $destinationName (G) tercapai optimal dengan f(G) = ${fmt(selected.f)} km (jalur: $pathStr).'
            : 'Pilih simpul ${selectedEntry.code} (${selectedEntry.label}) karena memiliki f(${selectedEntry.code}) = ${fmt(selected.f)} km terkecil pada Open List (jalur: $pathStr).';

        rawPages.add(
          DynamicAStarPage(
            pageNumber: pageNum,
            totalPages: 0,
            expandedFromCode: expandedFromCode,
            expandedFromLabel: expandedFromLabel,
            selectedNodeId: selected.nodeId,
            selectedEntry: selectedEntry,
            closedNodeIds: Set<String>.unmodifiable(closed),
            openList: List<DynamicOpenEntry>.unmodifiable(openEntries),
            expansionFormula: expansionHeader,
            decisionText: decisionText,
            activeTreeParents: Map<String, String>.unmodifiable(activeParents),
            ignoredEdgeKeys: Set<String>.unmodifiable(ignoredEdges),
            isGoalReached: isGoal,
          ),
        );

        if (isGoal) {
          goalState = selected;
          break;
        }

        openMap.remove(selected.nodeId);
        closed.add(selected.nodeId);
        closedBestF[selected.nodeId] = selected.f;
        expandedFromCode = selectedEntry.code;
        expandedFromLabel = selectedEntry.label;

        final notes = <String>[];
        for (final edge in adj[selected.nodeId] ?? const <DynamicGraphEdge>[]) {
          final nextId =
              edge.fromId == selected.nodeId ? edge.toId : edge.fromId;
          final edgeKey = '${selected.nodeId}->$nextId';
          final nextCode = codeMap[nextId] ?? '?';
          final g = selected.g + edge.weightedCostKm;
          final h = heuristicKm(nextId);
          final f = g + h;

          if (closed.contains(nextId)) {
            ignoredEdges.add(edgeKey);
            final closedF = closedBestF[nextId] ?? 0.0;
            notes.add(
              '${selectedEntry.code}→$nextCode: f=${fmt(f)} (diabaikan, $nextCode sudah Closed f=${fmt(closedF)})',
            );
            continue;
          }

          final existing = openMap[nextId];
          if (existing != null) {
            if (f < existing.f - 1e-6) {
              final oldParent = activeParents[nextId];
              if (oldParent != null) {
                ignoredEdges.add('$oldParent->$nextId');
              }
              final updated = _OpenState(
                nodeId: nextId,
                g: g,
                h: h,
                f: f,
                pathIds: [...selected.pathIds, nextId],
                viaRoadName: edge.roadName,
                trafficTag: edge.traffic.name,
              );
              openMap[nextId] = updated;
              activeParents[nextId] = selected.nodeId;
              heap.push(updated);
              notes.add(
                '$nextCode (diperbarui via ${selectedEntry.code}): g=${fmt(g)}, h=${fmt(h)}, f=${fmt(f)} (< ${fmt(existing.f)})',
              );
            } else {
              ignoredEdges.add(edgeKey);
              notes.add(
                '${selectedEntry.code}→$nextCode: f=${fmt(f)} (diabaikan, f($nextCode)=${fmt(existing.f)} lebih kecil)',
              );
            }
          } else {
            final added = _OpenState(
              nodeId: nextId,
              g: g,
              h: h,
              f: f,
              pathIds: [...selected.pathIds, nextId],
              viaRoadName: edge.roadName,
              trafficTag: edge.traffic.name,
            );
            openMap[nextId] = added;
            activeParents[nextId] = selected.nodeId;
            heap.push(added);
            notes.add(
              '$nextCode (${edge.roadName}): g=${fmt(selected.g)}+${fmt(edge.weightedCostKm)}=${fmt(g)}, h=${fmt(h)}, f=${fmt(f)}',
            );
          }
        }

        expansionHeader = notes.isEmpty
            ? 'Ekspansi Simpul ${selectedEntry.code} (${selectedEntry.label}): tidak ada cabang baru yang dibuka.'
            : 'Ekspansi Simpul ${selectedEntry.code} (f=${fmt(selected.f)} pada Hal. $pageNum): ${notes.take(3).join(' | ')}${notes.length > 3 ? ' (+${notes.length - 3} cabang)' : ''}';
      }
    }

    final totalPages = rawPages.length;
    final finalizedPages = rawPages
        .map(
          (p) => DynamicAStarPage(
            pageNumber: p.pageNumber,
            totalPages: totalPages,
            expandedFromCode: p.expandedFromCode,
            expandedFromLabel: p.expandedFromLabel,
            selectedNodeId: p.selectedNodeId,
            selectedEntry: p.selectedEntry,
            closedNodeIds: p.closedNodeIds,
            openList: p.openList,
            expansionFormula: p.expansionFormula,
            decisionText: p.decisionText,
            activeTreeParents: p.activeTreeParents,
            ignoredEdgeKeys: p.ignoredEdgeKeys,
            isGoalReached: p.isGoalReached,
          ),
        )
        .toList(growable: false);

    final optIds = goalState?.pathIds ?? result?.nodePath ?? const <String>[];
    final optCodes = optIds.map((id) => codeMap[id] ?? '?').toList();

    return DynamicAStarGraph(
      routeKey:
          '$originNodeId->$destinationNodeId#${result?.metrics.weightedCost.toStringAsFixed(2) ?? "0"}',
      originName: originName,
      destinationName: destinationName,
      destinationDistrict: destinationDistrict,
      nodes: graphNodes,
      edges: subEdges,
      pages: finalizedPages,
      optimalPathIds: optIds,
      optimalPathCodes: optCodes,
      optimalDistanceKm: result?.metrics.totalDistanceKm ?? (goalState?.g ?? 0),
      optimalMinutes: result?.metrics.estimatedMinutes ?? 0,
      optimalG: goalState?.g ?? 0,
      optimalH: goalState?.h ?? 0,
      optimalF: goalState?.f ?? 0,
    );
  }
}
