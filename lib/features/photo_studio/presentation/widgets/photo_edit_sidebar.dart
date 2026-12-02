import 'package:flutter/material.dart';
import 'package:printdesk/core/theme/app_colors.dart';
import 'package:printdesk/core/theme/app_spacing.dart';
import 'package:printdesk/core/theme/app_typography.dart';
import 'package:printdesk/core/widgets/section_panel.dart';
import 'package:printdesk/features/photo_studio/domain/background_removal_engine.dart';
import 'package:printdesk/features/photo_studio/domain/passport_presets.dart';
import 'package:printdesk/features/photo_studio/presentation/photo_studio_controller.dart';

/// Clean, minimal left editing column focused on core daily steps:
/// Portrait -> Background Removal & Color -> Crop & Tone.
class PhotoEditSidebar extends StatelessWidget {
  const PhotoEditSidebar({
    required this.controller,
    required this.onImportPortrait,
    required this.onOpenCropDialog,
    required this.onOpenStudioSettings,
    required this.onPickCustomColor,
    super.key,
    this.expandBody = true,
  });

  final PhotoStudioController controller;
  final VoidCallback onImportPortrait;
  final VoidCallback onOpenCropDialog;
  final VoidCallback onOpenStudioSettings;
  final VoidCallback onPickCustomColor;
  final bool expandBody;

  @override
  Widget build(BuildContext context) {
    final portrait = controller.portrait;
    final engineStatus = controller.engineStatus;
    final adj = controller.adjustments;

    final body = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 1. Portrait file & Background Removal
        const _SectionLabel('PORTRAIT & CUTOUT'),
        const SizedBox(height: 6),
        if (portrait != null) ...[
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
                    portrait.fileName,
                    style: AppTypography.label.copyWith(
                      color: AppColors.textPrimary,
                      fontWeight: FontWeight.w600,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const SizedBox(width: 6),
                InkWell(
                  onTap: controller.isLoadingPortrait ? null : onImportPortrait,
                  child: Text(
                    'Change',
                    style: AppTypography.caption.copyWith(
                      color: AppColors.accent,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
        ] else ...[
          OutlinedButton.icon(
            onPressed: controller.isLoadingPortrait ? null : onImportPortrait,
            icon: const Icon(Icons.add_photo_alternate_outlined, size: 16),
            label: Text(
              controller.isLoadingPortrait ? 'Loading...' : 'Import Portrait',
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
        ],

        _BgActionArea(
          status: engineStatus,
          hasPortrait: portrait != null,
          hasCutout: controller.hasCutout,
          isRemoving: controller.isRemovingBackground,
          isDownloading: controller.isDownloadingModel,
          progress: controller.bgProgress,
          progressText: controller.bgProgressText,
          onRemoveBg: controller.removeBackground,
          onRestoreOriginal: controller.restoreOriginalImage,
          onDownloadModel: controller.downloadOfflineModel,
          onCancelDownload: controller.cancelModelDownload,
          onOpenSettings: onOpenStudioSettings,
        ),

        const SizedBox(height: AppSpacing.sm),
        const Divider(height: 1, thickness: 1, color: AppColors.divider),
        const SizedBox(height: AppSpacing.sm),

        // 2. Clean Backdrop Swatches
        const _SectionLabel('BACKDROP'),
        const SizedBox(height: 6),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            for (final preset in PassportBackgroundPreset.defaults)
              _ColorSwatchButton(
                color: preset.color,
                tooltip: preset.name,
                selected: adj.backgroundColor.toARGB32() ==
                    preset.color.toARGB32(),
                onTap: () => controller.setBackgroundColor(preset.color),
              ),
            Tooltip(
              message: 'Custom color',
              child: InkWell(
                onTap: onPickCustomColor,
                borderRadius: AppSpacing.borderRadiusXs,
                child: Container(
                  width: 26,
                  height: 26,
                  decoration: BoxDecoration(
                    color: AppColors.surfaceSubtle,
                    borderRadius: AppSpacing.borderRadiusXs,
                    border: Border.all(color: AppColors.borderStrong),
                  ),
                  child: const Icon(
                    Icons.colorize_outlined,
                    size: 14,
                    color: AppColors.textSecondary,
                  ),
                ),
              ),
            ),
          ],
        ),

        const SizedBox(height: AppSpacing.sm),
        const Divider(height: 1, thickness: 1, color: AppColors.divider),
        const SizedBox(height: AppSpacing.sm),

        // 3. Crop & Tone
        _SectionLabel(
          'CROP & TONE',
          trailing: InkWell(
            onTap: portrait == null ? null : controller.resetAdjustments,
            child: Text(
              'Reset',
              style: AppTypography.caption.copyWith(
                color: portrait == null
                    ? AppColors.textDisabled
                    : AppColors.textSecondary,
              ),
            ),
          ),
        ),
        const SizedBox(height: 6),
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: portrait == null ? null : onOpenCropDialog,
                icon: const Icon(Icons.crop_outlined, size: 15),
                label: const Text('Crop & Position'),
              ),
            ),
            const SizedBox(width: 6),
            Tooltip(
              message: 'Auto-frame head & shoulders',
              child: OutlinedButton(
                onPressed: portrait == null ? null : controller.autoFramePortrait,
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                ),
                child: const Text('Auto'),
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.xs),
        _SliderRow(
          label: 'Zoom',
          valueLabel: '${adj.zoom.toStringAsFixed(2)}×',
          value: adj.zoom,
          min: 0.55,
          max: 2.6,
          onChanged: portrait == null ? null : controller.setZoom,
        ),
        _SliderRow(
          label: 'Brightness',
          valueLabel: '${adj.brightness >= 0 ? '+' : ''}${adj.brightness}',
          value: adj.brightness.toDouble(),
          min: -40,
          max: 40,
          onChanged: portrait == null
              ? null
              : (v) => controller.setBrightness(v.round()),
        ),
        _SliderRow(
          label: 'Contrast',
          valueLabel: '${adj.contrast >= 0 ? '+' : ''}${adj.contrast}',
          value: adj.contrast.toDouble(),
          min: -40,
          max: 40,
          onChanged: portrait == null
              ? null
              : (v) => controller.setContrast(v.round()),
        ),
      ],
    );

    return SectionPanel(
      title: 'Edit',
      expandBody: expandBody,
      trailing: IconButton(
        tooltip: 'Studio Settings',
        onPressed: onOpenStudioSettings,
        icon: const Icon(Icons.tune_outlined, size: 17),
        padding: EdgeInsets.zero,
        constraints: const BoxConstraints(minWidth: 26, minHeight: 26),
      ),
      child: expandBody ? SingleChildScrollView(child: body) : body,
    );
  }
}

class _BgActionArea extends StatelessWidget {
  const _BgActionArea({
    required this.status,
    required this.hasPortrait,
    required this.hasCutout,
    required this.isRemoving,
    required this.isDownloading,
    required this.progress,
    required this.progressText,
    required this.onRemoveBg,
    required this.onRestoreOriginal,
    required this.onDownloadModel,
    required this.onCancelDownload,
    required this.onOpenSettings,
  });

  final BackgroundRemovalStatus? status;
  final bool hasPortrait;
  final bool hasCutout;
  final bool isRemoving;
  final bool isDownloading;
  final double progress;
  final String? progressText;
  final VoidCallback onRemoveBg;
  final VoidCallback onRestoreOriginal;
  final VoidCallback onDownloadModel;
  final VoidCallback onCancelDownload;
  final VoidCallback onOpenSettings;

  @override
  Widget build(BuildContext context) {
    final isReady = status?.isReady ?? false;
    final isMissing =
        status?.availability == BackgroundRemovalAvailability.modelMissing;

    if (isDownloading) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LinearProgressIndicator(
            value: progress.clamp(0.02, 1.0),
            minHeight: 5,
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              Expanded(
                child: Text(
                  progressText ?? 'Downloading AI model…',
                  style: AppTypography.caption,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              InkWell(
                onTap: onCancelDownload,
                child: Text(
                  'Cancel',
                  style: AppTypography.caption.copyWith(
                    color: AppColors.accent,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ],
      );
    }

    if (isRemoving) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LinearProgressIndicator(
            value: progress.clamp(0.05, 1.0),
            minHeight: 5,
          ),
          const SizedBox(height: 4),
          Text(
            progressText ?? 'Removing background…',
            style: AppTypography.caption,
          ),
        ],
      );
    }

    if (isReady) {
      return Row(
        children: [
          Expanded(
            child: FilledButton.icon(
              onPressed: hasPortrait ? onRemoveBg : null,
              icon: const Icon(Icons.auto_fix_high_outlined, size: 15),
              label: Text(hasCutout ? 'Re-cut BG' : 'Remove BG'),
            ),
          ),
          if (hasCutout) ...[
            const SizedBox(width: 6),
            Tooltip(
              message: 'Restore original photo',
              child: OutlinedButton(
                onPressed: onRestoreOriginal,
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                ),
                child: const Text('Original'),
              ),
            ),
          ],
        ],
      );
    }

    if (isMissing) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          FilledButton.icon(
            onPressed: onDownloadModel,
            icon: const Icon(Icons.download_outlined, size: 15),
            label: const Text('Download Model (~42 MB)'),
          ),
          const SizedBox(height: 4),
          Align(
            alignment: Alignment.centerLeft,
            child: InkWell(
              onTap: onOpenSettings,
              child: Text(
                'Or locate local .onnx in Settings →',
                style: AppTypography.caption.copyWith(color: AppColors.accent),
              ),
            ),
          ),
        ],
      );
    }

    return Text(
      status?.detail ?? 'Checking offline AI engine…',
      style: AppTypography.caption,
    );
  }
}

class _ColorSwatchButton extends StatelessWidget {
  const _ColorSwatchButton({
    required this.color,
    required this.tooltip,
    required this.selected,
    required this.onTap,
  });

  final Color color;
  final String tooltip;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onTap,
        borderRadius: AppSpacing.borderRadiusXs,
        child: Container(
          width: 26,
          height: 26,
          decoration: BoxDecoration(
            color: color,
            borderRadius: AppSpacing.borderRadiusXs,
            border: Border.all(
              color: selected ? AppColors.accent : AppColors.borderStrong,
              width: selected ? 2 : 1,
            ),
          ),
          child: selected
              ? const Icon(Icons.check, size: 13, color: AppColors.accent)
              : null,
        ),
      ),
    );
  }
}

class _SliderRow extends StatelessWidget {
  const _SliderRow({
    required this.label,
    required this.valueLabel,
    required this.value,
    required this.min,
    required this.max,
    required this.onChanged,
  });

  final String label;
  final String valueLabel;
  final double value;
  final double min;
  final double max;
  final ValueChanged<double>? onChanged;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(child: Text(label, style: AppTypography.label)),
            Text(valueLabel, style: AppTypography.mono),
          ],
        ),
        SliderTheme(
          data: SliderTheme.of(context).copyWith(
            trackHeight: 3,
            thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 5.5),
            overlayShape: const RoundSliderOverlayShape(overlayRadius: 11),
          ),
          child: Slider(
            value: value.clamp(min, max),
            min: min,
            max: max,
            onChanged: onChanged,
          ),
        ),
      ],
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.text, {this.trailing});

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
