import 'dart:convert';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import '../models/road_network.dart';
import '../models/waypoint.dart';
import 'java_campus_catalog.dart';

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

  static const Map<String, String> _universityAcronyms = <String, String>{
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
    'gundar': 'universitas gunadarma depok',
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
    'ut': 'universitas terbuka serang',
  };

  static const Map<String, String> _facultyBuildingAcronyms = <String, String>{
    'fikes': 'fakultas ilmu kesehatan',
    'fkip': 'fakultas keguruan dan ilmu pendidikan',
    'feb': 'fakultas ekonomi dan bisnis',
    'febi': 'fakultas ekonomi dan bisnis islam',
    'febis': 'fakultas ekonomi dan bisnis',
    'fh': 'fakultas hukum',
    'fisip': 'fakultas ilmu sosial dan ilmu politik',
    'fisipk': 'fakultas ilmu sosial dan ilmu politik',
    'fikom': 'fakultas ilmu komputer',
    'filkom': 'fakultas ilmu komputer',
    'fasilkom': 'fakultas ilmu komputer',
    'fti': 'fakultas teknologi informasi',
    'fst': 'fakultas sains dan teknologi',
    'saintek': 'fakultas sains dan teknologi',
    'fmipa': 'fakultas matematika dan ilmu pengetahuan alam',
    'ft': 'fakultas teknik',
    'ftui': 'fakultas teknik universitas indonesia',
    'fk': 'fakultas kedokteran',
    'fkg': 'fakultas kedokteran gigi',
    'fkm': 'fakultas kesehatan masyarakat',
    'faperta': 'fakultas pertanian',
    'fapet': 'fakultas peternakan',
    'fpsi': 'fakultas psikologi',
    'fib': 'fakultas ilmu budaya',
    'fsrd': 'fakultas seni rupa dan desain',
    'ftk': 'fakultas tarbiyah dan keguruan',
    'ftik': 'fakultas tarbiyah dan keguruan',
    'fitk': 'fakultas tarbiyah dan keguruan',
    'fuda': 'fakultas ushuluddin dan adab',
    'fsh': 'fakultas syariah',
    'fdk': 'fakultas dakwah',
    'pasca': 'program pascasarjana',
    'pascasarjana': 'program pascasarjana',
    'gku': 'gedung kuliah umum',
    'gkb': 'gedung kuliah bersama',
    'labtek': 'laboratorium teknik',
    'ucc': 'uniba convention center',
    'rch': 'rachmatoellah convention hall',
    'gsp': 'grha sabha pramana',
    'sabuga': 'sasana budaya ganesha',
    'gd': 'gedung',
    'gdg': 'gedung',
    'perpus': 'perpustakaan',
    'lab': 'laboratorium',
  };

  static const Map<String, String> _generalAcronyms = <String, String>{
    'alun2': 'alun alun',
    'mos': 'mall of serang',
    'kp3b': 'kawasan pusat pemerintahan provinsi banten',
    'rsud': 'rumah sakit umum daerah',
    'rsup': 'rumah sakit umum pusat',
  };

  static const Set<String> _campusBuildingTriggerTokens = <String>{
    'gedung',
    'gd',
    'gdg',
    'fkip',
    'fikes',
    'feb',
    'febi',
    'febis',
    'fh',
    'fisip',
    'fisipk',
    'fikom',
    'filkom',
    'fasilkom',
    'fti',
    'fst',
    'saintek',
    'fmipa',
    'ft',
    'fk',
    'fkg',
    'fkm',
    'faperta',
    'fapet',
    'fpsi',
    'fib',
    'fsrd',
    'ftk',
    'ftik',
    'fitk',
    'fuda',
    'fsh',
    'fdk',
    'fakultas',
    'prodi',
    'jurusan',
    'departemen',
    'rektorat',
    'dekanat',
    'pascasarjana',
    'pasca',
    'magister',
    'gku',
    'gkb',
    'labtek',
    'aula',
    'auditorium',
    'hall',
    'convention',
    'ucc',
    'rch',
    'gsp',
    'sabuga',
    'balairung',
    'perpustakaan',
    'perpus',
    'lab',
    'laboratorium',
    'masjid',
    'mushola',
    'asrama',
    'mahad',
    'kantin',
    'lapangan',
    'student',
    'pusgiwa',
    'baa',
    'baak',
    'blok',
    'ruang',
    'tower',
    'kampus',
    'poliklinik',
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

  /// Mengembalikan ekspansi kueri jika pengguna mengetik singkatan kampus/fakultas/gedung/daerah Indonesia.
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
      final repl =
          _universityAcronyms[t] ??
          _facultyBuildingAcronyms[t] ??
          _generalAcronyms[t];
      if (repl != null) {
        expanded.add(repl);
        changed = true;
      } else {
        expanded.add(t);
      }
    }
    return changed ? expanded.join(' ') : raw.trim();
  }

  /// Menyusun hingga 4 varian kueri pencarian cerdas (asli, ekspansi nama kampus saja,
  /// ekspansi fakultas/gedung saja, & ekspansi penuh) agar pencarian gedung kampus seperti
  /// `fkip uniba`, `gedung rektorat untirta`, `gku telkom`, atau `fasilkom ui` selalu
  /// cocok dengan penamaan hibrida di OpenStreetMap, Photon, & ArcGIS.
  static List<String> buildSearchQueryVariants(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return const [];
    final cleaned = trimmed
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9\s]'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    final tokens = cleaned.split(' ').where((t) => t.isNotEmpty).toList();

    final variants = <String>[trimmed];
    final seen = <String>{trimmed.toLowerCase()};
    void addVariant(String v) {
      final cleanV = v.trim().replaceAll(RegExp(r'\s+'), ' ');
      if (cleanV.isEmpty) return;
      if (seen.add(cleanV.toLowerCase())) {
        variants.add(cleanV);
      }
    }

    // 1. Ekspansi nama kampus saja (mis. "fkip uniba" -> "fkip universitas bina bangsa serang")
    bool univChanged = false;
    final univOnly = <String>[];
    for (final t in tokens) {
      final repl = _universityAcronyms[t] ?? _generalAcronyms[t];
      if (repl != null) {
        univOnly.add(repl);
        univChanged = true;
      } else {
        univOnly.add(t);
      }
    }
    if (univChanged) {
      addVariant(univOnly.join(' '));
    }

    // 2. Ekspansi fakultas/gedung saja (mis. "fkip uniba" -> "fakultas keguruan dan ilmu pendidikan uniba")
    bool facChanged = false;
    final facOnly = <String>[];
    for (final t in tokens) {
      final repl = _facultyBuildingAcronyms[t] ?? _generalAcronyms[t];
      if (repl != null) {
        facOnly.add(repl);
        facChanged = true;
      } else {
        facOnly.add(t);
      }
    }
    if (facChanged) {
      addVariant(facOnly.join(' '));
    }

    // 3. Ekspansi penuh
    final fullExp = expandIndonesianQuery(trimmed);
    if (fullExp.split(' ').length <= 10) {
      addVariant(fullExp);
    }

    return variants.take(4).toList(growable: false);
  }

  /// Pencarian sinkron cepat (0 ms) terhadap koordinat langsung/tautan Google Maps,
  /// katalog gedung kampus & fakultas (FKIP UNIBA, FIKES UNIBA, Gedung A-D, UNTIRTA,
  /// UIN, UNSERA, UNBAJA, UNPAM, UI, ITB, UGM, dll.), daerah/kecamatan, gunung & laut,
  /// serta resolver dinamis gedung internal di dalam kampus manapun.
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
    for (final item in kInstantJavaPlaceCatalog) {
      final nameNorm = _normalize(item.name);
      final subNorm = _normalize(item.subtitle);
      final kwNorm = _normalize(item.keywords);
      final fullHaystack = '$nameNorm $subNorm $kwNorm';
      final hayWords = fullHaystack
          .split(' ')
          .where((w) => w.isNotEmpty)
          .toSet();
      final nameWords = nameNorm.split(' ').where((w) => w.isNotEmpty).toSet();

      bool tokenMatches(String tok, String hay, Set<String> words) {
        if (tok.length <= 2) return words.contains(tok);
        return hay.contains(tok);
      }

      int score = 0;
      if (nameNorm == normQ) {
        score = 130;
      } else if (nameNorm.startsWith(normQ)) {
        score = 112;
      } else if (nameNorm.contains(normQ)) {
        score = 98;
      } else if (kwNorm.contains(normQ)) {
        score = 90;
      } else if (expandedQ != normQ && fullHaystack.contains(expandedQ)) {
        score = 86;
      } else if (queryTokens.isNotEmpty &&
          queryTokens.every((tok) {
            if (tokenMatches(tok, fullHaystack, hayWords)) return true;
            final expTok =
                _universityAcronyms[tok] ??
                _facultyBuildingAcronyms[tok] ??
                _generalAcronyms[tok];
            return expTok != null && fullHaystack.contains(_normalize(expTok));
          })) {
        // Beri nilai ekstra bila nama item langsung mengandung sebagian besar token penting
        final nameHits = queryTokens
            .where((t) => tokenMatches(t, nameNorm, nameWords))
            .length;
        score = 74 + nameHits * 6;
      }

      if (score > 0) {
        scored.add((item, score));
      }
    }

    scored.sort((a, b) => b.$2.compareTo(a.$2));
    final hasStrongDirectHit = scored.isNotEmpty && scored.first.$2 >= 86;
    final dynamicBuilding = hasStrongDirectHit
        ? null
        : resolveDynamicCampusBuilding(rawQuery);

    final out = <PlaceSearchResult>[
      ?directCoord,
      ?dynamicBuilding,
      ...scored.take(14).map((e) => e.$1),
    ];
    return out;
  }

  /// Resolver kontekstual gedung kampus: ketika pengguna mencari nama gedung/fakultas/ruang
  /// spesifik di dalam kampus yang dikenal (mis. "Gedung E UNIBA", "Lab Kebidanan UNIBA",
  /// "Perpustakaan UPG", "Gedung F UNPAM Serang", "Aula UNBAJA"), otomatis mengaitkannya
  /// ke lokasi nyata kompleks kampus induknya jika belum ada entri katalog khusus.
  static PlaceSearchResult? resolveDynamicCampusBuilding(String rawQuery) {
    final normQ = _normalize(rawQuery);
    final tokens = normQ.split(' ').where((t) => t.isNotEmpty).toList();
    if (tokens.length < 2) return null;

    final hasBuildingTerm = tokens.any(_campusBuildingTriggerTokens.contains);
    if (!hasBuildingTerm) return null;

    // Cari kampus induk yang cocok dari token kueri (mis. uniba, untirta, unsera, uin, unpam, ui, itb, dll.)
    PlaceSearchResult? bestCampus;
    int bestCampusScore = 0;
    final matchedCampusTokens = <String>{};

    for (final item in kInstantJavaPlaceCatalog) {
      if (item.category != WaypointCategory.campus) continue;
      // Prioritaskan entri kampus induk / utama dibanding sub-gedung tertentu
      final isMainCampus = !item.categoryBadge.startsWith('Gedung Kampus');
      final nameNorm = _normalize(item.name);
      final kwNorm = _normalize(item.keywords);
      final hay = '$nameNorm $kwNorm';
      final hayWords = hay.split(' ').where((w) => w.isNotEmpty).toSet();

      int hits = 0;
      final localMatched = <String>{};
      for (final tok in tokens) {
        if (_campusBuildingTriggerTokens.contains(tok) &&
            !_universityAcronyms.containsKey(tok)) {
          continue;
        }
        if (_universityAcronyms.containsKey(tok)) {
          final exp = _normalize(_universityAcronyms[tok]!);
          final tokHit = tok.length <= 3
              ? hayWords.contains(tok)
              : hay.contains(tok);
          if (tokHit || hay.contains(exp)) {
            hits += 3;
            localMatched.add(tok);
          }
        } else if (tok.length >= 3 && hay.contains(tok)) {
          hits += 1;
          localMatched.add(tok);
        }
      }

      if (hits >= 3) {
        final totalScore = hits * 10 + (isMainCampus ? 15 : 0);
        if (totalScore > bestCampusScore) {
          bestCampusScore = totalScore;
          bestCampus = item;
          matchedCampusTokens
            ..clear()
            ..addAll(localMatched);
        }
      }
    }

    if (bestCampus == null) return null;

    // Bentuk label gedung yang rapi dari bagian non-kampus kueri
    final buildingTokens = <String>[];
    for (final tok in tokens) {
      if (_universityAcronyms.containsKey(tok) &&
          matchedCampusTokens.contains(tok)) {
        continue;
      }
      if (tok == 'universitas' || tok == 'institut' || tok == 'politeknik') {
        continue;
      }
      buildingTokens.add(tok);
    }
    if (buildingTokens.isEmpty) return null;

    String formatBuildingPhrase(List<String> bTokens) {
      return bTokens
          .map((t) {
            if (t == 'gd' || t == 'gdg') return 'Gedung';
            if (t == 'perpus') return 'Perpustakaan';
            if (t == 'lab') return 'Lab';
            if (_facultyBuildingAcronyms.containsKey(t) && t.length <= 7) {
              return t.toUpperCase();
            }
            if (t.length == 1) return t.toUpperCase();
            return '${t[0].toUpperCase()}${t.substring(1)}';
          })
          .join(' ');
    }

    final buildingLabel = formatBuildingPhrase(buildingTokens);
    final campusShortName = bestCampus.name.split('·').first.trim();
    final safeId = 'cat_dyn_bldg_${normQ.replaceAll(' ', '_')}';

    return PlaceSearchResult(
      id: safeId,
      name: '$buildingLabel · $campusShortName',
      subtitle: 'Area Kampus · ${bestCampus.subtitle}',
      position: bestCampus.position,
      category: WaypointCategory.campus,
      categoryBadge: 'Gedung Kampus · Fakultas',
      source: 'catalog_building',
      keywords: '$normQ ${bestCampus.keywords}',
    );
  }

  /// Mencari nama jalan, komplek/perumahan, kampung, fakultas/gedung kampus (termasuk
  /// FKIP UNIBA, FIKES UNIBA, Gedung A-D, Rektorat, Auditorium), kecamatan/daerah,
  /// transportasi, fasilitas umum, hingga gunung & laut secara real-time.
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

    final queriesToRun = buildSearchQueryVariants(query);

    // Jalankan multi-provider secara paralel (ArcGIS Suggest+Find + Photon + Nominatim)
    // memakai varian hibrida (ekspansi kampus saja & fakultas/gedung saja) agar gedung
    // di dalam kampus di seluruh Pulau Jawa mudah ditemukan setara Google Maps.
    final futures = <Future<List<PlaceSearchResult>>>[
      for (final q in queriesToRun.take(2))
        _searchArcGisSuggest(q, timeout: timeout),
      for (final q in queriesToRun) ...[
        _searchArcGis(q, timeout: timeout),
        _searchPhoton(q, timeout: timeout),
      ],
      for (final q in queriesToRun.take(3))
        _searchNominatim(q, timeout: timeout),
    ];

    final batches = await Future.wait<List<PlaceSearchResult>>(futures);

    final merged = <PlaceSearchResult>[];
    final seenEntries = <(String normName, LatLng pos)>[];

    void addUnique(PlaceSearchResult item) {
      if (!SerangGeoBounds.contains(item.position)) return;
      final normName = _normalize(item.name);
      final isDup = seenEntries.any(
        (e) =>
            e.$1 == normName && haversineDistanceKm(e.$2, item.position) < 0.25,
      );
      if (isDup) return;

      seenEntries.add((normName, item.position));
      merged.add(item);
    }

    // 1. Katalog instan terverifikasi (bukan hasil sintesis dinamis) tampil paling atas.
    for (final item in localMatches) {
      if (item.source != 'catalog_building') {
        addUnique(item);
      }
    }
    // 2. Hasil online real-time dari ArcGIS, Photon, & Nominatim (bila menemukan gedung spesifik di OSM/ArcGIS).
    for (final batch in batches) {
      for (final item in batch) {
        addUnique(item);
      }
    }
    // 3. Fallback resolver gedung kampus dinamis (bila gedung internal belum dipetakan di OSM/ArcGIS).
    for (final item in localMatches) {
      if (item.source == 'catalog_building') {
        addUnique(item);
      }
    }

    final finalResults = List<PlaceSearchResult>.unmodifiable(merged.take(22));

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

    // 2. Kampus / Fakultas / Gedung Kampus / Perguruan Tinggi
    final isCampusContext =
        osmValue == 'university' ||
        osmValue == 'college' ||
        placeType.contains('college') ||
        placeType.contains('university') ||
        text.contains('universitas') ||
        text.contains('fakultas') ||
        text.contains('fkip') ||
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
        text.contains('undip') ||
        text.contains('rektorat') ||
        text.contains('dekanat') ||
        text.contains('pascasarjana') ||
        text.contains('labtek') ||
        text.contains('balairung') ||
        text.contains('fasilkom') ||
        text.contains('filkom') ||
        text.contains('fikom') ||
        text.contains('faperta') ||
        text.contains('febi') ||
        text.contains('ftik') ||
        text.contains('gedung kuliah');
    if (isCampusContext) {
      final isCampusBuilding =
          text.contains('gedung') ||
          text.contains('fakultas') ||
          text.contains('fkip') ||
          text.contains('fikes') ||
          text.contains('rektorat') ||
          text.contains('dekanat') ||
          text.contains('auditorium') ||
          text.contains('convention') ||
          text.contains('perpustakaan') ||
          text.contains('laboratorium') ||
          text.contains('labtek') ||
          text.contains('balairung') ||
          text.contains('gku') ||
          text.contains('gkb') ||
          text.contains('pascasarjana');
      return (
        WaypointCategory.campus,
        isCampusBuilding ? 'Gedung Kampus · Fakultas' : 'Kampus · Pendidikan',
      );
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
}
