/// Paper size metadata exposed by a Windows printer driver or standard fallback.
class PaperSizeOption {
  const PaperSizeOption({
    required this.paperId,
    required this.name,
    required this.widthMm,
    required this.heightMm,
  });

  /// Windows DMPAPER_* identifier (e.g. 9 = A4, 11 = A5, 1 = Letter).
  final int paperId;
  final String name;
  final double widthMm;
  final double heightMm;

  double get widthPt => widthMm * 72.0 / 25.4;
  double get heightPt => heightMm * 72.0 / 25.4;

  String get shortCode {
    final lower = name.toLowerCase();
    if (lower == 'a4' || lower.startsWith('a4 ')) return 'A4';
    if (lower == 'a5' || lower.startsWith('a5 ')) return 'A5';
    if (lower.startsWith('letter')) return 'Letter';
    if (lower.startsWith('legal')) return 'Legal';
    return name;
  }

  static const PaperSizeOption a4 = PaperSizeOption(
    paperId: 9,
    name: 'A4',
    widthMm: 210,
    heightMm: 297,
  );

  static const PaperSizeOption a5 = PaperSizeOption(
    paperId: 11,
    name: 'A5',
    widthMm: 148,
    heightMm: 210,
  );

  static const PaperSizeOption letter = PaperSizeOption(
    paperId: 1,
    name: 'Letter',
    widthMm: 215.9,
    heightMm: 279.4,
  );

  static const List<PaperSizeOption> standardDefaults = [a4, a5, letter];

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is PaperSizeOption &&
          paperId == other.paperId &&
          name == other.name;

  @override
  int get hashCode => Object.hash(paperId, name);
}

/// Hardware/driver capabilities queried from Windows `DeviceCapabilitiesW`.
class PrinterCapabilities {
  const PrinterCapabilities({
    required this.supportedPaperSizes,
    required this.supportsColor,
    required this.supportsDuplex,
    required this.maxCopies,
    this.capabilitiesVerified = true,
  });

  final List<PaperSizeOption> supportedPaperSizes;
  final bool supportsColor;
  final bool supportsDuplex;
  final int maxCopies;
  final bool capabilitiesVerified;

  static const PrinterCapabilities fallback = PrinterCapabilities(
    supportedPaperSizes: PaperSizeOption.standardDefaults,
    supportsColor: true,
    supportsDuplex: false,
    maxCopies: 99,
    capabilitiesVerified: false,
  );

  PaperSizeOption resolvePaperSize(int? preferredPaperId) {
    if (supportedPaperSizes.isEmpty) {
      return PaperSizeOption.a4;
    }
    if (preferredPaperId != null) {
      for (final option in supportedPaperSizes) {
        if (option.paperId == preferredPaperId) {
          return option;
        }
      }
    }
    for (final option in supportedPaperSizes) {
      if (option.paperId == PaperSizeOption.a4.paperId) {
        return option;
      }
    }
    return supportedPaperSizes.first;
  }
}

/// Real-time Windows printer status derived from PRINTER_INFO_2.Status.
enum PrinterAvailability {
  ready('Ready'),
  offline('Offline'),
  paused('Paused'),
  error('Printer Error'),
  unavailable('Unavailable');

  const PrinterAvailability(this.label);

  final String label;

  bool get canAcceptJobs => this == ready;
}

/// Represents an installed Windows printer and its queried driver capabilities.
class PrinterDevice {
  const PrinterDevice({
    required this.name,
    required this.driverName,
    required this.portName,
    required this.isSystemDefault,
    required this.availability,
    required this.capabilities,
    this.statusDetail,
    this.queuedJobCount = 0,
  });

  final String name;
  final String driverName;
  final String portName;
  final bool isSystemDefault;
  final PrinterAvailability availability;
  final PrinterCapabilities capabilities;
  final String? statusDetail;
  final int queuedJobCount;

  bool get isVirtualPromptPrinter =>
      portName.toUpperCase().contains('PORTPROMPT') ||
      name.toLowerCase().contains('print to pdf') ||
      name.toLowerCase().contains('xps document writer');
}
