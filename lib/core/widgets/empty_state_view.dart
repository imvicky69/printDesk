import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import '../theme/app_typography.dart';

/// Meaningful empty state component used when no jobs, records, or files exist.
class EmptyStateView extends StatelessWidget {
  const EmptyStateView({
    required this.icon,
    required this.title,
    required this.description,
    super.key,
    this.primaryAction,
    this.secondaryAction,
    this.hint,
    this.compact = false,
  });

  final IconData icon;
  final String title;
  final String description;
  final Widget? primaryAction;
  final Widget? secondaryAction;
  final String? hint;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final iconBoxSize = compact ? 40.0 : 48.0;
    final iconSize = compact ? 20.0 : 24.0;

    return Center(
      child: SingleChildScrollView(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: Padding(
            padding: EdgeInsets.symmetric(
              horizontal: AppSpacing.md,
              vertical: compact ? AppSpacing.sm : AppSpacing.lg,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: iconBoxSize,
                  height: iconBoxSize,
                  decoration: BoxDecoration(
                    color: AppColors.surfaceSubtle,
                    borderRadius: AppSpacing.borderRadiusSm,
                    border: Border.all(color: AppColors.border),
                  ),
                  child: Icon(icon, size: iconSize, color: AppColors.textSecondary),
                ),
                SizedBox(height: compact ? AppSpacing.sm : AppSpacing.md),
                Text(
                  title,
                  textAlign: TextAlign.center,
                  style: AppTypography.sectionTitle,
                ),
                const SizedBox(height: AppSpacing.xxs),
                Text(
                  description,
                  textAlign: TextAlign.center,
                  style: AppTypography.bodyMuted,
                ),
                if (hint != null) ...[
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    hint!,
                    textAlign: TextAlign.center,
                    style: AppTypography.caption,
                  ),
                ],
                if (primaryAction != null || secondaryAction != null) ...[
                  SizedBox(height: compact ? AppSpacing.sm : AppSpacing.md),
                  Wrap(
                    alignment: WrapAlignment.center,
                    spacing: AppSpacing.xs,
                    runSpacing: AppSpacing.xs,
                    children: [
                      ?primaryAction,
                      ?secondaryAction,
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
