import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Brand palette aligned with Replio logo (navy, green, orange, azure on white).
abstract final class ReplioColors {
  static const Color navy = Color(0xFF1B365D);
  static const Color green = Color(0xFF2E7D32);
  static const Color greenBright = Color(0xFF4CAF50);
  static const Color azure = Color(0xFF007BFF);
  static const Color orange = Color(0xFFFF9800);
  static const Color white = Color(0xFFFFFFFF);
  static const Color surfaceMuted = Color(0xFFF5F7FA);
  /// Soft lavender canvas (reference-style “airy” app background; logo still works on white cards).
  static const Color canvas = Color(0xFFF5F3FA);
  static const Color outlineSoft = Color(0xFFE2E8F0);
  static const Color ink = Color(0xFF121212);
}

/// Light theme so the logo (white PNG background) sits flush on scaffold surfaces.
ThemeData buildReplioTheme() {
  const base = ColorScheme(
    brightness: Brightness.light,
    primary: ReplioColors.navy,
    onPrimary: ReplioColors.white,
    primaryContainer: Color(0xFFD8E4F0),
    onPrimaryContainer: ReplioColors.navy,
    secondary: ReplioColors.green,
    onSecondary: ReplioColors.white,
    secondaryContainer: Color(0xFFC8E6C9),
    onSecondaryContainer: Color(0xFF1B5E20),
    tertiary: ReplioColors.orange,
    onTertiary: ReplioColors.white,
    tertiaryContainer: Color(0xFFFFE0B2),
    onTertiaryContainer: Color(0xFFE65100),
    error: Color(0xFFB3261E),
    onError: ReplioColors.white,
    surface: ReplioColors.canvas,
    onSurface: Color(0xFF1C1B1F),
    onSurfaceVariant: Color(0xFF49454F),
    outline: ReplioColors.outlineSoft,
    outlineVariant: Color(0xFFCAC4D0),
    shadow: Color(0xFF000000),
    scrim: Color(0xFF000000),
    inverseSurface: ReplioColors.navy,
    onInverseSurface: ReplioColors.white,
    inversePrimary: Color(0xFFA8C7E8),
    surfaceTint: ReplioColors.navy,
    surfaceContainerHighest: ReplioColors.surfaceMuted,
  );

  final textTheme = GoogleFonts.plusJakartaSansTextTheme().apply(
    bodyColor: base.onSurface,
    displayColor: base.onSurface,
  );

  return ThemeData(
    useMaterial3: true,
    colorScheme: base,
    scaffoldBackgroundColor: ReplioColors.canvas,
    textTheme: textTheme,
    pageTransitionsTheme: const PageTransitionsTheme(
      builders: {
        TargetPlatform.android: CupertinoPageTransitionsBuilder(),
        TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
        TargetPlatform.macOS: CupertinoPageTransitionsBuilder(),
        TargetPlatform.linux: FadeUpwardsPageTransitionsBuilder(),
        TargetPlatform.windows: FadeUpwardsPageTransitionsBuilder(),
      },
    ),
    appBarTheme: AppBarTheme(
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      backgroundColor: ReplioColors.canvas,
      foregroundColor: ReplioColors.navy,
      surfaceTintColor: Colors.transparent,
      titleTextStyle: textTheme.titleLarge?.copyWith(
        color: ReplioColors.navy,
        fontWeight: FontWeight.w700,
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: ReplioColors.white,
      elevation: 3,
      shadowColor: Colors.black26,
      indicatorColor: base.primaryContainer,
      labelTextStyle: WidgetStateProperty.resolveWith((states) {
        final selected = states.contains(WidgetState.selected);
        return textTheme.labelMedium?.copyWith(
          fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
          color: selected ? ReplioColors.navy : base.onSurfaceVariant,
        );
      }),
      iconTheme: WidgetStateProperty.resolveWith((states) {
        final selected = states.contains(WidgetState.selected);
        return IconThemeData(
          color: selected ? ReplioColors.navy : base.onSurfaceVariant,
        );
      }),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: ReplioColors.navy,
        foregroundColor: ReplioColors.white,
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        textStyle: textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: ReplioColors.navy,
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        side: const BorderSide(color: ReplioColors.outlineSoft, width: 1.5),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: ReplioColors.white,
      hintStyle: TextStyle(color: base.onSurfaceVariant.withValues(alpha: 0.7)),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: ReplioColors.outlineSoft),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: ReplioColors.outlineSoft),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: ReplioColors.navy, width: 2),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: base.error),
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
    ),
    cardTheme: CardThemeData(
      color: ReplioColors.white,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: ReplioColors.outlineSoft),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    ),
    dividerTheme: const DividerThemeData(color: ReplioColors.outlineSoft),
  );
}
