import 'package:material_ui/material_ui.dart';

@immutable
class AppGlassPalette extends ThemeExtension<AppGlassPalette> {
  const AppGlassPalette({
    required this.auroraGradientColors,
    required this.orbPrimary,
    required this.orbAccent,
    required this.glassSurfaceFill,
    required this.glassSurfaceBorder,
    required this.liquidCapsuleFill,
    required this.liquidActivePillFill,
    required this.specularRimColors,
    required this.sheenColor,
    required this.glassShadowColor,
  });

  final List<Color> auroraGradientColors;
  final Color orbPrimary;
  final Color orbAccent;
  final Color glassSurfaceFill;
  final Color glassSurfaceBorder;
  final Color liquidCapsuleFill;
  final Color liquidActivePillFill;
  final List<Color> specularRimColors;
  final Color sheenColor;
  final Color glassShadowColor;

  static const AppGlassPalette light = AppGlassPalette(
    auroraGradientColors: [
      Color(0xFFDBEAFE),
      Color(0xFFF0F9FF),
      Color(0xFFFFEDD5),
    ],
    orbPrimary: Color(0x4038BDF8),
    orbAccent: Color(0x33FB923C),
    glassSurfaceFill: Color(0xCCFFFFFF),
    glassSurfaceBorder: Color(0xCCBAE6FD),
    liquidCapsuleFill: Color(0xCCFFFFFF),
    liquidActivePillFill: Color(0x330EA5E9),
    specularRimColors: [
      Color(0xE6FFFFFF),
      Color(0x99BAE6FD),
      Color(0x66FFFFFF),
      Color(0x88FDBA74),
    ],
    sheenColor: Color(0x66FFFFFF),
    glassShadowColor: Color(0x1F0C4A6E),
  );

  static const AppGlassPalette dark = AppGlassPalette(
    auroraGradientColors: [
      Color(0xFF050D1A),
      Color(0xFF0B1E34),
      Color(0xFF0F172A),
    ],
    orbPrimary: Color(0x330EA5E9),
    orbAccent: Color(0x2EFB923C),
    glassSurfaceFill: Color(0xB80F172A),
    glassSurfaceBorder: Color(0x8038BDF8),
    liquidCapsuleFill: Color(0xC20B1E34),
    liquidActivePillFill: Color(0x3D38BDF8),
    specularRimColors: [
      Color(0x80BAE6FD),
      Color(0x4038BDF8),
      Color(0x26FFFFFF),
      Color(0x55FB923C),
    ],
    sheenColor: Color(0x26E0F2FE),
    glassShadowColor: Color(0x66020617),
  );

  @override
  AppGlassPalette copyWith({
    List<Color>? auroraGradientColors,
    Color? orbPrimary,
    Color? orbAccent,
    Color? glassSurfaceFill,
    Color? glassSurfaceBorder,
    Color? liquidCapsuleFill,
    Color? liquidActivePillFill,
    List<Color>? specularRimColors,
    Color? sheenColor,
    Color? glassShadowColor,
  }) {
    return AppGlassPalette(
      auroraGradientColors: auroraGradientColors ?? this.auroraGradientColors,
      orbPrimary: orbPrimary ?? this.orbPrimary,
      orbAccent: orbAccent ?? this.orbAccent,
      glassSurfaceFill: glassSurfaceFill ?? this.glassSurfaceFill,
      glassSurfaceBorder: glassSurfaceBorder ?? this.glassSurfaceBorder,
      liquidCapsuleFill: liquidCapsuleFill ?? this.liquidCapsuleFill,
      liquidActivePillFill: liquidActivePillFill ?? this.liquidActivePillFill,
      specularRimColors: specularRimColors ?? this.specularRimColors,
      sheenColor: sheenColor ?? this.sheenColor,
      glassShadowColor: glassShadowColor ?? this.glassShadowColor,
    );
  }

  @override
  AppGlassPalette lerp(ThemeExtension<AppGlassPalette>? other, double t) {
    if (other is! AppGlassPalette) return this;
    return AppGlassPalette(
      auroraGradientColors: [
        for (var i = 0; i < auroraGradientColors.length; i++)
          Color.lerp(
                auroraGradientColors[i],
                other.auroraGradientColors[i],
                t,
              ) ??
              auroraGradientColors[i],
      ],
      orbPrimary: Color.lerp(orbPrimary, other.orbPrimary, t) ?? orbPrimary,
      orbAccent: Color.lerp(orbAccent, other.orbAccent, t) ?? orbAccent,
      glassSurfaceFill:
          Color.lerp(glassSurfaceFill, other.glassSurfaceFill, t) ??
              glassSurfaceFill,
      glassSurfaceBorder:
          Color.lerp(glassSurfaceBorder, other.glassSurfaceBorder, t) ??
              glassSurfaceBorder,
      liquidCapsuleFill:
          Color.lerp(liquidCapsuleFill, other.liquidCapsuleFill, t) ??
              liquidCapsuleFill,
      liquidActivePillFill:
          Color.lerp(liquidActivePillFill, other.liquidActivePillFill, t) ??
              liquidActivePillFill,
      specularRimColors: [
        for (var i = 0; i < specularRimColors.length; i++)
          Color.lerp(specularRimColors[i], other.specularRimColors[i], t) ??
              specularRimColors[i],
      ],
      sheenColor: Color.lerp(sheenColor, other.sheenColor, t) ?? sheenColor,
      glassShadowColor:
          Color.lerp(glassShadowColor, other.glassShadowColor, t) ??
              glassShadowColor,
    );
  }
}

class AppTheme {
  const AppTheme._();

  static AppGlassPalette glassOf(BuildContext context) {
    return Theme.of(context).extension<AppGlassPalette>() ??
        (Theme.of(context).brightness == Brightness.dark
            ? AppGlassPalette.dark
            : AppGlassPalette.light);
  }

  static ThemeData auroraMist() {
    const scheme = ColorScheme(
      brightness: Brightness.light,
      primary: Color(0xFF0EA5E9),
      onPrimary: Color(0xFF0F172A),
      primaryContainer: Color(0xFFE0F2FE),
      onPrimaryContainer: Color(0xFF0C4A6E),
      secondary: Color(0xFFEA580C),
      onSecondary: Color(0xFF000000),
      secondaryContainer: Color(0xFFE0F2FE),
      onSecondaryContainer: Color(0xFF0C4A6E),
      tertiary: Color(0xFF0369A1),
      onTertiary: Color(0xFFFFFFFF),
      tertiaryContainer: Color(0xFFFFEDD5),
      onTertiaryContainer: Color(0xFF7C2D12),
      error: Color(0xFFDC2626),
      onError: Color(0xFFFFFFFF),
      errorContainer: Color(0xFFFEE2E2),
      onErrorContainer: Color(0xFF7F1D1D),
      surface: Color(0xFFFFFFFF),
      onSurface: Color(0xFF0C4A6E),
      surfaceContainerHighest: Color(0xFFE8F2F8),
      onSurfaceVariant: Color(0xFF475569),
      outline: Color(0xFFBAE6FD),
      outlineVariant: Color(0xFFBAE6FD),
    );

    return _buildThemeData(
      brightness: Brightness.light,
      scheme: scheme,
      scaffoldBackground: const Color(0xFFF0F9FF),
      buttonForeground: const Color(0xFF0369A1),
      cardBorderColor: const Color(0xFFBAE6FD),
      // Orange-700 so white CTA text clears 4.5:1 (orange-600 only reaches ~4.1).
      ctaBackground: const Color(0xFFC2410C),
      onCta: const Color(0xFFFFFFFF),
      glass: AppGlassPalette.light,
    );
  }

  static ThemeData nightObsidian() {
    const scheme = ColorScheme(
      brightness: Brightness.dark,
      primary: Color(0xFF38BDF8),
      onPrimary: Color(0xFF050D1A),
      primaryContainer: Color(0xFF0B1E34),
      onPrimaryContainer: Color(0xFFE0F2FE),
      secondary: Color(0xFFFB923C),
      onSecondary: Color(0xFF050D1A),
      secondaryContainer: Color(0xFF0B1E34),
      onSecondaryContainer: Color(0xFFE0F2FE),
      tertiary: Color(0xFF0EA5E9),
      onTertiary: Color(0xFF050D1A),
      tertiaryContainer: Color(0xFF431407),
      onTertiaryContainer: Color(0xFFFFEDD5),
      error: Color(0xFFEF4444),
      onError: Color(0xFF050D1A),
      errorContainer: Color(0xFF7F1D1D),
      onErrorContainer: Color(0xFFFEE2E2),
      surface: Color(0xFF0F172A),
      onSurface: Color(0xFFF8FAFC),
      surfaceContainerHighest: Color(0xFF1E293B),
      onSurfaceVariant: Color(0xFF94A3B8),
      outline: Color(0xFF1E3A5F),
      outlineVariant: Color(0xFF1E3A5F),
    );

    return _buildThemeData(
      brightness: Brightness.dark,
      scheme: scheme,
      scaffoldBackground: const Color(0xFF050D1A),
      buttonForeground: const Color(0xFF38BDF8),
      cardBorderColor: const Color(0x8038BDF8),
      ctaBackground: scheme.secondary,
      onCta: scheme.onSecondary,
      glass: AppGlassPalette.dark,
    );
  }

  static ThemeData _buildThemeData({
    required Brightness brightness,
    required ColorScheme scheme,
    required Color scaffoldBackground,
    required Color buttonForeground,
    required Color cardBorderColor,
    required Color ctaBackground,
    required Color onCta,
    required AppGlassPalette glass,
  }) {
    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: scheme,
      scaffoldBackgroundColor: scaffoldBackground,
      appBarTheme: AppBarTheme(
        backgroundColor: Colors.transparent,
        foregroundColor: scheme.onSurface,
        elevation: 0,
        scrolledUnderElevation: 0,
      ),
      cardTheme: CardThemeData(
        color: glass.glassSurfaceFill,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: cardBorderColor),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: ctaBackground,
          foregroundColor: onCta,
          // Opaque, clearly muted disabled state that still keeps >= 4.5:1 text.
          disabledBackgroundColor: scheme.surfaceContainerHighest,
          disabledForegroundColor: scheme.onSurfaceVariant,
          minimumSize: const Size(48, 48),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: buttonForeground,
          side: BorderSide(color: scheme.primary),
          minimumSize: const Size(44, 44),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: buttonForeground,
          minimumSize: const Size(44, 44),
        ),
      ),
      extensions: [glass],
    );
  }
}
