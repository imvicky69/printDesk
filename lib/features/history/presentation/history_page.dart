import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/utils/responsive_layout.dart';
import '../../../core/widgets/empty_state_view.dart';
import '../../../core/widgets/section_panel.dart';
import '../../../core/widgets/status_badge.dart';
import '../../../core/widgets/workspace_header.dart';
import '../../printing/domain/print_submission_result.dart';
import '../domain/print_history_entry.dart';
import 'history_controller.dart';

/// Print dispatch history connected to real session spooler submissions.
class HistoryPage extends StatefulWidget {
  const HistoryPage({
    required this.controller,
    required this.onGoToQueue,
    super.key,
  });

  final HistoryController controller;
  final VoidCallback onGoToQueue;

  @override
  State<HistoryPage> createState() => _HistoryPageState();
}

class _HistoryPageState extends State<HistoryPage> {
  String _range = 'Today';
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  List<PrintHistoryEntry> _filterEntries(List<PrintHistoryEntry> all) {
    final now = DateTime.now();
    final query = _searchQuery.trim().toLowerCase();
    return all.where((entry) {
      final matchesRange = switch (_range) {
        'Today' =>
          entry.timestamp.year == now.year &&
              entry.timestamp.month == now.month &&
              entry.timestamp.day == now.day,
        'Last 7 Days' =>
          now.difference(entry.timestamp).inDays < 7,
        _ => true,
      };
      if (!matchesRange) {
        return false;
      }
      if (query.isEmpty) {
        return true;
      }
      return entry.fileName.toLowerCase().contains(query) ||
          entry.printerName.toLowerCase().contains(query) ||
          '${entry.spoolerJobId ?? ''}'.contains(query);
    }).toList(growable: false);
  }

  String _formatTime(DateTime dt) {
    final h = dt.hour.toString().padLeft(2, '0');
    final m = dt.minute.toString().padLeft(2, '0');
    final s = dt.second.toString().padLeft(2, '0');
    return '$h:$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final entries = _filterEntries(widget.controller.entries);

        return LayoutBuilder(
          builder: (context, constraints) {
            final padding = ResponsiveLayout.pagePaddingForWidth(
              constraints.maxWidth,
            );

            return Padding(
              padding: padding,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  WorkspaceHeader(
                    title: 'History',
                    subtitle:
                        'Local Windows spooler submissions, job numbers, and dispatch outcomes.',
                    badge: StatusBadge(
                      label: '${widget.controller.entries.length} Records',
                      tone: widget.controller.entries.isEmpty
                          ? StatusBadgeTone.neutral
                          : StatusBadgeTone.accent,
                    ),
                    actions: [
                      OutlinedButton.icon(
                        onPressed: widget.onGoToQueue,
                        icon: const Icon(Icons.print_outlined, size: 16),
                        label: const Text('Print Queue'),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.md),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.sm,
                      vertical: AppSpacing.xs,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.surface,
                      borderRadius: AppSpacing.borderRadiusSm,
                      border: Border.all(color: AppColors.border),
                    ),
                    child: LayoutBuilder(
                      builder: (context, toolbarConstraints) {
                        final isNarrow = toolbarConstraints.maxWidth < 640;
                        final rangeChips = Wrap(
                          spacing: AppSpacing.xxs,
                          runSpacing: AppSpacing.xxs,
                          children: [
                            for (final range in const [
                              'Today',
                              'Last 7 Days',
                              'All Time',
                            ])
                              ChoiceChip(
                                label: Text(range),
                                selected: _range == range,
                                onSelected: (_) =>
                                    setState(() => _range = range),
                                visualDensity: VisualDensity.compact,
                                shape: const RoundedRectangleBorder(
                                  borderRadius: AppSpacing.borderRadiusXs,
                                ),
                              ),
                          ],
                        );

                        final searchField = SizedBox(
                          width: isNarrow ? double.infinity : 250,
                          height: 32,
                          child: TextField(
                            controller: _searchController,
                            onChanged: (value) =>
                                setState(() => _searchQuery = value),
                            style: AppTypography.body,
                            decoration: const InputDecoration(
                              hintText: 'Filter by file, printer, or job #...',
                              prefixIcon: Icon(
                                Icons.search,
                                size: 16,
                                color: AppColors.textMuted,
                              ),
                              prefixIconConstraints: BoxConstraints(
                                minWidth: 32,
                                minHeight: 32,
                              ),
                            ),
                          ),
                        );

                        if (isNarrow) {
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              rangeChips,
                              const SizedBox(height: AppSpacing.xs),
                              searchField,
                            ],
                          );
                        }

                        return Row(
                          children: [
                            Expanded(child: rangeChips),
                            const SizedBox(width: AppSpacing.sm),
                            searchField,
                          ],
                        );
                      },
                    ),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Expanded(
                    child: SectionPanel(
                      padding: EdgeInsets.zero,
                      expandBody: true,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: AppSpacing.md,
                              vertical: AppSpacing.xs + 1,
                            ),
                            decoration: const BoxDecoration(
                              color: AppColors.surfaceSubtle,
                              border: Border(
                                bottom: BorderSide(color: AppColors.divider),
                              ),
                            ),
                            child: const Row(
                              children: [
                                SizedBox(
                                  width: 76,
                                  child: Text(
                                    'TIME',
                                    style: AppTypography.tableHeader,
                                  ),
                                ),
                                Expanded(
                                  flex: 3,
                                  child: Text(
                                    'DOCUMENT',
                                    style: AppTypography.tableHeader,
                                  ),
                                ),
                                Expanded(
                                  flex: 2,
                                  child: Text(
                                    'PRINTER',
                                    style: AppTypography.tableHeader,
                                  ),
                                ),
                                SizedBox(
                                  width: 112,
                                  child: Text(
                                    'SHEETS',
                                    style: AppTypography.tableHeader,
                                  ),
                                ),
                                SizedBox(
                                  width: 140,
                                  child: Text(
                                    'OUTCOME',
                                    style: AppTypography.tableHeader,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Expanded(
                            child: entries.isEmpty
                                ? EmptyStateView(
                                    icon: Icons.history_toggle_off_outlined,
                                    title: _searchQuery.trim().isNotEmpty
                                        ? 'No matching print history'
                                        : 'No print history recorded ($_range)',
                                    description: _searchQuery.trim().isNotEmpty
                                        ? 'Clear the filter to return to the history log.'
                                        : 'Dispatched print jobs, spooler job IDs, and page totals will appear here.',
                                    primaryAction: _searchQuery.trim().isNotEmpty
                                        ? OutlinedButton(
                                            onPressed: () {
                                              _searchController.clear();
                                              setState(() => _searchQuery = '');
                                            },
                                            child: const Text('Clear filter'),
                                          )
                                        : OutlinedButton.icon(
                                            onPressed: widget.onGoToQueue,
                                            icon: const Icon(
                                              Icons.print_outlined,
                                              size: 16,
                                            ),
                                            label: const Text(
                                              'Go to Print Queue',
                                            ),
                                          ),
                                  )
                                : ListView.separated(
                                    itemCount: entries.length,
                                    separatorBuilder: (_, _) => const Divider(
                                      height: 1,
                                      thickness: 1,
                                      color: AppColors.divider,
                                    ),
                                    itemBuilder: (context, index) {
                                      final entry = entries[index];
                                      final accepted =
                                          entry.outcome ==
                                          PrintDispatchOutcome.spoolerAccepted;
                                      return Padding(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: AppSpacing.md,
                                          vertical: AppSpacing.xs + 2,
                                        ),
                                        child: Row(
                                          children: [
                                            SizedBox(
                                              width: 76,
                                              child: Text(
                                                _formatTime(entry.timestamp),
                                                style: AppTypography.mono,
                                              ),
                                            ),
                                            Expanded(
                                              flex: 3,
                                              child: Column(
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.start,
                                                children: [
                                                  Text(
                                                    entry.fileName,
                                                    style: AppTypography.label
                                                        .copyWith(
                                                          color: AppColors
                                                              .textPrimary,
                                                        ),
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                  ),
                                                  if (entry.errorMessage !=
                                                      null)
                                                    Text(
                                                      entry.errorMessage!,
                                                      style: AppTypography
                                                          .caption
                                                          .copyWith(
                                                            color: AppColors
                                                                .warningText,
                                                          ),
                                                      maxLines: 1,
                                                      overflow:
                                                          TextOverflow.ellipsis,
                                                    )
                                                  else if (entry
                                                          .spoolerLifecycle !=
                                                      null)
                                                    Text(
                                                      entry
                                                          .spoolerLifecycle!
                                                          .label,
                                                      style:
                                                          AppTypography.caption,
                                                      overflow:
                                                          TextOverflow.ellipsis,
                                                    ),
                                                ],
                                              ),
                                            ),
                                            Expanded(
                                              flex: 2,
                                              child: Text(
                                                entry.printerName,
                                                style: AppTypography.bodyMuted,
                                                overflow: TextOverflow.ellipsis,
                                              ),
                                            ),
                                            SizedBox(
                                              width: 112,
                                              child: Text(
                                                '${entry.pagesSubmitted}p × ${entry.copiesSubmitted} • ${entry.paperCode}',
                                                style: AppTypography.caption,
                                                overflow: TextOverflow.ellipsis,
                                              ),
                                            ),
                                            SizedBox(
                                              width: 140,
                                              child: Row(
                                                children: [
                                                  StatusBadge(
                                                    label: accepted
                                                        ? 'Spooler #${entry.spoolerJobId ?? '—'}'
                                                        : 'Failed',
                                                    tone: accepted
                                                        ? StatusBadgeTone
                                                              .success
                                                        : StatusBadgeTone
                                                              .warning,
                                                  ),
                                                  if (accepted &&
                                                      entry.spoolerJobId !=
                                                          null) ...[
                                                    const SizedBox(width: 4),
                                                    IconButton(
                                                      tooltip:
                                                          'Check spooler status',
                                                      onPressed: () => widget
                                                          .controller
                                                          .refreshSpoolerStatus(
                                                            entry.id,
                                                          ),
                                                      icon: const Icon(
                                                        Icons.refresh,
                                                        size: 14,
                                                      ),
                                                      padding: EdgeInsets.zero,
                                                      constraints:
                                                          const BoxConstraints(
                                                            minWidth: 22,
                                                            minHeight: 22,
                                                          ),
                                                    ),
                                                  ],
                                                ],
                                              ),
                                            ),
                                          ],
                                        ),
                                      );
                                    },
                                  ),
                          ),
                        ],
                      ),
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
