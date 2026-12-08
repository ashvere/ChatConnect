import 'package:flutter/material.dart';

/// Claymorphism palette.
///
/// Purple is the brand *accent*, not the base: it's kept for primary
/// actions, the selected nav tab, links and Kai. Everything else sits on a
/// warm cream page with pastel clay tiles, so the purple stands out where
/// it's used instead of washing over every surface.
class AppColors {
  AppColors._();

  // ── Brand accent (purple) ────────────────────────────────────────────
  static const primary = Color(0xFF5B3A8C);
  static const onPrimary = Color(0xFFFFFFFF);
  static const primaryContainer = Color(0xFF7C5DAD);
  static const onPrimaryContainer = Color(0xFFFDFBFF);

  static const secondary = Color(0xFF6B4C8F);
  static const onSecondary = Color(0xFFFFFFFF);
  static const secondaryContainer = Color(0xFFE6DCF8);
  static const onSecondaryContainer = Color(0xFF4A3268);

  static const tertiary = Color(0xFF8C4A3E);
  static const onTertiary = Color(0xFFFFFFFF);
  static const tertiaryContainer = Color(0xFFAA6254);
  static const tertiaryFixedDim = Color(0xFFFFB4A6);

  static const error = Color(0xFFBA1A1A);
  static const onError = Color(0xFFFFFFFF);
  static const errorContainer = Color(0xFFFFDAD6);
  static const onErrorContainer = Color(0xFF93000A);

  // ── Neutrals (warm cream base + soft ink text) ───────────────────────
  static const background = Color(0xFFF4EFE8);
  static const onBackground = Color(0xFF2B2530);
  static const surface = Color(0xFFFFFFFF);
  static const onSurface = Color(0xFF2B2530);
  static const onSurfaceVariant = Color(0xFF6E6574);

  /// Neutral text/icon colour for headings and labels that used to be
  /// purple only for decoration.
  static const ink = Color(0xFF2B2530);
  static const inkSoft = Color(0xFF6E6574);

  static const surfaceContainerLow = Color(0xFFF7F3EE);
  static const surfaceContainer = Color(0xFFEFE9E1);
  static const surfaceContainerHigh = Color(0xFFE8E1D8);
  static const surfaceContainerHighest = Color(0xFFE0D8CE);

  static const outline = Color(0xFF8A8190);
  static const outlineVariant = Color(0xFFD8D0C8);

  /// Light neutral panel fill for a surface that must read as distinct
  /// from the white clay card it sits on.
  static const surfaceTint = Color(0xFFF6F1EB);
  static const borderSubtle = Color(0xFFE7E0D7);

  // ── Clay ─────────────────────────────────────────────────────────────
  /// Default clay tile fill: warm white, a step lighter than the page.
  static const claySurface = Color(0xFFFFFCF8);

  /// Drop-shadow tone: a warm, low-saturation taupe so shadows look like
  /// soft clay on cream rather than grey (or purple) drop shadows.
  static const clayShadow = Color(0xFF9C8B7E);

  /// Pressed-in (inset) fill for text fields and wells.
  static const clayWell = Color(0xFFEFE8DF);

  // Pastel tiles, each with a deeper "ink" for icons/text placed on it.
  static const clayLavender = Color(0xFFEDE4FB);
  static const clayLavenderInk = Color(0xFF6A4BA0);

  /// Light purple halo around Kai's avatar in a conversation.
  static const kaiHalo = Color(0xFFD9C6F5);
  static const clayPeach = Color(0xFFFFE6DA);
  static const clayPeachInk = Color(0xFFC0623F);
  static const clayMint = Color(0xFFDDF3E8);
  static const clayMintInk = Color(0xFF2F8A62);
  static const claySky = Color(0xFFDEEBFB);
  static const claySkyInk = Color(0xFF3A72B8);
  static const clayButter = Color(0xFFFFF2CC);
  static const clayButterInk = Color(0xFFB0820F);
  static const clayRose = Color(0xFFFDE3EA);
  static const clayRoseInk = Color(0xFFC04A6E);

  static const crisisBackground = Color(0x33D9897A);
  static const crisisBorder = Color(0x66D9897A);

  /// Marks a human (not AI) presence — e.g. the counselor badge — so it
  /// reads as distinct from Kai's purple "AI" badge at a glance.
  static const verified = Color(0xFF2E7D32);
  static const verifiedContainer = Color(0xFFE3F2E6);
}
