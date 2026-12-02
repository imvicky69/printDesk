import 'package:flutter/material.dart';
import 'package:printdesk/core/theme/app_colors.dart';
import 'package:printdesk/core/theme/app_spacing.dart';
import 'package:printdesk/core/theme/app_typography.dart';
import 'package:printdesk/core/widgets/section_panel.dart';
import 'package:printdesk/core/widgets/status_badge.dart';
import 'package:printdesk/features/photo_studio/domain/passport_presets.dart';
import 'package:printdesk/features/photo_studio/presentation/photo_studio_controller.dart';

/// Clean right column focused on Photo Size, Sheet Size, Copies, and Export/Print.
/// Secondary layout options (spacing, margins, cut guides, alignment) live in
/// Studio Settings so the daily workspace stays uncluttered.
class SheetConfigSidebar extends StatefulWidget {
  const SheetConfigSidebar({
    required this.controller,
    required this.exportFormat,
    required this.onExportFormatChanged,
    required this.onExportPressed,
    required this.onSendToQueuePressed,
    required this.onPrintNowPressed,
    required this.onOpenStudioSettings,
    super.key,
    this.expandBody = true,
  });

  final PhotoStudioController controller;
  final PhotoExportFormat exportFormat;
  final ValueChanged<PhotoExportFormat> onExportFormatChanged;
  final VoidCallback onExportPressed;
  final VoidCallback onSendToQueuePressed;
  final VoidCallback onPrintNowPressed;
  final VoidCallback onOpenStudioSettings;
  final bool expandBody;

  @override
  State<SheetConfigSidebar> createState() => _SheetConfigSidebarState();
}

class _SheetConfigSidebarState extends State<SheetConfigSidebar> {
  late final TextEditingController _customWController;
  late final TextEditingController _customHController;

  @override
  void initState() {
    super.initState();
    _customWController = TextEditingController(
      text: widget.controller.customPhotoWmm.toStringAsFixed(0),
    );
    _customHController = TextEditingController(
      text: widget.controller.customPhotoHmm.toStringAsFixed(0),
    );
  }

  @override
  void dispose() {
    _customWController.dispose();
    _customHController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    final sheet = c.activeSheetPreset;
    final plan = c.currentSheetPlan;
    final canOutput = c.hasPortrait && !c.isBusyOutput && plan.totalPhotos > 0;

    final fields = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text('PHOTO SIZE (MM)', style: AppTypography.tableHeader),
        const SizedBox(height: 6),
        DropdownButtonFormField<String>(
          initialValue: c.photoPresetId,
          isExpanded: true,
          isDense: true,
          decoration: const InputDecoration(
            contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 7),
          ),
          style: AppTypography.body,
          items: [
            for (final preset in PassportSizePreset.defaults)
              DropdownMenuItem<String>(
                value: preset.id,
                child: Text(
                  '${preset.name} • ${preset.region}',
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            const DropdownMenuItem<String>(
              value: 'custom',
              child: Text('Custom Size (mm)'),
            ),
          ],
          onChanged: (value) {
            if (value != null) {
              c.setPhotoPreset(value);
            }
          },
        ),
        if (c.photoPresetId == 'custom') ...[
          const SizedBox(height: AppSpacing.xs),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _customWController,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  style: AppTypography.body,
                  decoration: const InputDecoration(labelText: 'Width (mm)'),
                  onChanged: (v) {
                    final parsed = double.tryParse(v);
                    if (parsed != null) c.setCustomPhotoSize(widthMm: parsed);
                  },
                ),
              ),
              const SizedBox(width: AppSpacing.xs),
              Expanded(
                child: TextField(
                  controller: _customHController,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  style: AppTypography.body,
                  decoration: const InputDecoration(labelText: 'Height (mm)'),
                  onChanged: (v) {
                    final parsed = double.tryParse(v);
                    if (parsed != null) c.setCustomPhotoSize(heightMm: parsed);
                  },
                ),
              ),
            ],
          ),
        ],

        const SizedBox(height: AppSpacing.sm),
        const Divider(height: 1, thickness: 1, color: AppColors.divider),
        const SizedBox(height: AppSpacing.sm),

        const Row(
          children: [
            Expanded(
              child: Text('PRINT SHEET', style: AppTypography.tableHeader),
            ),
            StatusBadge(
              label: '300 DPI',
              tone: StatusBadgeTone.accent,
            ),
          ],
        ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final item in SheetSizePreset.defaults)
              ChoiceChip(
                label: Text(item.name),
                selected: c.sheetPresetId == item.id,
                onSelected: (_) => c.setSheetPreset(item.id),
                visualDensity: VisualDensity.compact,
                shape: const RoundedRectangleBorder(
                  borderRadius: AppSpacing.borderRadiusXs,
                ),
              ),
          ],
        ),

        if (!sheet.isSingle) ...[
          const SizedBox(height: AppSpacing.sm),
          Row(
            children: [
              const Expanded(
                child: Text('COPIES', style: AppTypography.tableHeader),
              ),
              if (plan.maxPerSheet > 0)
                InkWell(
                  onTap: c.fillOneSheet,
                  child: Text(
                    'Fill Sheet (${plan.maxPerSheet})',
                    style: AppTypography.caption.copyWith(
                      color: AppColors.accent,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 4),
          _SmallStepper(
            valueText: '${c.requestedCount}',
            canDecrement: c.requestedCount > 1,
            canIncrement: c.requestedCount < 99,
            onDecrement: () => c.setRequestedCount(c.requestedCount - 1),
            onIncrement: () => c.setRequestedCount(c.requestedCount + 1),
          ),
          const SizedBox(height: AppSpacing.xs + 2),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
            decoration: BoxDecoration(
              color: AppColors.surfaceSubtle,
              borderRadius: AppSpacing.borderRadiusSm,
              border: Border.all(color: AppColors.border),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    '${c.cutGuides.label} • ${c.spacingMm.toStringAsFixed(1)} mm gap',
                    style: AppTypography.caption,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const SizedBox(width: 6),
                InkWell(
                  onTap: widget.onOpenStudioSettings,
                  child: Text(
                    'Options…',
                    style: AppTypography.caption.copyWith(
                      color: AppColors.accent,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );

    final outputFooter = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Divider(height: 1, thickness: 1, color: AppColors.divider),
        const SizedBox(height: AppSpacing.xs + 2),
        Row(
          children: [
            SizedBox(
              width: 96,
              child: DropdownButtonFormField<PhotoExportFormat>(
                initialValue: widget.exportFormat,
                isExpanded: true,
                isDense: true,
                decoration: const InputDecoration(
                  contentPadding: EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 7,
                  ),
                ),
                style: AppTypography.body,
                items: [
                  for (final fmt in PhotoExportFormat.values)
                    DropdownMenuItem(
                      value: fmt,
                      child: Text(fmt.label, overflow: TextOverflow.ellipsis),
                    ),
                ],
                onChanged: (v) {
                  if (v != null) widget.onExportFormatChanged(v);
                },
              ),
            ),
            const SizedBox(width: AppSpacing.xs),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: canOutput ? widget.onExportPressed : null,
                icon: const Icon(Icons.download_outlined, size: 15),
                label: Text('Export ${widget.exportFormat.label}'),
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.xs),
        Row(
          children: [
            Expanded(
              child: OutlinedButton(
                onPressed: canOutput ? widget.onSendToQueuePressed : null,
                child: const Text('Queue'),
              ),
            ),
            const SizedBox(width: AppSpacing.xs),
            Expanded(
              flex: 2,
              child: FilledButton.icon(
                onPressed: canOutput ? widget.onPrintNowPressed : null,
                icon: c.isBusyOutput
                    ? const SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.print_outlined, size: 16),
                label: const Text('Print Now'),
              ),
            ),
          ],
        ),
      ],
    );

    return SectionPanel(
      title: 'Sheet & Output',
      subtitle: plan.summaryLabel,
      expandBody: widget.expandBody,
      child: widget.expandBody
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: SingleChildScrollView(child: fields)),
                const SizedBox(height: AppSpacing.xs),
                outputFooter,
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                fields,
                const SizedBox(height: AppSpacing.sm),
                outputFooter,
              ],
            ),
    );
  }
}

class _SmallStepper extends StatelessWidget {
  const _SmallStepper({
    required this.valueText,
    required this.canDecrement,
    required this.canIncrement,
    required this.onDecrement,
    required this.onIncrement,
  });

  final String valueText;
  final bool canDecrement;
  final bool canIncrement;
  final VoidCallback onDecrement;
  final VoidCallback onIncrement;

  @override
  Widget build(BuildContext context) {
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
            onTap: canDecrement ? onDecrement : null,
            child: SizedBox(
              width: 30,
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
              valueText,
              textAlign: TextAlign.center,
              style: AppTypography.mono.copyWith(color: AppColors.textPrimary),
            ),
          ),
          InkWell(
            onTap: canIncrement ? onIncrement : null,
            child: SizedBox(
              width: 30,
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
