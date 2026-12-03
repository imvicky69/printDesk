import 'package:desktop_drop/desktop_drop.dart';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/utils/responsive_layout.dart';
import '../../../core/widgets/empty_state_view.dart';
import '../../../core/widgets/section_panel.dart';
import '../../../core/widgets/status_badge.dart';
import '../../../core/widgets/workspace_header.dart';
import '../../printing/data/print_layout_renderer.dart';
import '../../printing/domain/printer_device.dart';
import '../../settings/presentation/settings_controller.dart';
import '../domain/print_job.dart';
import 'print_queue_controller.dart';
import 'widgets/job_preview_panel.dart';
import 'widgets/print_config_panel.dart';

/// Primary workstation workspace for importing, previewing, configuring, and
/// directly printing local PDF, JPG, and PNG documents.
class PrintQueuePage extends StatefulWidget {
  const PrintQueuePage({
    required this.controller,
    required this.settingsController,
    required this.onOpenSettings,
    this.onOpenImageInPhotoStudio,
    super.key,
  });

  final PrintQueueController controller;
  final SettingsController settingsController;
  final VoidCallback onOpenSettings;
  final ValueChanged<String>? onOpenImageInPhotoStudio;

  @override
  State<PrintQueuePage> createState() => _PrintQueuePageState();
}

class _PrintQueuePageState extends State<PrintQueuePage> {
  late final TextEditingController _searchController;
  bool _isDragHovering = false;

  @override
  void initState() {
    super.initState();
    _searchController = TextEditingController(
      text: widget.controller.searchQuery,
    );
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _pickAndImportFiles() async {
    const typeGroup = XTypeGroup(
      label: 'Printable Documents',
      extensions: ['pdf', 'jpg', 'jpeg', 'png'],
    );
    final files = await openFiles(acceptedTypeGroups: [typeGroup]);
    if (files.isEmpty) {
      return;
    }
    await widget.controller.importFiles(
      files.map((f) => f.path).toList(growable: false),
    );
  }

  Future<void> _handlePrintJob(String jobId) async {
    final feedback = await widget.controller.printJob(jobId);
    if (!mounted) {
      return;
    }

    if (feedback.status == PrintRequestStatus.requiresDuplicateConfirmation) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text(
            'Confirm Repeat Print',
            style: AppTypography.sectionTitle,
          ),
          content: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 400),
            child: Text(feedback.message, style: AppTypography.bodyMuted),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('Print Another Copy'),
            ),
          ],
        ),
      );
      if (confirmed == true && mounted) {
        final repeatFeedback = await widget.controller.printJob(
          jobId,
          confirmDuplicate: true,
        );
        if (mounted) {
          _showFeedbackSnackBar(repeatFeedback);
        }
      }
      return;
    }

    _showFeedbackSnackBar(feedback);
  }

  Future<void> _handleFinishJob(String jobId) async {
    final msg = await widget.controller.finishJob(jobId);
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(msg),
          duration: const Duration(seconds: 3),
        ),
      );
  }

  void _showFeedbackSnackBar(PrintRequestFeedback feedback) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(feedback.message),
          duration: const Duration(seconds: 4),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([
        widget.controller,
        widget.settingsController,
      ]),
      builder: (context, _) {
        final selectedJob = widget.controller.selectedJob;
        final printers = widget.settingsController.printers;
        final selectedPrinter = selectedJob != null
            ? widget.controller.resolvePrinterForJob(selectedJob)
            : widget.settingsController.effectiveDefaultPrinter;

        return DropTarget(
          onDragEntered: (_) => setState(() => _isDragHovering = true),
          onDragExited: (_) => setState(() => _isDragHovering = false),
          onDragDone: (details) async {
            setState(() => _isDragHovering = false);
            final paths = details.files
                .map((file) => file.path)
                .where((path) => path.isNotEmpty)
                .toList(growable: false);
            await widget.controller.importFiles(paths);
          },
          child: LayoutBuilder(
            builder: (context, constraints) {
              final padding = ResponsiveLayout.pagePaddingForWidth(
                constraints.maxWidth,
              );
              // Enable 3-pane layout across all standard laptops & desktops.
              final isWideThreePane = constraints.maxWidth >= 900;
              final isMediumTwoPane =
                  constraints.maxWidth >= 700 && constraints.maxWidth < 900;

              return Stack(
                children: [
                  Padding(
                    padding: padding,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (widget.controller.jobs.isEmpty) ...[
                          WorkspaceHeader(
                            title: 'Print Queue',
                            subtitle: 'Local Windows printing workspace.',
                            badge: const StatusBadge(
                              label: '0 In Queue',
                              tone: StatusBadgeTone.neutral,
                            ),
                            actions: [
                              OutlinedButton.icon(
                                onPressed:
                                    widget.settingsController.isLoadingPrinters
                                    ? null
                                    : widget.settingsController.refreshPrinters,
                                icon: const Icon(Icons.refresh, size: 16),
                                label: const Text('Refresh Printers'),
                              ),
                            ],
                          ),
                          if (widget.controller.lastImportMessage != null) ...[
                            const SizedBox(height: AppSpacing.xs),
                            _ImportAlertBar(
                              message: widget.controller.lastImportMessage!,
                              onDismiss: widget.controller.clearImportMessage,
                            ),
                          ],
                          const SizedBox(height: AppSpacing.sm),
                          Expanded(
                            child: SectionPanel(
                              expandBody: true,
                              child: EmptyStateView(
                                icon: Icons.upload_file_outlined,
                                title: 'Drop files to print',
                                description:
                                    'Drag & drop PDF, JPG, or PNG files here, or browse from this PC.',
                                primaryAction: FilledButton.icon(
                                  onPressed: widget.controller.isImporting
                                      ? null
                                      : _pickAndImportFiles,
                                  icon: const Icon(Icons.add, size: 16),
                                  label: Text(
                                    widget.controller.isImporting
                                        ? 'Importing...'
                                        : 'Add Files',
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ] else ...[
                          _QueueToolbar(
                            controller: widget.controller,
                            searchController: _searchController,
                            isLoadingPrinters:
                                widget.settingsController.isLoadingPrinters,
                            onRefreshPrinters:
                                widget.settingsController.refreshPrinters,
                            onAddFiles: _pickAndImportFiles,
                          ),
                          if (widget.controller.lastImportMessage != null) ...[
                            const SizedBox(height: AppSpacing.xs),
                            _ImportAlertBar(
                              message: widget.controller.lastImportMessage!,
                              onDismiss: widget.controller.clearImportMessage,
                            ),
                          ],
                          const SizedBox(height: AppSpacing.sm),
                          Expanded(
                            child: _buildWorkspaceBody(
                              isWideThreePane: isWideThreePane,
                              isMediumTwoPane: isMediumTwoPane,
                              selectedJob: selectedJob,
                              printers: printers,
                              selectedPrinter: selectedPrinter,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  if (_isDragHovering)
                    Positioned.fill(
                      child: IgnorePointer(
                        child: Container(
                          margin: const EdgeInsets.all(AppSpacing.xs),
                          decoration: BoxDecoration(
                            color: AppColors.accentTint.withValues(alpha: 0.72),
                            borderRadius: AppSpacing.borderRadiusMd,
                            border: Border.all(
                              color: AppColors.accent,
                              width: 2,
                            ),
                          ),
                          child: const Center(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.upload_file_outlined,
                                  size: 36,
                                  color: AppColors.accent,
                                ),
                                SizedBox(height: AppSpacing.xs),
                                Text(
                                  'Drop PDF, JPG, or PNG files to add to Print Queue',
                                  style: AppTypography.sectionTitle,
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
          ),
        );
      },
    );
  }

  Widget _buildWorkspaceBody({
    required bool isWideThreePane,
    required bool isMediumTwoPane,
    required PrintJob? selectedJob,
    required List<PrinterDevice> printers,
    required PrinterDevice? selectedPrinter,
  }) {
    final queuePanel = _QueueListPanel(
      controller: widget.controller,
      onAddFilesPressed: _pickAndImportFiles,
      onQuickPrint: _handlePrintJob,
      expandBody: isWideThreePane || isMediumTwoPane,
    );

    final previewPanel = JobPreviewPanel(
      job: selectedJob,
      expandBody: isWideThreePane || isMediumTwoPane,
      onConfigChanged: selectedJob == null
          ? null
          : (updated) => widget.controller.updateJobConfig(selectedJob.id, updated),
      onOpenInPhotoStudio: (selectedJob != null &&
              selectedJob.isImage &&
              widget.onOpenImageInPhotoStudio != null)
          ? () => widget.onOpenImageInPhotoStudio!(selectedJob.filePath)
          : null,
    );

    final configPanel = PrintConfigPanel(
      job: selectedJob,
      printers: widget.settingsController.printers,
      selectedPrinter: selectedPrinter,
      expandBody: isWideThreePane,
      onConfigChanged: (updated) {
        if (selectedJob != null) {
          widget.controller.updateJobConfig(selectedJob.id, updated);
        }
      },
      onPrintPressed: () {
        if (selectedJob != null) {
          _handlePrintJob(selectedJob.id);
        }
      },
      onFinishPressed: () {
        if (selectedJob != null) {
          _handleFinishJob(selectedJob.id);
        }
      },
      onRefreshSpoolerStatus: () {
        if (selectedJob != null) {
          widget.controller.refreshJobSpoolerStatus(selectedJob.id);
        }
      },
      onOpenSettings: widget.onOpenSettings,
    );

    if (isWideThreePane) {
      return Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(width: 256, child: queuePanel),
          const SizedBox(width: AppSpacing.sm),
          Expanded(child: previewPanel),
          const SizedBox(width: AppSpacing.sm),
          SizedBox(width: 306, child: configPanel),
        ],
      );
    }

    if (isMediumTwoPane) {
      return Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(width: 244, child: queuePanel),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SizedBox(height: 360, child: previewPanel),
                  const SizedBox(height: AppSpacing.sm),
                  PrintConfigPanel(
                    job: selectedJob,
                    printers: widget.settingsController.printers,
                    selectedPrinter: selectedPrinter,
                    expandBody: false,
                    onConfigChanged: (updated) {
                      if (selectedJob != null) {
                        widget.controller.updateJobConfig(
                          selectedJob.id,
                          updated,
                        );
                      }
                    },
                    onPrintPressed: () {
                      if (selectedJob != null) {
                        _handlePrintJob(selectedJob.id);
                      }
                    },
                    onFinishPressed: () {
                      if (selectedJob != null) {
                        _handleFinishJob(selectedJob.id);
                      }
                    },
                    onRefreshSpoolerStatus: () {
                      if (selectedJob != null) {
                        widget.controller.refreshJobSpoolerStatus(
                          selectedJob.id,
                        );
                      }
                    },
                    onOpenSettings: widget.onOpenSettings,
                  ),
                ],
              ),
            ),
          ),
        ],
      );
    }

    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: 240,
            child: _QueueListPanel(
              controller: widget.controller,
              onAddFilesPressed: _pickAndImportFiles,
              onQuickPrint: _handlePrintJob,
              expandBody: true,
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          SizedBox(
            height: 320,
            child: JobPreviewPanel(
              job: selectedJob,
              expandBody: true,
              onConfigChanged: selectedJob == null
                  ? null
                  : (updated) =>
                      widget.controller.updateJobConfig(selectedJob.id, updated),
              onOpenInPhotoStudio: (selectedJob != null &&
                      selectedJob.isImage &&
                      widget.onOpenImageInPhotoStudio != null)
                  ? () => widget.onOpenImageInPhotoStudio!(selectedJob.filePath)
                  : null,
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          PrintConfigPanel(
            job: selectedJob,
            printers: widget.settingsController.printers,
            selectedPrinter: selectedPrinter,
            expandBody: false,
            onConfigChanged: (updated) {
              if (selectedJob != null) {
                widget.controller.updateJobConfig(selectedJob.id, updated);
              }
            },
            onPrintPressed: () {
              if (selectedJob != null) {
                _handlePrintJob(selectedJob.id);
              }
            },
            onFinishPressed: () {
              if (selectedJob != null) {
                _handleFinishJob(selectedJob.id);
              }
            },
            onRefreshSpoolerStatus: () {
              if (selectedJob != null) {
                widget.controller.refreshJobSpoolerStatus(selectedJob.id);
              }
            },
            onOpenSettings: widget.onOpenSettings,
          ),
        ],
      ),
    );
  }
}

class _ImportAlertBar extends StatelessWidget {
  const _ImportAlertBar({
    required this.message,
    required this.onDismiss,
  });

  final String message;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.sm,
        vertical: AppSpacing.xs,
      ),
      decoration: BoxDecoration(
        color: AppColors.warningBg,
        borderRadius: AppSpacing.borderRadiusSm,
        border: Border.all(color: AppColors.warningBorder),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.warning_amber_outlined,
            size: 16,
            color: AppColors.warningText,
          ),
          const SizedBox(width: AppSpacing.xs),
          Expanded(
            child: Text(
              message,
              style: AppTypography.bodyMuted.copyWith(
                color: AppColors.warningText,
              ),
            ),
          ),
          IconButton(
            onPressed: onDismiss,
            icon: const Icon(Icons.close, size: 15),
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 24, minHeight: 24),
          ),
        ],
      ),
    );
  }
}

class _QueueToolbar extends StatelessWidget {
  const _QueueToolbar({
    required this.controller,
    required this.searchController,
    required this.isLoadingPrinters,
    required this.onRefreshPrinters,
    required this.onAddFiles,
  });

  final PrintQueueController controller;
  final TextEditingController searchController;
  final bool isLoadingPrinters;
  final VoidCallback onRefreshPrinters;
  final VoidCallback onAddFiles;

  @override
  Widget build(BuildContext context) {
    return Container(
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
        builder: (context, constraints) {
          final isNarrow = constraints.maxWidth < 760;
          final filterRow = Wrap(
            spacing: AppSpacing.xxs,
            runSpacing: AppSpacing.xxs,
            children: [
              for (final filter in PrintQueueFilter.values)
                _FilterChipTab(
                  label: filter.label,
                  count: controller.countForFilter(filter),
                  selected: controller.activeFilter == filter,
                  onTap: () => controller.setFilter(filter),
                ),
            ],
          );

          final actionGroup = Row(
            mainAxisSize: isNarrow ? MainAxisSize.max : MainAxisSize.min,
            children: [
              Expanded(
                flex: isNarrow ? 1 : 0,
                child: SizedBox(
                  width: isNarrow ? null : 210,
                  height: 32,
                  child: TextField(
                    controller: searchController,
                    onChanged: controller.setSearchQuery,
                    style: AppTypography.body,
                    decoration: const InputDecoration(
                      hintText: 'Search files or #token...',
                      prefixIcon: Icon(
                        Icons.search,
                        size: 16,
                        color: AppColors.textMuted,
                      ),
                      prefixIconConstraints: BoxConstraints(
                        minWidth: 32,
                        minHeight: 32,
                      ),
                      contentPadding: EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 6,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: AppSpacing.xs),
              IconButton(
                tooltip: 'Refresh Printers',
                onPressed: isLoadingPrinters ? null : onRefreshPrinters,
                style: IconButton.styleFrom(
                  minimumSize: const Size(32, 32),
                  shape: const RoundedRectangleBorder(
                    borderRadius: AppSpacing.borderRadiusSm,
                    side: BorderSide(color: AppColors.border),
                  ),
                ),
                icon: const Icon(Icons.refresh, size: 16),
              ),
              const SizedBox(width: AppSpacing.xs),
              FilledButton.icon(
                onPressed: controller.isImporting ? null : onAddFiles,
                style: FilledButton.styleFrom(
                  minimumSize: const Size(0, 32),
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                ),
                icon: const Icon(Icons.add, size: 16),
                label: Text(
                  controller.isImporting ? 'Importing...' : 'Add Files',
                ),
              ),
            ],
          );

          if (isNarrow) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                filterRow,
                const SizedBox(height: AppSpacing.xs),
                actionGroup,
              ],
            );
          }

          return Row(
            children: [
              Expanded(child: filterRow),
              const SizedBox(width: AppSpacing.sm),
              actionGroup,
            ],
          );
        },
      ),
    );
  }
}

class _FilterChipTab extends StatelessWidget {
  const _FilterChipTab({
    required this.label,
    required this.count,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final int count;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: AppSpacing.borderRadiusXs,
      child: Container(
        height: 28,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        decoration: BoxDecoration(
          color: selected ? AppColors.accentTint : Colors.transparent,
          borderRadius: AppSpacing.borderRadiusXs,
          border: Border.all(
            color: selected ? AppColors.accentBorder : Colors.transparent,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                color: selected ? AppColors.accent : AppColors.textSecondary,
              ),
            ),
            const SizedBox(width: 5),
            Text(
              '$count',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: selected ? AppColors.accent : AppColors.textMuted,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _QueueListPanel extends StatelessWidget {
  const _QueueListPanel({
    required this.controller,
    required this.onAddFilesPressed,
    required this.onQuickPrint,
    required this.expandBody,
  });

  final PrintQueueController controller;
  final VoidCallback onAddFilesPressed;
  final ValueChanged<String> onQuickPrint;
  final bool expandBody;

  @override
  Widget build(BuildContext context) {
    final visibleJobs = controller.filteredJobs;
    final hasSearch = controller.searchQuery.trim().isNotEmpty;

    return SectionPanel(
      title: 'Documents',
      subtitle: 'Drag & drop PDF, JPG, or PNG',
      padding: EdgeInsets.zero,
      expandBody: expandBody,
      child: visibleJobs.isEmpty
          ? EmptyStateView(
              compact: true,
              icon: Icons.inbox_outlined,
              title: hasSearch
                  ? 'No matching documents'
                  : 'Print queue is empty',
              description: hasSearch
                  ? 'Clear the search filter or add new files.'
                  : 'Drop PDF, JPG, or PNG files here or click Add Files to prepare documents for printing.',
              primaryAction: hasSearch
                  ? OutlinedButton(
                      onPressed: () => controller.setSearchQuery(''),
                      child: const Text('Clear search'),
                    )
                  : FilledButton.icon(
                      onPressed: onAddFilesPressed,
                      icon: const Icon(Icons.upload_file_outlined, size: 16),
                      label: const Text('Add Files'),
                    ),
            )
          : ListView.separated(
              padding: const EdgeInsets.all(AppSpacing.xs),
              itemCount: visibleJobs.length,
              separatorBuilder: (_, _) => const SizedBox(height: 6),
              itemBuilder: (context, index) {
                final job = visibleJobs[index];
                final isSelected = job.id == controller.selectedJobId;
                return _QueueJobTile(
                  job: job,
                  selected: isSelected,
                  onTap: () => controller.selectJob(job.id),
                  onPrint: () => onQuickPrint(job.id),
                  onRemove: () => controller.removeJob(job.id),
                );
              },
            ),
    );
  }
}

class _QueueJobTile extends StatelessWidget {
  const _QueueJobTile({
    required this.job,
    required this.selected,
    required this.onTap,
    required this.onPrint,
    required this.onRemove,
  });

  final PrintJob job;
  final bool selected;
  final VoidCallback onTap;
  final VoidCallback onPrint;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final statusTone = switch (job.status) {
      PrintJobStatus.queued => StatusBadgeTone.neutral,
      PrintJobStatus.printing => StatusBadgeTone.accent,
      PrintJobStatus.spoolerAccepted => StatusBadgeTone.success,
      PrintJobStatus.failed => StatusBadgeTone.warning,
    };

    return Material(
      color: selected ? AppColors.accentTint : AppColors.surfaceSubtle,
      borderRadius: AppSpacing.borderRadiusSm,
      child: InkWell(
        onTap: onTap,
        borderRadius: AppSpacing.borderRadiusSm,
        child: Container(
          padding: const EdgeInsets.all(AppSpacing.xs),
          decoration: BoxDecoration(
            borderRadius: AppSpacing.borderRadiusSm,
            border: Border.all(
              color: selected ? AppColors.accentBorder : AppColors.border,
            ),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _JobThumbnail(job: job),
              const SizedBox(width: AppSpacing.xs),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        if (job.counterToken != null) ...[
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 5,
                              vertical: 1,
                            ),
                            margin: const EdgeInsets.only(right: 5),
                            decoration: BoxDecoration(
                              color: AppColors.accentTint,
                              borderRadius: AppSpacing.borderRadiusXs,
                              border: Border.all(color: AppColors.accentBorder),
                            ),
                            child: Text(
                              job.counterToken!,
                              style: AppTypography.mono.copyWith(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w600,
                                color: AppColors.accent,
                              ),
                            ),
                          ),
                        ],
                        Expanded(
                          child: Text(
                            job.displayFileName,
                            style: AppTypography.label.copyWith(
                              color: AppColors.textPrimary,
                              fontWeight: FontWeight.w600,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${job.pageCount} ${job.pageCount == 1 ? 'page' : 'pages'} • ${job.format.label} • ${job.config.copies}×',
                      style: AppTypography.caption,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 5),
                    Row(
                      children: [
                        Expanded(
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: StatusBadge(
                              label: job.spoolerJobId != null &&
                                      job.status == PrintJobStatus.spoolerAccepted
                                  ? 'Spooler #${job.spoolerJobId}'
                                  : job.status.label,
                              tone: statusTone,
                            ),
                          ),
                        ),
                        const SizedBox(width: 4),
                        if (job.status != PrintJobStatus.printing) ...[
                          InkWell(
                            onTap: onPrint,
                            borderRadius: AppSpacing.borderRadiusXs,
                            child: const Padding(
                              padding: EdgeInsets.all(3),
                              child: Icon(
                                Icons.print_outlined,
                                size: 15,
                                color: AppColors.accent,
                              ),
                            ),
                          ),
                          const SizedBox(width: 2),
                          InkWell(
                            onTap: onRemove,
                            borderRadius: AppSpacing.borderRadiusXs,
                            child: const Padding(
                              padding: EdgeInsets.all(3),
                              child: Icon(
                                Icons.close,
                                size: 15,
                                color: AppColors.textMuted,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _JobThumbnail extends StatelessWidget {
  const _JobThumbnail({required this.job});

  final PrintJob job;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 38,
      height: 48,
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: AppSpacing.borderRadiusXs,
        border: Border.all(color: AppColors.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: job.thumbnailPng != null
          ? Image.memory(
              job.thumbnailPng!,
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) => _fallbackIcon(),
            )
          : _fallbackIcon(),
    );
  }

  Widget _fallbackIcon() {
    return Center(
      child: Icon(
        job.format == DocumentSourceFormat.pdf
            ? Icons.picture_as_pdf_outlined
            : Icons.image_outlined,
        size: 18,
        color: AppColors.textMuted,
      ),
    );
  }
}
