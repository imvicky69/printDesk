import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:path/path.dart' as p;
import 'package:printdesk/features/history/presentation/history_controller.dart';
import 'package:printdesk/features/print_queue/domain/print_job.dart';
import 'package:printdesk/features/print_queue/presentation/print_queue_controller.dart';
import 'package:printdesk/features/printing/data/local_settings_store.dart';
import 'package:printdesk/features/printing/data/print_layout_renderer.dart';
import 'package:printdesk/features/printing/domain/print_job_config.dart';
import 'package:printdesk/features/printing/domain/print_service.dart';
import 'package:printdesk/features/printing/domain/print_submission_result.dart';
import 'package:printdesk/features/printing/domain/printer_device.dart';
import 'package:printdesk/features/settings/presentation/settings_controller.dart';

class _FakePrinterService implements PrinterDiscoveryService {
  _FakePrinterService(this.devices);

  List<PrinterDevice> devices;

  @override
  Future<List<PrinterDevice>> listPrinters() async => devices;

  @override
  Future<SpoolerJobLifecycle> checkSpoolerJobStatus({
    required String printerName,
    required int spoolerJobId,
  }) async => SpoolerJobLifecycle.clearedFromSpooler;
}

class _FakePrintEngine implements PrintSpoolerEngine {
  int callCount = 0;
  bool shouldFail = false;
  Completer<PrintSubmissionResult>? pendingCompleter;
  PrintJobConfig? lastConfig;
  List<int>? lastPages;

  @override
  Future<PrintSubmissionResult> submitDocument({
    required String documentName,
    required List<int> selectedZeroBasedPages,
    required Uint8List? pdfBytes,
    required Uint8List? imageBytes,
    required PrintJobConfig config,
    required PrinterDevice printer,
  }) async {
    callCount++;
    lastConfig = config;
    lastPages = selectedZeroBasedPages;
    if (pendingCompleter != null) {
      return pendingCompleter!.future;
    }
    if (shouldFail) {
      return PrintSubmissionResult(
        outcome: PrintDispatchOutcome.submissionFailed,
        printerName: printer.name,
        pagesSubmitted: 0,
        copiesSubmitted: 0,
        errorMessage: 'Simulated Win32 spooler failure',
      );
    }
    return PrintSubmissionResult(
      outcome: PrintDispatchOutcome.spoolerAccepted,
      printerName: printer.name,
      pagesSubmitted: selectedZeroBasedPages.length,
      copiesSubmitted: config.copies,
      spoolerJobId: 100 + callCount,
    );
  }
}

const _monoPrinter = PrinterDevice(
  name: 'HP Laser Mono',
  driverName: 'HP PCL6',
  portName: 'USB001',
  isSystemDefault: true,
  availability: PrinterAvailability.ready,
  capabilities: PrinterCapabilities(
    supportedPaperSizes: [PaperSizeOption.a4, PaperSizeOption.letter],
    supportsColor: false,
    supportsDuplex: false,
    maxCopies: 10,
  ),
);

const _offlinePrinter = PrinterDevice(
  name: 'Canon Offline',
  driverName: 'Canon Generic',
  portName: 'WSD-1',
  isSystemDefault: false,
  availability: PrinterAvailability.offline,
  statusDetail: 'Printer is offline',
  capabilities: PrinterCapabilities.fallback,
);

void main() {
  test('persists default printer and constrains capabilities', () async {
    final tempDir = await Directory.systemTemp.createTemp('printdesk_cfg_');
    addTearDown(() => tempDir.delete(recursive: true));

    final store = FileLocalSettingsStore(overrideDirectoryPath: tempDir.path);
    final printerService = _FakePrinterService([_monoPrinter, _offlinePrinter]);

    final settings = SettingsController(
      store: store,
      printerService: printerService,
    );
    await settings.initialize();
    await settings.setDefaultPrinter('HP Laser Mono');
    settings.updateDefaultColorMode('Color');
    settings.updateDuplexDefault(true);

    // Reload into a fresh controller to verify offline file persistence.
    final reloaded = SettingsController(
      store: store,
      printerService: printerService,
    );
    await reloaded.initialize();

    expect(reloaded.savedDefaultPrinterName, 'HP Laser Mono');
    expect(reloaded.effectiveDefaultPrinter?.name, 'HP Laser Mono');

    final defaultConfig = reloaded.buildDefaultJobConfig();
    // Monochrome, simplex printer forces color -> grayscale & duplex -> simplex.
    expect(defaultConfig.colorOption, PrintColorOption.grayscale);
    expect(defaultConfig.duplexMode, PrintDuplexMode.simplex);
  });

  test('imports files, prints directly, prevents duplicates, and handles retries', () async {
    final tempDir = await Directory.systemTemp.createTemp('printdesk_queue_');
    addTearDown(() => tempDir.delete(recursive: true));

    final image = img.Image(width: 40, height: 40);
    img.fill(image, color: img.ColorRgba8(0, 100, 200, 255));
    final pngPath = p.join(tempDir.path, 'flyer.png');
    final badPath = p.join(tempDir.path, 'notes.txt');
    await File(pngPath).writeAsBytes(img.encodePng(image));
    await File(badPath).writeAsString('not printable');

    final printerService = _FakePrinterService([_monoPrinter, _offlinePrinter]);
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

    await queue.importFiles([pngPath, badPath]);

    expect(queue.jobs.length, 1);
    expect(queue.jobs.first.fileName, 'flyer.png');
    expect(queue.lastImportMessage, contains('Imported 1 file(s)'));

    final jobId = queue.jobs.first.id;

    // 1) Submission failure & retry
    printEngine.shouldFail = true;
    final failFeedback = await queue.printJob(jobId);
    expect(failFeedback.status, PrintRequestStatus.failed);
    expect(queue.jobs.first.status, PrintJobStatus.failed);
    expect(history.entries.length, 1);
    expect(history.acceptedCount, 0);

    // 2) Retry succeeds and transitions to spoolerAccepted
    printEngine.shouldFail = false;
    final okFeedback = await queue.printJob(jobId);
    expect(okFeedback.status, PrintRequestStatus.submitted);
    expect(queue.jobs.first.status, PrintJobStatus.spoolerAccepted);
    expect(queue.jobs.first.spoolerJobId, 102);
    expect(history.acceptedCount, 1);

    // 3) Duplicate print prevention blocks accidental repeat without confirmation
    final dupBlocked = await queue.printJob(jobId);
    expect(
      dupBlocked.status,
      PrintRequestStatus.requiresDuplicateConfirmation,
    );
    expect(printEngine.callCount, 2);

    // 4) Confirmed repeat succeeds
    final dupConfirmed = await queue.printJob(jobId, confirmDuplicate: true);
    expect(dupConfirmed.status, PrintRequestStatus.submitted);
    expect(printEngine.callCount, 3);
  });

  test('blocks concurrent dispatch while job is sending and handles offline printer', () async {
    final printerService = _FakePrinterService([_monoPrinter, _offlinePrinter]);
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

    final image = img.Image(width: 20, height: 20);
    final pngBytes = Uint8List.fromList(img.encodePng(image));
    queue.addPreparedJob(
      PrintJob(
        id: 'JOB-0001',
        fileName: 'receipt.png',
        filePath: 'C:/temp/receipt.png',
        format: DocumentSourceFormat.png,
        fileSizeBytes: pngBytes.length,
        pageCount: 1,
        thumbnailPng: pngBytes,
        pdfBytes: null,
        imageBytes: pngBytes,
        config: settings.buildDefaultJobConfig(),
        status: PrintJobStatus.queued,
        createdAt: DateTime.now(),
      ),
    );

    // Offline printer must be rejected gracefully before spooling.
    queue.updateJobConfig(
      'JOB-0001',
      queue.jobs.first.config.copyWith(printerName: _offlinePrinter.name),
    );
    final offlineResult = await queue.printJob('JOB-0001');
    expect(offlineResult.status, PrintRequestStatus.printerUnavailable);
    expect(queue.jobs.first.status, PrintJobStatus.failed);
    expect(printEngine.callCount, 0);

    // Switch back to ready printer and test concurrent in-flight lock.
    queue.updateJobConfig(
      'JOB-0001',
      queue.jobs.first.config.copyWith(printerName: _monoPrinter.name),
    );
    final completer = Completer<PrintSubmissionResult>();
    printEngine.pendingCompleter = completer;

    final firstCall = queue.printJob('JOB-0001');
    await Future<void>.delayed(Duration.zero);
    expect(queue.jobs.first.status, PrintJobStatus.printing);

    final secondCall = await queue.printJob('JOB-0001');
    expect(secondCall.status, PrintRequestStatus.alreadySending);
    expect(queue.removeJob('JOB-0001'), isFalse);

    completer.complete(
      const PrintSubmissionResult(
        outcome: PrintDispatchOutcome.spoolerAccepted,
        printerName: 'HP Laser Mono',
        pagesSubmitted: 1,
        copiesSubmitted: 1,
        spoolerJobId: 205,
      ),
    );
    final completed = await firstCall;
    expect(completed.status, PrintRequestStatus.submitted);
    expect(queue.jobs.first.status, PrintJobStatus.spoolerAccepted);
  });
}
