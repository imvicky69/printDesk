import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:printdesk/core/theme/app_colors.dart';
import 'package:printdesk/core/theme/app_spacing.dart';
import 'package:printdesk/core/theme/app_typography.dart';
import 'package:printdesk/core/widgets/empty_state_view.dart';
import 'package:printdesk/core/widgets/section_panel.dart';
import 'package:printdesk/features/photo_studio/domain/passport_sheet_plan.dart';
import 'package:printdesk/features/photo_studio/presentation/photo_studio_controller.dart';

/// Center interactive preview supporting drag-to-pan, mouse-wheel zoom,
/// biometric framing guides, and multi-copy print sheet preview.
class PhotoPreviewCanvas extends StatefulWidget {
  const PhotoPreviewCanvas({
    required this.controller,
    required this.onImportPortrait,
    required this.onOpenCropDialog,
    super.key,
    this.expandBody = true,
  });

  final PhotoStudioController controller;
  final VoidCallback onImportPortrait;
  final VoidCallback onOpenCropDialog;
  final bool expandBody;

  @override
  State<PhotoPreviewCanvas> createState() => _PhotoPreviewCanvasState();
}

class _PhotoPreviewCanvasState extends State<PhotoPreviewCanvas> {
  double _panStartXNorm = 0;
  double _panStartYNorm = 0;
  Offset _dragOrigin = Offset.zero;

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    final portrait = c.portrait;
    final (photoWmm, photoHmm) = c.activePhotoDimensionsMm;
    final plan = c.currentSheetPlan;

    return SectionPanel(
      title: 'Studio Preview',
      subtitle: portrait == null
          ? 'Drop or import a portrait to start'
          : '${photoWmm.toStringAsFixed(1)} × ${photoHmm.toStringAsFixed(1)} mm • ${plan.summaryLabel}',
      expandBody: widget.expandBody,
      padding: EdgeInsets.zero,
      trailing: Wrap(
        spacing: 6,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          _ViewModeToggle(
            mode: c.previewMode,
            onChanged: c.setPreviewMode,
          ),
          if (portrait != null && c.previewMode == PhotoPreviewMode.singlePhoto) ...[
            OutlinedButton.icon(
              onPressed: widget.onOpenCropDialog,
              style: OutlinedButton.styleFrom(
                minimumSize: const Size(0, 30),
                padding: const EdgeInsets.symmetric(horizontal: 10),
              ),
              icon: const Icon(Icons.crop_outlined, size: 15),
              label: const Text('Crop'),
            ),
            IconButton(
              tooltip: c.showBiometricGuides
                  ? 'Hide passport head guides'
                  : 'Show passport head guides',
              onPressed: () =>
                  c.setShowBiometricGuides(!c.showBiometricGuides),
              icon: Icon(
                c.showBiometricGuides
                    ? Icons.visibility_outlined
                    : Icons.visibility_off_outlined,
                size: 17,
              ),
            ),
          ],
        ],
      ),
      child: Container(
        color: AppColors.surfaceMuted,
        padding: const EdgeInsets.all(AppSpacing.md),
        child: portrait == null
            ? EmptyStateView(
                icon: Icons.portrait_outlined,
                title: 'No portrait loaded',
                description:
                    'Drag & drop a portrait photo here or click Import Portrait to auto-frame, clean background, and build a 300 DPI print sheet.',
                hint: 'Supports JPG, PNG, WEBP, and BMP offline',
                primaryAction: FilledButton.icon(
                  onPressed: c.isLoadingPortrait ? null : widget.onImportPortrait,
                  icon: const Icon(Icons.add_photo_alternate_outlined, size: 16),
                  label: Text(
                    c.isLoadingPortrait ? 'Loading...' : 'Import Portrait',
                  ),
                ),
              )
            : c.previewMode == PhotoPreviewMode.singlePhoto
            ? _buildSinglePhotoStage(c, photoWmm, photoHmm)
            : _buildSheetStage(c, plan),
      ),
    );
  }

  Widget _buildSinglePhotoStage(
    PhotoStudioController c,
    double photoWmm,
    double photoHmm,
  ) {
    final portrait = c.portrait!;
    final aspect = photoWmm / math.max(1.0, photoHmm);
    final png = c.singlePreviewPng;

    return Center(
      child: LayoutBuilder(
        builder: (context, constraints) {
          return Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Flexible(
                child: Listener(
                  onPointerSignal: (event) {
                    if (event is PointerScrollEvent) {
                      final factor = event.scrollDelta.dy < 0 ? 1.07 : 0.93;
                      c.setZoom(c.adjustments.zoom * factor);
                    }
                  },
                  child: GestureDetector(
                    onPanStart: (details) {
                      _dragOrigin = details.localPosition;
                      _panStartXNorm = c.adjustments.panXNorm;
                      _panStartYNorm = c.adjustments.panYNorm;
                    },
                    onPanUpdate: (details) {
                      final box = context.findRenderObject() as RenderBox?;
                      final boxHeight =
                          math.max(120.0, (box?.size.height ?? 320.0) - 32.0);
                      final effectiveH = c.adjustments.crop.heightNorm /
                          math.max(0.25, c.adjustments.zoom);
                      final scale =
                          boxHeight / (effectiveH * portrait.previewHeight);

                      final delta = details.localPosition - _dragOrigin;
                      final nextPanX = _panStartXNorm +
                          delta.dx / (portrait.previewWidth * scale);
                      final nextPanY = _panStartYNorm +
                          delta.dy / (portrait.previewHeight * scale);
                      c.setPan(nextPanX, nextPanY);
                    },
                    child: AspectRatio(
                      aspectRatio: aspect,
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
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            if (png != null)
                              Image.memory(
                                png,
                                fit: BoxFit.fill,
                                gaplessPlayback: true,
                              )
                            else
                              const Center(
                                child: SizedBox(
                                  width: 22,
                                  height: 22,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                ),
                              ),
                            if (c.showBiometricGuides)
                              const IgnorePointer(
                                child: CustomPaint(
                                  painter: _BiometricGuidePainter(),
                                ),
                              ),
                            if (c.isRenderingPreview)
                              const Positioned(
                                top: 8,
                                right: 8,
                                child: SizedBox(
                                  width: 14,
                                  height: 14,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.xs),
              Text(
                'Drag to position • Scroll to zoom (${c.adjustments.zoom.toStringAsFixed(2)}×)',
                style: AppTypography.caption,
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildSheetStage(PhotoStudioController c, SheetPlan plan) {
    final sheetPng = c.sheetPreviewPng;
    final sheetAspect = plan.sheetWmm / math.max(1.0, plan.sheetHmm);
    final pageCount = math.max(1, plan.pages.length);
    final safeIdx = c.activeSheetPageIndex.clamp(0, pageCount - 1);

    return Column(
      children: [
        if (pageCount > 1)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.xs),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                IconButton(
                  onPressed: safeIdx > 0
                      ? () => c.setActiveSheetPageIndex(safeIdx - 1)
                      : null,
                  icon: const Icon(Icons.chevron_left, size: 18),
                ),
                Text(
                  'Sheet ${safeIdx + 1} of $pageCount',
                  style: AppTypography.mono,
                ),
                IconButton(
                  onPressed: safeIdx < pageCount - 1
                      ? () => c.setActiveSheetPageIndex(safeIdx + 1)
                      : null,
                  icon: const Icon(Icons.chevron_right, size: 18),
                ),
              ],
            ),
          ),
        Expanded(
          child: Center(
            child: plan.totalPhotos == 0
                ? const EmptyStateView(
                    compact: true,
                    icon: Icons.aspect_ratio_outlined,
                    title: 'Photo exceeds sheet size',
                    description:
                        'Choose a larger sheet (e.g. 5×7 or A4) or reduce photo dimensions/margins.',
                  )
                : AspectRatio(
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
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          if (sheetPng != null)
                            Image.memory(
                              sheetPng,
                              fit: BoxFit.contain,
                              gaplessPlayback: true,
                            )
                          else
                            const Center(
                              child: SizedBox(
                                width: 22,
                                height: 22,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
          ),
        ),
        if (plan.reusablePct >= 15) ...[
          const SizedBox(height: AppSpacing.xs),
          Text(
            'Blue shaded area shows ~${plan.reusablePct}% clean reusable paper offcut.',
            style: AppTypography.caption,
          ),
        ],
      ],
    );
  }
}

class _ViewModeToggle extends StatelessWidget {
  const _ViewModeToggle({
    required this.mode,
    required this.onChanged,
  });

  final PhotoPreviewMode mode;
  final ValueChanged<PhotoPreviewMode> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 30,
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(
        color: AppColors.surfaceMuted,
        borderRadius: AppSpacing.borderRadiusSm,
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final item in PhotoPreviewMode.values)
            InkWell(
              key: ValueKey('preview_mode_${item.name}'),
              onTap: () => onChanged(item),
              borderRadius: AppSpacing.borderRadiusXs,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: mode == item ? AppColors.surface : Colors.transparent,
                  borderRadius: AppSpacing.borderRadiusXs,
                  border: Border.all(
                    color:
                        mode == item ? AppColors.border : Colors.transparent,
                  ),
                ),
                child: Text(
                  item.label,
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight:
                        mode == item ? FontWeight.w600 : FontWeight.w500,
                    color: mode == item
                        ? AppColors.textPrimary
                        : AppColors.textSecondary,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _BiometricGuidePainter extends CustomPainter {
  const _BiometricGuidePainter();

  @override
  void paint(Canvas canvas, Size size) {
    final linePaint = Paint()
      ..color = AppColors.accent.withValues(alpha: 0.45)
      ..strokeWidth = 1.0
      ..style = PaintingStyle.stroke;

    // Top headroom (~10%) & chin line (~70%) guides per ICAO passport ratio.
    final crownY = size.height * 0.10;
    final eyeY = size.height * 0.40;
    final chinY = size.height * 0.70;
    final centerX = size.width * 0.50;

    canvas.drawLine(Offset(0, crownY), Offset(size.width, crownY), linePaint);
    canvas.drawLine(Offset(0, eyeY), Offset(size.width, eyeY), linePaint);
    canvas.drawLine(Offset(0, chinY), Offset(size.width, chinY), linePaint);
    canvas.drawLine(
      Offset(centerX, size.height * 0.06),
      Offset(centerX, size.height * 0.94),
      linePaint..color = AppColors.accent.withValues(alpha: 0.28),
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
