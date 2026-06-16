// lib/screens/camera_screen.dart
// ─────────────────────────────────────────────────────────────────────────────
// CameraScreen — full-screen live camera with GPU-accelerated color filtering.
//
// Architecture:
//   CameraPreview  →  wrapped in ColorFiltered (PATH A)
//   ColorFilter.matrix rebuilt every notifyListeners() call
//   All pixel math happens on the GPU — zero per-pixel Dart work in real-time
//
// Layout:
//   ┌───────────────────────────┐
//   │  Back button   Mode badge │  ← floating HUD
//   │                           │
//   │     CameraPreview         │
//   │    (ColorFiltered)        │
//   │                           │
//   │  ModeToggleBar            │  ← overlaid on preview
//   ├───────────────────────────┤
//   │  CvdPanel (frosted glass) │  ← bottom sheet
//   └───────────────────────────┘
// ─────────────────────────────────────────────────────────────────────────────

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
//import 'daltonize.dart';
import 'app_provider.dart';
import 'app_theme.dart';
import 'cvd_panel.dart';
import 'mode_toggle_bar.dart';

class CameraScreen extends StatefulWidget {
  const CameraScreen({super.key});

  @override
  State<CameraScreen> createState() => _CameraScreenState();
}

class _CameraScreenState extends State<CameraScreen>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // Initialise camera on mount — like useEffect(() => init(), [])
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<AppProvider>().initCamera();
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Pause / resume camera when app goes to background — production necessity
    final pro = context.read<AppProvider>();
    if (!pro.camInitialised) return;

    if (state == AppLifecycleState.inactive) {
      pro.disposeCamera();
    } else if (state == AppLifecycleState.resumed) {
      pro.initCamera();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    // Don't dispose the camera here — AppProvider owns the controller lifecycle
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        fit: StackFit.expand,
        children: [
          // ── Camera preview + color filter ──────────────────────────────────
          const _FilteredPreview(),

          // ── Top HUD ────────────────────────────────────────────────────────
          const SafeArea(child: _TopHud()),

          // ── Bottom controls overlay ────────────────────────────────────────
          const Align(
            alignment: Alignment.bottomCenter,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ModeToggleBar(),
                CvdPanel(),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ── Filtered camera preview ───────────────────────────────────────────────────

class _FilteredPreview extends StatelessWidget {
  const _FilteredPreview();

  @override
  Widget build(BuildContext context) {
    final pro = context.watch<AppProvider>();

    if (pro.camLoading) {
      return const Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            CircularProgressIndicator(color: kPrimaryDim, strokeWidth: 2),
            SizedBox(height: 16),
            Text('Initialising camera…',
                style: TextStyle(color: kTextLow, fontSize: 13)),
          ],
        ),
      );
    }

    if (pro.camError != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.camera_alt_outlined, color: kTextLow, size: 48),
              const SizedBox(height: 12),
              Text(
                pro.camError!,
                style: const TextStyle(color: kTextLow, fontSize: 13),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 16),
              TextButton.icon(
                onPressed: () => context.read<AppProvider>().initCamera(),
                icon: const Icon(Icons.refresh),
                label: const Text('Retry'),
              ),
            ],
          ),
        ),
      );
    }

    if (!pro.camInitialised || pro.cameraController == null) {
      return const SizedBox.shrink();
    }

    // ── The key widget: ColorFiltered wraps the GPU preview ──────────────────
    return ColorFiltered(
      // liveColorMatrix is rebuilt by notifyListeners — triggers instantly
      colorFilter: ColorFilter.matrix(pro.liveColorMatrix),
      child: CameraPreview(pro.cameraController!),
    );
  }
}

// ── Top HUD ───────────────────────────────────────────────────────────────────

class _TopHud extends StatelessWidget {
  const _TopHud();

  @override
  Widget build(BuildContext context) {
    final pro = context.watch<AppProvider>();

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(
        children: [
          // Back button
          _HudButton(
            icon: Icons.arrow_back_ios_new_rounded,
            onTap: () => Navigator.pop(context),
          ),
          const Spacer(),
          // Active mode badge
          _ModeBadge(pro: pro),
        ],
      ),
    );
  }
}

class _HudButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;
  const _HudButton({required this.icon, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(
          color: Colors.black38,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Colors.white12),
        ),
        child: Icon(icon, color: Colors.white, size: 18),
      ),
    );
  }
}

class _ModeBadge extends StatelessWidget {
  final AppProvider pro;
  const _ModeBadge({required this.pro});

  @override
  Widget build(BuildContext context) {
    final mode = pro.viewMode;
    final cvdColor = pro.cvdType.color;

    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 160),
      child: Container(
        key: ValueKey(mode),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: Colors.black45,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: cvdColor.withOpacity(0.5)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 7,
              height: 7,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: cvdColor,
              ),
            ),
            const SizedBox(width: 7),
            Text(
              '${pro.cvdType.label} · ${mode.label}',
              style: const TextStyle(
                color: Colors.white,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
