import 'package:flutter/foundation.dart';

import '../../printing/domain/print_service.dart';
import '../../printing/domain/print_submission_result.dart';
import '../domain/print_history_entry.dart';

/// Manages real local print dispatch history recorded during the session.
class HistoryController extends ChangeNotifier {
  HistoryController({PrinterDiscoveryService? printerService})
    : _printerService = printerService;

  final PrinterDiscoveryService? _printerService;
  final List<PrintHistoryEntry> _entries = [];

  List<PrintHistoryEntry> get entries => List.unmodifiable(_entries);

  int get acceptedCount => _entries
      .where((e) => e.outcome == PrintDispatchOutcome.spoolerAccepted)
      .length;

  int get totalPagesAccepted => _entries
      .where((e) => e.outcome == PrintDispatchOutcome.spoolerAccepted)
      .fold(0, (sum, e) => sum + (e.pagesSubmitted * e.copiesSubmitted));

  void recordEntry(PrintHistoryEntry entry) {
    _entries.insert(0, entry);
    notifyListeners();
  }

  Future<void> refreshSpoolerStatus(String entryId) async {
    final service = _printerService;
    if (service == null) {
      return;
    }
    final index = _entries.indexWhere((e) => e.id == entryId);
    if (index == -1) {
      return;
    }
    final entry = _entries[index];
    final jobId = entry.spoolerJobId;
    if (jobId == null || jobId <= 0) {
      return;
    }
    final lifecycle = await service.checkSpoolerJobStatus(
      printerName: entry.printerName,
      spoolerJobId: jobId,
    );
    _entries[index] = entry.copyWith(spoolerLifecycle: lifecycle);
    notifyListeners();
  }
}
