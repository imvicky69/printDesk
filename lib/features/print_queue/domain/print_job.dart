import 'dart:typed_data';

import '../../printing/data/print_layout_renderer.dart';
import '../../printing/domain/print_job_config.dart';
import '../../printing/domain/print_submission_result.dart';

/// Lifecycle states for a queued document inside PrintDesk.
enum PrintJobStatus {
  queued('Queued'),
  printing('Sending'),
  spoolerAccepted('Spooler Accepted'),
  failed('Failed');

  const PrintJobStatus(this.label);

  final String label;
}

enum PrintQueueFilter {
  all('All'),
  queued('Queued'),
  accepted('Accepted'),
  failed('Failed');

  const PrintQueueFilter(this.label);

  final String label;
}

class PrintJob {
  const PrintJob({
    required this.id,
    required this.fileName,
    required this.filePath,
    required this.format,
    required this.fileSizeBytes,
    required this.pageCount,
    required this.thumbnailPng,
    required this.pdfBytes,
    required this.imageBytes,
    required this.config,
    required this.status,
    required this.createdAt,
    this.spoolerJobId,
    this.spoolerLifecycle,
    this.lastError,
    this.lastSubmittedAt,
    this.printAttempts = 0,
    this.cloudJobId,
  });

  static final RegExp _cloudPrefixRegex = RegExp(
    r'^(\d{1,4})_(\d{10,16})_(.+)$',
  );

  final String id;
  final String fileName;
  final String filePath;
  final DocumentSourceFormat format;
  final int fileSizeBytes;
  final int pageCount;
  final Uint8List? thumbnailPng;
  final Uint8List? pdfBytes;
  final Uint8List? imageBytes;
  final PrintJobConfig config;
  final PrintJobStatus status;
  final DateTime createdAt;
  final int? spoolerJobId;
  final SpoolerJobLifecycle? spoolerLifecycle;
  final String? lastError;
  final DateTime? lastSubmittedAt;
  final int printAttempts;
  final String? cloudJobId;

  bool get isImage =>
      format == DocumentSourceFormat.jpg || format == DocumentSourceFormat.png;

  /// Returns `#NN` when imported from cloud counter intake, or `null` for local files.
  String? get counterToken {
    final match = _cloudPrefixRegex.firstMatch(fileName);
    if (match == null) return null;
    return '#${match.group(1)}';
  }

  /// Strips the internal `<token>_<epoch>_` prefix from cloud-synced filenames.
  String get displayFileName {
    final match = _cloudPrefixRegex.firstMatch(fileName);
    if (match == null) return fileName;
    return match.group(3) ?? fileName;
  }

  PrintJob copyWith({
    PrintJobConfig? config,
    PrintJobStatus? status,
    int? spoolerJobId,
    bool clearSpoolerJobId = false,
    SpoolerJobLifecycle? spoolerLifecycle,
    bool clearSpoolerLifecycle = false,
    String? lastError,
    bool clearLastError = false,
    DateTime? lastSubmittedAt,
    int? printAttempts,
  }) {
    return PrintJob(
      id: id,
      fileName: fileName,
      filePath: filePath,
      format: format,
      fileSizeBytes: fileSizeBytes,
      pageCount: pageCount,
      thumbnailPng: thumbnailPng,
      pdfBytes: pdfBytes,
      imageBytes: imageBytes,
      config: config ?? this.config,
      status: status ?? this.status,
      createdAt: createdAt,
      spoolerJobId:
          clearSpoolerJobId ? null : (spoolerJobId ?? this.spoolerJobId),
      spoolerLifecycle: clearSpoolerLifecycle
          ? null
          : (spoolerLifecycle ?? this.spoolerLifecycle),
      lastError: clearLastError ? null : (lastError ?? this.lastError),
      lastSubmittedAt: lastSubmittedAt ?? this.lastSubmittedAt,
      printAttempts: printAttempts ?? this.printAttempts,
      cloudJobId: cloudJobId,
    );
  }
}
