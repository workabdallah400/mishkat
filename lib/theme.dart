import 'package:flutter/material.dart';

/// مِشكاة — Design Tokens
/// المرجع البصري: UI Movement / Page Flows (micro-interactions + real flows)
class AppColors {
  static const ink = Color(0xFF05080F);
  static const night = Color(0xFF0B1220);
  static const deepGreen = Color(0xFF10231E);
  static const emerald = Color(0xFF1F6F5C);
  static const emeraldSoft = Color(0xFF123B32);
  static const gold = Color(0xFFE8B45A);
  static const goldLight = Color(0xFFF6D79B);
  static const cream = Color(0xFFF6EFE2);
  static const textPrimary = Color(0xFFF3EDE1);
  static const textSecondary = Color(0xFFA9B4C4);
  static const textMuted = Color(0xFF7E8A9B);
  static const danger = Color(0xFFE4675C);
  static const indigo = Color(0xFF3B4C86);
}

class AppRadius {
  static const sm = 14.0;
  static const md = 20.0;
  static const lg = 28.0;
  static const xl = 36.0;
}

class AppSpace {
  static const xs = 4.0;
  static const s = 8.0;
  static const m = 12.0;
  static const l = 16.0;
  static const xl = 24.0;
  static const xxl = 32.0;
  static const page = 20.0;
}

class AppText {
  static const display = TextStyle(
    fontFamily: 'PlexArabic',
    fontFamilyFallback: ['Amiri'],
    fontSize: 34,
    height: 1.18,
    fontWeight: FontWeight.w700,
    letterSpacing: -0.6,
    color: AppColors.textPrimary,
  );
  static const headline = TextStyle(
    fontFamily: 'PlexArabic',
    fontFamilyFallback: ['Amiri'],
    fontSize: 26,
    height: 1.3,
    fontWeight: FontWeight.w700,
    letterSpacing: -0.3,
    color: AppColors.textPrimary,
  );
  static const title = TextStyle(
    fontFamily: 'PlexArabic',
    fontFamilyFallback: ['Amiri'],
    fontSize: 19,
    height: 1.4,
    fontWeight: FontWeight.w600,
    color: AppColors.textPrimary,
  );
  static const body = TextStyle(
    fontFamily: 'PlexArabic',
    fontFamilyFallback: ['Amiri'],
    fontSize: 15,
    height: 1.7,
    fontWeight: FontWeight.w400,
    color: AppColors.textPrimary,
  );
  static const bodySoft = TextStyle(
    fontFamily: 'PlexArabic',
    fontFamilyFallback: ['Amiri'],
    fontSize: 15,
    height: 1.7,
    fontWeight: FontWeight.w400,
    color: AppColors.textSecondary,
  );
  static const label = TextStyle(
    fontFamily: 'PlexArabic',
    fontFamilyFallback: ['Amiri'],
    fontSize: 12.5,
    height: 1.35,
    fontWeight: FontWeight.w600,
    letterSpacing: 0.2,
    color: AppColors.textSecondary,
  );
  static const quran = TextStyle(
    fontFamily: 'Amiri',
    fontSize: 30,
    height: 1.95,
    fontWeight: FontWeight.w400,
    color: AppColors.cream,
  );
}

ThemeData buildMishkatTheme() {
  const scheme = ColorScheme.dark(
    primary: AppColors.gold,
    onPrimary: AppColors.ink,
    secondary: AppColors.emerald,
    onSecondary: AppColors.cream,
    surface: AppColors.night,
    onSurface: AppColors.textPrimary,
    error: AppColors.danger,
    outline: Color(0x33FFFFFF),
  );

  return ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    colorScheme: scheme,
    scaffoldBackgroundColor: AppColors.ink,
    fontFamily: 'PlexArabic',
    fontFamilyFallback: ['Amiri'],
    splashFactory: NoSplash.splashFactory,
    highlightColor: Colors.transparent,
    hoverColor: Colors.transparent,
    textTheme: const TextTheme(
      displayLarge: AppText.display,
      displayMedium: AppText.headline,
      headlineSmall: AppText.title,
      titleMedium: AppText.title,
      bodyLarge: AppText.body,
      bodyMedium: AppText.bodySoft,
      labelLarge: AppText.label,
      labelSmall: AppText.label,
    ),
    iconTheme: const IconThemeData(color: AppColors.textSecondary, size: 22),
    dividerColor: const Color(0x14FFFFFF),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected)
            ? AppColors.ink
            : AppColors.textMuted,
      ),
      trackColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected)
            ? AppColors.gold
            : Colors.white.withValues(alpha: 0.08),
      ),
      trackOutlineColor: WidgetStateProperty.all(Colors.transparent),
    ),
    sliderTheme: const SliderThemeData(
      activeTrackColor: AppColors.gold,
      inactiveTrackColor: Color(0x22FFFFFF),
      thumbColor: AppColors.goldLight,
      overlayColor: Color(0x22E8B45A),
      trackHeight: 3,
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: AppColors.night.withValues(alpha: 0.96),
      contentTextStyle: AppText.body,
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.md),
      ),
    ),
  );
}

String arabicDigits(String input) {
  const western = ['0', '1', '2', '3', '4', '5', '6', '7', '8', '9'];
  const eastern = ['٠', '١', '٢', '٣', '٤', '٥', '٦', '٧', '٨', '٩'];
  var out = input;
  for (var i = 0; i < western.length; i++) {
    out = out.replaceAll(western[i], eastern[i]);
  }
  return out;
}

String pad2(int v) => v.toString().padLeft(2, '0');
