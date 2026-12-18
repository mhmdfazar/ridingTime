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
    this.regionLabel,
    this.corridorLabel,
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

  /// Wilayah kota/kabupaten & provinsi (seluruh Pulau Jawa) tempat simpul berada.
  final String? regionLabel;

  /// Label koridor utama/alternatif tempat ruas ini berada (mis. Jalur Pantura / Jalur Puncak).
  final String? corridorLabel;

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

/// Kandidat rute hasil evaluasi A* untuk tabel perbandingan (Rute Optimal vs Rute Alternatif).
@immutable
class RouteAlternativeCandidate {
  const RouteAlternativeCandidate({
    required this.id,
    required this.title,
    required this.routeTypeLabel,
    required this.nodePath,
    required this.edgePath,
    required this.polylinePoints,
    required this.totalDistanceKm,
    required this.estimatedMinutes,
    required this.fScore,
    required this.usesJalanTikus,
    required this.usesOneWay,
    required this.isPrimaryOptimal,
    required this.comparisonReason,
  });

  final String id;
  final String title;
  final String routeTypeLabel;
  final List<String> nodePath;
  final List<String> edgePath;
  final List<LatLng> polylinePoints;
  final double totalDistanceKm;
  final double estimatedMinutes;
  final double fScore;
  final bool usesJalanTikus;
  final bool usesOneWay;
  final bool isPrimaryOptimal;
  final String comparisonReason;
}

/// Hasil lengkap komputasi pencarian jalur A* pada peta geografis Pulau Jawa, DKI Jakarta, & Banten.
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
    this.routeCandidates = const [],
    this.usesJalanTikus = false,
    this.usesOneWay = false,
    this.hasNoRoadAccess = false,
    this.isCompletelyOffRoad = false,
    this.offRoadWarningMessage,
    this.walkingConnectorPoints = const [],
    this.originWalkingConnectorPoints = const [],
    this.isSnappingPending = false,
    this.recommendJalanTikus = false,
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

  /// Jalur alternatif pembanding utama.
  final List<String> alternativeNodePath;
  final List<String> alternativeEdgePath;
  final double? alternativeEstimatedMinutes;
  final double? alternativeDistanceKm;

  /// Daftar lengkap rute optimal + 1-2 rute alternatif pembanding untuk panel analisis.
  final List<RouteAlternativeCandidate> routeCandidates;

  /// Bernilai true jika jalur optimal memanfaatkan ruas Jalan Tikus khusus motor.
  final bool usesJalanTikus;

  /// Bernilai true jika jalur optimal melewati ruas yang menerapkan aturan 1 arah.
  final bool usesOneWay;

  /// Bernilai true jika tujuan atau awal berada di luar jaringan jalan kendaraan
  /// (misalnya laut, gunung, hutan, atau area terisolasi tanpa jalur motor).
  final bool hasNoRoadAccess;

  /// Bernilai true jika tidak ada ruas jalan kendaraan yang bisa ditempuh sama sekali
  /// sehingga seluruh jalur ditampilkan sebagai titik-titik seperti jalur jalan kaki.
  final bool isCompletelyOffRoad;

  /// Pesan peringatan yang ditampilkan pada peta & panel detail ketika tidak ada jalur kendaraan.
  final String? offRoadWarningMessage;

  /// Segmen jalur titik-titik (gaya jalan kaki Google Maps) dari titik jalan terakhir
  /// menuju tujuan tanpa jalan (atau langsung Start → Goal saat tidak ada jalur sama sekali).
  final List<LatLng> walkingConnectorPoints;

  /// Segmen jalur titik-titik dari titik awal tanpa jalan menuju ruas jalan terdekat.
  final List<LatLng> originWalkingConnectorPoints;

  /// Bernilai true sementara geometri jalan raya asli OSRM masih diselaraskan secara asinkron.
  final bool isSnappingPending;

  /// Bernilai true jika jalan raya utama terhalang/tidak menjangkau tujuan,
  /// namun terdapat Jalan Tikus (gang motor) yang dapat mencapainya.
  final bool recommendJalanTikus;

  bool get hasAlternative =>
      alternativeNodePath.length >= 2 && alternativeEdgePath.isNotEmpty;

  /// Mengembalikan salinan [AStarResult] dengan pembaruan bidang terpilih tanpa
  /// mengubah hasil evaluasi A* inti.
  AStarResult copyWith({
    List<LatLng>? polylinePoints,
    bool? hasNoRoadAccess,
    bool? isCompletelyOffRoad,
    String? offRoadWarningMessage,
    List<LatLng>? walkingConnectorPoints,
    List<LatLng>? originWalkingConnectorPoints,
    bool? isSnappingPending,
    bool? recommendJalanTikus,
  }) {
    return AStarResult(
      found: found,
      originNodeId: originNodeId,
      destinationNodeId: destinationNodeId,
      nodePath: nodePath,
      edgePath: edgePath,
      polylinePoints: polylinePoints != null
          ? List<LatLng>.unmodifiable(polylinePoints)
          : this.polylinePoints,
      steps: steps,
      metrics: metrics,
      turnInstructions: turnInstructions,
      alternativeNodePath: alternativeNodePath,
      alternativeEdgePath: alternativeEdgePath,
      alternativeEstimatedMinutes: alternativeEstimatedMinutes,
      alternativeDistanceKm: alternativeDistanceKm,
      routeCandidates: routeCandidates,
      usesJalanTikus: usesJalanTikus,
      usesOneWay: usesOneWay,
      hasNoRoadAccess: hasNoRoadAccess ?? this.hasNoRoadAccess,
      isCompletelyOffRoad: isCompletelyOffRoad ?? this.isCompletelyOffRoad,
      offRoadWarningMessage:
          offRoadWarningMessage ?? this.offRoadWarningMessage,
      walkingConnectorPoints: walkingConnectorPoints != null
          ? List<LatLng>.unmodifiable(walkingConnectorPoints)
          : this.walkingConnectorPoints,
      originWalkingConnectorPoints: originWalkingConnectorPoints != null
          ? List<LatLng>.unmodifiable(originWalkingConnectorPoints)
          : this.originWalkingConnectorPoints,
      isSnappingPending: isSnappingPending ?? this.isSnappingPending,
      recommendJalanTikus: recommendJalanTikus ?? this.recommendJalanTikus,
    );
  }

  /// Mengembalikan salinan [AStarResult] dengan daftar titik polyline baru.
  AStarResult copyWithPolyline(List<LatLng> nextPolylinePoints) {
    return copyWith(polylinePoints: nextPolylinePoints);
  }
}
