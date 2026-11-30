import 'package:flutter/material.dart';

/// Purple Raindrops color palette — used across the app (intro animation excluded).
/// Palette: Neon Pink → Raspberry Plum → Indigo Bloom → … → Sky Aqua
abstract class AppColors {
  // --- Raw palette (Coolors Purple Raindrops) ---
  static const Color neonPink = Color(0xFFF72585);
  static const Color raspberryPlum = Color(0xFFB5179E);
  static const Color indigoBloom = Color(0xFF7209B7);
  static const Color ultrasonicBlue = Color(0xFF560BAD);
  static const Color trueAzure = Color(0xFF480CA8);
  static const Color vividRoyal = Color(0xFF3A0CA3);
  static const Color brightIndigo = Color(0xFF3F37C9);
  static const Color electricSapphire = Color(0xFF4361EE);
  static const Color blueEnergy = Color(0xFF4895EF);
  static const Color skyAqua = Color(0xFF4CC9F0);

  // --- Semantic (app-wide) ---
  /// Primary buttons, nav selected, links
  static const Color primary = electricSapphire;
  /// Darker primary for pressed / contrast
  static const Color primaryDark = brightIndigo;
  /// Strong accent (chat bubbles, highlights)
  static const Color accent = indigoBloom;
  /// Lighter accent (secondary highlights)
  static const Color accentLight = raspberryPlum;
  /// Success, online, resolved
  static const Color success = skyAqua;
  /// Warning / call-to-action (e.g. danger alert primary button)
  static const Color warning = neonPink;

  // --- Dark theme surfaces (cool, classy & modern dark) ---
  static const Color backgroundDark = Color(0xFF0D0F17);
  static const Color surfaceDark = Color(0xFF151926);
  static const Color surfaceCard = Color(0xFF1E2336);
  static const Color surfaceCardAlt = Color(0xFF262C44);
  static const Color surfaceCardLight = Color(0xFF2E3450);
  static const Color bottomNavBg = Color(0xFF10131E);

  // --- Gradients & Glassmorphism ---
  static const LinearGradient primaryGradient = LinearGradient(
    colors: [electricSapphire, indigoBloom],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static const LinearGradient sosGradient = LinearGradient(
    colors: [neonPink, raspberryPlum],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static const LinearGradient accentGradient = LinearGradient(
    colors: [skyAqua, electricSapphire],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static const LinearGradient glassCardGradient = LinearGradient(
    colors: [Color(0x2BFFFFFF), Color(0x0AFFFFFF)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static final BoxShadow glowShadow = BoxShadow(
    color: neonPink.withValues(alpha: 0.35),
    blurRadius: 18,
    spreadRadius: 2,
  );

  static final BoxShadow primaryShadow = BoxShadow(
    color: electricSapphire.withValues(alpha: 0.25),
    blurRadius: 16,
    offset: const Offset(0, 6),
  );

  // --- Light theme (report screen, etc.) ---
  static const Color backgroundLight = Color(0xFFF5F5F5);
  /// Light tint for status "In Progress"
  static const Color statusInProgressBg = Color(0xFFE8ECFF);
  static const Color statusInProgressFg = Color(0xFF4361EE);
  /// Light tint for "Pending"
  static const Color statusPendingBg = Color(0xFFFFE8F5);
  static const Color statusPendingFg = Color(0xFFB5179E);
  /// Light tint for "Resolved"
  static const Color statusResolvedBg = Color(0xFFE0F7FF);
  static const Color statusResolvedFg = Color(0xFF4CC9F0);
}
