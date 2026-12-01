/// Result of submitting a print job to the Windows Print Spooler.
///
/// Explicitly distinguishes between Windows Spooler acceptance (`StartDocW` +
/// `EndDoc` succeeded) and physical output confirmation, which Windows GDI
/// drivers generally do not guarantee.
enum PrintDispatchOutcome {
  spoolerAccepted,
  submissionFailed,
  rejectedDuplicate,
  rejectedUnavailablePrinter,
}

enum SpoolerJobLifecycle {
  unknown('Status unknown'),
  spooling('Spooling in Windows queue'),
  printing('Sending to printer'),
  error('Spooler error'),
  offline('Printer offline in spooler'),
  paperOut('Out of paper'),
  clearedFromSpooler('Left spooler (physical output unconfirmed)');

  const SpoolerJobLifecycle(this.label);

  final String label;
}

class PrintSubmissionResult {
  const PrintSubmissionResult({
    required this.outcome,
    required this.printerName,
    required this.pagesSubmitted,
    required this.copiesSubmitted,
    this.spoolerJobId,
    this.errorMessage,
    this.physicalCompletionConfirmed = false,
  });

  final PrintDispatchOutcome outcome;
  final String printerName;
  final int pagesSubmitted;
  final int copiesSubmitted;
  final int? spoolerJobId;
  final String? errorMessage;

  /// Windows GDI `EndDoc` only confirms spooler acceptance; physical delivery
  /// depends on driver/hardware bidirectional support.
  final bool physicalCompletionConfirmed;

  bool get isAccepted => outcome == PrintDispatchOutcome.spoolerAccepted;
}
