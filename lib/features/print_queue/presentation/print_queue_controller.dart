import 'dart:io';

import 'package:flutter/foundation.dart';

import '../../history/domain/print_history_entry.dart';
import '../../history/presentation/history_controller.dart';
import '../../printing/data/page_range_parser.dart';
import '../../printing/data/print_layout_renderer.dart';
import '../../printing/domain/print_job_config.dart';
import '../../printing/domain/print_service.dart';
import '../../printing/domain/print_submission_result.dart';
import '../../printing/domain/printer_device.dart';
import '../../settings/presentation/settings_controller.dart';
import '../domain/print_job.dart';

enum PrintRequestStatus {
  submitted,
  failed,
  invalidConfiguration,
  printerUnavailable,
  alreadySending,
  requiresDuplicateConfirmation,
}

class PrintRequestFeedback {
  const PrintRequestFeedback({
    required this.status,
    required this.message,
    this.submissionResult,
  });

  final PrintRequestStatus status;
  final String message;
  final PrintSubmissionResult? submissionResult;
}

/// Manages local file intake, print configuration, preview state, and direct
/// Windows print submission.
class PrintQueueController extends ChangeNotifier {
  PrintQueueController({
    required SettingsController settingsController,
    required HistoryController historyController,
    required PrintSpoolerEngine printEngine,
    PrinterDiscoveryService? printerService,
    PrintLayoutRenderer? renderer,
  }) : _settingsController = settingsController,
       _historyController = historyController,
       _printEngine = printEngine,
       _printerService = printerService,
       _renderer = renderer ?? const PrintLayoutRenderer();

  final SettingsController _settingsController;
  final HistoryController _historyController;
  final PrintSpoolerEngine _printEngine;
  final PrinterDiscoveryService? _printerService;
  final PrintLayoutRenderer _renderer;

  final List<PrintJob> _jobs = [];
  PrintQueueFilter _activeFilter = PrintQueueFilter.all;
  String _searchQuery = '';
  String? _selectedJobId;
  bool _isImporting = false;
  String? _lastImportMessage;
  int _nextIdCounter = 1;
  Future<bool> Function(String cloudJobId)? onFinishCloudJob;

  List<PrintJob> get jobs => List.unmodifiable(_jobs);
  PrintQueueFilter get activeFilter => _activeFilter;
  String get searchQuery => _searchQuery;
  String? get selectedJobId => _selectedJobId;
  bool get isImporting => _isImporting;
  String? get lastImportMessage => _lastImportMessage;

  int get pendingCount => _jobs
      .where(
        (j) =>
            j.status == PrintJobStatus.queued ||
            j.status == PrintJobStatus.printing ||
            j.status == PrintJobStatus.failed,
      )
      .length;

  int countForFilter(PrintQueueFilter filter) {
    return switch (filter) {
      PrintQueueFilter.all => _jobs.length,
      PrintQueueFilter.queued =>
        _jobs
            .where(
              (j) =>
                  j.status == PrintJobStatus.queued ||
                  j.status == PrintJobStatus.printing,
            )
            .length,
      PrintQueueFilter.accepted =>
        _jobs
            .where((j) => j.status == PrintJobStatus.spoolerAccepted)
            .length,
      PrintQueueFilter.failed =>
        _jobs.where((j) => j.status == PrintJobStatus.failed).length,
    };
  }

  List<PrintJob> get filteredJobs {
    final normalizedQuery = _searchQuery.trim().toLowerCase();
    return _jobs.where((job) {
      final matchesFilter = switch (_activeFilter) {
        PrintQueueFilter.all => true,
        PrintQueueFilter.queued =>
          job.status == PrintJobStatus.queued ||
              job.status == PrintJobStatus.printing,
        PrintQueueFilter.accepted =>
          job.status == PrintJobStatus.spoolerAccepted,
        PrintQueueFilter.failed => job.status == PrintJobStatus.failed,
      };
      if (!matchesFilter) {
        return false;
      }
      if (normalizedQuery.isEmpty) {
        return true;
      }
      return job.fileName.toLowerCase().contains(normalizedQuery) ||
          job.displayFileName.toLowerCase().contains(normalizedQuery) ||
          (job.counterToken?.toLowerCase().contains(normalizedQuery) ?? false) ||
          job.id.toLowerCase().contains(normalizedQuery);
    }).toList(growable: false);
  }

  PrintJob? get selectedJob {
    if (_selectedJobId == null) {
      return null;
    }
    for (final job in _jobs) {
      if (job.id == _selectedJobId) {
        return job;
      }
    }
    return null;
  }

  void setFilter(PrintQueueFilter filter) {
    if (_activeFilter == filter) {
      return;
    }
    _activeFilter = filter;
    notifyListeners();
  }

  void setSearchQuery(String query) {
    if (_searchQuery == query) {
      return;
    }
    _searchQuery = query;
    notifyListeners();
  }

  void selectJob(String? jobId) {
    if (_selectedJobId == jobId) {
      return;
    }
    _selectedJobId = jobId;
    notifyListeners();
  }

  void clearImportMessage() {
    if (_lastImportMessage == null) {
      return;
    }
    _lastImportMessage = null;
    notifyListeners();
  }

  Future<void> importFiles(
    List<String> filePaths, {
    Map<String, String>? cloudJobIdsByPath,
  }) async {
    if (filePaths.isEmpty) {
      return;
    }
    _isImporting = true;
    _lastImportMessage = null;
    notifyListeners();

    final errors = <String>[];
    var addedCount = 0;
    String? firstAddedId;

    for (final path in filePaths) {
      try {
        final inspected = await _renderer.inspectFile(path);
        final id = 'JOB-${_nextIdCounter.toString().padLeft(4, '0')}';
        _nextIdCounter++;

        final defaultConfig = _settingsController.buildDefaultJobConfig();
        final job = PrintJob(
          id: id,
          fileName: inspected.fileName,
          filePath: inspected.filePath,
          format: inspected.format,
          fileSizeBytes: inspected.fileSizeBytes,
          pageCount: inspected.pageCount,
          thumbnailPng: inspected.thumbnailPng,
          pdfBytes: inspected.pdfBytes,
          imageBytes: inspected.imageBytes,
          config: defaultConfig,
          status: PrintJobStatus.queued,
          createdAt: DateTime.now(),
          cloudJobId: cloudJobIdsByPath?[path],
        );
        _jobs.add(job);
        firstAddedId ??= job.id;
        addedCount++;
      } catch (error) {
        errors.add(error.toString());
      }
    }

    if (firstAddedId != null) {
      _selectedJobId = firstAddedId;
    }

    if (errors.isNotEmpty) {
      _lastImportMessage = addedCount > 0
          ? 'Imported $addedCount file(s). Skipped ${errors.length}: ${errors.first}'
          : errors.first;
    } else if (addedCount > 0) {
      _lastImportMessage = null;
    }

    _isImporting = false;
    notifyListeners();
  }

  /// Enqueues an already-rendered PDF (e.g. from Photo Studio) without
  /// re-rasterizing through platform channels.
  void enqueueGeneratedPdf({
    required String filePath,
    required String fileName,
    required Uint8List pdfBytes,
    required int pageCount,
    Uint8List? thumbnailPng,
    PaperSizeOption? preferredPaper,
  }) {
    final id = 'JOB-${_nextIdCounter.toString().padLeft(4, '0')}';
    _nextIdCounter++;

    final defaultConfig = _settingsController.buildDefaultJobConfig();
    final config = preferredPaper != null
        ? defaultConfig.copyWith(paperSize: preferredPaper)
        : defaultConfig;

    final job = PrintJob(
      id: id,
      fileName: fileName,
      filePath: filePath,
      format: DocumentSourceFormat.pdf,
      fileSizeBytes: pdfBytes.length,
      pageCount: pageCount,
      thumbnailPng: thumbnailPng,
      pdfBytes: pdfBytes,
      imageBytes: null,
      config: config,
      status: PrintJobStatus.queued,
      createdAt: DateTime.now(),
    );
    _jobs.add(job);
    _selectedJobId = job.id;
    notifyListeners();
  }

  @visibleForTesting
  void addPreparedJob(PrintJob job) {
    _jobs.add(job);
    _selectedJobId ??= job.id;
    notifyListeners();
  }

  void updateJobConfig(String jobId, PrintJobConfig updatedConfig) {
    final index = _jobs.indexWhere((j) => j.id == jobId);
    if (index == -1) {
      return;
    }
    final targetPrinter = _settingsController.findPrinterByName(
      updatedConfig.printerName,
    );
    final constrained = updatedConfig.constrainTo(targetPrinter);
    _jobs[index] = _jobs[index].copyWith(config: constrained);
    notifyListeners();
  }

  bool removeJob(String jobId) {
    final index = _jobs.indexWhere((j) => j.id == jobId);
    if (index == -1) {
      return false;
    }
    if (_jobs[index].status == PrintJobStatus.printing) {
      return false;
    }
    _jobs.removeAt(index);
    if (_selectedJobId == jobId) {
      if (_jobs.isEmpty) {
        _selectedJobId = null;
      } else {
        final nextIndex = index < _jobs.length ? index : _jobs.length - 1;
        _selectedJobId = _jobs[nextIndex].id;
      }
    }
    notifyListeners();
    return true;
  }

  /// Finishes a printed job: removes it from active queue, cleans up local
  /// cloud-intake temp files, and purges R2 files (while preserving Firestore
  /// history) once all items from that cloud batch are finished.
  Future<String> finishJob(String jobId) async {
    final index = _jobs.indexWhere((j) => j.id == jobId);
    if (index == -1) {
      return 'Job not found.';
    }
    final job = _jobs[index];
    if (job.status == PrintJobStatus.printing) {
      return 'Cannot finish while job is actively sending to spooler.';
    }

    final cloudJobId = job.cloudJobId;
    final filePath = job.filePath;
    removeJob(jobId);

    if (filePath.contains('printdesk_cloud_intake')) {
      try {
        final f = File(filePath);
        if (await f.exists()) {
          await f.delete();
        }
      } catch (_) {}
    }

    if (cloudJobId != null && cloudJobId.isNotEmpty) {
      final hasMoreFromSameBatch = _jobs.any((j) => j.cloudJobId == cloudJobId);
      if (!hasMoreFromSameBatch && onFinishCloudJob != null) {
        final purged = await onFinishCloudJob!(cloudJobId);
        return purged
            ? 'Job finished • File deleted from R2 (record kept in Firestore).'
            : 'Job finished locally (cloud cleanup retryable later).';
      }
    }

    return 'Job finished and cleared from queue.';
  }

  PageRangeResult validatePageRange(PrintJob job) {
    return PageRangeParser.parse(
      input: job.config.pageRangeText,
      totalPages: job.pageCount,
    );
  }

  PrinterDevice? resolvePrinterForJob(PrintJob job) {
    return _settingsController.findPrinterByName(job.config.printerName) ??
        _settingsController.effectiveDefaultPrinter;
  }

  Future<PrintRequestFeedback> printJob(
    String jobId, {
    bool confirmDuplicate = false,
  }) async {
    final index = _jobs.indexWhere((j) => j.id == jobId);
    if (index == -1) {
      return const PrintRequestFeedback(
        status: PrintRequestStatus.invalidConfiguration,
        message: 'Print job could not be found in the queue.',
      );
    }

    final current = _jobs[index];

    if (current.status == PrintJobStatus.printing) {
      return const PrintRequestFeedback(
        status: PrintRequestStatus.alreadySending,
        message: 'This job is already being sent to the Windows spooler.',
      );
    }

    if (current.status == PrintJobStatus.spoolerAccepted && !confirmDuplicate) {
      final jobLabel = current.spoolerJobId != null
          ? ' (Spooler Job #${current.spoolerJobId})'
          : '';
      return PrintRequestFeedback(
        status: PrintRequestStatus.requiresDuplicateConfirmation,
        message:
            '"${current.fileName}" was already accepted by the Windows print spooler$jobLabel. Submit another copy?',
      );
    }

    final pageRange = validatePageRange(current);
    if (!pageRange.isValid) {
      return PrintRequestFeedback(
        status: PrintRequestStatus.invalidConfiguration,
        message: pageRange.errorMessage ?? 'Invalid page range.',
      );
    }

    final printer = resolvePrinterForJob(current);
    if (printer == null) {
      return const PrintRequestFeedback(
        status: PrintRequestStatus.printerUnavailable,
        message: 'No Windows printer is installed or selected.',
      );
    }

    if (!printer.availability.canAcceptJobs) {
      final reason =
          printer.statusDetail ??
          'Printer "${printer.name}" is ${printer.availability.label.toLowerCase()}.';
      _jobs[index] = current.copyWith(
        status: PrintJobStatus.failed,
        lastError: reason,
      );
      notifyListeners();
      return PrintRequestFeedback(
        status: PrintRequestStatus.printerUnavailable,
        message: reason,
      );
    }

    final constrainedConfig = current.config.constrainTo(printer);
    _jobs[index] = current.copyWith(
      config: constrainedConfig,
      status: PrintJobStatus.printing,
      clearLastError: true,
    );
    notifyListeners();

    final result = await _printEngine.submitDocument(
      documentName: current.fileName,
      selectedZeroBasedPages: pageRange.zeroBasedPages,
      pdfBytes: current.pdfBytes,
      imageBytes: current.imageBytes,
      config: constrainedConfig,
      printer: printer,
    );

    final updatedIndex = _jobs.indexWhere((j) => j.id == jobId);
    if (updatedIndex == -1) {
      return PrintRequestFeedback(
        status: result.isAccepted
            ? PrintRequestStatus.submitted
            : PrintRequestStatus.failed,
        message: result.errorMessage ?? 'Job removed after dispatch.',
        submissionResult: result,
      );
    }

    final latest = _jobs[updatedIndex];
    final now = DateTime.now();

    if (result.isAccepted) {
      _jobs[updatedIndex] = latest.copyWith(
        status: PrintJobStatus.spoolerAccepted,
        spoolerJobId: result.spoolerJobId,
        spoolerLifecycle: SpoolerJobLifecycle.spooling,
        clearLastError: true,
        lastSubmittedAt: now,
        printAttempts: latest.printAttempts + 1,
      );
      _historyController.recordEntry(
        PrintHistoryEntry(
          id: '${latest.id}-${now.microsecondsSinceEpoch}',
          timestamp: now,
          fileName: latest.fileName,
          printerName: result.printerName,
          pagesSubmitted: result.pagesSubmitted,
          copiesSubmitted: result.copiesSubmitted,
          paperCode: constrainedConfig.paperSize.shortCode,
          colorOption: constrainedConfig.colorOption,
          outcome: result.outcome,
          spoolerJobId: result.spoolerJobId,
          spoolerLifecycle: SpoolerJobLifecycle.spooling,
        ),
      );
      notifyListeners();
      return PrintRequestFeedback(
        status: PrintRequestStatus.submitted,
        message:
            'Accepted by Windows spooler (Job #${result.spoolerJobId ?? '—'}) on "${result.printerName}".',
        submissionResult: result,
      );
    }

    final errorMessage =
        result.errorMessage ?? 'Printer submission failed.';
    _jobs[updatedIndex] = latest.copyWith(
      status: PrintJobStatus.failed,
      lastError: errorMessage,
      lastSubmittedAt: now,
      printAttempts: latest.printAttempts + 1,
    );
    _historyController.recordEntry(
      PrintHistoryEntry(
        id: '${latest.id}-${now.microsecondsSinceEpoch}',
        timestamp: now,
        fileName: latest.fileName,
        printerName: result.printerName,
        pagesSubmitted: pageRange.zeroBasedPages.length,
        copiesSubmitted: constrainedConfig.copies,
        paperCode: constrainedConfig.paperSize.shortCode,
        colorOption: constrainedConfig.colorOption,
        outcome: result.outcome,
        spoolerJobId: result.spoolerJobId,
        errorMessage: errorMessage,
      ),
    );
    notifyListeners();
    return PrintRequestFeedback(
      status: PrintRequestStatus.failed,
      message: errorMessage,
      submissionResult: result,
    );
  }

  Future<void> refreshJobSpoolerStatus(String jobId) async {
    final service = _printerService;
    if (service == null) {
      return;
    }
    final index = _jobs.indexWhere((j) => j.id == jobId);
    if (index == -1) {
      return;
    }
    final job = _jobs[index];
    final spoolerJobId = job.spoolerJobId;
    final printerName = job.config.printerName;
    if (spoolerJobId == null || printerName == null) {
      return;
    }
    final lifecycle = await service.checkSpoolerJobStatus(
      printerName: printerName,
      spoolerJobId: spoolerJobId,
    );
    final currentIndex = _jobs.indexWhere((j) => j.id == jobId);
    if (currentIndex != -1) {
      _jobs[currentIndex] = _jobs[currentIndex].copyWith(
        spoolerLifecycle: lifecycle,
      );
      notifyListeners();
    }
  }
}
