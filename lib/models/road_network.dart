import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:latlong2/latlong.dart';

/// Batas geografis dan konfigurasi kamera khusus wilayah Kota Serang & Kabupaten Serang.
class SerangGeoBounds {
  const SerangGeoBounds._();

  /// Titik pusat default: Alun-Alun Kota Serang.
  static const LatLng center = LatLng(-6.1174, 106.1537);

  /// Batas barat daya wilayah Kota & Kabupaten Serang.
  static const LatLng southWest = LatLng(-6.35, 105.82);

  /// Batas timur laut wilayah Kota & Kabupaten Serang.
  static const LatLng northEast = LatLng(-5.90, 106.45);

  static const double initialZoom = 13.5;
  static const double minZoom = 10.5;
  static const double maxZoom = 18.5;

  /// Jari-jari bumi rata-rata (kilometer) untuk rumus jarak Haversine.
  static const double earthRadiusKm = 6371.0;

  static bool contains(LatLng point) {
    return point.latitude >= southWest.latitude &&
        point.latitude <= northEast.latitude &&
        point.longitude >= southWest.longitude &&
        point.longitude <= northEast.longitude;
  }
}

/// Menghitung jarak permukaan bumi dalam kilometer antara dua koordinat [LatLng]
/// menggunakan rumus Haversine.
double haversineDistanceKm(LatLng a, LatLng b) {
  const double degToRad = math.pi / 180.0;
  final dLat = (b.latitude - a.latitude) * degToRad;
  final dLon = (b.longitude - a.longitude) * degToRad;
  final lat1 = a.latitude * degToRad;
  final lat2 = b.latitude * degToRad;

  final sinLat = math.sin(dLat / 2.0);
  final sinLon = math.sin(dLon / 2.0);
  final h =
      sinLat * sinLat + math.cos(lat1) * math.cos(lat2) * sinLon * sinLon;
  final c = 2.0 * math.atan2(math.sqrt(h), math.sqrt(math.max(0.0, 1.0 - h)));
  return SerangGeoBounds.earthRadiusKm * c;
}

/// Menghitung arah kompas (bearing, 0..360 derajat searah jarum jam dari Utara)
/// dari koordinat [from] menuju [to].
double bearingDegrees(LatLng from, LatLng to) {
  const double degToRad = math.pi / 180.0;
  final lat1 = from.latitude * degToRad;
  final lat2 = to.latitude * degToRad;
  final dLon = (to.longitude - from.longitude) * degToRad;

  final y = math.sin(dLon) * math.cos(lat2);
  final x =
      math.cos(lat1) * math.sin(lat2) -
      math.sin(lat1) * math.cos(lat2) * math.cos(dLon);
  final brng = math.atan2(y, x) * 180.0 / math.pi;
  return (brng + 360.0) % 360.0;
}

/// Interpolasi linear halus antara dua titik koordinat geografis [LatLng].
LatLng lerpLatLng(LatLng a, LatLng b, double t) {
  final clamped = t.clamp(0.0, 1.0);
  return LatLng(
    a.latitude + (b.latitude - a.latitude) * clamped,
    a.longitude + (b.longitude - a.longitude) * clamped,
  );
}

/// Menghaluskan daftar titik koordinat rute [points] menggunakan kurva
/// **Centripetal Catmull-Rom Spline** agar seluruh belokan tampak melengkung
/// mulus tanpa sudut patah/tajam (termasuk sebagai fallback ketika OSRM offline).
List<LatLng> smoothCatmullRomPolyline(
  List<LatLng> points, {
  int samplesPerSegment = 8,
}) {
  if (points.length < 3 || samplesPerSegment <= 1) {
    return List<LatLng>.from(points);
  }

  // Buang titik duplikat berurutan agar parameter t tidak bernilai nol.
  final clean = <LatLng>[points.first];
  for (int i = 1; i < points.length; i++) {
    final prev = clean.last;
    final curr = points[i];
    if ((curr.latitude - prev.latitude).abs() > 1e-7 ||
        (curr.longitude - prev.longitude).abs() > 1e-7) {
      clean.add(curr);
    }
  }
  if (clean.length < 3) return clean;

  double chordAlpha(LatLng p0, LatLng p1) {
    final dLat = p1.latitude - p0.latitude;
    final dLng = p1.longitude - p0.longitude;
    final dist = math.sqrt(dLat * dLat + dLng * dLng);
    return math.pow(math.max(dist, 1e-7), 0.5).toDouble();
  }

  LatLng interpPt(LatLng a, LatLng b, double tA, double tB, double t) {
    final denom = tB - tA;
    if (denom.abs() < 1e-9) return a;
    final w1 = (tB - t) / denom;
    final w2 = (t - tA) / denom;
    return LatLng(
      w1 * a.latitude + w2 * b.latitude,
      w1 * a.longitude + w2 * b.longitude,
    );
  }

  final out = <LatLng>[clean.first];
  for (int i = 0; i < clean.length - 1; i++) {
    final p0 = i == 0 ? clean[i] : clean[i - 1];
    final p1 = clean[i];
    final p2 = clean[i + 1];
    final p3 = (i + 2 < clean.length) ? clean[i + 2] : clean[i + 1];

    // Untuk segmen ujung, duplikat titik virtual linier agar ujung tidak melengkung balik.
    final v0 = i == 0
        ? LatLng(
            2 * p1.latitude - p2.latitude,
            2 * p1.longitude - p2.longitude,
          )
        : p0;
    final v3 = (i + 2 >= clean.length)
        ? LatLng(
            2 * p2.latitude - p1.latitude,
            2 * p2.longitude - p1.longitude,
          )
        : p3;

    const t0 = 0.0;
    final t1 = t0 + chordAlpha(v0, p1);
    final t2 = t1 + chordAlpha(p1, p2);
    final t3 = t2 + chordAlpha(p2, v3);

    for (int s = 1; s <= samplesPerSegment; s++) {
      final t = t1 + (t2 - t1) * (s / samplesPerSegment);
      final a1 = interpPt(v0, p1, t0, t1, t);
      final a2 = interpPt(p1, p2, t1, t2, t);
      final a3 = interpPt(p2, v3, t2, t3, t);
      final b1 = interpPt(a1, a2, t0, t2, t);
      final b2 = interpPt(a2, a3, t1, t3, t);
      final c = interpPt(b1, b2, t1, t2, t);
      out.add(c);
    }
  }
  return out;
}

/// Jenis kelas jalan raya khusus rute pengendara motor di wilayah Kota & Kab. Serang.
enum RoadClass {
  /// Jalan raya utama lintas kecamatan / arteri nasional & provinsi.
  arterial,

  /// Jalan protokol kota & penghubung distrik.
  avenue,

  /// Jalan kolektor sekunder / penghubung lingkungan.
  street,
}

/// Kondisi lalu lintas saat ini pada sebuah ruas jalan.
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

/// Simpul persimpangan atau lokasi geografis nyata dalam graf jalan Kota & Kab. Serang.
@immutable
class RoadNode {
  const RoadNode({
    required this.id,
    required this.position,
    this.label,
    this.district,
    this.isMajorIntersection = false,
  });

  final String id;
  final LatLng position;
  final String? label;
  final String? district;
  final bool isMajorIntersection;
}

/// Ruas jalan geografis nyata yang menghubungkan dua [RoadNode] beserta titik lengkung jalan.
@immutable
class RoadEdge {
  const RoadEdge({
    required this.id,
    required this.fromNodeId,
    required this.toNodeId,
    required this.roadClass,
    required this.traffic,
    required this.distanceKm,
    this.roadName = 'Jalan Raya Serang',
    this.shapePoints = const <LatLng>[],
  });

  final String id;
  final String fromNodeId;
  final String toNodeId;
  final RoadClass roadClass;
  final RoadTraffic traffic;

  /// Jarak aktual ruas jalan dalam kilometer (dihitung via rumus Haversine).
  final double distanceKm;

  final String roadName;

  /// Titik penghubung tambahan di antara [fromNodeId] dan [toNodeId] agar polyline
  /// mengikuti belokan jalan raya nyata.
  final List<LatLng> shapePoints;

  bool get isTraversable => traffic != RoadTraffic.blocked;

  /// Faktor pengali biaya A* berdasarkan kelas jalan dan kondisi lalu lintas.
  double get costMultiplier {
    final baseClassFactor = switch (roadClass) {
      RoadClass.arterial => 0.85,
      RoadClass.avenue => 1.0,
      RoadClass.street => 1.18,
    };

    final trafficFactor = switch (traffic) {
      RoadTraffic.lancar => 1.0,
      RoadTraffic.sedang => 1.65,
      RoadTraffic.padat => 3.10,
      RoadTraffic.blocked => double.infinity,
    };

    return baseClassFactor * trafficFactor;
  }

  /// Estimasi kecepatan rata-rata pengendara motor (km/jam) di ruas jalan ini.
  double get estimatedSpeedKmh {
    final baseSpeed = switch (roadClass) {
      RoadClass.arterial => 54.0,
      RoadClass.avenue => 42.0,
      RoadClass.street => 32.0,
    };

    return switch (traffic) {
      RoadTraffic.lancar => baseSpeed,
      RoadTraffic.sedang => baseSpeed * 0.62,
      RoadTraffic.padat => baseSpeed * 0.32,
      RoadTraffic.blocked => 0.0,
    };
  }

  String get trafficLabel => switch (traffic) {
    RoadTraffic.lancar => 'Lancar',
    RoadTraffic.sedang => 'Sedang',
    RoadTraffic.padat => 'Padat',
    RoadTraffic.blocked => 'Ditutup',
  };

  /// Mengembalikan daftar titik geografis terurut sepanjang ruas jalan ini.
  List<LatLng> geometryPoints(
    LatLng fromPos,
    LatLng toPos, {
    bool reversed = false,
  }) {
    final ordered = <LatLng>[fromPos, ...shapePoints, toPos];
    return reversed ? ordered.reversed.toList(growable: false) : ordered;
  }

  /// Menghasilkan sampel titik halus di sepanjang ruas untuk animasi rider 60fps.
  List<LatLng> samplePoints(
    LatLng fromPos,
    LatLng toPos, {
    bool reversed = false,
    int subSegments = 6,
  }) {
    final base = geometryPoints(fromPos, toPos, reversed: reversed);
    if (base.length < 2) return base;
    final out = <LatLng>[base.first];
    for (int i = 0; i < base.length - 1; i++) {
      final a = base[i];
      final b = base[i + 1];
      for (int s = 1; s <= subSegments; s++) {
        out.add(lerpLatLng(a, b, s / subSegments));
      }
    }
    return out;
  }

  /// Menghitung titik tengah geometris ruas jalan untuk penempatan indikator hambatan.
  LatLng midpoint(LatLng fromPos, LatLng toPos) {
    final pts = geometryPoints(fromPos, toPos);
    if (pts.length == 2) {
      return lerpLatLng(pts.first, pts.last, 0.5);
    }
    final midIdx = pts.length ~/ 2;
    return pts[midIdx];
  }

  /// Menghitung jarak terdekat (km) dari sebuah titik sentuh [tap] ke ruas jalan ini.
  double distanceToLatLngKm(LatLng tap, LatLng fromPos, LatLng toPos) {
    final pts = geometryPoints(fromPos, toPos);
    double minDist = double.infinity;
    for (int i = 0; i < pts.length - 1; i++) {
      final d = _pointToSegmentKm(tap, pts[i], pts[i + 1]);
      if (d < minDist) minDist = d;
    }
    return minDist;
  }

  static double _pointToSegmentKm(LatLng p, LatLng a, LatLng b) {
    final dLat = b.latitude - a.latitude;
    final dLng = b.longitude - a.longitude;
    final lenSq = dLat * dLat + dLng * dLng;
    if (lenSq <= 1e-12) return haversineDistanceKm(p, a);
    final t =
        (((p.latitude - a.latitude) * dLat) +
            ((p.longitude - a.longitude) * dLng)) /
        lenSq;
    final proj = lerpLatLng(a, b, t.clamp(0.0, 1.0));
    return haversineDistanceKm(p, proj);
  }

  RoadEdge copyWith({RoadTraffic? traffic}) {
    return RoadEdge(
      id: id,
      fromNodeId: fromNodeId,
      toNodeId: toNodeId,
      roadClass: roadClass,
      traffic: traffic ?? this.traffic,
      distanceKm: distanceKm,
      roadName: roadName,
      shapePoints: shapePoints,
    );
  }
}

/// Peta graf jaringan jalan geografis nyata khusus wilayah Kota Serang & Kabupaten Serang.
@immutable
class RoadNetworkMap {
  RoadNetworkMap({
    this.center = SerangGeoBounds.center,
    this.southWestBound = SerangGeoBounds.southWest,
    this.northEastBound = SerangGeoBounds.northEast,
    required this.nodes,
    required this.edges,
  }) : _nodeMap = {for (final n in nodes) n.id: n},
       _edgeMap = {for (final e in edges) e.id: e},
       _adjacency = _buildAdjacency(nodes, edges);

  final LatLng center;
  final LatLng southWestBound;
  final LatLng northEastBound;
  final List<RoadNode> nodes;
  final List<RoadEdge> edges;

  final Map<String, RoadNode> _nodeMap;
  final Map<String, RoadEdge> _edgeMap;
  final Map<String, List<RoadEdge>> _adjacency;

  double haversineKm(LatLng a, LatLng b) => haversineDistanceKm(a, b);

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
      center: center,
      southWestBound: southWestBound,
      northEastBound: northEastBound,
      nodes: nodes,
      edges: nextEdges,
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

  /// Menghitung total panjang Haversine (km) dari daftar koordinat [LatLng].
  static double computePolylineKm(List<LatLng> points) {
    if (points.length < 2) return 0.05;
    double total = 0.0;
    for (int i = 0; i < points.length - 1; i++) {
      total += haversineDistanceKm(points[i], points[i + 1]);
    }
    return math.max(0.05, total);
  }
}
