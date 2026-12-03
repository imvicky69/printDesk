import 'printer_device.dart';

enum PrintOrientation {
  portrait('Portrait'),
  landscape('Landscape');

  const PrintOrientation(this.label);

  final String label;
}

enum PrintColorOption {
  grayscale('Grayscale'),
  color('Color');

  const PrintColorOption(this.label);

  final String label;
}

enum PrintDuplexMode {
  simplex('Single-sided'),
  longEdge('Duplex (Long edge)'),
  shortEdge('Duplex (Short edge)');

  const PrintDuplexMode(this.label);

  final String label;
}

enum PrintScaleMode {
  fitToPage('Fit to page'),
  fillPage('Fill page'),
  actualSize('Actual size');

  const PrintScaleMode(this.label);

  final String label;
}

/// Per-job print configuration selected by the workstation operator.
class PrintJobConfig {
  const PrintJobConfig({
    required this.printerName,
    required this.copies,
    required this.pageRangeText,
    required this.paperSize,
    required this.orientation,
    required this.colorOption,
    required this.duplexMode,
    required this.scaleMode,
    this.rotationQuarterTurns = 0,
    this.marginMm = 4.0,
    this.customScalePercent = 100,
    this.offsetXMm = 0.0,
    this.offsetYMm = 0.0,
    this.brightness = 0,
    this.contrast = 0,
  });

  final String? printerName;
  final int copies;
  final String pageRangeText;
  final PaperSizeOption paperSize;
  final PrintOrientation orientation;
  final PrintColorOption colorOption;
  final PrintDuplexMode duplexMode;
  final PrintScaleMode scaleMode;

  /// Page rotation in 90-degree clockwise steps (`0`, `1`, `2`, `3`).
  final int rotationQuarterTurns;

  /// Sheet margin in millimetres (`0` = borderless, `4` = narrow, `10` = standard).
  final double marginMm;

  /// Fine scale multiplier percentage (`50`..`160`, `100` = default).
  final int customScalePercent;

  /// Horizontal & vertical content offset in millimetres (`-25`..`+25`).
  final double offsetXMm;
  final double offsetYMm;

  /// Scan/photo tone adjustments (`-35`..`+35`).
  final int brightness;
  final int contrast;

  double get targetSheetWidthPt => orientation == PrintOrientation.portrait
      ? paperSize.widthPt
      : paperSize.heightPt;

  double get targetSheetHeightPt => orientation == PrintOrientation.portrait
      ? paperSize.heightPt
      : paperSize.widthPt;

  bool get hasLayoutEdits =>
      rotationQuarterTurns != 0 ||
      marginMm != 4.0 ||
      customScalePercent != 100 ||
      offsetXMm.abs() > 0.05 ||
      offsetYMm.abs() > 0.05 ||
      brightness != 0 ||
      contrast != 0;

  PrintJobConfig copyWith({
    String? printerName,
    bool clearPrinterName = false,
    int? copies,
    String? pageRangeText,
    PaperSizeOption? paperSize,
    PrintOrientation? orientation,
    PrintColorOption? colorOption,
    PrintDuplexMode? duplexMode,
    PrintScaleMode? scaleMode,
    int? rotationQuarterTurns,
    double? marginMm,
    int? customScalePercent,
    double? offsetXMm,
    double? offsetYMm,
    int? brightness,
    int? contrast,
  }) {
    return PrintJobConfig(
      printerName: clearPrinterName ? null : (printerName ?? this.printerName),
      copies: copies ?? this.copies,
      pageRangeText: pageRangeText ?? this.pageRangeText,
      paperSize: paperSize ?? this.paperSize,
      orientation: orientation ?? this.orientation,
      colorOption: colorOption ?? this.colorOption,
      duplexMode: duplexMode ?? this.duplexMode,
      scaleMode: scaleMode ?? this.scaleMode,
      rotationQuarterTurns:
          ((rotationQuarterTurns ?? this.rotationQuarterTurns) % 4 + 4) % 4,
      marginMm: (marginMm ?? this.marginMm).clamp(0.0, 25.0),
      customScalePercent:
          (customScalePercent ?? this.customScalePercent).clamp(50, 160),
      offsetXMm: (offsetXMm ?? this.offsetXMm).clamp(-25.0, 25.0),
      offsetYMm: (offsetYMm ?? this.offsetYMm).clamp(-25.0, 25.0),
      brightness: (brightness ?? this.brightness).clamp(-35, 35),
      contrast: (contrast ?? this.contrast).clamp(-35, 35),
    );
  }

  /// Clamps config choices to match the selected printer's verified capabilities.
  PrintJobConfig constrainTo(PrinterDevice? printer) {
    if (printer == null) {
      return this;
    }
    final caps = printer.capabilities;
    final resolvedPaper = caps.resolvePaperSize(paperSize.paperId);
    final resolvedColor =
        !caps.supportsColor && colorOption == PrintColorOption.color
        ? PrintColorOption.grayscale
        : colorOption;
    final resolvedDuplex =
        !caps.supportsDuplex && duplexMode != PrintDuplexMode.simplex
        ? PrintDuplexMode.simplex
        : duplexMode;
    // UI supports 1..999 copies even when DC_COPIES == 1 (Win32PrintEngine
    // automatically performs software copy loops when driver maxCopies < copies).
    final resolvedCopies = copies.clamp(1, 999);

    return copyWith(
      printerName: printer.name,
      paperSize: resolvedPaper,
      colorOption: resolvedColor,
      duplexMode: resolvedDuplex,
      copies: resolvedCopies,
    );
  }
}
