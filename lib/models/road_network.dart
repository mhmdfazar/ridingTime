import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/foundation.dart';

/// Jenis kelas jalan pada jaringan jalan vektor kota (bertingkat ala peta modern).
enum RoadClass {
  /// Jalan tol / jalan layang bebas hambatan (kecepatan tertinggi, biaya paling rendah).
  expressway,

  /// Jalan arteri / jalur utama kota.
  arterial,

  /// Jalan protokol / kolektor kota.
  avenue,

  /// Jalan lingkungan / penghubung sekunder.
  street,
}

/// Kondisi lalu lintas saat ini pada sebuah ruas garis jalan.
enum RoadTraffic {
  /// Arus lancar (pengali biaya normal / optimal).
  lancar,

  /// Arus padat merayap (pengali biaya sedang).
  sedang,

  /// Macet berat / hambatan (pengali biaya tinggi).
  padat,

  /// Jalan ditutup sementara (tidak dapat dilalui A*).
  blocked,
}

/// Simpul persimpangan atau titik tujuan dalam graf jaringan jalan kota.
@immutable
class RoadNode {
  const RoadNode({
    required this.id,
    required this.position,
    this.label,
    this.isMajorIntersection = false,
  });

  final String id;
  final Offset position;
  final String? label;
  final bool isMajorIntersection;
}

/// Ruas garis jalan (lurus atau melengkung Bezier) yang menghubungkan dua [RoadNode].
@immutable
class RoadEdge {
  const RoadEdge({
    required this.id,
    required this.fromNodeId,
    required this.toNodeId,
    required this.roadClass,
    required this.traffic,
    required this.lengthUnits,
    this.roadName = 'Jalan Kota',
    this.controlPoint,
  });

  final String id;
  final String fromNodeId;
  final String toNodeId;
  final RoadClass roadClass;
  final RoadTraffic traffic;
  final double lengthUnits;
  final String roadName;

  /// Titik kontrol opsional untuk membentuk ruas jalan melengkung halus (kurva Bezier kuadratik).
  final Offset? controlPoint;

  bool get isTraversable => traffic != RoadTraffic.blocked;

  /// Faktor pengali biaya A* berdasarkan kelas jalan dan kondisi lalu lintas.
  double get costMultiplier {
    final baseClassFactor = switch (roadClass) {
      RoadClass.expressway => 0.62,
      RoadClass.arterial => 0.78,
      RoadClass.avenue => 1.0,
      RoadClass.street => 1.22,
    };

    final trafficFactor = switch (traffic) {
      RoadTraffic.lancar => 1.0,
      RoadTraffic.sedang => 1.80,
      RoadTraffic.padat => 3.50,
      RoadTraffic.blocked => double.infinity,
    };

    return baseClassFactor * trafficFactor;
  }

  /// Estimasi kecepatan rata-rata pengendara motor (km/jam) di ruas ini.
  double get estimatedSpeedKmh {
    final baseSpeed = switch (roadClass) {
      RoadClass.expressway => 74.0,
      RoadClass.arterial => 56.0,
      RoadClass.avenue => 42.0,
      RoadClass.street => 30.0,
    };

    return switch (traffic) {
      RoadTraffic.lancar => baseSpeed,
      RoadTraffic.sedang => baseSpeed * 0.62,
      RoadTraffic.padat => baseSpeed * 0.30,
      RoadTraffic.blocked => 0.0,
    };
  }

  String get trafficLabel => switch (traffic) {
    RoadTraffic.lancar => 'Lancar',
    RoadTraffic.sedang => 'Sedang',
    RoadTraffic.padat => 'Padat',
    RoadTraffic.blocked => 'Ditutup',
  };

  /// Mengembalikan daftar titik sampel terurut dari [fromPos] menuju [toPos] di sepanjang garis/kurva.
  List<Offset> samplePoints(Offset fromPos, Offset toPos, {int segments = 12}) {
    final cp = controlPoint;
    if (cp == null) return [fromPos, toPos];
    return List<Offset>.generate(segments + 1, (i) {
      final t = i / segments;
      final inv = 1.0 - t;
      return Offset(
        inv * inv * fromPos.dx + 2 * inv * t * cp.dx + t * t * toPos.dx,
        inv * inv * fromPos.dy + 2 * inv * t * cp.dy + t * t * toPos.dy,
      );
    });
  }

  /// Menghitung titik tengah geometris ruas jalan untuk penempatan indikator hambatan.
  Offset midpoint(Offset fromPos, Offset toPos) {
    final cp = controlPoint;
    if (cp == null) {
      return Offset((fromPos.dx + toPos.dx) / 2, (fromPos.dy + toPos.dy) / 2);
    }
    return Offset(
      0.25 * fromPos.dx + 0.5 * cp.dx + 0.25 * toPos.dx,
      0.25 * fromPos.dy + 0.5 * cp.dy + 0.25 * toPos.dy,
    );
  }

  /// Menghitung jarak terdekat sebuah titik [p] ke ruas garis/kurva jalan ini.
  double distanceToPoint(Offset p, Offset fromPos, Offset toPos) {
    final pts = samplePoints(fromPos, toPos, segments: 12);
    double minDist = double.infinity;
    for (int i = 0; i < pts.length - 1; i++) {
      final d = _pointToSegmentDistance(p, pts[i], pts[i + 1]);
      if (d < minDist) minDist = d;
    }
    return minDist;
  }

  static double _pointToSegmentDistance(Offset p, Offset a, Offset b) {
    final ab = b - a;
    final lenSq = ab.dx * ab.dx + ab.dy * ab.dy;
    if (lenSq <= 1e-6) return (p - a).distance;
    final t = (((p.dx - a.dx) * ab.dx) + ((p.dy - a.dy) * ab.dy)) / lenSq;
    final clamped = t.clamp(0.0, 1.0);
    final proj = Offset(a.dx + ab.dx * clamped, a.dy + ab.dy * clamped);
    return (p - proj).distance;
  }

  RoadEdge copyWith({RoadTraffic? traffic}) {
    return RoadEdge(
      id: id,
      fromNodeId: fromNodeId,
      toNodeId: toNodeId,
      roadClass: roadClass,
      traffic: traffic ?? this.traffic,
      lengthUnits: lengthUnits,
      roadName: roadName,
      controlPoint: controlPoint,
    );
  }
}

/// Elemen bentuk bangunan / taman dekoratif bergaya vektor kartografi.
@immutable
class MapLandmarkShape {
  const MapLandmarkShape({
    required this.rect,
    required this.isPark,
    this.cornerRadius = 14.0,
    this.angle = 0.0,
  });

  final Rect rect;
  final bool isPark;
  final double cornerRadius;
  final double angle;
}

/// Label distrik kota di latar belakang kanvas peta.
@immutable
class DistrictWatermark {
  const DistrictWatermark({
    required this.title,
    required this.position,
  });

  final String title;
  final Offset position;
}

/// Peta graf jaringan jalan vektor kota lengkap tanpa grid kotak.
@immutable
class RoadNetworkMap {
  RoadNetworkMap({
    required this.worldSize,
    required this.nodes,
    required this.edges,
    required this.parksAndBlocks,
    required this.riverPath,
    required this.districts,
    this.kmPer100Units = 0.44,
  }) : _nodeMap = {for (final n in nodes) n.id: n},
       _edgeMap = {for (final e in edges) e.id: e},
       _adjacency = _buildAdjacency(nodes, edges);

  final Size worldSize;
  final List<RoadNode> nodes;
  final List<RoadEdge> edges;
  final List<MapLandmarkShape> parksAndBlocks;
  final List<Offset> riverPath;
  final List<DistrictWatermark> districts;

  /// Konversi panjang unit dunia peta ke kilometer (100 unit peta = 0.44 km).
  final double kmPer100Units;

  final Map<String, RoadNode> _nodeMap;
  final Map<String, RoadEdge> _edgeMap;
  final Map<String, List<RoadEdge>> _adjacency;

  double unitsToKm(double units) => (units / 100.0) * kmPer100Units;

  RoadNode? nodeById(String id) => _nodeMap[id];
  RoadEdge? edgeById(String id) => _edgeMap[id];
  List<RoadEdge> edgesFrom(String nodeId) =>
      _adjacency[nodeId] ?? const <RoadEdge>[];

  String otherNodeId(RoadEdge edge, String currentNodeId) =>
      edge.fromNodeId == currentNodeId ? edge.toNodeId : edge.fromNodeId;

  RoadNetworkMap withUpdatedEdge(RoadEdge updated) {
    final nextEdges = [
      for (final e in edges) e.id == updated.id ? updated : e,
    ];
    return RoadNetworkMap(
      worldSize: worldSize,
      nodes: nodes,
      edges: nextEdges,
      parksAndBlocks: parksAndBlocks,
      riverPath: riverPath,
      districts: districts,
      kmPer100Units: kmPer100Units,
    );
  }

  static Map<String, List<RoadEdge>> _buildAdjacency(
    List<RoadNode> nodes,
    List<RoadEdge> edges,
  ) {
    final adj = <String, List<RoadEdge>>{
      for (final n in nodes) n.id: <RoadEdge>[],
    };
    for (final e in edges) {
      adj[e.fromNodeId]?.add(e);
      adj[e.toNodeId]?.add(e);
    }
    return adj;
  }

  /// Menghitung panjang aproksimasi kurva/garis dari [a] ke [b] dengan [controlPoint].
  static double computeEdgeLength(Offset a, Offset b, Offset? controlPoint) {
    if (controlPoint == null) {
      return (b - a).distance;
    }
    const steps = 12;
    double total = 0.0;
    Offset prev = a;
    for (int i = 1; i <= steps; i++) {
      final t = i / steps;
      final inv = 1.0 - t;
      final curr = Offset(
        inv * inv * a.dx + 2 * inv * t * controlPoint.dx + t * t * b.dx,
        inv * inv * a.dy + 2 * inv * t * controlPoint.dy + t * t * b.dy,
      );
      total += (curr - prev).distance;
      prev = curr;
    }
    return math.max(1.0, total);
  }
}
