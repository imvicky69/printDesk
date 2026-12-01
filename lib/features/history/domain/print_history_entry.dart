import '../../printing/domain/print_job_config.dart';
import '../../printing/domain/print_submission_result.dart';

/// Local audit log entry recorded when a print job is dispatched to Windows.
class PrintHistoryEntry {
  const PrintHistoryEntry({
    required this.id,
    required this.timestamp,
    required this.fileName,
    required this.printerName,
    required this.pagesSubmitted,
    required this.copiesSubmitted,
    required this.paperCode,
    required this.colorOption,
    required this.outcome,
    this.spoolerJobId,
    this.spoolerLifecycle,
    this.errorMessage,
  });

  final String id;
  final DateTime timestamp;
  final String fileName;
  final String printerName;
  final int pagesSubmitted;
  final int copiesSubmitted;
  final String paperCode;
  final PrintColorOption colorOption;
  final PrintDispatchOutcome outcome;
  final int? spoolerJobId;
  final SpoolerJobLifecycle? spoolerLifecycle;
  final String? errorMessage;

  PrintHistoryEntry copyWith({
    SpoolerJobLifecycle? spoolerLifecycle,
  }) {
    return PrintHistoryEntry(
      id: id,
      timestamp: timestamp,
      fileName: fileName,
      printerName: printerName,
      pagesSubmitted: pagesSubmitted,
      copiesSubmitted: copiesSubmitted,
      paperCode: paperCode,
      colorOption: colorOption,
      outcome: outcome,
      spoolerJobId: spoolerJobId,
      spoolerLifecycle: spoolerLifecycle ?? this.spoolerLifecycle,
      errorMessage: errorMessage,
    );
  }
}
