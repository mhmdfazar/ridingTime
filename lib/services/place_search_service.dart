import 'dart:convert';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import '../models/road_network.dart';
import '../models/waypoint.dart';

/// Hasil pencarian lokasi real-time di wilayah Pulau Jawa, DKI Jakarta, Banten,
/// serta perairan & pegunungan sekitarnya.
@immutable
class PlaceSearchResult {
  const PlaceSearchResult({
    required this.id,
    required this.name,
    required this.subtitle,
    required this.position,
    required this.category,
    required this.categoryBadge,
    required this.source,
    this.keywords = '',
  });

  final String id;
  final String name;
  final String subtitle;
  final LatLng position;
  final WaypointCategory category;
  final String categoryBadge;
  final String source;
  final String keywords;

  IconData get icon {
    return switch (category) {
      WaypointCategory.hub => Icons.location_city_rounded,
      WaypointCategory.transit => Icons.train_rounded,
      WaypointCategory.commercial => Icons.storefront_rounded,
      WaypointCategory.business => Icons.apartment_rounded,
      WaypointCategory.logistics => Icons.local_shipping_rounded,
      WaypointCategory.park => Icons.terrain_rounded,
      WaypointCategory.campus => Icons.school_rounded,
      WaypointCategory.school => Icons.menu_book_rounded,
      WaypointCategory.hospital => Icons.local_hospital_rounded,
      WaypointCategory.road => Icons.add_road_rounded,
      WaypointCategory.residential => Icons.holiday_village_rounded,
      WaypointCategory.custom => Icons.location_on_rounded,
    };
  }

  Color get accentColor {
    return switch (category) {
      WaypointCategory.road => const Color(0xFF0369A1),
      WaypointCategory.residential => const Color(0xFF7C3AED),
      WaypointCategory.school => const Color(0xFF052659),
      WaypointCategory.campus => const Color(0xFF27187E),
      WaypointCategory.transit => const Color(0xFF014BAA),
      WaypointCategory.hospital => const Color(0xFFB91C1C),
      WaypointCategory.commercial => const Color(0xFFD97706),
      WaypointCategory.park => const Color(0xFF047857),
      WaypointCategory.business => const Color(0xFF1D4ED8),
      WaypointCategory.logistics => const Color(0xFF475569),
      WaypointCategory.hub => const Color(0xFF014BAA),
      WaypointCategory.custom => const Color(0xFF014BAA),
    };
  }

  /// Mengonversi hasil pencarian menjadi [Waypoint] yang siap dipakai
  /// sebagai Start State maupun Goal State pada peta dan mesin A*.
  Waypoint toWaypoint({required String nodeId}) {
    return Waypoint(
      id: 'wp_search_$id',
      name: name,
      district: subtitle.isNotEmpty ? subtitle : categoryBadge,
      nodeId: nodeId,
      position: position,
      category: category,
      trafficBadge: TrafficBadge.lancar,
      accentColor: accentColor,
      isCustomPin: true,
      showOnDefaultMap: false,
    );
  }
}

/// Layanan pencarian lokasi real-time lengkap ala Google Maps untuk seluruh
/// **Pulau Jawa, DKI Jakarta, dan Banten** (gratis tanpa API Key & ramah CORS Web/Mobile).
///
/// Menggabungkan 4 lapisan sumber secara paralel & cerdas:
/// 1. **Indeks Instan Lokal (0 ms)** untuk kampus/fakultas lokal Banten & Jawa (termasuk
///    `FIKES UNIBA`, `UNIBA`, `UNSERA`, `UNBAJA`, `Faletehan`, `UNTIRTA`, `UIN`, `UI`, `ITB`,
///    `UGM`, `UNDIP`, `ITS`), kecamatan/daerah, serta puncak gunung & laut.
/// 2. **ArcGIS World Geocoding** (basis data POI/kampus/gedung/alamat komersial global,
///    bebas CORS di Web, kelengkapan setara Google Maps/HERE).
/// 3. **Photon Komoot API** (OSM geocode cepat tanpa parameter `lang=id` yang tidak didukung).
/// 4. **Nominatim OpenStreetMap** (detail jalan, kelurahan, kampus, gunung, & laut Indonesia).
class PlaceSearchService {
  PlaceSearchService({
    this.client,
    this.enabled = true,
  });

  final http.Client? client;
  final bool enabled;

  final Map<String, List<PlaceSearchResult>> _cache =
      <String, List<PlaceSearchResult>>{};

  static const Map<String, String> _acronymExpansions = <String, String>{
    'fikes': 'fakultas ilmu kesehatan',
    'uniba': 'universitas bina bangsa serang',
    'unpam': 'universitas pamulang',
    'unsera': 'universitas serang raya',
    'unbaja': 'universitas banten jaya',
    'untirta': 'universitas sultan ageng tirtayasa',
    'upg': 'universitas primagraha serang',
    'uin': 'uin sultan maulana hasanuddin banten',
    'faletehan': 'universitas faletehan serang',
    'poltekkes': 'poltekkes kemenkes banten',
    'umt': 'universitas muhammadiyah tangerang',
    'unis': 'universitas islam syekh yusuf tangerang',
    'unma': 'universitas mathlaul anwar banten',
    'upj': 'universitas pembangunan jaya bintaro',
    'uph': 'universitas pelita harapan karawaci',
    'umn': 'universitas multimedia nusantara serpong',
    'binus': 'universitas bina nusantara',
    'stan': 'politeknik keuangan negara stan bintaro',
    'unj': 'universitas negeri jakarta',
    'umj': 'universitas muhammadiyah jakarta',
    'unindra': 'universitas indraprasta pgri',
    'untar': 'universitas tarumanagara jakarta',
    'trisakti': 'universitas trisakti jakarta',
    'ubl': 'universitas budi luhur jakarta',
    'gunadarma': 'universitas gunadarma depok',
    'unsika': 'universitas singaperbangsa karawang',
    'unpak': 'universitas pakuan bogor',
    'telu': 'telkom university bandung',
    'telkom': 'telkom university bandung',
    'unisba': 'universitas islam bandung',
    'unpas': 'universitas pasundan bandung',
    'unpar': 'universitas katolik parahyangan bandung',
    'polban': 'politeknik negeri bandung',
    'unsoed': 'universitas jenderal soedirman purwokerto',
    'unnes': 'universitas negeri semarang',
    'ums': 'universitas muhammadiyah surakarta',
    'umy': 'universitas muhammadiyah yogyakarta',
    'uii': 'universitas islam indonesia yogyakarta',
    'uad': 'universitas ahmad dahlan yogyakarta',
    'unesa': 'universitas negeri surabaya',
    'umm': 'universitas muhammadiyah malang',
    'unej': 'universitas jember',
    'ubsi': 'universitas bina sarana informatika',
    'bsi': 'universitas bina sarana informatika',
    'fkip': 'fakultas keguruan dan ilmu pendidikan',
    'feb': 'fakultas ekonomi dan bisnis',
    'fisip': 'fakultas ilmu sosial dan politik',
    'alun2': 'alun alun',
    'mos': 'mall of serang',
    'kp3b': 'kawasan pusat pemerintahan provinsi banten',
    'rsud': 'rumah sakit umum daerah',
    'rsup': 'rumah sakit umum pusat',
    'ui': 'universitas indonesia depok',
    'itb': 'institut teknologi bandung',
    'ugm': 'universitas gadjah mada yogyakarta',
    'undip': 'universitas diponegoro semarang',
    'its': 'institut teknologi sepuluh nopember surabaya',
    'unair': 'universitas airlangga surabaya',
    'unpad': 'universitas padjadjaran bandung',
    'ipb': 'institut pertanian bogor',
    'upi': 'universitas pendidikan indonesia bandung',
    'uny': 'universitas negeri yogyakarta',
    'uns': 'universitas sebelas maret surakarta',
    'ub': 'universitas brawijaya malang',
  };

  /// Mendeteksi koordinat langsung (`-6.3445, 106.7373`) atau tautan Google Maps yang ditempel pengguna.
  static PlaceSearchResult? tryParseDirectCoordinate(String raw) {
    final trimmed = raw.trim();
    final match = RegExp(
      r'(-?\d{1,2}\.\d{3,})\s*,\s*(1\d{2}\.\d{3,})',
    ).firstMatch(trimmed);
    if (match == null) return null;
    final lat = double.tryParse(match.group(1)!);
    final lon = double.tryParse(match.group(2)!);
    if (lat == null || lon == null) return null;
    final pos = LatLng(lat, lon);
    if (!SerangGeoBounds.contains(pos)) return null;
    return PlaceSearchResult(
      id: 'coord_${lat.toStringAsFixed(5)}_${lon.toStringAsFixed(5)}',
      name: 'Titik Koordinat (${lat.toStringAsFixed(4)}, ${lon.toStringAsFixed(4)})',
      subtitle: 'Koordinat Langsung / Tautan Google Maps',
      position: pos,
      category: WaypointCategory.custom,
      categoryBadge: 'Koordinat GPS',
      source: 'coord',
    );
  }

  /// Mengembalikan ekspansi kueri jika pengguna mengetik singkatan kampus/fakultas/daerah Indonesia.
  static String expandIndonesianQuery(String raw) {
    final cleaned = raw
        .trim()
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9\s]'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ');
    if (cleaned.isEmpty) return '';
    final tokens = cleaned.split(' ');
    bool changed = false;
    final expanded = <String>[];
    for (final t in tokens) {
      final repl = _acronymExpansions[t];
      if (repl != null) {
        expanded.add(repl);
        changed = true;
      } else {
        expanded.add(t);
      }
    }
    return changed ? expanded.join(' ') : raw.trim();
  }

  /// Pencarian sinkron cepat (0 ms) terhadap koordinat langsung/tautan Google Maps serta
  /// katalog kampus, fakultas (FIKES UNIBA, UNPAM, dll.), daerah/kecamatan Banten & Jawa, gunung & laut.
  static List<PlaceSearchResult> searchInstantCatalog(String rawQuery) {
    final directCoord = tryParseDirectCoordinate(rawQuery);
    final normQ = _normalize(rawQuery);
    if (normQ.length < 2) {
      return directCoord != null ? [directCoord] : const [];
    }
    final expandedQ = _normalize(expandIndonesianQuery(rawQuery));
    final queryTokens = normQ
        .split(' ')
        .where((t) => t.isNotEmpty)
        .toList(growable: false);

    final scored = <(PlaceSearchResult item, int score)>[];
    for (final item in _instantJavaCatalog) {
      final nameNorm = _normalize(item.name);
      final subNorm = _normalize(item.subtitle);
      final kwNorm = _normalize(item.keywords);
      final fullHaystack = '$nameNorm $subNorm $kwNorm';

      int score = 0;
      if (nameNorm == normQ) {
        score = 120;
      } else if (nameNorm.startsWith(normQ)) {
        score = 100;
      } else if (nameNorm.contains(normQ) || kwNorm.contains(normQ)) {
        score = 88;
      } else if (expandedQ != normQ && fullHaystack.contains(expandedQ)) {
        score = 84;
      } else if (queryTokens.isNotEmpty &&
          queryTokens.every((tok) => fullHaystack.contains(tok))) {
        score = 76;
      }

      if (score > 0) {
        scored.add((item, score));
      }
    }

    scored.sort((a, b) => b.$2.compareTo(a.$2));
    final out = <PlaceSearchResult>[
      ?directCoord,
      ...scored.take(10).map((e) => e.$1),
    ];
    return out;
  }

  /// Mencari nama jalan, komplek/perumahan, kampung, fakultas/kampus (termasuk FIKES UNIBA),
  /// kecamatan/daerah, transportasi, fasilitas umum, hingga gunung & laut secara real-time.
  Future<List<PlaceSearchResult>> search(
    String rawQuery, {
    Duration timeout = const Duration(seconds: 7),
  }) async {
    final query = rawQuery.trim();
    if (query.length < 2) return const [];

    final normalizedKey = query.toLowerCase();
    final cached = _cache[normalizedKey];
    if (cached != null) return cached;

    final localMatches = searchInstantCatalog(query);
    if (!enabled) {
      return localMatches;
    }

    final expanded = expandIndonesianQuery(query);
    final queriesToRun = <String>[
      query,
      if (expanded.toLowerCase() != query.toLowerCase()) expanded,
    ];

    // Jalankan multi-provider secara paralel (ArcGIS Suggest+Find + Photon + Nominatim)
    // untuk kelengkapan & autocomplete prefix setara Google Maps di Web maupun Mobile.
    final futures = <Future<List<PlaceSearchResult>>>[
      _searchArcGisSuggest(query, timeout: timeout),
      for (final q in queriesToRun) ...[
        _searchArcGis(q, timeout: timeout),
        _searchPhoton(q, timeout: timeout),
      ],
      _searchNominatim(queriesToRun.last, timeout: timeout),
      if (queriesToRun.length > 1)
        _searchNominatim(queriesToRun.first, timeout: timeout),
    ];

    final batches = await Future.wait<List<PlaceSearchResult>>(futures);

    final merged = <PlaceSearchResult>[];
    final seenCoords = <LatLng>[];
    final seenNames = <String>{};

    void addUnique(PlaceSearchResult item) {
      if (!SerangGeoBounds.contains(item.position)) return;
      final normName = _normalize(item.name);
      final tooCloseSameName = seenNames.contains(normName) &&
          seenCoords.any((p) => haversineDistanceKm(p, item.position) < 0.25);
      if (tooCloseSameName) return;

      final exactCoordDup = seenCoords.any(
        (p) =>
            haversineDistanceKm(p, item.position) < 0.045 &&
            normName == _normalize(item.name),
      );
      if (exactCoordDup) return;

      seenNames.add(normName);
      seenCoords.add(item.position);
      merged.add(item);
    }

    // Prioritaskan kecocokan katalog instan (FIKES UNIBA, kampus lokal, gunung/laut) terlebih dahulu,
    // lalu gabungkan dengan seluruh hasil online real-time dari ArcGIS, Photon, & Nominatim.
    for (final item in localMatches) {
      addUnique(item);
    }
    for (final batch in batches) {
      for (final item in batch) {
        addUnique(item);
      }
    }

    final finalResults = List<PlaceSearchResult>.unmodifiable(merged.take(18));

    if (finalResults.isNotEmpty) {
      if (_cache.length >= 80) {
        _cache.remove(_cache.keys.first);
      }
      _cache[normalizedKey] = finalResults;
    }
    return finalResults;
  }

  Map<String, String> _requestHeaders({bool includeLang = false}) {
    return <String, String>{
      'Accept': 'application/json',
      if (includeLang && !kIsWeb) 'Accept-Language': 'id',
      // PENTING: Jangan kirim header User-Agent di Flutter Web (Chrome) karena memicu
      // CORS preflight error yang memblokir hasil pencarian.
      if (!kIsWeb) 'User-Agent': 'ridingTime-navigation/2.0 (Flutter)',
    };
  }

  /// Provider 1A: ArcGIS Suggest Autocomplete (`suggest` -> `magicKey`) untuk saran
  /// prefix/fuzzy POI ala Google Places Autocomplete (kampus, gedung, toko, jalan, daerah).
  Future<List<PlaceSearchResult>> _searchArcGisSuggest(
    String query, {
    required Duration timeout,
  }) async {
    final httpClient = client ?? http.Client();
    final ownsClient = client == null;
    try {
      final encoded = Uri.encodeQueryComponent(query);
      final suggestUri = Uri.parse(
        'https://geocode.arcgis.com/arcgis/rest/services/World/GeocodeServer/suggest'
        '?text=$encoded'
        '&location=106.1537,-6.1174'
        '&searchExtent=104.5,-9.5,115.5,-5.2'
        '&countryCode=IDN'
        '&maxSuggestions=6&f=json',
      );
      final res = await httpClient
          .get(suggestUri, headers: _requestHeaders())
          .timeout(timeout);
      if (res.statusCode != 200 || res.body.isEmpty) return const [];
      final decoded = jsonDecode(res.body);
      if (decoded is! Map<String, dynamic>) return const [];
      final suggestions = decoded['suggestions'];
      if (suggestions is! List || suggestions.isEmpty) return const [];

      final resolveFutures = <Future<PlaceSearchResult?>>[];
      for (final s in suggestions.take(5)) {
        if (s is! Map<String, dynamic>) continue;
        final text = (s['text'] ?? '').toString().trim();
        final magicKey = (s['magicKey'] ?? '').toString().trim();
        if (text.isEmpty || magicKey.isEmpty) continue;
        resolveFutures.add(
          _resolveArcGisMagicKey(
            httpClient,
            text: text,
            magicKey: magicKey,
            timeout: timeout,
          ),
        );
      }
      final resolved = await Future.wait<PlaceSearchResult?>(resolveFutures);
      return resolved.whereType<PlaceSearchResult>().toList(growable: false);
    } catch (_) {
      return const [];
    } finally {
      if (ownsClient) {
        httpClient.close();
      }
    }
  }

  Future<PlaceSearchResult?> _resolveArcGisMagicKey(
    http.Client httpClient, {
    required String text,
    required String magicKey,
    required Duration timeout,
  }) async {
    try {
      final uri = Uri.parse(
        'https://geocode.arcgis.com/arcgis/rest/services/World/GeocodeServer/findAddressCandidates'
        '?SingleLine=${Uri.encodeQueryComponent(text)}'
        '&magicKey=${Uri.encodeQueryComponent(magicKey)}'
        '&outFields=PlaceName,Place_addr,Type'
        '&maxLocations=1&f=json',
      );
      final res = await httpClient
          .get(uri, headers: _requestHeaders())
          .timeout(timeout);
      if (res.statusCode != 200 || res.body.isEmpty) return null;
      final decoded = jsonDecode(res.body);
      if (decoded is! Map<String, dynamic>) return null;
      final candidates = decoded['candidates'];
      if (candidates is! List || candidates.isEmpty) return null;
      final item = candidates.first;
      if (item is! Map<String, dynamic>) return null;
      final loc = item['location'];
      if (loc is! Map<String, dynamic>) return null;
      final lat = (loc['y'] as num?)?.toDouble();
      final lon = (loc['x'] as num?)?.toDouble();
      if (lat == null || lon == null) return null;
      final pos = LatLng(lat, lon);
      if (!SerangGeoBounds.contains(pos)) return null;

      final attrs = item['attributes'] is Map<String, dynamic>
          ? item['attributes'] as Map<String, dynamic>
          : const <String, dynamic>{};
      final placeName = (attrs['PlaceName'] ?? '').toString().trim();
      final placeAddr = (attrs['Place_addr'] ?? '').toString().trim();
      final placeType = (attrs['Type'] ?? '').toString().trim().toLowerCase();
      final name = placeName.isNotEmpty
          ? placeName
          : text.split(',').first.trim();
      final subtitle = placeAddr.isNotEmpty
          ? placeAddr
          : text.split(',').skip(1).map((e) => e.trim()).take(3).join(' · ');
      final (category, badge) = classifyPlace(
        name: name,
        subtitle: subtitle,
        osmKey: placeType,
        osmValue: placeType,
        placeType: placeType,
      );
      return PlaceSearchResult(
        id: 'ags_${lat.toStringAsFixed(4)}_${lon.toStringAsFixed(4)}',
        name: name,
        subtitle: subtitle.isNotEmpty ? subtitle : 'Pulau Jawa, Indonesia',
        position: pos,
        category: category,
        categoryBadge: badge,
        source: 'arcgis_suggest',
      );
    } catch (_) {
      return null;
    }
  }

  /// Provider 1B: ArcGIS World Geocoding (`findAddressCandidates`) — basis data POI komersial
  /// yang sangat lengkap untuk kampus, fakultas, gedung, perumahan, jalan, & daerah Indonesia.
  Future<List<PlaceSearchResult>> _searchArcGis(
    String query, {
    required Duration timeout,
  }) async {
    final httpClient = client ?? http.Client();
    final ownsClient = client == null;
    try {
      final encoded = Uri.encodeQueryComponent(query);
      final uri = Uri.parse(
        'https://geocode.arcgis.com/arcgis/rest/services/World/GeocodeServer/findAddressCandidates'
        '?SingleLine=$encoded'
        '&searchExtent=104.5,-9.5,115.5,-5.2'
        '&location=106.1537,-6.1174'
        '&sourceCountry=IDN'
        '&outFields=PlaceName,Place_addr,Type,City,Region,Subregion'
        '&maxLocations=12&f=json',
      );
      final res = await httpClient
          .get(uri, headers: _requestHeaders())
          .timeout(timeout);
      if (res.statusCode != 200 || res.body.isEmpty) return const [];

      final decoded = jsonDecode(res.body);
      if (decoded is! Map<String, dynamic>) return const [];
      final candidates = decoded['candidates'];
      if (candidates is! List) return const [];

      final out = <PlaceSearchResult>[];
      for (int i = 0; i < candidates.length; i++) {
        final item = candidates[i];
        if (item is! Map<String, dynamic>) continue;
        final loc = item['location'];
        if (loc is! Map<String, dynamic>) continue;
        final lat = (loc['y'] as num?)?.toDouble();
        final lon = (loc['x'] as num?)?.toDouble();
        if (lat == null || lon == null) continue;

        final pos = LatLng(lat, lon);
        if (!SerangGeoBounds.contains(pos)) continue;

        final attrs = item['attributes'] is Map<String, dynamic>
            ? item['attributes'] as Map<String, dynamic>
            : const <String, dynamic>{};
        final address = (item['address'] ?? '').toString().trim();
        final placeName = (attrs['PlaceName'] ?? '').toString().trim();
        final placeAddr = (attrs['Place_addr'] ?? '').toString().trim();
        final placeType = (attrs['Type'] ?? '').toString().trim().toLowerCase();

        final name = placeName.isNotEmpty
            ? placeName
            : address.split(',').first.trim();
        if (name.isEmpty) continue;

        String subtitle = placeAddr;
        if (subtitle.isEmpty) {
          final parts = address
              .split(',')
              .map((e) => e.trim())
              .where((e) => e.isNotEmpty && e.toLowerCase() != name.toLowerCase())
              .take(3)
              .toList();
          subtitle = parts.join(' · ');
        }

        final (category, badge) = classifyPlace(
          name: name,
          subtitle: subtitle,
          osmKey: placeType,
          osmValue: placeType,
          placeType: placeType,
        );

        out.add(
          PlaceSearchResult(
            id: 'ag_${i}_${lat.toStringAsFixed(4)}_${lon.toStringAsFixed(4)}',
            name: name,
            subtitle: subtitle.isNotEmpty ? subtitle : 'Pulau Jawa, Indonesia',
            position: pos,
            category: category,
            categoryBadge: badge,
            source: 'arcgis',
          ),
        );
      }
      return List<PlaceSearchResult>.unmodifiable(out);
    } catch (_) {
      return const [];
    } finally {
      if (ownsClient) {
        httpClient.close();
      }
    }
  }

  /// Provider 2: Photon Komoot API (tanpa parameter `lang=id` yang ditolak HTTP 400).
  Future<List<PlaceSearchResult>> _searchPhoton(
    String query, {
    required Duration timeout,
  }) async {
    final httpClient = client ?? http.Client();
    final ownsClient = client == null;
    try {
      final encoded = Uri.encodeQueryComponent(query);
      final uri = Uri.parse(
        'https://photon.komoot.io/api/?q=$encoded&lat=-6.1174&lon=106.1537&bbox=104.5,-9.5,115.5,-5.2&limit=12',
      );
      final res = await httpClient
          .get(uri, headers: _requestHeaders())
          .timeout(timeout);
      if (res.statusCode != 200 || res.body.isEmpty) return const [];

      final decoded = jsonDecode(res.body);
      if (decoded is! Map<String, dynamic>) return const [];
      final features = decoded['features'];
      if (features is! List) return const [];

      final out = <PlaceSearchResult>[];
      for (int i = 0; i < features.length; i++) {
        final feat = features[i];
        if (feat is! Map<String, dynamic>) continue;
        final geom = feat['geometry'];
        final props = feat['properties'];
        if (geom is! Map<String, dynamic> || props is! Map<String, dynamic>) {
          continue;
        }
        final coords = geom['coordinates'];
        if (coords is! List || coords.length < 2) continue;
        final lon = (coords[0] as num?)?.toDouble();
        final lat = (coords[1] as num?)?.toDouble();
        if (lat == null || lon == null) continue;

        final pos = LatLng(lat, lon);
        if (!SerangGeoBounds.contains(pos)) continue;

        final name = _pickNonEmpty([
          props['name']?.toString(),
          props['street']?.toString(),
          props['district']?.toString(),
          props['city']?.toString(),
        ]);
        if (name.isEmpty) continue;

        final subtitleParts = <String>[];
        for (final field in [
          props['street']?.toString(),
          props['locality']?.toString(),
          props['district']?.toString(),
          props['city']?.toString(),
          props['county']?.toString(),
          props['state']?.toString(),
        ]) {
          final clean = field?.trim() ?? '';
          if (clean.isNotEmpty &&
              clean.toLowerCase() != name.toLowerCase() &&
              !subtitleParts.any(
                (p) => p.toLowerCase() == clean.toLowerCase(),
              )) {
            subtitleParts.add(clean);
          }
        }
        final subtitle = subtitleParts.take(3).join(' · ');

        final osmKey = (props['osm_key'] ?? '').toString().toLowerCase();
        final osmValue = (props['osm_value'] ?? '').toString().toLowerCase();
        final osmType = (props['type'] ?? '').toString().toLowerCase();
        final (category, badge) = classifyPlace(
          name: name,
          subtitle: subtitle,
          osmKey: osmKey,
          osmValue: osmValue,
          placeType: osmType,
        );

        final osmId = props['osm_id']?.toString() ?? '${i}_${lat.hashCode}';
        out.add(
          PlaceSearchResult(
            id: 'ph_$osmId',
            name: name,
            subtitle: subtitle.isNotEmpty ? subtitle : 'Pulau Jawa, Indonesia',
            position: pos,
            category: category,
            categoryBadge: badge,
            source: 'photon',
          ),
        );
      }

      return List<PlaceSearchResult>.unmodifiable(out);
    } catch (_) {
      return const [];
    } finally {
      if (ownsClient) {
        httpClient.close();
      }
    }
  }

  /// Provider 3: Nominatim OpenStreetMap (bebas User-Agent di Web agar tidak gagal CORS).
  Future<List<PlaceSearchResult>> _searchNominatim(
    String query, {
    required Duration timeout,
  }) async {
    final httpClient = client ?? http.Client();
    final ownsClient = client == null;
    try {
      final encoded = Uri.encodeQueryComponent(query);
      final uri = Uri.parse(
        'https://nominatim.openstreetmap.org/search?format=json&countrycodes=id'
        '&viewbox=104.5,-5.2,115.5,-9.5&addressdetails=1&limit=12&q=$encoded',
      );
      final res = await httpClient
          .get(uri, headers: _requestHeaders(includeLang: true))
          .timeout(timeout);
      if (res.statusCode != 200 || res.body.isEmpty) return const [];

      final decoded = jsonDecode(res.body);
      if (decoded is! List) return const [];

      final out = <PlaceSearchResult>[];
      for (int i = 0; i < decoded.length; i++) {
        final item = decoded[i];
        if (item is! Map<String, dynamic>) continue;
        final lat = double.tryParse(item['lat']?.toString() ?? '');
        final lon = double.tryParse(item['lon']?.toString() ?? '');
        if (lat == null || lon == null) continue;

        final pos = LatLng(lat, lon);
        if (!SerangGeoBounds.contains(pos)) continue;

        final displayName = (item['display_name'] ?? '').toString().trim();
        final rawName = (item['name'] ?? '').toString().trim();
        final displayParts = displayName
            .split(',')
            .map((e) => e.trim())
            .where((e) => e.isNotEmpty)
            .toList();
        final name = rawName.isNotEmpty
            ? rawName
            : (displayParts.isNotEmpty ? displayParts.first : '');
        if (name.isEmpty) continue;

        final address = item['address'];
        final subtitleParts = <String>[];
        if (address is Map<String, dynamic>) {
          for (final key in [
            'road',
            'neighbourhood',
            'suburb',
            'village',
            'city_district',
            'city',
            'county',
            'state',
          ]) {
            final val = (address[key] ?? '').toString().trim();
            if (val.isNotEmpty &&
                val.toLowerCase() != name.toLowerCase() &&
                !subtitleParts.any((p) => p.toLowerCase() == val.toLowerCase())) {
              subtitleParts.add(val);
            }
          }
        }
        final subtitle = subtitleParts.isNotEmpty
            ? subtitleParts.take(3).join(' · ')
            : displayParts.skip(1).take(3).join(' · ');

        final osmClass = (item['class'] ?? '').toString().toLowerCase();
        final osmType = (item['type'] ?? '').toString().toLowerCase();
        final (category, badge) = classifyPlace(
          name: name,
          subtitle: subtitle,
          osmKey: osmClass,
          osmValue: osmType,
          placeType: osmType,
        );

        final placeId = item['place_id']?.toString() ?? '${i}_${lat.hashCode}';
        out.add(
          PlaceSearchResult(
            id: 'nm_$placeId',
            name: name,
            subtitle: subtitle.isNotEmpty ? subtitle : 'Pulau Jawa, Indonesia',
            position: pos,
            category: category,
            categoryBadge: badge,
            source: 'nominatim',
          ),
        );
      }

      return List<PlaceSearchResult>.unmodifiable(out);
    } catch (_) {
      return const [];
    } finally {
      if (ownsClient) {
        httpClient.close();
      }
    }
  }

  /// Mengklasifikasikan hasil pencarian ke kategori & badge otomatis
  /// (Jalan/Simpang, Perumahan/Komplek/Kampung, Sekolah/Kampus, Transportasi, Fasilitas Umum, Alam).
  static (WaypointCategory, String) classifyPlace({
    required String name,
    required String subtitle,
    String osmKey = '',
    String osmValue = '',
    String placeType = '',
  }) {
    final text = '${name.toLowerCase()} ${subtitle.toLowerCase()}';

    // 1. Transportasi (Terminal, Stasiun, Bandara, Pelabuhan)
    if (osmKey == 'railway' ||
        osmKey == 'aeroway' ||
        osmKey == 'public_transport' ||
        osmValue == 'bus_station' ||
        osmValue == 'ferry_terminal' ||
        osmValue == 'station' ||
        osmValue == 'aerodrome' ||
        placeType.contains('airport') ||
        placeType.contains('train') ||
        placeType.contains('bus station') ||
        text.contains('stasiun') ||
        text.contains('terminal') ||
        text.contains('bandara') ||
        text.contains('pelabuhan') ||
        text.contains('airport') ||
        text.contains('halte')) {
      return (WaypointCategory.transit, 'Transportasi');
    }

    // 2. Kampus / Fakultas / Perguruan Tinggi
    if (osmValue == 'university' ||
        osmValue == 'college' ||
        placeType.contains('college') ||
        placeType.contains('university') ||
        text.contains('universitas') ||
        text.contains('fakultas') ||
        text.contains('fikes') ||
        text.contains('uniba') ||
        text.contains('unpam') ||
        text.contains('pamulang') ||
        text.contains('unbaja') ||
        text.contains('faletehan') ||
        text.contains('primagraha') ||
        text.contains('stikes') ||
        text.contains('institut') ||
        text.contains('politeknik') ||
        text.contains('poltekkes') ||
        text.contains('kampus') ||
        text.contains('untirta') ||
        text.contains('unsera') ||
        text.contains('uin ') ||
        text.contains('itb') ||
        text.contains('ugm') ||
        text.contains('its ') ||
        text.contains('undip')) {
      return (WaypointCategory.campus, 'Kampus · Pendidikan');
    }

    // 3. Sekolah / Madrasah / Pesantren
    if (osmValue == 'school' ||
        osmValue == 'kindergarten' ||
        placeType.contains('school') ||
        RegExp(r'\b(sdn|sd|smpn|smp|sman|sma|smkn|smk|mts|man|sekolah|madrasah|pesantren)\b')
            .hasMatch(text)) {
      return (WaypointCategory.school, 'Sekolah · Pendidikan');
    }

    // 4. Kesehatan (Rumah Sakit, Klinik, Puskesmas)
    if (osmValue == 'hospital' ||
        osmValue == 'clinic' ||
        osmValue == 'pharmacy' ||
        osmKey == 'healthcare' ||
        placeType.contains('hospital') ||
        text.contains('rumah sakit') ||
        text.contains('rsud') ||
        text.contains('rsup') ||
        text.contains('rs ') ||
        text.contains('puskesmas') ||
        text.contains('klinik')) {
      return (WaypointCategory.hospital, 'Fasilitas Kesehatan');
    }

    // 5. Nama Jalan / Simpang
    if (osmKey == 'highway' ||
        placeType == 'street' ||
        placeType == 'streetname' ||
        placeType == 'streetint' ||
        RegExp(r'^(jl\.?|jalan|simpang|perempatan|bundaran|gang|gg\.?)\b')
            .hasMatch(name.toLowerCase())) {
      return (WaypointCategory.road, 'Nama Jalan / Simpang');
    }

    // 6. Komplek / Perumahan / Kampung / Cluster
    if (osmValue == 'residential' ||
        osmValue == 'neighbourhood' ||
        osmValue == 'quarter' ||
        osmValue == 'hamlet' ||
        RegExp(r'\b(perumahan|perum|komplek|kompleks|cluster|residence|villages?|kampung|kp\.?|griyas?|taman perum|puri|citra|bintaro|bsd)\b')
            .hasMatch(text)) {
      return (WaypointCategory.residential, 'Komplek / Perumahan');
    }

    // 7. Alam / Gunung / Laut / Pulau / Wisata / Alun-Alun
    if (osmKey == 'leisure' ||
        osmKey == 'tourism' ||
        osmKey == 'natural' ||
        osmValue == 'park' ||
        osmValue == 'peak' ||
        osmValue == 'volcano' ||
        placeType.contains('mountain') ||
        placeType.contains('water') ||
        placeType.contains('park') ||
        text.contains('alun-alun') ||
        text.contains('alun alun') ||
        text.contains('pantai') ||
        text.contains('gunung') ||
        text.contains('kawah') ||
        text.contains('laut') ||
        text.contains('selat') ||
        text.contains('samudra') ||
        text.contains('pulau') ||
        text.contains('taman') ||
        text.contains('wisata') ||
        text.contains('monas') ||
        text.contains('kebun raya')) {
      return (WaypointCategory.park, 'Wisata / Alam');
    }

    // 8. Komersial (Mall, Pasar, Plaza, Hotel)
    if (osmKey == 'shop' ||
        osmValue == 'mall' ||
        osmValue == 'marketplace' ||
        osmValue == 'supermarket' ||
        placeType.contains('shopping') ||
        text.contains('mall') ||
        text.contains('pasar') ||
        text.contains('plaza') ||
        text.contains('square')) {
      return (WaypointCategory.commercial, 'Pusat Belanja / Pasar');
    }

    // 9. Pemerintahan / Kantor / Kawasan Industri
    if (osmKey == 'office' ||
        osmValue == 'townhall' ||
        osmValue == 'government' ||
        text.contains('kantor') ||
        text.contains('pemkab') ||
        text.contains('pemkot') ||
        text.contains('balaikota') ||
        text.contains('kp3b') ||
        text.contains('gedung sate')) {
      return (WaypointCategory.business, 'Kantor / Fasilitas Umum');
    }

    // 10. Kota / Kecamatan / Kelurahan / Daerah
    if (osmKey == 'place' ||
        osmKey == 'boundary' ||
        placeType == 'city' ||
        placeType == 'county' ||
        placeType == 'locality' ||
        placeType == 'district' ||
        placeType == 'subregion' ||
        placeType == 'region') {
      return (WaypointCategory.hub, 'Daerah / Wilayah');
    }

    return (WaypointCategory.custom, 'Fasilitas Umum / Lokasi');
  }

  static String _normalize(String s) {
    return s
        .toLowerCase()
        .replaceAll('alun2', 'alun alun')
        .replaceAll('alun-alun', 'alun alun')
        .replaceAll(RegExp(r'[^a-z0-9\s]'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }

  static String _pickNonEmpty(List<String?> candidates) {
    for (final c in candidates) {
      final v = c?.trim() ?? '';
      if (v.isNotEmpty) return v;
    }
    return '';
  }

  /// Direktori instan lokal (tidak memenuhi peta default) untuk kampus/fakultas lokal Banten & Jawa
  /// (termasuk FIKES UNIBA, UNIBA, UNBAJA, Faletehan, UPG, Poltekkes, UI, ITB, UGM, dll.),
  /// kecamatan/daerah, serta titik gunung & laut untuk pengujian peringatan tanpa jalur.
  static const List<PlaceSearchResult> _instantJavaCatalog = [
    // --- KAMPUS & FAKULTAS SERANG / BANTEN ---
    PlaceSearchResult(
      id: 'cat_unpam_serang',
      name: 'Universitas Pamulang (UNPAM) Kampus Serang',
      subtitle: 'Jl. Raya Serang - Jakarta, Kalodran, Walantaka, Kota Serang, Banten',
      position: LatLng(-6.12020, 106.21550),
      category: WaypointCategory.campus,
      categoryBadge: 'Kampus · Pendidikan',
      source: 'catalog',
      keywords: 'unpam serang psdku kampus 4 universitas pamulang kalodran walantaka banten',
    ),
    PlaceSearchResult(
      id: 'cat_unpam_pusat',
      name: 'Universitas Pamulang (UNPAM) Kampus 1 Pusat',
      subtitle: 'Jl. Surya Kencana No. 1, Pamulang Barat, Tangerang Selatan, Banten',
      position: LatLng(-6.34450, 106.73730),
      category: WaypointCategory.campus,
      categoryBadge: 'Kampus · Pendidikan',
      source: 'catalog',
      keywords: 'unpam pusat kampus 1 universitas pamulang tangsel tangerang selatan surya kencana',
    ),
    PlaceSearchResult(
      id: 'cat_unpam_viktor',
      name: 'Universitas Pamulang (UNPAM) Kampus 2 Viktor',
      subtitle: 'Jl. Raya Puspiptek, Buaran, Pamulang, Tangerang Selatan, Banten',
      position: LatLng(-6.35500, 106.68800),
      category: WaypointCategory.campus,
      categoryBadge: 'Kampus · Pendidikan',
      source: 'catalog',
      keywords: 'unpam viktor kampus 2 universitas pamulang puspiptek buaran tangsel',
    ),
    PlaceSearchResult(
      id: 'cat_umt_tangerang',
      name: 'Universitas Muhammadiyah Tangerang (UMT)',
      subtitle: 'Jl. Perintis Kemerdekaan I No. 33, Cikokol, Kota Tangerang, Banten',
      position: LatLng(-6.18690, 106.63170),
      category: WaypointCategory.campus,
      categoryBadge: 'Kampus · Pendidikan',
      source: 'catalog',
      keywords: 'umt universitas muhammadiyah tangerang cikokol banten',
    ),
    PlaceSearchResult(
      id: 'cat_unis_tangerang',
      name: 'Universitas Islam Syekh-Yusuf (UNIS) Tangerang',
      subtitle: 'Jl. Maulana Yusuf No. 10, Babakan, Kota Tangerang, Banten',
      position: LatLng(-6.18520, 106.63480),
      category: WaypointCategory.campus,
      categoryBadge: 'Kampus · Pendidikan',
      source: 'catalog',
      keywords: 'unis universitas islam syekh yusuf tangerang babakan banten',
    ),
    PlaceSearchResult(
      id: 'cat_binus_alsut',
      name: 'BINUS University @Alam Sutera',
      subtitle: 'Jl. Jalur Sutera Barat Kav. 21, Alam Sutera, Kota Tangerang, Banten',
      position: LatLng(-6.22360, 106.64910),
      category: WaypointCategory.campus,
      categoryBadge: 'Kampus · Pendidikan',
      source: 'catalog',
      keywords: 'binus bina nusantara alam sutera tangerang banten',
    ),
    PlaceSearchResult(
      id: 'cat_pkn_stan',
      name: 'PKN STAN (Bintaro)',
      subtitle: 'Jl. Bintaro Utama Sektor 5, Pondok Aren, Tangerang Selatan, Banten',
      position: LatLng(-6.26620, 106.73270),
      category: WaypointCategory.campus,
      categoryBadge: 'Kampus · Pendidikan',
      source: 'catalog',
      keywords: 'pkn stan politeknik keuangan negara bintaro tangsel',
    ),
    PlaceSearchResult(
      id: 'cat_upj_bintaro',
      name: 'Universitas Pembangunan Jaya (UPJ)',
      subtitle: 'Jl. Cendrawasih Raya, Bintaro Jaya, Tangerang Selatan, Banten',
      position: LatLng(-6.29250, 106.72540),
      category: WaypointCategory.campus,
      categoryBadge: 'Kampus · Pendidikan',
      source: 'catalog',
      keywords: 'upj universitas pembangunan jaya bintaro tangsel',
    ),
    PlaceSearchResult(
      id: 'cat_fikes_uniba',
      name: 'FIKES UNIBA (Fakultas Ilmu Kesehatan Universitas Bina Bangsa)',
      subtitle: 'Jl. Raya Serang - Jakarta KM 03, Panancangan, Kota Serang, Banten',
      position: LatLng(-6.12057, 106.19100),
      category: WaypointCategory.campus,
      categoryBadge: 'Kampus · Fakultas Kesehatan',
      source: 'catalog',
      keywords: 'fikes uniba fakultas ilmu kesehatan universitas bina bangsa pakupatan panancangan serang',
    ),
    PlaceSearchResult(
      id: 'cat_fikes_uniba_bhayangkara',
      name: 'Gedung FIKES UNIBA · Kawasan Bhayangkara',
      subtitle: 'Jl. Bhayangkara, Cipocok Jaya, Kota Serang, Banten',
      position: LatLng(-6.12920, 106.17450),
      category: WaypointCategory.campus,
      categoryBadge: 'Kampus · Fakultas Kesehatan',
      source: 'catalog',
      keywords: 'fikes uniba bhayangkara cipocok jaya fakultas kesehatan bina bangsa',
    ),
    PlaceSearchResult(
      id: 'cat_uniba_utama',
      name: 'Universitas Bina Bangsa (UNIBA)',
      subtitle: 'Jl. Raya Serang - Jakarta KM 03 No. 1B, Panancangan, Kota Serang',
      position: LatLng(-6.12057, 106.19100),
      category: WaypointCategory.campus,
      categoryBadge: 'Kampus · Pendidikan',
      source: 'catalog',
      keywords: 'uniba universitas bina bangsa serang pakupatan panancangan fikes feb fkip fh',
    ),
    PlaceSearchResult(
      id: 'cat_unbaja_1',
      name: 'Universitas Banten Jaya (UNBAJA) Kampus 1',
      subtitle: 'Jl. Ciwaru Raya No. 73, Cipare, Kota Serang, Banten',
      position: LatLng(-6.11693, 106.15385),
      category: WaypointCategory.campus,
      categoryBadge: 'Kampus · Pendidikan',
      source: 'catalog',
      keywords: 'unbaja universitas banten jaya ciwaru cipare serang',
    ),
    PlaceSearchResult(
      id: 'cat_unbaja_2',
      name: 'Universitas Banten Jaya (UNBAJA) Kampus 2',
      subtitle: 'Jl. Syekh Nawawi Al-Bantani, Cipocok Jaya, Kota Serang',
      position: LatLng(-6.13550, 106.17750),
      category: WaypointCategory.campus,
      categoryBadge: 'Kampus · Pendidikan',
      source: 'catalog',
      keywords: 'unbaja kampus 2 universitas banten jaya cipocok serang',
    ),
    PlaceSearchResult(
      id: 'cat_faletehan',
      name: 'Universitas Faletehan (FIKES & Keperawatan)',
      subtitle: 'Jl. Raya Cilegon KM 06, Pelamunan, Kramatwatu, Kab. Serang',
      position: LatLng(-6.07371, 106.12446),
      category: WaypointCategory.campus,
      categoryBadge: 'Kampus · Fakultas Kesehatan',
      source: 'catalog',
      keywords: 'universitas faletehan fikes stikes keperawatan pelamunan kramatwatu serang',
    ),
    PlaceSearchResult(
      id: 'cat_upg',
      name: 'Universitas Primagraha (UPG)',
      subtitle: 'Jl. Trip Jamaksari No. 1A, Kaligandu, Kota Serang, Banten',
      position: LatLng(-6.11674, 106.17055),
      category: WaypointCategory.campus,
      categoryBadge: 'Kampus · Pendidikan',
      source: 'catalog',
      keywords: 'upg universitas primagraha kaligandu trip jamaksari serang',
    ),
    PlaceSearchResult(
      id: 'cat_poltekkes_banten',
      name: 'Poltekkes Kemenkes Banten',
      subtitle: 'Jl. Syekh Moh. Nawawi Albantani No. 12, Banjarsari, Kota Serang',
      position: LatLng(-6.13901, 106.19906),
      category: WaypointCategory.campus,
      categoryBadge: 'Kampus · Kesehatan',
      source: 'catalog',
      keywords: 'poltekkes kemenkes banten fikes kesehatan banjarsari cipocok serang',
    ),
    PlaceSearchResult(
      id: 'cat_untirta_pakupatan',
      name: 'UNTIRTA Kampus A Pakupatan',
      subtitle: 'Jl. Raya Jakarta KM 04, Panancangan, Kota Serang, Banten',
      position: LatLng(-6.12130, 106.19450),
      category: WaypointCategory.campus,
      categoryBadge: 'Kampus · Pendidikan',
      source: 'catalog',
      keywords: 'untirta pakupatan universitas sultan ageng tirtayasa serang fikes fk',
    ),
    PlaceSearchResult(
      id: 'cat_untirta_cilegon',
      name: 'UNTIRTA Fakultas Teknik (Cilegon)',
      subtitle: 'Jl. Jenderal Sudirman KM 03, Kota Cilegon, Banten',
      position: LatLng(-6.01940, 106.03320),
      category: WaypointCategory.campus,
      categoryBadge: 'Kampus · Pendidikan',
      source: 'catalog',
      keywords: 'untirta teknik ft cilegon universitas sultan ageng tirtayasa',
    ),
    PlaceSearchResult(
      id: 'cat_uin_ciceri',
      name: 'UIN SMH Banten Kampus 1 (Ciceri)',
      subtitle: 'Jl. Jenderal Sudirman No. 30, Ciceri, Kota Serang, Banten',
      position: LatLng(-6.12190, 106.16670),
      category: WaypointCategory.campus,
      categoryBadge: 'Kampus · Pendidikan',
      source: 'catalog',
      keywords: 'uin smh banten kampus 1 ciceri sultan maulana hasanuddin serang',
    ),
    PlaceSearchResult(
      id: 'cat_ut_serang',
      name: 'Universitas Terbuka (UT) Serang',
      subtitle: 'Jl. Raya Jakarta KM 07, Kalodran, Walantaka, Kota Serang',
      position: LatLng(-6.12280, 106.21080),
      category: WaypointCategory.campus,
      categoryBadge: 'Kampus · Pendidikan',
      source: 'catalog',
      keywords: 'ut serang universitas terbuka kalodran walantaka',
    ),
    PlaceSearchResult(
      id: 'cat_stikes_salsabila',
      name: 'STIKes Salsabila Serang',
      subtitle: 'Jl. Raya Serang - Pandeglang KM 06, Kemanisan, Curug, Kota Serang',
      position: LatLng(-6.16120, 106.15700),
      category: WaypointCategory.campus,
      categoryBadge: 'Kampus · Kesehatan',
      source: 'catalog',
      keywords: 'stikes salsabila serang kesehatan kebidanan farmasi curug',
    ),

    // --- KAMPUS BESAR PULAU JAWA ---
    PlaceSearchResult(
      id: 'cat_ui_depok',
      name: 'Universitas Indonesia (UI Depok)',
      subtitle: 'Kampus Baru UI, Beji, Kota Depok, Jawa Barat',
      position: LatLng(-6.36060, 106.82720),
      category: WaypointCategory.campus,
      categoryBadge: 'Kampus · Pendidikan',
      source: 'catalog',
      keywords: 'ui universitas indonesia depok fkm fk fikes kampus',
    ),
    PlaceSearchResult(
      id: 'cat_itb_bandung',
      name: 'Institut Teknologi Bandung (ITB)',
      subtitle: 'Jl. Ganesa No. 10, Coblong, Kota Bandung, Jawa Barat',
      position: LatLng(-6.89150, 107.61070),
      category: WaypointCategory.campus,
      categoryBadge: 'Kampus · Pendidikan',
      source: 'catalog',
      keywords: 'itb institut teknologi bandung ganesha coblong',
    ),
    PlaceSearchResult(
      id: 'cat_unpad_jatinangor',
      name: 'Universitas Padjadjaran (UNPAD Jatinangor)',
      subtitle: 'Jl. Raya Bandung Sumedang KM 21, Jatinangor, Sumedang, Jawa Barat',
      position: LatLng(-6.92610, 107.77470),
      category: WaypointCategory.campus,
      categoryBadge: 'Kampus · Pendidikan',
      source: 'catalog',
      keywords: 'unpad universitas padjadjaran jatinangor bandung sumedang',
    ),
    PlaceSearchResult(
      id: 'cat_ipb_dramaga',
      name: 'IPB University (Kampus Dramaga)',
      subtitle: 'Jl. Raya Dramaga, Kab. Bogor, Jawa Barat',
      position: LatLng(-6.55400, 106.72350),
      category: WaypointCategory.campus,
      categoryBadge: 'Kampus · Pendidikan',
      source: 'catalog',
      keywords: 'ipb institut pertanian bogor dramaga',
    ),
    PlaceSearchResult(
      id: 'cat_ugm_yogya',
      name: 'Universitas Gadjah Mada (UGM)',
      subtitle: 'Bulaksumur, Sleman, DI Yogyakarta',
      position: LatLng(-7.77130, 110.37750),
      category: WaypointCategory.campus,
      categoryBadge: 'Kampus · Pendidikan',
      source: 'catalog',
      keywords: 'ugm universitas gadjah mada yogyakarta jogja bulaksumur sleman',
    ),
    PlaceSearchResult(
      id: 'cat_undip_semarang',
      name: 'Universitas Diponegoro (UNDIP Tembalang)',
      subtitle: 'Jl. Prof. Soedarto, Tembalang, Kota Semarang, Jawa Tengah',
      position: LatLng(-7.05070, 110.43810),
      category: WaypointCategory.campus,
      categoryBadge: 'Kampus · Pendidikan',
      source: 'catalog',
      keywords: 'undip universitas diponegoro tembalang semarang',
    ),
    PlaceSearchResult(
      id: 'cat_its_surabaya',
      name: 'Institut Teknologi Sepuluh Nopember (ITS)',
      subtitle: 'Keputih, Sukolilo, Kota Surabaya, Jawa Timur',
      position: LatLng(-7.28230, 112.79490),
      category: WaypointCategory.campus,
      categoryBadge: 'Kampus · Pendidikan',
      source: 'catalog',
      keywords: 'its institut teknologi sepuluh nopember sukolilo surabaya',
    ),
    PlaceSearchResult(
      id: 'cat_ub_malang',
      name: 'Universitas Brawijaya (UB Malang)',
      subtitle: 'Jl. Veteran, Lowokwaru, Kota Malang, Jawa Timur',
      position: LatLng(-7.95250, 112.61390),
      category: WaypointCategory.campus,
      categoryBadge: 'Kampus · Pendidikan',
      source: 'catalog',
      keywords: 'ub universitas brawijaya malang fikes veteran',
    ),
    PlaceSearchResult(
      id: 'cat_uph_karawaci',
      name: 'Universitas Pelita Harapan (UPH Karawaci)',
      subtitle: 'Lippo Village, Karawaci, Tangerang, Banten',
      position: LatLng(-6.22860, 106.61050),
      category: WaypointCategory.campus,
      categoryBadge: 'Kampus · Pendidikan',
      source: 'catalog',
      keywords: 'uph universitas pelita harapan karawaci lippo tangerang',
    ),
    PlaceSearchResult(
      id: 'cat_umn_serpong',
      name: 'Universitas Multimedia Nusantara (UMN)',
      subtitle: 'Gading Serpong, Kelapa Dua, Tangerang, Banten',
      position: LatLng(-6.25640, 106.61840),
      category: WaypointCategory.campus,
      categoryBadge: 'Kampus · Pendidikan',
      source: 'catalog',
      keywords: 'umn universitas multimedia nusantara gading serpong tangerang',
    ),
    PlaceSearchResult(
      id: 'cat_unj_jakarta',
      name: 'Universitas Negeri Jakarta (UNJ)',
      subtitle: 'Jl. Rawamangun Muka, Pulo Gadung, Jakarta Timur, DKI Jakarta',
      position: LatLng(-6.19450, 106.87890),
      category: WaypointCategory.campus,
      categoryBadge: 'Kampus · Pendidikan',
      source: 'catalog',
      keywords: 'unj universitas negeri jakarta rawamangun',
    ),
    PlaceSearchResult(
      id: 'cat_trisakti_jakarta',
      name: 'Universitas Trisakti',
      subtitle: 'Jl. Kyai Tapa No. 1, Grogol, Jakarta Barat, DKI Jakarta',
      position: LatLng(-6.16840, 106.78910),
      category: WaypointCategory.campus,
      categoryBadge: 'Kampus · Pendidikan',
      source: 'catalog',
      keywords: 'trisakti universitas trisakti grogol jakarta barat',
    ),
    PlaceSearchResult(
      id: 'cat_untar_jakarta',
      name: 'Universitas Tarumanagara (UNTAR)',
      subtitle: 'Jl. Letjen S. Parman No. 1, Grogol, Jakarta Barat, DKI Jakarta',
      position: LatLng(-6.16950, 106.78920),
      category: WaypointCategory.campus,
      categoryBadge: 'Kampus · Pendidikan',
      source: 'catalog',
      keywords: 'untar universitas tarumanagara grogol jakarta barat',
    ),
    PlaceSearchResult(
      id: 'cat_gunadarma_depok',
      name: 'Universitas Gunadarma (Kampus D Margonda)',
      subtitle: 'Jl. Margonda Raya No. 100, Beji, Kota Depok, Jawa Barat',
      position: LatLng(-6.36860, 106.83330),
      category: WaypointCategory.campus,
      categoryBadge: 'Kampus · Pendidikan',
      source: 'catalog',
      keywords: 'gunadarma gundar margonda depok universitas',
    ),
    PlaceSearchResult(
      id: 'cat_telkom_bandung',
      name: 'Telkom University (Tel-U Bandung)',
      subtitle: 'Jl. Telekomunikasi No. 1, Bojongsoang, Kab. Bandung, Jawa Barat',
      position: LatLng(-6.97330, 107.63030),
      category: WaypointCategory.campus,
      categoryBadge: 'Kampus · Pendidikan',
      source: 'catalog',
      keywords: 'telkom university telu bojongsoang dayeuhkolot bandung',
    ),
    PlaceSearchResult(
      id: 'cat_upi_bandung',
      name: 'Universitas Pendidikan Indonesia (UPI Bandung)',
      subtitle: 'Jl. Dr. Setiabudi No. 229, Sukasari, Kota Bandung, Jawa Barat',
      position: LatLng(-6.86110, 107.59430),
      category: WaypointCategory.campus,
      categoryBadge: 'Kampus · Pendidikan',
      source: 'catalog',
      keywords: 'upi universitas pendidikan indonesia setiabudi bandung',
    ),
    PlaceSearchResult(
      id: 'cat_unsoed_purwokerto',
      name: 'Universitas Jenderal Soedirman (UNSOED)',
      subtitle: 'Jl. Prof. Dr. HR Boenyamin, Purwokerto Utara, Banyumas, Jawa Tengah',
      position: LatLng(-7.40830, 109.25440),
      category: WaypointCategory.campus,
      categoryBadge: 'Kampus · Pendidikan',
      source: 'catalog',
      keywords: 'unsoed universitas jenderal soedirman purwokerto banyumas',
    ),
    PlaceSearchResult(
      id: 'cat_unnes_semarang',
      name: 'Universitas Negeri Semarang (UNNES)',
      subtitle: 'Sekaran, Gunungpati, Kota Semarang, Jawa Tengah',
      position: LatLng(-7.05050, 110.39240),
      category: WaypointCategory.campus,
      categoryBadge: 'Kampus · Pendidikan',
      source: 'catalog',
      keywords: 'unnes universitas negeri semarang sekaran gunungpati',
    ),
    PlaceSearchResult(
      id: 'cat_uny_yogya',
      name: 'Universitas Negeri Yogyakarta (UNY)',
      subtitle: 'Jl. Colombo No. 1, Karangmalang, Sleman, DI Yogyakarta',
      position: LatLng(-7.77450, 110.38600),
      category: WaypointCategory.campus,
      categoryBadge: 'Kampus · Pendidikan',
      source: 'catalog',
      keywords: 'uny universitas negeri yogyakarta jogja karangmalang',
    ),
    PlaceSearchResult(
      id: 'cat_uns_solo',
      name: 'Universitas Sebelas Maret (UNS Surakarta)',
      subtitle: 'Jl. Ir. Sutami No. 36, Jebres, Kota Surakarta, Jawa Tengah',
      position: LatLng(-7.55940, 110.85650),
      category: WaypointCategory.campus,
      categoryBadge: 'Kampus · Pendidikan',
      source: 'catalog',
      keywords: 'uns universitas sebelas maret solo surakarta kentingan',
    ),
    PlaceSearchResult(
      id: 'cat_unair_surabaya',
      name: 'Universitas Airlangga (UNAIR Surabaya)',
      subtitle: 'Jl. Airlangga No. 4-6, Gubeng, Kota Surabaya, Jawa Timur',
      position: LatLng(-7.27220, 112.75860),
      category: WaypointCategory.campus,
      categoryBadge: 'Kampus · Pendidikan',
      source: 'catalog',
      keywords: 'unair universitas airlangga surabaya gubeng mulyorejo',
    ),

    // --- DAERAH / KECAMATAN / KOTA PENTING BANTEN & PULAU JAWA ---
    PlaceSearchResult(
      id: 'cat_pandeglang',
      name: 'Alun-Alun Pandeglang',
      subtitle: 'Kec. Pandeglang, Kab. Pandeglang, Banten',
      position: LatLng(-6.30840, 106.10660),
      category: WaypointCategory.hub,
      categoryBadge: 'Daerah / Wilayah',
      source: 'catalog',
      keywords: 'pandeglang alun alun banten kota',
    ),
    PlaceSearchResult(
      id: 'cat_rangkasbitung',
      name: 'Rangkasbitung (Kab. Lebak)',
      subtitle: 'Alun-Alun & Stasiun Rangkasbitung, Lebak, Banten',
      position: LatLng(-6.35320, 106.25040),
      category: WaypointCategory.hub,
      categoryBadge: 'Daerah / Wilayah',
      source: 'catalog',
      keywords: 'rangkasbitung lebak stasiun alun alun banten',
    ),
    PlaceSearchResult(
      id: 'cat_merak',
      name: 'Pelabuhan Merak',
      subtitle: 'Pulo Merak, Kota Cilegon, Banten',
      position: LatLng(-5.93090, 105.99770),
      category: WaypointCategory.transit,
      categoryBadge: 'Transportasi',
      source: 'catalog',
      keywords: 'pelabuhan merak pulo merak cilegon penyeberangan ferry',
    ),
    PlaceSearchResult(
      id: 'cat_bsd_serpong',
      name: 'BSD City · Serpong',
      subtitle: 'Tangerang Selatan, Banten',
      position: LatLng(-6.30160, 106.65250),
      category: WaypointCategory.hub,
      categoryBadge: 'Daerah / Wilayah',
      source: 'catalog',
      keywords: 'bsd city serpong tangsel tangerang selatan aeon ice',
    ),
    PlaceSearchResult(
      id: 'cat_tunjung_teja',
      name: 'Tunjung Teja',
      subtitle: 'Kec. Tunjung Teja, Kab. Serang, Banten',
      position: LatLng(-6.27920, 106.22480),
      category: WaypointCategory.hub,
      categoryBadge: 'Daerah / Wilayah',
      source: 'catalog',
      keywords: 'tunjung teja bojong menteng serang banten',
    ),
    PlaceSearchResult(
      id: 'cat_cikeusal',
      name: 'Cikeusal',
      subtitle: 'Kec. Cikeusal, Kab. Serang, Banten',
      position: LatLng(-6.24550, 106.26500),
      category: WaypointCategory.hub,
      categoryBadge: 'Daerah / Wilayah',
      source: 'catalog',
      keywords: 'cikeusal kab serang banten',
    ),
    PlaceSearchResult(
      id: 'cat_jawilan',
      name: 'Jawilan',
      subtitle: 'Kec. Jawilan, Kab. Serang, Banten',
      position: LatLng(-6.25820, 106.35400),
      category: WaypointCategory.hub,
      categoryBadge: 'Daerah / Wilayah',
      source: 'catalog',
      keywords: 'jawilan kopo kab serang banten',
    ),
    PlaceSearchResult(
      id: 'cat_padarincang',
      name: 'Padarincang',
      subtitle: 'Kec. Padarincang, Kab. Serang, Banten',
      position: LatLng(-6.20820, 105.96320),
      category: WaypointCategory.hub,
      categoryBadge: 'Daerah / Wilayah',
      source: 'catalog',
      keywords: 'padarincang ciomas rawa danau serang banten',
    ),
    PlaceSearchResult(
      id: 'cat_cinangka',
      name: 'Cinangka · Pantai Karang Bolong',
      subtitle: 'Kec. Cinangka, Kab. Serang, Banten',
      position: LatLng(-6.17850, 105.85480),
      category: WaypointCategory.park,
      categoryBadge: 'Wisata / Alam',
      source: 'catalog',
      keywords: 'cinangka karang bolong anyer carita serang',
    ),
    PlaceSearchResult(
      id: 'cat_pontang',
      name: 'Pontang · Tirtayasa',
      subtitle: 'Kec. Pontang, Kab. Serang, Banten',
      position: LatLng(-6.02820, 106.27120),
      category: WaypointCategory.hub,
      categoryBadge: 'Daerah / Wilayah',
      source: 'catalog',
      keywords: 'pontang tirtayasa tanara serang utara',
    ),
    PlaceSearchResult(
      id: 'cat_mancak',
      name: 'Mancak',
      subtitle: 'Kec. Mancak, Kab. Serang, Banten',
      position: LatLng(-6.09150, 106.02250),
      category: WaypointCategory.hub,
      categoryBadge: 'Daerah / Wilayah',
      source: 'catalog',
      keywords: 'mancak waringinkurung gunungsari serang',
    ),
    PlaceSearchResult(
      id: 'cat_soetta',
      name: 'Bandara Soekarno-Hatta (CGK)',
      subtitle: 'Tangerang, Banten · Bandara Internasional',
      position: LatLng(-6.12560, 106.65590),
      category: WaypointCategory.transit,
      categoryBadge: 'Transportasi',
      source: 'catalog',
      keywords: 'bandara soekarno hatta soetta cgk airport tangerang jakarta',
    ),
    PlaceSearchResult(
      id: 'cat_gambir',
      name: 'Stasiun Gambir',
      subtitle: 'Gambir, Jakarta Pusat, DKI Jakarta',
      position: LatLng(-6.17670, 106.83060),
      category: WaypointCategory.transit,
      categoryBadge: 'Transportasi',
      source: 'catalog',
      keywords: 'stasiun gambir kereta jakarta pusat monas',
    ),
    PlaceSearchResult(
      id: 'cat_sukabumi',
      name: 'Kota Sukabumi',
      subtitle: 'Cikole, Kota Sukabumi, Jawa Barat',
      position: LatLng(-6.92770, 106.93000),
      category: WaypointCategory.hub,
      categoryBadge: 'Daerah / Wilayah',
      source: 'catalog',
      keywords: 'sukabumi kota jawa barat cikole',
    ),
    PlaceSearchResult(
      id: 'cat_garut',
      name: 'Kota Garut',
      subtitle: 'Garut Kota, Kab. Garut, Jawa Barat',
      position: LatLng(-7.22790, 107.90870),
      category: WaypointCategory.hub,
      categoryBadge: 'Daerah / Wilayah',
      source: 'catalog',
      keywords: 'garut jawa barat alun alun',
    ),
    PlaceSearchResult(
      id: 'cat_tasikmalaya',
      name: 'Kota Tasikmalaya',
      subtitle: 'Cihideung, Kota Tasikmalaya, Jawa Barat',
      position: LatLng(-7.32740, 108.22070),
      category: WaypointCategory.hub,
      categoryBadge: 'Daerah / Wilayah',
      source: 'catalog',
      keywords: 'tasikmalaya tasik jawa barat',
    ),
    PlaceSearchResult(
      id: 'cat_purwokerto',
      name: 'Purwokerto (Banyumas)',
      subtitle: 'Alun-Alun Purwokerto, Banyumas, Jawa Tengah',
      position: LatLng(-7.42450, 109.23960),
      category: WaypointCategory.hub,
      categoryBadge: 'Daerah / Wilayah',
      source: 'catalog',
      keywords: 'purwokerto banyumas jawa tengah unsoed',
    ),
    PlaceSearchResult(
      id: 'cat_tegal',
      name: 'Kota Tegal',
      subtitle: 'Alun-Alun Tegal, Jawa Tengah',
      position: LatLng(-6.86940, 109.14020),
      category: WaypointCategory.hub,
      categoryBadge: 'Daerah / Wilayah',
      source: 'catalog',
      keywords: 'tegal brebes pantura jawa tengah',
    ),
    PlaceSearchResult(
      id: 'cat_pekalongan',
      name: 'Kota Pekalongan',
      subtitle: 'Pekalongan Barat, Jawa Tengah',
      position: LatLng(-6.88980, 109.67460),
      category: WaypointCategory.hub,
      categoryBadge: 'Daerah / Wilayah',
      source: 'catalog',
      keywords: 'pekalongan batang pantura jawa tengah',
    ),
    PlaceSearchResult(
      id: 'cat_banyuwangi',
      name: 'Banyuwangi (Ketapang)',
      subtitle: 'Kab. Banyuwangi, Jawa Timur',
      position: LatLng(-8.21920, 114.36910),
      category: WaypointCategory.hub,
      categoryBadge: 'Daerah / Wilayah',
      source: 'catalog',
      keywords: 'banyuwangi ketapang jawa timur ujung timur',
    ),

    // --- AREA LAUT, PULAU, & GUNUNG (TANPA JALUR MOTOR -> PERINGATAN + JALUR TITIK-TITIK) ---
    PlaceSearchResult(
      id: 'cat_laut_jawa',
      name: 'Laut Jawa (Perairan Utara)',
      subtitle: 'Perairan Laut Jawa · Area Tanpa Jalur Motor',
      position: LatLng(-5.55000, 106.45000),
      category: WaypointCategory.park,
      categoryBadge: 'Perairan / Laut',
      source: 'catalog',
      keywords: 'laut jawa perairan utara laut tengah laut',
    ),
    PlaceSearchResult(
      id: 'cat_selat_sunda',
      name: 'Selat Sunda (Perairan Barat Banten)',
      subtitle: 'Perairan Selat Sunda · Area Tanpa Jalur Motor',
      position: LatLng(-6.10000, 105.55000),
      category: WaypointCategory.park,
      categoryBadge: 'Perairan / Laut',
      source: 'catalog',
      keywords: 'selat sunda laut barat banten krakatau',
    ),
    PlaceSearchResult(
      id: 'cat_samudra_hindia',
      name: 'Samudra Hindia (Laut Selatan Jawa)',
      subtitle: 'Perairan Selatan Jawa · Area Tanpa Jalur Motor',
      position: LatLng(-8.35000, 109.50000),
      category: WaypointCategory.park,
      categoryBadge: 'Perairan / Laut',
      source: 'catalog',
      keywords: 'samudra hindia laut selatan jawa perairan',
    ),
    PlaceSearchResult(
      id: 'cat_pulau_tunda',
      name: 'Pulau Tunda (Kab. Serang)',
      subtitle: 'Perairan Utara Serang · Pulau Terpisah Laut',
      position: LatLng(-5.81400, 106.27600),
      category: WaypointCategory.park,
      categoryBadge: 'Pulau / Perairan',
      source: 'catalog',
      keywords: 'pulau tunda serang banten laut jawa wisata bahari',
    ),
    PlaceSearchResult(
      id: 'cat_pulau_panjang',
      name: 'Pulau Panjang (Bojonegara)',
      subtitle: 'Teluk Banten · Pulau Terpisah Laut',
      position: LatLng(-5.93200, 106.15300),
      category: WaypointCategory.park,
      categoryBadge: 'Pulau / Perairan',
      source: 'catalog',
      keywords: 'pulau panjang bojonegara serang banten laut',
    ),
    PlaceSearchResult(
      id: 'cat_gunung_karang',
      name: 'Puncak Gunung Karang',
      subtitle: 'Kab. Pandeglang, Banten · Jalur Pendakian (Non-Motor)',
      position: LatLng(-6.27000, 106.04190),
      category: WaypointCategory.park,
      categoryBadge: 'Gunung · Pendakian',
      source: 'catalog',
      keywords: 'gunung karang puncak pandeglang banten mendaki pendakian',
    ),
    PlaceSearchResult(
      id: 'cat_gunung_pulosari',
      name: 'Puncak Gunung Pulosari',
      subtitle: 'Kab. Pandeglang, Banten · Jalur Pendakian (Non-Motor)',
      position: LatLng(-6.34220, 105.97560),
      category: WaypointCategory.park,
      categoryBadge: 'Gunung · Pendakian',
      source: 'catalog',
      keywords: 'gunung pulosari kawah pandeglang banten pendakian',
    ),
    PlaceSearchResult(
      id: 'cat_gunung_gede',
      name: 'Puncak Gunung Gede Pangrango',
      subtitle: 'Cianjur / Bogor, Jawa Barat · Jalur Pendakian',
      position: LatLng(-6.78970, 106.98170),
      category: WaypointCategory.park,
      categoryBadge: 'Gunung · Pendakian',
      source: 'catalog',
      keywords: 'gunung gede pangrango puncak cianjur bogor pendakian',
    ),
    PlaceSearchResult(
      id: 'cat_gunung_merapi',
      name: 'Puncak Gunung Merapi',
      subtitle: 'Sleman / Boyolali, DIY · Jalur Pendakian (Non-Motor)',
      position: LatLng(-7.54070, 110.44570),
      category: WaypointCategory.park,
      categoryBadge: 'Gunung · Pendakian',
      source: 'catalog',
      keywords: 'gunung merapi puncak yogyakarta jogja sleman boyolali',
    ),
    PlaceSearchResult(
      id: 'cat_gunung_bromo',
      name: 'Kawah Gunung Bromo',
      subtitle: 'Probolinggo, Jawa Timur · Jalur Jalan Kaki',
      position: LatLng(-7.94250, 112.95300),
      category: WaypointCategory.park,
      categoryBadge: 'Gunung · Pendakian',
      source: 'catalog',
      keywords: 'gunung bromo kawah probolinggo malang jawa timur',
    ),
    PlaceSearchResult(
      id: 'cat_gunung_semeru',
      name: 'Puncak Gunung Semeru (Mahameru)',
      subtitle: 'Lumajang / Malang, Jawa Timur · Jalur Pendakian',
      position: LatLng(-8.10770, 112.92240),
      category: WaypointCategory.park,
      categoryBadge: 'Gunung · Pendakian',
      source: 'catalog',
      keywords: 'gunung semeru mahameru puncak lumajang malang jawa timur',
    ),
  ];
}
