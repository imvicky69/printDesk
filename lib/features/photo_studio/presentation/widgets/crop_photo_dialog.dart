import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:image/image.dart' as img;
import 'package:printdesk/core/theme/app_colors.dart';
import 'package:printdesk/core/theme/app_spacing.dart';
import 'package:printdesk/core/theme/app_typography.dart';
import 'package:printdesk/features/photo_studio/domain/passport_sheet_plan.dart';

class CropDialogResult {
  const CropDialogResult({
    required this.crop,
    required this.zoom,
    required this.panXNorm,
    required this.panYNorm,
  });

  final PortraitCropFrame crop;
  final double zoom;
  final double panXNorm;
  final double panYNorm;
}

/// Interactive dialog displaying the entire portrait with a movable/zoomable
/// passport crop frame and easy horizontal/vertical scroll & zoom controls.
class CropPhotoDialog extends StatefulWidget {
  const CropPhotoDialog({
    required this.subjectRgba,
    required this.subjectWidth,
    required this.subjectHeight,
    required this.backgroundColor,
    required this.photoWmm,
    required this.photoHmm,
    required this.initialCrop,
    required this.initialZoom,
    required this.initialPanXNorm,
    required this.initialPanYNorm,
    required this.showGuides,
    required this.onAutoFrame,
    super.key,
  });

  final Uint8List subjectRgba;
  final int subjectWidth;
  final int subjectHeight;
  final Color backgroundColor;
  final double photoWmm;
  final double photoHmm;
  final PortraitCropFrame initialCrop;
  final double initialZoom;
  final double initialPanXNorm;
  final double initialPanYNorm;
  final bool showGuides;
  final PortraitCropFrame Function() onAutoFrame;

  @override
  State<CropPhotoDialog> createState() => _CropPhotoDialogState();
}

class _CropPhotoDialogState extends State<CropPhotoDialog> {
  late PortraitCropFrame _crop;
  late double _zoom;
  late double _panXNorm;
  late double _panYNorm;
  late Uint8List _compositedPng;

  @override
  void initState() {
    super.initState();
    _crop = widget.initialCrop;
    _zoom = widget.initialZoom;
    _panXNorm = widget.initialPanXNorm;
    _panYNorm = widget.initialPanYNorm;
    _compositedPng = _buildBackdropPng();
  }

  Uint8List _buildBackdropPng() {
    final w = widget.subjectWidth;
    final h = widget.subjectHeight;
    final out = img.Image(width: w, height: h, numChannels: 4);
    final bg = widget.backgroundColor;
    final bgR = (bg.r * 255).round().clamp(0, 255);
    final bgG = (bg.g * 255).round().clamp(0, 255);
    final bgB = (bg.b * 255).round().clamp(0, 255);

    for (var y = 0; y < h; y++) {
      for (var x = 0; x < w; x++) {
        final idx = (y * w + x) * 4;
        final a = widget.subjectRgba[idx + 3] / 255.0;
        final inv = 1.0 - a;
        final r = (widget.subjectRgba[idx] * a + bgR * inv).round().clamp(0, 255);
        final g =
            (widget.subjectRgba[idx + 1] * a + bgG * inv).round().clamp(0, 255);
        final b =
            (widget.subjectRgba[idx + 2] * a + bgB * inv).round().clamp(0, 255);
        out.setPixelRgba(x, y, r, g, b, 255);
      }
    }
    return Uint8List.fromList(img.encodePng(out));
  }

  void _setZoom(double next) {
    setState(() {
      _zoom = next.clamp(0.55, 2.60);
    });
  }

  void _nudgePan(double dxNorm, double dyNorm) {
    setState(() {
      _panXNorm = (_panXNorm + dxNorm).clamp(-0.5, 0.5);
      _panYNorm = (_panYNorm + dyNorm).clamp(-0.5, 0.5);
    });
  }

  void _handleAutoFrame() {
    final auto = widget.onAutoFrame();
    setState(() {
      _crop = auto;
      _zoom = 1.0;
      _panXNorm = 0.0;
      _panYNorm = 0.0;
    });
  }

  void _handleReset() {
    setState(() {
      _crop = widget.initialCrop;
      _zoom = 1.0;
      _panXNorm = 0.0;
      _panYNorm = 0.0;
    });
  }

  @override
  Widget build(BuildContext context) {
    final imgAspect =
        widget.subjectWidth / math.max(1, widget.subjectHeight).toDouble();
    final photoAspect =
        widget.photoWmm / math.max(1.0, widget.photoHmm);

    // Normalized crop center in [0..1] for intuitive left/right & up/down sliders.
    final centerX = (_crop.centerXNorm - _panXNorm).clamp(0.0, 1.0);
    final centerY = (_crop.centerYNorm - _panYNorm).clamp(0.0, 1.0);

    return Dialog(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 680, maxHeight: 620),
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Crop & Position Passport Photo',
                          style: AppTypography.sectionTitle,
                        ),
                        Text(
                          'Drag the crop frame on the full photo, or use Left/Right and Zoom controls (${widget.photoWmm.toStringAsFixed(0)} × ${widget.photoHmm.toStringAsFixed(0)} mm).',
                          style: AppTypography.caption,
                        ),
                      ],
                    ),
                  ),
                  TextButton(
                    onPressed: _handleAutoFrame,
                    child: const Text('Auto-Frame'),
                  ),
                  TextButton(
                    onPressed: _handleReset,
                    child: const Text('Reset'),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.sm),
              Expanded(
                child: Container(
                  decoration: BoxDecoration(
                    color: AppColors.surfaceMuted,
                    borderRadius: AppSpacing.borderRadiusSm,
                    border: Border.all(color: AppColors.border),
                  ),
                  padding: const EdgeInsets.all(AppSpacing.sm),
                  child: Center(
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        return Listener(
                          onPointerSignal: (event) {
                            if (event is PointerScrollEvent) {
                              final factor =
                                  event.scrollDelta.dy < 0 ? 1.07 : 0.93;
                              _setZoom(_zoom * factor);
                            }
                          },
                          child: AspectRatio(
                            aspectRatio: imgAspect,
                            child: LayoutBuilder(
                              builder: (context, imgBox) {
                                final boxW = math.max(1.0, imgBox.maxWidth);
                                final boxH = math.max(1.0, imgBox.maxHeight);

                                return GestureDetector(
                                  onPanUpdate: (details) {
                                    // Dragging the crop window right moves centerX right -> panXNorm decreases.
                                    _nudgePan(
                                      -details.delta.dx / boxW,
                                      -details.delta.dy / boxH,
                                    );
                                  },
                                  child: Stack(
                                    fit: StackFit.expand,
                                    children: [
                                      Image.memory(
                                        _compositedPng,
                                        fit: BoxFit.fill,
                                        gaplessPlayback: true,
                                      ),
                                      CustomPaint(
                                        painter: _FullPhotoCropOverlayPainter(
                                          centerXNorm: _crop.centerXNorm - _panXNorm,
                                          centerYNorm: _crop.centerYNorm - _panYNorm,
                                          heightNorm: _crop.heightNorm / math.max(0.25, _zoom),
                                          photoAspect: photoAspect,
                                          showGuides: widget.showGuides,
                                        ),
                                      ),
                                    ],
                                  ),
                                );
                              },
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.sm,
                  vertical: AppSpacing.xs,
                ),
                decoration: BoxDecoration(
                  color: AppColors.surfaceSubtle,
                  borderRadius: AppSpacing.borderRadiusSm,
                  border: Border.all(color: AppColors.border),
                ),
                child: Column(
                  children: [
                    Row(
                      children: [
                        const SizedBox(
                          width: 96,
                          child: Text('Left / Right', style: AppTypography.label),
                        ),
                        IconButton(
                          tooltip: 'Scroll crop left',
                          onPressed: () => _nudgePan(0.025, 0),
                          icon: const Icon(Icons.chevron_left, size: 18),
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(
                            minWidth: 28,
                            minHeight: 28,
                          ),
                        ),
                        Expanded(
                          child: SliderTheme(
                            data: SliderTheme.of(context).copyWith(
                              trackHeight: 3,
                              thumbShape: const RoundSliderThumbShape(
                                enabledThumbRadius: 6,
                              ),
                            ),
                            child: Slider(
                              value: centerX,
                              min: 0.0,
                              max: 1.0,
                              onChanged: (val) {
                                setState(() {
                                  _panXNorm =
                                      (_crop.centerXNorm - val).clamp(-0.5, 0.5);
                                });
                              },
                            ),
                          ),
                        ),
                        IconButton(
                          tooltip: 'Scroll crop right',
                          onPressed: () => _nudgePan(-0.025, 0),
                          icon: const Icon(Icons.chevron_right, size: 18),
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(
                            minWidth: 28,
                            minHeight: 28,
                          ),
                        ),
                      ],
                    ),
                    Row(
                      children: [
                        const SizedBox(
                          width: 96,
                          child: Text('Up / Down', style: AppTypography.label),
                        ),
                        IconButton(
                          tooltip: 'Scroll crop up',
                          onPressed: () => _nudgePan(0, 0.025),
                          icon: const Icon(Icons.keyboard_arrow_up, size: 18),
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(
                            minWidth: 28,
                            minHeight: 28,
                          ),
                        ),
                        Expanded(
                          child: SliderTheme(
                            data: SliderTheme.of(context).copyWith(
                              trackHeight: 3,
                              thumbShape: const RoundSliderThumbShape(
                                enabledThumbRadius: 6,
                              ),
                            ),
                            child: Slider(
                              value: centerY,
                              min: 0.0,
                              max: 1.0,
                              onChanged: (val) {
                                setState(() {
                                  _panYNorm =
                                      (_crop.centerYNorm - val).clamp(-0.5, 0.5);
                                });
                              },
                            ),
                          ),
                        ),
                        IconButton(
                          tooltip: 'Scroll crop down',
                          onPressed: () => _nudgePan(0, -0.025),
                          icon: const Icon(Icons.keyboard_arrow_down, size: 18),
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(
                            minWidth: 28,
                            minHeight: 28,
                          ),
                        ),
                      ],
                    ),
                    Row(
                      children: [
                        SizedBox(
                          width: 96,
                          child: Text(
                            'Zoom (${_zoom.toStringAsFixed(2)}×)',
                            style: AppTypography.label,
                          ),
                        ),
                        IconButton(
                          tooltip: 'Zoom out',
                          onPressed: () => _setZoom(_zoom - 0.10),
                          icon: const Icon(Icons.zoom_out, size: 17),
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(
                            minWidth: 28,
                            minHeight: 28,
                          ),
                        ),
                        Expanded(
                          child: SliderTheme(
                            data: SliderTheme.of(context).copyWith(
                              trackHeight: 3,
                              thumbShape: const RoundSliderThumbShape(
                                enabledThumbRadius: 6,
                              ),
                            ),
                            child: Slider(
                              value: _zoom.clamp(0.55, 2.60),
                              min: 0.55,
                              max: 2.60,
                              onChanged: _setZoom,
                            ),
                          ),
                        ),
                        IconButton(
                          tooltip: 'Zoom in',
                          onPressed: () => _setZoom(_zoom + 0.10),
                          icon: const Icon(Icons.zoom_in, size: 17),
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(
                            minWidth: 28,
                            minHeight: 28,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  OutlinedButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('Cancel'),
                  ),
                  const SizedBox(width: AppSpacing.xs),
                  FilledButton(
                    onPressed: () {
                      Navigator.of(context).pop(
                        CropDialogResult(
                          crop: _crop,
                          zoom: _zoom,
                          panXNorm: _panXNorm,
                          panYNorm: _panYNorm,
                        ),
                      );
                    },
                    child: const Text('Apply Crop'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FullPhotoCropOverlayPainter extends CustomPainter {
  const _FullPhotoCropOverlayPainter({
    required this.centerXNorm,
    required this.centerYNorm,
    required this.heightNorm,
    required this.photoAspect,
    required this.showGuides,
  });

  final double centerXNorm;
  final double centerYNorm;
  final double heightNorm;
  final double photoAspect;
  final bool showGuides;

  @override
  void paint(Canvas canvas, Size size) {
    final cx = centerXNorm * size.width;
    final cy = centerYNorm * size.height;
    final ch = heightNorm * size.height;
    final cw = ch * photoAspect;

    final cropRect = Rect.fromCenter(
      center: Offset(cx, cy),
      width: cw,
      height: ch,
    );

    final fullRect = Offset.zero & size;
    final outsidePath = Path.combine(
      PathOperation.difference,
      Path()..addRect(fullRect),
      Path()..addRect(cropRect),
    );

    canvas.drawPath(
      outsidePath,
      Paint()..color = const Color(0x880F172A),
    );

    canvas.drawRect(
      cropRect,
      Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0,
    );
    canvas.drawRect(
      cropRect,
      Paint()
        ..color = AppColors.accent
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0,
    );

    if (showGuides) {
      final guidePaint = Paint()
        ..color = AppColors.accent.withValues(alpha: 0.55)
        ..strokeWidth = 1.0;
      final clipped = cropRect.intersect(fullRect);
      if (!clipped.isEmpty) {
        canvas.save();
        canvas.clipRect(cropRect);
        final crownY = cropRect.top + cropRect.height * 0.10;
        final eyeY = cropRect.top + cropRect.height * 0.40;
        final chinY = cropRect.top + cropRect.height * 0.70;
        canvas.drawLine(
          Offset(cropRect.left, crownY),
          Offset(cropRect.right, crownY),
          guidePaint,
        );
        canvas.drawLine(
          Offset(cropRect.left, eyeY),
          Offset(cropRect.right, eyeY),
          guidePaint,
        );
        canvas.drawLine(
          Offset(cropRect.left, chinY),
          Offset(cropRect.right, chinY),
          guidePaint,
        );
        canvas.drawLine(
          Offset(cropRect.center.dx, cropRect.top),
          Offset(cropRect.center.dx, cropRect.bottom),
          guidePaint..color = AppColors.accent.withValues(alpha: 0.35),
        );
        canvas.restore();
      }
    }
  }

  @override
  bool shouldRepaint(covariant _FullPhotoCropOverlayPainter oldDelegate) {
    return oldDelegate.centerXNorm != centerXNorm ||
        oldDelegate.centerYNorm != centerYNorm ||
        oldDelegate.heightNorm != heightNorm ||
        oldDelegate.photoAspect != photoAspect ||
        oldDelegate.showGuides != showGuides;
  }
}
