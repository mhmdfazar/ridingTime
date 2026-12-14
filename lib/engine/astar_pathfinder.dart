import 'dart:math' as math;

import 'package:latlong2/latlong.dart';

import '../models/astar_result.dart';
import '../models/road_network.dart';
import 'min_heap.dart';

class _HeapEntry {
  const _HeapEntry({
    required this.nodeId,
    required this.fScore,
    required this.hScore,
    required this.gScore,
  });

  final String nodeId;
  final double fScore;
  final double hScore;
  final double gScore;
}

/// Mesin algoritma pencarian jalur optimal A* (A-Star) untuk graf jaringan jalan
/// geografis nyata Kota Serang & Kabupaten Serang.
///
/// Menggunakan rumus jarak **Haversine (km)** untuk bobot jarak aktual `g(n)`
/// dan fungsi heuristik `h(n)`, sehingga memenuhi sifat admissible & optimal.
class AStarPathfinder {
  const AStarPathfinder();

  /// Menjalankan pencarian jalur optimal A* dari [originNodeId] (Start State)
  /// menuju [destinationNodeId] (Goal State), beserta 1-2 rute alternatif pembanding
  /// untuk analisis & perbandingan rute.
  AStarResult findPath({
    required RoadNetworkMap map,
    required String originNodeId,
    required String destinationNodeId,
    bool computeAlternative = true,
    bool allowJalanTikus = false,
    bool excludeUnsnappedApprox = false,
  }) {
    final primary = _runSinglePass(
      map: map,
      originNodeId: originNodeId,
      destinationNodeId: destinationNodeId,
      allowJalanTikus: allowJalanTikus,
      excludeUnsnappedApprox: excludeUnsnappedApprox,
    );

    if (!primary.found || primary.edgePath.isEmpty) {
      return primary;
    }

    final primaryUsesTikus = primary.edgePath.any(
      (id) => map.edgeById(id)?.isJalanTikus ?? false,
    );
    final primaryUsesOneWay = primary.edgePath.any(
      (id) => map.edgeById(id)?.isOneWay ?? false,
    );

    final primaryTypeLabel = _routeTypeLabel(
      usesJalanTikus: primaryUsesTikus,
      usesOneWay: primaryUsesOneWay,
      isAlternative: false,
    );

    final candidates = <RouteAlternativeCandidate>[
      RouteAlternativeCandidate(
        id: 'cand_primary',
        title: primaryUsesTikus
            ? 'Rute Optimal A* (Jalur Motor / Jalan Tikus)'
            : 'Rute Optimal A* (Terpilih)',
        routeTypeLabel: primaryTypeLabel,
        nodePath: primary.nodePath,
        edgePath: primary.edgePath,
        polylinePoints: primary.polylinePoints,
        totalDistanceKm: primary.metrics.totalDistanceKm,
        estimatedMinutes: primary.metrics.estimatedMinutes,
        fScore: primary.metrics.weightedCost,
        usesJalanTikus: primaryUsesTikus,
        usesOneWay: primaryUsesOneWay,
        isPrimaryOptimal: true,
        comparisonReason: primaryUsesTikus
            ? 'Skor f(n) terendah (${primary.metrics.weightedCost.toStringAsFixed(2)} km) dengan memangkas jalur via Jalan Tikus khusus motor.'
            : 'Skor f(n) terendah (${primary.metrics.weightedCost.toStringAsFixed(2)} km) di atas jaringan jalan utama optimal.',
      ),
    ];

    AStarResult? bestAlt;

    if (computeAlternative) {
      final seenEdgeSignatures = <String>{primary.edgePath.join('|')};

      void maybeAddCandidate(
        AStarResult alt, {
        required String id,
        required String title,
        String? customReason,
      }) {
        if (!alt.found || alt.edgePath.isEmpty) return;
        final sig = alt.edgePath.join('|');
        if (!seenEdgeSignatures.add(sig)) return;

        final altUsesTikus = alt.edgePath.any(
          (eId) => map.edgeById(eId)?.isJalanTikus ?? false,
        );
        final altUsesOneWay = alt.edgePath.any(
          (eId) => map.edgeById(eId)?.isOneWay ?? false,
        );
        final diffKm = alt.metrics.totalDistanceKm - primary.metrics.totalDistanceKm;
        final diffMin = alt.metrics.estimatedMinutes - primary.metrics.estimatedMinutes;
        final diffF = alt.metrics.weightedCost - primary.metrics.weightedCost;

        final String reason;
        if (customReason != null) {
          reason = customReason;
        } else if (diffKm > 0.05) {
          final minText = diffMin >= 0.5
              ? ' (+${diffMin.round()} mnt)'
              : '';
          reason =
              '+${diffKm.toStringAsFixed(2)} km$minText lebih jauh · skor f(n) lebih tinggi (+${diffF.toStringAsFixed(2)} km).';
        } else if (diffF > 0.05) {
          reason =
              'Biaya berbobot f(n) lebih tinggi (+${diffF.toStringAsFixed(2)} km) karena kepadatan/bobot ruas.';
        } else {
          reason =
              'Koridor alternatif yang lebih memutar dibandingkan rute optimal terpilih.';
        }

        candidates.add(
          RouteAlternativeCandidate(
            id: id,
            title: title,
            routeTypeLabel: _routeTypeLabel(
              usesJalanTikus: altUsesTikus,
              usesOneWay: altUsesOneWay,
              isAlternative: true,
            ),
            nodePath: alt.nodePath,
            edgePath: alt.edgePath,
            polylinePoints: alt.polylinePoints,
            totalDistanceKm: alt.metrics.totalDistanceKm,
            estimatedMinutes: alt.metrics.estimatedMinutes,
            fScore: alt.metrics.weightedCost,
            usesJalanTikus: altUsesTikus,
            usesOneWay: altUsesOneWay,
            isPrimaryOptimal: false,
            comparisonReason: reason,
          ),
        );
        bestAlt ??= alt;
      }

      // Alternatif 1: Jika Jalan Tikus aktif & dipakai rute optimal, bandingkan langsung
      // dengan rute Jalan Utama saja (tanpa Jalan Tikus) agar penghematannya terlihat jelas.
      if (allowJalanTikus && primaryUsesTikus) {
        final mainRoadOnly = _runSinglePass(
          map: map,
          originNodeId: originNodeId,
          destinationNodeId: destinationNodeId,
          allowJalanTikus: false,
          excludeUnsnappedApprox: excludeUnsnappedApprox,
        );
        final savedKm =
            mainRoadOnly.metrics.totalDistanceKm - primary.metrics.totalDistanceKm;
        maybeAddCandidate(
          mainRoadOnly,
          id: 'cand_main_only',
          title: 'Rute Jalan Utama (Tanpa Jalan Tikus)',
          customReason: savedKm > 0.05
              ? '+${savedKm.toStringAsFixed(2)} km lebih jauh dibanding pintasan Jalan Tikus motor.'
              : 'Menggunakan jalan raya umum sepenuhnya tanpa masuk gang permukiman.',
        );
      }

      // Alternatif 2: Koridor alternatif dengan penalti pada segmen tengah rute utama.
      if (primary.edgePath.isNotEmpty) {
        final Set<String> penalizedEdges;
        if (primary.edgePath.length == 1) {
          penalizedEdges = {primary.edgePath.first};
        } else {
          final midStart = (primary.edgePath.length * 0.20).floor();
          final midEnd = (primary.edgePath.length * 0.85).ceil().clamp(
            midStart + 1,
            primary.edgePath.length,
          );
          penalizedEdges = primary.edgePath.sublist(midStart, midEnd).toSet();
        }
        final corridorAlt = _runSinglePass(
          map: map,
          originNodeId: originNodeId,
          destinationNodeId: destinationNodeId,
          penalizedEdgeIds: penalizedEdges,
          allowJalanTikus: allowJalanTikus,
          excludeUnsnappedApprox: excludeUnsnappedApprox,
        );
        maybeAddCandidate(
          corridorAlt,
          id: 'cand_alt_corridor',
          title: 'Rute Alternatif Koridor Lain',
        );
      }

      // Alternatif 3 (opsional): Jika baru 1 alternatif dan Jalan Tikus tidak aktif,
      // coba variasi penalti di awal/akhir koridor agar selalu ada pembanding bermakna.
      if (candidates.length < 3 && primary.edgePath.length >= 3) {
        final altPen = <String>{
          primary.edgePath[primary.edgePath.length ~/ 2],
          if (bestAlt != null && bestAlt!.edgePath.length >= 2)
            bestAlt!.edgePath[bestAlt!.edgePath.length ~/ 2],
        };
        final secondAlt = _runSinglePass(
          map: map,
          originNodeId: originNodeId,
          destinationNodeId: destinationNodeId,
          penalizedEdgeIds: altPen,
          allowJalanTikus: allowJalanTikus,
          excludeUnsnappedApprox: excludeUnsnappedApprox,
        );
        maybeAddCandidate(
          secondAlt,
          id: 'cand_alt_secondary',
          title: 'Rute Alternatif Pembanding 2',
        );
      }
    }

    return AStarResult(
      found: primary.found,
      originNodeId: primary.originNodeId,
      destinationNodeId: primary.destinationNodeId,
      nodePath: primary.nodePath,
      edgePath: primary.edgePath,
      polylinePoints: primary.polylinePoints,
      steps: primary.steps,
      metrics: primary.metrics,
      turnInstructions: primary.turnInstructions,
      alternativeNodePath: bestAlt?.nodePath ?? const [],
      alternativeEdgePath: bestAlt?.edgePath ?? const [],
      alternativeEstimatedMinutes: bestAlt?.metrics.estimatedMinutes,
      alternativeDistanceKm: bestAlt?.metrics.totalDistanceKm,
      routeCandidates: List<RouteAlternativeCandidate>.unmodifiable(candidates),
      usesJalanTikus: primaryUsesTikus,
      usesOneWay: primaryUsesOneWay,
    );
  }

  static String _routeTypeLabel({
    required bool usesJalanTikus,
    required bool usesOneWay,
    required bool isAlternative,
  }) {
    if (usesJalanTikus) return 'Jalur Motor / Jalan Tikus';
    return isAlternative ? 'Koridor Alternatif' : 'Jalan Utama';
  }

  AStarResult _runSinglePass({
    required RoadNetworkMap map,
    required String originNodeId,
    required String destinationNodeId,
    Set<String> penalizedEdgeIds = const {},
    bool allowJalanTikus = false,
    bool excludeUnsnappedApprox = false,
  }) {
    final originNode = map.nodeById(originNodeId);
    final goalNode = map.nodeById(destinationNodeId);

    if (originNode == null || goalNode == null) {
      return _emptyResult(originNodeId, destinationNodeId);
    }

    if (originNodeId == destinationNodeId) {
      return AStarResult(
        found: true,
        originNodeId: originNodeId,
        destinationNodeId: destinationNodeId,
        nodePath: [originNodeId],
        edgePath: const [],
        polylinePoints: [originNode.position],
        steps: [
          AStarStep(
            currentNodeId: originNodeId,
            arrivedEdgeId: null,
            newlyOpenedEdgeIds: const [],
            evaluatedCount: 1,
            fScore: 0.0,
            gScore: 0.0,
            hScore: 0.0,
            nodeLabel: originNode.label ?? originNodeId,
          ),
        ],
        metrics: const AStarMetrics(
          totalDistanceKm: 0.0,
          segmentCount: 0,
          evaluatedBranches: 1,
          searchDurationMs: 0.01,
          weightedCost: 0.0,
          estimatedMinutes: 0.0,
          averageSpeedKmh: 0.0,
          networkCoverageRatio: 0.0,
        ),
      );
    }

    final totalNodes = math.max(1, map.nodes.length);
    final gScore = <String, double>{originNodeId: 0.0};
    final hScoreMap = <String, double>{};
    final fScore = <String, double>{};
    final cameFromNode = <String, String>{};
    final cameFromEdge = <String, String>{};
    final closed = <String>{};
    final openActive = <String>{originNodeId};
    final openedEdgesSeen = <String>{};

    final openHeap = MinHeap<_HeapEntry>((a, b) {
      final fCmp = a.fScore.compareTo(b.fScore);
      if (fCmp != 0) return fCmp;
      return a.hScore.compareTo(b.hScore);
    });

    final steps = <AStarStep>[];
    bool found = false;

    final stopwatch = Stopwatch()..start();

    // Heuristik Haversine murni (km garis lurus ke Goal State):
    // Karena edge.distanceKm = panjang geometri jalan (>= Haversine) dan
    // edge.costMultiplier >= 1.0, maka h(n) 100% admissible & consistent.
    final startH = haversineDistanceKm(originNode.position, goalNode.position);
    hScoreMap[originNodeId] = startH;
    fScore[originNodeId] = startH;
    openHeap.push(
      _HeapEntry(
        nodeId: originNodeId,
        fScore: startH,
        hScore: startH,
        gScore: 0.0,
      ),
    );

    List<AStarOpenEntry> buildOpenPreview() {
      final entries = <AStarOpenEntry>[];
      for (final id in openActive) {
        final f = fScore[id];
        final g = gScore[id];
        final h = hScoreMap[id];
        if (f == null || g == null || h == null) continue;
        final n = map.nodeById(id);
        entries.add(
          AStarOpenEntry(
            nodeId: id,
            label: n?.label ?? id,
            gScore: g,
            hScore: h,
            fScore: f,
          ),
        );
      }
      entries.sort((a, b) => a.fScore.compareTo(b.fScore));
      return entries.take(5).toList(growable: false);
    }

    while (openHeap.isNotEmpty) {
      final current = openHeap.pop();
      final currentId = current.nodeId;

      if (closed.contains(currentId)) continue;
      openActive.remove(currentId);
      closed.add(currentId);

      final currentNodeObj = map.nodeById(currentId);
      final arrivedEdgeObj = cameFromEdge[currentId] != null
          ? map.edgeById(cameFromEdge[currentId]!)
          : null;

      if (currentId == destinationNodeId) {
        steps.add(
          AStarStep(
            currentNodeId: currentId,
            arrivedEdgeId: cameFromEdge[currentId],
            newlyOpenedEdgeIds: const [],
            evaluatedCount: closed.length,
            fScore: current.fScore,
            gScore: current.gScore,
            hScore: current.hScore,
            nodeLabel: currentNodeObj?.label ?? currentId,
            roadName: arrivedEdgeObj?.roadName,
            openListPreview: buildOpenPreview(),
          ),
        );
        found = true;
        break;
      }

      final newlyOpened = <String>[];
      final edges = map.edgesFrom(currentId);

      for (final edge in edges) {
        if (excludeUnsnappedApprox && !edge.isOsrmSnapped) {
          continue;
        }
        if (!edge.canTraverseFrom(currentId, allowJalanTikus: allowJalanTikus)) {
          continue;
        }
        final neighborId = map.otherNodeId(edge, currentId);
        if (closed.contains(neighborId)) continue;

        final neighborNode = map.nodeById(neighborId);
        if (neighborNode == null) continue;
        // Pangkas simpul buntu cabang (branch-leaf) yang bukan Goal State agar A*
        // hanya mengevaluasi cabang koridor nyata (tidak membuang cek ke gerbang tol/RSUD/sekolah lain).
        if (neighborNode.isBranchLeaf && neighborId != destinationNodeId) {
          continue;
        }

        // Catat setiap ruas yang diperiksa ("Dicek") agar visualisasi pencarian
        // selalu mengikuti geometri jalan raya nyata.
        if (openedEdgesSeen.add(edge.id)) {
          newlyOpened.add(edge.id);
        }

        final penalty = penalizedEdgeIds.contains(edge.id) ? 3.5 : 1.0;
        // g(n) menggunakan panjang geometri jalan raya nyata (edge.distanceKm) x bobot lalu lintas.
        final edgeWeightKm = edge.distanceKm * edge.costMultiplier * penalty;
        final tentativeG = (gScore[currentId] ?? double.infinity) + edgeWeightKm;

        if (tentativeG + 1e-9 < (gScore[neighborId] ?? double.infinity)) {
          cameFromNode[neighborId] = currentId;
          cameFromEdge[neighborId] = edge.id;
          gScore[neighborId] = tentativeG;

          final h = haversineDistanceKm(neighborNode.position, goalNode.position);
          final f = tentativeG + h;
          hScoreMap[neighborId] = h;
          fScore[neighborId] = f;
          openActive.add(neighborId);

          openHeap.push(
            _HeapEntry(
              nodeId: neighborId,
              fScore: f,
              hScore: h,
              gScore: tentativeG,
            ),
          );
        }
      }

      steps.add(
        AStarStep(
          currentNodeId: currentId,
          arrivedEdgeId: cameFromEdge[currentId],
          newlyOpenedEdgeIds: newlyOpened,
          evaluatedCount: closed.length,
          fScore: current.fScore,
          gScore: current.gScore,
          hScore: current.hScore,
          nodeLabel: currentNodeObj?.label ?? currentId,
          roadName: arrivedEdgeObj?.roadName,
          openListPreview: buildOpenPreview(),
        ),
      );
    }

    stopwatch.stop();
    final elapsedMs = math.max(0.01, stopwatch.elapsedMicroseconds / 1000.0);

    if (!found) {
      return AStarResult(
        found: false,
        originNodeId: originNodeId,
        destinationNodeId: destinationNodeId,
        nodePath: const [],
        edgePath: const [],
        polylinePoints: const [],
        steps: steps,
        metrics: AStarMetrics(
          totalDistanceKm: 0.0,
          segmentCount: 0,
          evaluatedBranches: closed.length,
          searchDurationMs: elapsedMs,
          weightedCost: 0.0,
          estimatedMinutes: 0.0,
          averageSpeedKmh: 0.0,
          networkCoverageRatio: (closed.length / totalNodes).clamp(0.0, 1.0),
        ),
      );
    }

    // Rekonstruksi jalur optimal murni dengan merunut cameFrom mundur dari Goal -> Start
    // lalu membalik urutannya (tidak pernah menyertakan simpul eksplorasi non-optimal).
    final nodePath = <String>[];
    final edgePath = <String>[];
    final visitedTrace = <String>{};
    String? traceNode = destinationNodeId;

    while (traceNode != null && visitedTrace.add(traceNode)) {
      nodePath.add(traceNode);
      if (traceNode == originNodeId) break;
      final viaEdge = cameFromEdge[traceNode];
      if (viaEdge != null) {
        edgePath.add(viaEdge);
      }
      traceNode = cameFromNode[traceNode];
    }

    final orderedNodes = nodePath.reversed.toList(growable: false);
    final orderedEdges = edgePath.reversed.toList(growable: false);

    // Susun polyline rute optimal secara persis dengan menggabungkan edge.geometry
    // dari tiap edge pada orderedEdges tanpa duplikasi titik persimpangan.
    final polylinePoints = <LatLng>[];
    double totalDistanceKm = 0.0;
    double weightedCost = 0.0;
    double totalHours = 0.0;
    final edgeKmList = <double>[];

    for (int i = 0; i < orderedEdges.length; i++) {
      final fromId = orderedNodes[i];
      final edge = map.edgeById(orderedEdges[i])!;
      final reversed = edge.fromNodeId != fromId;
      final geom = edge.geometryForDirection(reversed: reversed);

      for (final pt in geom) {
        if (polylinePoints.isEmpty) {
          polylinePoints.add(pt);
        } else {
          final prev = polylinePoints.last;
          if ((prev.latitude - pt.latitude).abs() > 1e-7 ||
              (prev.longitude - pt.longitude).abs() > 1e-7) {
            polylinePoints.add(pt);
          }
        }
      }

      totalDistanceKm += edge.distanceKm;
      weightedCost += edge.distanceKm * edge.costMultiplier;
      edgeKmList.add(edge.distanceKm);
      final speed = math.max(12.0, edge.estimatedSpeedKmh);
      totalHours += edge.distanceKm / speed;
    }

    if (polylinePoints.isEmpty) {
      polylinePoints.add(originNode.position);
    }

    final estimatedMinutes = totalHours * 60.0;
    final avgSpeedKmh = totalHours > 0 ? totalDistanceKm / totalHours : 0.0;

    final turns = _buildTurnInstructions(
      map: map,
      orderedNodes: orderedNodes,
      orderedEdges: orderedEdges,
      edgeKmList: edgeKmList,
      totalKm: totalDistanceKm,
    );

    return AStarResult(
      found: true,
      originNodeId: originNodeId,
      destinationNodeId: destinationNodeId,
      nodePath: orderedNodes,
      edgePath: orderedEdges,
      polylinePoints: List<LatLng>.unmodifiable(polylinePoints),
      steps: steps,
      metrics: AStarMetrics(
        totalDistanceKm: totalDistanceKm,
        segmentCount: orderedEdges.length,
        evaluatedBranches: closed.length,
        searchDurationMs: elapsedMs,
        weightedCost: weightedCost,
        estimatedMinutes: estimatedMinutes,
        averageSpeedKmh: avgSpeedKmh,
        networkCoverageRatio: (closed.length / totalNodes).clamp(0.0, 1.0),
      ),
      turnInstructions: turns,
    );
  }

  List<TurnInstruction> _buildTurnInstructions({
    required RoadNetworkMap map,
    required List<String> orderedNodes,
    required List<String> orderedEdges,
    required List<double> edgeKmList,
    required double totalKm,
  }) {
    if (orderedEdges.isEmpty || totalKm <= 0) return const [];

    final instructions = <TurnInstruction>[];
    double cumulativeKm = 0.0;

    for (int i = 0; i < orderedEdges.length; i++) {
      final edge = map.edgeById(orderedEdges[i])!;
      final segKm = edgeKmList[i];
      final startProg = (cumulativeKm / totalKm).clamp(0.0, 1.0);
      cumulativeKm += segKm;
      final endProg = (cumulativeKm / totalKm).clamp(0.0, 1.0);

      final TurnDirection dir;
      final String title;
      final tags = <String>[
        if (edge.isJalanTikus) 'Jalan Tikus Motor',
        if (edge.isOneWay) '1 arah',
      ];
      final oneWaySuffix = tags.isEmpty ? '' : ' (${tags.join(' · ')})';

      if (i == orderedEdges.length - 1) {
        dir = TurnDirection.arrive;
        title = 'Tiba di Goal State melalui ${edge.roadName}$oneWaySuffix';
      } else if (i == 0) {
        dir = TurnDirection.straight;
        title = 'Melaju ke ${edge.roadName}$oneWaySuffix';
      } else {
        final prevA = map.nodeById(orderedNodes[i - 1])!.position;
        final curr = map.nodeById(orderedNodes[i])!.position;
        final nextB = map.nodeById(orderedNodes[i + 1])!.position;
        final b1 = bearingDegrees(prevA, curr);
        final b2 = bearingDegrees(curr, nextB);
        final deltaDeg = ((b2 - b1 + 540.0) % 360.0) - 180.0;

        if (deltaDeg.abs() >= 130) {
          dir = deltaDeg >= 0 ? TurnDirection.right : TurnDirection.left;
          title = 'Putar balik di ${edge.roadName}$oneWaySuffix';
        } else if (deltaDeg.abs() < 22) {
          dir = TurnDirection.straight;
          title = 'Lurus terus di ${edge.roadName}$oneWaySuffix';
        } else if (deltaDeg >= 22 && deltaDeg < 58) {
          dir = TurnDirection.slightRight;
          title = 'Serong kanan menuju ${edge.roadName}$oneWaySuffix';
        } else if (deltaDeg >= 58) {
          dir = TurnDirection.right;
          title = 'Belok kanan ke ${edge.roadName}$oneWaySuffix';
        } else if (deltaDeg <= -22 && deltaDeg > -58) {
          dir = TurnDirection.slightLeft;
          title = 'Serong kiri menuju ${edge.roadName}$oneWaySuffix';
        } else {
          dir = TurnDirection.left;
          title = 'Belok kiri ke ${edge.roadName}$oneWaySuffix';
        }
      }

      instructions.add(
        TurnInstruction(
          direction: dir,
          instructionTitle: title,
          streetName: edge.roadName,
          segmentDistanceKm: segKm,
          startProgress: startProg,
          endProgress: endProg,
        ),
      );
    }

    return instructions;
  }

  AStarResult _emptyResult(String originId, String destId) {
    return AStarResult(
      found: false,
      originNodeId: originId,
      destinationNodeId: destId,
      nodePath: const [],
      edgePath: const [],
      polylinePoints: const [],
      steps: const [],
      metrics: const AStarMetrics(
        totalDistanceKm: 0.0,
        segmentCount: 0,
        evaluatedBranches: 0,
        searchDurationMs: 0.0,
        weightedCost: 0.0,
        estimatedMinutes: 0.0,
        averageSpeedKmh: 0.0,
        networkCoverageRatio: 0.0,
      ),
    );
  }
}
