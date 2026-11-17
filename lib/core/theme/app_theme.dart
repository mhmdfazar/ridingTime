import 'dart:ui';
import 'package:material_ui/material_ui.dart';

/// Palet warna komprehensif untuk mode terang & gelap pada aplikasi ridingTime.
///
/// Menggunakan [ThemeExtension] agar seluruh widget UI maupun [CustomPainter]
/// dapat mengakses token warna peta vektor, garis jalan, dan aksen kaca secara konsisten.
@immutable
class RidingPalette extends ThemeExtension<RidingPalette> {
  const RidingPalette({
    required this.isDark,
    required this.canvasBg,
    required this.cardBg,
    required this.cardAltBg,
    required this.cardBorder,
    required this.textPrimary,
    required this.textSecondary,
    required this.textMuted,
    required this.brandPrimary,
    required this.brandSecondary,
    required this.accentCyan,
    required this.statusSuccess,
    required this.statusWarning,
    required this.statusDanger,
    required this.etaCardBg,
    required this.etaCardBorder,
    required this.etaTextPrimary,
    required this.etaTextSecondary,
    required this.glassBg,
    required this.glassBorder,
    required this.mapGround,
    required this.mapRiver,
    required this.mapPark,
    required this.mapBuilding,
    required this.mapBuildingShadow,
    required this.mapRoadCasing,
    required this.mapRoad,
    required this.mapHighway,
    required this.mapExpressway,
    required this.mapExpresswayCasing,
    required this.mapHighwayCenter,
    required this.mapDistrictLabel,
    required this.mapCongestionMedium,
    required this.mapCongestionHigh,
    required this.astarClosedEdge,
    required this.astarOpenEdge,
    required this.astarActiveScanner,
    required this.routeRemaining,
    required this.routeTraveled,
    required this.routeAlternative,
  });

  final bool isDark;
  final Color canvasBg;
  final Color cardBg;
  final Color cardAltBg;
  final Color cardBorder;
  final Color textPrimary;
  final Color textSecondary;
  final Color textMuted;
  final Color brandPrimary;
  final Color brandSecondary;
  final Color accentCyan;
  final Color statusSuccess;
  final Color statusWarning;
  final Color statusDanger;
  final Color etaCardBg;
  final Color etaCardBorder;
  final Color etaTextPrimary;
  final Color etaTextSecondary;
  final Color glassBg;
  final Color glassBorder;

  // Token warna peta vektor jaringan jalan kota & algoritma A*
  final Color mapGround;
  final Color mapRiver;
  final Color mapPark;
  final Color mapBuilding;
  final Color mapBuildingShadow;
  final Color mapRoadCasing;
  final Color mapRoad;
  final Color mapHighway;
  final Color mapExpressway;
  final Color mapExpresswayCasing;
  final Color mapHighwayCenter;
  final Color mapDistrictLabel;
  final Color mapCongestionMedium;
  final Color mapCongestionHigh;
  final Color astarClosedEdge;
  final Color astarOpenEdge;
  final Color astarActiveScanner;
  final Color routeRemaining;
  final Color routeTraveled;
  final Color routeAlternative;

  /// Palet terang bergaya pusat kendali logistik & peta vektor modern.
  static const RidingPalette light = RidingPalette(
    isDark: false,
    canvasBg: Color(0xFFF4F6FA),
    cardBg: Color(0xFFFFFFFF),
    cardAltBg: Color(0xFFF8FAFC),
    cardBorder: Color(0xFFE2E8F0),
    textPrimary: Color(0xFF0F172A),
    textSecondary: Color(0xFF475569),
    textMuted: Color(0xFF94A3B8),
    brandPrimary: Color(0xFF5B4DFF),
    brandSecondary: Color(0xFF0284C7),
    accentCyan: Color(0xFF0EA5E9),
    statusSuccess: Color(0xFF10B981),
    statusWarning: Color(0xFFF59E0B),
    statusDanger: Color(0xFFEF4444),
    etaCardBg: Color(0xFF111622),
    etaCardBorder: Color(0xFF232B3E),
    etaTextPrimary: Color(0xFFF8FAFC),
    etaTextSecondary: Color(0xFF94A3B8),
    glassBg: Color(0xD9FFFFFF),
    glassBorder: Color(0xCCFFFFFF),
    mapGround: Color(0xFFECF2EC),
    mapRiver: Color(0xFFCDE6F5),
    mapPark: Color(0xFFD6EBD7),
    mapBuilding: Color(0xFFDEE5EE),
    mapBuildingShadow: Color(0xFFCBD5E1),
    mapRoadCasing: Color(0xFFCBD5E1),
    mapRoad: Color(0xFFF8FAFC),
    mapHighway: Color(0xFFFFFFFF),
    mapExpressway: Color(0xFFFEF3C7),
    mapExpresswayCasing: Color(0xFFF59E0B),
    mapHighwayCenter: Color(0xFF94A3B8),
    mapDistrictLabel: Color(0x4D334155),
    mapCongestionMedium: Color(0xFFF59E0B),
    mapCongestionHigh: Color(0xFFEF4444),
    astarClosedEdge: Color(0xFF6366F1),
    astarOpenEdge: Color(0xFF0EA5E9),
    astarActiveScanner: Color(0xFFF59E0B),
    routeRemaining: Color(0xFF1A73E8),
    routeTraveled: Color(0xFF10B981),
    routeAlternative: Color(0xFF94A3B8),
  );

  /// Palet gelap bergaya command center malam dengan garis rute neon terukur.
  static const RidingPalette dark = RidingPalette(
    isDark: true,
    canvasBg: Color(0xFF090D16),
    cardBg: Color(0xFF111827),
    cardAltBg: Color(0xFF162033),
    cardBorder: Color(0xFF222E44),
    textPrimary: Color(0xFFF1F5F9),
    textSecondary: Color(0xFF94A3B8),
    textMuted: Color(0xFF64748B),
    brandPrimary: Color(0xFF7C6FFF),
    brandSecondary: Color(0xFF38BDF8),
    accentCyan: Color(0xFF22D3EE),
    statusSuccess: Color(0xFF34D399),
    statusWarning: Color(0xFFFBBF24),
    statusDanger: Color(0xFFF87171),
    etaCardBg: Color(0xFF182236),
    etaCardBorder: Color(0xFF2B3A57),
    etaTextPrimary: Color(0xFFF8FAFC),
    etaTextSecondary: Color(0xFF94A3B8),
    glassBg: Color(0xCC111827),
    glassBorder: Color(0x4D94A3B8),
    mapGround: Color(0xFF0D1420),
    mapRiver: Color(0xFF102A42),
    mapPark: Color(0xFF112923),
    mapBuilding: Color(0xFF192436),
    mapBuildingShadow: Color(0xFF070C14),
    mapRoadCasing: Color(0xFF1E293B),
    mapRoad: Color(0xFF263449),
    mapHighway: Color(0xFF33445F),
    mapExpressway: Color(0xFF473A22),
    mapExpresswayCasing: Color(0xFFD97706),
    mapHighwayCenter: Color(0xFF64748B),
    mapDistrictLabel: Color(0x4D94A3B8),
    mapCongestionMedium: Color(0xFFFBBF24),
    mapCongestionHigh: Color(0xFFF87171),
    astarClosedEdge: Color(0xFF818CF8),
    astarOpenEdge: Color(0xFF22D3EE),
    astarActiveScanner: Color(0xFFFBBF24),
    routeRemaining: Color(0xFF38BDF8),
    routeTraveled: Color(0xFF34D399),
    routeAlternative: Color(0xFF64748B),
  );

  @override
  RidingPalette copyWith({
    bool? isDark,
    Color? canvasBg,
    Color? cardBg,
    Color? cardAltBg,
    Color? cardBorder,
    Color? textPrimary,
    Color? textSecondary,
    Color? textMuted,
    Color? brandPrimary,
    Color? brandSecondary,
    Color? accentCyan,
    Color? statusSuccess,
    Color? statusWarning,
    Color? statusDanger,
    Color? etaCardBg,
    Color? etaCardBorder,
    Color? etaTextPrimary,
    Color? etaTextSecondary,
    Color? glassBg,
    Color? glassBorder,
    Color? mapGround,
    Color? mapRiver,
    Color? mapPark,
    Color? mapBuilding,
    Color? mapBuildingShadow,
    Color? mapRoadCasing,
    Color? mapRoad,
    Color? mapHighway,
    Color? mapExpressway,
    Color? mapExpresswayCasing,
    Color? mapHighwayCenter,
    Color? mapDistrictLabel,
    Color? mapCongestionMedium,
    Color? mapCongestionHigh,
    Color? astarClosedEdge,
    Color? astarOpenEdge,
    Color? astarActiveScanner,
    Color? routeRemaining,
    Color? routeTraveled,
    Color? routeAlternative,
  }) {
    return RidingPalette(
      isDark: isDark ?? this.isDark,
      canvasBg: canvasBg ?? this.canvasBg,
      cardBg: cardBg ?? this.cardBg,
      cardAltBg: cardAltBg ?? this.cardAltBg,
      cardBorder: cardBorder ?? this.cardBorder,
      textPrimary: textPrimary ?? this.textPrimary,
      textSecondary: textSecondary ?? this.textSecondary,
      textMuted: textMuted ?? this.textMuted,
      brandPrimary: brandPrimary ?? this.brandPrimary,
      brandSecondary: brandSecondary ?? this.brandSecondary,
      accentCyan: accentCyan ?? this.accentCyan,
      statusSuccess: statusSuccess ?? this.statusSuccess,
      statusWarning: statusWarning ?? this.statusWarning,
      statusDanger: statusDanger ?? this.statusDanger,
      etaCardBg: etaCardBg ?? this.etaCardBg,
      etaCardBorder: etaCardBorder ?? this.etaCardBorder,
      etaTextPrimary: etaTextPrimary ?? this.etaTextPrimary,
      etaTextSecondary: etaTextSecondary ?? this.etaTextSecondary,
      glassBg: glassBg ?? this.glassBg,
      glassBorder: glassBorder ?? this.glassBorder,
      mapGround: mapGround ?? this.mapGround,
      mapRiver: mapRiver ?? this.mapRiver,
      mapPark: mapPark ?? this.mapPark,
      mapBuilding: mapBuilding ?? this.mapBuilding,
      mapBuildingShadow: mapBuildingShadow ?? this.mapBuildingShadow,
      mapRoadCasing: mapRoadCasing ?? this.mapRoadCasing,
      mapRoad: mapRoad ?? this.mapRoad,
      mapHighway: mapHighway ?? this.mapHighway,
      mapExpressway: mapExpressway ?? this.mapExpressway,
      mapExpresswayCasing: mapExpresswayCasing ?? this.mapExpresswayCasing,
      mapHighwayCenter: mapHighwayCenter ?? this.mapHighwayCenter,
      mapDistrictLabel: mapDistrictLabel ?? this.mapDistrictLabel,
      mapCongestionMedium: mapCongestionMedium ?? this.mapCongestionMedium,
      mapCongestionHigh: mapCongestionHigh ?? this.mapCongestionHigh,
      astarClosedEdge: astarClosedEdge ?? this.astarClosedEdge,
      astarOpenEdge: astarOpenEdge ?? this.astarOpenEdge,
      astarActiveScanner: astarActiveScanner ?? this.astarActiveScanner,
      routeRemaining: routeRemaining ?? this.routeRemaining,
      routeTraveled: routeTraveled ?? this.routeTraveled,
      routeAlternative: routeAlternative ?? this.routeAlternative,
    );
  }

  @override
  RidingPalette lerp(ThemeExtension<RidingPalette>? other, double t) {
    if (other is! RidingPalette) return this;
    return RidingPalette(
      isDark: t < 0.5 ? isDark : other.isDark,
      canvasBg: Color.lerp(canvasBg, other.canvasBg, t)!,
      cardBg: Color.lerp(cardBg, other.cardBg, t)!,
      cardAltBg: Color.lerp(cardAltBg, other.cardAltBg, t)!,
      cardBorder: Color.lerp(cardBorder, other.cardBorder, t)!,
      textPrimary: Color.lerp(textPrimary, other.textPrimary, t)!,
      textSecondary: Color.lerp(textSecondary, other.textSecondary, t)!,
      textMuted: Color.lerp(textMuted, other.textMuted, t)!,
      brandPrimary: Color.lerp(brandPrimary, other.brandPrimary, t)!,
      brandSecondary: Color.lerp(brandSecondary, other.brandSecondary, t)!,
      accentCyan: Color.lerp(accentCyan, other.accentCyan, t)!,
      statusSuccess: Color.lerp(statusSuccess, other.statusSuccess, t)!,
      statusWarning: Color.lerp(statusWarning, other.statusWarning, t)!,
      statusDanger: Color.lerp(statusDanger, other.statusDanger, t)!,
      etaCardBg: Color.lerp(etaCardBg, other.etaCardBg, t)!,
      etaCardBorder: Color.lerp(etaCardBorder, other.etaCardBorder, t)!,
      etaTextPrimary: Color.lerp(etaTextPrimary, other.etaTextPrimary, t)!,
      etaTextSecondary: Color.lerp(etaTextSecondary, other.etaTextSecondary, t)!,
      glassBg: Color.lerp(glassBg, other.glassBg, t)!,
      glassBorder: Color.lerp(glassBorder, other.glassBorder, t)!,
      mapGround: Color.lerp(mapGround, other.mapGround, t)!,
      mapRiver: Color.lerp(mapRiver, other.mapRiver, t)!,
      mapPark: Color.lerp(mapPark, other.mapPark, t)!,
      mapBuilding: Color.lerp(mapBuilding, other.mapBuilding, t)!,
      mapBuildingShadow: Color.lerp(
        mapBuildingShadow,
        other.mapBuildingShadow,
        t,
      )!,
      mapRoadCasing: Color.lerp(mapRoadCasing, other.mapRoadCasing, t)!,
      mapRoad: Color.lerp(mapRoad, other.mapRoad, t)!,
      mapHighway: Color.lerp(mapHighway, other.mapHighway, t)!,
      mapExpressway: Color.lerp(mapExpressway, other.mapExpressway, t)!,
      mapExpresswayCasing: Color.lerp(
        mapExpresswayCasing,
        other.mapExpresswayCasing,
        t,
      )!,
      mapHighwayCenter: Color.lerp(mapHighwayCenter, other.mapHighwayCenter, t)!,
      mapDistrictLabel: Color.lerp(mapDistrictLabel, other.mapDistrictLabel, t)!,
      mapCongestionMedium: Color.lerp(
        mapCongestionMedium,
        other.mapCongestionMedium,
        t,
      )!,
      mapCongestionHigh: Color.lerp(
        mapCongestionHigh,
        other.mapCongestionHigh,
        t,
      )!,
      astarClosedEdge: Color.lerp(astarClosedEdge, other.astarClosedEdge, t)!,
      astarOpenEdge: Color.lerp(astarOpenEdge, other.astarOpenEdge, t)!,
      astarActiveScanner: Color.lerp(
        astarActiveScanner,
        other.astarActiveScanner,
        t,
      )!,
      routeRemaining: Color.lerp(routeRemaining, other.routeRemaining, t)!,
      routeTraveled: Color.lerp(routeTraveled, other.routeTraveled, t)!,
      routeAlternative: Color.lerp(routeAlternative, other.routeAlternative, t)!,
    );
  }
}

/// Helper ekstensi untuk mengambil [RidingPalette] dengan ringkas dari [BuildContext].
extension RidingThemeContext on BuildContext {
  RidingPalette get palette =>
      Theme.of(this).extension<RidingPalette>() ?? RidingPalette.light;
}

/// Konfigurasi [ThemeData] Material 3 untuk mode terang dan gelap aplikasi ridingTime.
class AppTheme {
  const AppTheme._();

  static ThemeData light() => _buildTheme(
    brightness: Brightness.light,
    palette: RidingPalette.light,
  );

  static ThemeData dark() => _buildTheme(
    brightness: Brightness.dark,
    palette: RidingPalette.dark,
  );

  static ThemeData _buildTheme({
    required Brightness brightness,
    required RidingPalette palette,
  }) {
    final baseScheme = ColorScheme.fromSeed(
      seedColor: palette.brandPrimary,
      brightness: brightness,
      surface: palette.cardBg,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      fontFamily: 'Satoshi',
      colorScheme: baseScheme.copyWith(
        primary: palette.brandPrimary,
        secondary: palette.brandSecondary,
        surface: palette.cardBg,
        error: palette.statusDanger,
      ),
      scaffoldBackgroundColor: palette.canvasBg,
      dividerColor: Colors.transparent,
      cardTheme: CardThemeData(
        color: palette.cardBg,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
        ),
      ),
      textTheme: TextTheme(
        displayLarge: TextStyle(
          fontFamily: 'SpaceGrotesk',
          fontSize: 34,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.9,
          color: palette.textPrimary,
        ),
        headlineMedium: TextStyle(
          fontFamily: 'SpaceGrotesk',
          fontSize: 24,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.6,
          color: palette.textPrimary,
        ),
        headlineSmall: TextStyle(
          fontFamily: 'SpaceGrotesk',
          fontSize: 20,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.5,
          color: palette.textPrimary,
        ),
        titleLarge: TextStyle(
          fontFamily: 'SpaceGrotesk',
          fontSize: 17.5,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.35,
          color: palette.textPrimary,
        ),
        titleMedium: TextStyle(
          fontFamily: 'Satoshi',
          fontSize: 15,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.2,
          color: palette.textPrimary,
        ),
        titleSmall: TextStyle(
          fontFamily: 'Satoshi',
          fontSize: 13,
          fontWeight: FontWeight.w700,
          color: palette.textPrimary,
        ),
        bodyLarge: TextStyle(
          fontFamily: 'Satoshi',
          fontSize: 14,
          fontWeight: FontWeight.w500,
          color: palette.textPrimary,
        ),
        bodyMedium: TextStyle(
          fontFamily: 'Satoshi',
          fontSize: 13,
          fontWeight: FontWeight.w500,
          color: palette.textSecondary,
        ),
        bodySmall: TextStyle(
          fontFamily: 'Satoshi',
          fontSize: 11.5,
          fontWeight: FontWeight.w500,
          color: palette.textMuted,
        ),
        labelLarge: TextStyle(
          fontFamily: 'Satoshi',
          fontSize: 13.5,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.1,
          color: palette.textPrimary,
        ),
      ),
      tooltipTheme: TooltipThemeData(
        decoration: BoxDecoration(
          color: palette.etaCardBg,
          borderRadius: BorderRadius.circular(8),
        ),
        textStyle: const TextStyle(
          fontFamily: 'Satoshi',
          color: Colors.white,
          fontSize: 11.5,
          fontWeight: FontWeight.w500,
        ),
      ),
      extensions: <ThemeExtension<dynamic>>[palette],
    );
  }
}

/// Kontainer efek glassmorphism halus untuk panel melayang di atas peta.
class GlassSurface extends StatelessWidget {
  const GlassSurface({
    super.key,
    required this.child,
    this.borderRadius = 14,
    this.padding = const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
    this.blurSigma = 14,
  });

  final Widget child;
  final double borderRadius;
  final EdgeInsetsGeometry padding;
  final double blurSigma;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final platform = Theme.of(context).platform;
    final isApple =
        platform == TargetPlatform.iOS || platform == TargetPlatform.macOS;

    final effectiveBlur = isApple ? blurSigma + 10.0 : blurSigma + 4.0;
    final fillColor = isApple
        ? (palette.isDark
              ? const Color(0x470F172A)
              : const Color(0x52FFFFFF))
        : (palette.isDark
              ? const Color(0x6E0F172A)
              : const Color(0x66FFFFFF));

    return ClipRRect(
      borderRadius: BorderRadius.circular(borderRadius),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: effectiveBlur, sigmaY: effectiveBlur),
        child: Container(
          padding: padding,
          decoration: BoxDecoration(
            color: fillColor,
            borderRadius: BorderRadius.circular(borderRadius),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(
                  alpha: palette.isDark ? 0.30 : 0.08,
                ),
                blurRadius: 18,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: child,
        ),
      ),
    );
  }
}

/// Kontainer bilah navigasi/bar adaptif:
/// - **iOS / macOS**: Liquid Glass bernuansa kilau spekular terang, blur dalam (`28`), dan transparansi kaca.
/// - **Android / Web / Lainnya**: Transparan Blur bersih (`20`) sehingga elemen peta atau kartu di belakang bar membaur lembut.
class AdaptiveGlassBar extends StatelessWidget {
  const AdaptiveGlassBar({
    super.key,
    required this.child,
    this.borderRadius = 26,
    this.padding = const EdgeInsets.all(6),
    this.height,
  });

  final Widget child;
  final double borderRadius;
  final EdgeInsetsGeometry padding;
  final double? height;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final platform = Theme.of(context).platform;
    final isApple =
        platform == TargetPlatform.iOS || platform == TargetPlatform.macOS;

    // iOS Liquid Glass memakai blur lebih dalam + kilau spekular transparan;
    // Android mengutamakan frosted transparent blur ringan agar latar terlihat membaur.
    final sigma = isApple ? 30.0 : 22.0;

    final List<Color> tintGradient = isApple
        ? (palette.isDark
              ? [
                  const Color(0x58334155),
                  const Color(0x340F172A),
                  const Color(0x4A090D16),
                ]
              : [
                  const Color(0x56FFFFFF),
                  const Color(0x28F8FAFC),
                  const Color(0x42E2E8F0),
                ])
        : (palette.isDark
              ? [
                  const Color(0x6E162033),
                  const Color(0x4E0B1220),
                ]
              : [
                  const Color(0x62FFFFFF),
                  const Color(0x44F1F5F9),
                ]);

    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(borderRadius),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(
              alpha: palette.isDark ? 0.44 : (isApple ? 0.10 : 0.12),
            ),
            blurRadius: isApple ? 30 : 24,
            spreadRadius: isApple ? 1.5 : 0.5,
            offset: const Offset(0, 12),
          ),
          BoxShadow(
            color: palette.brandPrimary.withValues(
              alpha: palette.isDark ? 0.16 : 0.08,
            ),
            blurRadius: 18,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(borderRadius),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: sigma, sigmaY: sigma),
          child: Container(
            height: height,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(borderRadius),
              gradient: LinearGradient(
                begin: isApple ? Alignment.topLeft : Alignment.topCenter,
                end: isApple ? Alignment.bottomRight : Alignment.bottomCenter,
                colors: tintGradient,
              ),
            ),
            child: Stack(
              fit: StackFit.passthrough,
              children: [
                if (isApple)
                  Positioned(
                    top: 0,
                    left: 16,
                    right: 16,
                    height: 1.5,
                    child: IgnorePointer(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: [
                              Colors.white.withValues(alpha: 0.0),
                              Colors.white.withValues(
                                alpha: palette.isDark ? 0.32 : 0.78,
                              ),
                              Colors.white.withValues(alpha: 0.0),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                Padding(
                  padding: padding,
                  child: child,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
