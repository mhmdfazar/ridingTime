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
  /// menuju [destinationNodeId] (Goal State), beserta rute alternatif pembanding.
  AStarResult findPath({
    required RoadNetworkMap map,
    required String originNodeId,
    required String destinationNodeId,
    bool computeAlternative = true,
  }) {
    final primary = _runSinglePass(
      map: map,
      originNodeId: originNodeId,
      destinationNodeId: destinationNodeId,
    );

    if (!computeAlternative || !primary.found || primary.edgePath.length < 3) {
      return primary;
    }

    // Hitung rute alternatif pembanding dengan memberi penalti pada segmen tengah rute utama.
    final midStart = (primary.edgePath.length * 0.25).floor();
    final midEnd = (primary.edgePath.length * 0.85).ceil().clamp(
      midStart + 1,
      primary.edgePath.length,
    );
    final penalizedEdges = primary.edgePath.sublist(midStart, midEnd).toSet();

    final alt = _runSinglePass(
      map: map,
      originNodeId: originNodeId,
      destinationNodeId: destinationNodeId,
      penalizedEdgeIds: penalizedEdges,
    );

    final isDistinctAlt =
        alt.found &&
        alt.edgePath.isNotEmpty &&
        !_listEquals(alt.edgePath, primary.edgePath);

    if (!isDistinctAlt) return primary;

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
      alternativeNodePath: alt.nodePath,
      alternativeEdgePath: alt.edgePath,
      alternativeEstimatedMinutes: alt.metrics.estimatedMinutes,
      alternativeDistanceKm: alt.metrics.totalDistanceKm,
    );
  }

  AStarResult _runSinglePass({
    required RoadNetworkMap map,
    required String originNodeId,
    required String destinationNodeId,
    Set<String> penalizedEdgeIds = const {},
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

    // Pengali minimum agar heuristik Haversine h(n) selalu admissible (tidak overestimate).
    double minMultiplier = double.infinity;
    for (final edge in map.edges) {
      if (edge.isTraversable && edge.costMultiplier < minMultiplier) {
        minMultiplier = edge.costMultiplier;
      }
    }
    if (!minMultiplier.isFinite) minMultiplier = 1.0;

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

    final startH =
        haversineDistanceKm(originNode.position, goalNode.position) *
        minMultiplier;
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
        if (!edge.isTraversable) continue;
        final neighborId = map.otherNodeId(edge, currentId);
        if (closed.contains(neighborId)) continue;

        final neighborNode = map.nodeById(neighborId);
        if (neighborNode == null) continue;

        final penalty = penalizedEdgeIds.contains(edge.id) ? 3.5 : 1.0;
        final edgeWeightKm = edge.distanceKm * edge.costMultiplier * penalty;
        final tentativeG = (gScore[currentId] ?? double.infinity) + edgeWeightKm;

        if (tentativeG < (gScore[neighborId] ?? double.infinity)) {
          cameFromNode[neighborId] = currentId;
          cameFromEdge[neighborId] = edge.id;
          gScore[neighborId] = tentativeG;

          final h =
              haversineDistanceKm(neighborNode.position, goalNode.position) *
              minMultiplier;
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

          if (openedEdgesSeen.add(edge.id)) {
            newlyOpened.add(edge.id);
          }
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

    final nodePath = <String>[];
    final edgePath = <String>[];
    String? traceNode = destinationNodeId;

    while (traceNode != null) {
      nodePath.add(traceNode);
      final viaEdge = cameFromEdge[traceNode];
      if (viaEdge != null) {
        edgePath.add(viaEdge);
      }
      traceNode = cameFromNode[traceNode];
    }

    final orderedNodes = nodePath.reversed.toList(growable: false);
    final orderedEdges = edgePath.reversed.toList(growable: false);

    final rawRoutePoints = <LatLng>[originNode.position];
    double totalDistanceKm = 0.0;
    double weightedCost = 0.0;
    double totalHours = 0.0;
    final edgeKmList = <double>[];

    for (int i = 0; i < orderedEdges.length; i++) {
      final fromId = orderedNodes[i];
      final toId = orderedNodes[i + 1];
      final edge = map.edgeById(orderedEdges[i])!;
      final edgeFrom = map.nodeById(edge.fromNodeId)!;
      final edgeTo = map.nodeById(edge.toNodeId)!;
      final reversed = edge.fromNodeId != fromId;

      final geom = edge.geometryPoints(
        edgeFrom.position,
        edgeTo.position,
        reversed: reversed,
      );
      if (geom.length > 1) {
        rawRoutePoints.addAll(geom.skip(1));
      } else {
        final target = map.nodeById(toId);
        if (target != null) rawRoutePoints.add(target.position);
      }

      totalDistanceKm += edge.distanceKm;
      weightedCost += edge.distanceKm * edge.costMultiplier;
      edgeKmList.add(edge.distanceKm);
      final speed = math.max(12.0, edge.estimatedSpeedKmh);
      totalHours += edge.distanceKm / speed;
    }

    // Haluskan kurva jalur dengan Centripetal Catmull-Rom Spline agar tidak patah/tajam
    // (sekaligus menjadi fallback mulus jika OSRM sedang offline).
    final polylinePoints = smoothCatmullRomPolyline(
      rawRoutePoints,
      samplesPerSegment: 6,
    );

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
      polylinePoints: polylinePoints,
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

      if (i == orderedEdges.length - 1) {
        dir = TurnDirection.arrive;
        title = 'Tiba di Goal State melalui ${edge.roadName}';
      } else if (i == 0) {
        dir = TurnDirection.straight;
        title = 'Melaju ke ${edge.roadName}';
      } else {
        final prevA = map.nodeById(orderedNodes[i - 1])!.position;
        final curr = map.nodeById(orderedNodes[i])!.position;
        final nextB = map.nodeById(orderedNodes[i + 1])!.position;
        final b1 = bearingDegrees(prevA, curr);
        final b2 = bearingDegrees(curr, nextB);
        final deltaDeg = ((b2 - b1 + 540.0) % 360.0) - 180.0;

        if (deltaDeg.abs() < 22) {
          dir = TurnDirection.straight;
          title = 'Lurus terus di ${edge.roadName}';
        } else if (deltaDeg >= 22 && deltaDeg < 58) {
          dir = TurnDirection.slightRight;
          title = 'Serong kanan menuju ${edge.roadName}';
        } else if (deltaDeg >= 58) {
          dir = TurnDirection.right;
          title = 'Belok kanan ke ${edge.roadName}';
        } else if (deltaDeg <= -22 && deltaDeg > -58) {
          dir = TurnDirection.slightLeft;
          title = 'Serong kiri menuju ${edge.roadName}';
        } else {
          dir = TurnDirection.left;
          title = 'Belok kiri ke ${edge.roadName}';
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

  bool _listEquals(List<String> a, List<String> b) {
    if (a.length != b.length) return false;
    for (int i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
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
