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

/// Displays an accurate WYSIWYG preview of the selected job on target paper.
class JobPreviewPanel extends StatefulWidget {
  const JobPreviewPanel({
    required this.job,
    super.key,
    this.renderer = const PrintLayoutRenderer(),
    this.expandBody = true,
  });

  final PrintJob? job;
  final PrintLayoutRenderer renderer;
  final bool expandBody;

  @override
  State<JobPreviewPanel> createState() => _JobPreviewPanelState();
}

class _JobPreviewPanelState extends State<JobPreviewPanel> {
  int _selectedPageListIndex = 0;
  Uint8List? _previewPng;
  String? _renderKey;
  String? _renderError;
  bool _isRendering = false;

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
    }
    _scheduleRenderIfNeeded();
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
        subtitle: 'Select a document to verify layout before printing',
        expandBody: widget.expandBody,
        child: const EmptyStateView(
          compact: true,
          icon: Icons.preview_outlined,
          title: 'No document selected',
          description:
              'Add PDF, JPG, or PNG files to inspect exact paper framing, color mode, and page range.',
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
          IconButton(
            tooltip: 'Previous page',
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
            icon: const Icon(Icons.chevron_right, size: 18),
            onPressed: safeIndex < pages.length - 1
                ? () {
                    setState(() => _selectedPageListIndex = safeIndex + 1);
                    _scheduleRenderIfNeeded();
                  }
                : null,
          ),
        ],
      ),
      child: Container(
        color: AppColors.surfaceMuted,
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Center(
          child: _buildPreviewContent(job),
        ),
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

    return AspectRatio(
      aspectRatio: sheetAspect,
      child: Container(
        decoration: BoxDecoration(
          color: AppColors.surface,
          border: Border.all(color: AppColors.borderStrong),
          boxShadow: const [
            BoxShadow(
              color: Color(0x12000000),
              blurRadius: 8,
              offset: Offset(0, 2),
            ),
          ],
        ),
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (_previewPng != null)
              Image.memory(
                _previewPng!,
                fit: BoxFit.contain,
                gaplessPlayback: true,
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
    );
  }
}
