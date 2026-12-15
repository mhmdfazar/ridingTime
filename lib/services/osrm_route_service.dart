import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';

import '../models/road_network.dart';
import 'history_storage.dart';

/// Satu hasil rute geometri real-time untuk titik dinamis & lintas kota Pulau Jawa.
class DynamicOsrmPath {
  const DynamicOsrmPath({
    required this.points,
    required this.roadName,
    required this.distanceKm,
    required this.isJalanTikus,
    required this.snappedFrom,
    required this.snappedTo,
    this.durationSeconds = 0.0,
    this.originSnapDistanceMeters = 0.0,
    this.destinationSnapDistanceMeters = 0.0,
    this.usesTollRoad = false,
    this.isPrimaryArterial = false,
    this.stepRoadNames = const [],
    this.corridorLabel,
  });

  final List<LatLng> points;
  final String roadName;
  final double distanceKm;
  final bool isJalanTikus;
  final LatLng snappedFrom;
  final LatLng snappedTo;
  final double durationSeconds;
  final double originSnapDistanceMeters;
  final double destinationSnapDistanceMeters;
  final bool usesTollRoad;
  final bool isPrimaryArterial;
  final List<String> stepRoadNames;
  final String? corridorLabel;
}

/// Hasil lengkap permintaan rute dinamis OSRM beserta jarak snap ke jalan terdekat
/// (digunakan untuk mendeteksi tujuan di laut, gunung, atau area tanpa akses jalan).
class DynamicOsrmFetchResult {
  const DynamicOsrmFetchResult({
    required this.paths,
    required this.noRouteFound,
    required this.originOffRoadMeters,
    required this.destinationOffRoadMeters,
    this.snappedOrigin,
    this.snappedDestination,
  });

  static const DynamicOsrmFetchResult empty = DynamicOsrmFetchResult(
    paths: [],
    noRouteFound: false,
    originOffRoadMeters: 0.0,
    destinationOffRoadMeters: 0.0,
  );

  final List<DynamicOsrmPath> paths;
  final bool noRouteFound;
  final double originOffRoadMeters;
  final double destinationOffRoadMeters;
  final LatLng? snappedOrigin;
  final LatLng? snappedDestination;
}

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
  final Map<String, DynamicOsrmFetchResult> _dynamicCache =
      <String, DynamicOsrmFetchResult>{};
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

  /// Mengirim request ke OSRM (kompatibel penuh dengan CORS di Chrome/Web & Android).
  Future<http.Response?> _getOsrm({
    required String coordSpec,
    required String queryOptions,
    required Duration timeout,
    String profile = 'driving',
    String? baseUrlOverride,
  }) async {
    final httpClient = client ?? http.Client();
    final ownsClient = client == null;
    try {
      await _respectRateLimit();
      final base =
          baseUrlOverride ?? 'https://router.project-osrm.org/route/v1/$profile';
      final uri = Uri.parse('$base/$coordSpec?$queryOptions');
      final res = await httpClient
          .get(
            uri,
            headers: const <String, String>{'Accept': 'application/json'},
          )
          .timeout(timeout);
      return (res.statusCode == 200 || res.statusCode == 400) ? res : null;
    } catch (_) {
      return null;
    } finally {
      if (ownsClient) {
        httpClient.close();
      }
    }
  }

  /// Mengambil geometri rute jalan raya UTAMA NON-TOL untuk motor di seluruh Pulau Jawa
  /// (seperti Jalan Raya Serang–Jakarta, Jalan Pantura, Jalan Raya Bogor–Puncak–Cianjur–Bandung):
  /// - **Prioritas 1: Valhalla `motorcycle`** (`use_tolls: 0.0`, `use_highways: 1.0`, `use_trails: 0.0`,
  ///   `alternates: 2`) yang secara native memilih jalan arteri nasional non-tol seperti Google Maps Motor.
  /// - **Prioritas 2: OSRM `routed-car` dengan `exclude=motorway`** (tetap memilih jalan arteri
  ///   nasional non-tol, BUKAN jalan kampung sepeda!).
  /// - **Prioritas 3: OSRM `driving`** dipandu koridor arteri [arterialViaHints].
  /// - **Jalan Tikus (khusus saat [includeJalanTikus] aktif)**: permintaan khusus rute pintas lokal.
  Future<DynamicOsrmFetchResult> fetchDynamicPointToPointRoutes({
    required LatLng from,
    required LatLng to,
    required bool includeJalanTikus,
    List<LatLng> arterialViaHints = const [],
    Duration timeout = const Duration(seconds: 10),
  }) async {
    if (!enabled ||
        !SerangGeoBounds.isValidJavaCoord(from) ||
        !SerangGeoBounds.isValidJavaCoord(to)) {
      return DynamicOsrmFetchResult.empty;
    }

    final straightKm = haversineDistanceKm(from, to);
    final effectiveTimeout = straightKm > 240.0
        ? const Duration(seconds: 15)
        : timeout;
    final cacheKey =
        '${from.latitude.toStringAsFixed(4)},${from.longitude.toStringAsFixed(4)}->'
        '${to.latitude.toStringAsFixed(4)},${to.longitude.toStringAsFixed(4)}#$includeJalanTikus';
    final cachedDynamic = _dynamicCache[cacheKey];
    if (cachedDynamic != null && cachedDynamic.paths.isNotEmpty) {
      return cachedDynamic;
    }

    final coordSpec =
        '${from.longitude.toStringAsFixed(5)},${from.latitude.toStringAsFixed(5)};'
        '${to.longitude.toStringAsFixed(5)},${to.latitude.toStringAsFixed(5)}';

    final out = <DynamicOsrmPath>[];
    bool noRouteDetected = false;
    double bestOriginSnapM = 0.0;
    double bestDestSnapM = 0.0;
    LatLng? snappedOrigin;
    LatLng? snappedDestination;

    void absorbParsed(_ParsedOsrmBatch batch) {
      if (batch.noRoute) {
        noRouteDetected = true;
      }
      if (batch.paths.isNotEmpty) {
        final first = batch.paths.first;
        if (snappedDestination == null ||
            first.destinationSnapDistanceMeters < bestDestSnapM) {
          bestOriginSnapM = first.originSnapDistanceMeters;
          bestDestSnapM = first.destinationSnapDistanceMeters;
          snappedOrigin = first.snappedFrom;
          snappedDestination = first.snappedTo;
        }
        out.addAll(batch.paths);
      }
    }

    // 1. PRIORITAS UTAMA: Multi-koridor arteri nasional non-tol di seluruh Pulau Jawa
    // (simetris pergi-pulang: Pantura, Jalur Tengah Solo-Madiun, Jalur Selatan Bandung-Tasik,
    // Bogor-Puncak-Cianjur, & Purwakarta-Karawang) berjalan paralel via Valhalla `motorcycle`.
    final corridorPlans = buildJavaCorridorPlans(from, to);

    if (corridorPlans.isNotEmpty) {
      final planBatches = await Future.wait<_ParsedOsrmBatch>([
        for (final plan in corridorPlans)
          _fetchValhallaMotorcycle(
            from: from,
            to: to,
            viaPoints: plan.viaPoints,
            corridorLabel: plan.label,
            useHighways: 0.95,
            useTrails: 0.0,
            shortest: false,
            alternates: 0,
            isJalanTikus: false,
            timeout: effectiveTimeout,
          ),
      ]);
      for (final batch in planBatches) {
        absorbParsed(batch);
      }
    }

    // Jika rute jarak dekat/menengah (tanpa plan koridor makro) atau koridor makro kurang dari 2,
    // jalankan permintaan langsung Valhalla `motorcycle` dengan alternates.
    if (out.where((p) => !p.usesTollRoad && !p.isJalanTikus).length < 2) {
      final int requestedAlts = straightKm <= 260.0
          ? 2
          : (straightKm <= 460.0 ? 1 : 0);
      var valhallaMain = await _fetchValhallaMotorcycle(
        from: from,
        to: to,
        useHighways: 0.95,
        useTrails: 0.0,
        shortest: false,
        alternates: requestedAlts,
        isJalanTikus: false,
        timeout: effectiveTimeout,
      );
      if (valhallaMain.paths.isEmpty &&
          !valhallaMain.noRoute &&
          requestedAlts > 0) {
        valhallaMain = await _fetchValhallaMotorcycle(
          from: from,
          to: to,
          useHighways: 0.95,
          useTrails: 0.0,
          shortest: false,
          alternates: 0,
          isJalanTikus: false,
          timeout: effectiveTimeout,
        );
      }
      absorbParsed(valhallaMain);
    }

    // 2. FALLBACK ARTERI NON-TOL: OSRM `routed-car` dengan `exclude=motorway`
    final hasCleanNonTollMain = out.any(
      (p) => !p.usesTollRoad && !p.isJalanTikus,
    );
    if (!hasCleanNonTollMain) {
      final carNonTollRes = await _getOsrm(
        coordSpec: coordSpec,
        queryOptions:
            'overview=full&geometries=geojson&alternatives=true&steps=true&exclude=motorway',
        timeout: effectiveTimeout,
        baseUrlOverride:
            'https://routing.openstreetmap.de/routed-car/route/v1/driving',
      );
      if (carNonTollRes != null && carNonTollRes.body.isNotEmpty) {
        absorbParsed(
          _parseDynamicBatch(
            carNonTollRes.body,
            from: from,
            to: to,
            isJalanTikus: false,
            isPrimaryArterial: true,
            maxRoutes: 2,
          ),
        );
      }
    }

    // 3. FALLBACK TERAKHIR: Public OSRM `driving` dipandu koridor arteri non-tol (via-anchors)
    if (!out.any((p) => !p.usesTollRoad && !p.isJalanTikus)) {
      final guidedCoords = <LatLng>[
        from,
        ...arterialViaHints.take(4),
        to,
      ];
      final guidedSpec = guidedCoords
          .map(
            (p) =>
                '${p.longitude.toStringAsFixed(5)},${p.latitude.toStringAsFixed(5)}',
          )
          .join(';');
      final drivingRes = await _getOsrm(
        coordSpec: arterialViaHints.isNotEmpty ? guidedSpec : coordSpec,
        queryOptions:
            'overview=full&geometries=geojson&alternatives=true&steps=true&continue_straight=true',
        timeout: effectiveTimeout,
        profile: 'driving',
      );
      if (drivingRes != null && drivingRes.body.isNotEmpty) {
        absorbParsed(
          _parseDynamicBatch(
            drivingRes.body,
            from: from,
            to: to,
            isJalanTikus: false,
            isPrimaryArterial: true,
            maxRoutes: 2,
          ),
        );
      }
    }

    // 4. JALAN TIKUS KHUSUS MOTOR: HANYA dijalankan jika pengguna mengaktifkan sakelar Jalan Tikus!
    if (includeJalanTikus && straightKm <= 80.0) {
      final tikusValhalla = await _fetchValhallaMotorcycle(
        from: from,
        to: to,
        corridorLabel: 'Jalur Motor / Jalan Tikus',
        useHighways: 0.15,
        useTrails: 0.45,
        shortest: true,
        alternates: 0,
        isJalanTikus: true,
        timeout: effectiveTimeout,
      );
      if (tikusValhalla.paths.isNotEmpty) {
        absorbParsed(tikusValhalla);
      } else {
        final bikeRes = await _getOsrm(
          coordSpec: coordSpec,
          queryOptions: 'overview=full&geometries=geojson&steps=true',
          timeout: effectiveTimeout,
          baseUrlOverride:
              'https://routing.openstreetmap.de/routed-bike/route/v1/driving',
        );
        if (bikeRes != null && bikeRes.body.isNotEmpty) {
          absorbParsed(
            _parseDynamicBatch(
              bikeRes.body,
              from: from,
              to: to,
              isJalanTikus: true,
              isPrimaryArterial: false,
              maxRoutes: 1,
            ),
          );
        }
      }
    }

    // Urutkan koridor secara SIMETRIS (pergi & pulang konsisten!) berdasarkan skor seimbang
    // jarak nyata + waktu tempuh arteri — sehingga rute terpendek & paling masuk akal selalu #0.
    final nonToll = out.where((p) => !p.usesTollRoad).toList();
    final selectedPaths = List<DynamicOsrmPath>.from(
      nonToll.isNotEmpty ? nonToll : out,
    );

    double balancedScore(DynamicOsrmPath p) {
      final durMin = p.durationSeconds > 0
          ? p.durationSeconds / 60.0
          : (p.distanceKm / 48.0 * 60.0);
      return p.distanceKm * 0.72 + (durMin * 0.68) * 0.28;
    }

    selectedPaths.sort((a, b) {
      if (a.isJalanTikus != b.isJalanTikus) {
        return a.isJalanTikus ? 1 : -1;
      }
      return balancedScore(a).compareTo(balancedScore(b));
    });

    // Deduplikasi koridor yang benar-benar mirip (selisih jarak < 2% dan nama sama)
    final uniquePaths = <DynamicOsrmPath>[];
    for (final p in selectedPaths) {
      final duplicate = uniquePaths.any(
        (u) =>
            u.isJalanTikus == p.isJalanTikus &&
            (u.distanceKm - p.distanceKm).abs() <
                (p.distanceKm * 0.015).clamp(0.15, 4.0) &&
            (u.corridorLabel == p.corridorLabel || u.roadName == p.roadName),
      );
      if (!duplicate) {
        uniquePaths.add(p);
      }
    }

    final result = DynamicOsrmFetchResult(
      paths: List<DynamicOsrmPath>.unmodifiable(uniquePaths.take(3)),
      noRouteFound: uniquePaths.isEmpty && noRouteDetected,
      originOffRoadMeters: bestOriginSnapM,
      destinationOffRoadMeters: bestDestSnapM,
      snappedOrigin: snappedOrigin,
      snappedDestination: snappedDestination,
    );
    if (result.paths.isNotEmpty) {
      if (_dynamicCache.length >= 60) {
        _dynamicCache.remove(_dynamicCache.keys.first);
      }
      _dynamicCache[cacheKey] = result;
    }
    return result;
  }

  /// Menyusun 2–3 koridor arteri nasional non-tol yang nyata & simetris (berlaku dua arah
  /// pergi maupun pulang) untuk rute lintas kota/provinsi Pulau Jawa.
  static List<JavaCorridorPlan> buildJavaCorridorPlans(LatLng from, LatLng to) {
    final straightKm = haversineDistanceKm(from, to);
    if (straightKm < 28.0) return const [];

    final bool eastbound = to.longitude >= from.longitude;
    final LatLng west = eastbound ? from : to;
    final LatLng east = eastbound ? to : from;

    List<LatLng> orient(List<LatLng> westToEast) {
      final filtered = westToEast.where((via) {
        return haversineDistanceKm(from, via) > 12.0 &&
            haversineDistanceKm(to, via) > 12.0;
      }).toList();
      return eastbound ? filtered : filtered.reversed.toList();
    }

    const cikande = LatLng(-6.2045, 106.3640);
    const tangerang = LatLng(-6.1783, 106.6319);
    const bogor = LatLng(-6.5971, 106.8060);
    const cianjur = LatLng(-6.8168, 107.1425);
    const karawang = LatLng(-6.3020, 107.3020);
    const purwakarta = LatLng(-6.5569, 107.4433);
    const bandung = LatLng(-6.9025, 107.6188);
    const tasikmalaya = LatLng(-7.3274, 108.2207);
    const cirebon = LatLng(-6.7063, 108.5570);
    const purwokerto = LatLng(-7.4245, 109.2396);
    const semarang = LatLng(-6.9904, 110.4229);
    const yogya = LatLng(-7.7928, 110.3658);
    const solo = LatLng(-7.5695, 110.8282);
    const tuban = LatLng(-6.8976, 112.0649);
    const madiun = LatLng(-7.6298, 111.5239);

    final bool westIsBanten = west.longitude <= 106.48;
    final bool westIsJabodetabek =
        west.longitude > 106.48 && west.longitude <= 107.22;
    final bool eastIsJabodetabek =
        east.longitude > 106.48 && east.longitude <= 107.25 && east.latitude >= -6.72;
    final bool eastIsBandung =
        east.longitude > 107.22 && east.longitude <= 108.35 && east.latitude <= -6.68;
    final bool eastIsPanturaMid =
        east.longitude > 108.25 && east.longitude <= 111.15 && east.latitude >= -7.25;
    final bool eastIsJogjaSouth =
        east.longitude > 108.85 && east.longitude <= 111.35 && east.latitude < -7.25;
    final bool eastIsJatim = east.longitude > 111.35;

    final plans = <JavaCorridorPlan>[];

    // 1. Banten <-> Tangerang / Jakarta (kunci di Jl. Raya Serang-Jakarta, tidak turun ke Pandeglang!)
    if (westIsBanten && eastIsJabodetabek) {
      plans.add(
        JavaCorridorPlan(
          label: 'Jalur Utama Jl. Raya Serang–Jakarta',
          viaPoints: orient([cikande]),
        ),
      );
      plans.add(
        JavaCorridorPlan(
          label: 'Jalur Alternatif Tigaraksa–Parung',
          viaPoints: orient([const LatLng(-6.2620, 106.4840)]),
        ),
      );
      return plans;
    }

    // 2. Banten / Jabodetabek <-> Bandung / Priangan (SIMETRIS pergi & pulang!)
    if ((westIsBanten || westIsJabodetabek) && eastIsBandung) {
      plans.add(
        JavaCorridorPlan(
          label: 'Jalur Utama Bogor – Puncak – Cianjur',
          viaPoints: orient([
            if (westIsBanten) tangerang,
            bogor,
            cianjur,
          ]),
        ),
      );
      plans.add(
        JavaCorridorPlan(
          label: 'Jalur Alternatif Utara (Karawang – Purwakarta)',
          viaPoints: orient([
            if (westIsBanten) tangerang,
            karawang,
            purwakarta,
          ]),
        ),
      );
      return plans;
    }

    // 3. Banten / Jabodetabek <-> Yogyakarta / Solo / Jateng Selatan
    if ((westIsBanten || westIsJabodetabek) && eastIsJogjaSouth) {
      plans.add(
        JavaCorridorPlan(
          label: 'Jalur Pantura – Cirebon – Purwokerto',
          viaPoints: orient([
            if (westIsBanten) tangerang,
            karawang,
            cirebon,
            purwokerto,
          ]),
        ),
      );
      plans.add(
        JavaCorridorPlan(
          label: 'Jalur Selatan (Bandung – Tasikmalaya – Kebumen)',
          viaPoints: orient([
            if (westIsBanten) tangerang,
            bogor,
            bandung,
            tasikmalaya,
          ]),
        ),
      );
      plans.add(
        JavaCorridorPlan(
          label: 'Jalur Utara (Pantura – Semarang – Magelang)',
          viaPoints: orient([
            if (westIsBanten) tangerang,
            cirebon,
            semarang,
          ]),
        ),
      );
      return plans;
    }

    // 4. Banten / Jabodetabek / Jabar <-> Surabaya / Malang / Jawa Timur
    if (west.longitude <= 108.60 && eastIsJatim) {
      plans.add(
        JavaCorridorPlan(
          label: 'Jalur Utama Pantura (Cirebon – Semarang – Tuban)',
          viaPoints: orient([
            if (westIsBanten) tangerang,
            cirebon,
            semarang,
            tuban,
          ]),
        ),
      );
      plans.add(
        JavaCorridorPlan(
          label: 'Jalur Tengah (Semarang – Solo – Madiun – Mojokerto)',
          viaPoints: orient([
            if (westIsBanten) tangerang,
            cirebon,
            semarang,
            solo,
            madiun,
          ]),
        ),
      );
      plans.add(
        JavaCorridorPlan(
          label: 'Jalur Selatan (Bandung – Yogyakarta – Madiun)',
          viaPoints: orient([
            if (westIsBanten) tangerang,
            bandung,
            yogya,
            madiun,
          ]),
        ),
      );
      return plans;
    }

    // 5. Banten / Jabodetabek <-> Cirebon / Tegal / Semarang
    if ((westIsBanten || westIsJabodetabek) && eastIsPanturaMid) {
      plans.add(
        JavaCorridorPlan(
          label: 'Jalur Utama Pantura (Karawang – Cirebon)',
          viaPoints: orient([
            if (westIsBanten) tangerang,
            karawang,
            cirebon,
          ]),
        ),
      );
      plans.add(
        JavaCorridorPlan(
          label: 'Jalur Tengah (Bandung – Sumedang – Cirebon)',
          viaPoints: orient([
            if (westIsBanten) tangerang,
            bandung,
            cirebon,
          ]),
        ),
      );
      return plans;
    }

    // 6. Jateng / DIY <-> Jawa Timur (Semarang/Jogja <-> Surabaya/Malang)
    if (west.longitude > 108.60 && west.longitude <= 111.35 && eastIsJatim) {
      plans.add(
        JavaCorridorPlan(
          label: 'Jalur Pantura Utara (Kudus – Rembang – Tuban)',
          viaPoints: orient([const LatLng(-6.8048, 110.8405), tuban]),
        ),
      );
      plans.add(
        JavaCorridorPlan(
          label: 'Jalur Tengah (Solo – Ngawi – Madiun)',
          viaPoints: orient([solo, madiun]),
        ),
      );
      return plans;
    }

    return plans;
  }

  /// Memanggil mesin routing native **Valhalla `motorcycle`** (`valhalla1.openstreetmap.de`)
  /// melalui GET `?json=...` (bebas CORS preflight di Flutter Web, 100% gratis tanpa API Key).
  Future<_ParsedOsrmBatch> _fetchValhallaMotorcycle({
    required LatLng from,
    required LatLng to,
    List<LatLng> viaPoints = const [],
    String? corridorLabel,
    required double useHighways,
    required double useTrails,
    required bool shortest,
    required int alternates,
    required bool isJalanTikus,
    required Duration timeout,
  }) async {
    final httpClient = client ?? http.Client();
    final ownsClient = client == null;
    try {
      await _respectRateLimit();
      final payload = <String, dynamic>{
        'locations': [
          {
            'lat': double.parse(from.latitude.toStringAsFixed(6)),
            'lon': double.parse(from.longitude.toStringAsFixed(6)),
            'type': 'break',
          },
          for (final via in viaPoints)
            {
              'lat': double.parse(via.latitude.toStringAsFixed(6)),
              'lon': double.parse(via.longitude.toStringAsFixed(6)),
              'type': 'through',
            },
          {
            'lat': double.parse(to.latitude.toStringAsFixed(6)),
            'lon': double.parse(to.longitude.toStringAsFixed(6)),
            'type': 'break',
          },
        ],
        'costing': 'motorcycle',
        'costing_options': {
          'motorcycle': {
            'use_highways': useHighways,
            'use_tolls': 0.0,
            'use_trails': useTrails,
            'use_ferry': 0.0,
            'toll_booth_penalty': 50000,
            'toll_booth_cost': 50000,
            if (shortest) 'shortest': true,
          },
        },
        if (alternates > 0) 'alternates': alternates,
        'directions_options': {'units': 'kilometers'},
      };

      final encodedJson = Uri.encodeQueryComponent(jsonEncode(payload));
      final uri = Uri.parse(
        'https://valhalla1.openstreetmap.de/route?json=$encodedJson',
      );
      final res = await httpClient
          .get(uri, headers: const <String, String>{'Accept': 'application/json'})
          .timeout(timeout);
      if (res.body.isEmpty) {
        return const _ParsedOsrmBatch(paths: [], noRoute: false);
      }

      final decoded = jsonDecode(res.body);
      if (decoded is! Map<String, dynamic>) {
        return const _ParsedOsrmBatch(paths: [], noRoute: false);
      }
      if (res.statusCode != 200) {
        final errCode = (decoded['error_code'] as num?)?.toInt();
        // Valhalla 171 / 442 = No suitable edges / No path could be found (laut/terisolasi)
        final isNoRoute = errCode == 171 || errCode == 442 || errCode == 170;
        return _ParsedOsrmBatch(paths: const [], noRoute: isNoRoute);
      }

      final rawTrips = <Map<String, dynamic>>[];
      if (decoded['trip'] is Map<String, dynamic>) {
        rawTrips.add(decoded['trip'] as Map<String, dynamic>);
      }
      final alts = decoded['alternates'];
      if (alts is List) {
        for (final alt in alts) {
          if (alt is Map<String, dynamic> &&
              alt['trip'] is Map<String, dynamic>) {
            rawTrips.add(alt['trip'] as Map<String, dynamic>);
          }
        }
      }

      final parsed = <DynamicOsrmPath>[];
      for (int idx = 0; idx < rawTrips.length; idx++) {
        final trip = rawTrips[idx];
        final legs = trip['legs'];
        if (legs is! List || legs.isEmpty) continue;

        final pts = <LatLng>[];
        bool valid = true;
        final summary = trip['summary'] is Map<String, dynamic>
            ? trip['summary'] as Map<String, dynamic>
            : const <String, dynamic>{};
        bool usesToll = summary['has_toll'] == true;
        final durationSec = (summary['time'] as num?)?.toDouble() ?? 0.0;
        final stepNames = <String>[];

        for (final rawLeg in legs) {
          if (rawLeg is! Map<String, dynamic>) continue;
          final shape = (rawLeg['shape'] ?? '').toString();
          if (shape.isEmpty) continue;
          final decodedPts = decodePolyline6(shape);
          for (final pt in decodedPts) {
            if (!SerangGeoBounds.isValidJavaCoord(pt)) {
              valid = false;
              break;
            }
            if (pts.isEmpty ||
                (pts.last.latitude - pt.latitude).abs() > 1e-6 ||
                (pts.last.longitude - pt.longitude).abs() > 1e-6) {
              pts.add(pt);
            }
          }
          if (!valid) break;

          final maneuvers = rawLeg['maneuvers'];
          if (maneuvers is List) {
            for (final m in maneuvers) {
              if (m is! Map<String, dynamic>) continue;
              if (m['toll'] == true) {
                usesToll = true;
              }
              final sNames = m['street_names'];
              if (sNames is List) {
                for (final rawName in sNames) {
                  final clean = rawName.toString().trim();
                  if (clean.isEmpty) continue;
                  if (_isTollRoadName(clean.toLowerCase())) {
                    usesToll = true;
                  } else if (!stepNames.contains(clean)) {
                    stepNames.add(clean);
                  }
                }
              }
            }
          }
        }
        if (!valid || pts.length < 2) continue;

        final originGapM = haversineDistanceKm(from, pts.first) * 1000.0;
        final destGapM = haversineDistanceKm(to, pts.last) * 1000.0;
        if (originGapM <= 160.0 && originGapM > 2.0) {
          pts.insert(0, from);
        }
        if (destGapM <= 160.0 && destGapM > 2.0) {
          pts.add(to);
        }
        if (!SerangGeoBounds.isValidJavaPolyline(pts)) continue;

        final primaryRoad = stepNames.isNotEmpty
            ? stepNames.take(2).join(' · ')
            : (isJalanTikus
                  ? 'Jalur Motor / Jalan Tikus'
                  : 'Jalan Raya Arteri Pulau Jawa');

        parsed.add(
          DynamicOsrmPath(
            points: List<LatLng>.unmodifiable(pts),
            roadName: isJalanTikus
                ? 'Jalan Tikus via $primaryRoad'
                : primaryRoad,
            distanceKm: RoadNetworkMap.computePolylineKm(pts),
            durationSeconds: durationSec,
            isJalanTikus: isJalanTikus,
            snappedFrom: pts.first,
            snappedTo: pts.last,
            originSnapDistanceMeters: originGapM,
            destinationSnapDistanceMeters: destGapM,
            usesTollRoad: usesToll,
            isPrimaryArterial: !isJalanTikus && idx == 0,
            stepRoadNames: List<String>.unmodifiable(stepNames.take(12)),
            corridorLabel: corridorLabel,
          ),
        );
      }

      return _ParsedOsrmBatch(paths: parsed, noRoute: parsed.isEmpty);
    } catch (_) {
      return const _ParsedOsrmBatch(paths: [], noRoute: false);
    } finally {
      if (ownsClient) {
        httpClient.close();
      }
    }
  }

  /// Mendekode format polyline presisi 6 (`1e6`) standar Valhalla tanpa bitwise overflow.
  static List<LatLng> decodePolyline6(String encoded) {
    final pts = <LatLng>[];
    int index = 0;
    int lat = 0;
    int lon = 0;
    final len = encoded.length;

    while (index < len) {
      int result = 0;
      int shift = 0;
      int b;
      do {
        if (index >= len) return pts;
        b = encoded.codeUnitAt(index++) - 63;
        result |= (b & 0x1F) << shift;
        shift += 5;
      } while (b >= 0x20);
      final dLat = (result & 1) != 0 ? -((result >> 1) + 1) : (result >> 1);
      lat += dLat;

      result = 0;
      shift = 0;
      do {
        if (index >= len) return pts;
        b = encoded.codeUnitAt(index++) - 63;
        result |= (b & 0x1F) << shift;
        shift += 5;
      } while (b >= 0x20);
      final dLon = (result & 1) != 0 ? -((result >> 1) + 1) : (result >> 1);
      lon += dLon;

      pts.add(LatLng(lat / 1e6, lon / 1e6));
    }
    return pts;
  }

  _ParsedOsrmBatch _parseDynamicBatch(
    String rawBody, {
    required LatLng from,
    required LatLng to,
    required bool isJalanTikus,
    required bool isPrimaryArterial,
    required int maxRoutes,
  }) {
    try {
      final decoded = jsonDecode(rawBody);
      if (decoded is! Map<String, dynamic>) {
        return const _ParsedOsrmBatch(paths: [], noRoute: false);
      }
      final code = (decoded['code'] ?? '').toString();
      if (code == 'NoRoute' || code == 'NoSegment') {
        return const _ParsedOsrmBatch(paths: [], noRoute: true);
      }
      if (code != 'Ok') {
        return const _ParsedOsrmBatch(paths: [], noRoute: false);
      }

      double originSnapM = 0.0;
      double destSnapM = 0.0;

      final waypoints = decoded['waypoints'];
      if (waypoints is List && waypoints.length >= 2) {
        final wp0 = waypoints[0];
        final wp1 = waypoints[1];
        if (wp0 is Map<String, dynamic>) {
          originSnapM = (wp0['distance'] as num?)?.toDouble() ?? 0.0;
        }
        if (wp1 is Map<String, dynamic>) {
          destSnapM = (wp1['distance'] as num?)?.toDouble() ?? 0.0;
        }
      }

      final routes = decoded['routes'];
      if (routes is! List || routes.isEmpty) {
        return const _ParsedOsrmBatch(paths: [], noRoute: true);
      }

      final parsed = <DynamicOsrmPath>[];
      for (final rawRoute in routes.take(maxRoutes)) {
        if (rawRoute is! Map<String, dynamic>) continue;
        final geom = rawRoute['geometry'];
        if (geom is! Map<String, dynamic>) continue;
        final rawCoords = geom['coordinates'];
        if (rawCoords is! List || rawCoords.length < 2) continue;

        final pts = <LatLng>[];
        bool valid = true;
        for (final item in rawCoords) {
          if (item is List && item.length >= 2) {
            final lon = (item[0] as num?)?.toDouble();
            final lat = (item[1] as num?)?.toDouble();
            if (lat == null || lon == null) continue;
            final pt = LatLng(lat, lon);
            if (!SerangGeoBounds.isValidJavaCoord(pt)) {
              valid = false;
              break;
            }
            if (pts.isEmpty) {
              pts.add(pt);
            } else {
              final prev = pts.last;
              if ((prev.latitude - pt.latitude).abs() > 1e-6 ||
                  (prev.longitude - pt.longitude).abs() > 1e-6) {
                pts.add(pt);
              }
            }
          }
        }
        if (!valid || pts.length < 2) continue;

        // Hitung ulang jarak snap aktual ke ujung jalan (jika OSRM tidak mengirim distance)
        final actualOriginGapM = haversineDistanceKm(from, pts.first) * 1000.0;
        final actualDestGapM = haversineDistanceKm(to, pts.last) * 1000.0;
        final effOriginSnapM =
            originSnapM > 0 ? originSnapM : actualOriginGapM;
        final effDestSnapM = destSnapM > 0 ? destSnapM : actualDestGapM;

        // Hanya sambungkan langsung ujung jalan ke koordinat jika jaraknya sangat dekat (<= 160 m);
        // jika > 160 m (area laut/gunung/non-jalan), biarkan polyline jalan berhenti TEPAT di jalan!
        if (effOriginSnapM <= 160.0 && actualOriginGapM > 2.0) {
          pts.insert(0, from);
        }
        if (effDestSnapM <= 160.0 && actualDestGapM > 2.0) {
          pts.add(to);
        }

        if (!SerangGeoBounds.isValidJavaPolyline(pts)) continue;

        String bestName = isJalanTikus
            ? 'Jalur Motor / Jalan Tikus'
            : 'Jalan Raya Pulau Jawa';
        bool usesToll = false;
        final stepNames = <String>[];

        final legs = rawRoute['legs'];
        if (legs is List && legs.isNotEmpty) {
          final firstLeg = legs.first;
          if (firstLeg is Map<String, dynamic>) {
            final summary = (firstLeg['summary'] ?? '').toString().trim();
            if (summary.isNotEmpty) {
              if (_isTollRoadName(summary.toLowerCase())) {
                usesToll = true;
              } else {
                bestName = isJalanTikus
                    ? 'Jalan Tikus via $summary'
                    : summary;
              }
            }
            final steps = firstLeg['steps'];
            if (steps is List) {
              for (final step in steps) {
                if (step is! Map<String, dynamic>) continue;
                final sName = (step['name'] ?? '').toString().trim();
                final sRef = (step['ref'] ?? '').toString().trim();
                if (_isTollRoadName(sName.toLowerCase()) ||
                    _isTollRoadName(sRef.toLowerCase())) {
                  usesToll = true;
                }
                if (sName.isNotEmpty &&
                    !_isTollRoadName(sName.toLowerCase()) &&
                    !stepNames.contains(sName)) {
                  stepNames.add(sName);
                }
              }
            }
          }
        }

        final durationSec = (rawRoute['duration'] as num?)?.toDouble() ?? 0.0;
        parsed.add(
          DynamicOsrmPath(
            points: List<LatLng>.unmodifiable(pts),
            roadName: bestName,
            distanceKm: RoadNetworkMap.computePolylineKm(pts),
            durationSeconds: durationSec,
            isJalanTikus: isJalanTikus,
            snappedFrom: pts.first,
            snappedTo: pts.last,
            originSnapDistanceMeters: effOriginSnapM,
            destinationSnapDistanceMeters: effDestSnapM,
            usesTollRoad: usesToll,
            isPrimaryArterial: isPrimaryArterial && parsed.isEmpty,
            stepRoadNames: List<String>.unmodifiable(stepNames.take(12)),
          ),
        );
      }

      return _ParsedOsrmBatch(
        paths: parsed,
        noRoute: parsed.isEmpty,
      );
    } catch (_) {
      return const _ParsedOsrmBatch(paths: [], noRoute: false);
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
                  if (!SerangGeoBounds.isValidJavaCoord(pt)) {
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
            if (!SerangGeoBounds.isValidJavaCoord(pt)) return null;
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

    final maxFactor = directKm >= 8.0
        ? 1.85
        : (directKm < 1.5 ? 1.38 : 1.48);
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

class JavaCorridorPlan {
  const JavaCorridorPlan({
    required this.label,
    required this.viaPoints,
  });

  final String label;
  final List<LatLng> viaPoints;
}

class _ParsedOsrmBatch {
  const _ParsedOsrmBatch({
    required this.paths,
    required this.noRoute,
  });

  final List<DynamicOsrmPath> paths;
  final bool noRoute;
}
