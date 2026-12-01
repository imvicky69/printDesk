import 'package:flutter/material.dart';
import 'package:printdesk/core/theme/app_colors.dart';
import 'package:printdesk/core/theme/app_spacing.dart';
import 'package:printdesk/core/theme/app_typography.dart';
import 'package:printdesk/core/widgets/empty_state_view.dart';
import 'package:printdesk/core/widgets/section_panel.dart';
import 'package:printdesk/core/widgets/status_badge.dart';
import 'package:printdesk/features/print_queue/domain/print_job.dart';
import 'package:printdesk/features/printing/data/page_range_parser.dart';
import 'package:printdesk/features/printing/domain/print_job_config.dart';
import 'package:printdesk/features/printing/domain/printer_device.dart';

/// Compact right-hand configuration & dispatch panel for the selected print job.
class PrintConfigPanel extends StatefulWidget {
  const PrintConfigPanel({
    required this.job,
    required this.printers,
    required this.selectedPrinter,
    required this.onConfigChanged,
    required this.onPrintPressed,
    required this.onRefreshSpoolerStatus,
    required this.onOpenSettings,
    super.key,
    this.expandBody = true,
  });

  final PrintJob? job;
  final List<PrinterDevice> printers;
  final PrinterDevice? selectedPrinter;
  final ValueChanged<PrintJobConfig> onConfigChanged;
  final VoidCallback onPrintPressed;
  final VoidCallback onRefreshSpoolerStatus;
  final VoidCallback onOpenSettings;
  final bool expandBody;

  @override
  State<PrintConfigPanel> createState() => _PrintConfigPanelState();
}

class _PrintConfigPanelState extends State<PrintConfigPanel> {
  late final TextEditingController _pageRangeController;
  String? _boundJobId;

  @override
  void initState() {
    super.initState();
    _boundJobId = widget.job?.id;
    _pageRangeController = TextEditingController(
      text: widget.job?.config.pageRangeText ?? '',
    );
  }

  @override
  void didUpdateWidget(covariant PrintConfigPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.job?.id != _boundJobId) {
      _boundJobId = widget.job?.id;
      _pageRangeController.text = widget.job?.config.pageRangeText ?? '';
    }
  }

  @override
  void dispose() {
    _pageRangeController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final job = widget.job;
    if (job == null) {
      return SectionPanel(
        title: 'Print Configuration',
        subtitle: 'Printer, paper, layout, and dispatch',
        expandBody: widget.expandBody,
        child: const EmptyStateView(
          compact: true,
          icon: Icons.tune_outlined,
          title: 'No job selected',
          description:
              'Select a queued file to choose printer, copies, page range, paper size, and duplex options.',
        ),
      );
    }

    final config = job.config;
    final printer = widget.selectedPrinter;
    final caps = printer?.capabilities ?? PrinterCapabilities.fallback;
    final paperOptions = caps.supportedPaperSizes;
    final currentPaper = paperOptions.contains(config.paperSize)
        ? config.paperSize
        : caps.resolvePaperSize(config.paperSize.paperId);

    final pageRangeValidation = PageRangeParser.parse(
      input: config.pageRangeText,
      totalPages: job.pageCount,
    );

    final printerAvailable = printer != null && printer.availability.canAcceptJobs;
    final isSending = job.status == PrintJobStatus.printing;
    final canDispatch =
        !isSending && printerAvailable && pageRangeValidation.isValid;

    final scrollableFields = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _FieldLabel(
          'PRINTER',
          trailing: InkWell(
            onTap: widget.onOpenSettings,
            child: Text(
              'Settings',
              style: AppTypography.caption.copyWith(color: AppColors.accent),
            ),
          ),
        ),
        const SizedBox(height: 4),
        if (widget.printers.isEmpty)
          const _WarningNotice(
            text: 'No Windows printers detected. Connect a printer and refresh.',
          )
        else
          DropdownButtonFormField<String>(
            initialValue: printer?.name,
            isExpanded: true,
            isDense: true,
            decoration: const InputDecoration(
              contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 7),
            ),
            style: AppTypography.body,
            items: [
              for (final p in widget.printers)
                DropdownMenuItem<String>(
                  value: p.name,
                  child: Row(
                    children: [
                      Icon(
                        p.availability.canAcceptJobs
                            ? Icons.circle
                            : Icons.error_outline,
                        size: 9,
                        color: p.availability.canAcceptJobs
                            ? AppColors.successText
                            : AppColors.warningText,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          p.isSystemDefault ? '${p.name} (Default)' : p.name,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
            onChanged: isSending
                ? null
                : (name) {
                    if (name != null) {
                      widget.onConfigChanged(config.copyWith(printerName: name));
                    }
                  },
          ),
        if (printer != null && !printer.availability.canAcceptJobs) ...[
          const SizedBox(height: 6),
          _WarningNotice(
            text:
                '${printer.availability.label}: ${printer.statusDetail ?? "Printer cannot accept jobs."}',
          ),
        ],
        const SizedBox(height: AppSpacing.xs + 2),
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const _FieldLabel('COPIES'),
                  const SizedBox(height: 4),
                  _CopiesStepper(
                    copies: config.copies,
                    maxCopies: caps.maxCopies,
                    enabled: !isSending,
                    onChanged: (next) =>
                        widget.onConfigChanged(config.copyWith(copies: next)),
                  ),
                ],
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              flex: 2,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _FieldLabel(
                    'PAGES (${job.pageCount} TOTAL)',
                    trailing: config.pageRangeText.isNotEmpty
                        ? InkWell(
                            onTap: isSending
                                ? null
                                : () {
                                    _pageRangeController.clear();
                                    widget.onConfigChanged(
                                      config.copyWith(pageRangeText: ''),
                                    );
                                  },
                            child: Text(
                              'All',
                              style: AppTypography.caption.copyWith(
                                color: AppColors.accent,
                              ),
                            ),
                          )
                        : null,
                  ),
                  const SizedBox(height: 4),
                  SizedBox(
                    height: AppSpacing.controlHeight,
                    child: TextField(
                      controller: _pageRangeController,
                      enabled: !isSending,
                      style: AppTypography.body,
                      decoration: const InputDecoration(
                        hintText: 'All (e.g. 1-3, 5)',
                      ),
                      onChanged: (value) => widget.onConfigChanged(
                        config.copyWith(pageRangeText: value),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        if (!pageRangeValidation.isValid) ...[
          const SizedBox(height: 4),
          Text(
            pageRangeValidation.errorMessage!,
            style: AppTypography.caption.copyWith(color: AppColors.warningText),
          ),
        ],
        const SizedBox(height: AppSpacing.xs + 2),
        const _FieldLabel('PAPER SIZE'),
        const SizedBox(height: 4),
        DropdownButtonFormField<PaperSizeOption>(
          initialValue: currentPaper,
          isExpanded: true,
          isDense: true,
          decoration: const InputDecoration(
            contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 7),
          ),
          style: AppTypography.body,
          items: [
            for (final option in paperOptions)
              DropdownMenuItem<PaperSizeOption>(
                value: option,
                child: Text(
                  '${option.name} (${option.widthMm.round()}×${option.heightMm.round()} mm)',
                  overflow: TextOverflow.ellipsis,
                ),
              ),
          ],
          onChanged: isSending
              ? null
              : (paper) {
                  if (paper != null) {
                    widget.onConfigChanged(config.copyWith(paperSize: paper));
                  }
                },
        ),
        const SizedBox(height: AppSpacing.xs + 2),
        const _FieldLabel('ORIENTATION'),
        const SizedBox(height: 4),
        _SegmentedPair<PrintOrientation>(
          leftValue: PrintOrientation.portrait,
          leftLabel: 'Portrait',
          rightValue: PrintOrientation.landscape,
          rightLabel: 'Landscape',
          selected: config.orientation,
          enabled: !isSending,
          onChanged: (value) =>
              widget.onConfigChanged(config.copyWith(orientation: value)),
        ),
        const SizedBox(height: AppSpacing.xs + 2),
        _FieldLabel(
          'COLOR MODE',
          trailing: !caps.supportsColor
              ? const Text('Mono driver', style: AppTypography.caption)
              : null,
        ),
        const SizedBox(height: 4),
        _SegmentedPair<PrintColorOption>(
          leftValue: PrintColorOption.grayscale,
          leftLabel: 'Grayscale',
          rightValue: PrintColorOption.color,
          rightLabel: 'Color',
          selected: config.colorOption,
          enabled: !isSending,
          rightEnabled: caps.supportsColor,
          onChanged: (value) =>
              widget.onConfigChanged(config.copyWith(colorOption: value)),
        ),
        const SizedBox(height: AppSpacing.xs + 2),
        _FieldLabel(
          'DUPLEX',
          trailing: !caps.supportsDuplex
              ? const Text('Not supported', style: AppTypography.caption)
              : null,
        ),
        const SizedBox(height: 4),
        DropdownButtonFormField<PrintDuplexMode>(
          initialValue: caps.supportsDuplex
              ? config.duplexMode
              : PrintDuplexMode.simplex,
          isExpanded: true,
          isDense: true,
          decoration: const InputDecoration(
            contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 7),
          ),
          style: AppTypography.body,
          items: [
            const DropdownMenuItem(
              value: PrintDuplexMode.simplex,
              child: Text('Single-sided'),
            ),
            if (caps.supportsDuplex) ...[
              const DropdownMenuItem(
                value: PrintDuplexMode.longEdge,
                child: Text('Double-sided (Long edge)'),
              ),
              const DropdownMenuItem(
                value: PrintDuplexMode.shortEdge,
                child: Text('Double-sided (Short edge)'),
              ),
            ],
          ],
          onChanged: (!isSending && caps.supportsDuplex)
              ? (value) {
                  if (value != null) {
                    widget.onConfigChanged(config.copyWith(duplexMode: value));
                  }
                }
              : null,
        ),
        const SizedBox(height: AppSpacing.xs + 2),
        const _FieldLabel('SCALING'),
        const SizedBox(height: 4),
        _SegmentedPair<PrintScaleMode>(
          leftValue: PrintScaleMode.fitToPage,
          leftLabel: 'Fit to page',
          rightValue: PrintScaleMode.actualSize,
          rightLabel: 'Actual size',
          selected: config.scaleMode,
          enabled: !isSending,
          onChanged: (value) =>
              widget.onConfigChanged(config.copyWith(scaleMode: value)),
        ),
      ],
    );

    final actionFooter = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Divider(height: 1, thickness: 1, color: AppColors.divider),
        const SizedBox(height: AppSpacing.xs + 2),
        _JobDispatchStatusBox(
          job: job,
          onRefreshSpoolerStatus: widget.onRefreshSpoolerStatus,
        ),
        const SizedBox(height: AppSpacing.xs + 2),
        FilledButton.icon(
          onPressed: canDispatch ? widget.onPrintPressed : null,
          icon: isSending
              ? const SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
              : Icon(
                  job.status == PrintJobStatus.failed
                      ? Icons.refresh
                      : Icons.print_outlined,
                  size: 16,
                ),
          label: Text(
            switch (job.status) {
              PrintJobStatus.printing => 'Sending to Spooler...',
              PrintJobStatus.failed => 'Retry Direct Print',
              PrintJobStatus.spoolerAccepted => 'Print Again',
              PrintJobStatus.queued =>
                'Print ${pageRangeValidation.isValid ? pageRangeValidation.zeroBasedPages.length : job.pageCount} Page(s) × ${config.copies}',
            },
          ),
        ),
      ],
    );

    return SectionPanel(
      title: 'Print Configuration',
      subtitle: job.fileName,
      expandBody: widget.expandBody,
      trailing: StatusBadge(
        label: job.status.label,
        tone: switch (job.status) {
          PrintJobStatus.queued => StatusBadgeTone.neutral,
          PrintJobStatus.printing => StatusBadgeTone.accent,
          PrintJobStatus.spoolerAccepted => StatusBadgeTone.success,
          PrintJobStatus.failed => StatusBadgeTone.warning,
        },
      ),
      child: widget.expandBody
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: SingleChildScrollView(child: scrollableFields)),
                const SizedBox(height: AppSpacing.xs),
                actionFooter,
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                scrollableFields,
                const SizedBox(height: AppSpacing.sm),
                actionFooter,
              ],
            ),
    );
  }
}

class _FieldLabel extends StatelessWidget {
  const _FieldLabel(this.text, {this.trailing});

  final String text;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(child: Text(text, style: AppTypography.tableHeader)),
        ?trailing,
      ],
    );
  }
}

class _CopiesStepper extends StatelessWidget {
  const _CopiesStepper({
    required this.copies,
    required this.maxCopies,
    required this.enabled,
    required this.onChanged,
  });

  final int copies;
  final int maxCopies;
  final bool enabled;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final canDecrement = enabled && copies > 1;
    final canIncrement = enabled && copies < maxCopies;

    return Container(
      height: AppSpacing.controlHeight,
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: AppSpacing.borderRadiusSm,
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        children: [
          InkWell(
            onTap: canDecrement ? () => onChanged(copies - 1) : null,
            borderRadius: const BorderRadius.only(
              topLeft: Radius.circular(AppSpacing.radiusSm),
              bottomLeft: Radius.circular(AppSpacing.radiusSm),
            ),
            child: SizedBox(
              width: 26,
              height: AppSpacing.controlHeight - 2,
              child: Icon(
                Icons.remove,
                size: 14,
                color: canDecrement
                    ? AppColors.textSecondary
                    : AppColors.textDisabled,
              ),
            ),
          ),
          Expanded(
            child: Text(
              '$copies',
              textAlign: TextAlign.center,
              style: AppTypography.mono.copyWith(color: AppColors.textPrimary),
            ),
          ),
          InkWell(
            onTap: canIncrement ? () => onChanged(copies + 1) : null,
            borderRadius: const BorderRadius.only(
              topRight: Radius.circular(AppSpacing.radiusSm),
              bottomRight: Radius.circular(AppSpacing.radiusSm),
            ),
            child: SizedBox(
              width: 26,
              height: AppSpacing.controlHeight - 2,
              child: Icon(
                Icons.add,
                size: 14,
                color: canIncrement
                    ? AppColors.textSecondary
                    : AppColors.textDisabled,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SegmentedPair<T> extends StatelessWidget {
  const _SegmentedPair({
    required this.leftValue,
    required this.leftLabel,
    required this.rightValue,
    required this.rightLabel,
    required this.selected,
    required this.enabled,
    required this.onChanged,
    this.rightEnabled = true,
  });

  final T leftValue;
  final String leftLabel;
  final T rightValue;
  final String rightLabel;
  final T selected;
  final bool enabled;
  final bool rightEnabled;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: AppSpacing.controlHeight,
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(
        color: AppColors.surfaceMuted,
        borderRadius: AppSpacing.borderRadiusSm,
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        children: [
          Expanded(
            child: _SegmentButton(
              label: leftLabel,
              selected: selected == leftValue,
              enabled: enabled,
              onTap: () => onChanged(leftValue),
            ),
          ),
          const SizedBox(width: 2),
          Expanded(
            child: _SegmentButton(
              label: rightLabel,
              selected: selected == rightValue,
              enabled: enabled && rightEnabled,
              onTap: () => onChanged(rightValue),
            ),
          ),
        ],
      ),
    );
  }
}

class _SegmentButton extends StatelessWidget {
  const _SegmentButton({
    required this.label,
    required this.selected,
    required this.enabled,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: enabled ? onTap : null,
      borderRadius: AppSpacing.borderRadiusXs,
      child: Container(
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected ? AppColors.surface : Colors.transparent,
          borderRadius: AppSpacing.borderRadiusXs,
          border: Border.all(
            color: selected ? AppColors.border : Colors.transparent,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
            color: !enabled
                ? AppColors.textDisabled
                : selected
                ? AppColors.textPrimary
                : AppColors.textSecondary,
          ),
          overflow: TextOverflow.ellipsis,
        ),
      ),
    );
  }
}

class _WarningNotice extends StatelessWidget {
  const _WarningNotice({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      decoration: BoxDecoration(
        color: AppColors.warningBg,
        borderRadius: AppSpacing.borderRadiusXs,
        border: Border.all(color: AppColors.warningBorder),
      ),
      child: Text(
        text,
        style: AppTypography.caption.copyWith(color: AppColors.warningText),
      ),
    );
  }
}

class _JobDispatchStatusBox extends StatelessWidget {
  const _JobDispatchStatusBox({
    required this.job,
    required this.onRefreshSpoolerStatus,
  });

  final PrintJob job;
  final VoidCallback onRefreshSpoolerStatus;

  @override
  Widget build(BuildContext context) {
    if (job.status == PrintJobStatus.failed && job.lastError != null) {
      return _WarningNotice(text: job.lastError!);
    }
    if (job.status == PrintJobStatus.spoolerAccepted) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        decoration: BoxDecoration(
          color: AppColors.successBg,
          borderRadius: AppSpacing.borderRadiusXs,
          border: Border.all(color: AppColors.successBorder),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Spooler Accepted • Job #${job.spoolerJobId ?? '—'}',
                    style: AppTypography.label.copyWith(
                      color: AppColors.successText,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Text(
                    job.spoolerLifecycle?.label ??
                        'Accepted by Windows spooler (physical output unconfirmed)',
                    style: AppTypography.caption.copyWith(
                      color: AppColors.successText,
                    ),
                  ),
                ],
              ),
            ),
            IconButton(
              tooltip: 'Check Windows spooler status',
              onPressed: onRefreshSpoolerStatus,
              icon: const Icon(
                Icons.refresh,
                size: 15,
                color: AppColors.successText,
              ),
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 26, minHeight: 26),
            ),
          ],
        ),
      );
    }
    return Text(
      'Direct GDI spooling applies your settings without opening the Windows dialog.',
      style: AppTypography.caption,
    );
  }
}
