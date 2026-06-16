// lib/widgets/mode_toggle_bar.dart
// ─────────────────────────────────────────────────────────────────────────────
// ModeToggleBar — 3-segment selector for Original / Simulated / Corrected.
// Snappy 160ms transitions (no bouncy physics — performance-first spec).
// ─────────────────────────────────────────────────────────────────────────────

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'cvd_type.dart';
import 'app_provider.dart';
import 'app_theme.dart';

class ModeToggleBar extends StatelessWidget {
  const ModeToggleBar({super.key});

  @override
  Widget build(BuildContext context) {
    final pro = context.watch<AppProvider>();

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: kSurfaceAlt,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: kDivider),
      ),
      child: Row(
        children: ViewMode.values.map((mode) {
          final isActive = pro.viewMode == mode;
          return Expanded(
            child: GestureDetector(
              onTap: () => context.read<AppProvider>().setViewMode(mode),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 160),
                curve: Curves.easeOut,
                padding: const EdgeInsets.symmetric(vertical: 10),
                decoration: BoxDecoration(
                  color: isActive ? kSurface : Colors.transparent,
                  borderRadius: BorderRadius.circular(12),
                  boxShadow: isActive ? kCardShadow : null,
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      mode.icon,
                      size: 15,
                      color: isActive ? kPrimary : kTextLow,
                    ),
                    const SizedBox(width: 5),
                    Flexible(
                      child: Text(
                        mode.label,
                        overflow: TextOverflow.ellipsis,
                        style: kStyleLabel.copyWith(
                          color: isActive ? kPrimary : kTextLow,
                          fontSize: 12,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }
}
