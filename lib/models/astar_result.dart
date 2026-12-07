import 'package:flutter/foundation.dart';
import 'package:latlong2/latlong.dart';

/// Jenis manuver belokan untuk panduan navigasi belokan demi belokan (turn-by-turn).
enum TurnDirection {
  straight,
  slightRight,
  right,
  slightLeft,
  left,
  arrive,
}

/// Instruksi navigasi per segmen jalan real-time.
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

/// Satu baris ringkas kandidat pada Open List untuk pratinjau evaluasi A*.
@immutable
class AStarOpenEntry {
  const AStarOpenEntry({
    required this.nodeId,
    required this.label,
    required this.gScore,
    required this.hScore,
    required this.fScore,
  });

  final String nodeId;
  final String label;
  final double gScore;
  final double hScore;
  final double fScore;
}

/// Satu langkah evaluasi algoritma A* pada graf jaringan jalan untuk animasi & penjelasan.
@immutable
class AStarStep {
  const AStarStep({
    required this.currentNodeId,
    required this.arrivedEdgeId,
    required this.newlyOpenedEdgeIds,
    required this.evaluatedCount,
    required this.fScore,
    this.gScore = 0.0,
    this.hScore = 0.0,
    this.nodeLabel,
    this.roadName,
    this.openListPreview = const [],
  });

  /// ID simpul persimpangan yang sedang dievaluasi dari Open List ke Closed List.
  final String currentNodeId;

  /// ID ruas jalan yang membawa pencarian menuju [currentNodeId].
  final String? arrivedEdgeId;

  /// Daftar ID ruas jalan kandidat yang baru dibuka pada langkah ini.
  final List<String> newlyOpenedEdgeIds;

  /// Akumulasi jumlah simpul/wilayah yang telah dicek hingga langkah ini.
  final int evaluatedCount;

  /// Nilai f(n) = g(n) + h(n) dalam kilometer pada simpul yang dievaluasi.
  final double fScore;

  /// Biaya aktual g(n) dalam kilometer (Haversine berbobot) dari Start State hingga simpul ini.
  final double gScore;

  /// Nilai heuristik h(n) dalam kilometer (Haversine) menuju Goal State.
  final double hScore;

  /// Nama wilayah / simpul jalan yang sedang dievaluasi.
  final String? nodeLabel;

  /// Nama ruas jalan yang baru dilalui untuk mencapai simpul ini.
  final String? roadName;

  /// Pratinjau kandidat terbaik pada Open List saat langkah ini dievaluasi.
  final List<AStarOpenEntry> openListPreview;
}

/// Ringkasan metrik analitis performa rute & algoritma A* berbasis graf geografis.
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

  /// Total jarak fisik jalur optimal dalam kilometer (Haversine).
  final double totalDistanceKm;

  /// Jumlah ruas jalan (segmen) yang dilalui dari Start State ke Goal State.
  final int segmentCount;

  /// Total simpul/wilayah yang dievaluasi (Closed List) oleh algoritma A*.
  final int evaluatedBranches;

  /// Waktu eksekusi murni algoritma A* dalam milidetik.
  final double searchDurationMs;

  /// Total biaya berbobot jalur (km) setelah memperhitungkan kelas jalan & lalu lintas.
  final double weightedCost;

  /// Estimasi waktu tempuh realistis (menit) berdasarkan profil kecepatan ruas jalan.
  final double estimatedMinutes;

  /// Kecepatan rata-rata proyeksi rute dalam km/jam.
  final double averageSpeedKmh;

  /// Rasio simpul yang dicek terhadap total simpul persimpangan peta (0..1).
  final double networkCoverageRatio;
}

/// Hasil lengkap komputasi pencarian jalur A* pada peta geografis Kota & Kab. Serang.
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

  /// Daftar ID simpul persimpangan berurutan dari Start State hingga Goal State.
  final List<String> nodePath;

  /// Daftar ID ruas jalan berurutan dari Start State hingga Goal State.
  final List<String> edgePath;

  /// Titik koordinat geografis [LatLng] halus sepanjang rute terpilih untuk simulasi rider 60fps.
  final List<LatLng> polylinePoints;

  /// Rekaman langkah evaluasi algoritma A* untuk animasi jalur & panel penjelasan interaktif.
  final List<AStarStep> steps;

  /// Metrik performa pencarian & jarak rute.
  final AStarMetrics metrics;

  /// Panduan belokan demi belokan di sepanjang rute aktif.
  final List<TurnInstruction> turnInstructions;

  /// Jalur alternatif pembanding.
  final List<String> alternativeNodePath;
  final List<String> alternativeEdgePath;
  final double? alternativeEstimatedMinutes;
  final double? alternativeDistanceKm;

  bool get hasAlternative =>
      alternativeNodePath.length >= 2 && alternativeEdgePath.isNotEmpty;

  /// Mengembalikan salinan [AStarResult] dengan daftar titik polyline baru
  /// (misalnya geometri jalan nyata hasil OSRM) tanpa mengubah hasil evaluasi A*.
  AStarResult copyWithPolyline(List<LatLng> nextPolylinePoints) {
    return AStarResult(
      found: found,
      originNodeId: originNodeId,
      destinationNodeId: destinationNodeId,
      nodePath: nodePath,
      edgePath: edgePath,
      polylinePoints: List<LatLng>.unmodifiable(nextPolylinePoints),
      steps: steps,
      metrics: metrics,
      turnInstructions: turnInstructions,
      alternativeNodePath: alternativeNodePath,
      alternativeEdgePath: alternativeEdgePath,
      alternativeEstimatedMinutes: alternativeEstimatedMinutes,
      alternativeDistanceKm: alternativeDistanceKm,
    );
  }
}
