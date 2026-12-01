import 'package:flutter/material.dart';

/// Centralized color palette for PrintDesk by xweet.
///
/// Designed for high-clarity, daylight Windows workstations with neutral
/// surfaces, crisp 1px borders, and a restrained blue accent.
abstract final class AppColors {
  // Surfaces
  static const Color canvas = Color(0xFFF6F7F9);
  static const Color surface = Color(0xFFFFFFFF);
  static const Color surfaceMuted = Color(0xFFF1F3F6);
  static const Color surfaceSubtle = Color(0xFFF9FAFB);
  static const Color sidebarBackground = Color(0xFFF3F5F8);
  static const Color hoverSurface = Color(0xFFECEFF4);

  // Borders & Dividers
  static const Color border = Color(0xFFE1E5EC);
  static const Color borderStrong = Color(0xFFCFD6E0);
  static const Color divider = Color(0xFFEAEEF3);

  // Typography
  static const Color textPrimary = Color(0xFF14181F);
  static const Color textSecondary = Color(0xFF4B5565);
  static const Color textMuted = Color(0xFF717C8C);
  static const Color textDisabled = Color(0xFF9AA3B2);

  // Restrained Blue Accent
  static const Color accent = Color(0xFF2563EB);
  static const Color accentHover = Color(0xFF1D4ED8);
  static const Color accentPressed = Color(0xFF1E40AF);
  static const Color accentTint = Color(0xFFEFF6FF);
  static const Color accentBorder = Color(0xFFBFDBFE);
  static const Color onAccent = Color(0xFFFFFFFF);

  // Semantic Tones (restrained for light desktop UI)
  static const Color successText = Color(0xFF166534);
  static const Color successBg = Color(0xFFF0FDF4);
  static const Color successBorder = Color(0xFFBBF7D0);

  static const Color warningText = Color(0xFF9A3412);
  static const Color warningBg = Color(0xFFFFF7ED);
  static const Color warningBorder = Color(0xFFFED7AA);

  static const Color neutralBadgeText = Color(0xFF475569);
  static const Color neutralBadgeBg = Color(0xFFF1F5F9);
  static const Color neutralBadgeBorder = Color(0xFFCBD5E1);
}
