import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';

import '../models/road_network.dart';
import 'history_storage.dart';

/// Layanan penyelarasan geometri jalan raya **NON-TOL** melalui OSRM Public API
/// (`router.project-osrm.org`, kompatibel penuh dengan CORS di Flutter Web/Chrome
/// maupun Android) dengan:
/// - **Multi-leg batching** untuk seluruh koridor rute optimal, rute alternatif,
///   maupun rantai cabang eksplorasi ("Dicek") dalam sedikit request HTTP.
/// - **Titik jangkar non-tol (*via anchor*)** pada ruas >= 1.2 km agar OSRM
///   terkunci pada jalan arteri non-tol (tidak melompat ke Jalan Tol Tangerang-Merak).
/// - **Filter nama ruas tol per-step** (`_isTollRoadName`) + validasi anti-inflasi
///   & anti-U-turn agar bobot A* tetap akurat dan bebas jalur keluar jalan.
class OsrmRouteService {
  OsrmRouteService({
    this.client,
    this.enabled = true,
  });

  /// Versi v6 membersihkan cache lama agar seluruh ruas menggunakan koordinat
  /// teraudit & non-tol terbaru.
  static const String _cacheStorageKey = 'serang_osrm_edge_geometry_cache_v6';

  final http.Client? client;
  final bool enabled;

  final Map<String, List<LatLng>> _memoryCache = <String, List<LatLng>>{};
  final Set<String> _failedEdgeIds = <String>{};
  bool _cacheHydrated = false;
  DateTime _lastRequestAt = DateTime.fromMillisecondsSinceEpoch(0);

  /// Memuat cache geometri edge OSRM yang tersimpan di perangkat (jika ada).
  Future<Map<String, List<LatLng>>> loadPersistedCache(
    HistoryStorage storage,
  ) async {
    if (_cacheHydrated) {
      return Map<String, List<LatLng>>.unmodifiable(_memoryCache);
    }
    _cacheHydrated = true;
    try {
      final raw = await storage.read(_cacheStorageKey);
      if (raw == null || raw.isEmpty) return const {};
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return const {};
      for (final entry in decoded.entries) {
        final edgeId = entry.key.toString();
        final coords = entry.value;
        if (coords is List && coords.length >= 2) {
          final pts = <LatLng>[];
          for (final pair in coords) {
            if (pair is List && pair.length >= 2) {
              final lat = (pair[0] as num?)?.toDouble();
              final lon = (pair[1] as num?)?.toDouble();
              if (lat != null && lon != null) {
                pts.add(LatLng(lat, lon));
              }
            }
          }
          if (pts.length >= 2) {
            _memoryCache[edgeId] = List<LatLng>.unmodifiable(pts);
          }
        }
      }
    } catch (_) {
      // Abaikan jika cache lama rusak; aplikasi tetap memakai geometri lokal.
    }
    return Map<String, List<LatLng>>.unmodifiable(_memoryCache);
  }

  /// Menyimpan cache geometri edge yang berhasil diunduh ke penyimpanan lokal.
  Future<void> savePersistedCache(HistoryStorage storage) async {
    if (_memoryCache.isEmpty) return;
    try {
      final payload = <String, dynamic>{
        for (final entry in _memoryCache.entries)
          entry.key: [
            for (final pt in entry.value)
              [
                double.parse(pt.latitude.toStringAsFixed(5)),
                double.parse(pt.longitude.toStringAsFixed(5)),
              ],
          ],
      };
      await storage.write(_cacheStorageKey, jsonEncode(payload));
    } catch (_) {
      // Abaikan kegagalan I/O lokal.
    }
  }

  List<LatLng>? cachedGeometryFor(String edgeId) => _memoryCache[edgeId];

  Future<void> _respectRateLimit() async {
    final elapsed = DateTime.now().difference(_lastRequestAt);
    const minGap = Duration(milliseconds: 220);
    if (elapsed < minGap) {
      await Future<void>.delayed(minGap - elapsed);
    }
    _lastRequestAt = DateTime.now();
  }

  /// Memilih titik tengah (*via anchor*) pada ruas >= 1.2 km agar OSRM
  /// terkunci di badan jalan non-tol (misal Jl. Raya Serang-Jakarta di
  /// selatan Tol, pesisir Bojonegara-Pulo Ampel, atau jalan Taktakan/Mancak).
  static LatLng? _midAnchorForEdge(RoadEdge edge, {required bool reversed}) {
    if (edge.distanceKm < 1.2 || edge.geometry.length < 3) return null;
    final geom = edge.geometryForDirection(reversed: reversed);
    return geom[geom.length ~/ 2];
  }

  /// Mengirim request ke OSRM (`router.project-osrm.org`, selalu mengembalikan
  /// header CORS valid untuk HTTP 200 di Chrome tanpa opsi tidak didukung CH).
  Future<http.Response?> _getOsrm({
    required String coordSpec,
    required String queryOptions,
    required Duration timeout,
  }) async {
    final httpClient = client ?? http.Client();
    final ownsClient = client == null;
    try {
      await _respectRateLimit();
      final uri = Uri.parse(
        'https://router.project-osrm.org/route/v1/driving/$coordSpec?$queryOptions',
      );
      final res = await httpClient
          .get(
            uri,
            headers: const <String, String>{'Accept': 'application/json'},
          )
          .timeout(timeout);
      return res.statusCode == 200 ? res : null;
    } catch (_) {
      return null;
    } finally {
      if (ownsClient) {
        httpClient.close();
      }
    }
  }

  /// Menyelaraskan seluruh ruas sepanjang sebuah jalur A* ([nodePath], [edgePath])
  /// ke geometri jalan raya OSM non-tol asli menggunakan request multi-leg + via-anchor.
  Future<Map<String, List<LatLng>>> fetchCorridorEdgeGeometries({
    required RoadNetworkMap map,
    required List<String> nodePath,
    required List<String> edgePath,
    Duration timeout = const Duration(seconds: 8),
  }) async {
    if (!enabled ||
        edgePath.isEmpty ||
        nodePath.length != edgePath.length + 1) {
      return const {};
    }

    final resolved = <String, List<LatLng>>{};

    final pendingIndices = <int>[];
    for (int i = 0; i < edgePath.length; i++) {
      final edge = map.edgeById(edgePath[i]);
      if (edge == null || edge.isOsrmSnapped) continue;
      final cached = _memoryCache[edge.id];
      if (cached != null) {
        resolved[edge.id] = cached;
      } else if (!_failedEdgeIds.contains(edge.id)) {
        pendingIndices.add(i);
      }
    }
    if (pendingIndices.isEmpty) return resolved;

    const maxEdgesPerBatch = 10;
    int ptr = 0;
    while (ptr < pendingIndices.length) {
      final runStart = pendingIndices[ptr];
      int runEnd = runStart;
      ptr++;
      while (ptr < pendingIndices.length &&
          pendingIndices[ptr] == runEnd + 1 &&
          (runEnd - runStart + 1) < maxEdgesPerBatch) {
        runEnd = pendingIndices[ptr];
        ptr++;
      }

      final batchResults = await _fetchMultiLegBatch(
        map: map,
        nodePath: nodePath,
        edgePath: edgePath,
        startEdgeIdx: runStart,
        endEdgeIdx: runEnd,
        timeout: timeout,
      );
      resolved.addAll(batchResults);

      // Fallback selektif per-edge (termasuk arah balik satu arah) untuk ruas yang gagal batch.
      for (int i = runStart; i <= runEnd; i++) {
        final edge = map.edgeById(edgePath[i]);
        if (edge == null || resolved.containsKey(edge.id)) continue;
        final single = await fetchEdgeGeometry(edge, timeout: timeout);
        if (single != null) {
          resolved[edge.id] = single;
        }
      }
    }

    return resolved;
  }

  /// Mengelompokkan sekumpulan ruas eksplorasi ("Dicek") menjadi rantai-rantai
  /// terhubung (*trails*) lalu menyelaraskannya ke jalan raya OSM dalam sedikit
  /// request multi-leg sehingga garis "Dicek" tidak lagi lurus memotong peta.
  Future<Map<String, List<LatLng>>> fetchExploredEdgesBatched({
    required RoadNetworkMap map,
    required Iterable<String> edgeIds,
    int maxEdges = 24,
    Duration timeout = const Duration(seconds: 8),
  }) async {
    if (!enabled) return const {};

    final resolved = <String, List<LatLng>>{};
    final remaining = <String, RoadEdge>{};

    for (final id in edgeIds) {
      if (remaining.length >= maxEdges) break;
      final edge = map.edgeById(id);
      if (edge == null || edge.isOsrmSnapped) continue;
      final cached = _memoryCache[edge.id];
      if (cached != null) {
        resolved[edge.id] = cached;
        continue;
      }
      if (_failedEdgeIds.contains(edge.id)) continue;
      if (edge.distanceKm < 0.25) continue;
      remaining[edge.id] = edge;
    }
    if (remaining.isEmpty) return resolved;

    // Rangkai ruas yang saling bersambungan menjadi rantai (trail) hingga 8 ruas per request.
    while (remaining.isNotEmpty) {
      final seed = remaining.values.first;
      remaining.remove(seed.id);

      final trailNodes = <String>[seed.fromNodeId, seed.toNodeId];
      final trailEdges = <String>[seed.id];

      // Perpanjang ke depan dari ujung akhir rantai.
      while (trailEdges.length < 8) {
        final tail = trailNodes.last;
        RoadEdge? nextEdge;
        for (final cand in remaining.values) {
          if (cand.fromNodeId == tail || cand.toNodeId == tail) {
            nextEdge = cand;
            break;
          }
        }
        if (nextEdge == null) break;
        remaining.remove(nextEdge.id);
        final nextNode = nextEdge.fromNodeId == tail
            ? nextEdge.toNodeId
            : nextEdge.fromNodeId;
        trailNodes.add(nextNode);
        trailEdges.add(nextEdge.id);
      }

      // Perpanjang ke belakang dari ujung awal rantai.
      while (trailEdges.length < 8) {
        final head = trailNodes.first;
        RoadEdge? prevEdge;
        for (final cand in remaining.values) {
          if (cand.fromNodeId == head || cand.toNodeId == head) {
            prevEdge = cand;
            break;
          }
        }
        if (prevEdge == null) break;
        remaining.remove(prevEdge.id);
        final prevNode = prevEdge.fromNodeId == head
            ? prevEdge.toNodeId
            : prevEdge.fromNodeId;
        trailNodes.insert(0, prevNode);
        trailEdges.insert(0, prevEdge.id);
      }

      if (trailEdges.length >= 2) {
        final batch = await fetchCorridorEdgeGeometries(
          map: map,
          nodePath: trailNodes,
          edgePath: trailEdges,
          timeout: timeout,
        );
        resolved.addAll(batch);
      } else {
        final single = await fetchEdgeGeometry(seed, timeout: timeout);
        if (single != null) {
          resolved[seed.id] = single;
        }
      }
    }

    return resolved;
  }

  Future<Map<String, List<LatLng>>> _fetchMultiLegBatch({
    required RoadNetworkMap map,
    required List<String> nodePath,
    required List<String> edgePath,
    required int startEdgeIdx,
    required int endEdgeIdx,
    required Duration timeout,
  }) async {
    final firstNode = map.nodeById(nodePath[startEdgeIdx]);
    if (firstNode == null) return const {};

    final queryCoords = <LatLng>[firstNode.position];
    final legsPerEdge = <int>[];

    for (int i = startEdgeIdx; i <= endEdgeIdx; i++) {
      final edge = map.edgeById(edgePath[i]);
      final toNode = map.nodeById(nodePath[i + 1]);
      if (edge == null || toNode == null) return const {};
      final reversed = edge.fromNodeId != nodePath[i];
      final via = _midAnchorForEdge(edge, reversed: reversed);
      if (via != null) {
        queryCoords.add(via);
        legsPerEdge.add(2);
      } else {
        legsPerEdge.add(1);
      }
      queryCoords.add(toNode.position);
    }

    final expectedTotalLegs = legsPerEdge.fold<int>(0, (a, b) => a + b);
    if (queryCoords.length < 2 || expectedTotalLegs == 0) return const {};

    final coordSpec = queryCoords
        .map(
          (p) =>
              '${p.longitude.toStringAsFixed(5)},${p.latitude.toStringAsFixed(5)}',
        )
        .join(';');

    final response = await _getOsrm(
      coordSpec: coordSpec,
      queryOptions:
          'geometries=geojson&overview=false&steps=true&continue_straight=true',
      timeout: timeout,
    );
    if (response == null || response.body.isEmpty) return const {};

    try {
      final decoded = jsonDecode(response.body);
      if (decoded is! Map<String, dynamic> || decoded['code'] != 'Ok') {
        return const {};
      }
      final routes = decoded['routes'];
      if (routes is! List || routes.isEmpty) return const {};
      final firstRoute = routes.first;
      if (firstRoute is! Map<String, dynamic>) return const {};
      final legs = firstRoute['legs'];
      if (legs is! List || legs.length != expectedTotalLegs) return const {};

      final out = <String, List<LatLng>>{};
      int legCursor = 0;

      for (int j = 0; j < legsPerEdge.length; j++) {
        final span = legsPerEdge[j];
        final edgeIdx = startEdgeIdx + j;
        final edge = map.edgeById(edgePath[edgeIdx]);
        final traversedFromId = nodePath[edgeIdx];
        final traversedToId = nodePath[edgeIdx + 1];
        final fromPos = map.nodeById(traversedFromId)?.position;
        final toPos = map.nodeById(traversedToId)?.position;

        final subLegs = legs.sublist(legCursor, legCursor + span);
        legCursor += span;

        if (edge == null || fromPos == null || toPos == null) continue;
        final directKm = haversineDistanceKm(fromPos, toPos);
        if (directKm < 0.25) continue;

        final legPts = <LatLng>[fromPos];
        bool invalid = false;

        for (final leg in subLegs) {
          if (leg is! Map<String, dynamic>) {
            invalid = true;
            break;
          }
          final steps = leg['steps'];
          if (steps is! List || steps.isEmpty) {
            invalid = true;
            break;
          }
          for (final step in steps) {
            if (step is! Map<String, dynamic>) continue;
            final stepName = (step['name'] ?? '').toString().toLowerCase();
            final stepRef = (step['ref'] ?? '').toString().toLowerCase();
            if (_isTollRoadName(stepName) || _isTollRoadName(stepRef)) {
              invalid = true;
              break;
            }
            final geom = step['geometry'];
            if (geom is! Map<String, dynamic>) continue;
            final coords = geom['coordinates'];
            if (coords is! List) continue;
            for (final item in coords) {
              if (item is List && item.length >= 2) {
                final lon = (item[0] as num?)?.toDouble();
                final lat = (item[1] as num?)?.toDouble();
                if (lat != null && lon != null) {
                  final pt = LatLng(lat, lon);
                  if (!SerangGeoBounds.contains(pt)) {
                    invalid = true;
                    break;
                  }
                  final prev = legPts.last;
                  if ((prev.latitude - pt.latitude).abs() > 1e-6 ||
                      (prev.longitude - pt.longitude).abs() > 1e-6) {
                    legPts.add(pt);
                  }
                }
              }
            }
            if (invalid) break;
          }
          if (invalid) break;
        }
        if (invalid) continue;

        final lastPt = legPts.last;
        if ((lastPt.latitude - toPos.latitude).abs() > 1e-6 ||
            (lastPt.longitude - toPos.longitude).abs() > 1e-6) {
          legPts.add(toPos);
        }

        if (!_isValidNonTollRoadGeometry(
          legPts,
          localKm: edge.distanceKm,
          directKm: directKm,
        )) {
          continue;
        }

        final canonical = edge.fromNodeId == traversedFromId
            ? legPts
            : legPts.reversed.toList(growable: false);
        final immutable = List<LatLng>.unmodifiable(canonical);
        _memoryCache[edge.id] = immutable;
        out[edge.id] = immutable;
      }

      return out;
    } catch (_) {
      return const {};
    }
  }

  /// Mengambil geometri jalan nyata NON-TOL OSRM untuk SATU buah [RoadEdge]
  /// (dengan fallback arah balik untuk ruas satu arah di pusat kota Serang).
  Future<List<LatLng>?> fetchEdgeGeometry(
    RoadEdge edge, {
    Duration timeout = const Duration(seconds: 6),
  }) async {
    if (!enabled || edge.geometry.length < 2) return null;

    final existing = _memoryCache[edge.id];
    if (existing != null) return existing;
    if (_failedEdgeIds.contains(edge.id)) return null;

    final from = edge.geometry.first;
    final to = edge.geometry.last;
    final directKm = haversineDistanceKm(from, to);
    if (directKm < 0.25) return null;

    final via = _midAnchorForEdge(edge, reversed: false);

    final forward = await _requestSingleEdge(
      from: from,
      via: via,
      to: to,
      timeout: timeout,
    );
    if (forward != null &&
        _isValidNonTollRoadGeometry(
          forward,
          localKm: edge.distanceKm,
          directKm: directKm,
        )) {
      final immutable = List<LatLng>.unmodifiable(forward);
      _memoryCache[edge.id] = immutable;
      return immutable;
    }

    // Fallback arah balik untuk ruas satu arah di pusat kota Serang.
    final reverse = await _requestSingleEdge(
      from: to,
      via: via,
      to: from,
      timeout: timeout,
    );
    if (reverse != null) {
      final flipped = reverse.reversed.toList(growable: false);
      if (_isValidNonTollRoadGeometry(
        flipped,
        localKm: edge.distanceKm,
        directKm: directKm,
      )) {
        final immutable = List<LatLng>.unmodifiable(flipped);
        _memoryCache[edge.id] = immutable;
        return immutable;
      }
    }

    _failedEdgeIds.add(edge.id);
    return null;
  }

  Future<List<LatLng>?> _requestSingleEdge({
    required LatLng from,
    required LatLng? via,
    required LatLng to,
    required Duration timeout,
  }) async {
    final pts = <LatLng>[from, ?via, to];
    final coordSpec = pts
        .map(
          (p) =>
              '${p.longitude.toStringAsFixed(5)},${p.latitude.toStringAsFixed(5)}',
        )
        .join(';');

    final response = await _getOsrm(
      coordSpec: coordSpec,
      queryOptions:
          'overview=full&geometries=geojson&continue_straight=true&steps=true',
      timeout: timeout,
    );
    if (response == null || response.body.isEmpty) return null;

    try {
      final decoded = jsonDecode(response.body);
      if (decoded is! Map<String, dynamic> || decoded['code'] != 'Ok') {
        return null;
      }
      final routes = decoded['routes'];
      if (routes is! List || routes.isEmpty) return null;
      final first = routes.first;
      if (first is! Map<String, dynamic>) return null;

      final legs = first['legs'];
      if (legs is List) {
        for (final leg in legs) {
          if (leg is! Map<String, dynamic>) continue;
          final steps = leg['steps'];
          if (steps is! List) continue;
          for (final step in steps) {
            if (step is! Map<String, dynamic>) continue;
            final stepName = (step['name'] ?? '').toString().toLowerCase();
            final stepRef = (step['ref'] ?? '').toString().toLowerCase();
            if (_isTollRoadName(stepName) || _isTollRoadName(stepRef)) {
              return null;
            }
          }
        }
      }

      final geometry = first['geometry'];
      if (geometry is! Map<String, dynamic>) return null;
      final rawCoords = geometry['coordinates'];
      if (rawCoords is! List || rawCoords.length < 2) return null;

      final snapped = <LatLng>[from];
      for (final item in rawCoords) {
        if (item is List && item.length >= 2) {
          final lon = (item[0] as num?)?.toDouble();
          final lat = (item[1] as num?)?.toDouble();
          if (lat != null && lon != null) {
            final pt = LatLng(lat, lon);
            if (!SerangGeoBounds.contains(pt)) return null;
            final prev = snapped.last;
            if ((prev.latitude - pt.latitude).abs() > 1e-6 ||
                (prev.longitude - pt.longitude).abs() > 1e-6) {
              snapped.add(pt);
            }
          }
        }
      }
      final prevLast = snapped.last;
      if ((prevLast.latitude - to.latitude).abs() > 1e-6 ||
          (prevLast.longitude - to.longitude).abs() > 1e-6) {
        snapped.add(to);
      }

      return snapped.length >= 2 ? snapped : null;
    } catch (_) {
      return null;
    }
  }

  /// Mendeteksi nama/kode jalan tol (termasuk AH2 = Tol Jakarta-Merak di OSM)
  /// agar pengendara motor tidak pernah diarahkan masuk Jalan Tol.
  static bool _isTollRoadName(String name) {
    if (name.isEmpty) return false;
    return name.contains('jalan tol') ||
        name.contains('tol jakarta') ||
        name.contains('tol tangerang') ||
        name.contains('tol merak') ||
        name.contains('tol serang') ||
        name.contains('gerbang tol') ||
        name.contains('motorway') ||
        RegExp(r'\b(tol|ah2)\b').hasMatch(name);
  }

  /// Validasi anti-inflasi yang tetap ramah terhadap belokan jalan asli:
  /// menerima belokan jalan kota/pesisir/pegunungan yang wajar (`<= 1.38x-1.45x`),
  /// namun menolak loop satu arah ekstrem atau putar balik tajam.
  static bool _isValidNonTollRoadGeometry(
    List<LatLng> pts, {
    required double localKm,
    required double directKm,
  }) {
    if (pts.length < 2) return false;
    final snappedKm = RoadNetworkMap.computePolylineKm(pts);
    if (snappedKm <= 0.05) return false;

    final maxFactor = directKm < 1.5 ? 1.38 : 1.45;
    if (snappedKm > localKm * maxFactor) {
      return false;
    }
    if (directKm < 1.5 && snappedKm > directKm + 0.70) {
      return false;
    }
    if (hasSharpUturn(pts)) return false;
    return true;
  }

  /// Mendeteksi apakah sebuah polyline mengandung pembalikan arah tajam (U-turn > 158°)
  /// pada segmen panjang (>= 120 m) yang menandakan backtrack palsu.
  static bool hasSharpUturn(List<LatLng> pts) {
    if (pts.length < 3) return false;
    final filtered = <LatLng>[pts.first];
    for (int i = 1; i < pts.length; i++) {
      if (haversineDistanceKm(filtered.last, pts[i]) >= 0.12) {
        filtered.add(pts[i]);
      }
    }
    if (filtered.length < 3) return false;
    for (int i = 1; i < filtered.length - 1; i++) {
      final a = filtered[i - 1];
      final b = filtered[i];
      final c = filtered[i + 1];
      final b1 = bearingDegrees(a, b);
      final b2 = bearingDegrees(b, c);
      final delta = (((b2 - b1 + 540.0) % 360.0) - 180.0).abs();
      if (delta > 158.0) {
        return true;
      }
    }
    return false;
  }
}
