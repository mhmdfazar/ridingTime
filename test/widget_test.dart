import 'package:flutter/foundation.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:riding_time/app.dart';
import 'package:riding_time/controllers/navigation_controller.dart';
import 'package:riding_time/core/theme/app_theme.dart';
import 'package:riding_time/models/ride_state.dart';
import 'package:riding_time/models/road_network.dart';
import 'package:riding_time/models/waypoint.dart';
import 'package:riding_time/screens/history_screen.dart';
import 'package:riding_time/screens/search_screen.dart';
import 'package:riding_time/screens/settings_screen.dart';
import 'package:riding_time/screens/splash_screen.dart';
import 'package:riding_time/services/history_storage.dart';
import 'package:riding_time/services/place_search_service.dart';
import 'package:riding_time/widgets/common/animated_theme_toggle.dart';
import 'package:riding_time/widgets/common/floating_glass_navbar.dart';
import 'package:riding_time/widgets/common/glow_button.dart';
import 'package:riding_time/widgets/common/top_toast.dart';
import 'package:riding_time/widgets/dashboard/astar_explanation_sheet.dart';
import 'package:riding_time/widgets/dashboard/astar_formula_panel.dart';
import 'package:riding_time/widgets/dashboard/route_analysis_section.dart';
import 'package:riding_time/widgets/dashboard/waypoint_list_panel.dart';
import 'package:riding_time/widgets/map/road_map_canvas.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });
  testWidgets(
    'ridingTime runs real FlutterMap bounded to Kota & Kab. Serang, Goal State UI, interactive A* explanation modal, rider simulation & viewports',
    (WidgetTester tester) async {
      final controller = NavigationController(storage: HistoryStorage.memory());
      addTearDown(controller.dispose);

      // 1. Desktop viewport (1440 x 900) - Splash Intro -> Iris Reveal -> Beranda
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(RidingTimeApp(controller: controller));
      await tester.pump(const Duration(milliseconds: 200));

      expect(find.byType(SplashIntroScreen), findsOneWidget);
      expect(find.text('ridingTime'), findsOneWidget);

      await tester.pump(const Duration(milliseconds: 1200));
      await tester.pump(const Duration(milliseconds: 240));
      expect(find.byType(ClipPath), findsWidgets);
      expect(find.text('Mau riding kemana hari ini?'), findsOneWidget);

      await tester.pump(const Duration(milliseconds: 620));
      await tester.pump(const Duration(milliseconds: 600));

      expect(find.byType(SplashIntroScreen), findsNothing);
      expect(find.byType(FloatingGlassNavbar), findsOneWidget);
      expect(find.byType(AnimatedThemeToggleButton), findsOneWidget);
      expect(find.text('Mau riding kemana hari ini?'), findsOneWidget);
      expect(find.text('Buka Peta Navigasi'), findsOneWidget);
      expect(find.text('Graf Rute A*'), findsOneWidget);
      expect(find.text('Penjelasan A*'), findsOneWidget);
      expect(find.text('Kategori Goal State'), findsOneWidget);
      expect(find.text('Goal State Populer Serang'), findsOneWidget);

      // Uji modal interaktif Penjelasan A* dari Beranda (termasuk Alasan, Perbandingan Rute, & Kesimpulan).
      await tester.tap(find.text('Penjelasan A*'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.byType(AStarExplanationSheetBody), findsOneWidget);
      expect(find.text('Penjelasan Algoritma A* & Goal State'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Alasan Pengambilan Rute Terpilih'),
        220,
        scrollable: find.descendant(
          of: find.byType(AStarExplanationSheetBody),
          matching: find.byType(Scrollable),
        ),
      );
      expect(find.text('Alasan Pengambilan Rute Terpilih'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Perbandingan Rute'),
        220,
        scrollable: find.descendant(
          of: find.byType(AStarExplanationSheetBody),
          matching: find.byType(Scrollable),
        ),
      );
      expect(find.text('Perbandingan Rute'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Kesimpulan'),
        220,
        scrollable: find.descendant(
          of: find.byType(AStarExplanationSheetBody),
          matching: find.byType(Scrollable),
        ),
      );
      expect(find.text('Kesimpulan'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Alun-Alun → Kramatwatu'),
        220,
        scrollable: find.descendant(
          of: find.byType(AStarExplanationSheetBody),
          matching: find.byType(Scrollable),
        ),
      );
      await tester.ensureVisible(find.text('Alun-Alun → Kramatwatu'));
      await tester.pump(const Duration(milliseconds: 150));
      expect(find.text('Alun-Alun → Kramatwatu'), findsOneWidget);
      await tester.tap(find.text('Alun-Alun → Kramatwatu'));
      await tester.pump(const Duration(milliseconds: 200));
      expect(controller.selectedWaypoint?.name, 'Kramatwatu');
      await tester.tap(find.byTooltip('Tutup'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));

      // Uji tab Cari (SearchScreen) dengan Goal State wilayah Serang.
      await tester.tap(find.text('Cari'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 550));
      expect(controller.currentTab, AppViewTab.search);
      expect(find.byType(SearchScreen), findsOneWidget);
      expect(find.text('Cari Goal State'), findsOneWidget);

      await tester.enterText(find.byType(TextField), 'unpam');
      await tester.pump(const Duration(milliseconds: 150));
      expect(find.textContaining('Universitas Pamulang'), findsWidgets);

      await tester.enterText(find.byType(TextField), 'fikes uniba');
      await tester.pump(const Duration(milliseconds: 150));
      expect(find.textContaining('FIKES UNIBA'), findsWidgets);

      await tester.enterText(find.byType(TextField), 'fkip uniba');
      await tester.pump(const Duration(milliseconds: 150));
      expect(find.textContaining('FKIP UNIBA'), findsWidgets);

      await tester.enterText(find.byType(TextField), 'alun2');
      await tester.pump(const Duration(milliseconds: 150));
      expect(find.text('Alun-Alun Kota Serang'), findsWidgets);

      await tester.enterText(find.byType(TextField), 'Ciruas');
      await tester.pump(const Duration(milliseconds: 150));
      expect(find.text('Ciruas'), findsWidgets);

      await tester.tap(find.byTooltip('Simpan Rute').first);
      await tester.pump(const Duration(milliseconds: 150));

      // Uji tab Riwayat (HistoryScreen).
      await tester.tap(find.text('Riwayat'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 550));
      expect(controller.currentTab, AppViewTab.history);
      expect(find.byType(HistoryScreen), findsOneWidget);
      expect(find.text('Riwayat Perjalanan'), findsOneWidget);

      // Uji tab Settings + toggle tema + mode bersih hambatan jalan.
      await tester.tap(find.text('Settings'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 550));
      await tester.pump(const Duration(milliseconds: 600));
      expect(controller.currentTab, AppViewTab.settings);
      expect(find.byType(SettingsScreen), findsOneWidget);
      expect(find.text('Pengaturan'), findsOneWidget);

      await tester.tap(find.text('Tema Tampilan'));
      await tester.pump(const Duration(milliseconds: 450));
      expect(controller.isDarkMode, isTrue);

      await tester.tap(find.text('Tema Tampilan'));
      await tester.pump(const Duration(milliseconds: 450));
      expect(controller.isDarkMode, isFalse);

      await tester.ensureVisible(find.text('Hambatan Jalan'));
      await tester.pump();
      await tester.tap(find.text('Hambatan Jalan'));
      await tester.pump(const Duration(milliseconds: 200));
      expect(controller.isNoObstaclesMode, isTrue);
      expect(
        controller.map.edges.every((e) => e.traffic == RoadTraffic.lancar),
        isTrue,
      );
      await tester.tap(find.text('Hambatan Jalan'));
      await tester.pump(const Duration(milliseconds: 200));
      expect(controller.isNoObstaclesMode, isFalse);

      // Pastikan grup terpisah "Pengaturan Perutean" sudah dihapus & sakelar berada di "Peta & Sistem".
      expect(find.text('Pengaturan Perutean A* (Motor)'), findsNothing);
      expect(find.text('Peta & Sistem'), findsOneWidget);

      // Uji sakelar Mode 1 Arah & Aktifkan Jalan Tikus di dalam Peta & Sistem.
      await tester.ensureVisible(find.text('Mode 1 Arah (One-Way Routing)'));
      await tester.pump();
      await tester.tap(find.text('Mode 1 Arah (One-Way Routing)'));
      await tester.pump(const Duration(milliseconds: 200));
      expect(controller.isOneWayMode, isTrue);
      expect(controller.activeOneWayEdgeCount, greaterThanOrEqualTo(60));
      await tester.tap(find.text('Mode 1 Arah (One-Way Routing)'));
      await tester.pump(const Duration(milliseconds: 200));
      expect(controller.isOneWayMode, isFalse);

      await tester.ensureVisible(
        find.text('Aktifkan Jalan Tikus (Khusus Motor)'),
      );
      await tester.pump();
      await tester.tap(find.text('Aktifkan Jalan Tikus (Khusus Motor)'));
      await tester.pump(const Duration(milliseconds: 200));
      expect(controller.isJalanTikusMode, isTrue);
      await tester.tap(find.text('Aktifkan Jalan Tikus (Khusus Motor)'));
      await tester.pump(const Duration(milliseconds: 200));
      expect(controller.isJalanTikusMode, isFalse);

      // Kembali ke Beranda lalu buka Peta Serang (FlutterMap asli).
      await tester.tap(find.text('Beranda'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 550));
      await tester.pump(const Duration(milliseconds: 900));

      await tester.tap(find.text('Buka Peta Navigasi'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 550));

      expect(controller.currentTab, AppViewTab.mapDashboard);
      expect(find.byType(RoadMapCanvas), findsOneWidget);
      expect(find.byType(FlutterMap), findsOneWidget);
      expect(find.byType(TileLayer), findsOneWidget);
      // Pastikan pengecekan jalur realtime tidak memakai titik-titik (CircleLayer).
      expect(find.byType(CircleLayer), findsNothing);
      expect(find.byType(AStarFormulaSummaryCard), findsOneWidget);
      expect(find.text('Rumus Penyelesaian A*'), findsOneWidget);
      expect(find.text('Daftar Goal State Serang'), findsOneWidget);
      expect(find.text('Mulai Perjalanan'), findsOneWidget);

      // Verifikasi default hambatan jalan nonaktif saat pertama dibuka (0 blokade).
      expect(
        controller.map.edges.every((e) => e.traffic == RoadTraffic.lancar),
        isTrue,
      );

      // Verifikasi TileLayer Light Mode menggunakan OpenStreetMap detail (bebas API Key & watermark CartoDB).
      final tileLayer = tester.widget<TileLayer>(find.byType(TileLayer));
      expect(
        tileLayer.urlTemplate,
        'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
      );
      expect(tileLayer.fallbackUrl, isNull);
      expect(tileLayer.tileBuilder, isNull);
      // Verifikasi bilah atas peta menampilkan pencarian tujuan (menggantikan logo ridingTime).
      expect(find.textContaining('Cari tujuan'), findsOneWidget);

      // Pastikan tombol Mode 1 Arah sudah tidak ada di toolbar/navigasi peta.
      expect(
        find.byTooltip('Mode Jalan 1 Arah (Putar Balik Mall & Alun-Alun)'),
        findsNothing,
      );
      expect(
        find.byTooltip('Jalan 1 Arah Aktif (Putar Balik Mall & Alun-Alun)'),
        findsNothing,
      );
      // Verifikasi panel Analisis Keputusan Rute A* tampil di dashboard peta tanpa penjelasan 1 arah.
      expect(find.byType(RouteDecisionAnalysisSection), findsOneWidget);
      expect(find.textContaining('Mode 1 Arah AKTIF'), findsNothing);
      expect(find.textContaining('Mode 1 Arah NONAKTIF'), findsNothing);
      // Verifikasi tombol Tukar Start <-> Goal tersedia di bar pencarian peta.
      expect(find.byTooltip('Tukar Start ↔ Goal'), findsOneWidget);

      // Verifikasi peta mendukung rotasi penuh + tombol putar peta kiri/kanan.
      final flutterMapWidget = tester.widget<FlutterMap>(
        find.byType(FlutterMap),
      );
      expect(
        InteractiveFlag.hasFlag(
          flutterMapWidget.options.interactionOptions.flags,
          InteractiveFlag.rotate,
        ),
        isTrue,
      );
      expect(find.byTooltip('Putar Peta ke Kiri'), findsOneWidget);
      expect(find.byTooltip('Putar Peta ke Kanan'), findsOneWidget);
      await tester.tap(find.byTooltip('Putar Peta ke Kanan'));
      await tester.pump(const Duration(milliseconds: 120));
      await tester.tap(find.byTooltip('Putar Peta ke Kiri'));
      await tester.pump(const Duration(milliseconds: 120));

      // Pastikan pencarian A* selesai ke routeReady.
      await tester.pump(const Duration(milliseconds: 5800));
      expect(controller.phase, RidePhase.routeReady);
      expect(controller.activeResult?.found, isTrue);

      // Pilih Goal State Terminal Pakupatan lalu jalankan simulasi rider.
      await tester.tap(find.text('Terminal Pakupatan').first);
      await tester.pump(const Duration(milliseconds: 120));
      expect(controller.selectedWaypoint?.name, 'Terminal Pakupatan');

      // Verifikasi indikator "Total Jarak" di bilah atas sinkron dengan jarak rute A* aktif.
      final expectedTopDist =
          '${controller.activeRouteDistanceKm.toStringAsFixed(2)} km';
      expect(find.text(expectedTopDist), findsWidgets);

      await tester.tap(find.text('Mulai Perjalanan'));
      await tester.pump(const Duration(milliseconds: 120));
      expect(controller.phase, RidePhase.riding);
      expect(find.text('LIVE'), findsOneWidget);

      await tester.tap(find.text('Jeda Perjalanan'));
      await tester.pump(const Duration(milliseconds: 100));
      expect(controller.phase, RidePhase.paused);

      await tester.tap(find.text('Lanjutkan Perjalanan'));
      await tester.pump(const Duration(milliseconds: 100));
      expect(controller.phase, RidePhase.riding);

      await tester.pump(const Duration(seconds: 15));
      expect(controller.phase, RidePhase.arrived);
      expect(controller.completedRidesCount, 1);
      // Pastikan pop-up notifikasi atas "berhasil tersimpan" tampil saat tiba di Goal State.
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.textContaining('berhasil tersimpan'), findsOneWidget);
      TopToast.dismiss();
      await tester.pump();

      // Verifikasi mode Graf A* setelah Tiba di Goal State.
      await tester.tap(find.text('Graf A*'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(controller.mapViewMode, MapViewMode.astarGraphUO);
      expect(find.byType(DynamicAStarGraphDashboard), findsOneWidget);
      expect(controller.activeDynamicGraph.pages.length, greaterThan(1));
      expect(controller.activeDynamicGraph.optimalF, greaterThan(0));

      // Ganti ke Goal State jauh (Pantai Anyer) dari strip waypoint.
      controller.resetToHub();
      await tester.pump(const Duration(milliseconds: 200));
      await tester.scrollUntilVisible(
        find.text('Pantai Anyer'),
        220,
        scrollable: find.descendant(
          of: find.byType(WaypointQuickStrip),
          matching: find.byType(Scrollable),
        ),
      );
      await tester.tap(find.text('Pantai Anyer').first);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));
      expect(controller.selectedWaypoint?.name, 'Pantai Anyer');
      expect(controller.activeDynamicGraph.pages.length, greaterThan(2));

      // Kembali ke Peta Serang.
      await tester.tap(find.text('Peta Serang'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(controller.mapViewMode, MapViewMode.cityMap);

      // Verifikasi sinkronisasi Dark Mode TileLayer: menggunakan OSM gratis + matriks dark cartography (bebas watermark API KEY).
      controller.toggleThemeMode();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      final darkTileLayer = tester.widget<TileLayer>(find.byType(TileLayer));
      expect(
        darkTileLayer.urlTemplate,
        'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
      );
      expect(darkTileLayer.tileBuilder, isNotNull);
      controller.toggleThemeMode();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      // 2. Tablet viewport (900 x 800)
      tester.view.physicalSize = const Size(900, 800);
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.byType(FlutterMap), findsOneWidget);

      // 3. Mobile portrait viewport (390 x 844) + DraggableScrollableSheet
      tester.view.physicalSize = const Size(390, 844);
      await tester.pump(const Duration(milliseconds: 250));
      expect(find.byType(DraggableScrollableSheet), findsOneWidget);
      expect(find.byType(FlutterMap), findsOneWidget);

      // Uji tombol Lihat Seluruh Pulau Jawa + geser pada peta mobile.
      await tester.tap(find.byTooltip('Lihat Seluruh Pulau Jawa'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 520));
      await tester.drag(find.byType(FlutterMap), const Offset(0, -100));
      await tester.pump(const Duration(milliseconds: 120));

      await tester.tap(find.byIcon(Icons.arrow_back_rounded));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 550));
      await tester.pump(const Duration(milliseconds: 1000));
      expect(controller.currentTab, AppViewTab.home);

      // Uji hapus riwayat per-item dan hapus semua pada HistoryScreen.
      await tester.tap(find.text('Riwayat'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 550));
      final beforeDeleteCount = controller.history.length;
      expect(beforeDeleteCount, greaterThan(0));

      await tester.tap(find.byTooltip('Hapus Riwayat').first);
      await tester.pump(const Duration(milliseconds: 250));
      expect(find.text('Hapus Riwayat?'), findsOneWidget);
      expect(
        find.textContaining('Apa Anda yakin ingin menghapus riwayat'),
        findsOneWidget,
      );
      await tester.tap(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text('Hapus'),
        ),
      );
      await tester.pump(const Duration(milliseconds: 250));
      expect(controller.history.length, beforeDeleteCount - 1);
      expect(find.textContaining('Berhasil terhapus:'), findsOneWidget);
      expect(find.text('Urungkan'), findsOneWidget);
      TopToast.dismiss();
      await tester.pump();

      // Uji tombol Pilih (multi-select) tersedia di halaman Riwayat.
      expect(find.text('Pilih'), findsOneWidget);

      await tester.tap(find.text('Hapus'));
      await tester.pump(const Duration(milliseconds: 250));
      expect(find.text('Hapus Riwayat Penjelajahan?'), findsOneWidget);
      await tester.tap(find.text('Hapus Semua'));
      await tester.pump(const Duration(milliseconds: 250));
      expect(controller.history, isEmpty);
      expect(find.text('Belum ada riwayat penjelajahan'), findsOneWidget);
      expect(find.byType(GlowActionButton), findsWidgets);
      TopToast.dismiss();
      await tester.pump();
    },
  );

  testWidgets(
    'AdaptiveGlassBar applies iOS Liquid Glass and Android transparent blur per platform',
    (WidgetTester tester) async {
      final controller = NavigationController(storage: HistoryStorage.memory());
      addTearDown(controller.dispose);
      addTearDown(() => debugDefaultTargetPlatformOverride = null);

      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      await tester.pumpWidget(
        RidingTimeApp(controller: controller, showSplash: false),
      );
      await tester.pump(const Duration(milliseconds: 250));
      expect(find.byType(AdaptiveGlassBar), findsOneWidget);
      expect(find.byType(BackdropFilter), findsWidgets);

      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      await tester.pumpWidget(
        RidingTimeApp(controller: controller, showSplash: false),
      );
      await tester.pump(const Duration(milliseconds: 250));
      expect(find.byType(AdaptiveGlassBar), findsOneWidget);
      expect(find.byType(BackdropFilter), findsWidgets);
    },
  );

  testWidgets(
    'Narrow mobile (360x780 @ 1.5x text scale) renders Home, Search, History, Settings, and dynamic Graf A* without overflow',
    (WidgetTester tester) async {
      final controller = NavigationController(storage: HistoryStorage.memory());
      addTearDown(controller.dispose);

      tester.view.physicalSize = const Size(360, 780);
      tester.view.devicePixelRatio = 1.0;
      tester.platformDispatcher.textScaleFactorTestValue = 1.5;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

      await tester.pumpWidget(
        RidingTimeApp(controller: controller, showSplash: false),
      );
      await tester.pump(const Duration(milliseconds: 950));

      // Buka quick origin sheet & tutup.
      await tester.tap(find.text('Lokasi Rider'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Pilih Goal State Cepat'), findsOneWidget);
      await tester.tap(find.byTooltip('Tutup'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      // Uji empty state kategori & tombol pemulihan.
      controller.setHomeCategoryFilter(WaypointCategory.custom);
      await tester.pump(const Duration(milliseconds: 120));
      expect(
        find.text('Belum ada Goal State pada kategori ini.'),
        findsOneWidget,
      );

      await tester.ensureVisible(find.text('Tampilkan Semua').last);
      await tester.pump();
      await tester.tap(find.text('Tampilkan Semua').last);
      await tester.pump(const Duration(milliseconds: 120));
      expect(controller.homeCategoryFilter, isNull);

      // Uji Halaman Cari menampilkan riwayat pencarian & jarak Haversine garis lurus tanpa overflow.
      final alunPlace = PlaceSearchService.searchInstantCatalog('uniba').first;
      controller.recordRecentSearch(alunPlace);
      controller.setTab(AppViewTab.search);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 550));
      expect(find.textContaining('Terakhir Anda Cari'), findsOneWidget);
      expect(find.textContaining('Garis Lurus'), findsWidgets);

      for (final tab in [
        AppViewTab.history,
        AppViewTab.settings,
      ]) {
        controller.setTab(tab);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 550));
        expect(find.byType(FloatingGlassNavbar), findsOneWidget);
      }

      controller.openAStarUOGraph();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.byType(DynamicAStarGraphDashboard), findsOneWidget);
    },
  );
}
