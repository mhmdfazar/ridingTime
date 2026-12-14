import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

/// Kategori lokasi titik Start/Goal State di peta Pulau Jawa, DKI Jakarta, & Banten.
enum WaypointCategory {
  hub,
  transit,
  commercial,
  business,
  logistics,
  park,
  campus,
  school,
  hospital,
  road,
  residential,
  custom,
}

/// Tingkat kepadatan jalur di sekitar titik Goal State.
enum TrafficBadge {
  lancar,
  sedang,
  padat,
}

/// Titik Goal State (waypoint) interaktif yang terhubung ke simpul geografis nyata
/// di wilayah Kota Serang & Kabupaten Serang.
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
    this.showOnDefaultMap = false,
  });

  final String id;
  final String name;
  final String district;

  /// ID simpul [RoadNode] di dalam graf jaringan jalan.
  final String nodeId;

  /// Koordinat geografis nyata ([LatLng]) pada peta Pulau Jawa.
  final LatLng position;

  final WaypointCategory category;
  final TrafficBadge trafficBadge;
  final Color accentColor;
  final bool isCustomPin;

  /// True hanya untuk landmark representatif (kota besar Banten/Jakarta/Jawa)
  /// agar tampilan peta default tetap bersih dan tidak penuh pin.
  final bool showOnDefaultMap;

  IconData get icon {
    switch (category) {
      case WaypointCategory.hub:
        return Icons.location_city_rounded;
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
      case WaypointCategory.school:
        return Icons.menu_book_rounded;
      case WaypointCategory.hospital:
        return Icons.local_hospital_rounded;
      case WaypointCategory.road:
        return Icons.add_road_rounded;
      case WaypointCategory.residential:
        return Icons.holiday_village_rounded;
      case WaypointCategory.custom:
        return Icons.push_pin_rounded;
    }
  }

  String get categoryLabel {
    switch (category) {
      case WaypointCategory.hub:
        return 'Pusat';
      case WaypointCategory.transit:
        return 'Transportasi';
      case WaypointCategory.commercial:
        return 'Niaga';
      case WaypointCategory.business:
        return 'Fasilitas Umum';
      case WaypointCategory.logistics:
        return 'Industri';
      case WaypointCategory.park:
        return 'Wisata';
      case WaypointCategory.campus:
        return 'Kampus';
      case WaypointCategory.school:
        return 'Sekolah';
      case WaypointCategory.hospital:
        return 'Kesehatan';
      case WaypointCategory.road:
        return 'Jalan / Simpang';
      case WaypointCategory.residential:
        return 'Perumahan';
      case WaypointCategory.custom:
        return 'Lokasi Kustom';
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
