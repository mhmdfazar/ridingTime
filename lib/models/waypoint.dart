import 'package:material_ui/material_ui.dart';

/// Kategori lokasi titik tujuan di peta kota.
enum WaypointCategory {
  hub,
  transit,
  commercial,
  business,
  logistics,
  park,
  campus,
  custom,
}

/// Tingkat kepadatan jalur di sekitar titik tujuan.
enum TrafficBadge {
  lancar,
  sedang,
  padat,
}

/// Titik tujuan (waypoint) interaktif yang terhubung ke sebuah simpul jalan pada peta vektor.
@immutable
class Waypoint {
  const Waypoint({
    required this.id,
    required this.name,
    required this.district,
    required this.nodeId,
    required this.position,
    required this.category,
    required this.trafficBadge,
    required this.accentColor,
    this.isCustomPin = false,
  });

  final String id;
  final String name;
  final String district;

  /// ID simpul [RoadNode] di dalam graf jaringan jalan kota.
  final String nodeId;

  /// Posisi piksel dunia (world coordinate) pada kanvas peta vektor.
  final Offset position;

  final WaypointCategory category;
  final TrafficBadge trafficBadge;
  final Color accentColor;
  final bool isCustomPin;

  IconData get icon {
    switch (category) {
      case WaypointCategory.hub:
        return Icons.sports_motorsports_rounded;
      case WaypointCategory.transit:
        return Icons.train_rounded;
      case WaypointCategory.commercial:
        return Icons.storefront_rounded;
      case WaypointCategory.business:
        return Icons.apartment_rounded;
      case WaypointCategory.logistics:
        return Icons.local_shipping_rounded;
      case WaypointCategory.park:
        return Icons.park_rounded;
      case WaypointCategory.campus:
        return Icons.school_rounded;
      case WaypointCategory.custom:
        return Icons.push_pin_rounded;
    }
  }

  String get categoryLabel {
    switch (category) {
      case WaypointCategory.hub:
        return 'Hub';
      case WaypointCategory.transit:
        return 'Transit';
      case WaypointCategory.commercial:
        return 'Niaga';
      case WaypointCategory.business:
        return 'Bisnis';
      case WaypointCategory.logistics:
        return 'Logistik';
      case WaypointCategory.park:
        return 'Taman';
      case WaypointCategory.campus:
        return 'Kampus';
      case WaypointCategory.custom:
        return 'Kustom';
    }
  }

  String get trafficLabel {
    switch (trafficBadge) {
      case TrafficBadge.lancar:
        return 'Lancar';
      case TrafficBadge.sedang:
        return 'Sedang';
      case TrafficBadge.padat:
        return 'Padat';
    }
  }
}
