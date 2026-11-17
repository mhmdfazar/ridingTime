import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:riding_time/app.dart';
import 'package:riding_time/controllers/navigation_controller.dart';
import 'package:riding_time/core/theme/app_theme.dart';
import 'package:riding_time/models/ride_state.dart';
import 'package:riding_time/screens/settings_screen.dart';
import 'package:riding_time/screens/splash_screen.dart';
import 'package:riding_time/widgets/common/animated_theme_toggle.dart';
import 'package:riding_time/widgets/common/floating_glass_navbar.dart';
import 'package:riding_time/widgets/common/glow_button.dart';
import 'package:riding_time/widgets/map/road_map_canvas.dart';

void main() {
  testWidgets(
    'ridingTime animates splash intro, Home screen, choreographed transition, real-time map & viewports',
    (WidgetTester tester) async {
      final controller = NavigationController();
      addTearDown(controller.dispose);

      // 1. Desktop viewport (1440 x 900) - mulai dari Splash Intro Animasi -> Beranda
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(RidingTimeApp(controller: controller));
      await tester.pump(const Duration(milliseconds: 200));

      expect(find.byType(SplashIntroScreen), findsOneWidget);
      expect(find.text('ridingTime'), findsOneWidget);

      // Tunggu animasi loading splash (1350ms) selesai -> memicu Circular Iris Reveal (780ms).
      await tester.pump(const Duration(milliseconds: 1200));
      await tester.pump(const Duration(milliseconds: 240));
      expect(find.byType(ClipPath), findsWidgets);
      expect(find.text('NAVIGASI RUTE TERCEPAT'), findsOneWidget);

      // Tunggu Circular Iris Reveal & animasi bertahap masuk Beranda selesai.
      await tester.pump(const Duration(milliseconds: 620));
      await tester.pump(const Duration(milliseconds: 600));

      expect(find.byType(SplashIntroScreen), findsNothing);
      expect(find.byType(FloatingGlassNavbar), findsOneWidget);
      expect(find.byType(AnimatedThemeToggleButton), findsOneWidget);
      expect(find.byIcon(Icons.notifications_none_rounded), findsOneWidget);
      expect(find.text('NAVIGASI RUTE TERCEPAT'), findsOneWidget);
      expect(find.text('Buka Peta Navigasi'), findsOneWidget);
      expect(find.byType(GlowActionButton), findsWidgets);
      expect(find.text('Kategori Tujuan'), findsOneWidget);
      expect(find.text('Destinasi Populer'), findsOneWidget);
      expect(find.text('Settings'), findsOneWidget);

      // Uji tombol lonceng Notifikasi di kanan atas Beranda.
      await tester.tap(find.byIcon(Icons.notifications_none_rounded));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Notifikasi Lalu Lintas & Rute'), findsOneWidget);
      await tester.tapAt(const Offset(40, 40));
      await tester.pump(const Duration(milliseconds: 300));

      // Uji menu Settings pada floating blurred navbar + toggle logo mode gelap animatif.
      await tester.tap(find.text('Settings'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 550));
      await tester.pump(const Duration(milliseconds: 700));
      expect(controller.currentTab, AppViewTab.settings);
      expect(find.byType(SettingsScreen), findsOneWidget);
      expect(find.byType(AnimatedThemeToggleButton), findsWidgets);
      expect(find.text('Pengaturan ridingTime'), findsOneWidget);

      await tester.tap(find.byIcon(Icons.dark_mode_rounded).first);
      await tester.pump(const Duration(milliseconds: 500));
      expect(controller.isDarkMode, isTrue);

      await tester.tap(find.byIcon(Icons.light_mode_rounded).first);
      await tester.pump(const Duration(milliseconds: 500));
      expect(controller.isDarkMode, isFalse);

      // Kembali ke Beranda dan pastikan animasi masuk Home muncul lancar.
      await tester.tap(find.text('Beranda'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 550));
      await tester.pump(const Duration(milliseconds: 1200));
      expect(controller.currentTab, AppViewTab.home);
      expect(find.text('NAVIGASI RUTE TERCEPAT'), findsOneWidget);

      // Uji filter kategori di tampilan awal.
      await tester.tap(find.text('Transit').first);
      await tester.pump(const Duration(milliseconds: 120));
      expect(controller.homeCategoryFilter, isNotNull);

      // Ketuk tombol glow "Buka Peta Navigasi" untuk transisi animatif ke Dashboard Peta A*.
      await tester.tap(find.text('Buka Peta Navigasi'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 550));

      expect(controller.currentTab, AppViewTab.mapDashboard);
      expect(find.byType(RoadMapCanvas), findsOneWidget);
      expect(find.text('Perjalanan Aktif'), findsOneWidget);
      expect(find.text('Total Jarak'), findsWidgets);
      expect(find.text('Status Sistem'), findsOneWidget);
      expect(find.text('Jalur yang Dicek'), findsOneWidget);
      expect(find.text('Durasi Pencarian'), findsOneWidget);
      expect(find.text('Mulai Perjalanan'), findsOneWidget);

      // Tunggu animasi penelusuran garis A* selesai -> routeReady & HUD turn-by-turn tampil.
      await tester.pump(const Duration(milliseconds: 1600));
      expect(controller.phase, RidePhase.routeReady);
      expect(controller.activeResult?.found, isTrue);
      expect(controller.currentTurnInstruction, isNotNull);

      // Uji geser-geser (pan) pada kanvas peta luas.
      await tester.drag(find.byType(RoadMapCanvas), const Offset(-140, -90));
      await tester.pump(const Duration(milliseconds: 100));

      // Pilih waypoint dari panel daftar lalu jalankan animasi perjalanan rider.
      await tester.tap(find.text('Stasiun Gambir').first);
      await tester.pump(const Duration(milliseconds: 100));
      expect(controller.selectedWaypoint?.name, 'Stasiun Gambir');
      expect(controller.phase, RidePhase.searchingPath);

      await tester.tap(find.text('Mulai Perjalanan'));
      await tester.pump(const Duration(milliseconds: 120));
      expect(controller.phase, RidePhase.riding);
      expect(controller.isFollowingRider, isTrue);
      expect(find.text('LIVE'), findsOneWidget);

      // Geser peta saat riding -> mode auto-follow jeda & tombol "Pusatkan Rider" muncul.
      await tester.drag(find.byType(RoadMapCanvas), const Offset(-90, -60));
      await tester.pump(const Duration(milliseconds: 260));
      expect(controller.isFollowingRider, isFalse);
      expect(find.text('Pusatkan Rider'), findsOneWidget);

      await tester.tap(find.text('Pusatkan Rider'));
      await tester.pump(const Duration(milliseconds: 260));
      expect(controller.isFollowingRider, isTrue);

      await tester.tap(find.text('Jeda Perjalanan'));
      await tester.pump(const Duration(milliseconds: 100));
      expect(controller.phase, RidePhase.paused);

      await tester.tap(find.text('Lanjutkan Perjalanan'));
      await tester.pump(const Duration(milliseconds: 100));
      expect(controller.phase, RidePhase.riding);

      await tester.pump(const Duration(seconds: 15));
      expect(controller.phase, RidePhase.arrived);
      expect(controller.completedRidesCount, 1);
      expect(controller.cumulativeDistanceKm, greaterThan(0));

      // Uji toggle mode gelap di Dashboard dengan logo berputar animatif.
      await tester.tap(find.byIcon(Icons.dark_mode_rounded).first);
      await tester.pump(const Duration(milliseconds: 520));
      expect(controller.isDarkMode, isTrue);

      // 2. Tablet viewport (900 x 800)
      tester.view.physicalSize = const Size(900, 800);
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.byType(RoadMapCanvas), findsOneWidget);

      // 3. Mobile portrait viewport (390 x 844) - cek Dashboard & kembali ke Beranda
      tester.view.physicalSize = const Size(390, 844);
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text('Estimasi Kedatangan'), findsOneWidget);

      await tester.tap(find.byIcon(Icons.arrow_back_rounded));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 550));
      await tester.pump(const Duration(milliseconds: 1200));
      expect(controller.currentTab, AppViewTab.home);
      expect(find.text('NAVIGASI RUTE TERCEPAT'), findsOneWidget);

      // 4. Mobile landscape / short viewport (640 x 480)
      tester.view.physicalSize = const Size(640, 480);
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text('NAVIGASI RUTE TERCEPAT'), findsOneWidget);

      controller.setTab(AppViewTab.mapDashboard);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 550));
      expect(find.byType(RoadMapCanvas), findsOneWidget);
      expect(find.byType(AdaptiveGlassBar), findsOneWidget);
    },
  );

  testWidgets(
    'AdaptiveGlassBar applies iOS Liquid Glass and Android transparent blur per platform',
    (WidgetTester tester) async {
      final controller = NavigationController();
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
}
