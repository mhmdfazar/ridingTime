import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:latlong2/latlong.dart';

import '../models/road_network.dart';

/// Simpul geografis pada Graf Referensi Algoritma A* Kota & Kabupaten Serang
/// (Start State: Alun-Alun Kota Serang -> Goal State: Pantai Anyer).
@immutable
class PdfGraphNode {
  const PdfGraphNode({
    required this.id,
    required this.name,
    required this.coordinate,
    required this.normalizedPos,
  });

  final String id;
  final String name;
  final LatLng coordinate;

  /// Koordinat ternormalisasi (0..1) untuk tampilan visual graf skematik.
  final Offset normalizedPos;
}

/// Ruas berbobot jarak Haversine (km) pada Graf Referensi A* Serang.
@immutable
class PdfGraphEdge {
  const PdfGraphEdge({
    required this.from,
    required this.to,
    required this.roadName,
    this.bendOffset,
  });

  final String from;
  final String to;
  final String roadName;
  final Offset? bendOffset;
}

/// Satu entri kandidat aktif pada Tabel Evaluasi Open List A* (Haversine km).
@immutable
class PdfOpenEntry {
  const PdfOpenEntry({
    required this.nodeId,
    required this.nodeName,
    required this.g,
    required this.h,
    required this.f,
    required this.path,
  });

  final String nodeId;
  final String nodeName;
  final double g;
  final double h;
  final double f;
  final List<String> path;

  String get displayLabel => nodeId;
}

/// Satu langkah penyelesaian algoritma A* berbasis Haversine (km).
@immutable
class PdfAStarStep {
  const PdfAStarStep({
    required this.stepNumber,
    required this.totalSteps,
    required this.expandedFromNodeId,
    required this.selectedNodeId,
    required this.selectedEntry,
    required this.closedNodes,
    required this.openList,
    required this.expansionFormula,
    required this.decisionText,
    required this.activeTreeParents,
    required this.ignoredEdges,
    required this.isGoalReached,
  });

  final int stepNumber;
  final int totalSteps;
  final String expandedFromNodeId;
  final String selectedNodeId;
  final PdfOpenEntry selectedEntry;
  final Set<String> closedNodes;
  final List<PdfOpenEntry> openList;
  final String expansionFormula;
  final String decisionText;
  final Map<String, String> activeTreeParents;
  final Set<String> ignoredEdges;
  final bool isGoalReached;
}

/// Hasil lengkap penyelesaian algoritma A* referensi wilayah Kota & Kab. Serang.
@immutable
class PdfAStarSolution {
  const PdfAStarSolution({
    required this.nodes,
    required this.edges,
    required this.steps,
    required this.optimalPath,
    required this.optimalG,
    required this.optimalH,
    required this.optimalF,
  });

  final List<PdfGraphNode> nodes;
  final List<PdfGraphEdge> edges;
  final List<PdfAStarStep> steps;
  final List<String> optimalPath;
  final double optimalG;
  final double optimalH;
  final double optimalF;
}

/// Mesin penyelesaian algoritma A* referensi berbasis rumus jarak **Haversine (km)**
/// antar koordinat geografis nyata di wilayah Kota Serang & Kabupaten Serang:
/// Start State **S (Alun-Alun Kota Serang)** menuju Goal State **G (Pantai Anyer)**.
class PdfAStarSolver {
  const PdfAStarSolver();

  static const String startNodeId = 'S';
  static const String goalNodeId = 'G';

  static const List<PdfGraphNode> graphNodes = [
    PdfGraphNode(
      id: 'S',
      name: 'Alun-Alun Kota Serang',
      coordinate: LatLng(-6.1174, 106.1537),
      normalizedPos: Offset(0.84, 0.50),
    ),
    PdfGraphNode(
      id: 'A',
      name: 'Simpang Kepandean',
      coordinate: LatLng(-6.1152, 106.1415),
      normalizedPos: Offset(0.75, 0.50),
    ),
    PdfGraphNode(
      id: 'B',
      name: 'UNSERA Drangong',
      coordinate: LatLng(-6.1105, 106.1268),
      normalizedPos: Offset(0.68, 0.44),
    ),
    PdfGraphNode(
      id: 'C',
      name: 'Taktakan',
      coordinate: LatLng(-6.1072, 106.1155),
      normalizedPos: Offset(0.60, 0.48),
    ),
    PdfGraphNode(
      id: 'D',
      name: 'Simpang Serdang',
      coordinate: LatLng(-6.0795, 106.1188),
      normalizedPos: Offset(0.64, 0.34),
    ),
    PdfGraphNode(
      id: 'E',
      name: 'Kramatwatu',
      coordinate: LatLng(-6.0490, 106.1158),
      normalizedPos: Offset(0.60, 0.20),
    ),
    PdfGraphNode(
      id: 'F',
      name: 'Waringinkurung',
      coordinate: LatLng(-6.0680, 106.0695),
      normalizedPos: Offset(0.46, 0.34),
    ),
    PdfGraphNode(
      id: 'H',
      name: 'Bojonegara',
      coordinate: LatLng(-5.9682, 106.0959),
      normalizedPos: Offset(0.50, 0.08),
    ),
    PdfGraphNode(
      id: 'I',
      name: 'Mancak',
      coordinate: LatLng(-6.0825, 106.0065),
      normalizedPos: Offset(0.32, 0.42),
    ),
    PdfGraphNode(
      id: 'J',
      name: 'Simpang JLS Anyer',
      coordinate: LatLng(-6.0265, 106.0185),
      normalizedPos: Offset(0.34, 0.18),
    ),
    PdfGraphNode(
      id: 'K',
      name: 'Gunungsari',
      coordinate: LatLng(-6.1420, 106.0655),
      normalizedPos: Offset(0.46, 0.62),
    ),
    PdfGraphNode(
      id: 'L',
      name: 'Padarincang',
      coordinate: LatLng(-6.2120, 106.0080),
      normalizedPos: Offset(0.34, 0.84),
    ),
    PdfGraphNode(
      id: 'M',
      name: 'Cinangka',
      coordinate: LatLng(-6.1785, 105.8940),
      normalizedPos: Offset(0.12, 0.72),
    ),
    PdfGraphNode(
      id: 'G',
      name: 'Pantai Anyer',
      coordinate: LatLng(-6.0650, 105.9180),
      normalizedPos: Offset(0.14, 0.36),
    ),
  ];

  static const List<PdfGraphEdge> graphEdges = [
    PdfGraphEdge(from: 'S', to: 'A', roadName: 'Jl. Jenderal Ahmad Yani'),
    PdfGraphEdge(from: 'A', to: 'B', roadName: 'Jl. Raya Serang - Cilegon'),
    PdfGraphEdge(from: 'B', to: 'C', roadName: 'Jl. Raya Taktakan'),
    PdfGraphEdge(from: 'B', to: 'D', roadName: 'Jl. Raya Serang - Cilegon'),
    PdfGraphEdge(from: 'C', to: 'D', roadName: 'Jl. Raya Taktakan - Serdang'),
    PdfGraphEdge(from: 'C', to: 'F', roadName: 'Jl. Raya Taktakan - Waringinkurung'),
    PdfGraphEdge(from: 'C', to: 'K', roadName: 'Jl. Raya Taktakan - Gunungsari'),
    PdfGraphEdge(from: 'D', to: 'E', roadName: 'Jl. Raya Kramatwatu'),
    PdfGraphEdge(from: 'D', to: 'F', roadName: 'Jl. Raya Serdang - Waringinkurung'),
    PdfGraphEdge(from: 'E', to: 'H', roadName: 'Jl. Raya Bojonegara'),
    PdfGraphEdge(from: 'E', to: 'J', roadName: 'Jl. Lingkar Selatan'),
    PdfGraphEdge(from: 'H', to: 'J', roadName: 'Jl. Bojonegara - Lingkar'),
    PdfGraphEdge(from: 'F', to: 'I', roadName: 'Jl. Raya Waringinkurung - Mancak'),
    PdfGraphEdge(from: 'K', to: 'I', roadName: 'Jl. Gunungsari - Mancak'),
    PdfGraphEdge(from: 'K', to: 'L', roadName: 'Jl. Palka Padarincang'),
    PdfGraphEdge(from: 'J', to: 'G', roadName: 'Jl. Raya Anyer Utara'),
    PdfGraphEdge(from: 'I', to: 'G', roadName: 'Jl. Raya Mancak - Anyer'),
    PdfGraphEdge(from: 'L', to: 'M', roadName: 'Jl. Raya Cinangka'),
    PdfGraphEdge(from: 'M', to: 'G', roadName: 'Jl. Raya Karang Bolong - Anyer'),
  ];

  static String formatScore(double value) => value.toStringAsFixed(2);

  PdfAStarSolution solve() {
    final nodeMap = {for (final n in graphNodes) n.id: n};
    final adj = <String, List<PdfGraphEdge>>{};
    for (final edge in graphEdges) {
      adj.putIfAbsent(edge.from, () => <PdfGraphEdge>[]).add(edge);
    }

    final goalCoord = nodeMap[goalNodeId]!.coordinate;
    double heuristicKm(String nodeId) {
      final node = nodeMap[nodeId]!;
      return haversineDistanceKm(node.coordinate, goalCoord);
    }

    double edgeKm(PdfGraphEdge edge) {
      final a = nodeMap[edge.from]!.coordinate;
      final b = nodeMap[edge.to]!.coordinate;
      return haversineDistanceKm(a, b);
    }

    final closed = <String>{startNodeId};
    final closedBestF = <String, double>{
      startNodeId: heuristicKm(startNodeId),
    };
    final openMap = <String, PdfOpenEntry>{};
    final activeParents = <String, String>{};
    final ignoredEdges = <String>{};
    final rawSteps = <PdfAStarStep>[];

    final initNotes = <String>[];
    for (final edge in adj[startNodeId] ?? const <PdfGraphEdge>[]) {
      final g = edgeKm(edge);
      final h = heuristicKm(edge.to);
      final f = g + h;
      final nextNode = nodeMap[edge.to]!;
      openMap[edge.to] = PdfOpenEntry(
        nodeId: edge.to,
        nodeName: nextNode.name,
        g: g,
        h: h,
        f: f,
        path: [startNodeId, edge.to],
      );
      activeParents[edge.to] = startNodeId;
      initNotes.add(
        '${edge.to} (${nextNode.name}): g=${formatScore(g)} km, h=${formatScore(h)} km, f=${formatScore(f)} km',
      );
    }

    String expansionHeader =
        'Ekspansi Awal Start State S (${nodeMap[startNodeId]!.name}): ${initNotes.join(' | ')}';
    String expandedFrom = startNodeId;

    int stepNum = 0;
    PdfOpenEntry? goalEntry;

    while (openMap.isNotEmpty) {
      stepNum++;
      final sortedList = openMap.values.toList()
        ..sort((a, b) {
          final cmp = a.f.compareTo(b.f);
          if (cmp != 0) return cmp;
          return a.nodeId.compareTo(b.nodeId);
        });

      final selected = sortedList.first;
      final isGoal = selected.nodeId == goalNodeId;
      final pathJoined = selected.path.join(' → ');
      final decisionText = isGoal
          ? 'Goal State G (${selected.nodeName}) tercapai optimal dengan f(G) = ${formatScore(selected.f)} km (jalur: $pathJoined).'
          : 'Pilih simpul ${selected.nodeId} (${selected.nodeName}) karena f(${selected.nodeId}) = ${formatScore(selected.f)} km terkecil pada Open List (jalur: $pathJoined).';

      rawSteps.add(
        PdfAStarStep(
          stepNumber: stepNum,
          totalSteps: 0,
          expandedFromNodeId: expandedFrom,
          selectedNodeId: selected.nodeId,
          selectedEntry: selected,
          closedNodes: Set<String>.unmodifiable(closed),
          openList: List<PdfOpenEntry>.unmodifiable(sortedList),
          expansionFormula: expansionHeader,
          decisionText: decisionText,
          activeTreeParents: Map<String, String>.unmodifiable(activeParents),
          ignoredEdges: Set<String>.unmodifiable(ignoredEdges),
          isGoalReached: isGoal,
        ),
      );

      if (isGoal) {
        goalEntry = selected;
        break;
      }

      openMap.remove(selected.nodeId);
      closed.add(selected.nodeId);
      closedBestF[selected.nodeId] = selected.f;
      expandedFrom = selected.nodeId;

      final stepNotes = <String>[];
      for (final edge in adj[selected.nodeId] ?? const <PdfGraphEdge>[]) {
        final nextId = edge.to;
        final nextNode = nodeMap[nextId]!;
        final wKm = edgeKm(edge);
        final g = selected.g + wKm;
        final h = heuristicKm(nextId);
        final f = g + h;

        if (closed.contains(nextId)) {
          final closedF = closedBestF[nextId] ?? 0.0;
          ignoredEdges.add('${selected.nodeId}->$nextId');
          stepNotes.add(
            '${selected.nodeId}→$nextId: f=${formatScore(f)} km (diabaikan, $nextId sudah Closed f=${formatScore(closedF)} km)',
          );
          continue;
        }

        final existing = openMap[nextId];
        if (existing != null) {
          if (f < existing.f - 1e-6) {
            final prevParent = activeParents[nextId];
            if (prevParent != null) {
              ignoredEdges.add('$prevParent->$nextId');
            }
            openMap[nextId] = PdfOpenEntry(
              nodeId: nextId,
              nodeName: nextNode.name,
              g: g,
              h: h,
              f: f,
              path: [...selected.path, nextId],
            );
            activeParents[nextId] = selected.nodeId;
            stepNotes.add(
              '$nextId (${nextNode.name}, diperbarui): g=${formatScore(g)}, h=${formatScore(h)}, f=${formatScore(f)} km',
            );
          } else {
            ignoredEdges.add('${selected.nodeId}->$nextId');
            stepNotes.add(
              '${selected.nodeId}→$nextId: f=${formatScore(f)} km (diabaikan, f aktif=${formatScore(existing.f)} km)',
            );
          }
        } else {
          openMap[nextId] = PdfOpenEntry(
            nodeId: nextId,
            nodeName: nextNode.name,
            g: g,
            h: h,
            f: f,
            path: [...selected.path, nextId],
          );
          activeParents[nextId] = selected.nodeId;
          stepNotes.add(
            '$nextId (${nextNode.name}): g=${formatScore(selected.g)}+${formatScore(wKm)}=${formatScore(g)}, h=${formatScore(h)}, f=${formatScore(f)} km',
          );
        }
      }

      expansionHeader =
          'Ekspansi Simpul ${selected.nodeId} (${selected.nodeName}, f=${formatScore(selected.f)} km): ${stepNotes.join(' | ')}';
    }

    final totalSteps = rawSteps.length;
    final finalizedSteps = rawSteps
        .map(
          (s) => PdfAStarStep(
            stepNumber: s.stepNumber,
            totalSteps: totalSteps,
            expandedFromNodeId: s.expandedFromNodeId,
            selectedNodeId: s.selectedNodeId,
            selectedEntry: s.selectedEntry,
            closedNodes: s.closedNodes,
            openList: s.openList,
            expansionFormula: s.expansionFormula,
            decisionText: s.decisionText,
            activeTreeParents: s.activeTreeParents,
            ignoredEdges: s.ignoredEdges,
            isGoalReached: s.isGoalReached,
          ),
        )
        .toList(growable: false);

    return PdfAStarSolution(
      nodes: graphNodes,
      edges: graphEdges,
      steps: finalizedSteps,
      optimalPath: goalEntry?.path ?? const ['S', 'A', 'B', 'C', 'F', 'I', 'G'],
      optimalG: goalEntry?.g ?? 0.0,
      optimalH: goalEntry?.h ?? 0.0,
      optimalF: goalEntry?.f ?? 0.0,
    );
  }
}
