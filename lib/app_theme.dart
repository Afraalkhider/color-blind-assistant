// lib/theme/app_theme.dart
// ─────────────────────────────────────────────────────────────────────────────
// Design System — Soft & Calming / Medical / Accessible
//
// Palette: warm lavender-white backgrounds, muted periwinkle accents,
//          frosted glass surfaces, generous whitespace.
// Typography: system default — clean, legible at all sizes.
// ─────────────────────────────────────────────────────────────────────────────

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

// ── Raw Tokens ────────────────────────────────────────────────────────────────

const kBg = Color(0xFFF0EFF8); // warm lavender-white
const kBgGradTop = Color(0xFFE8E6F5);
const kBgGradBot = Color(0xFFF8F5F0);
const kSurface = Color(0xFFFFFFFF); // glass base
const kSurfaceAlt = Color(0xFFECEBF5);
const kDivider = Color(0xFFDDDBEE);

const kPrimary = Color(0xFF6B7FD4); // soft periwinkle
const kPrimaryDim = Color(0xFFB0BAEC);
const kPrimaryGlow = Color(0x226B7FD4);

const kTextHigh = Color(0xFF1E1D2E); // near-black
const kTextMid = Color(0xFF6B6A82); // medium grey-purple
const kTextLow = Color(0xFFADABBF); // placeholder / captions

// CVD type palette — muted, accessible, distinguishable by luminance
const kProtanopia = Color(0xFFE08B7E); // dusty rose   (red loss)
const kDeuteranopia = Color(0xFF6FAE84); // sage green   (green loss)
const kTritanopia = Color(0xFF6899D0); // powder blue  (blue loss)

const kSuccess = Color(0xFF7ABFA0);
const kWarning = Color(0xFFD4A96A);

// ── Shadow & Glass ────────────────────────────────────────────────────────────

const kCardShadow = [
  BoxShadow(color: Color(0x18000000), blurRadius: 24, offset: Offset(0, 8)),
  BoxShadow(color: Color(0x0A6B7FD4), blurRadius: 8, offset: Offset(0, 2)),
];

const kCardShadowHover = [
  BoxShadow(color: Color(0x28000000), blurRadius: 32, offset: Offset(0, 12)),
  BoxShadow(color: Color(0x186B7FD4), blurRadius: 12, offset: Offset(0, 4)),
];

// ── Typography ────────────────────────────────────────────────────────────────

const kStyleDisplay = TextStyle(
  fontSize: 32,
  fontWeight: FontWeight.w300,
  color: kTextHigh,
  letterSpacing: -0.8,
  height: 1.2,
);

const kStyleHeading = TextStyle(
  fontSize: 22,
  fontWeight: FontWeight.w600,
  color: kTextHigh,
  letterSpacing: -0.4,
);

const kStyleTitle = TextStyle(
  fontSize: 17,
  fontWeight: FontWeight.w600,
  color: kTextHigh,
  letterSpacing: -0.2,
);

const kStyleBody = TextStyle(
  fontSize: 15,
  fontWeight: FontWeight.w400,
  color: kTextMid,
  letterSpacing: 0.1,
  height: 1.5,
);

const kStyleCaption = TextStyle(
  fontSize: 12,
  fontWeight: FontWeight.w500,
  color: kTextLow,
  letterSpacing: 0.4,
);

const kStyleLabel = TextStyle(
  fontSize: 13,
  fontWeight: FontWeight.w600,
  letterSpacing: 0.2,
);

// ── ThemeData ─────────────────────────────────────────────────────────────────

class AppTheme {
  AppTheme._();

  static ThemeData get light => ThemeData(
        brightness: Brightness.light,
        scaffoldBackgroundColor: kBg,
        colorScheme: const ColorScheme.light(
          surface: kSurface,
          primary: kPrimary,
          onPrimary: Colors.white,
          onSurface: kTextHigh,
        ),
        appBarTheme: const AppBarTheme(
          backgroundColor: Colors.transparent,
          elevation: 0,
          scrolledUnderElevation: 0,
          systemOverlayStyle: SystemUiOverlayStyle(
            statusBarBrightness: Brightness.light,
            statusBarIconBrightness: Brightness.dark,
          ),
          titleTextStyle: kStyleHeading,
          iconTheme: IconThemeData(color: kTextHigh),
        ),
        sliderTheme: const SliderThemeData(
          activeTrackColor: kPrimary,
          inactiveTrackColor: kDivider,
          thumbColor: kPrimary,
          overlayColor: kPrimaryGlow,
          trackHeight: 3,
          thumbShape: RoundSliderThumbShape(enabledThumbRadius: 10),
        ),
        dividerColor: kDivider,
        useMaterial3: true,
      );
}
