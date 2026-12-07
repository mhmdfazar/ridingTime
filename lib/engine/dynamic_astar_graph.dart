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

/// Ruas pada graf A* dinamis dengan jarak Haversine (km), estimasi waktu, dan status lalu lintas nyata.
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
  });

  final String id;
  final String fromId;
  final String toId;
  final String roadName;
  final double distanceKm;
  final double weightedCostKm;
  final double estimatedMinutes;
  final RoadTraffic traffic;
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

    // 1. Pilih subgraf koridor utama & cabang pembanding (12-22 simpul lega).
    final involvedNodeIds = <String>{originNodeId, destinationNodeId};
    if (result != null && result.found) {
      involvedNodeIds.addAll(result.nodePath);
    }

    final int targetNodeBudget = result != null && result.found
        ? math.max(result.nodePath.length + 5, 12).clamp(12, 22)
        : 12;

    if (result != null && result.hasAlternative) {
      for (final altId in result.alternativeNodePath) {
        if (involvedNodeIds.length >= targetNodeBudget) break;
        involvedNodeIds.add(altId);
      }
    }

    if (result != null && involvedNodeIds.length < targetNodeBudget) {
      final candidates = result.steps
          .where((s) => !involvedNodeIds.contains(s.currentNodeId))
          .toList()
        ..sort((a, b) => a.fScore.compareTo(b.fScore));

      for (final step in candidates) {
        if (involvedNodeIds.length >= targetNodeBudget) break;
        final id = step.currentNodeId;
        final connectsToCore = map.edgesFrom(id).any(
          (e) =>
              e.isTraversable &&
              involvedNodeIds.contains(map.otherNodeId(e, id)),
        );
        if (connectsToCore) {
          involvedNodeIds.add(id);
        }
      }
    }

    final subEdges = <DynamicGraphEdge>[];
    final seenEdges = <String>{};
    final optimalEdgeIds = result != null && result.found
        ? result.edgePath.toSet()
        : const <String>{};
    for (final edge in map.edges) {
      final isOptEdge = optimalEdgeIds.contains(edge.id);
      if (!edge.isTraversable && !isOptEdge) continue;
      if (involvedNodeIds.contains(edge.fromNodeId) &&
          involvedNodeIds.contains(edge.toNodeId) &&
          seenEdges.add(edge.id)) {
        final distKm = edge.distanceKm;
        final effectiveMult = edge.isTraversable ? edge.costMultiplier : 1.0;
        final weightedKm = distKm * effectiveMult;
        final speed = math.max(12.0, edge.estimatedSpeedKmh);
        final mins = (distKm / speed) * 60.0;
        subEdges.add(
          DynamicGraphEdge(
            id: edge.id,
            fromId: edge.fromNodeId,
            toId: edge.toNodeId,
            roadName: edge.roadName,
            distanceKm: distKm,
            weightedCostKm: weightedKm,
            estimatedMinutes: mins,
            traffic: edge.traffic,
          ),
        );
      }
    }

    // 2. Proyeksikan koordinat geografis LatLng (bujur->X, lintang utara->Y atas) ke (0..1)
    //    lalu jalankan relaksasi jarak lega agar simpul tidak pernah bertumpuk.
    final involvedNodes = involvedNodeIds
        .map(map.nodeById)
        .whereType<RoadNode>()
        .toList(growable: false);

    double minLng = double.infinity;
    double maxLng = -double.infinity;
    double minLat = double.infinity;
    double maxLat = -double.infinity;
    for (final n in involvedNodes) {
      if (n.position.longitude < minLng) minLng = n.position.longitude;
      if (n.position.longitude > maxLng) maxLng = n.position.longitude;
      if (n.position.latitude < minLat) minLat = n.position.latitude;
      if (n.position.latitude > maxLat) maxLat = n.position.latitude;
    }

    final spanLng = math.max(0.025, maxLng - minLng);
    final spanLat = math.max(0.020, maxLat - minLat);
    final anchorMap = <String, Offset>{};
    final normMap = <String, Offset>{};
    for (final n in involvedNodes) {
      final nx = 0.10 + ((n.position.longitude - minLng) / spanLng) * 0.80;
      // Lintang lebih besar (lebih ke utara) berada di sisi atas (ny kecil).
      final ny = 0.12 + ((maxLat - n.position.latitude) / spanLat) * 0.76;
      final pt = Offset(nx.clamp(0.08, 0.92), ny.clamp(0.10, 0.90));
      anchorMap[n.id] = pt;
      normMap[n.id] = pt;
    }

    final idsList = normMap.keys.toList(growable: false);
    const minSep = 0.185;
    for (int iter = 0; iter < 32; iter++) {
      for (int i = 0; i < idsList.length; i++) {
        for (int j = i + 1; j < idsList.length; j++) {
          final idA = idsList[i];
          final idB = idsList[j];
          final pA = normMap[idA]!;
          final pB = normMap[idB]!;
          var delta = pB - pA;
          var dist = delta.distance;
          if (dist < 0.0001) {
            final angle = (i * 1.7 + j * 0.9);
            delta = Offset(math.cos(angle) * 0.01, math.sin(angle) * 0.01);
            dist = delta.distance;
          }
          if (dist < minSep) {
            final push = (minSep - dist) * 0.42;
            final dir = Offset(delta.dx / dist, delta.dy / dist);
            normMap[idA] = Offset(
              (pA.dx - dir.dx * push).clamp(0.07, 0.93),
              (pA.dy - dir.dy * push).clamp(0.09, 0.91),
            );
            normMap[idB] = Offset(
              (pB.dx + dir.dx * push).clamp(0.07, 0.93),
              (pB.dy + dir.dy * push).clamp(0.09, 0.91),
            );
          }
        }
      }
      for (final id in idsList) {
        final curr = normMap[id]!;
        final anchor = anchorMap[id]!;
        normMap[id] = Offset(
          (curr.dx + (anchor.dx - curr.dx) * 0.03).clamp(0.07, 0.93),
          (curr.dy + (anchor.dy - curr.dy) * 0.03).clamp(0.09, 0.91),
        );
      }
    }

    // 3. Beri kode simpul ringkas (S = Start State, G = Goal State, A..Z urut penemuan A*).
    final codeMap = <String, String>{
      originNodeId: 'S',
      destinationNodeId: 'G',
    };
    final orderedDiscovery = <String>[];
    if (result != null) {
      for (final step in result.steps) {
        orderedDiscovery.add(step.currentNodeId);
      }
      orderedDiscovery.addAll(result.nodePath);
    }
    orderedDiscovery.addAll(involvedNodeIds);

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
      adj[edge.fromId]?.add(edge);
      adj[edge.toId]?.add(edge);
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

    // 4. Jalankan replay A* dengan jarak Haversine (km) untuk menghasilkan halaman 1..K.
    double minMult = double.infinity;
    for (final e in map.edges) {
      if (e.isTraversable && e.costMultiplier < minMult) {
        minMult = e.costMultiplier;
      }
    }
    if (!minMult.isFinite) minMult = 0.85;

    double heuristicKm(String nodeId) {
      final n = map.nodeById(nodeId);
      if (n == null) return 0.0;
      return haversineDistanceKm(n.position, goalNode.position) * minMult;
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
