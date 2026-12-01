import 'package:flutter/material.dart';

import '../../../app/navigation/app_destination.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/utils/responsive_layout.dart';
import '../../../core/widgets/empty_state_view.dart';
import '../../../core/widgets/section_panel.dart';
import '../../../core/widgets/status_badge.dart';
import '../../../core/widgets/workspace_header.dart';
import '../../history/presentation/history_controller.dart';
import '../../print_queue/presentation/print_queue_controller.dart';
import '../../printing/domain/print_submission_result.dart';
import '../../settings/presentation/settings_controller.dart';

/// Workstation overview connected to real local queue, printer, and history state.
class OverviewPage extends StatelessWidget {
  const OverviewPage({
    required this.printQueueController,
    required this.historyController,
    required this.settingsController,
    required this.onNavigate,
    super.key,
  });

  final PrintQueueController printQueueController;
  final HistoryController historyController;
  final SettingsController settingsController;
  final ValueChanged<AppDestination> onNavigate;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([
        printQueueController,
        historyController,
        settingsController,
      ]),
      builder: (context, _) {
        final queueCount = printQueueController.jobs.length;
        final pendingCount = printQueueController.pendingCount;
        final acceptedToday = historyController.acceptedCount;
        final totalPagesToday = historyController.totalPagesAccepted;
        final defaultPrinter = settingsController.effectiveDefaultPrinter;
        final printerCount = settingsController.printers.length;

        return LayoutBuilder(
          builder: (context, constraints) {
            final padding = ResponsiveLayout.pagePaddingForWidth(
              constraints.maxWidth,
            );
            final columns = constraints.maxWidth >= 1040
                ? 4
                : constraints.maxWidth >= 640
                ? 2
                : 1;

            return SingleChildScrollView(
              padding: padding,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  WorkspaceHeader(
                    title: 'Overview',
                    subtitle:
                        'Live local queue status, Windows printer health, and quick workspace access.',
                    badge: StatusBadge(
                      label: printerCount > 0
                          ? '$printerCount Printer(s) Ready'
                          : 'No Printers Detected',
                      tone: printerCount > 0
                          ? StatusBadgeTone.success
                          : StatusBadgeTone.warning,
                    ),
                    actions: [
                      FilledButton.icon(
                        onPressed: () => onNavigate(AppDestination.printQueue),
                        icon: const Icon(Icons.print_outlined, size: 16),
                        label: const Text('Open Print Queue'),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.md),
                  _ReadinessGrid(
                    columns: columns,
                    items: [
                      _ReadinessItem(
                        label: 'Active Print Queue',
                        value: '$queueCount ${queueCount == 1 ? 'job' : 'jobs'}',
                        detail: pendingCount == 0
                            ? 'No pending jobs'
                            : '$pendingCount awaiting print',
                        icon: Icons.inbox_outlined,
                        onTap: () => onNavigate(AppDestination.printQueue),
                      ),
                      _ReadinessItem(
                        label: 'Spooler Accepted',
                        value: '$acceptedToday ${acceptedToday == 1 ? 'job' : 'jobs'}',
                        detail: totalPagesToday == 0
                            ? 'No pages dispatched yet'
                            : '$totalPagesToday page copy-sheets sent',
                        icon: Icons.history_outlined,
                        onTap: () => onNavigate(AppDestination.history),
                      ),
                      _ReadinessItem(
                        label: 'Default Printer',
                        value: defaultPrinter?.name ?? 'Not configured',
                        detail: defaultPrinter != null
                            ? defaultPrinter.availability.label
                            : 'Open Settings to inspect printers',
                        icon: defaultPrinter != null &&
                                defaultPrinter.availability.canAcceptJobs
                            ? Icons.print_outlined
                            : Icons.print_disabled_outlined,
                        onTap: () => onNavigate(AppDestination.settings),
                      ),
                      _ReadinessItem(
                        label: 'QR Upload Portal',
                        value: 'Offline',
                        detail: 'Scheduled for next phase',
                        icon: Icons.qr_code_2_outlined,
                        onTap: () => onNavigate(AppDestination.printQueue),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.md),
                  SectionPanel(
                    title: 'Quick Workspaces',
                    subtitle: 'Jump directly to daily shop tools',
                    child: Wrap(
                      spacing: AppSpacing.sm,
                      runSpacing: AppSpacing.sm,
                      children: [
                        _QuickLaunchTile(
                          icon: Icons.print_outlined,
                          title: 'Print Queue',
                          description:
                              'Import PDF, JPG, or PNG files and print directly.',
                          isPrimary: true,
                          onTap: () => onNavigate(AppDestination.printQueue),
                        ),
                        _QuickLaunchTile(
                          icon: Icons.photo_camera_front_outlined,
                          title: 'Photo Studio',
                          description:
                              'Passport, visa, and ID photo sheet templates.',
                          onTap: () => onNavigate(AppDestination.photoStudio),
                        ),
                        _QuickLaunchTile(
                          icon: Icons.description_outlined,
                          title: 'Document Tools',
                          description:
                              'Upcoming PDF merge, split, and compression tools.',
                          onTap: () => onNavigate(AppDestination.documentTools),
                        ),
                        _QuickLaunchTile(
                          icon: Icons.settings_outlined,
                          title: 'Printer Settings',
                          description:
                              'Select default Windows printer and paper rules.',
                          onTap: () => onNavigate(AppDestination.settings),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  SectionPanel(
                    title: 'Recent Dispatches',
                    subtitle: 'Latest Windows spooler submissions in this session',
                    trailing: TextButton(
                      onPressed: () => onNavigate(AppDestination.history),
                      child: const Text('View History'),
                    ),
                    child: historyController.entries.isEmpty
                        ? const EmptyStateView(
                            compact: true,
                            icon: Icons.receipt_long_outlined,
                            title: 'No recent workstation activity',
                            description:
                                'Files dispatched from Print Queue will appear here with spooler job numbers and outcomes.',
                          )
                        : Column(
                            children: [
                              for (final entry
                                  in historyController.entries.take(5)) ...[
                                Row(
                                  children: [
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            entry.fileName,
                                            style: AppTypography.label.copyWith(
                                              color: AppColors.textPrimary,
                                              fontWeight: FontWeight.w600,
                                            ),
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                          Text(
                                            '${entry.printerName} • ${entry.pagesSubmitted}p × ${entry.copiesSubmitted} (${entry.paperCode})',
                                            style: AppTypography.caption,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(width: AppSpacing.sm),
                                    StatusBadge(
                                      label: entry.outcome ==
                                              PrintDispatchOutcome
                                                  .spoolerAccepted
                                          ? 'Spooler #${entry.spoolerJobId ?? '—'}'
                                          : 'Failed',
                                      tone: entry.outcome ==
                                              PrintDispatchOutcome
                                                  .spoolerAccepted
                                          ? StatusBadgeTone.success
                                          : StatusBadgeTone.warning,
                                    ),
                                  ],
                                ),
                                if (entry !=
                                    historyController.entries.take(5).last)
                                  const Divider(
                                    height: 14,
                                    thickness: 1,
                                    color: AppColors.divider,
                                  ),
                              ],
                            ],
                          ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }
}

class _ReadinessItem {
  const _ReadinessItem({
    required this.label,
    required this.value,
    required this.detail,
    required this.icon,
    required this.onTap,
  });

  final String label;
  final String value;
  final String detail;
  final IconData icon;
  final VoidCallback onTap;
}

class _ReadinessGrid extends StatelessWidget {
  const _ReadinessGrid({
    required this.columns,
    required this.items,
  });

  final int columns;
  final List<_ReadinessItem> items;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        const spacing = AppSpacing.sm;
        final itemWidth =
            (constraints.maxWidth - spacing * (columns - 1)) / columns;

        return Wrap(
          spacing: spacing,
          runSpacing: spacing,
          children: [
            for (final item in items)
              SizedBox(
                width: itemWidth,
                child: Material(
                  color: AppColors.surface,
                  borderRadius: AppSpacing.borderRadiusSm,
                  child: InkWell(
                    onTap: item.onTap,
                    borderRadius: AppSpacing.borderRadiusSm,
                    hoverColor: AppColors.surfaceSubtle,
                    child: Container(
                      padding: const EdgeInsets.all(AppSpacing.sm + 2),
                      decoration: BoxDecoration(
                        borderRadius: AppSpacing.borderRadiusSm,
                        border: Border.all(color: AppColors.border),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  item.label,
                                  style: AppTypography.caption,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              Icon(
                                item.icon,
                                size: 15,
                                color: AppColors.textMuted,
                              ),
                            ],
                          ),
                          const SizedBox(height: AppSpacing.xs),
                          Text(
                            item.value,
                            style: AppTypography.metricValue,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 2),
                          Text(
                            item.detail,
                            style: AppTypography.caption,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _QuickLaunchTile extends StatelessWidget {
  const _QuickLaunchTile({
    required this.icon,
    required this.title,
    required this.description,
    required this.onTap,
    this.isPrimary = false,
  });

  final IconData icon;
  final String title;
  final String description;
  final VoidCallback onTap;
  final bool isPrimary;

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: const BoxConstraints(minWidth: 210, maxWidth: 280),
      child: Material(
        color: isPrimary ? AppColors.accentTint : AppColors.surfaceSubtle,
        borderRadius: AppSpacing.borderRadiusSm,
        child: InkWell(
          onTap: onTap,
          borderRadius: AppSpacing.borderRadiusSm,
          child: Container(
            padding: const EdgeInsets.all(AppSpacing.sm),
            decoration: BoxDecoration(
              borderRadius: AppSpacing.borderRadiusSm,
              border: Border.all(
                color: isPrimary ? AppColors.accentBorder : AppColors.border,
              ),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  icon,
                  size: 18,
                  color: isPrimary ? AppColors.accent : AppColors.textSecondary,
                ),
                const SizedBox(width: AppSpacing.xs + 2),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title, style: AppTypography.cardTitle),
                      const SizedBox(height: 2),
                      Text(
                        description,
                        style: AppTypography.caption,
                      ),
                    ],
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
