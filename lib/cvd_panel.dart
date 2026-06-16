// lib/widgets/cvd_panel.dart
// ─────────────────────────────────────────────────────────────────────────────
// CvdPanel — frosted glass bottom panel containing:
//   • CVD type selector (3 chips)
//   • Severity slider
//   • Active mode description
//
// Extracted as a shared widget — used by both CameraScreen and PhotoScreen.
// ─────────────────────────────────────────────────────────────────────────────

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'cvd_type.dart';
import 'app_provider.dart';
import 'app_theme.dart';
import 'frosted_card.dart';

class CvdPanel extends StatelessWidget {
  const CvdPanel({super.key});

  @override
  Widget build(BuildContext context) {
    final pro = context.watch<AppProvider>();

    return FrostedCard(
      borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      padding: EdgeInsets.fromLTRB(
        20,
        16,
        20,
        20 + MediaQuery.of(context).padding.bottom,
      ),
      blurSigma: 24,
      border: Border(top: BorderSide(color: Colors.white.withOpacity(0.5))),
      shadows: const [],
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ── Drag handle ────────────────────────────────────────────────────
          Center(
            child: Container(
              width: 36,
              height: 4,
              decoration: BoxDecoration(
                color: kDivider,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          const SizedBox(height: 16),

          // ── CVD type chips ─────────────────────────────────────────────────
          const Text('Type', style: kStyleCaption),
          const SizedBox(height: 8),
          Row(
            children: CvdType.values
                .map((t) => Expanded(
                      child: Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: _CvdChip(type: t, selected: pro.cvdType == t),
                      ),
                    ))
                .toList(),
          ),

          const SizedBox(height: 18),

          // ── Severity slider ────────────────────────────────────────────────
          Row(
            children: [
              const Text('Severity', style: kStyleCaption),
              const Spacer(),
              Text(
                '${(pro.severity * 100).round()}%',
                style: kStyleCaption.copyWith(
                  color: pro.cvdType.color,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),

          // Slider — uses setSeverityLive for instant GPU feedback,
          // commitSeverity on drag end for photo reprocess
          SliderTheme(
            data: SliderTheme.of(context).copyWith(
              activeTrackColor: pro.cvdType.color,
              thumbColor: pro.cvdType.color,
              overlayColor: pro.cvdType.color.withOpacity(0.15),
            ),
            child: Slider(
              value: pro.severity,
              min: 0.0,
              max: 1.0,
              divisions: 20,
              onChanged: pro.setSeverityLive,
              onChangeEnd: pro.commitSeverity,
            ),
          ),

          // Labels
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('Mild', style: kStyleCaption.copyWith(fontSize: 11)),
              Text('Full dichromacy',
                  style: kStyleCaption.copyWith(fontSize: 11)),
            ],
          ),
        ],
      ),
    );
  }
}

// ── CVD type chip ─────────────────────────────────────────────────────────────

class _CvdChip extends StatelessWidget {
  final CvdType type;
  final bool selected;

  const _CvdChip({required this.type, required this.selected});

  @override
  Widget build(BuildContext context) {
    final color = type.color;

    return AnimatedContainer(
      duration: const Duration(milliseconds: 160),
      curve: Curves.easeOut,
      decoration: BoxDecoration(
        color: selected ? color.withOpacity(0.12) : kSurfaceAlt,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: selected ? color : kDivider,
          width: selected ? 1.5 : 1.0,
        ),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () => context.read<AppProvider>().setCvdType(type),
          borderRadius: BorderRadius.circular(12),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Colour dot
                AnimatedContainer(
                  duration: const Duration(milliseconds: 160),
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: selected ? color : kTextLow,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  type.label,
                  style: kStyleLabel.copyWith(
                    color: selected ? color : kTextLow,
                    fontSize: 11,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
