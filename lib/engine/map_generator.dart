import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import '../models/road_network.dart';
import '../models/waypoint.dart';
import 'java_network_data.dart';
import 'serang_osm_graph_data.dart';

/// Hasil generasi graf jaringan jalan geografis nyata wilayah Kota Serang & Kabupaten Serang.
class GeneratedRoadScenario {
  const GeneratedRoadScenario({
    required this.map,
    required this.initialOriginNodeId,
    required this.waypoints,
  });

  final RoadNetworkMap map;
  final String initialOriginNodeId;
  final List<Waypoint> waypoints;
}

/// Generator jaringan jalan raya **NON-TOL NYATA OpenStreetMap** khusus wilayah
/// **Kota Serang & Kabupaten Serang** di dalam batas [SerangGeoBounds]
/// (`[-6.35, 105.82]` sampai `[-5.90, 106.45]`).
///
/// Seluruh 505 simpul persimpangan dan 774 ruas jalan berasal langsung dari data
/// jaringan jalan OpenStreetMap asli (dengan `highway=motorway` / Jalan Tol
/// Tangerang-Merak dikecualikan 100% dari sumber data), sehingga:
/// 1. Setiap ruas `edge.geometry` menempel persis di badan jalan peta OSM asli
///    (tidak ada garis lurus memotong rumah, sawah, sungai, gunung, atau Rawa Danau).
/// 2. Seluruh pengecekan cabang A* ("Dicek"), rute alternatif, dan rute optimal A*
///    mengalir 100% di atas jalan raya nyata secara instan & realtime tanpa
///    ketergantungan rate-limit / error CORS.
/// 3. Default hambatan jalan nonaktif (seluruh ruas berstatus `lancar`).
class MapGenerator {
  const MapGenerator();

  static RoadNetworkMap? _cachedOsmBaseMap;
  static List<Waypoint>? _cachedWaypoints;

  static RoadClass _decodeRoadClass(int code) {
    return switch (code) {
      0 => RoadClass.arterial,
      1 => RoadClass.avenue,
      _ => RoadClass.street,
    };
  }

  static bool _isGenericRoadName(String name) {
    return name == 'Jalan Arteri Serang' ||
        name == 'Jalan Kolektor Serang' ||
        name == 'Jalan Penghubung Serang';
  }

  static OneWayDirection _decodeOneWay(int? code) {
    return switch (code) {
      1 => OneWayDirection.forward,
      -1 => OneWayDirection.reverse,
      _ => OneWayDirection.none,
    };
  }

  static void _ensureDecoded() {
    if (_cachedOsmBaseMap != null && _cachedWaypoints != null) return;

    final nodeRoadNames = <String, Set<String>>{};
    final edges = <RoadEdge>[];
    for (int i = 0; i < kSerangOsmEdges.length; i++) {
      final (fromId, toId, rcCode, rawRoadName, encodedPoly) = kSerangOsmEdges[i];
      final geom = decodeSerangPolyline(encodedPoly);
      if (geom.length < 2) continue;
      final edgeId = 'e_osm_${i}_$fromId-$toId';
      final roadName = kSerangNamedOneWayLabels[edgeId] ?? rawRoadName;
      final defaultOneWay = _decodeOneWay(kSerangOneWayEdgeDirections[edgeId]);
      (nodeRoadNames[fromId] ??= <String>{}).add(roadName);
      (nodeRoadNames[toId] ??= <String>{}).add(roadName);
      edges.add(
        RoadEdge(
          id: edgeId,
          fromNodeId: fromId,
          toNodeId: toId,
          roadClass: _decodeRoadClass(rcCode),
          traffic: RoadTraffic.lancar,
          geometry: geom,
          roadName: roadName,
          // Sudah 100% geometri jalan raya non-tol OSM asli sehingga tidak perlu
          // re-snap OSRM yang rawan distorsi bobot atau melompat ke jalan tol.
          isOsrmSnapped: true,
          oneWay: OneWayDirection.none,
          defaultOneWay: defaultOneWay,
        ),
      );
    }

    final nodes = <RoadNode>[];
    for (final item in kSerangOsmNodes) {
      final id = item.$1;
      String? resolvedLabel = item.$4?.trim();
      if (resolvedLabel == null || resolvedLabel.isEmpty) {
        final names = nodeRoadNames[id]?.toList() ?? const <String>[];
        final named = names.where((n) => !_isGenericRoadName(n)).toList();
        if (named.length >= 2) {
          resolvedLabel = 'Simpang ${named[0]} × ${named[1]}';
        } else if (named.isNotEmpty) {
          resolvedLabel = 'Simpang ${named.first}';
        } else if (names.isNotEmpty) {
          resolvedLabel = 'Simpang ${names.first}';
        } else {
          resolvedLabel = 'Persimpangan Serang';
        }
      }
      nodes.add(
        RoadNode(
          id: id,
          position: LatLng(item.$2, item.$3),
          label: resolvedLabel,
          district: item.$5,
          isMajorIntersection: item.$6,
        ),
      );
    }
    final nodeById = <String, RoadNode>{for (final n in nodes) n.id: n};

    // Tambahkan simpul jaringan lintas Pulau Jawa (Banten, DKI Jakarta, Jabar, Jateng, DIY, Jatim).
    for (final javaNode in kJavaBackboneNodes) {
      if (!nodeById.containsKey(javaNode.id)) {
        nodes.add(javaNode);
        nodeById[javaNode.id] = javaNode;
      }
    }

    // Tambahkan ruas arteri non-tol penghubung antar-kota Pulau Jawa.
    for (final spec in kJavaBackboneEdgeSpecs) {
      final (id, fromId, toId, roadName, mids) = spec;
      final nFrom = nodeById[fromId];
      final nTo = nodeById[toId];
      if (nFrom == null || nTo == null) continue;
      final geom = smoothCatmullRomPolyline(
        [nFrom.position, ...mids, nTo.position],
        samplesPerSegment: 4,
      );
      edges.add(
        RoadEdge(
          id: id,
          fromNodeId: fromId,
          toNodeId: toId,
          roadClass: RoadClass.arterial,
          traffic: RoadTraffic.lancar,
          geometry: geom,
          roadName: roadName,
          // Belum di-snap ke geometri jalan nyata OSRM sehingga OSRM real-road
          // akan otomatis menyelaraskannya agar rute tidak pernah keluar jalur.
          isOsrmSnapped: false,
        ),
      );
    }

    // Tambahkan jalur pintas / gang tembus khusus motor (**Jalan Tikus**), yang
    // hanya dibuka A* saat sakelar "Aktifkan Jalan Tikus" di Pengaturan aktif.
    for (final spec in kSerangJalanTikusSpecs) {
      final nFrom = nodeById[spec.fromNodeId];
      final nTo = nodeById[spec.toNodeId];
      if (nFrom == null || nTo == null) continue;
      final geom = smoothCatmullRomPolyline(
        [nFrom.position, ...spec.intermediatePoints, nTo.position],
        samplesPerSegment: 4,
      );
      edges.add(
        RoadEdge(
          id: spec.id,
          fromNodeId: spec.fromNodeId,
          toNodeId: spec.toNodeId,
          roadClass: RoadClass.alley,
          traffic: RoadTraffic.lancar,
          geometry: geom,
          roadName: spec.roadName,
          isOsrmSnapped: false,
          isMotorcycleShortcut: true,
        ),
      );
    }

    _cachedOsmBaseMap = RoadNetworkMap(
      center: SerangGeoBounds.center,
      southWestBound: SerangGeoBounds.southWest,
      northEastBound: SerangGeoBounds.northEast,
      nodes: nodes,
      edges: edges,
    );

    const waypointDefs = <(String, String, String, WaypointCategory, Color)>[
      (
        'n_ciruas',
        'Ciruas',
        'Kab. Serang · Poros Jl. Raya Jakarta',
        WaypointCategory.business,
        Color(0xFF014BAA),
      ),
      (
        'n_pakupatan',
        'Terminal Pakupatan',
        'Kota Serang · Panancangan',
        WaypointCategory.transit,
        Color(0xFF014BAA),
      ),
      (
        'n_kramatwatu',
        'Kramatwatu',
        'Kab. Serang · Poros Jl. Raya Cilegon',
        WaypointCategory.commercial,
        Color(0xFF052659),
      ),
      (
        'n_anyer',
        'Pantai Anyer',
        'Kab. Serang · Kawasan Wisata Anyer',
        WaypointCategory.park,
        Color(0xFF047857),
      ),
      (
        'n_alun_alun',
        'Alun-Alun Kota Serang',
        'Kota Serang · Pusat Kota',
        WaypointCategory.hub,
        Color(0xFF014BAA),
      ),
      (
        'n_ciceri',
        'Ciceri (Mall of Serang)',
        'Kota Serang · Jl. Jend. Sudirman',
        WaypointCategory.commercial,
        Color(0xFF27187E),
      ),
      (
        'n_st_serang',
        'Stasiun Serang',
        'Kota Serang · Koridor Kereta',
        WaypointCategory.transit,
        Color(0xFF014BAA),
      ),
      (
        'n_pasar_rau',
        'Pasar Induk Rau',
        'Kota Serang · Cimuncang',
        WaypointCategory.commercial,
        Color(0xFFD97706),
      ),
      (
        'n_cipocok',
        'Cipocok Jaya',
        'Kota Serang · Distrik Cipocok',
        WaypointCategory.business,
        Color(0xFF052659),
      ),
      (
        'n_taktakan',
        'Taktakan',
        'Kota Serang · Distrik Barat',
        WaypointCategory.business,
        Color(0xFF5483B3),
      ),
      (
        'n_kasemen',
        'Kasemen & Banten Lama',
        'Kota Serang · Situs Kesultanan',
        WaypointCategory.park,
        Color(0xFF047857),
      ),
      (
        'n_walantaka',
        'Walantaka',
        'Kota Serang · Jl. Raya Walantaka',
        WaypointCategory.transit,
        Color(0xFF014BAA),
      ),
      (
        'n_curug_kp3b',
        'Curug (KP3B Banten)',
        'Kota Serang · Pemerintahan Banten',
        WaypointCategory.business,
        Color(0xFF27187E),
      ),
      (
        'n_kragilan',
        'Kragilan',
        'Kab. Serang · Poros Jl. Raya Jakarta',
        WaypointCategory.logistics,
        Color(0xFF052659),
      ),
      (
        'n_cikande',
        'Cikande',
        'Kab. Serang · Kawasan Industri Modern',
        WaypointCategory.logistics,
        Color(0xFF27187E),
      ),
      (
        'n_bojonegara',
        'Bojonegara',
        'Kab. Serang · Pelabuhan Pesisir Utara',
        WaypointCategory.logistics,
        Color(0xFF052659),
      ),
      (
        'n_pulo_ampel',
        'Pulo Ampel',
        'Kab. Serang · Pesisir Salira Utara',
        WaypointCategory.logistics,
        Color(0xFF014BAA),
      ),
      (
        'n_baros',
        'Baros',
        'Kab. Serang · Koridor Selatan',
        WaypointCategory.commercial,
        Color(0xFFD97706),
      ),
      (
        'n_petir',
        'Petir',
        'Kab. Serang · Kec. Petir',
        WaypointCategory.commercial,
        Color(0xFF5483B3),
      ),
      (
        'n_pamarayan',
        'Pamarayan',
        'Kab. Serang · Bendungan Pamarayan',
        WaypointCategory.park,
        Color(0xFF047857),
      ),
      (
        'n_untirta',
        'UNTIRTA Sindangsari',
        'Kab. Serang · Kampus Utama Pabuaran',
        WaypointCategory.campus,
        Color(0xFF014BAA),
      ),
      (
        'n_uin_banten',
        'UIN SMH Banten',
        'Kota Serang · Kampus Curug',
        WaypointCategory.campus,
        Color(0xFF27187E),
      ),
      (
        'n_unsera',
        'UNSERA Drangong',
        'Kota Serang · Jl. Raya Serang - Cilegon',
        WaypointCategory.campus,
        Color(0xFF014BAA),
      ),
      (
        'n_sman1',
        'SMAN 1 Kota Serang',
        'Kota Serang · Jl. Jend. Ahmad Yani',
        WaypointCategory.school,
        Color(0xFF052659),
      ),
      (
        'n_smkn1',
        'SMKN 1 Kota Serang',
        'Kota Serang · Jl. KH. Abdul Fatah Hasan',
        WaypointCategory.school,
        Color(0xFF5483B3),
      ),
      (
        'n_rsdp',
        'RSUD dr. Dradjat Prawiranegara',
        'Kota Serang · Jl. Veteran / Cipare',
        WaypointCategory.hospital,
        Color(0xFFB91C1C),
      ),
      (
        'n_rsud_banten',
        'RSUD Provinsi Banten',
        'Kota Serang · Jl. Syech Nawawi Banjarsari',
        WaypointCategory.hospital,
        Color(0xFFB91C1C),
      ),
    ];

    // Hanya landmark representatif terpilih yang muncul secara default di peta
    // agar tampilan peta tetap bersih, lega, dan tidak penuh pin.
    const defaultMapVisibleNodeIds = <String>{
      'n_alun_alun',
      'n_ciceri',
    };

    final serangWaypoints = waypointDefs.map((def) {
      final (nodeId, name, district, cat, color) = def;
      final node = nodeById[nodeId]!;
      return Waypoint(
        id: 'wp_$nodeId',
        name: name,
        district: district,
        nodeId: nodeId,
        position: node.position,
        category: cat,
        trafficBadge: TrafficBadge.lancar,
        accentColor: color,
        showOnDefaultMap: defaultMapVisibleNodeIds.contains(nodeId),
      );
    }).toList();

    final javaWaypoints = kJavaMajorWaypointDefs.map((def) {
      final (nodeId, name, district, cat, color, showOnMap) = def;
      final node = nodeById[nodeId]!;
      return Waypoint(
        id: 'wp_$nodeId',
        name: name,
        district: district,
        nodeId: nodeId,
        position: node.position,
        category: cat,
        trafficBadge: TrafficBadge.lancar,
        accentColor: color,
        showOnDefaultMap: showOnMap,
      );
    }).toList();

    _cachedWaypoints = List<Waypoint>.unmodifiable([
      ...serangWaypoints,
      ...javaWaypoints,
    ]);
  }

  GeneratedRoadScenario generate({int? seed}) {
    _ensureDecoded();
    return GeneratedRoadScenario(
      map: _cachedOsmBaseMap!,
      initialOriginNodeId: 'n_alun_alun',
      waypoints: _cachedWaypoints!,
    );
  }
}
