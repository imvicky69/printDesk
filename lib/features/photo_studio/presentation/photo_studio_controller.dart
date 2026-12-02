import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../print_queue/presentation/print_queue_controller.dart';
import '../../printing/domain/printer_device.dart';
import '../../settings/presentation/settings_controller.dart';
import '../data/passport_layout_planner.dart';
import '../data/portrait_image_processor.dart';
import '../data/rmbg_onnx_engine.dart';
import '../domain/background_removal_engine.dart';
import '../domain/passport_presets.dart';
import '../domain/passport_sheet_plan.dart';

enum PhotoPreviewMode {
  singlePhoto('Single Photo'),
  printSheet('Print Sheet');

  const PhotoPreviewMode(this.label);

  final String label;
}

/// Coordinates offline portrait import, ONNX background removal, framing
/// adjustments, 300 DPI sheet packing, export, and direct printing.
class PhotoStudioController extends ChangeNotifier {
  PhotoStudioController({
    required SettingsController settingsController,
    required PrintQueueController printQueueController,
    BackgroundRemovalEngine? backgroundRemovalEngine,
    PortraitImageProcessor? imageProcessor,
  }) : _settingsController = settingsController,
       _printQueueController = printQueueController,
       _bgEngine = backgroundRemovalEngine ?? RmbgOnnxEngine(),
       _processor = imageProcessor ?? const PortraitImageProcessor();

  final SettingsController _settingsController;
  final PrintQueueController _printQueueController;
  final BackgroundRemovalEngine _bgEngine;
  final PortraitImageProcessor _processor;

  LoadedPortrait? _portrait;
  Uint8List? _cutoutRawRgba;
  Uint8List? _cutoutDefringedRgba;
  Uint8List? _previewCutoutRawRgba;
  Uint8List? _previewCutoutDefringedRgba;

  PortraitAdjustments _adjustments = const PortraitAdjustments(
    crop: PortraitCropFrame.fallback,
  );

  String _photoPresetId = PassportSizePreset.defaults.first.id;
  double _customPhotoWmm = 35;
  double _customPhotoHmm = 45;

  String _sheetPresetId = SheetSizePreset.defaults.first.id; // 4x6 default
  int _requestedCount = 8;
  double _spacingMm = 1.5;
  bool _useCustomMargin = false;
  double _customMarginMm = 2.5;
  CutGuideStyle _cutGuides = CutGuideStyle.hairline;
  SheetAlignment _alignment = SheetAlignment.compact;
  int _activeSheetPageIndex = 0;

  PhotoPreviewMode _previewMode = PhotoPreviewMode.singlePhoto;
  bool _showBiometricGuides = true;

  BackgroundRemovalStatus? _engineStatus;
  bool _isLoadingPortrait = false;
  bool _isRemovingBackground = false;
  bool _isDownloadingModel = false;
  bool _cancelModelDownloadRequested = false;
  double _bgProgress = 0;
  String? _bgProgressText;
  String? _statusError;
  bool _isBusyOutput = false;

  Uint8List? _singlePreviewPng;
  Uint8List? _sheetPreviewPng;
  bool _isRenderingPreview = false;
  int _renderEpoch = 0;
  Timer? _previewDebounce;
  bool _disposed = false;

  void _safeNotify() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  LoadedPortrait? get portrait => _portrait;
  bool get hasPortrait => _portrait != null;
  bool get hasCutout =>
      _cutoutRawRgba != null || (_portrait?.hasAlphaMask ?? false);
  PortraitAdjustments get adjustments => _adjustments;

  String get photoPresetId => _photoPresetId;
  double get customPhotoWmm => _customPhotoWmm;
  double get customPhotoHmm => _customPhotoHmm;

  String get sheetPresetId => _sheetPresetId;
  int get requestedCount => _requestedCount;
  double get spacingMm => _spacingMm;
  bool get useCustomMargin => _useCustomMargin;
  double get effectiveMarginMm {
    final sheet = activeSheetPreset;
    if (sheet.isSingle) return 0;
    return _useCustomMargin ? _customMarginMm : sheet.defaultMarginMm;
  }

  CutGuideStyle get cutGuides => _cutGuides;
  SheetAlignment get alignment => _alignment;
  int get activeSheetPageIndex => _activeSheetPageIndex;
  PhotoPreviewMode get previewMode => _previewMode;
  bool get showBiometricGuides => _showBiometricGuides;

  BackgroundRemovalStatus? get engineStatus => _engineStatus;
  bool get isLoadingPortrait => _isLoadingPortrait;
  bool get isRemovingBackground => _isRemovingBackground;
  bool get isDownloadingModel => _isDownloadingModel;
  double get bgProgress => _bgProgress;
  String? get bgProgressText => _bgProgressText;
  String? get statusError => _statusError;
  bool get isBusyOutput => _isBusyOutput;

  Uint8List? get singlePreviewPng => _singlePreviewPng;
  Uint8List? get sheetPreviewPng => _sheetPreviewPng;
  bool get isRenderingPreview => _isRenderingPreview;

  (double wMm, double hMm) get activePhotoDimensionsMm {
    if (_photoPresetId == 'custom') {
      return (
        _customPhotoWmm.clamp(15.0, 200.0),
        _customPhotoHmm.clamp(15.0, 250.0),
      );
    }
    final found = PassportSizePreset.defaults.firstWhere(
      (p) => p.id == _photoPresetId,
      orElse: () => PassportSizePreset.defaults.first,
    );
    return (found.widthMm, found.heightMm);
  }

  SheetSizePreset get activeSheetPreset {
    return SheetSizePreset.defaults.firstWhere(
      (s) => s.id == _sheetPresetId,
      orElse: () => SheetSizePreset.defaults.first,
    );
  }

  SheetPlan get currentSheetPlan {
    final (photoW, photoH) = activePhotoDimensionsMm;
    final sheet = activeSheetPreset;
    return PassportLayoutPlanner.computeOptimalSheetPlan(
      pageWmm: sheet.isSingle ? photoW : sheet.widthMm,
      pageHmm: sheet.isSingle ? photoH : sheet.heightMm,
      photoWmm: photoW,
      photoHmm: photoH,
      requestedCount: sheet.isSingle ? 1 : _requestedCount,
      marginMm: effectiveMarginMm,
      gapMm: _spacingMm,
      alignment: _alignment,
      isSinglePhoto: sheet.isSingle,
    );
  }

  Future<void> initialize() async {
    await refreshBackgroundEngineStatus();
  }

  Future<void> refreshBackgroundEngineStatus() async {
    final status = await _bgEngine.inspectStatus(
      configuredModelPath: _settingsController.rmbgModelPath,
    );
    if (_disposed) return;
    _engineStatus = status;
    _safeNotify();
  }

  Future<void> installModelFromFile(String filePath) async {
    _statusError = null;
    notifyListeners();
    try {
      String resolvedPath = filePath;
      if (_bgEngine case final RmbgOnnxEngine onnxEngine) {
        resolvedPath = await onnxEngine.installLocalModelFile(filePath);
      }
      await _settingsController.setRmbgModelPath(resolvedPath);
      await refreshBackgroundEngineStatus();
    } catch (error) {
      _statusError = 'Could not load model: $error';
      notifyListeners();
    }
  }

  Future<void> downloadOfflineModel() async {
    if (_isDownloadingModel) return;
    _isDownloadingModel = true;
    _cancelModelDownloadRequested = false;
    _bgProgress = 0.02;
    _bgProgressText = 'Connecting to Hugging Face…';
    _statusError = null;
    notifyListeners();

    try {
      final downloadedPath = await _bgEngine.downloadModel(
        isCancelled: () => _cancelModelDownloadRequested,
        onProgress: (received, total) {
          final recMb = (received / (1024 * 1024)).toStringAsFixed(1);
          if (total != null && total > 0) {
            final totMb = (total / (1024 * 1024)).toStringAsFixed(1);
            _bgProgress = (received / total).clamp(0.02, 1.0);
            _bgProgressText = 'Downloading model ($recMb / $totMb MB)…';
          } else {
            _bgProgressText = 'Downloading model ($recMb MB)…';
          }
          notifyListeners();
        },
      );
      await _settingsController.setRmbgModelPath(downloadedPath);
      await refreshBackgroundEngineStatus();
      _isDownloadingModel = false;
      _bgProgressText = null;
      notifyListeners();
    } catch (error) {
      _isDownloadingModel = false;
      _bgProgressText = null;
      if (!_cancelModelDownloadRequested) {
        _statusError = 'Model download failed: $error';
      }
      notifyListeners();
    }
  }

  void cancelModelDownload() {
    if (!_isDownloadingModel) return;
    _cancelModelDownloadRequested = true;
    _bgProgressText = 'Cancelling download…';
    notifyListeners();
  }

  Future<void> importPortraitFile(String filePath) async {
    _isLoadingPortrait = true;
    _statusError = null;
    notifyListeners();

    try {
      final loaded = await _processor.loadPortraitFile(filePath);
      _portrait = loaded;
      _cutoutRawRgba = null;
      _cutoutDefringedRgba = null;
      _previewCutoutRawRgba = null;
      _previewCutoutDefringedRgba = null;
      _adjustments = PortraitAdjustments(
        crop: loaded.initialCrop,
        backgroundColor: _adjustments.backgroundColor,
        cleanEdges: _adjustments.cleanEdges,
      );
      _isLoadingPortrait = false;
      notifyListeners();
      await _renderActivePreviewsNow();
    } catch (error) {
      _isLoadingPortrait = false;
      _statusError = error.toString();
      notifyListeners();
    }
  }

  Future<void> loadPreparedPortraitForTesting(LoadedPortrait loaded) async {
    _portrait = loaded;
    _cutoutRawRgba = null;
    _cutoutDefringedRgba = null;
    _previewCutoutRawRgba = null;
    _previewCutoutDefringedRgba = null;
    _adjustments = PortraitAdjustments(
      crop: loaded.initialCrop,
      backgroundColor: _adjustments.backgroundColor,
      cleanEdges: _adjustments.cleanEdges,
    );
    notifyListeners();
    await _renderActivePreviewsNow();
  }

  Future<void> removeBackground() async {
    final loaded = _portrait;
    if (loaded == null || _isRemovingBackground) {
      return;
    }

    final status = await _bgEngine.inspectStatus(
      configuredModelPath: _settingsController.rmbgModelPath,
    );
    _engineStatus = status;

    if (!status.isReady || status.modelPath == null) {
      _statusError = status.detail;
      notifyListeners();
      return;
    }

    _isRemovingBackground = true;
    _bgProgress = 0.05;
    _bgProgressText = 'Starting offline AI…';
    _statusError = null;
    notifyListeners();

    try {
      final result = await _bgEngine.removeBackground(
        rgbaBytes: loaded.originalRgba,
        width: loaded.originalWidth,
        height: loaded.originalHeight,
        modelPath: status.modelPath!,
        onProgress: (text, value) {
          _bgProgressText = text;
          _bgProgress = value;
          notifyListeners();
        },
      );

      _bgProgressText = 'Refining hair edges & framing…';
      _bgProgress = 0.94;
      notifyListeners();

      final processed = await _processor.applyAlphaMaskAndAnalyze(
        originalRgba: loaded.originalRgba,
        alphaMask: result.alphaMask,
        width: loaded.originalWidth,
        height: loaded.originalHeight,
        previewWidth: loaded.previewWidth,
        previewHeight: loaded.previewHeight,
      );

      _cutoutRawRgba = processed.rawCutoutRgba;
      _cutoutDefringedRgba = processed.defringedCutoutRgba;
      _previewCutoutRawRgba = processed.previewRawRgba;
      _previewCutoutDefringedRgba = processed.previewDefringedRgba;
      _adjustments = _adjustments.copyWith(
        crop: processed.cropFrame,
        zoom: 1.0,
        panXNorm: 0.0,
        panYNorm: 0.0,
      );
      _isRemovingBackground = false;
      _bgProgress = 1.0;
      _bgProgressText = null;
      notifyListeners();
      await _renderActivePreviewsNow();
    } catch (error) {
      _isRemovingBackground = false;
      _bgProgressText = null;
      _statusError = 'Background removal failed: $error';
      notifyListeners();
    }
  }

  void restoreOriginalImage() {
    final loaded = _portrait;
    if (loaded == null) return;
    _cutoutRawRgba = null;
    _cutoutDefringedRgba = null;
    _previewCutoutRawRgba = null;
    _previewCutoutDefringedRgba = null;
    _adjustments = _adjustments.copyWith(
      crop: loaded.initialCrop,
      zoom: 1.0,
      panXNorm: 0.0,
      panYNorm: 0.0,
    );
    notifyListeners();
    _schedulePreviewRender(immediate: true);
  }

  (Uint8List rgba, int w, int h)? get activePreviewSubject =>
      _activePreviewSubject();

  PortraitCropFrame computeAutoFrameForCurrentSubject() {
    final loaded = _portrait;
    if (loaded == null) return PortraitCropFrame.fallback;
    final hasMask = hasCutout;
    final srcRgba = hasMask
        ? (_previewCutoutDefringedRgba ??
            _previewCutoutRawRgba ??
            loaded.previewRgba)
        : loaded.previewRgba;
    return hasMask
        ? PortraitImageProcessor.analyzePortraitFromAlpha(
            srcRgba,
            loaded.previewWidth,
            loaded.previewHeight,
          )
        : PortraitImageProcessor.analyzeOpaquePortrait(
            srcRgba,
            loaded.previewWidth,
            loaded.previewHeight,
          );
  }

  void applyManualCrop({
    required PortraitCropFrame crop,
    required double zoom,
    required double panXNorm,
    required double panYNorm,
  }) {
    _adjustments = _adjustments.copyWith(
      crop: crop,
      zoom: zoom.clamp(0.55, 2.60),
      panXNorm: panXNorm.clamp(-0.5, 0.5),
      panYNorm: panYNorm.clamp(-0.5, 0.5),
    );
    _safeNotify();
    _schedulePreviewRender(immediate: true);
  }

  void autoFramePortrait() {
    if (_portrait == null) return;
    final crop = computeAutoFrameForCurrentSubject();
    _adjustments = _adjustments.copyWith(
      crop: crop,
      zoom: 1.0,
      panXNorm: 0.0,
      panYNorm: 0.0,
    );
    _safeNotify();
    _schedulePreviewRender(immediate: true);
  }

  void resetAdjustments() {
    final loaded = _portrait;
    _adjustments = PortraitAdjustments(
      crop: loaded?.initialCrop ?? PortraitCropFrame.fallback,
      backgroundColor: _adjustments.backgroundColor,
      cleanEdges: _adjustments.cleanEdges,
    );
    notifyListeners();
    _schedulePreviewRender(immediate: true);
  }

  void setZoom(double value) {
    final clamped = value.clamp(0.55, 2.6);
    if ((_adjustments.zoom - clamped).abs() < 0.001) return;
    _adjustments = _adjustments.copyWith(zoom: clamped);
    notifyListeners();
    _schedulePreviewRender();
  }

  void setPan(double panXNorm, double panYNorm) {
    _adjustments = _adjustments.copyWith(
      panXNorm: panXNorm.clamp(-0.5, 0.5),
      panYNorm: panYNorm.clamp(-0.5, 0.5),
    );
    notifyListeners();
    _schedulePreviewRender();
  }

  void setBrightness(int value) {
    final clamped = value.clamp(-40, 40);
    if (_adjustments.brightness == clamped) return;
    _adjustments = _adjustments.copyWith(brightness: clamped);
    notifyListeners();
    _schedulePreviewRender();
  }

  void setContrast(int value) {
    final clamped = value.clamp(-40, 40);
    if (_adjustments.contrast == clamped) return;
    _adjustments = _adjustments.copyWith(contrast: clamped);
    notifyListeners();
    _schedulePreviewRender();
  }

  void setBackgroundColor(Color color) {
    if (_adjustments.backgroundColor == color) return;
    _adjustments = _adjustments.copyWith(backgroundColor: color);
    notifyListeners();
    _schedulePreviewRender(immediate: true);
  }

  void setCleanEdges(bool value) {
    if (_adjustments.cleanEdges == value) return;
    _adjustments = _adjustments.copyWith(cleanEdges: value);
    notifyListeners();
    _schedulePreviewRender(immediate: true);
  }

  void setPhotoPreset(String presetId) {
    _photoPresetId = presetId;
    _activeSheetPageIndex = 0;
    notifyListeners();
    _schedulePreviewRender(immediate: true);
  }

  void setCustomPhotoSize({double? widthMm, double? heightMm}) {
    _photoPresetId = 'custom';
    if (widthMm != null) _customPhotoWmm = widthMm.clamp(15.0, 200.0);
    if (heightMm != null) _customPhotoHmm = heightMm.clamp(15.0, 250.0);
    _activeSheetPageIndex = 0;
    notifyListeners();
    _schedulePreviewRender();
  }

  void setSheetPreset(String presetId) {
    _sheetPresetId = presetId;
    _activeSheetPageIndex = 0;
    final sheet = activeSheetPreset;
    if (!sheet.isSingle) {
      final (photoW, photoH) = activePhotoDimensionsMm;
      final cap = PassportLayoutPlanner.getMaxCapacity(
        pageWmm: sheet.widthMm,
        pageHmm: sheet.heightMm,
        photoWmm: photoW,
        photoHmm: photoH,
        marginMm: effectiveMarginMm,
        gapMm: _spacingMm,
      );
      if (cap > 0) {
        _requestedCount = (sheet.id == 'a4' || sheet.id == 'letter')
            ? math.min(12, cap)
            : cap;
      }
    }
    notifyListeners();
    _schedulePreviewRender(immediate: true);
  }

  void setRequestedCount(int count) {
    final clamped = count.clamp(1, 99);
    if (_requestedCount == clamped) return;
    _requestedCount = clamped;
    _activeSheetPageIndex = 0;
    notifyListeners();
    _schedulePreviewRender(immediate: true);
  }

  void fillOneSheet() {
    final plan = currentSheetPlan;
    if (plan.maxPerSheet > 0) {
      setRequestedCount(plan.maxPerSheet);
    }
  }

  void setSpacingMm(double gapMm) {
    final clamped = gapMm.clamp(0.0, 12.0);
    if ((_spacingMm - clamped).abs() < 0.01) return;
    _spacingMm = clamped;
    _activeSheetPageIndex = 0;
    notifyListeners();
    _schedulePreviewRender();
  }

  void setMarginMode({required bool custom, double? marginMm}) {
    _useCustomMargin = custom;
    if (marginMm != null) {
      _customMarginMm = marginMm.clamp(0.0, 25.0);
    }
    _activeSheetPageIndex = 0;
    notifyListeners();
    _schedulePreviewRender();
  }

  void setCutGuides(CutGuideStyle style) {
    if (_cutGuides == style) return;
    _cutGuides = style;
    notifyListeners();
    _schedulePreviewRender(immediate: true);
  }

  void setAlignment(SheetAlignment alignment) {
    if (_alignment == alignment) return;
    _alignment = alignment;
    notifyListeners();
    _schedulePreviewRender(immediate: true);
  }

  void setPreviewMode(PhotoPreviewMode mode) {
    if (_previewMode == mode) return;
    _previewMode = mode;
    notifyListeners();
    _schedulePreviewRender(immediate: true);
  }

  void setActiveSheetPageIndex(int index) {
    final pageCount = currentSheetPlan.pages.length;
    final clamped = index.clamp(0, math.max(0, pageCount - 1)).toInt();
    if (_activeSheetPageIndex == clamped) return;
    _activeSheetPageIndex = clamped;
    notifyListeners();
    _schedulePreviewRender(immediate: true);
  }

  void setShowBiometricGuides(bool show) {
    if (_showBiometricGuides == show) return;
    _showBiometricGuides = show;
    notifyListeners();
  }

  void clearError() {
    if (_statusError == null) return;
    _statusError = null;
    notifyListeners();
  }

  (Uint8List rgba, int w, int h)? _activePreviewSubject() {
    final loaded = _portrait;
    if (loaded == null) return null;
    if (_previewCutoutRawRgba != null) {
      final useDefringe =
          _adjustments.cleanEdges && _previewCutoutDefringedRgba != null;
      return (
        useDefringe ? _previewCutoutDefringedRgba! : _previewCutoutRawRgba!,
        loaded.previewWidth,
        loaded.previewHeight,
      );
    }
    return (loaded.previewRgba, loaded.previewWidth, loaded.previewHeight);
  }

  (Uint8List rgba, int w, int h)? _activeFullResSubject() {
    final loaded = _portrait;
    if (loaded == null) return null;
    if (_cutoutRawRgba != null) {
      final useDefringe = _adjustments.cleanEdges && _cutoutDefringedRgba != null;
      return (
        useDefringe ? _cutoutDefringedRgba! : _cutoutRawRgba!,
        loaded.originalWidth,
        loaded.originalHeight,
      );
    }
    return (loaded.originalRgba, loaded.originalWidth, loaded.originalHeight);
  }

  void _schedulePreviewRender({bool immediate = false}) {
    _previewDebounce?.cancel();
    if (immediate) {
      _renderActivePreviewsNow();
      return;
    }
    _previewDebounce = Timer(
      const Duration(milliseconds: 55),
      _renderActivePreviewsNow,
    );
  }

  Future<void> _renderActivePreviewsNow() async {
    final subject = _activePreviewSubject();
    if (subject == null) {
      _singlePreviewPng = null;
      _sheetPreviewPng = null;
      notifyListeners();
      return;
    }

    final epoch = ++_renderEpoch;
    _isRenderingPreview = true;
    notifyListeners();

    final (rgba, w, h) = subject;
    final (photoW, photoH) = activePhotoDimensionsMm;
    final plan = currentSheetPlan;
    final pageIdx =
        _activeSheetPageIndex.clamp(0, math.max(0, plan.pages.length - 1)).toInt();

    try {
      final singlePng = await _processor.renderSinglePreviewPng(
        subjectRgba: rgba,
        subjectWidth: w,
        subjectHeight: h,
        photoWmm: photoW,
        photoHmm: photoH,
        adjustments: _adjustments,
      );

      Uint8List? sheetPng;
      if (plan.totalPhotos > 0) {
        sheetPng = await _processor.renderSheetPreviewPng(
          subjectRgba: rgba,
          subjectWidth: w,
          subjectHeight: h,
          plan: plan,
          pageIndex: pageIdx,
          photoWmm: photoW,
          photoHmm: photoH,
          adjustments: _adjustments,
          cutGuides: _cutGuides,
        );
      }

      if (_disposed || epoch != _renderEpoch) return;
      _singlePreviewPng = singlePng;
      _sheetPreviewPng = sheetPng;
      _isRenderingPreview = false;
      _safeNotify();
    } catch (error) {
      if (_disposed || epoch != _renderEpoch) return;
      _isRenderingPreview = false;
      _statusError = 'Preview error: $error';
      _safeNotify();
    }
  }

  /// Generates 300 DPI output and writes JPG, PNG, or multi-page PDF to [outputPath].
  Future<List<String>> exportSheet({
    required PhotoExportFormat format,
    required String outputPath,
  }) async {
    final subject = _activeFullResSubject();
    if (subject == null) {
      throw StateError('Import a portrait photo before exporting.');
    }

    _isBusyOutput = true;
    _statusError = null;
    notifyListeners();

    try {
      final (rgba, w, h) = subject;
      final (photoW, photoH) = activePhotoDimensionsMm;
      final plan = currentSheetPlan;
      if (plan.totalPhotos <= 0) {
        throw StateError('Photo dimensions exceed selected sheet size.');
      }

      final sheets = await _processor.render300DpiSheets(
        subjectRgba: rgba,
        subjectWidth: w,
        subjectHeight: h,
        plan: plan,
        photoWmm: photoW,
        photoHmm: photoH,
        adjustments: _adjustments,
        cutGuides: _cutGuides,
        format: format,
      );

      if (format == PhotoExportFormat.pdf) {
        final pdfBytes = await _processor.build300DpiPdf(sheets);
        await File(outputPath).writeAsBytes(pdfBytes, flush: true);
        return [outputPath];
      }

      final savedPaths = <String>[];
      final ext = format == PhotoExportFormat.png ? '.png' : '.jpg';
      final baseNoExt = p.join(
        p.dirname(outputPath),
        p.basenameWithoutExtension(outputPath),
      );

      for (var i = 0; i < sheets.length; i++) {
        final path = sheets.length == 1
            ? '$baseNoExt$ext'
            : '${baseNoExt}_sheet${i + 1}$ext';
        await File(path).writeAsBytes(sheets[i].encodedBytes, flush: true);
        savedPaths.add(path);
      }
      return savedPaths;
    } finally {
      _isBusyOutput = false;
      notifyListeners();
    }
  }

  Future<({String path, Uint8List pdfBytes, int pageCount, Uint8List? thumbPng})>
      _createTemp300DpiPdf() async {
    final subject = _activeFullResSubject();
    if (subject == null) {
      throw StateError('Import a portrait photo first.');
    }
    final (rgba, w, h) = subject;
    final (photoW, photoH) = activePhotoDimensionsMm;
    final plan = currentSheetPlan;
    if (plan.totalPhotos <= 0) {
      throw StateError('Photo dimensions exceed selected sheet size.');
    }

    final sheets = await _processor.render300DpiSheets(
      subjectRgba: rgba,
      subjectWidth: w,
      subjectHeight: h,
      plan: plan,
      photoWmm: photoW,
      photoHmm: photoH,
      adjustments: _adjustments,
      cutGuides: _cutGuides,
      format: PhotoExportFormat.pdf,
    );
    final pdfBytes = await _processor.build300DpiPdf(sheets);

    Directory tempDir;
    try {
      tempDir = await getTemporaryDirectory();
    } catch (_) {
      tempDir = Directory.systemTemp;
    }
    final stem = p.basenameWithoutExtension(_portrait?.fileName ?? 'passport');
    final fileName =
        '${stem}_passport_${DateTime.now().millisecondsSinceEpoch}.pdf';
    final file = File(p.join(tempDir.path, fileName));
    await file.writeAsBytes(pdfBytes, flush: true);

    return (
      path: file.path,
      pdfBytes: pdfBytes,
      pageCount: sheets.length,
      thumbPng: _singlePreviewPng,
    );
  }

  /// Sends the 300 DPI passport sheet PDF directly into the Print Queue.
  Future<String> sendSheetToPrintQueue() async {
    _isBusyOutput = true;
    _statusError = null;
    notifyListeners();

    try {
      final generated = await _createTemp300DpiPdf();
      final sheet = activeSheetPreset;
      final plan = currentSheetPlan;
      final matchedPaper = _resolvePaperOptionForSheet(sheet, plan);

      _printQueueController.enqueueGeneratedPdf(
        filePath: generated.path,
        fileName: p.basename(generated.path),
        pdfBytes: generated.pdfBytes,
        pageCount: generated.pageCount,
        thumbnailPng: generated.thumbPng,
        preferredPaper: matchedPaper,
      );
      return generated.path;
    } finally {
      _isBusyOutput = false;
      notifyListeners();
    }
  }

  /// Generates the 300 DPI sheet and dispatches it immediately to the active
  /// Windows printer through PrintQueueController + Win32PrintEngine.
  Future<PrintRequestFeedback> printSheetDirectly() async {
    _isBusyOutput = true;
    _statusError = null;
    notifyListeners();

    try {
      await sendSheetToPrintQueue();
      final jobId = _printQueueController.selectedJobId;
      if (jobId == null) {
        return const PrintRequestFeedback(
          status: PrintRequestStatus.failed,
          message: 'Failed to enqueue generated passport sheet.',
        );
      }
      return await _printQueueController.printJob(jobId);
    } finally {
      _isBusyOutput = false;
      notifyListeners();
    }
  }

  PaperSizeOption _resolvePaperOptionForSheet(
    SheetSizePreset sheet,
    SheetPlan plan,
  ) {
    final printer = _settingsController.effectiveDefaultPrinter;
    if (sheet.windowsPaperId != null && printer != null) {
      for (final opt in printer.capabilities.supportedPaperSizes) {
        if (opt.paperId == sheet.windowsPaperId) {
          return opt;
        }
      }
    }
    return PaperSizeOption(
      paperId: sheet.windowsPaperId ?? 0,
      name: sheet.name,
      widthMm: plan.sheetWmm,
      heightMm: plan.sheetHmm,
    );
  }

  @override
  void dispose() {
    _disposed = true;
    _previewDebounce?.cancel();
    _bgEngine.dispose();
    super.dispose();
  }
}
