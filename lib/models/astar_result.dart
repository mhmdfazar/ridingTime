import 'dart:ui';

import 'package:flutter/foundation.dart';

/// Jenis manuver belokan untuk panduan navigasi belokan demi belokan (turn-by-turn).
enum TurnDirection {
  straight,
  slightRight,
  right,
  slightLeft,
  left,
  arrive,
}

/// Instruksi navigasi per segmen jalan bergaya Google Maps real-time.
@immutable
class TurnInstruction {
  const TurnInstruction({
    required this.direction,
    required this.instructionTitle,
    required this.streetName,
    required this.segmentDistanceKm,
    required this.startProgress,
    required this.endProgress,
  });

  final TurnDirection direction;
  final String instructionTitle;
  final String streetName;
  final double segmentDistanceKm;

  /// Rentang progres rute (0..1) di mana instruksi ini aktif.
  final double startProgress;
  final double endProgress;
}

/// Satu langkah evaluasi algoritma A* pada graf jaringan jalan untuk animasi real-time.
@immutable
class AStarStep {
  const AStarStep({
    required this.currentNodeId,
    required this.arrivedEdgeId,
    required this.newlyOpenedEdgeIds,
    required this.evaluatedCount,
    required this.fScore,
  });

  /// ID simpul persimpangan yang sedang dievaluasi dari priority queue.
  final String currentNodeId;

  /// ID ruas jalan yang membawa pencarian menuju [currentNodeId].
  final String? arrivedEdgeId;

  /// Daftar ID ruas jalan kandidat yang baru dibuka pada langkah ini.
  final List<String> newlyOpenedEdgeIds;

  /// Akumulasi jumlah persimpangan/cabang yang telah dicek hingga langkah ini.
  final int evaluatedCount;

  /// Nilai f(n) = g(n) + h(n) pada simpul yang dievaluasi.
  final double fScore;
}

/// Ringkasan metrik analitis performa rute & algoritma A* berbasis graf jalan.
@immutable
class AStarMetrics {
  const AStarMetrics({
    required this.totalDistanceKm,
    required this.segmentCount,
    required this.evaluatedBranches,
    required this.searchDurationMs,
    required this.weightedCost,
    required this.estimatedMinutes,
    required this.averageSpeedKmh,
    required this.networkCoverageRatio,
  });

  /// Total jarak fisik jalur optimal dalam kilometer.
  final double totalDistanceKm;

  /// Jumlah ruas jalan (segmen) yang dilalui dari titik awal ke tujuan.
  final int segmentCount;

  /// Total simpul/cabang jalur yang dievaluasi oleh algoritma A*.
  final int evaluatedBranches;

  /// Waktu eksekusi murni algoritma A* dalam milidetik.
  final double searchDurationMs;

  /// Total biaya berbobot jalur setelah memperhitungkan kelas jalan & kepadatan lalu lintas.
  final double weightedCost;

  /// Estimasi waktu tempuh realistis (menit) berdasarkan profil kecepatan ruas jalan.
  final double estimatedMinutes;

  /// Kecepatan rata-rata proyeksi rute dalam km/jam.
  final double averageSpeedKmh;

  /// Rasio simpul yang dicek terhadap total simpul persimpangan peta (0..1).
  final double networkCoverageRatio;
}

/// Hasil lengkap komputasi pencarian jalur A* pada peta jaringan garis jalan.
@immutable
class AStarResult {
  const AStarResult({
    required this.found,
    required this.originNodeId,
    required this.destinationNodeId,
    required this.nodePath,
    required this.edgePath,
    required this.polylinePoints,
    required this.steps,
    required this.metrics,
    this.turnInstructions = const [],
    this.alternativeNodePath = const [],
    this.alternativeEdgePath = const [],
    this.alternativeEstimatedMinutes,
    this.alternativeDistanceKm,
  });

  final bool found;
  final String originNodeId;
  final String destinationNodeId;

  /// Daftar ID simpul persimpangan berurutan dari awal hingga tujuan.
  final List<String> nodePath;

  /// Daftar ID ruas garis jalan berurutan dari awal hingga tujuan.
  final List<String> edgePath;

  /// Titik-titik kurva halus sepanjang rute terpilih untuk animasi rider 60fps.
  final List<Offset> polylinePoints;

  /// Rekaman langkah evaluasi algoritma A* untuk animasi jalur cabang real-time.
  final List<AStarStep> steps;

  /// Metrik performa pencarian & jarak rute.
  final AStarMetrics metrics;

  /// Panduan belokan demi belokan di sepanjang rute aktif.
  final List<TurnInstruction> turnInstructions;

  /// Jalur alternatif pembanding (gaya Google Maps abu-abu sekunder).
  final List<String> alternativeNodePath;
  final List<String> alternativeEdgePath;
  final double? alternativeEstimatedMinutes;
  final double? alternativeDistanceKm;

  bool get hasAlternative =>
      alternativeNodePath.length >= 2 && alternativeEdgePath.isNotEmpty;
}
