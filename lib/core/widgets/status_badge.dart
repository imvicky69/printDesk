import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';

enum StatusBadgeTone { neutral, accent, success, warning }

/// Compact, 1px-bordered badge for statuses, counts, and capability tags.
class StatusBadge extends StatelessWidget {
  const StatusBadge({
    required this.label,
    super.key,
    this.tone = StatusBadgeTone.neutral,
    this.icon,
  });

  final String label;
  final StatusBadgeTone tone;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final (bg, border, fg) = switch (tone) {
      StatusBadgeTone.neutral => (
        AppColors.neutralBadgeBg,
        AppColors.neutralBadgeBorder,
        AppColors.neutralBadgeText,
      ),
      StatusBadgeTone.accent => (
        AppColors.accentTint,
        AppColors.accentBorder,
        AppColors.accent,
      ),
      StatusBadgeTone.success => (
        AppColors.successBg,
        AppColors.successBorder,
        AppColors.successText,
      ),
      StatusBadgeTone.warning => (
        AppColors.warningBg,
        AppColors.warningBorder,
        AppColors.warningText,
      ),
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: AppSpacing.borderRadiusXs,
        border: Border.all(color: border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 12, color: fg),
            const SizedBox(width: 4),
          ],
          Flexible(
            child: Text(
              label,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w500,
                height: 1.2,
                color: fg,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
