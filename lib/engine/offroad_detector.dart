import 'package:latlong2/latlong.dart';

import '../models/road_network.dart';

/// Jenis area di luar jaringan jalan kendaraan bermotor.
enum OffRoadAreaKind {
  none,
  seaOrWater,
  mountainOrForest,
  unconnectedIsland,
  offRoadGeneral,
}

/// Hasil deteksi area tanpa jalur kendaraan bermotor (laut, gunung, pulau kecil, atau non-jalan).
class OffRoadDetection {
  const OffRoadDetection({
    required this.isOffRoad,
    required this.kind,
    required this.isCompletelyUnreachableByRoad,
    this.reasonLabel,
  });

  static const OffRoadDetection drivable = OffRoadDetection(
    isOffRoad: false,
    kind: OffRoadAreaKind.none,
    isCompletelyUnreachableByRoad: false,
  );

  final bool isOffRoad;
  final OffRoadAreaKind kind;
  final bool isCompletelyUnreachableByRoad;
  final String? reasonLabel;

  String buildWarningMessage(
    String targetName, {
    double? offRoadDistanceMeters,
  }) {
    final distHint = (offRoadDistanceMeters != null &&
            offRoadDistanceMeters >= 150)
        ? ' (~${offRoadDistanceMeters >= 1000 ? '${(offRoadDistanceMeters / 1000).toStringAsFixed(2)} km' : '${offRoadDistanceMeters.round()} m'} dari jalan terdekat)'
        : '';

    return switch (kind) {
      OffRoadAreaKind.seaOrWater =>
        'Peringatan: Tidak ada jalur motor menuju $targetName karena berada di wilayah perairan / laut$distHint. Ditampilkan jalur titik-titik seperti jalan kaki.',
      OffRoadAreaKind.unconnectedIsland =>
        'Peringatan: Tidak ada jalur darat/motor langsung menuju $targetName (pulau terpisah oleh laut)$distHint. Ditampilkan jalur titik-titik seperti jalan kaki.',
      OffRoadAreaKind.mountainOrForest =>
        'Peringatan: Tidak ada jalur motor hingga titik puncak/area gunung $targetName$distHint. Bagian akhir ditampilkan dengan jalur titik-titik seperti jalan kaki.',
      OffRoadAreaKind.offRoadGeneral =>
        'Peringatan: Tidak ada jalur kendaraan langsung menuju $targetName$distHint. Bagian non-jalan ditampilkan dengan jalur titik-titik seperti jalan kaki.',
      OffRoadAreaKind.none => '',
    };
  }
}

/// Detektor cerdas area tanpa jalur motor di sekitar Pulau Jawa (Laut Jawa, Selat Sunda,
/// Samudra Hindia, pulau-pulau kecil, dan puncak gunung berapi/hutan lindung).
class OffRoadAreaDetector {
  const OffRoadAreaDetector._();

  /// Kurva garis pantai UTARA Pulau Jawa (longitude -> latitude paling utara daratan + buffer aman ~4 km).
  static const List<(double lng, double lat)> _northCoastEnvelope = [
    (105.50, -5.92),
    (106.00, -5.85), // Merak / Bojonegara / Pulo Ampel
    (106.35, -5.92), // Utara Serang / Tangerang
    (106.85, -6.03), // Jakarta Utara
    (107.40, -5.90), // Karawang / Tanjung Pakis
    (108.35, -6.16), // Indramayu
    (108.60, -6.62), // Cirebon
    (109.15, -6.78), // Tegal
    (110.42, -6.87), // Semarang
    (110.80, -6.38), // Semenanjung Muria / Jepara
    (111.55, -6.62), // Rembang
    (112.10, -6.78), // Tuban
    (112.85, -6.82), // Gresik / Surabaya / Madura Barat
    (114.15, -6.82), // Madura Timur / Situbondo
    (114.55, -7.75), // Banyuwangi Utara
  ];

  /// Kurva garis pantai SELATAN Pulau Jawa (longitude -> latitude paling selatan daratan - buffer aman ~4 km).
  static const List<(double lng, double lat)> _southCoastEnvelope = [
    (105.20, -6.92), // Ujung Kulon
    (105.85, -6.98), // Bayah / Lebak Selatan
    (106.55, -7.42), // Pelabuhan Ratu / Geopark Ciletuh
    (107.50, -7.62), // Garut Selatan
    (108.65, -7.85), // Pangandaran
    (109.15, -7.86), // Cilacap / Nusakambangan
    (110.45, -8.12), // Pantai Selatan Yogyakarta / Gunungkidul
    (111.20, -8.35), // Pacitan
    (112.65, -8.56), // Malang Selatan
    (113.85, -8.68), // Jember Selatan
    (114.55, -8.90), // Alas Purwo / Banyuwangi Selatan
  ];

  /// Daftar puncak gunung & pulau kecil tanpa akses jalan motor.
  static const List<(String name, LatLng pos, double radiusKm, OffRoadAreaKind kind)>
  _knownOffRoadZones = [
    ('Gunung Karang', LatLng(-6.2700, 106.0419), 1.4, OffRoadAreaKind.mountainOrForest),
    ('Gunung Pulosari', LatLng(-6.3422, 105.9756), 1.4, OffRoadAreaKind.mountainOrForest),
    ('Gunung Gede', LatLng(-6.7897, 106.9817), 1.8, OffRoadAreaKind.mountainOrForest),
    ('Gunung Pangrango', LatLng(-6.7694, 106.9647), 1.8, OffRoadAreaKind.mountainOrForest),
    ('Gunung Salak', LatLng(-6.7164, 106.7336), 1.8, OffRoadAreaKind.mountainOrForest),
    ('Gunung Papandayan', LatLng(-7.3197, 107.7311), 1.8, OffRoadAreaKind.mountainOrForest),
    ('Gunung Ciremai', LatLng(-6.8925, 108.4072), 2.0, OffRoadAreaKind.mountainOrForest),
    ('Gunung Slamet', LatLng(-7.2422, 109.2081), 2.2, OffRoadAreaKind.mountainOrForest),
    ('Gunung Merapi', LatLng(-7.5407, 110.4457), 2.2, OffRoadAreaKind.mountainOrForest),
    ('Gunung Merbabu', LatLng(-7.4550, 110.4400), 2.0, OffRoadAreaKind.mountainOrForest),
    ('Gunung Lawu', LatLng(-7.6250, 111.1920), 2.0, OffRoadAreaKind.mountainOrForest),
    ('Gunung Bromo', LatLng(-7.9425, 112.9530), 1.5, OffRoadAreaKind.mountainOrForest),
    ('Gunung Semeru', LatLng(-8.1077, 112.9224), 2.4, OffRoadAreaKind.mountainOrForest),
    ('Kawah Ijen', LatLng(-8.0583, 114.2417), 1.8, OffRoadAreaKind.mountainOrForest),
    ('Pulau Tunda', LatLng(-5.8140, 106.2760), 2.5, OffRoadAreaKind.unconnectedIsland),
    ('Pulau Panjang', LatLng(-5.9320, 106.1530), 1.6, OffRoadAreaKind.unconnectedIsland),
    ('Pulau Sangiang', LatLng(-5.9560, 105.8530), 2.5, OffRoadAreaKind.unconnectedIsland),
    ('Pulau Peucang', LatLng(-6.7420, 105.2600), 2.5, OffRoadAreaKind.unconnectedIsland),
    ('Kepulauan Seribu', LatLng(-5.7400, 106.5800), 12.0, OffRoadAreaKind.unconnectedIsland),
  ];

  static double _interpolateLat(
    List<(double lng, double lat)> curve,
    double lng,
  ) {
    if (lng <= curve.first.$1) return curve.first.$2;
    if (lng >= curve.last.$1) return curve.last.$2;
    for (int i = 0; i < curve.length - 1; i++) {
      final a = curve[i];
      final b = curve[i + 1];
      if (lng >= a.$1 && lng <= b.$1) {
        final t = (lng - a.$1) / (b.$1 - a.$1);
        return a.$2 + (b.$2 - a.$2) * t;
      }
    }
    return curve.last.$2;
  }

  /// Mendeteksi apakah koordinat [pos] (dan opsional [label]) berada di perairan/laut,
  /// pulau terpisah, puncak gunung, atau area tanpa akses jalan kendaraan bermotor.
  static OffRoadDetection detect(LatLng pos, {String? label}) {
    final lower = (label ?? '').trim().toLowerCase();

    // 1. Deteksi kata kunci eksplisit perairan/laut/pulau terpisah
    if (RegExp(r'\b(laut|selat|samudra|samudera|perairan)\b').hasMatch(lower)) {
      return const OffRoadDetection(
        isOffRoad: true,
        kind: OffRoadAreaKind.seaOrWater,
        isCompletelyUnreachableByRoad: true,
        reasonLabel: 'Perairan / Laut',
      );
    }
    if (RegExp(r'\b(pulau tunda|pulau panjang|pulau sangiang|pulau peucang|kepulauan seribu|pulau bawean|pulau karimunjawa)\b')
        .hasMatch(lower)) {
      return const OffRoadDetection(
        isOffRoad: true,
        kind: OffRoadAreaKind.unconnectedIsland,
        isCompletelyUnreachableByRoad: true,
        reasonLabel: 'Pulau Terpisah Laut',
      );
    }

    // 2. Deteksi zona puncak gunung & pulau kecil berdasarkan koordinat
    for (final zone in _knownOffRoadZones) {
      if (haversineDistanceKm(pos, zone.$2) <= zone.$3) {
        return OffRoadDetection(
          isOffRoad: true,
          kind: zone.$4,
          isCompletelyUnreachableByRoad:
              zone.$4 == OffRoadAreaKind.unconnectedIsland,
          reasonLabel: zone.$1,
        );
      }
    }

    // 3. Deteksi kata kunci puncak gunung / kawah
    if (RegExp(r'\b(gunung|puncak|kawah)\b').hasMatch(lower) &&
        !lower.contains('gunungsari') &&
        !lower.contains('gunungkidul') &&
        !lower.contains('gunung putri') &&
        !lower.contains('gunung sindur') &&
        !lower.contains('gunung kencana') &&
        !lower.contains('warunggunung')) {
      return const OffRoadDetection(
        isOffRoad: true,
        kind: OffRoadAreaKind.mountainOrForest,
        isCompletelyUnreachableByRoad: false,
        reasonLabel: 'Area Pegunungan / Puncak',
      );
    }

    // 4. Deteksi geometris perairan sekitar Pulau Jawa (Laut Jawa, Selat Sunda, Samudra Hindia)
    // Selat Sunda sebelah barat Banten/Ujung Kulon
    if (pos.longitude < 105.22 ||
        (pos.longitude < 105.84 && pos.latitude > -6.04) ||
        (pos.longitude < 105.82 && pos.latitude > -6.22)) {
      return const OffRoadDetection(
        isOffRoad: true,
        kind: OffRoadAreaKind.seaOrWater,
        isCompletelyUnreachableByRoad: true,
        reasonLabel: 'Selat Sunda / Perairan Barat',
      );
    }

    // Selat Bali sebelah timur Banyuwangi
    if (pos.longitude > 114.48 && pos.latitude > -8.65) {
      return const OffRoadDetection(
        isOffRoad: true,
        kind: OffRoadAreaKind.seaOrWater,
        isCompletelyUnreachableByRoad: true,
        reasonLabel: 'Selat Bali / Perairan Timur',
      );
    }

    // Laut Jawa di sebelah utara garis pantai utara Jawa
    final northLimit = _interpolateLat(_northCoastEnvelope, pos.longitude);
    if (pos.latitude > northLimit + 0.04) {
      return const OffRoadDetection(
        isOffRoad: true,
        kind: OffRoadAreaKind.seaOrWater,
        isCompletelyUnreachableByRoad: true,
        reasonLabel: 'Laut Jawa',
      );
    }

    // Samudra Hindia di sebelah selatan garis pantai selatan Jawa
    final southLimit = _interpolateLat(_southCoastEnvelope, pos.longitude);
    if (pos.latitude < southLimit - 0.04) {
      return const OffRoadDetection(
        isOffRoad: true,
        kind: OffRoadAreaKind.seaOrWater,
        isCompletelyUnreachableByRoad: true,
        reasonLabel: 'Samudra Hindia / Laut Selatan',
      );
    }

    return OffRoadDetection.drivable;
  }
}
