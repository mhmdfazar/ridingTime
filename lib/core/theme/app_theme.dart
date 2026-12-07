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

  Color get royalBlue => const Color(0xFF014BAA);
  Color get deepNavy => const Color(0xFF052659);
  Color get midnightNavy => const Color(0xFF021024);
  Color get royalIndigo => const Color(0xFF27187E);
  Color get steelBlue => const Color(0xFF5483B3);
  Color get powderBlue => const Color(0xFF7DA0CA);
  Color get iceBlue => const Color(0xFFC1E8FF);
  Color get onBrandPrimary =>
      isDark ? const Color(0xFF021024) : Colors.white;

  /// Palet terang bernuansa Warm Ivory (#FFFFFF), Ice Blue (#C1E8FF),
  /// Steel (#5483B3), Royal Blue (#014BAA), Deep Navy (#052659), dan Midnight (#021024).
  static const RidingPalette light = RidingPalette(
    isDark: false,
    canvasBg: Color(0xFFF6F9FC),
    cardBg: Color(0xFFFFFFFF),
    cardAltBg: Color(0xFFEAF4FC),
    cardBorder: Color(0xFFD2E4F4),
    textPrimary: Color(0xFF021024),
    textSecondary: Color(0xFF052659),
    textMuted: Color(0xFF385273),
    brandPrimary: Color(0xFF014BAA),
    brandSecondary: Color(0xFF5483B3),
    accentCyan: Color(0xFF7DA0CA),
    statusSuccess: Color(0xFF047857),
    statusWarning: Color(0xFFB45309),
    statusDanger: Color(0xFFB91C1C),
    etaCardBg: Color(0xFF021024),
    etaCardBorder: Color(0xFF052659),
    etaTextPrimary: Color(0xFFFFFFFF),
    etaTextSecondary: Color(0xFFC1E8FF),
    glassBg: Color(0xD9FFFFFF),
    glassBorder: Color(0xE6C1E8FF),
    mapGround: Color(0xFFEEF5FB),
    mapRiver: Color(0xFFC1E8FF),
    mapPark: Color(0xFFD6ECE1),
    mapBuilding: Color(0xFFDDE9F5),
    mapBuildingShadow: Color(0xFFC2D4E6),
    mapRoadCasing: Color(0xFFBACCE0),
    mapRoad: Color(0xFFFFFFFF),
    mapHighway: Color(0xFFFFFFFF),
    mapExpressway: Color(0xFFDFEEFC),
    mapExpresswayCasing: Color(0xFF5483B3),
    mapHighwayCenter: Color(0xFF7DA0CA),
    mapDistrictLabel: Color(0x52052659),
    mapCongestionMedium: Color(0xFFD97706),
    mapCongestionHigh: Color(0xFFB91C1C),
    astarClosedEdge: Color(0xFF5483B3),
    astarOpenEdge: Color(0xFF7DA0CA),
    astarActiveScanner: Color(0xFF014BAA),
    routeRemaining: Color(0xFF014BAA),
    routeTraveled: Color(0xFF047857),
    routeAlternative: Color(0xFF7DA0CA),
  );

  /// Palet gelap bernuansa Midnight Navy (#021024), Deep Sapphire (#052659),
  /// Steel (#5483B3), Powder (#7DA0CA), dan Ice Mist (#C1E8FF).
  static const RidingPalette dark = RidingPalette(
    isDark: true,
    canvasBg: Color(0xFF021024),
    cardBg: Color(0xFF041C3D),
    cardAltBg: Color(0xFF052659),
    cardBorder: Color(0xFF19427B),
    textPrimary: Color(0xFFFFFFFF),
    textSecondary: Color(0xFFC1E8FF),
    textMuted: Color(0xFF7DA0CA),
    brandPrimary: Color(0xFFC1E8FF),
    brandSecondary: Color(0xFF7DA0CA),
    accentCyan: Color(0xFF5483B3),
    statusSuccess: Color(0xFF34D399),
    statusWarning: Color(0xFFFBBF24),
    statusDanger: Color(0xFFF87171),
    etaCardBg: Color(0xFF052659),
    etaCardBorder: Color(0xFF5483B3),
    etaTextPrimary: Color(0xFFFFFFFF),
    etaTextSecondary: Color(0xFFC1E8FF),
    glassBg: Color(0xCC052659),
    glassBorder: Color(0x4D7DA0CA),
    mapGround: Color(0xFF03142C),
    mapRiver: Color(0xFF052659),
    mapPark: Color(0xFF072B36),
    mapBuilding: Color(0xFF082247),
    mapBuildingShadow: Color(0xFF010B18),
    mapRoadCasing: Color(0xFF113261),
    mapRoad: Color(0xFF1A4175),
    mapHighway: Color(0xFF28558F),
    mapExpressway: Color(0xFF014BAA),
    mapExpresswayCasing: Color(0xFF7DA0CA),
    mapHighwayCenter: Color(0xFF7DA0CA),
    mapDistrictLabel: Color(0x5CC1E8FF),
    mapCongestionMedium: Color(0xFFFBBF24),
    mapCongestionHigh: Color(0xFFF87171),
    astarClosedEdge: Color(0xFF5483B3),
    astarOpenEdge: Color(0xFF7DA0CA),
    astarActiveScanner: Color(0xFFC1E8FF),
    routeRemaining: Color(0xFFC1E8FF),
    routeTraveled: Color(0xFF34D399),
    routeAlternative: Color(0xFF5483B3),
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

/// Skala sudut (border radius) terstruktur agar konsisten di seluruh landing page & komponen.
class RidingRadius {
  const RidingRadius._();

  static const double control = 12.0;
  static const double card = 16.0;
  static const double hero = 24.0;
  static const double sheet = 28.0;
  static const double pill = 999.0;
}

/// Konfigurasi [ThemeData] Material 3 untuk mode terang dan gelap aplikasi ridingTime.
class AppTheme {
  const AppTheme._();

  static const List<String> _brandFallback = <String>[
    'BricolageGrotesque',
    'Aspekta',
    'SpaceGrotesk',
  ];

  static const List<String> _displayFallback = <String>[
    'Syne',
    'Aspekta',
    'Outfit',
    'SpaceGrotesk',
  ];

  static const List<String> _bodyFallback = <String>[
    'Manrope',
    'PublicSans',
    'Satoshi',
  ];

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
      seedColor: palette.royalBlue,
      brightness: brightness,
      surface: palette.cardBg,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      fontFamily: 'Outfit',
      fontFamilyFallback: _bodyFallback,
      colorScheme: baseScheme.copyWith(
        primary: palette.brandPrimary,
        onPrimary: palette.onBrandPrimary,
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
          borderRadius: BorderRadius.circular(RidingRadius.card),
        ),
      ),
      textTheme: TextTheme(
        displayLarge: TextStyle(
          fontFamily: 'BricolageGrotesque',
          fontFamilyFallback: _brandFallback,
          fontSize: 33,
          fontWeight: FontWeight.w800,
          letterSpacing: -0.7,
          height: 1.08,
          color: palette.textPrimary,
        ),
        headlineMedium: TextStyle(
          fontFamily: 'BricolageGrotesque',
          fontFamilyFallback: _brandFallback,
          fontSize: 24,
          fontWeight: FontWeight.w800,
          letterSpacing: -0.55,
          height: 1.14,
          color: palette.textPrimary,
        ),
        headlineSmall: TextStyle(
          fontFamily: 'BricolageGrotesque',
          fontFamilyFallback: _displayFallback,
          fontSize: 20,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.4,
          height: 1.16,
          color: palette.textPrimary,
        ),
        titleLarge: TextStyle(
          fontFamily: 'BricolageGrotesque',
          fontFamilyFallback: _displayFallback,
          fontSize: 18,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.35,
          color: palette.textPrimary,
        ),
        titleMedium: TextStyle(
          fontFamily: 'Outfit',
          fontFamilyFallback: _bodyFallback,
          fontSize: 15,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.15,
          color: palette.textPrimary,
        ),
        titleSmall: TextStyle(
          fontFamily: 'Outfit',
          fontFamilyFallback: _bodyFallback,
          fontSize: 13.5,
          fontWeight: FontWeight.w700,
          color: palette.textPrimary,
        ),
        bodyLarge: TextStyle(
          fontFamily: 'Outfit',
          fontFamilyFallback: _bodyFallback,
          fontSize: 14.5,
          fontWeight: FontWeight.w500,
          color: palette.textPrimary,
        ),
        bodyMedium: TextStyle(
          fontFamily: 'Outfit',
          fontFamilyFallback: _bodyFallback,
          fontSize: 13,
          fontWeight: FontWeight.w500,
          color: palette.textSecondary,
        ),
        bodySmall: TextStyle(
          fontFamily: 'Outfit',
          fontFamilyFallback: _bodyFallback,
          fontSize: 11.5,
          fontWeight: FontWeight.w500,
          color: palette.textMuted,
        ),
        labelLarge: TextStyle(
          fontFamily: 'Outfit',
          fontFamilyFallback: _bodyFallback,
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
        textStyle: TextStyle(
          fontFamily: 'Outfit',
          fontFamilyFallback: _bodyFallback,
          color: palette.etaTextPrimary,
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
              ? const Color(0x66052659)
              : const Color(0x78FFFFFF))
        : (palette.isDark
              ? const Color(0x88021024)
              : const Color(0xC8FFFFFF));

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
                color: const Color(0xFF021024).withValues(
                  alpha: palette.isDark ? 0.34 : 0.08,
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
/// - **iOS / macOS**: Liquid Glass bernuansa kilau spekular terang, blur dalam (`30`), dan transparansi kaca.
/// - **Android / Web / Lainnya**: Transparan Blur bersih (`22`) sehingga elemen peta atau kartu di belakang bar membaur lembut.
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

    final sigma = isApple ? 30.0 : 22.0;

    final List<Color> tintGradient = isApple
        ? (palette.isDark
              ? [
                  const Color(0x78052659),
                  const Color(0x52041C3D),
                  const Color(0x66021024),
                ]
              : [
                  const Color(0x90FFFFFF),
                  const Color(0x62EDF6FF),
                  const Color(0x78C1E8FF),
                ])
        : (palette.isDark
              ? [
                  const Color(0xCC052659),
                  const Color(0xBA021024),
                ]
              : [
                  const Color(0xEBFFFFFF),
                  const Color(0xD6EBF5FD),
                ]);

    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(borderRadius),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF021024).withValues(
              alpha: palette.isDark ? 0.44 : (isApple ? 0.10 : 0.12),
            ),
            blurRadius: isApple ? 30 : 28,
            spreadRadius: isApple ? 1.0 : 0.0,
            offset: const Offset(0, 12),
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
