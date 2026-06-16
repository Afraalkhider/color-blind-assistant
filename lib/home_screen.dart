// lib/screens/home_screen.dart
// ─────────────────────────────────────────────────────────────────────────────
// HomeScreen — soft-gradient landing page with two glassmorphism feature cards.
//
// Layout:
//   ┌─────────────────────────────┐
//   │  Status bar                 │
//   │  App name + tagline         │
//   │                             │
//   │  [Live Camera card]         │
//   │  [Upload Photo card]        │
//   │                             │
//   │  Info chip row              │
//   └─────────────────────────────┘
// ─────────────────────────────────────────────────────────────────────────────

import 'package:flutter/material.dart';
import 'app_theme.dart';
import 'frosted_card.dart';
import 'camera_screen.dart';
import 'photo_screen.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.of(context).padding.top;

    return Scaffold(
      body: Stack(
        fit: StackFit.expand,
        children: [
          // ── Mesh gradient background ───────────────────────────────────────
          const _MeshBackground(),

          // ── Content ────────────────────────────────────────────────────────
          SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(height: top > 0 ? 8 : 24),

                  // ── Header ─────────────────────────────────────────────────
                  const _Header(),

                  const SizedBox(height: 36),

                  // ── Feature cards ──────────────────────────────────────────
                  _FeatureCard(
                    icon: Icons.camera_alt_outlined,
                    label: 'Live Camera',
                    description:
                        'Apply real-time color filters to your camera feed. '
                        'See the world through any CVD lens instantly.',
                    gradientColors: const [
                      Color(0xFFD8DBFF),
                      Color(0xFFF0F1FF)
                    ],
                    iconColor: kPrimary,
                    onTap: () => Navigator.push(
                      context,
                      _FadeRoute(page: const CameraScreen()),
                    ),
                  ),

                  const SizedBox(height: 16),

                  _FeatureCard(
                    icon: Icons.image_outlined,
                    label: 'Upload Photo',
                    description: 'Pick any photo from your gallery and apply '
                        'full Daltonization correction or CVD simulation.',
                    gradientColors: const [
                      Color(0xFFD8F2E8),
                      Color(0xFFF0FAF5)
                    ],
                    iconColor: kDeuteranopia,
                    onTap: () => Navigator.push(
                      context,
                      _FadeRoute(page: const PhotoScreen()),
                    ),
                  ),

                  const SizedBox(height: 28),

                  // ── Info chips ─────────────────────────────────────────────
                  const _InfoChipRow(),

                  const SizedBox(height: 32),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ── Sub-widgets ───────────────────────────────────────────────────────────────

class _MeshBackground extends StatelessWidget {
  const _MeshBackground();

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFE8E6F5), Color(0xFFF8F5F0)],
        ),
      ),
      child: Stack(
        children: [
          // Soft blob top-right
          Positioned(
            right: -60,
            top: -60,
            child: Container(
              width: 260,
              height: 260,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: kPrimary.withOpacity(0.08),
              ),
            ),
          ),
          // Soft blob bottom-left
          Positioned(
            left: -40,
            bottom: 60,
            child: Container(
              width: 200,
              height: 200,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: kDeuteranopia.withOpacity(0.08),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header();

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Subtle eye icon mark
        Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            color: kPrimary.withOpacity(0.10),
            borderRadius: BorderRadius.circular(14),
          ),
          child: const Icon(Icons.remove_red_eye_outlined,
              color: kPrimary, size: 22),
        ),
        const SizedBox(height: 16),
        const Text('Chroma\nVision', style: kStyleDisplay),
        const SizedBox(height: 8),
        const Text(
          'Color blindness assistance — see the world more clearly.',
          style: kStyleBody,
        ),
      ],
    );
  }
}

class _FeatureCard extends StatelessWidget {
  final IconData icon;
  final String label;
  final String description;
  final List<Color> gradientColors;
  final Color iconColor;
  final VoidCallback onTap;

  const _FeatureCard({
    required this.icon,
    required this.label,
    required this.description,
    required this.gradientColors,
    required this.iconColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return FrostedCard(
      padding: EdgeInsets.zero,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(20),
          child: Padding(
            padding: const EdgeInsets.all(22),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Icon container with gradient
                Container(
                  width: 56,
                  height: 56,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: gradientColors,
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Icon(icon, color: iconColor, size: 26),
                ),
                const SizedBox(width: 16),
                // Text
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(label, style: kStyleTitle),
                      const SizedBox(height: 4),
                      Text(description,
                          style: kStyleBody.copyWith(fontSize: 13)),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Icon(Icons.arrow_forward_ios_rounded,
                    size: 14, color: kTextLow),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _InfoChipRow extends StatelessWidget {
  const _InfoChipRow();

  static const _items = [
    (label: 'Protanopia', color: kProtanopia),
    (label: 'Deuteranopia', color: kDeuteranopia),
    (label: 'Tritanopia', color: kTritanopia),
  ];

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: _items
          .map((item) => Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: item.color.withOpacity(0.10),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: item.color.withOpacity(0.30)),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 7,
                      height: 7,
                      decoration: BoxDecoration(
                          color: item.color, shape: BoxShape.circle),
                    ),
                    const SizedBox(width: 6),
                    Text(item.label,
                        style: kStyleCaption.copyWith(color: item.color)),
                  ],
                ),
              ))
          .toList(),
    );
  }
}

// ── Custom route — snappy fade (no slide) ────────────────────────────────────

class _FadeRoute<T> extends PageRouteBuilder<T> {
  final Widget page;
  _FadeRoute({required this.page})
      : super(
          pageBuilder: (_, __, ___) => page,
          transitionDuration: const Duration(milliseconds: 200),
          reverseTransitionDuration: const Duration(milliseconds: 160),
          transitionsBuilder: (_, animation, __, child) =>
              FadeTransition(opacity: animation, child: child),
        );
}
