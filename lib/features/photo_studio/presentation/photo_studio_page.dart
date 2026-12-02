import 'package:desktop_drop/desktop_drop.dart';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:printdesk/core/theme/app_colors.dart';
import 'package:printdesk/core/theme/app_spacing.dart';
import 'package:printdesk/core/theme/app_typography.dart';
import 'package:printdesk/core/utils/responsive_layout.dart';
import 'package:printdesk/core/widgets/empty_state_view.dart';
import 'package:printdesk/core/widgets/section_panel.dart';
import 'package:printdesk/core/widgets/status_badge.dart';
import 'package:printdesk/core/widgets/workspace_header.dart';
import 'package:printdesk/features/photo_studio/domain/background_removal_engine.dart';
import 'package:printdesk/features/photo_studio/domain/passport_presets.dart';
import 'package:printdesk/features/photo_studio/presentation/photo_studio_controller.dart';
import 'package:printdesk/features/photo_studio/presentation/widgets/crop_photo_dialog.dart';
import 'package:printdesk/features/photo_studio/presentation/widgets/photo_edit_sidebar.dart';
import 'package:printdesk/features/photo_studio/presentation/widgets/photo_preview_canvas.dart';
import 'package:printdesk/features/photo_studio/presentation/widgets/sheet_config_sidebar.dart';
import 'package:printdesk/features/photo_studio/presentation/widgets/studio_settings_dialog.dart';

/// Offline-first 3-section Passport Photo Studio workspace.
class PhotoStudioPage extends StatefulWidget {
  const PhotoStudioPage({
    required this.controller,
    required this.onGoToQueue,
    super.key,
  });

  final PhotoStudioController controller;
  final VoidCallback onGoToQueue;

  @override
  State<PhotoStudioPage> createState() => _PhotoStudioPageState();
}

class _PhotoStudioPageState extends State<PhotoStudioPage> {
  PhotoExportFormat _exportFormat = PhotoExportFormat.pdf;
  bool _isDragHovering = false;

  Future<void> _pickPortrait() async {
    const group = XTypeGroup(
      label: 'Portrait Images',
      extensions: ['jpg', 'jpeg', 'png', 'webp', 'bmp'],
    );
    final file = await openFile(acceptedTypeGroups: [group]);
    if (file == null) return;
    await widget.controller.importPortraitFile(file.path);
  }

  Future<void> _locateModel() async {
    const group = XTypeGroup(
      label: 'ONNX Models',
      extensions: ['onnx'],
    );
    final file = await openFile(acceptedTypeGroups: [group]);
    if (file == null) return;
    await widget.controller.installModelFromFile(file.path);
  }

  Future<void> _openCropDialog() async {
    final c = widget.controller;
    final subject = c.activePreviewSubject;
    if (subject == null) return;

    final (rgba, w, h) = subject;
    final (photoWmm, photoHmm) = c.activePhotoDimensionsMm;
    final adj = c.adjustments;

    final result = await showDialog<CropDialogResult>(
      context: context,
      builder: (context) => CropPhotoDialog(
        subjectRgba: rgba,
        subjectWidth: w,
        subjectHeight: h,
        backgroundColor: adj.backgroundColor,
        photoWmm: photoWmm,
        photoHmm: photoHmm,
        initialCrop: adj.crop,
        initialZoom: adj.zoom,
        initialPanXNorm: adj.panXNorm,
        initialPanYNorm: adj.panYNorm,
        showGuides: c.showBiometricGuides,
        onAutoFrame: c.computeAutoFrameForCurrentSubject,
      ),
    );

    if (result != null) {
      c.applyManualCrop(
        crop: result.crop,
        zoom: result.zoom,
        panXNorm: result.panXNorm,
        panYNorm: result.panYNorm,
      );
    }
  }

  void _openStudioSettings() {
    showDialog<void>(
      context: context,
      builder: (context) => StudioSettingsDialog(
        controller: widget.controller,
        onLocateModel: _locateModel,
      ),
    );
  }

  Future<void> _pickCustomColor() async {
    final current = widget.controller.adjustments.backgroundColor;
    var red = (current.r * 255).round().clamp(0, 255);
    var green = (current.g * 255).round().clamp(0, 255);
    var blue = (current.b * 255).round().clamp(0, 255);

    final chosen = await showDialog<Color>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setModalState) {
          final preview = Color.fromARGB(255, red, green, blue);
          return AlertDialog(
            title: const Text(
              'Custom Backdrop Color',
              style: AppTypography.sectionTitle,
            ),
            content: SizedBox(
              width: 320,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    height: 44,
                    decoration: BoxDecoration(
                      color: preview,
                      borderRadius: AppSpacing.borderRadiusSm,
                      border: Border.all(color: AppColors.borderStrong),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  _ChannelSlider(
                    label: 'Red',
                    value: red,
                    onChanged: (v) => setModalState(() => red = v),
                  ),
                  _ChannelSlider(
                    label: 'Green',
                    value: green,
                    onChanged: (v) => setModalState(() => green = v),
                  ),
                  _ChannelSlider(
                    label: 'Blue',
                    value: blue,
                    onChanged: (v) => setModalState(() => blue = v),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () => Navigator.of(context).pop(preview),
                child: const Text('Apply Color'),
              ),
            ],
          );
        },
      ),
    );

    if (chosen != null) {
      widget.controller.setBackgroundColor(chosen);
    }
  }

  Future<void> _handleExport() async {
    final ext = switch (_exportFormat) {
      PhotoExportFormat.pdf => 'pdf',
      PhotoExportFormat.jpg => 'jpg',
      PhotoExportFormat.png => 'png',
    };
    final suggestedName = 'passport_sheet_300dpi.$ext';
    final location = await getSaveLocation(suggestedName: suggestedName);
    if (location == null) return;

    try {
      final saved = await widget.controller.exportSheet(
        format: _exportFormat,
        outputPath: location.path,
      );
      if (!mounted) return;
      _showNotice(
        saved.length == 1
            ? 'Exported 300 DPI ${_exportFormat.label} to ${saved.first}'
            : 'Exported ${saved.length} 300 DPI sheets.',
      );
    } catch (error) {
      if (!mounted) return;
      _showNotice('Export failed: $error');
    }
  }

  Future<void> _handleSendToQueue() async {
    try {
      await widget.controller.sendSheetToPrintQueue();
      if (!mounted) return;
      _showNotice('300 DPI passport sheet added to Print Queue.');
      widget.onGoToQueue();
    } catch (error) {
      if (!mounted) return;
      _showNotice('Could not queue sheet: $error');
    }
  }

  Future<void> _handlePrintNow() async {
    try {
      final feedback = await widget.controller.printSheetDirectly();
      if (!mounted) return;
      _showNotice(feedback.message);
    } catch (error) {
      if (!mounted) return;
      _showNotice('Print failed: $error');
    }
  }

  void _showNotice(String msg) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(msg),
          duration: const Duration(seconds: 4),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final c = widget.controller;
        final engineStatus = c.engineStatus;

        return DropTarget(
          onDragEntered: (_) => setState(() => _isDragHovering = true),
          onDragExited: (_) => setState(() => _isDragHovering = false),
          onDragDone: (details) async {
            setState(() => _isDragHovering = false);
            if (details.files.isNotEmpty) {
              await c.importPortraitFile(details.files.first.path);
            }
          },
          child: LayoutBuilder(
            builder: (context, constraints) {
              final padding = ResponsiveLayout.pagePaddingForWidth(
                constraints.maxWidth,
              );
              // Keep all 3 columns side-by-side even on standard 1280x720 laptops (~1056px content width).
              final isWideThreePane = constraints.maxWidth >= 980;
              final isMediumTwoPane =
                  constraints.maxWidth >= 760 && constraints.maxWidth < 980;

              return Stack(
                children: [
                  Padding(
                    padding: padding,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        WorkspaceHeader(
                          title: 'Photo Studio',
                          subtitle: c.hasPortrait
                              ? 'Remove background, adjust framing, and print 300 DPI sheets.'
                              : 'Offline passport and ID photo workspace.',
                          badge: StatusBadge(
                            label: engineStatus?.availability.label ??
                                'Checking AI',
                            tone: (engineStatus?.isReady ?? false)
                                ? StatusBadgeTone.success
                                : StatusBadgeTone.neutral,
                          ),
                          actions: [
                            IconButton(
                              tooltip: 'Studio Settings',
                              onPressed: _openStudioSettings,
                              icon: const Icon(Icons.settings_outlined, size: 18),
                            ),
                            if (c.hasPortrait) ...[
                              OutlinedButton.icon(
                                onPressed:
                                    c.isLoadingPortrait ? null : _pickPortrait,
                                icon: const Icon(
                                  Icons.add_photo_alternate_outlined,
                                  size: 16,
                                ),
                                label: Text(
                                  c.isLoadingPortrait
                                      ? 'Loading...'
                                      : 'Import',
                                ),
                              ),
                              FilledButton.icon(
                                onPressed: c.isBusyOutput
                                    ? null
                                    : _handlePrintNow,
                                icon: const Icon(Icons.print_outlined, size: 16),
                                label: const Text('Print Sheet'),
                              ),
                            ],
                          ],
                        ),
                        if (c.statusError != null) ...[
                          const SizedBox(height: AppSpacing.xs),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: AppSpacing.sm,
                              vertical: AppSpacing.xs,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.warningBg,
                              borderRadius: AppSpacing.borderRadiusSm,
                              border: Border.all(
                                color: AppColors.warningBorder,
                              ),
                            ),
                            child: Row(
                              children: [
                                const Icon(
                                  Icons.warning_amber_outlined,
                                  size: 16,
                                  color: AppColors.warningText,
                                ),
                                const SizedBox(width: AppSpacing.xs),
                                Expanded(
                                  child: Text(
                                    c.statusError!,
                                    style: AppTypography.bodyMuted.copyWith(
                                      color: AppColors.warningText,
                                    ),
                                  ),
                                ),
                                IconButton(
                                  onPressed: c.clearError,
                                  icon: const Icon(Icons.close, size: 15),
                                  padding: EdgeInsets.zero,
                                  constraints: const BoxConstraints(
                                    minWidth: 24,
                                    minHeight: 24,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                        const SizedBox(height: AppSpacing.sm),
                        Expanded(
                          child: c.hasPortrait
                              ? _buildThreeSectionBody(
                                  isWideThreePane: isWideThreePane,
                                  isMediumTwoPane: isMediumTwoPane,
                                )
                              : _EmptyPortraitUploadCard(
                                  controller: c,
                                  onImportPortrait: _pickPortrait,
                                  onOpenSettings: _openStudioSettings,
                                ),
                        ),
                      ],
                    ),
                  ),
                  if (_isDragHovering)
                    Positioned.fill(
                      child: IgnorePointer(
                        child: Container(
                          margin: const EdgeInsets.all(AppSpacing.xs),
                          decoration: BoxDecoration(
                            color: AppColors.accentTint.withValues(alpha: 0.72),
                            borderRadius: AppSpacing.borderRadiusMd,
                            border: Border.all(
                              color: AppColors.accent,
                              width: 2,
                            ),
                          ),
                          child: const Center(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.portrait_outlined,
                                  size: 36,
                                  color: AppColors.accent,
                                ),
                                SizedBox(height: AppSpacing.xs),
                                Text(
                                  'Drop portrait image to open in Photo Studio',
                                  style: AppTypography.sectionTitle,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
        );
      },
    );
  }

  Widget _buildThreeSectionBody({
    required bool isWideThreePane,
    required bool isMediumTwoPane,
  }) {
    final leftPanel = PhotoEditSidebar(
      controller: widget.controller,
      onImportPortrait: _pickPortrait,
      onOpenCropDialog: _openCropDialog,
      onOpenStudioSettings: _openStudioSettings,
      onPickCustomColor: _pickCustomColor,
      expandBody: isWideThreePane || isMediumTwoPane,
    );

    final centerPanel = PhotoPreviewCanvas(
      controller: widget.controller,
      onImportPortrait: _pickPortrait,
      onOpenCropDialog: _openCropDialog,
      expandBody: isWideThreePane || isMediumTwoPane,
    );

    final rightPanel = SheetConfigSidebar(
      controller: widget.controller,
      exportFormat: _exportFormat,
      onExportFormatChanged: (fmt) => setState(() => _exportFormat = fmt),
      onExportPressed: _handleExport,
      onSendToQueuePressed: _handleSendToQueue,
      onPrintNowPressed: _handlePrintNow,
      onOpenStudioSettings: _openStudioSettings,
      expandBody: isWideThreePane,
    );

    if (isWideThreePane) {
      return Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(width: 248, child: leftPanel),
          const SizedBox(width: AppSpacing.sm),
          Expanded(child: centerPanel),
          const SizedBox(width: AppSpacing.sm),
          SizedBox(width: 268, child: rightPanel),
        ],
      );
    }

    if (isMediumTwoPane) {
      return Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(width: 244, child: leftPanel),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SizedBox(
                    height: 360,
                    child: PhotoPreviewCanvas(
                      controller: widget.controller,
                      onImportPortrait: _pickPortrait,
                      onOpenCropDialog: _openCropDialog,
                      expandBody: true,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  SheetConfigSidebar(
                    controller: widget.controller,
                    exportFormat: _exportFormat,
                    onExportFormatChanged: (fmt) =>
                        setState(() => _exportFormat = fmt),
                    onExportPressed: _handleExport,
                    onSendToQueuePressed: _handleSendToQueue,
                    onPrintNowPressed: _handlePrintNow,
                    onOpenStudioSettings: _openStudioSettings,
                    expandBody: false,
                  ),
                ],
              ),
            ),
          ),
        ],
      );
    }

    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: 300,
            child: PhotoPreviewCanvas(
              controller: widget.controller,
              onImportPortrait: _pickPortrait,
              onOpenCropDialog: _openCropDialog,
              expandBody: true,
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          PhotoEditSidebar(
            controller: widget.controller,
            onImportPortrait: _pickPortrait,
            onOpenCropDialog: _openCropDialog,
            onOpenStudioSettings: _openStudioSettings,
            onPickCustomColor: _pickCustomColor,
            expandBody: false,
          ),
          const SizedBox(height: AppSpacing.sm),
          rightPanel,
        ],
      ),
    );
  }
}

class _EmptyPortraitUploadCard extends StatelessWidget {
  const _EmptyPortraitUploadCard({
    required this.controller,
    required this.onImportPortrait,
    required this.onOpenSettings,
  });

  final PhotoStudioController controller;
  final VoidCallback onImportPortrait;
  final VoidCallback onOpenSettings;

  @override
  Widget build(BuildContext context) {
    final isMissing = controller.engineStatus?.availability ==
        BackgroundRemovalAvailability.modelMissing;

    return SectionPanel(
      expandBody: true,
      child: EmptyStateView(
        icon: Icons.add_photo_alternate_outlined,
        title: 'Upload a portrait photo',
        description:
            'Drag and drop a JPG, PNG, WEBP, or BMP portrait here, or browse from this PC.',
        primaryAction: FilledButton.icon(
          onPressed: controller.isLoadingPortrait ? null : onImportPortrait,
          icon: const Icon(Icons.upload_outlined, size: 16),
          label: Text(
            controller.isLoadingPortrait ? 'Loading...' : 'Import Portrait',
          ),
        ),
        secondaryAction: controller.isDownloadingModel
            ? SizedBox(
                width: 240,
                child: Column(
                  children: [
                    LinearProgressIndicator(
                      value: controller.bgProgress.clamp(0.02, 1.0),
                      minHeight: 5,
                    ),
                    const SizedBox(height: 4),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Flexible(
                          child: Text(
                            controller.bgProgressText ?? 'Downloading model…',
                            style: AppTypography.caption,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: 8),
                        InkWell(
                          onTap: controller.cancelModelDownload,
                          child: Text(
                            'Cancel',
                            style: AppTypography.caption.copyWith(
                              color: AppColors.accent,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              )
            : isMissing
            ? OutlinedButton.icon(
                onPressed: controller.downloadOfflineModel,
                icon: const Icon(Icons.download_outlined, size: 15),
                label: const Text('Download Model (~42 MB)'),
              )
            : null,
      ),
    );
  }
}

class _ChannelSlider extends StatelessWidget {
  const _ChannelSlider({
    required this.label,
    required this.value,
    required this.onChanged,
  });

  final String label;
  final int value;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        SizedBox(
          width: 44,
          child: Text(label, style: AppTypography.label),
        ),
        Expanded(
          child: Slider(
            value: value.toDouble(),
            min: 0,
            max: 255,
            onChanged: (v) => onChanged(v.round()),
          ),
        ),
        SizedBox(
          width: 30,
          child: Text(
            '$value',
            textAlign: TextAlign.right,
            style: AppTypography.mono,
          ),
        ),
      ],
    );
  }
}
