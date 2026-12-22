import 'package:flutter/material.dart';

/// PS Tracker Design System Colors.
/// Deep neutral charcoal / near-black surfaces with restrained PlayStation blue
/// kept for key accents, active controls, and progress — never dominating surfaces.
class AppColors {
  const AppColors._();

  // Neutral Charcoal Surfaces (reduced navy/blue cast)
  static const Color bgPrimary = Color(0xFF0B0B0D);
  static const Color bgSecondary = Color(0xFF131316);
  static const Color bgElevated = Color(0xFF1B1B1F);
  static const Color bgHover = Color(0xFF242429);
  static const Color border = Color(0xFF26262C);
  static const Color borderStrong = Color(0xFF36363E);

  // Restrained Brand Accents
  static const Color psBlue = Color(0xFF0070D1);
  static const Color psBlueBright = Color(0xFF3B95F6);
  static const Color psBlueSubtle = Color(0xFF19212C);
  static const Color violet = Color(0xFF7C5CFF);
  static const Color violetSubtle = Color(0xFF201D2A);

  // Neutral Typography
  static const Color textPrimary = Color(0xFFF3F4F6);
  static const Color textSecondary = Color(0xFFB5B9C2);
  static const Color textMuted = Color(0xFF8C919C);

  // Semantic
  static const Color success = Color(0xFF22C55E);
  static const Color warning = Color(0xFFF59E0B);
  static const Color error = Color(0xFFEF4444);
  static const Color info = Color(0xFF38BDF8);

  // Trophy Metals
  static const Color platinum = Color(0xFFB9D4F5);
  static const Color platinumHighlight = Color(0xFFF0F6FF);
  static const Color gold = Color(0xFFE5B84B);
  static const Color silver = Color(0xFFC2C9D2);
  static const Color bronze = Color(0xFFC47B48);
  static const Color copper = Color(0xFFC86F43);

  // Platinum-Count Rank Colors (Gold tier uses distinctive deep blue)
  static const Color rankCopper = Color(0xFFC86F43);
  static const Color rankBronze = Color(0xFFCD8B55);
  static const Color rankSilver = Color(0xFFC8D0DA);
  static const Color rankGoldDeepBlue = Color(0xFF1D5FA8);
  static const Color rankGoldDeepBlueBright = Color(0xFF5FA6F5);

  // Quality Tier Colors (metallic strictly for GOAT/S/A borders & trophies)
  static const Color tierGoat = Color(0xFFEBF4FF);
  static const Color tierS = Color(0xFFE5B84B);
  static const Color tierA = Color(0xFFC8D0DA);
  static const Color tierB = Color(0xFF7CB38B);
  static const Color tierC = Color(0xFFC8A26B);
  static const Color tierD = Color(0xFFC46F6F);
}
