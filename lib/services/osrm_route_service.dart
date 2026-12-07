import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';

/// Layanan konversi urutan simpul hasil Algoritma A* menjadi geometri jalan raya
/// nyata yang melengkung halus menggunakan OSRM Public Routing API (GeoJSON).
///
/// Jika perangkat offline, timeout, atau berada di lingkungan pengujian unit/widget,
/// layanan mengembalikan `null` sehingga aplikasi otomatis menggunakan fallback
/// kurva halus **Catmull-Rom Spline** dari graf Serang.
class OsrmRouteService {
  OsrmRouteService({
    this.client,
    this.enabled = true,
  });

  final http.Client? client;
  final bool enabled;

  static final Map<String, List<LatLng>> _memoryCache =
      <String, List<LatLng>>{};

  /// Mengambil geometri jalan raya asli dari OSRM berdasarkan urutan koordinat
  /// [waypoints] hasil pencarian A*.
  Future<List<LatLng>?> fetchRealRoadGeometry(
    List<LatLng> waypoints, {
    Duration timeout = const Duration(seconds: 7),
  }) async {
    if (!enabled || waypoints.length < 2) return null;

    // Batasi maksimal 22 waypoint agar URL OSRM publik tetap ringan dan cepat.
    final sampled = _subsampleWaypoints(waypoints, maxPoints: 22);
    final coordSpec = sampled
        .map(
          (p) =>
              '${p.longitude.toStringAsFixed(5)},${p.latitude.toStringAsFixed(5)}',
        )
        .join(';');

    final cached = _memoryCache[coordSpec];
    if (cached != null && cached.length >= 2) {
      return cached;
    }

    final uri = Uri.parse(
      'https://router.project-osrm.org/route/v1/driving/$coordSpec'
      '?overview=full&geometries=geojson&continue_straight=false',
    );

    final httpClient = client ?? http.Client();
    final ownsClient = client == null;
    try {
      final response = await httpClient
          .get(
            uri,
            headers: const <String, String>{
              'Accept': 'application/json',
            },
          )
          .timeout(timeout);

      if (response.statusCode != 200 || response.body.isEmpty) {
        return null;
      }

      final decoded = jsonDecode(response.body);
      if (decoded is! Map<String, dynamic>) return null;
      if (decoded['code'] != 'Ok') return null;

      final routes = decoded['routes'];
      if (routes is! List || routes.isEmpty) return null;
      final firstRoute = routes.first;
      if (firstRoute is! Map<String, dynamic>) return null;

      final geometry = firstRoute['geometry'];
      if (geometry is! Map<String, dynamic>) return null;
      final rawCoords = geometry['coordinates'];
      if (rawCoords is! List || rawCoords.length < 2) return null;

      final snapped = <LatLng>[];
      for (final item in rawCoords) {
        if (item is List && item.length >= 2) {
          final lon = (item[0] as num?)?.toDouble();
          final lat = (item[1] as num?)?.toDouble();
          if (lat != null && lon != null) {
            snapped.add(LatLng(lat, lon));
          }
        }
      }

      if (snapped.length < 2) return null;

      if (_memoryCache.length > 48) {
        _memoryCache.remove(_memoryCache.keys.first);
      }
      _memoryCache[coordSpec] = List<LatLng>.unmodifiable(snapped);
      return _memoryCache[coordSpec];
    } catch (_) {
      return null;
    } finally {
      if (ownsClient) {
        httpClient.close();
      }
    }
  }

  List<LatLng> _subsampleWaypoints(
    List<LatLng> pts, {
    required int maxPoints,
  }) {
    if (pts.length <= maxPoints) return pts;
    final out = <LatLng>[pts.first];
    final interiorTarget = maxPoints - 2;
    for (int i = 1; i <= interiorTarget; i++) {
      final idx = ((i * (pts.length - 1)) / (interiorTarget + 1)).round().clamp(
        1,
        pts.length - 2,
      );
      if (out.last != pts[idx]) {
        out.add(pts[idx]);
      }
    }
    out.add(pts.last);
    return out;
  }
}
