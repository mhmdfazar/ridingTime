import 'package:flutter/foundation.dart';

/// Tab tampilan utama aplikasi ridingTime.
enum AppViewTab {
  /// Tampilan beranda awal bergaya aplikasi rider (inspirasi Gambar 1).
  home,

  /// Tampilan peta luas interaktif, dispatch rute A*, dan pelacakan langsung (Gambar 2 & 3).
  mapDashboard,

  /// Halaman pengaturan tampilan, tema gelap/terang, dan preferensi simulasi A*.
  settings,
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

/// Pengali kecepatan pemutaran simulasi perjalanan.
enum SimulationSpeed {
  x1(1.0, '1x'),
  x2(2.0, '2x'),
  x4(4.0, '4x');

  const SimulationSpeed(this.multiplier, this.label);
  final double multiplier;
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

/// Catatan ringkas perjalanan yang telah diselesaikan dalam sesi.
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
  });

  final String destinationName;
  final double distanceKm;
  final int evaluatedBranches;
  final double searchDurationMs;
  final DateTime completedAt;
  final String originNodeId;
  final String destinationNodeId;
}
