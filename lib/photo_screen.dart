// lib/screens/photo_screen.dart
// ─────────────────────────────────────────────────────────────────────────────
// PhotoScreen — pick a photo, apply full Daltonization (CPU isolate, accurate).
//
// Layout:
//   ┌───────────────────────────┐
//   │  Back    "Photo" title    │
//   │  ModeToggleBar            │
//   ├───────────────────────────┤
//   │                           │
//   │   Image display area      │  ← AnimatedSwitcher between original/processed
//   │                           │
//   ├───────────────────────────┤
//   │  Processing indicator     │
//   │  CvdPanel (frosted)       │
//   └───────────────────────────┘
// ─────────────────────────────────────────────────────────────────────────────

//import 'dart:typed_data';
import 'ai_service.dart';
import 'color_helper.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import 'app_provider.dart';
import 'app_theme.dart';
import 'cvd_panel.dart';
import 'frosted_card.dart';
import 'mode_toggle_bar.dart';

class PhotoScreen extends StatelessWidget {
  const PhotoScreen({super.key});

  Future<void> _pickImage(BuildContext context) async {
    final picker = ImagePicker();
    final xFile = await picker.pickImage(
      source: ImageSource.gallery,
      imageQuality: 92,
      maxWidth: 1600, // لمنع الصور الضخمة من إرهاق الذاكرة
      maxHeight: 1600,
    );
    if (xFile == null) return;

    final bytes = await xFile.readAsBytes();
    if (!context.mounted) return;

    // تحميل الصورة في الواجهة (الكود الأصلي بتاعك)
    context.read<AppProvider>().loadPhoto(bytes);

    // ==========================================
    // --- بداية كود الذكاء الاصطناعي (AI Core) ---
    // ==========================================

    // 1. إظهار رسالة للمستخدم إننا بنحلل الصورة
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
            'Yapay Zeka görüntüyü analiz ediyor... ⏳'), // "الذكاء الاصطناعي يحلل الصورة..."
        duration: Duration(seconds: 2),
      ),
    );

    try {
      // 2. إرسال الصورة للموديل واستقبال المربعات (Predictions)
      List<dynamic> predictions = await AIService.detectObjects(xFile);

      if (predictions.isNotEmpty) {
        // هناخد أول شيء الموديل اتعرف عليه (الأكثر وضوحاً في الصورة)
        var firstObject = predictions.first;

        // جلب الاسم وترجمته للتركي
        String englishName = firstObject['class'];
        String turkishName = AIService.translateToTurkish(englishName);

        // جلب إحداثيات المربع
        double x = firstObject['x'].toDouble();
        double y = firstObject['y'].toDouble();
        double w = firstObject['width'].toDouble();
        double h = firstObject['height'].toDouble();

        // 3. إرسال الإحداثيات لمكتبة الألوان لاستخراج اللون
        String colorName = ColorHelper.getDominantColor(bytes, x, y, w, h);

        // 4. عرض النتيجة النهائية للمستخدم بنجاح
        if (!context.mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
                'Tespit edilen: $turkishName - Renk: $colorName 🎯'), // "تم التعرف على: تفاحة - اللون: أخضر"
            backgroundColor: Colors.teal,
            duration: const Duration(seconds: 5),
          ),
        );
      } else {
        // ==========================================
        // الخطة ب: الموديل ما اتعرف على الشيء، هنحلل لون منتصف الصورة
        // ==========================================

        // إرسال أصفار بيخلي دالة الألوان تفهم إنها لازم تاخد منتصف الصورة تلقائياً
        String fallbackColor = ColorHelper.getDominantColor(bytes, 0, 0, 0, 0);

        if (!context.mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
                'Bilinmeyen Nesne (Merkez Odaklı) - Renk: $fallbackColor 🔍'), // "شيء غير معروف (تركيز بالمنتصف) - اللون: كذا"
            backgroundColor: Colors.orange, // لون برتقالي مميز للخطة البديلة
            duration: const Duration(seconds: 5),
          ),
        );
      }
    } catch (e) {
      print("AI Error: $e");
    }
    // ==========================================
    // --- نهاية كود الذكاء الاصطناعي ---
    // ==========================================
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      // Match home's soft background
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFFE8E6F5), Color(0xFFF8F5F0)],
          ),
        ),
        child: Column(
          children: [
            // ── Top bar ──────────────────────────────────────────────────────
            _TopBar(onPickTap: () => _pickImage(context)),

            // ── Mode toggle ───────────────────────────────────────────────────
            const ModeToggleBar(),

            // ── Image area ────────────────────────────────────────────────────
            const Expanded(child: _ImageArea()),

            // ── Bottom panel ──────────────────────────────────────────────────
            const _BottomSection(),
          ],
        ),
      ),
    );
  }
}

// ── Top bar ───────────────────────────────────────────────────────────────────

class _TopBar extends StatelessWidget {
  final VoidCallback onPickTap;
  const _TopBar({required this.onPickTap});

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      bottom: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 8, 16, 0),
        child: Row(
          children: [
            IconButton(
              icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 18),
              color: kTextHigh,
              onPressed: () => Navigator.pop(context),
            ),
            const Text('Upload Photo', style: kStyleHeading),
            const Spacer(),
            // Pick image button
            FilledButton.icon(
              onPressed: onPickTap,
              icon: const Icon(Icons.add_photo_alternate_outlined, size: 17),
              label: const Text('Pick'),
              style: FilledButton.styleFrom(
                backgroundColor: kPrimary,
                foregroundColor: Colors.white,
                textStyle: kStyleLabel,
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Image display area ────────────────────────────────────────────────────────

class _ImageArea extends StatelessWidget {
  const _ImageArea();

  @override
  Widget build(BuildContext context) {
    final pro = context.watch<AppProvider>();

    if (!pro.hasPhoto) {
      return _EmptyState(onTap: () async {
        final picker = ImagePicker();
        final xFile = await picker.pickImage(
          source: ImageSource.gallery,
          imageQuality: 92,
          maxWidth: 1600,
          maxHeight: 1600,
        );
        if (xFile == null) return;
        final bytes = await xFile.readAsBytes();
        if (!context.mounted) return;
        context.read<AppProvider>().loadPhoto(bytes);
      });
    }

    final displayBytes = pro.displayBytes;

    return Stack(
      fit: StackFit.expand,
      children: [
        // ── Image with AnimatedSwitcher for mode transitions ─────────────────
        Padding(
          padding: const EdgeInsets.all(16),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(20),
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 180),
              child: displayBytes != null
                  ? Image.memory(
                      displayBytes,
                      key: ValueKey(displayBytes.hashCode),
                      fit: BoxFit.contain,
                      gaplessPlayback: true,
                    )
                  : pro.photoProcessing
                      ? const _ProcessingShimmer()
                      : Image.memory(
                          pro.originalBytes!,
                          fit: BoxFit.contain,
                        ),
            ),
          ),
        ),

        // ── Processing overlay ────────────────────────────────────────────────
        if (pro.photoProcessing)
          const Positioned(
            bottom: 24,
            left: 0,
            right: 0,
            child: _ProcessingBadge(),
          ),

        // ── Mode label badge ──────────────────────────────────────────────────
        Positioned(
          top: 24,
          right: 24,
          child: _ViewModeBadge(pro: pro),
        ),
      ],
    );
  }
}

// ── Empty state ───────────────────────────────────────────────────────────────

class _EmptyState extends StatelessWidget {
  final VoidCallback onTap;
  const _EmptyState({required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: FrostedCard(
        padding: const EdgeInsets.all(36),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 72,
              height: 72,
              decoration: BoxDecoration(
                color: kPrimary.withOpacity(0.08),
                borderRadius: BorderRadius.circular(22),
              ),
              child:
                  const Icon(Icons.image_outlined, color: kPrimary, size: 34),
            ),
            const SizedBox(height: 20),
            const Text('No photo selected', style: kStyleTitle),
            const SizedBox(height: 6),
            const Text(
              'Pick an image from your gallery\nto apply color filters.',
              style: kStyleBody,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 24),
            OutlinedButton.icon(
              onPressed: onTap,
              icon: const Icon(Icons.add_photo_alternate_outlined),
              label: const Text('Choose Photo'),
              style: OutlinedButton.styleFrom(
                foregroundColor: kPrimary,
                side: const BorderSide(color: kPrimary),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                padding:
                    const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Processing shimmer ────────────────────────────────────────────────────────

class _ProcessingShimmer extends StatefulWidget {
  const _ProcessingShimmer();

  @override
  State<_ProcessingShimmer> createState() => _ProcessingShimmerState();
}

class _ProcessingShimmerState extends State<_ProcessingShimmer>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final Animation<double> _anim;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    )..repeat(reverse: true);
    _anim = Tween(begin: 0.4, end: 0.75).animate(
      CurvedAnimation(parent: _ctrl, curve: Curves.easeInOut),
    );
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _anim,
        builder: (_, __) => Container(
          decoration: BoxDecoration(
            color: kSurfaceAlt.withOpacity(_anim.value),
            borderRadius: BorderRadius.circular(16),
          ),
        ),
      );
}

class _ProcessingBadge extends StatelessWidget {
  const _ProcessingBadge();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: FrostedCard(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
        borderRadius: BorderRadius.circular(24),
        child: const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: 14,
              height: 14,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: kPrimary,
              ),
            ),
            SizedBox(width: 10),
            Text('Processing…', style: kStyleLabel),
          ],
        ),
      ),
    );
  }
}

class _ViewModeBadge extends StatelessWidget {
  final AppProvider pro;
  const _ViewModeBadge({required this.pro});

  @override
  Widget build(BuildContext context) {
    return FrostedCard(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      borderRadius: BorderRadius.circular(20),
      child: Text(
        pro.viewMode.label,
        style: kStyleLabel.copyWith(color: kPrimary, fontSize: 11),
      ),
    );
  }
}

// ── Bottom section ────────────────────────────────────────────────────────────

class _BottomSection extends StatelessWidget {
  const _BottomSection();

  @override
  Widget build(BuildContext context) {
    final pro = context.watch<AppProvider>();

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        // Mode description
        if (pro.hasPhoto)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 6),
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 160),
              child: Text(
                pro.viewMode.description,
                key: ValueKey(pro.viewMode),
                style: kStyleCaption.copyWith(color: kTextMid),
                textAlign: TextAlign.center,
              ),
            ),
          ),
        const CvdPanel(),
      ],
    );
  }
}
