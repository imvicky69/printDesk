import 'dart:typed_data';

import 'print_job_config.dart';
import 'print_submission_result.dart';
import 'printer_device.dart';

/// Query interface for discovering Windows printers and inspecting spooler jobs.
abstract interface class PrinterDiscoveryService {
  Future<List<PrinterDevice>> listPrinters();

  Future<SpoolerJobLifecycle> checkSpoolerJobStatus({
    required String printerName,
    required int spoolerJobId,
  });
}

/// Engine interface for submitting printable pages directly to a printer.
abstract interface class PrintSpoolerEngine {
  Future<PrintSubmissionResult> submitDocument({
    required String documentName,
    required List<int> selectedZeroBasedPages,
    required Uint8List? pdfBytes,
    required Uint8List? imageBytes,
    required PrintJobConfig config,
    required PrinterDevice printer,
  });
}
