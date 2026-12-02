import 'package:flutter/material.dart';
import 'package:printdesk/core/theme/app_colors.dart';
import 'package:printdesk/core/theme/app_spacing.dart';
import 'package:printdesk/core/theme/app_typography.dart';
import 'package:printdesk/core/widgets/status_badge.dart';
import 'package:printdesk/features/photo_studio/domain/passport_presets.dart';
import 'package:printdesk/features/photo_studio/presentation/photo_studio_controller.dart';

/// Compact Studio Settings dialog holding secondary sheet/AI options so the
/// main Photo Studio workspace stays clean and uncluttered.
class StudioSettingsDialog extends StatefulWidget {
  const StudioSettingsDialog({
    required this.controller,
    required this.onLocateModel,
    super.key,
  });

  final PhotoStudioController controller;
  final VoidCallback onLocateModel;

  @override
  State<StudioSettingsDialog> createState() => _StudioSettingsDialogState();
}

class _StudioSettingsDialogState extends State<StudioSettingsDialog> {
  late final TextEditingController _customMarginController;

  @override
  void initState() {
    super.initState();
    _customMarginController = TextEditingController(
      text: widget.controller.effectiveMarginMm.toStringAsFixed(1),
    );
  }

  @override
  void dispose() {
    _customMarginController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final c = widget.controller;
        final sheet = c.activeSheetPreset;
        final status = c.engineStatus;

        return Dialog(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 460),
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.md),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        const Expanded(
                          child: Text(
                            'Studio Settings',
                            style: AppTypography.sectionTitle,
                          ),
                        ),
                        IconButton(
                          onPressed: () => Navigator.of(context).pop(),
                          icon: const Icon(Icons.close, size: 18),
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(
                            minWidth: 28,
                            minHeight: 28,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    const Text(
                      'FRAMING & SHEET OPTIONS',
                      style: AppTypography.tableHeader,
                    ),
                    const SizedBox(height: 6),
                    SwitchListTile.adaptive(
                      contentPadding: EdgeInsets.zero,
                      dense: true,
                      title: const Text(
                        'Show passport head & eye guides',
                        style: AppTypography.body,
                      ),
                      value: c.showBiometricGuides,
                      onChanged: c.setShowBiometricGuides,
                    ),
                    SwitchListTile.adaptive(
                      contentPadding: EdgeInsets.zero,
                      dense: true,
                      title: const Text(
                        'Clean hair & edge halo (Defringe)',
                        style: AppTypography.body,
                      ),
                      subtitle: const Text(
                        'Removes backdrop color bleed along hair edges after cutout.',
                        style: AppTypography.caption,
                      ),
                      value: c.adjustments.cleanEdges,
                      onChanged: c.setCleanEdges,
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Photo Spacing',
                                style: AppTypography.label,
                              ),
                              const SizedBox(height: 4),
                              DropdownButtonFormField<double>(
                                initialValue: [0.0, 1.5, 3.0, 5.0]
                                        .contains(c.spacingMm)
                                    ? c.spacingMm
                                    : 1.5,
                                isExpanded: true,
                                isDense: true,
                                decoration: const InputDecoration(
                                  contentPadding: EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 7,
                                  ),
                                ),
                                style: AppTypography.body,
                                items: const [
                                  DropdownMenuItem(
                                    value: 0.0,
                                    child: Text('0 mm (Tight)'),
                                  ),
                                  DropdownMenuItem(
                                    value: 1.5,
                                    child: Text('1.5 mm (Trim)'),
                                  ),
                                  DropdownMenuItem(
                                    value: 3.0,
                                    child: Text('3.0 mm (Wide)'),
                                  ),
                                  DropdownMenuItem(
                                    value: 5.0,
                                    child: Text('5.0 mm'),
                                  ),
                                ],
                                onChanged: (v) {
                                  if (v != null) c.setSpacingMm(v);
                                },
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Cutting Guides',
                                style: AppTypography.label,
                              ),
                              const SizedBox(height: 4),
                              DropdownButtonFormField<CutGuideStyle>(
                                initialValue: c.cutGuides,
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
                                  for (final style in CutGuideStyle.values)
                                    DropdownMenuItem(
                                      value: style,
                                      child: Text(style.label),
                                    ),
                                ],
                                onChanged: (v) {
                                  if (v != null) c.setCutGuides(v);
                                },
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Sheet Margins',
                                style: AppTypography.label,
                              ),
                              const SizedBox(height: 4),
                              DropdownButtonFormField<String>(
                                initialValue: !c.useCustomMargin
                                    ? 'safe'
                                    : c.effectiveMarginMm == 0
                                    ? 'borderless'
                                    : 'custom',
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
                                  DropdownMenuItem(
                                    value: 'safe',
                                    child: Text(
                                      'Safe (${sheet.defaultMarginMm.toStringAsFixed(1)} mm)',
                                    ),
                                  ),
                                  const DropdownMenuItem(
                                    value: 'borderless',
                                    child: Text('Borderless (0 mm)'),
                                  ),
                                  const DropdownMenuItem(
                                    value: 'custom',
                                    child: Text('Custom (mm)'),
                                  ),
                                ],
                                onChanged: (mode) {
                                  if (mode == 'safe') {
                                    c.setMarginMode(custom: false);
                                  } else if (mode == 'borderless') {
                                    c.setMarginMode(custom: true, marginMm: 0);
                                  } else if (mode == 'custom') {
                                    c.setMarginMode(
                                      custom: true,
                                      marginMm:
                                          double.tryParse(
                                            _customMarginController.text,
                                          ) ??
                                          3.0,
                                    );
                                  }
                                },
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Sheet Alignment',
                                style: AppTypography.label,
                              ),
                              const SizedBox(height: 4),
                              DropdownButtonFormField<SheetAlignment>(
                                initialValue: c.alignment,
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
                                  for (final a in SheetAlignment.values)
                                    DropdownMenuItem(
                                      value: a,
                                      child: Text(
                                        a.label,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                ],
                                onChanged: (v) {
                                  if (v != null) c.setAlignment(v);
                                },
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    if (c.useCustomMargin && c.effectiveMarginMm > 0) ...[
                      const SizedBox(height: AppSpacing.xs),
                      TextField(
                        controller: _customMarginController,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        style: AppTypography.body,
                        decoration: const InputDecoration(
                          labelText: 'Custom Margin (mm)',
                        ),
                        onChanged: (v) {
                          final parsed = double.tryParse(v);
                          if (parsed != null) {
                            c.setMarginMode(custom: true, marginMm: parsed);
                          }
                        },
                      ),
                    ],
                    const SizedBox(height: AppSpacing.md),
                    const Divider(
                      height: 1,
                      thickness: 1,
                      color: AppColors.divider,
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    const Text(
                      'OFFLINE AI MODEL (RMBG-1.4)',
                      style: AppTypography.tableHeader,
                    ),
                    const SizedBox(height: 6),
                    Container(
                      padding: const EdgeInsets.all(AppSpacing.xs + 2),
                      decoration: BoxDecoration(
                        color: AppColors.surfaceSubtle,
                        borderRadius: AppSpacing.borderRadiusSm,
                        border: Border.all(color: AppColors.border),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Wrap(
                            spacing: 8,
                            runSpacing: 4,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              StatusBadge(
                                label: status?.availability.label ??
                                    'Checking AI...',
                                tone: (status?.isReady ?? false)
                                    ? StatusBadgeTone.success
                                    : StatusBadgeTone.warning,
                              ),
                              if (status?.modelPath != null)
                                Text(
                                  status!.detail,
                                  style: AppTypography.caption,
                                ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 8,
                            runSpacing: 6,
                            children: [
                              OutlinedButton.icon(
                                onPressed: c.isDownloadingModel
                                    ? null
                                    : widget.onLocateModel,
                                icon: const Icon(
                                  Icons.folder_open_outlined,
                                  size: 15,
                                ),
                                label: const Text('Locate .onnx Model'),
                              ),
                              OutlinedButton.icon(
                                onPressed: c.isDownloadingModel
                                    ? null
                                    : c.downloadOfflineModel,
                                icon: const Icon(
                                  Icons.download_outlined,
                                  size: 15,
                                ),
                                label: Text(
                                  (status?.isReady ?? false)
                                      ? 'Re-download (~42 MB)'
                                      : 'Download Model (~42 MB)',
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: AppSpacing.md),
                    Align(
                      alignment: Alignment.centerRight,
                      child: FilledButton(
                        onPressed: () => Navigator.of(context).pop(),
                        child: const Text('Done'),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
