// lib/core/cvd_type.dart
// ─────────────────────────────────────────────────────────────────────────────
// Domain enums for colour vision deficiency types and view modes.
// ─────────────────────────────────────────────────────────────────────────────

import 'package:flutter/material.dart';
import 'app_theme.dart';

// ── CVD Type ──────────────────────────────────────────────────────────────────

enum CvdType {
  protanopia('Protanopia', 'Red cone deficiency', kProtanopia),
  deuteranopia('Deuteranopia', 'Green cone deficiency', kDeuteranopia),
  tritanopia('Tritanopia', 'Blue cone deficiency', kTritanopia);

  final String label;
  final String subtitle;
  final Color color;

  const CvdType(this.label, this.subtitle, this.color);
}

// ── View Mode ─────────────────────────────────────────────────────────────────

enum ViewMode {
  original('Original', 'Unaltered view', Icons.visibility_outlined),
  simulated(
      'Simulated', 'What colorblind users see', Icons.compare_arrows_outlined),
  corrected('Corrected', 'Daltonized for you', Icons.auto_fix_high_outlined);

  final String label;
  final String description;
  final IconData icon;

  const ViewMode(this.label, this.description, this.icon);
}
