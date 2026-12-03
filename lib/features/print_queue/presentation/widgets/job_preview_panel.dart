import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:printdesk/core/theme/app_colors.dart';
import 'package:printdesk/core/theme/app_spacing.dart';
import 'package:printdesk/core/theme/app_typography.dart';
import 'package:printdesk/core/widgets/empty_state_view.dart';
import 'package:printdesk/core/widgets/section_panel.dart';
import 'package:printdesk/features/print_queue/domain/print_job.dart';
import 'package:printdesk/features/printing/data/page_range_parser.dart';
import 'package:printdesk/features/printing/data/print_layout_renderer.dart';
import 'package:printdesk/features/printing/domain/print_job_config.dart';

/// Displays a stable, customizable WYSIWYG preview of the selected job on
/// target paper with quick rotate, fit/fill/actual, inspect zoom, and edit hooks.
class JobPreviewPanel extends StatefulWidget {
  const JobPreviewPanel({
    required this.job,
    super.key,
    this.renderer = const PrintLayoutRenderer(),
    this.expandBody = true,
    this.onConfigChanged,
    this.onOpenInPhotoStudio,
  });

  final PrintJob? job;
  final PrintLayoutRenderer renderer;
  final bool expandBody;
  final ValueChanged<PrintJobConfig>? onConfigChanged;
  final VoidCallback? onOpenInPhotoStudio;

  @override
  State<JobPreviewPanel> createState() => _JobPreviewPanelState();
}

class _JobPreviewPanelState extends State<JobPreviewPanel> {
  final TransformationController _viewTransform = TransformationController();
  int _selectedPageListIndex = 0;
  Uint8List? _previewPng;
  String? _renderKey;
  String? _renderError;
  bool _isRendering = false;
  double _inspectZoom = 1.0;

  @override
  void initState() {
    super.initState();
    _scheduleRenderIfNeeded();
  }

  @override
  void didUpdateWidget(covariant JobPreviewPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.job?.id != widget.job?.id) {
      _selectedPageListIndex = 0;
      _resetInspectZoom();
    }
    _scheduleRenderIfNeeded();
  }

  @override
  void dispose() {
    _viewTransform.dispose();
    super.dispose();
  }

  void _resetInspectZoom() {
    _inspectZoom = 1.0;
    _viewTransform.value = Matrix4.identity();
  }

  void _stepInspectZoom(double delta) {
    final next = (_inspectZoom + delta).clamp(1.0, 2.5);
    setState(() {
      _inspectZoom = next;
      if (next <= 1.01) {
        _viewTransform.value = Matrix4.identity();
      } else {
        _viewTransform.value = Matrix4.diagonal3Values(next, next, 1.0);
      }
    });
  }

  List<int> _resolveSelectedPages(PrintJob job) {
    final parsed = PageRangeParser.parse(
      input: job.config.pageRangeText,
      totalPages: job.pageCount,
    );
    if (parsed.isValid && parsed.zeroBasedPages.isNotEmpty) {
      return parsed.zeroBasedPages;
    }
    return List<int>.generate(job.pageCount, (i) => i, growable: false);
  }

  void _scheduleRenderIfNeeded() {
    final job = widget.job;
    if (job == null) {
      if (_previewPng != null || _renderKey != null || _renderError != null) {
        setState(() {
          _previewPng = null;
          _renderKey = null;
          _renderError = null;
          _isRendering = false;
        });
      }
      return;
    }

    final pages = _resolveSelectedPages(job);
    final safeIdx = _selectedPageListIndex.clamp(0, pages.length - 1);
    final zeroBasedPage = pages[safeIdx];
    final config = job.config;

    final nextKey = [
      job.id,
      zeroBasedPage,
      config.paperSize.paperId,
      config.paperSize.name,
      config.orientation.name,
      config.colorOption.name,
      config.scaleMode.name,
      config.rotationQuarterTurns,
      config.marginMm.toStringAsFixed(1),
      config.customScalePercent,
      config.offsetXMm.toStringAsFixed(1),
      config.offsetYMm.toStringAsFixed(1),
      config.brightness,
      config.contrast,
    ].join('|');

    if (nextKey == _renderKey) {
      return;
    }

    _renderKey = nextKey;
    _renderError = null;
    _isRendering = true;

    _renderAsync(
      key: nextKey,
      job: job,
      zeroBasedPageIndex: zeroBasedPage,
    );
  }

  Future<void> _renderAsync({
    required String key,
    required PrintJob job,
    required int zeroBasedPageIndex,
  }) async {
    if (job.pdfBytes == null && job.imageBytes == null) {
      if (!mounted || _renderKey != key) return;
      setState(() {
        _previewPng = null;
        _isRendering = false;
        _renderError = 'Document payload unavailable for preview.';
      });
      return;
    }

    try {
      final bytes = await widget.renderer.renderPreviewSheetPng(
        pdfBytes: job.pdfBytes,
        imageBytes: job.imageBytes,
        zeroBasedPageIndex: zeroBasedPageIndex,
        config: job.config,
      );
      if (!mounted || _renderKey != key) {
        return;
      }
      setState(() {
        _previewPng = bytes;
        _isRendering = false;
        _renderError = null;
      });
    } catch (error) {
      if (!mounted || _renderKey != key) {
        return;
      }
      setState(() {
        _previewPng = null;
        _isRendering = false;
        _renderError = 'Preview render failed: $error';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final job = widget.job;
    if (job == null) {
      return SectionPanel(
        title: 'Print Preview',
        subtitle: 'Select a document to inspect and edit before printing',
        expandBody: widget.expandBody,
        child: const EmptyStateView(
          compact: true,
          icon: Icons.preview_outlined,
          title: 'No document selected',
          description:
              'Add PDF, JPG, or PNG files to inspect exact paper framing, rotation, tone, and page range.',
        ),
      );
    }

    final pages = _resolveSelectedPages(job);
    final safeIndex = _selectedPageListIndex.clamp(0, pages.length - 1);
    final sourcePageNumber = pages[safeIndex] + 1;
    final config = job.config;

    return SectionPanel(
      title: 'Print Preview',
      subtitle:
          '${config.paperSize.shortCode} • ${config.orientation.label} • ${config.colorOption.label} • ${config.scaleMode.label}',
      expandBody: widget.expandBody,
      padding: EdgeInsets.zero,
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (pages.length > 1) ...[
            IconButton(
              tooltip: 'Previous page',
              visualDensity: VisualDensity.compact,
              icon: const Icon(Icons.chevron_left, size: 18),
              onPressed: safeIndex > 0
                  ? () {
                      setState(() => _selectedPageListIndex = safeIndex - 1);
                      _scheduleRenderIfNeeded();
                    }
                  : null,
            ),
            Text(
              '${safeIndex + 1} / ${pages.length} (p.$sourcePageNumber)',
              style: AppTypography.mono,
            ),
            IconButton(
              tooltip: 'Next page',
              visualDensity: VisualDensity.compact,
              icon: const Icon(Icons.chevron_right, size: 18),
              onPressed: safeIndex < pages.length - 1
                  ? () {
                      setState(() => _selectedPageListIndex = safeIndex + 1);
                      _scheduleRenderIfNeeded();
                    }
                  : null,
            ),
            const SizedBox(width: AppSpacing.xs),
          ] else ...[
            Text('Page 1 / 1', style: AppTypography.mono),
            const SizedBox(width: AppSpacing.xs),
          ],
          // Stable preview inspection zoom — locked at Fit (1.0x) unless clicked.
          _InspectZoomBadge(
            zoom: _inspectZoom,
            onZoomOut: _inspectZoom > 1.01 ? () => _stepInspectZoom(-0.25) : null,
            onReset: _inspectZoom > 1.01
                ? () => setState(_resetInspectZoom)
                : null,
            onZoomIn: _inspectZoom < 2.49 ? () => _stepInspectZoom(0.25) : null,
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: Container(
              color: AppColors.surfaceMuted,
              padding: const EdgeInsets.all(AppSpacing.md),
              child: Center(
                child: _buildPreviewContent(job),
              ),
            ),
          ),
          if (widget.onConfigChanged != null) ...[
            const Divider(height: 1, thickness: 1, color: AppColors.divider),
            _QuickEditToolbar(
              job: job,
              onConfigChanged: widget.onConfigChanged!,
              onOpenInPhotoStudio: widget.onOpenInPhotoStudio,
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildPreviewContent(PrintJob job) {
    if (_renderError != null) {
      return EmptyStateView(
        compact: true,
        icon: Icons.broken_image_outlined,
        title: 'Preview unavailable',
        description: _renderError!,
      );
    }

    final sheetAspect =
        job.config.targetSheetWidthPt / job.config.targetSheetHeightPt;

    // Locked by default (`scaleEnabled: false` & `panEnabled` only when zoomed in)
    // so trackpad or scroll gestures never shift/zoom the sheet unexpectedly.
    final isZoomed = _inspectZoom > 1.01;

    return AspectRatio(
      aspectRatio: sheetAspect,
      child: Container(
        decoration: BoxDecoration(
          color: AppColors.surface,
          border: Border.all(color: AppColors.borderStrong),
          boxShadow: const [
            BoxShadow(
              color: Color(0x14000000),
              blurRadius: 10,
              offset: Offset(0, 3),
            ),
          ],
        ),
        child: ClipRect(
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (_previewPng != null)
                InteractiveViewer(
                  transformationController: _viewTransform,
                  panEnabled: isZoomed,
                  scaleEnabled: false,
                  minScale: 1.0,
                  maxScale: 2.5,
                  child: Image.memory(
                    _previewPng!,
                    fit: BoxFit.contain,
                    gaplessPlayback: true,
                  ),
                )
              else
                const Center(
                  child: SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                ),
              if (_isRendering && _previewPng != null)
                const Positioned(
                  top: 8,
                  right: 8,
                  child: SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _InspectZoomBadge extends StatelessWidget {
  const _InspectZoomBadge({
    required this.zoom,
    required this.onZoomOut,
    required this.onReset,
    required this.onZoomIn,
  });

  final double zoom;
  final VoidCallback? onZoomOut;
  final VoidCallback? onReset;
  final VoidCallback? onZoomIn;

  @override
  Widget build(BuildContext context) {
    final isFit = zoom <= 1.01;
    return Container(
      height: 28,
      decoration: BoxDecoration(
        color: AppColors.surfaceSubtle,
        borderRadius: AppSpacing.borderRadiusXs,
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          InkWell(
            onTap: onZoomOut,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
              child: Icon(
                Icons.remove,
                size: 14,
                color: onZoomOut != null
                    ? AppColors.textPrimary
                    : AppColors.textDisabled,
              ),
            ),
          ),
          InkWell(
            onTap: onReset,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Text(
                isFit ? 'Fit' : '${(zoom * 100).round()}%',
                style: AppTypography.mono.copyWith(fontSize: 11),
              ),
            ),
          ),
          InkWell(
            onTap: onZoomIn,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
              child: Icon(
                Icons.add,
                size: 14,
                color: onZoomIn != null
                    ? AppColors.textPrimary
                    : AppColors.textDisabled,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _QuickEditToolbar extends StatelessWidget {
  const _QuickEditToolbar({
    required this.job,
    required this.onConfigChanged,
    this.onOpenInPhotoStudio,
  });

  final PrintJob job;
  final ValueChanged<PrintJobConfig> onConfigChanged;
  final VoidCallback? onOpenInPhotoStudio;

  @override
  Widget build(BuildContext context) {
    final c = job.config;

    return Container(
      color: AppColors.surface,
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.sm,
        vertical: AppSpacing.xs,
      ),
      child: Wrap(
        spacing: AppSpacing.xs,
        runSpacing: AppSpacing.xs,
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Wrap(
            spacing: 6,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              OutlinedButton.icon(
                onPressed: () => onConfigChanged(
                  c.copyWith(
                    rotationQuarterTurns: (c.rotationQuarterTurns + 3) % 4,
                  ),
                ),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(0, 30),
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                ),
                icon: const Icon(Icons.rotate_left, size: 15),
                label: const Text('Rotate -90°'),
              ),
              OutlinedButton.icon(
                onPressed: () => onConfigChanged(
                  c.copyWith(
                    rotationQuarterTurns: (c.rotationQuarterTurns + 1) % 4,
                  ),
                ),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(0, 30),
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                ),
                icon: const Icon(Icons.rotate_right, size: 15),
                label: const Text('+90°'),
              ),
              _QuickModeStrip(
                selected: c.scaleMode,
                onChanged: (mode) =>
                    onConfigChanged(c.copyWith(scaleMode: mode)),
              ),
              if (c.hasLayoutEdits)
                TextButton.icon(
                  onPressed: () => onConfigChanged(
                    c.copyWith(
                      rotationQuarterTurns: 0,
                      marginMm: 4.0,
                      customScalePercent: 100,
                      offsetXMm: 0.0,
                      offsetYMm: 0.0,
                      brightness: 0,
                      contrast: 0,
                    ),
                  ),
                  style: TextButton.styleFrom(
                    minimumSize: const Size(0, 30),
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                  ),
                  icon: const Icon(Icons.restart_alt, size: 15),
                  label: const Text('Reset Edits'),
                ),
            ],
          ),
          if (job.isImage && onOpenInPhotoStudio != null)
            OutlinedButton.icon(
              onPressed: onOpenInPhotoStudio,
              style: OutlinedButton.styleFrom(
                minimumSize: const Size(0, 30),
                padding: const EdgeInsets.symmetric(horizontal: 10),
                foregroundColor: AppColors.accent,
                side: const BorderSide(color: AppColors.accentBorder),
              ),
              icon: const Icon(Icons.auto_fix_high_outlined, size: 15),
              label: const Text('Open in Photo Studio'),
            ),
        ],
      ),
    );
  }
}

class _QuickModeStrip extends StatelessWidget {
  const _QuickModeStrip({
    required this.selected,
    required this.onChanged,
  });

  final PrintScaleMode selected;
  final ValueChanged<PrintScaleMode> onChanged;

  @override
  Widget build(BuildContext context) {
    Widget item(PrintScaleMode mode, String label) {
      final active = selected == mode;
      return InkWell(
        onTap: () => onChanged(mode),
        child: Container(
          height: 28,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: active ? AppColors.accentTint : Colors.transparent,
            borderRadius: AppSpacing.borderRadiusXs,
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: active ? FontWeight.w600 : FontWeight.w500,
              color: active ? AppColors.accent : AppColors.textSecondary,
            ),
          ),
        ),
      );
    }

    return Container(
      decoration: BoxDecoration(
        color: AppColors.surfaceSubtle,
        borderRadius: AppSpacing.borderRadiusXs,
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          item(PrintScaleMode.fitToPage, 'Fit'),
          item(PrintScaleMode.fillPage, 'Fill'),
          item(PrintScaleMode.actualSize, 'Actual'),
        ],
      ),
    );
  }
}
