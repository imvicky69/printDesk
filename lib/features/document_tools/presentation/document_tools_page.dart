import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/utils/responsive_layout.dart';
import '../../../core/widgets/empty_state_view.dart';
import '../../../core/widgets/section_panel.dart';
import '../../../core/widgets/status_badge.dart';
import '../../../core/widgets/workspace_header.dart';

class _DocumentToolSpec {
  const _DocumentToolSpec({
    required this.id,
    required this.title,
    required this.summary,
    required this.icon,
    required this.acceptedFormats,
  });

  final String id;
  final String title;
  final String summary;
  final IconData icon;
  final String acceptedFormats;
}

const _documentTools = [
  _DocumentToolSpec(
    id: 'merge',
    title: 'Merge PDFs',
    summary: 'Combine multiple customer PDF files in print order.',
    icon: Icons.call_merge_outlined,
    acceptedFormats: 'PDF',
  ),
  _DocumentToolSpec(
    id: 'split',
    title: 'Split / Extract Pages',
    summary: 'Extract selected page ranges before printing.',
    icon: Icons.content_cut_outlined,
    acceptedFormats: 'PDF',
  ),
  _DocumentToolSpec(
    id: 'compress',
    title: 'Compress PDF',
    summary: 'Reduce oversized scans for faster spooling or email.',
    icon: Icons.compress_outlined,
    acceptedFormats: 'PDF',
  ),
  _DocumentToolSpec(
    id: 'img_to_pdf',
    title: 'Images to PDF',
    summary: 'Convert phone photos or ID scans into one A4 PDF.',
    icon: Icons.picture_as_pdf_outlined,
    acceptedFormats: 'JPG, PNG',
  ),
  _DocumentToolSpec(
    id: 'rotate',
    title: 'Rotate & Reorder',
    summary: 'Fix upside-down scans and rearrange page sequence.',
    icon: Icons.rotate_right_outlined,
    acceptedFormats: 'PDF',
  ),
];

/// Workspace for everyday shop PDF & document preparation utilities.
class DocumentToolsPage extends StatefulWidget {
  const DocumentToolsPage({super.key});

  @override
  State<DocumentToolsPage> createState() => _DocumentToolsPageState();
}

class _DocumentToolsPageState extends State<DocumentToolsPage> {
  String _selectedToolId = _documentTools.first.id;

  _DocumentToolSpec get _selectedTool => _documentTools.firstWhere(
    (tool) => tool.id == _selectedToolId,
    orElse: () => _documentTools.first,
  );

  void _showToolNotice() {
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(_selectedTool.title, style: AppTypography.sectionTitle),
        content: Text(
          'Local file processing for "${_selectedTool.title}" (${_selectedTool.acceptedFormats}) will be integrated in the Document Engine milestone.',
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

        return SingleChildScrollView(
          padding: padding,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              WorkspaceHeader(
                title: 'Document Tools',
                subtitle:
                    'Prepare customer PDFs and scans before sending to the Print Queue.',
                badge: const StatusBadge(
                  label: '5 Utilities',
                  tone: StatusBadgeTone.neutral,
                ),
                actions: [
                  FilledButton.icon(
                    onPressed: _showToolNotice,
                    icon: const Icon(Icons.folder_open_outlined, size: 16),
                    label: const Text('Select Files'),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.md),
              Wrap(
                spacing: AppSpacing.sm,
                runSpacing: AppSpacing.sm,
                children: [
                  for (final tool in _documentTools)
                    _ToolCard(
                      tool: tool,
                      selected: tool.id == _selectedToolId,
                      onTap: () => setState(() => _selectedToolId = tool.id),
                    ),
                ],
              ),
              const SizedBox(height: AppSpacing.md),
              SectionPanel(
                title: _selectedTool.title,
                subtitle: _selectedTool.summary,
                trailing: StatusBadge(
                  label: _selectedTool.acceptedFormats,
                  tone: StatusBadgeTone.accent,
                ),
                child: EmptyStateView(
                  icon: _selectedTool.icon,
                  title: 'No files staged for ${_selectedTool.title}',
                  description:
                      'Select or drop ${_selectedTool.acceptedFormats} files here to process them locally and send the output directly to Print Queue.',
                  primaryAction: OutlinedButton.icon(
                    onPressed: _showToolNotice,
                    icon: const Icon(Icons.add, size: 16),
                    label: const Text('Browse Workstation'),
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

class _ToolCard extends StatelessWidget {
  const _ToolCard({
    required this.tool,
    required this.selected,
    required this.onTap,
  });

  final _DocumentToolSpec tool;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 224,
      child: Material(
        color: selected ? AppColors.accentTint : AppColors.surface,
        borderRadius: AppSpacing.borderRadiusSm,
        child: InkWell(
          onTap: onTap,
          borderRadius: AppSpacing.borderRadiusSm,
          child: Container(
            padding: const EdgeInsets.all(AppSpacing.sm),
            decoration: BoxDecoration(
              borderRadius: AppSpacing.borderRadiusSm,
              border: Border.all(
                color: selected ? AppColors.accentBorder : AppColors.border,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      tool.icon,
                      size: 17,
                      color: selected
                          ? AppColors.accent
                          : AppColors.textSecondary,
                    ),
                    const Spacer(),
                    Text(tool.acceptedFormats, style: AppTypography.mono),
                  ],
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  tool.title,
                  style: AppTypography.cardTitle.copyWith(
                    color: selected ? AppColors.accent : AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  tool.summary,
                  style: AppTypography.caption,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
