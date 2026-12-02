import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:printdesk/core/theme/app_theme.dart';
import 'package:printdesk/features/history/presentation/history_controller.dart';
import 'package:printdesk/features/photo_studio/data/portrait_image_processor.dart';
import 'package:printdesk/features/photo_studio/domain/background_removal_engine.dart';
import 'package:printdesk/features/photo_studio/domain/passport_sheet_plan.dart';
import 'package:printdesk/features/photo_studio/presentation/photo_studio_controller.dart';
import 'package:printdesk/features/photo_studio/presentation/photo_studio_page.dart';
import 'package:printdesk/features/print_queue/presentation/print_queue_controller.dart';
import 'package:printdesk/features/printing/data/local_settings_store.dart';
import 'package:printdesk/features/printing/domain/print_job_config.dart';
import 'package:printdesk/features/printing/domain/print_service.dart';
import 'package:printdesk/features/printing/domain/print_submission_result.dart';
import 'package:printdesk/features/printing/domain/printer_device.dart';
import 'package:printdesk/features/settings/presentation/settings_controller.dart';

class _TestPrinterService implements PrinterDiscoveryService {
  @override
  Future<List<PrinterDevice>> listPrinters() async => const [
    PrinterDevice(
      name: 'Photo Inkjet',
      driverName: 'Inkjet',
      portName: 'USB001',
      isSystemDefault: true,
      availability: PrinterAvailability.ready,
      capabilities: PrinterCapabilities(
        supportedPaperSizes: PaperSizeOption.standardDefaults,
        supportsColor: true,
        supportsDuplex: false,
        maxCopies: 99,
      ),
    ),
  ];

  @override
  Future<SpoolerJobLifecycle> checkSpoolerJobStatus({
    required String printerName,
    required int spoolerJobId,
  }) async => SpoolerJobLifecycle.spooling;
}

class _TestPrintEngine implements PrintSpoolerEngine {
  @override
  Future<PrintSubmissionResult> submitDocument({
    required String documentName,
    required List<int> selectedZeroBasedPages,
    required Uint8List? pdfBytes,
    required Uint8List? imageBytes,
    required PrintJobConfig config,
    required PrinterDevice printer,
  }) async {
    return PrintSubmissionResult(
      outcome: PrintDispatchOutcome.spoolerAccepted,
      printerName: printer.name,
      pagesSubmitted: selectedZeroBasedPages.length,
      copiesSubmitted: config.copies,
      spoolerJobId: 88,
    );
  }
}

class _TestBgEngine implements BackgroundRemovalEngine {
  _TestBgEngine({this.ready = true});

  bool ready;

  @override
  Future<BackgroundRemovalStatus> inspectStatus({
    String? configuredModelPath,
  }) async {
    if (!ready) {
      return const BackgroundRemovalStatus(
        availability: BackgroundRemovalAvailability.modelMissing,
        detail: 'Model missing',
      );
    }
    return const BackgroundRemovalStatus(
      availability: BackgroundRemovalAvailability.ready,
      detail: 'Ready',
      modelPath: 'C:/models/rmbg-1.4-q8.onnx',
    );
  }

  @override
  Future<String> downloadModel({
    void Function(int receivedBytes, int? totalBytes)? onProgress,
    bool Function()? isCancelled,
  }) async {
    onProgress?.call(100, 100);
    ready = true;
    return 'C:/models/rmbg-1.4-q8.onnx';
  }

  @override
  Future<BackgroundRemovalResult> removeBackground({
    required Uint8List rgbaBytes,
    required int width,
    required int height,
    required String modelPath,
    void Function(String statusText, double progress)? onProgress,
  }) async {
    return BackgroundRemovalResult(
      alphaMask: Uint8List.fromList(List.filled(width * height, 255)),
      width: width,
      height: height,
      elapsedMs: 5,
    );
  }

  @override
  Future<void> dispose() async {}
}

void main() {
  testWidgets('renders 3-section Photo Studio and switches Single/Sheet preview', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1366, 768));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final printerService = _TestPrinterService();
    final settings = SettingsController(
      store: MemoryLocalSettingsStore(),
      printerService: printerService,
    );
    await settings.initialize();
    final history = HistoryController(printerService: printerService);
    final queue = PrintQueueController(
      settingsController: settings,
      historyController: history,
      printEngine: _TestPrintEngine(),
      printerService: printerService,
    );
    final studio = PhotoStudioController(
      settingsController: settings,
      printQueueController: queue,
      backgroundRemovalEngine: _TestBgEngine(),
    );
    addTearDown(studio.dispose);
    await studio.initialize();

    final sample = img.Image(width: 60, height: 80, numChannels: 4);
    img.fill(sample, color: img.ColorRgba8(200, 180, 170, 255));
    final rgba = sample.getBytes(order: img.ChannelOrder.rgba);

    await tester.runAsync(() async {
      await studio.loadPreparedPortraitForTesting(
        LoadedPortrait(
          filePath: 'C:/temp/portrait.png',
          fileName: 'portrait.png',
          fileSizeBytes: rgba.length,
          originalWidth: 60,
          originalHeight: 80,
          originalRgba: rgba,
          previewWidth: 60,
          previewHeight: 80,
          previewRgba: rgba,
          hasAlphaMask: false,
          initialCrop: PortraitCropFrame.fallback,
        ),
      );
    });

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: PhotoStudioPage(
            controller: studio,
            onGoToQueue: () {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Edit'), findsOneWidget);
    expect(find.text('Studio Preview'), findsOneWidget);
    expect(find.text('Sheet & Output'), findsOneWidget);
    expect(find.text('Remove BG'), findsOneWidget);

    // Open full-photo interactive crop dialog and adjust Left/Right + Zoom.
    await tester.tap(find.text('Crop & Position'));
    await tester.pumpAndSettle();
    expect(find.text('Crop & Position Passport Photo'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.chevron_right));
    await tester.tap(find.byIcon(Icons.zoom_in));
    await tester.pump();
    expect(find.textContaining('Zoom (1.10×)'), findsOneWidget);

    await tester.tap(find.text('Apply Crop'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump();
    for (var i = 0; i < 200 && studio.isRenderingPreview; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 25)),
      );
      await tester.pump();
    }
    expect(studio.isRenderingPreview, isFalse);
    await tester.pumpAndSettle();
    expect(studio.adjustments.zoom, closeTo(1.10, 0.01));

    // Open Studio Settings dialog where secondary options live.
    await tester.tap(find.byTooltip('Studio Settings').first);
    await tester.pumpAndSettle();
    expect(find.text('Clean hair & edge halo (Defringe)'), findsOneWidget);
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('preview_mode_printSheet')));
    await tester.pump();
    for (var i = 0; i < 200 && studio.isRenderingPreview; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 25)),
      );
      await tester.pump();
    }
    await tester.pumpAndSettle();
    expect(studio.previewMode, PhotoPreviewMode.printSheet);
  });

  testWidgets('shows clean minimal upload empty state and download option when model missing', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1366, 768));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final printerService = _TestPrinterService();
    final settings = SettingsController(
      store: MemoryLocalSettingsStore(),
      printerService: printerService,
    );
    await settings.initialize();
    final history = HistoryController(printerService: printerService);
    final queue = PrintQueueController(
      settingsController: settings,
      historyController: history,
      printEngine: _TestPrintEngine(),
      printerService: printerService,
    );
    final studio = PhotoStudioController(
      settingsController: settings,
      printQueueController: queue,
      backgroundRemovalEngine: _TestBgEngine(ready: false),
    );
    addTearDown(studio.dispose);
    await studio.initialize();

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: PhotoStudioPage(
            controller: studio,
            onGoToQueue: () {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Upload a portrait photo'), findsOneWidget);
    expect(find.text('Import Portrait'), findsOneWidget);
    expect(find.text('Download Model (~42 MB)'), findsOneWidget);
    // Sidebars are hidden in clean empty state until a portrait is uploaded.
    expect(find.text('Sheet & Output'), findsNothing);

    await tester.tap(find.text('Download Model (~42 MB)'));
    await tester.pumpAndSettle();

    expect(studio.engineStatus?.isReady, isTrue);
  });
}
