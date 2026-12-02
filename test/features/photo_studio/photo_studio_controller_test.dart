import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:path/path.dart' as p;
import 'package:printdesk/features/history/presentation/history_controller.dart';
import 'package:printdesk/features/photo_studio/domain/background_removal_engine.dart';
import 'package:printdesk/features/photo_studio/domain/passport_presets.dart';
import 'package:printdesk/features/photo_studio/presentation/photo_studio_controller.dart';
import 'package:printdesk/features/print_queue/presentation/print_queue_controller.dart';
import 'package:printdesk/features/printing/data/local_settings_store.dart';
import 'package:printdesk/features/printing/domain/print_job_config.dart';
import 'package:printdesk/features/printing/domain/print_service.dart';
import 'package:printdesk/features/printing/domain/print_submission_result.dart';
import 'package:printdesk/features/printing/domain/printer_device.dart';
import 'package:printdesk/features/settings/presentation/settings_controller.dart';

class _FakePrinterService implements PrinterDiscoveryService {
  @override
  Future<List<PrinterDevice>> listPrinters() async => const [
    PrinterDevice(
      name: 'Studio Photo Printer',
      driverName: 'Epson Photo',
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

class _FakePrintEngine implements PrintSpoolerEngine {
  int submitCount = 0;

  @override
  Future<PrintSubmissionResult> submitDocument({
    required String documentName,
    required List<int> selectedZeroBasedPages,
    required Uint8List? pdfBytes,
    required Uint8List? imageBytes,
    required PrintJobConfig config,
    required PrinterDevice printer,
  }) async {
    submitCount++;
    return PrintSubmissionResult(
      outcome: PrintDispatchOutcome.spoolerAccepted,
      printerName: printer.name,
      pagesSubmitted: selectedZeroBasedPages.length,
      copiesSubmitted: config.copies,
      spoolerJobId: 300 + submitCount,
    );
  }
}

class _FakeBgEngine implements BackgroundRemovalEngine {
  _FakeBgEngine({required this.ready});

  bool ready;
  int calls = 0;
  int downloadCalls = 0;

  @override
  Future<BackgroundRemovalStatus> inspectStatus({
    String? configuredModelPath,
  }) async {
    if (!ready) {
      return const BackgroundRemovalStatus(
        availability: BackgroundRemovalAvailability.modelMissing,
        detail: 'Missing rmbg-1.4-q8.onnx',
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
    downloadCalls++;
    onProgress?.call(512, 1024);
    onProgress?.call(1024, 1024);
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
    calls++;
    final mask = Uint8List(width * height);
    for (var y = 0; y < height; y++) {
      for (var x = 0; x < width; x++) {
        final inside = x > width * 0.2 && x < width * 0.8 && y > height * 0.1;
        mask[y * width + x] = inside ? 255 : 0;
      }
    }
    return BackgroundRemovalResult(
      alphaMask: mask,
      width: width,
      height: height,
      elapsedMs: 12,
    );
  }

  @override
  Future<void> dispose() async {}
}

void main() {
  test('imports portrait, runs BG removal, exports 300 DPI PNG/PDF, and prints', () async {
    final tempDir = await Directory.systemTemp.createTemp('printdesk_psc_');
    addTearDown(() => tempDir.delete(recursive: true));

    final sample = img.Image(width: 90, height: 120, numChannels: 4);
    img.fill(sample, color: img.ColorRgba8(230, 230, 235, 255));
    img.fillRect(
      sample,
      x1: 25,
      y1: 18,
      x2: 65,
      y2: 115,
      color: img.ColorRgba8(170, 120, 95, 255),
    );
    final srcPath = p.join(tempDir.path, 'customer.png');
    await File(srcPath).writeAsBytes(img.encodePng(sample));

    final printerService = _FakePrinterService();
    final printEngine = _FakePrintEngine();
    final settings = SettingsController(
      store: MemoryLocalSettingsStore(),
      printerService: printerService,
    );
    await settings.initialize();
    final history = HistoryController(printerService: printerService);
    final queue = PrintQueueController(
      settingsController: settings,
      historyController: history,
      printEngine: printEngine,
      printerService: printerService,
    );

    final bgEngine = _FakeBgEngine(ready: false);
    final studio = PhotoStudioController(
      settingsController: settings,
      printQueueController: queue,
      backgroundRemovalEngine: bgEngine,
    );
    addTearDown(studio.dispose);

    await studio.initialize();
    await studio.importPortraitFile(srcPath);
    expect(studio.hasPortrait, isTrue);

    // Honest missing-model guard: does not fake background removal.
    await studio.removeBackground();
    expect(bgEngine.calls, 0);
    expect(studio.hasCutout, isFalse);
    expect(studio.statusError, contains('Missing rmbg-1.4-q8.onnx'));

    // Direct model download transitions engine to ready and persists path.
    await studio.downloadOfflineModel();
    expect(bgEngine.downloadCalls, 1);
    expect(studio.engineStatus?.isReady, isTrue);
    expect(settings.rmbgModelPath, 'C:/models/rmbg-1.4-q8.onnx');

    // Run real cutout + backdrop replacement.
    await studio.removeBackground();
    expect(bgEngine.calls, 1);
    expect(studio.hasCutout, isTrue);

    studio.setBackgroundColor(const Color(0xFFE4EFFA));
    studio.setCustomPhotoSize(widthMm: 35, heightMm: 45);
    studio.setSheetPreset('4x6');
    studio.setRequestedCount(8);

    // Export 300 DPI PNG and PDF
    final exportedPng = await studio.exportSheet(
      format: PhotoExportFormat.png,
      outputPath: p.join(tempDir.path, 'out.png'),
    );
    expect(File(exportedPng.first).existsSync(), isTrue);

    final exportedPdf = await studio.exportSheet(
      format: PhotoExportFormat.pdf,
      outputPath: p.join(tempDir.path, 'out.pdf'),
    );
    expect(File(exportedPdf.first).existsSync(), isTrue);

    // Print Sheet Directly reuses PrintQueueController + Win32PrintEngine.
    final printFeedback = await studio.printSheetDirectly();
    expect(printFeedback.status, PrintRequestStatus.submitted);
    expect(printEngine.submitCount, 1);
    expect(queue.jobs.length, 1);
    expect(history.acceptedCount, 1);
  });
}

