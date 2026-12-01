import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/utils/responsive_layout.dart';
import '../../../core/widgets/empty_state_view.dart';
import '../../../core/widgets/info_banner.dart';
import '../../../core/widgets/key_value_row.dart';
import '../../../core/widgets/section_panel.dart';
import '../../../core/widgets/status_badge.dart';
import '../../../core/widgets/workspace_header.dart';

class _PhotoPreset {
  const _PhotoPreset({
    required this.id,
    required this.name,
    required this.dimensions,
    required this.copiesOn4x6,
  });

  final String id;
  final String name;
  final String dimensions;
  final String copiesOn4x6;
}

const _photoPresets = [
  _PhotoPreset(
    id: 'in_passport',
    name: 'Passport Standard',
    dimensions: '35 × 45 mm',
    copiesOn4x6: '8 per 4×6 sheet',
  ),
  _PhotoPreset(
    id: 'us_visa',
    name: 'US / Visa Square',
    dimensions: '2 × 2 in (51 × 51 mm)',
    copiesOn4x6: '6 per 4×6 sheet',
  ),
  _PhotoPreset(
    id: 'stamp',
    name: 'Stamp Size',
    dimensions: '25 × 30 mm',
    copiesOn4x6: '12 per 4×6 sheet',
  ),
  _PhotoPreset(
    id: 'pan_id',
    name: 'ID / Document Photo',
    dimensions: '25 × 35 mm',
    copiesOn4x6: '10 per 4×6 sheet',
  ),
];

/// Workspace for passport photo layout and background cleanup preparation.
class PhotoStudioPage extends StatefulWidget {
  const PhotoStudioPage({super.key});

  @override
  State<PhotoStudioPage> createState() => _PhotoStudioPageState();
}

class _PhotoStudioPageState extends State<PhotoStudioPage> {
  String _selectedPresetId = _photoPresets.first.id;
  String _sheetSize = '4 × 6 in';

  _PhotoPreset get _selectedPreset => _photoPresets.firstWhere(
    (preset) => preset.id == _selectedPresetId,
    orElse: () => _photoPresets.first,
  );

  void _showImportNotice() {
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Photo Studio Pipeline', style: AppTypography.sectionTitle),
        content: const Text(
          'Portrait import, automated face framing, AI background removal, and print-ready sheet rendering will be added in the Photo Studio feature phase.',
          style: AppTypography.bodyMuted,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final padding = ResponsiveLayout.pagePaddingForWidth(
          constraints.maxWidth,
        );
        final useSplitView = constraints.maxWidth >= 960;

        final canvasPanel = SectionPanel(
          title: 'Photo Canvas',
          subtitle: 'Selected preset: ${_selectedPreset.name} (${_selectedPreset.dimensions})',
          expandBody: useSplitView,
          child: EmptyStateView(
            icon: Icons.portrait_outlined,
            title: 'No portrait loaded',
            description:
                'Import a customer photo to frame to ${_selectedPreset.dimensions}, clean up the background, and arrange a $_sheetSize print sheet.',
            hint: 'Supports PNG, JPG, and JPEG in the imaging module',
            primaryAction: FilledButton.icon(
              onPressed: _showImportNotice,
              icon: const Icon(Icons.add_photo_alternate_outlined, size: 16),
              label: const Text('Import Portrait'),
            ),
          ),
        );

        final controlsPanel = SectionPanel(
          title: 'Passport & ID Presets',
          subtitle: 'Select target output template',
          expandBody: useSplitView,
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final preset in _photoPresets) ...[
                  _PresetTile(
                    preset: preset,
                    selected: preset.id == _selectedPresetId,
                    onTap: () => setState(() => _selectedPresetId = preset.id),
                  ),
                  const SizedBox(height: AppSpacing.xs),
                ],
                const SizedBox(height: AppSpacing.xs),
                const Divider(height: 1, thickness: 1, color: AppColors.divider),
                const SizedBox(height: AppSpacing.sm),
                const Text('SHEET CONFIGURATION', style: AppTypography.tableHeader),
                const SizedBox(height: AppSpacing.xs),
                Wrap(
                  spacing: AppSpacing.xs,
                  children: [
                    for (final size in const ['4 × 6 in', 'A4 Sheet'])
                      ChoiceChip(
                        label: Text(size),
                        selected: _sheetSize == size,
                        onSelected: (_) => setState(() => _sheetSize = size),
                        visualDensity: VisualDensity.compact,
                        shape: const RoundedRectangleBorder(
                          borderRadius: AppSpacing.borderRadiusXs,
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: AppSpacing.sm),
                KeyValueRow(
                  label: 'Template Size',
                  value: _selectedPreset.dimensions,
                ),
                KeyValueRow(
                  label: 'Sheet Layout',
                  value: _sheetSize == '4 × 6 in'
                      ? _selectedPreset.copiesOn4x6
                      : 'Auto-fit on A4',
                ),
                const KeyValueRow(
                  label: 'AI Background Removal',
                  value: 'Pending module',
                  valueColor: AppColors.textMuted,
                ),
              ],
            ),
          ),
        );

        return Padding(
          padding: padding,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              WorkspaceHeader(
                title: 'Photo Studio',
                subtitle:
                    'Standard passport sizing, background cleanup, and multi-up print sheets.',
                badge: const StatusBadge(
                  label: 'Presets Ready',
                  tone: StatusBadgeTone.neutral,
                ),
                actions: [
                  FilledButton.icon(
                    onPressed: _showImportNotice,
                    icon: const Icon(Icons.add_photo_alternate_outlined, size: 16),
                    label: const Text('Import Portrait'),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.md),
              const InfoBanner(
                icon: Icons.auto_fix_high_outlined,
                message:
                    'Preset templates are ready. Image cropping, background removal, and print-sheet generation will connect in the Photo Studio milestone.',
              ),
              const SizedBox(height: AppSpacing.sm),
              Expanded(
                child: useSplitView
                    ? Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Expanded(child: canvasPanel),
                          const SizedBox(width: AppSpacing.sm),
                          SizedBox(width: 320, child: controlsPanel),
                        ],
                      )
                    : SingleChildScrollView(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            canvasPanel,
                            const SizedBox(height: AppSpacing.sm),
                            controlsPanel,
                          ],
                        ),
                      ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _PresetTile extends StatelessWidget {
  const _PresetTile({
    required this.preset,
    required this.selected,
    required this.onTap,
  });

  final _PhotoPreset preset;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? AppColors.accentTint : AppColors.surfaceSubtle,
      borderRadius: AppSpacing.borderRadiusSm,
      child: InkWell(
        onTap: onTap,
        borderRadius: AppSpacing.borderRadiusSm,
        child: Container(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.sm,
            vertical: AppSpacing.xs + 2,
          ),
          decoration: BoxDecoration(
            borderRadius: AppSpacing.borderRadiusSm,
            border: Border.all(
              color: selected ? AppColors.accentBorder : AppColors.border,
            ),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      preset.name,
                      style: AppTypography.label.copyWith(
                        color: selected
                            ? AppColors.accent
                            : AppColors.textPrimary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 1),
                    Text(
                      preset.copiesOn4x6,
                      style: AppTypography.caption,
                    ),
                  ],
                ),
              ),
              Text(
                preset.dimensions,
                style: AppTypography.mono.copyWith(
                  color: selected ? AppColors.accent : AppColors.textSecondary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
