// lib/widgets/frosted_card.dart
// ─────────────────────────────────────────────────────────────────────────────
// FrostedCard — reusable glassmorphism container.
// Wraps content in BackdropFilter + semi-transparent box with soft shadow.
// ─────────────────────────────────────────────────────────────────────────────

import 'dart:ui';
import 'package:flutter/material.dart';
import 'app_theme.dart';

class FrostedCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry? padding;
  final BorderRadius? borderRadius;
  final Color? color;
  final double blurSigma;
  final List<BoxShadow>? shadows;
  final Border? border;

  const FrostedCard({
    super.key,
    required this.child,
    this.padding,
    this.borderRadius,
    this.color,
    this.blurSigma = 20,
    this.shadows,
    this.border,
  });

  @override
  Widget build(BuildContext context) {
    final radius = borderRadius ?? BorderRadius.circular(20);
    return ClipRRect(
      borderRadius: radius,
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: blurSigma, sigmaY: blurSigma),
        child: Container(
          padding: padding ?? const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: color ?? kSurface.withOpacity(0.72),
            borderRadius: radius,
            border: border ??
                Border.all(
                  color: Colors.white.withOpacity(0.55),
                  width: 1.0,
                ),
            boxShadow: shadows ?? kCardShadow,
          ),
          child: child,
        ),
      ),
    );
  }
}
