import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:printdesk/core/theme/app_theme.dart';
import 'package:printdesk/features/history/presentation/history_controller.dart';
import 'package:printdesk/features/print_queue/domain/print_job.dart';
import 'package:printdesk/features/print_queue/presentation/print_queue_controller.dart';
import 'package:printdesk/features/print_queue/presentation/print_queue_page.dart';
import 'package:printdesk/features/printing/data/local_settings_store.dart';
import 'package:printdesk/features/printing/data/print_layout_renderer.dart';
import 'package:printdesk/features/printing/domain/print_job_config.dart';
import 'package:printdesk/features/printing/domain/print_service.dart';
import 'package:printdesk/features/printing/domain/print_submission_result.dart';
import 'package:printdesk/features/printing/domain/printer_device.dart';
import 'package:printdesk/features/settings/presentation/settings_controller.dart';

class _TestPrinterService implements PrinterDiscoveryService {
  @override
  Future<List<PrinterDevice>> listPrinters() async => const [
    PrinterDevice(
      name: 'Canon Shop Color',
      driverName: 'Canon Inkjet',
      portName: 'USB001',
      isSystemDefault: true,
      availability: PrinterAvailability.ready,
      capabilities: PrinterCapabilities(
        supportedPaperSizes: PaperSizeOption.standardDefaults,
        supportsColor: true,
        supportsDuplex: true,
        maxCopies: 1,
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
  int submitted = 0;

  @override
  Future<PrintSubmissionResult> submitDocument({
    required String documentName,
    required List<int> selectedZeroBasedPages,
    required Uint8List? pdfBytes,
    required Uint8List? imageBytes,
    required PrintJobConfig config,
    required PrinterDevice printer,
  }) async {
    submitted++;
    return PrintSubmissionResult(
      outcome: PrintDispatchOutcome.spoolerAccepted,
      printerName: printer.name,
      pagesSubmitted: selectedZeroBasedPages.length,
      copiesSubmitted: config.copies,
      spoolerJobId: 77,
    );
  }
}

void main() {
  testWidgets('split-panel preview and config allow direct print and repeat guard', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1366, 768));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final printerService = _TestPrinterService();
    final printEngine = _TestPrintEngine();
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

    final sample = img.Image(width: 48, height: 64);
    img.fill(sample, color: img.ColorRgba8(37, 99, 235, 255));
    final pngBytes = Uint8List.fromList(img.encodePng(sample));

    String? finishedCloudJobId;
    queue.onFinishCloudJob = (cloudId) async {
      finishedCloudJobId = cloudId;
      return true;
    };

    queue.addPreparedJob(
      PrintJob(
        id: 'JOB-0001',
        fileName: 'id_scan.png',
        filePath: 'C:/temp/id_scan.png',
        format: DocumentSourceFormat.png,
        fileSizeBytes: pngBytes.length,
        pageCount: 1,
        thumbnailPng: pngBytes,
        pdfBytes: null,
        imageBytes: pngBytes,
        config: settings.buildDefaultJobConfig(),
        status: PrintJobStatus.queued,
        createdAt: DateTime.now(),
        cloudJobId: 'job_cloud_99',
      ),
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: PrintQueuePage(
            controller: queue,
            settingsController: settings,
            onOpenSettings: () {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('id_scan.png'), findsWidgets);
    expect(find.text('Print Preview'), findsOneWidget);
    expect(find.text('Print Configuration'), findsOneWidget);

    // Quick rotate button updates job config without moving/zooming preview.
    await tester.tap(find.text('+90°'));
    await tester.pumpAndSettle();
    expect(queue.selectedJob!.config.rotationQuarterTurns, 1);

    // Switch to Customize tab inside config panel.
    await tester.tap(find.textContaining('Customize'));
    await tester.pumpAndSettle();
    expect(find.text('PAGE ROTATION'), findsOneWidget);
    expect(find.text('Crisp Scan'), findsOneWidget);
    await tester.tap(find.text('Setup'));
    await tester.pumpAndSettle();

    // Increase copies from 1 -> 2 even when printer DC_COPIES == 1.
    await tester.tap(find.byIcon(Icons.add).last);
    await tester.pumpAndSettle();
    expect(queue.selectedJob!.config.copies, 2);
    // Decrement back to 1 before repeat-print check.
    await tester.tap(find.byIcon(Icons.remove).last);
    await tester.pumpAndSettle();
    expect(queue.selectedJob!.config.copies, 1);

    final printBtn = find.text('Print 1 Page(s) × 1');
    expect(printBtn, findsOneWidget);
    await tester.ensureVisible(printBtn);
    await tester.tap(printBtn);
    await tester.pumpAndSettle();

    expect(printEngine.submitted, 1);
    expect(find.text('Spooler Accepted • Job #77'), findsOneWidget);

    // Let the transient feedback snackbar dismiss cleanly before tapping Print Again.
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();

    // Repeat click triggers duplicate confirmation dialog instead of blind reprint.
    final printAgainBtn = find.text('Print Again');
    await tester.ensureVisible(printAgainBtn);
    await tester.tap(printAgainBtn);
    await tester.pumpAndSettle();
    expect(find.text('Confirm Repeat Print'), findsOneWidget);

    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(printEngine.submitted, 1);

    // Finish Job clears from queue and purges cloud R2 via callback.
    await tester.tap(find.text('Finish Job'));
    await tester.pumpAndSettle();
    expect(finishedCloudJobId, 'job_cloud_99');
    expect(queue.jobs, isEmpty);
  });
}
