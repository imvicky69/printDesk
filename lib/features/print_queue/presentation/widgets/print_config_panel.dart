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

enum _ConfigTab { setup, customize }

/// Right-hand configuration & document editing panel for the selected print job.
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
    this.onFinishPressed,
    this.expandBody = true,
  });

  final PrintJob? job;
  final List<PrinterDevice> printers;
  final PrinterDevice? selectedPrinter;
  final ValueChanged<PrintJobConfig> onConfigChanged;
  final VoidCallback onPrintPressed;
  final VoidCallback onRefreshSpoolerStatus;
  final VoidCallback onOpenSettings;
  final VoidCallback? onFinishPressed;
  final bool expandBody;

  @override
  State<PrintConfigPanel> createState() => _PrintConfigPanelState();
}

class _PrintConfigPanelState extends State<PrintConfigPanel> {
  late final TextEditingController _pageRangeController;
  String? _boundJobId;
  _ConfigTab _activeTab = _ConfigTab.setup;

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
        subtitle: 'Printer, paper, layout, and edits',
        expandBody: widget.expandBody,
        child: const EmptyStateView(
          compact: true,
          icon: Icons.tune_outlined,
          title: 'No job selected',
          description:
              'Select a queued file to configure printer, copies, page framing, and scan enhancement.',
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

    final setupFields = Column(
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
                    maxCopies: 999,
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
      ],
    );

    final customizeFields = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _FieldLabel(
          'PAGE ROTATION',
          trailing: Text(
            '${config.rotationQuarterTurns * 90}°',
            style: AppTypography.mono,
          ),
        ),
        const SizedBox(height: 4),
        _RotationRow(
          selectedTurns: config.rotationQuarterTurns,
          enabled: !isSending,
          onChanged: (turns) => widget.onConfigChanged(
            config.copyWith(rotationQuarterTurns: turns),
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        const _FieldLabel('PAPER MARGINS'),
        const SizedBox(height: 4),
        _MarginPresetRow(
          selectedMm: config.marginMm,
          enabled: !isSending,
          onChanged: (mm) =>
              widget.onConfigChanged(config.copyWith(marginMm: mm)),
        ),
        const SizedBox(height: AppSpacing.sm),
        _FieldLabel(
          'CONTENT SCALE',
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '${config.customScalePercent}%',
                style: AppTypography.mono,
              ),
              if (config.customScalePercent != 100) ...[
                const SizedBox(width: 6),
                InkWell(
                  onTap: isSending
                      ? null
                      : () => widget.onConfigChanged(
                            config.copyWith(customScalePercent: 100),
                          ),
                  child: Text(
                    'Reset',
                    style: AppTypography.caption.copyWith(
                      color: AppColors.accent,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
        SliderTheme(
          data: SliderTheme.of(context).copyWith(
            trackHeight: 2.5,
            thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
          ),
          child: Slider(
            value: config.customScalePercent.toDouble(),
            min: 50,
            max: 160,
            divisions: 22,
            onChanged: isSending
                ? null
                : (v) => widget.onConfigChanged(
                      config.copyWith(customScalePercent: v.round()),
                    ),
          ),
        ),
        const SizedBox(height: 4),
        _FieldLabel(
          'POSITION OFFSET (MM)',
          trailing: (config.offsetXMm.abs() > 0.1 ||
                  config.offsetYMm.abs() > 0.1)
              ? InkWell(
                  onTap: isSending
                      ? null
                      : () => widget.onConfigChanged(
                            config.copyWith(offsetXMm: 0.0, offsetYMm: 0.0),
                          ),
                  child: Text(
                    'Center',
                    style:
                        AppTypography.caption.copyWith(color: AppColors.accent),
                  ),
                )
              : null,
        ),
        Row(
          children: [
            SizedBox(
              width: 34,
              child: Text(
                'X ${config.offsetXMm.round()}',
                style: AppTypography.mono.copyWith(fontSize: 10.5),
              ),
            ),
            Expanded(
              child: SliderTheme(
                data: SliderTheme.of(context).copyWith(
                  trackHeight: 2.5,
                  thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 5.5),
                ),
                child: Slider(
                  value: config.offsetXMm,
                  min: -20,
                  max: 20,
                  divisions: 40,
                  onChanged: isSending
                      ? null
                      : (v) => widget.onConfigChanged(
                            config.copyWith(offsetXMm: v),
                          ),
                ),
              ),
            ),
          ],
        ),
        Row(
          children: [
            SizedBox(
              width: 34,
              child: Text(
                'Y ${config.offsetYMm.round()}',
                style: AppTypography.mono.copyWith(fontSize: 10.5),
              ),
            ),
            Expanded(
              child: SliderTheme(
                data: SliderTheme.of(context).copyWith(
                  trackHeight: 2.5,
                  thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 5.5),
                ),
                child: Slider(
                  value: config.offsetYMm,
                  min: -20,
                  max: 20,
                  divisions: 40,
                  onChanged: isSending
                      ? null
                      : (v) => widget.onConfigChanged(
                            config.copyWith(offsetYMm: v),
                          ),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        _FieldLabel(
          'SCAN / TONE ENHANCE',
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              InkWell(
                onTap: isSending
                    ? null
                    : () => widget.onConfigChanged(
                          config.copyWith(brightness: 8, contrast: 24),
                        ),
                child: Text(
                  'Crisp Scan',
                  style: AppTypography.caption.copyWith(color: AppColors.accent),
                ),
              ),
              if (config.brightness != 0 || config.contrast != 0) ...[
                const SizedBox(width: 8),
                InkWell(
                  onTap: isSending
                      ? null
                      : () => widget.onConfigChanged(
                            config.copyWith(brightness: 0, contrast: 0),
                          ),
                  child: Text(
                    'Reset',
                    style: AppTypography.caption,
                  ),
                ),
              ],
            ],
          ),
        ),
        Row(
          children: [
            SizedBox(
              width: 56,
              child: Text(
                'Bright ${config.brightness >= 0 ? '+${config.brightness}' : '${config.brightness}'}',
                style: AppTypography.caption,
              ),
            ),
            Expanded(
              child: SliderTheme(
                data: SliderTheme.of(context).copyWith(
                  trackHeight: 2.5,
                  thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 5.5),
                ),
                child: Slider(
                  value: config.brightness.toDouble(),
                  min: -30,
                  max: 30,
                  divisions: 24,
                  onChanged: isSending
                      ? null
                      : (v) => widget.onConfigChanged(
                            config.copyWith(brightness: v.round()),
                          ),
                ),
              ),
            ),
          ],
        ),
        Row(
          children: [
            SizedBox(
              width: 56,
              child: Text(
                'Contrast ${config.contrast >= 0 ? '+${config.contrast}' : '${config.contrast}'}',
                style: AppTypography.caption,
              ),
            ),
            Expanded(
              child: SliderTheme(
                data: SliderTheme.of(context).copyWith(
                  trackHeight: 2.5,
                  thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 5.5),
                ),
                child: Slider(
                  value: config.contrast.toDouble(),
                  min: -30,
                  max: 30,
                  divisions: 24,
                  onChanged: isSending
                      ? null
                      : (v) => widget.onConfigChanged(
                            config.copyWith(contrast: v.round()),
                          ),
                ),
              ),
            ),
          ],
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
        if (job.status == PrintJobStatus.spoolerAccepted &&
            widget.onFinishPressed != null)
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: canDispatch ? widget.onPrintPressed : null,
                  icon: const Icon(Icons.print_outlined, size: 15),
                  label: const Text('Print Again'),
                ),
              ),
              const SizedBox(width: AppSpacing.xs),
              Expanded(
                child: FilledButton.icon(
                  onPressed: widget.onFinishPressed,
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFF15803D),
                    foregroundColor: Colors.white,
                  ),
                  icon: const Icon(Icons.check_circle_outline, size: 16),
                  label: const Text('Finish Job'),
                ),
              ),
            ],
          )
        else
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

    final activeFields =
        _activeTab == _ConfigTab.setup ? setupFields : customizeFields;

    return SectionPanel(
      title: 'Print Configuration',
      subtitle: job.displayFileName,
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
                _SegmentedPair<_ConfigTab>(
                  leftValue: _ConfigTab.setup,
                  leftLabel: 'Setup',
                  rightValue: _ConfigTab.customize,
                  rightLabel: config.hasLayoutEdits ? 'Customize •' : 'Customize',
                  selected: _activeTab,
                  enabled: true,
                  onChanged: (tab) => setState(() => _activeTab = tab),
                ),
                const SizedBox(height: AppSpacing.sm),
                Expanded(child: SingleChildScrollView(child: activeFields)),
                const SizedBox(height: AppSpacing.xs),
                actionFooter,
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _SegmentedPair<_ConfigTab>(
                  leftValue: _ConfigTab.setup,
                  leftLabel: 'Setup',
                  rightValue: _ConfigTab.customize,
                  rightLabel: config.hasLayoutEdits ? 'Customize •' : 'Customize',
                  selected: _activeTab,
                  enabled: true,
                  onChanged: (tab) => setState(() => _activeTab = tab),
                ),
                const SizedBox(height: AppSpacing.sm),
                activeFields,
                const SizedBox(height: AppSpacing.sm),
                actionFooter,
              ],
            ),
    );
  }
}

class _RotationRow extends StatelessWidget {
  const _RotationRow({
    required this.selectedTurns,
    required this.enabled,
    required this.onChanged,
  });

  final int selectedTurns;
  final bool enabled;
  final ValueChanged<int> onChanged;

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
          for (var turns = 0; turns < 4; turns++) ...[
            if (turns > 0) const SizedBox(width: 2),
            Expanded(
              child: _SegmentButton(
                label: '${turns * 90}°',
                selected: selectedTurns == turns,
                enabled: enabled,
                onTap: () => onChanged(turns),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _MarginPresetRow extends StatelessWidget {
  const _MarginPresetRow({
    required this.selectedMm,
    required this.enabled,
    required this.onChanged,
  });

  final double selectedMm;
  final bool enabled;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    const presets = <(String, double)>[
      ('Edge 0mm', 0.0),
      ('Narrow 4mm', 4.0),
      ('Wide 10mm', 10.0),
    ];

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
          for (var i = 0; i < presets.length; i++) ...[
            if (i > 0) const SizedBox(width: 2),
            Expanded(
              child: _SegmentButton(
                label: presets[i].$1,
                selected: (selectedMm - presets[i].$2).abs() < 0.6,
                enabled: enabled,
                onTap: () => onChanged(presets[i].$2),
              ),
            ),
          ],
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
