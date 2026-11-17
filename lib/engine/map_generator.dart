import 'dart:collection';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../models/road_network.dart';
import '../models/waypoint.dart';

/// Hasil generasi peta jaringan jalan vektor metropolis yang kompleks & luas.
class GeneratedRoadScenario {
  const GeneratedRoadScenario({
    required this.map,
    required this.initialOriginNodeId,
    required this.waypoints,
  });

  final RoadNetworkMap map;
  final String initialOriginNodeId;
  final List<Waypoint> waypoints;
}

/// Generator peta jaringan jalan vektor berukuran 2800 x 1900 dengan 4 hierarki jalan
/// (tol layang, arteri, protokol, penghubung), bundaran, jembatan sungai, taman,
/// blok kota, serta 12 titik tujuan terhubung penuh.
class MapGenerator {
  const MapGenerator();

  static const Size worldSize = Size(2800, 1900);

  /// Menghasilkan skenario jaringan jalan kota kompleks berdasarkan [seed].
  GeneratedRoadScenario generate({int? seed}) {
    final rng = math.Random(seed);

    // 70+ simpul persimpangan, bundaran, dan simpang susun tol di kanvas 2800 x 1900.
    final rawNodeSpecs = <(String id, double x, double y, String? label, bool major)>[
      // Hub Pusat Rider & Lingkar Inti
      ('n_hub', 780, 960, 'Hub Pusat', true),
      ('n_w0', 180, 740, null, false),
      ('n_w1', 260, 480, 'Kota Tua Barat', true),
      ('n_w2', 460, 720, null, true),
      ('n_w3', 280, 1080, null, false),
      ('n_w4', 470, 1320, null, true),
      ('n_w5', 220, 1580, null, false),
      ('n_w6', 540, 1020, null, false),

      // Sektor Barat Laut & Waterfront Utara
      ('n_nw0', 220, 220, 'PIK Waterfront', true),
      ('n_nw1', 510, 290, 'Pasar Baru', true),
      ('n_nw2', 780, 220, null, true),
      ('n_nw3', 790, 540, null, true),
      ('n_nw4', 490, 500, null, false),
      ('n_nw5', 640, 390, null, false),
      ('n_nw6', 650, 730, null, false),

      // Koridor Utara & Pelabuhan
      ('n_n1', 1120, 210, null, true),
      ('n_n2', 1180, 460, 'Stasiun Gambir', true),
      ('n_n3', 1520, 230, null, true),
      ('n_n4', 1360, 340, null, false),
      ('n_n5', 970, 360, null, false),
      ('n_ne1', 1940, 210, 'Pelabuhan Sunda', true),
      ('n_ne2', 2360, 270, null, true),
      ('n_ne3', 2600, 460, null, false),
      ('n_ne4', 1730, 380, null, false),

      // Jantung Kota & Bundaran Senayan (4 simpul cincin bundaran)
      ('n_c1', 1020, 680, null, true),
      ('n_c2', 1060, 990, null, true),
      ('n_c3', 1360, 710, null, true),
      ('n_rb_n', 1480, 940, null, true),
      ('n_rb_w', 1400, 1020, null, true),
      ('n_rb_s', 1480, 1100, 'Bundaran Senayan', true),
      ('n_rb_e', 1560, 1020, null, true),
      ('n_c5', 860, 1270, 'Taman Menteng', true),
      ('n_c6', 1180, 1300, null, true),
      ('n_c7', 1240, 860, null, false),
      ('n_c8', 920, 840, null, false),

      // Koridor Sudirman, Industri Timur & Bandara
      ('n_e1', 1740, 540, null, true),
      ('n_e2', 1840, 820, 'Kawasan Sudirman', true),
      ('n_e3', 1800, 1160, null, true),
      ('n_e4', 2160, 560, null, true),
      ('n_e5', 2280, 880, 'Sentra Industri Timur', true),
      ('n_e6', 2180, 1240, null, true),
      ('n_fe1', 2520, 680, null, true),
      ('n_fe2', 2560, 1020, 'Bandara Halim Timur', true),
      ('n_fe3', 2500, 1380, null, false),
      ('n_e7', 1640, 720, null, false),
      ('n_e8', 2020, 700, null, false),
      ('n_e9', 2030, 1040, null, false),
      ('n_e10', 2380, 720, null, false),

      // Sektor Selatan & Kampus
      ('n_s0', 460, 1660, null, false),
      ('n_s1', 760, 1640, null, true),
      ('n_s2', 1140, 1620, null, true),
      ('n_s3', 1520, 1600, 'Terminal Selatan', true),
      ('n_s4', 1900, 1580, null, true),
      ('n_s5', 2280, 1620, 'Kampus Teknologi', true),
      ('n_s6', 960, 1460, null, false),
      ('n_s7', 1350, 1430, null, false),
      ('n_s8', 1690, 1400, null, false),
      ('n_s9', 2040, 1440, null, false),

      // Jaringan jalan pengumpan tambahan untuk rute alternatif rapat
      ('n_f1', 960, 530, null, false),
      ('n_f2', 1360, 520, null, false),
      ('n_f3', 1560, 440, null, false),
      ('n_f4', 1960, 410, null, false),
      ('n_f5', 1240, 1140, null, false),
      ('n_f6', 1640, 1220, null, false),
      ('n_f7', 660, 1460, null, false),
      ('n_f8', 680, 1180, null, false),
    ];

    final nodes = <RoadNode>[];
    final nodePos = <String, Offset>{};

    for (final spec in rawNodeSpecs) {
      final (id, bx, by, label, major) = spec;
      // Jangan acak posisi cincin Bundaran Senayan atau Hub Pusat agar simetri jalan tetap rapi.
      final lockPos = id == 'n_hub' || id.startsWith('n_rb_');
      final jx = lockPos ? 0.0 : (rng.nextDouble() - 0.5) * 32.0;
      final jy = lockPos ? 0.0 : (rng.nextDouble() - 0.5) * 28.0;
      final pos = Offset(
        (bx + jx).clamp(100.0, worldSize.width - 100.0),
        (by + jy).clamp(100.0, worldSize.height - 100.0),
      );
      nodes.add(
        RoadNode(
          id: id,
          position: pos,
          label: label,
          isMajorIntersection: major,
        ),
      );
      nodePos[id] = pos;
    }

    // 2. Definisikan 140+ ruas garis jalan bertingkat lengkap dengan nama jalan nyata.
    final rawEdges = <(String a, String b, RoadClass cls, double curve, String name)>[
      // Tol Lingkar Luar (Expressway)
      ('n_nw0', 'n_nw2', RoadClass.expressway, -28, 'Tol Lingkar Utara'),
      ('n_nw2', 'n_n1', RoadClass.expressway, -18, 'Tol Lingkar Utara'),
      ('n_n1', 'n_n3', RoadClass.expressway, -20, 'Tol Pelabuhan'),
      ('n_n3', 'n_ne1', RoadClass.expressway, 18, 'Tol Pelabuhan'),
      ('n_ne1', 'n_ne2', RoadClass.expressway, 24, 'Tol Tanjung Priok'),
      ('n_ne2', 'n_ne3', RoadClass.expressway, 30, 'Tol Cakung Timur'),
      ('n_ne3', 'n_fe1', RoadClass.expressway, 20, 'Tol Lingkar Timur'),
      ('n_fe1', 'n_fe2', RoadClass.expressway, 24, 'Tol Lingkar Timur'),
      ('n_fe2', 'n_fe3', RoadClass.expressway, 22, 'Tol Jagorawi Timur'),
      ('n_fe3', 'n_s5', RoadClass.expressway, 24, 'Tol Lingkar Selatan'),
      ('n_s5', 'n_s4', RoadClass.expressway, -14, 'Tol Lingkar Selatan'),
      ('n_s4', 'n_s3', RoadClass.expressway, 12, 'Tol TB Simatupang'),
      ('n_s3', 'n_s2', RoadClass.expressway, -14, 'Tol TB Simatupang'),
      ('n_s2', 'n_s1', RoadClass.expressway, 12, 'Tol Lingkar Selatan'),
      ('n_s1', 'n_s0', RoadClass.expressway, 16, 'Tol Lingkar Barat'),
      ('n_s0', 'n_w5', RoadClass.expressway, -22, 'Tol Lingkar Barat'),
      ('n_w5', 'n_w3', RoadClass.expressway, -20, 'Tol JORR Barat'),
      ('n_w3', 'n_w0', RoadClass.expressway, -18, 'Tol JORR Barat'),
      ('n_w0', 'n_w1', RoadClass.expressway, 20, 'Tol Bandara Barat'),
      ('n_w1', 'n_nw0', RoadClass.expressway, -22, 'Tol Pantai Indah'),

      // Tol Dalam Kota (Diagonal & Lintas Tengah)
      ('n_w2', 'n_hub', RoadClass.expressway, 0, 'Tol Dalam Kota'),
      ('n_hub', 'n_c2', RoadClass.expressway, -16, 'Tol Gatot Subroto'),
      ('n_c2', 'n_rb_w', RoadClass.expressway, 10, 'Tol Gatot Subroto'),
      ('n_rb_e', 'n_e3', RoadClass.expressway, -22, 'Tol MT Haryono'),
      ('n_e3', 'n_e6', RoadClass.expressway, 16, 'Tol Halim Raya'),
      ('n_e6', 'n_fe2', RoadClass.expressway, -16, 'Tol Halim Raya'),

      // Cincin Bundaran Senayan
      ('n_rb_n', 'n_rb_e', RoadClass.arterial, 22, 'Bundaran Senayan'),
      ('n_rb_e', 'n_rb_s', RoadClass.arterial, 22, 'Bundaran Senayan'),
      ('n_rb_s', 'n_rb_w', RoadClass.arterial, 22, 'Bundaran Senayan'),
      ('n_rb_w', 'n_rb_n', RoadClass.arterial, 22, 'Bundaran Senayan'),

      // Jalan Arteri Utama Utara-Selatan & Timur-Barat
      ('n_w1', 'n_nw1', RoadClass.arterial, 16, 'Jl. Hayam Wuruk'),
      ('n_nw1', 'n_nw5', RoadClass.arterial, 12, 'Jl. Gajah Mada'),
      ('n_nw5', 'n_nw3', RoadClass.arterial, 14, 'Jl. Veteran'),
      ('n_nw3', 'n_c1', RoadClass.arterial, -12, 'Jl. Merdeka Barat'),
      ('n_c1', 'n_c8', RoadClass.arterial, 0, 'Jl. MH Thamrin'),
      ('n_c8', 'n_c2', RoadClass.arterial, 0, 'Jl. MH Thamrin'),
      ('n_c2', 'n_f5', RoadClass.arterial, 12, 'Jl. Jend. Sudirman'),
      ('n_f5', 'n_c6', RoadClass.arterial, -10, 'Jl. Jend. Sudirman'),
      ('n_c6', 'n_s7', RoadClass.arterial, 10, 'Jl. Fatmawati'),
      ('n_s7', 'n_s3', RoadClass.arterial, 14, 'Jl. Pasar Minggu'),

      ('n_n2', 'n_f2', RoadClass.arterial, 10, 'Jl. Medan Merdeka Timur'),
      ('n_f2', 'n_c3', RoadClass.arterial, -12, 'Jl. Cikini Raya'),
      ('n_c3', 'n_rb_n', RoadClass.arterial, 14, 'Jl. HR Rasuna Said'),
      ('n_rb_s', 'n_f6', RoadClass.arterial, 12, 'Jl. Kapten Tendean'),
      ('n_f6', 'n_s8', RoadClass.arterial, -12, 'Jl. Mampang Prapatan'),
      ('n_s8', 'n_s4', RoadClass.arterial, 10, 'Jl. Raya Bogor'),

      ('n_e1', 'n_e2', RoadClass.arterial, -18, 'Jl. Jend. Ahmad Yani'),
      ('n_e2', 'n_e3', RoadClass.arterial, 16, 'Jl. DI Panjaitan'),
      ('n_e3', 'n_s9', RoadClass.arterial, -14, 'Jl. Kalimalang'),
      ('n_s9', 'n_s5', RoadClass.arterial, 14, 'Jl. Raya Pondok Gede'),
      ('n_e2', 'n_e5', RoadClass.arterial, -16, 'Jl. Bekasi Raya'),
      ('n_e5', 'n_fe2', RoadClass.arterial, 18, 'Jl. Raya Cakung'),

      ('n_w2', 'n_nw6', RoadClass.arterial, 12, 'Jl. Kyai Tapa'),
      ('n_nw6', 'n_nw3', RoadClass.arterial, -14, 'Jl. Tomang Raya'),
      ('n_nw3', 'n_n5', RoadClass.arterial, 10, 'Jl. Hasyim Ashari'),
      ('n_n5', 'n_n2', RoadClass.arterial, -10, 'Jl. Ir. H. Juanda'),
      ('n_n2', 'n_f3', RoadClass.arterial, 14, 'Jl. Gunung Sahari'),
      ('n_f3', 'n_e1', RoadClass.arterial, 16, 'Jl. Pramuka'),
      ('n_e1', 'n_e4', RoadClass.arterial, -14, 'Jl. Pemuda'),
      ('n_e4', 'n_fe1', RoadClass.arterial, 14, 'Jl. Perintis Kemerdekaan'),

      // Koridor Selatan & Taman Menteng
      ('n_hub', 'n_f8', RoadClass.arterial, -14, 'Jl. Palmerah'),
      ('n_f8', 'n_c5', RoadClass.arterial, 12, 'Jl. Sisingamangaraja'),
      ('n_c5', 'n_c6', RoadClass.arterial, -12, 'Jl. Pangeran Antasari'),
      ('n_c5', 'n_f7', RoadClass.avenue, 10, 'Jl. Kemang Raya'),
      ('n_f7', 'n_s1', RoadClass.avenue, -12, 'Jl. Cilandak'),

      // Jalan Protokol Penghubung & Jembatan Sungai Ciliwung
      ('n_w0', 'n_w2', RoadClass.avenue, 14, 'Jl. Daan Mogot'),
      ('n_w2', 'n_nw4', RoadClass.avenue, -12, 'Jl. S. Parman'),
      ('n_nw4', 'n_nw1', RoadClass.avenue, 14, 'Jl. Latumeten'),
      ('n_nw4', 'n_nw5', RoadClass.street, 0, 'Jl. Jembatan Besi'),
      ('n_nw5', 'n_nw2', RoadClass.avenue, -14, 'Jl. Mangga Besar'),
      ('n_nw2', 'n_n5', RoadClass.avenue, 10, 'Jl. Pangeran Jayakarta'),
      ('n_n5', 'n_n1', RoadClass.avenue, -8, 'Jl. Pasar Baru'),
      ('n_n1', 'n_n4', RoadClass.avenue, 12, 'Jl. Gunung Sahari Utara'),
      ('n_n4', 'n_n2', RoadClass.avenue, -10, 'Jl. Dr. Sutomo'),
      ('n_n4', 'n_n3', RoadClass.avenue, 10, 'Jl. RE Martadinata'),
      ('n_n3', 'n_ne4', RoadClass.avenue, -12, 'Jl. Yos Sudarso'),
      ('n_ne4', 'n_ne1', RoadClass.avenue, 14, 'Jl. Enggano'),
      ('n_ne4', 'n_f3', RoadClass.avenue, 12, 'Jl. Letjen Suprapto'),
      ('n_ne4', 'n_f4', RoadClass.avenue, -12, 'Jl. Sunter Agung'),
      ('n_f4', 'n_ne2', RoadClass.avenue, 16, 'Jl. Kelapa Gading'),
      ('n_f4', 'n_e4', RoadClass.avenue, 18, 'Jl. Boulevard Raya'),
      ('n_f4', 'n_e1', RoadClass.street, -12, 'Jl. Cempaka Putih'),

      ('n_nw6', 'n_hub', RoadClass.avenue, 14, 'Jembatan Petamburan'),
      ('n_nw6', 'n_c8', RoadClass.street, -10, 'Jl. Kebon Sirih'),
      ('n_nw3', 'n_f1', RoadClass.avenue, 8, 'Jl. Budi Kemuliaan'),
      ('n_f1', 'n_n2', RoadClass.avenue, -10, 'Jl. Veteran Raya'),
      ('n_f1', 'n_c1', RoadClass.street, 0, 'Jl. Kebon Kacang'),
      ('n_f1', 'n_f2', RoadClass.avenue, 12, 'Jl. Cut Meutia'),
      ('n_c1', 'n_f2', RoadClass.street, -10, 'Jl. Menteng Raya'),
      ('n_c1', 'n_c3', RoadClass.avenue, 14, 'Jl. Diponegoro'),
      ('n_c3', 'n_e7', RoadClass.avenue, -10, 'Jembatan Manggarai'),
      ('n_e7', 'n_e1', RoadClass.avenue, 14, 'Jl. Matraman Raya'),
      ('n_e7', 'n_e2', RoadClass.avenue, 12, 'Jl. Jatinegara'),
      ('n_e7', 'n_rb_n', RoadClass.avenue, -12, 'Jl. Casablanca'),
      ('n_c3', 'n_c7', RoadClass.street, 8, 'Jl. Imam Bonjol'),
      ('n_c7', 'n_c8', RoadClass.street, 0, 'Jl. Sudirman Barat'),
      ('n_c7', 'n_c2', RoadClass.street, 10, 'Jl. Bendungan Hilir'),
      ('n_c7', 'n_rb_w', RoadClass.avenue, -10, 'Jembatan Semanggi'),
      ('n_c7', 'n_rb_n', RoadClass.street, 8, 'Jl. Karet Pedurenan'),

      ('n_hub', 'n_w6', RoadClass.street, 10, 'Jl. Kemanggisan'),
      ('n_w6', 'n_w2', RoadClass.street, -8, 'Jl. Tanjung Duren'),
      ('n_w6', 'n_w3', RoadClass.avenue, 14, 'Jl. Panjang Arteri'),
      ('n_w6', 'n_w4', RoadClass.avenue, -14, 'Jl. Kebayoran Lama'),
      ('n_w4', 'n_f8', RoadClass.avenue, 12, 'Jl. Pakubuwono'),
      ('n_w4', 'n_w5', RoadClass.street, 14, 'Jl. Ciputat Raya'),
      ('n_w4', 'n_s0', RoadClass.avenue, -16, 'Jl. Pondok Indah'),
      ('n_w4', 'n_f7', RoadClass.street, 10, 'Jl. Radio Dalam'),
      ('n_f8', 'n_c2', RoadClass.street, 10, 'Jl. Asia Afrika'),
      ('n_c5', 'n_s6', RoadClass.avenue, 8, 'Jl. Wijaya'),
      ('n_s6', 'n_c6', RoadClass.street, -8, 'Jl. Dharmawangsa'),
      ('n_s6', 'n_s2', RoadClass.avenue, 12, 'Jl. Ampera Raya'),
      ('n_s6', 'n_f7', RoadClass.street, 0, 'Jl. Bangka Raya'),
      ('n_f7', 'n_s0', RoadClass.street, 14, 'Jl. Karang Tengah'),
      ('n_f5', 'n_c5', RoadClass.street, 12, 'Jl. Wolter Monginsidi'),
      ('n_f5', 'n_rb_s', RoadClass.street, -10, 'Jl. Gunawarman'),
      ('n_c6', 'n_f6', RoadClass.avenue, 12, 'Jl. Kemang Timur'),
      ('n_s7', 'n_s2', RoadClass.street, -10, 'Jl. Pejaten Barat'),
      ('n_s7', 'n_f6', RoadClass.street, 10, 'Jl. Warung Buncit'),
      ('n_f6', 'n_e3', RoadClass.avenue, -14, 'Jl. Pancoran'),
      ('n_s8', 'n_s3', RoadClass.street, 12, 'Jl. Kalibata'),
      ('n_s8', 'n_e3', RoadClass.avenue, 12, 'Jl. Dewi Sartika'),
      ('n_s8', 'n_s9', RoadClass.street, -10, 'Jl. Condet Raya'),
      ('n_s9', 'n_s4', RoadClass.street, 10, 'Jl. Kramat Jati'),
      ('n_s9', 'n_e6', RoadClass.avenue, 12, 'Jl. Makasar'),
      ('n_e3', 'n_e9', RoadClass.street, 10, 'Jl. Pahlawan Revolusi'),
      ('n_e9', 'n_e6', RoadClass.street, -10, 'Jl. Pondok Bambu'),
      ('n_e9', 'n_e5', RoadClass.avenue, 12, 'Jl. I Gusti Ngurah Rai'),
      ('n_e9', 'n_e2', RoadClass.street, -10, 'Jl. Klender'),
      ('n_e2', 'n_e8', RoadClass.avenue, 10, 'Jembatan Sunter Timur'),
      ('n_e8', 'n_e1', RoadClass.street, -10, 'Jl. Kayu Putih'),
      ('n_e8', 'n_e4', RoadClass.avenue, 12, 'Jl. Pulomas'),
      ('n_e8', 'n_e5', RoadClass.street, 10, 'Jl. Pegangsaan Dua'),
      ('n_e4', 'n_e10', RoadClass.street, 8, 'Jl. Tipar Cakung'),
      ('n_e10', 'n_fe1', RoadClass.street, -10, 'Jl. Pegangsaan Indah'),
      ('n_e10', 'n_e5', RoadClass.avenue, 10, 'Jl. KRT Radjiman'),
      ('n_e10', 'n_ne3', RoadClass.street, 14, 'Jl. Marunda'),
      ('n_e5', 'n_fe1', RoadClass.avenue, -14, 'Jl. Cakung Cilincing'),
      ('n_e6', 'n_fe3', RoadClass.avenue, 16, 'Jl. Raya Hankam'),
      ('n_fe2', 'n_e6', RoadClass.street, 10, 'Jl. Lubang Buaya'),
      ('n_s4', 'n_s5', RoadClass.avenue, 14, 'Jl. Taman Mini'),

      // Jalan Lingkungan Tambahan Sektor Barat & Timur-Selatan
      ('n_nw0', 'n_nw1', RoadClass.street, 12, 'Jl. Pluit Selatan'),
      ('n_w1', 'n_nw4', RoadClass.street, -10, 'Jl. Pangeran Tubagus'),
      ('n_w0', 'n_nw4', RoadClass.street, 14, 'Jl. Pesing Koneng'),
      ('n_f2', 'n_f3', RoadClass.street, 10, 'Jl. Senen Raya'),
      ('n_ne1', 'n_f4', RoadClass.street, 12, 'Jl. Danau Sunter'),
      ('n_nw2', 'n_n1', RoadClass.street, 8, 'Jl. Mangga Dua Raya'),
      ('n_nw1', 'n_nw2', RoadClass.street, -10, 'Jl. Ancol Barat'),
      ('n_n3', 'n_ne2', RoadClass.street, 14, 'Jl. Kelapa Hibrida'),
      ('n_w2', 'n_w3', RoadClass.avenue, 10, 'Jl. Meruya Ilir'),
      ('n_w3', 'n_f8', RoadClass.street, 14, 'Jl. Ciledug Raya'),
      ('n_f8', 'n_s6', RoadClass.street, -10, 'Jl. Gandaria Tengah'),
      ('n_s1', 'n_f7', RoadClass.street, 10, 'Jl. Fatmawati Barat'),
      ('n_s2', 'n_s3', RoadClass.avenue, 10, 'Jl. TB Simatupang Lokal'),
      ('n_rb_e', 'n_f6', RoadClass.street, -8, 'Jl. Mega Kuningan'),
      ('n_rb_n', 'n_c8', RoadClass.street, 10, 'Jl. Jenderal Sudirman Kav'),
      ('n_fe2', 'n_s5', RoadClass.avenue, -12, 'Jl. Pondok Gede Timur'),
      ('n_f3', 'n_n4', RoadClass.street, 10, 'Jl. Kemayoran Gempol'),
      ('n_c6', 'n_f5', RoadClass.street, -8, 'Jl. Blok M Mall'),
      ('n_f3', 'n_c3', RoadClass.street, 12, 'Jl. Salemba Raya'),
      ('n_c8', 'n_f1', RoadClass.street, -10, 'Jl. Kebon Sirih Barat'),
    ];

    final edges = <RoadEdge>[];
    for (int i = 0; i < rawEdges.length; i++) {
      final (aId, bId, roadClass, curveOffset, roadName) = rawEdges[i];
      final posA = nodePos[aId];
      final posB = nodePos[bId];
      if (posA == null || posB == null) continue;

      Offset? controlPoint;
      if (curveOffset.abs() > 0.5) {
        final mid = Offset((posA.dx + posB.dx) / 2, (posA.dy + posB.dy) / 2);
        final delta = posB - posA;
        final len = math.max(1.0, delta.distance);
        final normal = Offset(-delta.dy / len, delta.dx / len);
        controlPoint = mid + normal * curveOffset;
      }

      final roll = rng.nextDouble();
      final RoadTraffic traffic;
      if (roadClass == RoadClass.street && roll < 0.06) {
        traffic = RoadTraffic.blocked;
      } else if (roll <
          (roadClass == RoadClass.expressway
              ? 0.08
              : roadClass == RoadClass.arterial
              ? 0.16
              : 0.22)) {
        traffic = RoadTraffic.padat;
      } else if (roll < 0.44) {
        traffic = RoadTraffic.sedang;
      } else {
        traffic = RoadTraffic.lancar;
      }

      edges.add(
        RoadEdge(
          id: 'e_$i',
          fromNodeId: aId,
          toNodeId: bId,
          roadClass: roadClass,
          traffic: traffic,
          lengthUnits: RoadNetworkMap.computeEdgeLength(posA, posB, controlPoint),
          roadName: roadName,
          controlPoint: controlPoint,
        ),
      );
    }

    // 3. 12 titik tujuan (waypoints) tersebar di seluruh area kota 2800 x 1900.
    final waypointDefs = <(
      String id,
      String nodeId,
      String name,
      String district,
      WaypointCategory category,
      Color color,
    )>[
      (
        'wp_gambir',
        'n_n2',
        'Stasiun Gambir',
        'Koridor Transit Pusat',
        WaypointCategory.transit,
        const Color(0xFF0284C7),
      ),
      (
        'wp_pasar',
        'n_nw1',
        'Pasar Baru',
        'Zona Niaga Utara',
        WaypointCategory.commercial,
        const Color(0xFFF59E0B),
      ),
      (
        'wp_kotatua',
        'n_w1',
        'Kota Tua Barat',
        'Distrik Wisata & Niaga',
        WaypointCategory.commercial,
        const Color(0xFFD97706),
      ),
      (
        'wp_pik',
        'n_nw0',
        'PIK Waterfront',
        'Pesisir Barat Laut',
        WaypointCategory.park,
        const Color(0xFF14B8A6),
      ),
      (
        'wp_pelabuhan',
        'n_ne1',
        'Pelabuhan Sunda',
        'Sektor Logistik Utara',
        WaypointCategory.logistics,
        const Color(0xFF0EA5E9),
      ),
      (
        'wp_senayan',
        'n_rb_s',
        'Bundaran Senayan',
        'Jantung Distrik Bisnis',
        WaypointCategory.business,
        const Color(0xFF5B4DFF),
      ),
      (
        'wp_sudirman',
        'n_e2',
        'Kawasan Sudirman',
        'Koridor Perkantoran Timur',
        WaypointCategory.business,
        const Color(0xFF6366F1),
      ),
      (
        'wp_industri',
        'n_e5',
        'Sentra Industri Timur',
        'Zona Logistik Timur',
        WaypointCategory.logistics,
        const Color(0xFF06B6D4),
      ),
      (
        'wp_halim',
        'n_fe2',
        'Bandara Halim Timur',
        'Terminal Udara Timur',
        WaypointCategory.transit,
        const Color(0xFF3B82F6),
      ),
      (
        'wp_menteng',
        'n_c5',
        'Taman Menteng',
        'Kawasan Hijau Tengah',
        WaypointCategory.park,
        const Color(0xFF10B981),
      ),
      (
        'wp_terminal',
        'n_s3',
        'Terminal Selatan',
        'Gerbang Transit Selatan',
        WaypointCategory.transit,
        const Color(0xFFEC4899),
      ),
      (
        'wp_kampus',
        'n_s5',
        'Kampus Teknologi',
        'Zona Riset Tenggara',
        WaypointCategory.campus,
        const Color(0xFF8B5CF6),
      ),
    ];

    const originNodeId = 'n_hub';
    _ensureReachability(
      nodes: nodes,
      edges: edges,
      originNodeId: originNodeId,
      targetNodeIds: waypointDefs.map((w) => w.$2).toSet(),
    );

    final waypoints = waypointDefs.map((def) {
      final (id, nodeId, name, district, category, color) = def;
      return Waypoint(
        id: id,
        name: name,
        district: district,
        nodeId: nodeId,
        position: nodePos[nodeId]!,
        category: category,
        trafficBadge: _assessNodeTraffic(nodeId, edges),
        accentColor: color,
      );
    }).toList(growable: false);

    // 4. Sungai kota berkelok & taman/blok bangunan vektor.
    final riverPath = <Offset>[
      const Offset(0, 820),
      const Offset(420, 770),
      const Offset(860, 890),
      const Offset(1340, 910),
      const Offset(1860, 740),
      const Offset(2340, 790),
      const Offset(2800, 670),
    ];

    final parksAndBlocks = <MapLandmarkShape>[
      const MapLandmarkShape(
        rect: Rect.fromLTWH(800, 1140, 210, 140),
        isPark: true,
        cornerRadius: 38,
      ),
      const MapLandmarkShape(
        rect: Rect.fromLTWH(1140, 600, 160, 120),
        isPark: true,
        cornerRadius: 30,
      ),
      const MapLandmarkShape(
        rect: Rect.fromLTWH(2000, 1300, 210, 145),
        isPark: true,
        cornerRadius: 40,
      ),
      const MapLandmarkShape(
        rect: Rect.fromLTWH(340, 340, 145, 110),
        isPark: true,
        cornerRadius: 30,
      ),
      const MapLandmarkShape(
        rect: Rect.fromLTWH(1600, 280, 160, 100),
        isPark: true,
        cornerRadius: 28,
      ),
      const MapLandmarkShape(
        rect: Rect.fromLTWH(560, 560, 125, 95),
        isPark: false,
        cornerRadius: 16,
      ),
      const MapLandmarkShape(
        rect: Rect.fromLTWH(840, 270, 130, 80),
        isPark: false,
        cornerRadius: 14,
      ),
      const MapLandmarkShape(
        rect: Rect.fromLTWH(1410, 260, 145, 85),
        isPark: false,
        cornerRadius: 16,
      ),
      const MapLandmarkShape(
        rect: Rect.fromLTWH(1570, 820, 155, 110),
        isPark: false,
        cornerRadius: 18,
      ),
      const MapLandmarkShape(
        rect: Rect.fromLTWH(1960, 580, 150, 95),
        isPark: false,
        cornerRadius: 18,
      ),
      const MapLandmarkShape(
        rect: Rect.fromLTWH(1380, 1260, 165, 105),
        isPark: false,
        cornerRadius: 16,
      ),
      const MapLandmarkShape(
        rect: Rect.fromLTWH(400, 1120, 135, 110),
        isPark: false,
        cornerRadius: 16,
      ),
      const MapLandmarkShape(
        rect: Rect.fromLTWH(2180, 390, 140, 95),
        isPark: false,
        cornerRadius: 16,
      ),
      const MapLandmarkShape(
        rect: Rect.fromLTWH(2340, 1110, 145, 110),
        isPark: false,
        cornerRadius: 18,
      ),
      const MapLandmarkShape(
        rect: Rect.fromLTWH(820, 1460, 135, 95),
        isPark: false,
        cornerRadius: 16,
      ),
    ];

    const districts = <DistrictWatermark>[
      DistrictWatermark(title: 'PESISIR BARAT LAUT', position: Offset(440, 200)),
      DistrictWatermark(title: 'KORIDOR PELABUHAN', position: Offset(1640, 170)),
      DistrictWatermark(title: 'PUSAT PEMERINTAHAN', position: Offset(1080, 590)),
      DistrictWatermark(title: 'SEGITIGA EMAS SUDIRMAN', position: Offset(1620, 960)),
      DistrictWatermark(title: 'KAWASAN INDUSTRI TIMUR', position: Offset(2340, 800)),
      DistrictWatermark(title: 'KORIDOR SELATAN', position: Offset(1320, 1540)),
      DistrictWatermark(title: 'KEBAYORAN BARAT', position: Offset(580, 1390)),
    ];

    final map = RoadNetworkMap(
      worldSize: worldSize,
      nodes: nodes,
      edges: edges,
      parksAndBlocks: parksAndBlocks,
      riverPath: riverPath,
      districts: districts,
    );

    return GeneratedRoadScenario(
      map: map,
      initialOriginNodeId: originNodeId,
      waypoints: waypoints,
    );
  }

  void _ensureReachability({
    required List<RoadNode> nodes,
    required List<RoadEdge> edges,
    required String originNodeId,
    required Set<String> targetNodeIds,
  }) {
    Set<String> bfsReachable() {
      final adj = <String, List<RoadEdge>>{
        for (final n in nodes) n.id: <RoadEdge>[],
      };
      for (final e in edges) {
        if (!e.isTraversable) continue;
        adj[e.fromNodeId]?.add(e);
        adj[e.toNodeId]?.add(e);
      }

      final visited = <String>{originNodeId};
      final queue = Queue<String>()..add(originNodeId);
      while (queue.isNotEmpty) {
        final curr = queue.removeFirst();
        for (final e in adj[curr] ?? const <RoadEdge>[]) {
          final next = e.fromNodeId == curr ? e.toNodeId : e.fromNodeId;
          if (visited.add(next)) {
            queue.add(next);
          }
        }
      }
      return visited;
    }

    var reachable = bfsReachable();
    if (targetNodeIds.every(reachable.contains)) return;

    for (int i = 0; i < edges.length; i++) {
      if (edges[i].traffic == RoadTraffic.blocked) {
        edges[i] = edges[i].copyWith(traffic: RoadTraffic.sedang);
        reachable = bfsReachable();
        if (targetNodeIds.every(reachable.contains)) return;
      }
    }
  }

  TrafficBadge _assessNodeTraffic(String nodeId, List<RoadEdge> edges) {
    final connected = edges.where(
      (e) => e.fromNodeId == nodeId || e.toNodeId == nodeId,
    );
    int score = 0;
    int count = 0;
    for (final e in connected) {
      if (!e.isTraversable) continue;
      count++;
      score += switch (e.traffic) {
        RoadTraffic.lancar => 0,
        RoadTraffic.sedang => 1,
        RoadTraffic.padat => 2,
        RoadTraffic.blocked => 3,
      };
    }
    if (count == 0) return TrafficBadge.sedang;
    final avg = score / count;
    if (avg >= 1.15) return TrafficBadge.padat;
    if (avg >= 0.55) return TrafficBadge.sedang;
    return TrafficBadge.lancar;
  }
}
