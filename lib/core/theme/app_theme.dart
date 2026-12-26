import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

// Design rationale (R-31):
// - Palette: Deep Obsidian (#090C10) + Midnight Teal (#0D2B38) reduce eye strain during long listening sessions; Electric Cyan (#00E5FF) & Emerald Mint (#10B981) isolate active playback and offline states without pink/purple.
// - Typography: Plus Jakarta Sans provides crisp geometric legibility on high-DPI mobile screens for song titles and synced lyrics.
// - Layout: FloatingPillNav anchors 4 destinations around a central vinyl disc for thumb-reachable one-handed control.
class AppColors {
  AppColors._();

  static const Color obsidianBlack = Color(0xFF090C10);
  static const Color midnightTeal = Color(0xFF0D2B38);
  static const Color deepSlate = Color(0xFF14213D);
  static const Color midnightBlue = Color(0xFF102542);

  static const Color electricCyan = Color(0xFF00E5FF);
  static const Color emeraldMint = Color(0xFF10B981);

  static const Color glassFill = Color.fromRGBO(255, 255, 255, 0.06);
  static const Color glassBorder = Color.fromRGBO(255, 255, 255, 0.12);
  static const Color surfaceCard = Color(0xFF11161E);
  static const Color surfaceElevated = Color(0xFF171E29);

  static const Color textPrimary = Color(0xFFF3F6FA);
  static const Color textSecondary = Color(0xFF9AA5B4);
  static const Color textMuted = Color(0xFF637082);
  static const Color danger = Color(0xFFEF4444);

  /// Strict Anti-Pink / Anti-Purple filter:
  /// If extracted HSL hue falls within 265°..345° (purple/magenta/pink),
  /// shift it to Midnight Teal or Midnight Blue.
  static Color sanitizeAdaptiveColor(Color color) {
    final hsl = HSLColor.fromColor(color);
    final hue = hsl.hue;
    if (hue >= 265.0 && hue <= 345.0) {
      return hue < 305.0 ? midnightBlue : midnightTeal;
    }
    // Keep adaptive background dark and rich for high contrast
    final clampedLightness = hsl.lightness.clamp(0.08, 0.24);
    final clampedSat = hsl.saturation.clamp(0.20, 0.65);
    return hsl
        .withLightness(clampedLightness)
        .withSaturation(clampedSat)
        .toColor();
  }
}

class AppTheme {
  AppTheme._();

  static ThemeData get darkTheme {
    final fontFamily = GoogleFonts.plusJakartaSans().fontFamily;

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      fontFamily: fontFamily,
      scaffoldBackgroundColor: AppColors.obsidianBlack,
      colorScheme: const ColorScheme.dark(
        primary: AppColors.electricCyan,
        secondary: AppColors.emeraldMint,
        surface: AppColors.surfaceCard,
        error: AppColors.danger,
        onPrimary: AppColors.obsidianBlack,
        onSecondary: AppColors.obsidianBlack,
        onSurface: AppColors.textPrimary,
      ),
      sliderTheme: SliderThemeData(
        activeTrackColor: AppColors.electricCyan,
        inactiveTrackColor: Colors.white.withValues(alpha: 0.14),
        thumbColor: AppColors.electricCyan,
        overlayColor: AppColors.electricCyan.withValues(alpha: 0.18),
        trackHeight: 3.5,
        thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
      ),
      iconTheme: const IconThemeData(color: AppColors.textPrimary),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: AppColors.surfaceCard,
        modalBackgroundColor: AppColors.surfaceCard,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: AppColors.surfaceElevated,
        contentTextStyle: TextStyle(
          fontFamily: fontFamily,
          color: AppColors.textPrimary,
        ),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
  }
}
