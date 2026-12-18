import 'package:flutter/foundation.dart';

/// Tab tampilan utama aplikasi ridingTime.
enum AppViewTab {
  /// Tampilan beranda awal dengan header modern dan kartu hero keluar garis.
  home,

  /// Halaman pencarian destinasi kota & rute A*.
  search,

  /// Tampilan peta luas interaktif, simulasi A*, dan mode Graf U -> O.
  mapDashboard,

  /// Halaman riwayat perjalanan & daftar rute tersimpan.
  history,

  /// Halaman pengaturan tampilan, kecepatan pencarian A*, dan preferensi sistem.
  settings,
}

/// Mode tampilan pada halaman Peta Navigasi.
enum MapViewMode {
  /// Peta jaringan jalan kota Jakarta dengan simulasi pengendara & A*.
  cityMap,

  /// Graf penyelesaian algoritma A* langkah demi langkah (Titik U -> Titik O).
  astarGraphUO,
}

/// Fase siklus navigasi & simulasi pengendara pada aplikasi ridingTime.
enum RidePhase {
  /// Menunggu pengguna memilih titik tujuan di peta.
  idle,

  /// Animasi pencarian jalur A* langkah demi langkah di sepanjang garis jalan.
  searchingPath,

  /// Jalur optimal ditemukan; siap menekan tombol "Mulai Perjalanan".
  routeReady,

  /// Pengendara sedang bergerak menyusuri polyline A* secara real-time.
  riding,

  /// Perjalanan dijeda sementara oleh pengguna.
  paused,

  /// Pengendara telah tiba di titik tujuan.
  arrived,
}

/// Pengali kecepatan pemutaran simulasi perjalanan rider.
enum SimulationSpeed {
  x1(1.0, '1x'),
  x2(2.0, '2x'),
  x4(4.0, '4x');

  const SimulationSpeed(this.multiplier, this.label);
  final double multiplier;
  final String label;
}

/// Kecepatan animasi langkah pencarian jalur A* pada peta & graf.
enum SearchSpeed {
  /// Lambat agar setiap ekspansi node dan rumus f(n) = g(n) + h(n) mudah diamati.
  slow(1.0, 'Lambat', 1350),

  /// Kecepatan sedang yang seimbang.
  normal(0.55, 'Normal', 850),

  /// Kecepatan cepat untuk perbandingan instan.
  fast(0.28, 'Cepat', 420);

  const SearchSpeed(this.durationFactor, this.label, this.graphStepMs);

  /// Faktor skala durasi animasi pencarian pada peta kota.
  final double durationFactor;

  /// Label tampilan untuk pengguna.
  final String label;

  /// Jeda milidetik per langkah otomatis pada mode Graf A* U -> O.
  final int graphStepMs;
}

/// Status catatan pada halaman Riwayat Perjalanan & Tersimpan.
enum HistoryEntryStatus {
  selesai('Selesai'),
  tersimpan('Tersimpan'),
  grafAStar('Graf A*');

  const HistoryEntryStatus(this.label);
  final String label;
}

/// Target pemilihan lokasi pada kolom pencarian (Start State atau Goal State).
enum SearchPickTarget {
  origin('Titik Awal (Start)'),
  destination('Tujuan (Goal)');

  const SearchPickTarget(this.label);
  final String label;
}

/// Jenis alat pengeditan ruas jalan saat Mode Edit Hambatan Jalan aktif.
enum ObstacleEditTool {
  /// Mengubah kondisi kepadatan lalu lintas (Lancar → Sedang → Padat).
  traffic('Macet'),

  /// Menutup atau membuka kembali ruas jalan yang tidak dapat dilalui.
  block('Tutup Jalan'),

  /// Mengatur aturan jalan satu arah (1 Arah → Balik Arah → 2 Arah).
  oneWay('Edit 1 Arah');

  const ObstacleEditTool(this.label);
  final String label;
}

/// Profil pengendara motor aktif yang ditampilkan pada kartu pelacakan langsung.
@immutable
class RiderProfile {
  const RiderProfile({
    required this.name,
    required this.initials,
    required this.vehicleModel,
    required this.plateNumber,
    required this.rating,
    required this.completedTrips,
  });

  final String name;
  final String initials;
  final String vehicleModel;
  final String plateNumber;
  final double rating;
  final int completedTrips;
}

/// Catatan perjalanan selesai, rute tersimpan, atau hasil evaluasi Graf A*.
@immutable
class RideHistoryEntry {
  const RideHistoryEntry({
    required this.destinationName,
    required this.distanceKm,
    required this.evaluatedBranches,
    required this.searchDurationMs,
    required this.completedAt,
    required this.originNodeId,
    required this.destinationNodeId,
    this.idCode = 'RT-2600',
    this.originLabel = 'Alun-Alun Kota Serang',
    this.subtitle = 'Rute optimal A*',
    this.estimatedMinutes = 12.0,
    this.status = HistoryEntryStatus.selesai,
    this.waypointId,
    this.formulaSummary,
    this.isAStarGraph = false,
  });

  final String idCode;
  final String originLabel;
  final String destinationName;
  final String subtitle;
  final double distanceKm;
  final double estimatedMinutes;
  final int evaluatedBranches;
  final double searchDurationMs;
  final DateTime completedAt;
  final String originNodeId;
  final String destinationNodeId;
  final HistoryEntryStatus status;
  final String? waypointId;
  final String? formulaSummary;
  final bool isAStarGraph;

  /// Memeriksa apakah dua catatan riwayat merujuk pada entri identik.
  bool isSameRecord(RideHistoryEntry other) {
    return idCode == other.idCode &&
        completedAt.microsecondsSinceEpoch ==
            other.completedAt.microsecondsSinceEpoch;
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'idCode': idCode,
      'originLabel': originLabel,
      'destinationName': destinationName,
      'subtitle': subtitle,
      'distanceKm': distanceKm,
      'estimatedMinutes': estimatedMinutes,
      'evaluatedBranches': evaluatedBranches,
      'searchDurationMs': searchDurationMs,
      'completedAt': completedAt.toIso8601String(),
      'originNodeId': originNodeId,
      'destinationNodeId': destinationNodeId,
      'status': status.name,
      'waypointId': waypointId,
      'formulaSummary': formulaSummary,
      'isAStarGraph': isAStarGraph,
    };
  }

  factory RideHistoryEntry.fromJson(Map<String, dynamic> json) {
    final statusName = json['status']?.toString() ?? '';
    final parsedStatus = HistoryEntryStatus.values.firstWhere(
      (s) => s.name == statusName,
      orElse: () => HistoryEntryStatus.selesai,
    );
    final rawDate = json['completedAt']?.toString();
    final parsedDate = (rawDate != null ? DateTime.tryParse(rawDate) : null) ??
        DateTime.now();

    return RideHistoryEntry(
      idCode: json['idCode']?.toString() ?? 'RT-2600',
      originLabel: json['originLabel']?.toString() ?? 'Alun-Alun Kota Serang',
      destinationName:
          json['destinationName']?.toString() ?? 'Goal State Tersimpan',
      subtitle: json['subtitle']?.toString() ?? 'Rute optimal A*',
      distanceKm: (json['distanceKm'] as num?)?.toDouble() ?? 0.0,
      estimatedMinutes: (json['estimatedMinutes'] as num?)?.toDouble() ?? 10.0,
      evaluatedBranches: (json['evaluatedBranches'] as num?)?.toInt() ?? 0,
      searchDurationMs: (json['searchDurationMs'] as num?)?.toDouble() ?? 0.0,
      completedAt: parsedDate,
      originNodeId: json['originNodeId']?.toString() ?? 'n_alun_alun',
      destinationNodeId: json['destinationNodeId']?.toString() ?? 'n_alun_alun',
      status: parsedStatus,
      waypointId: json['waypointId']?.toString(),
      formulaSummary: json['formulaSummary']?.toString(),
      isAStarGraph: json['isAStarGraph'] == true,
    );
  }
}
