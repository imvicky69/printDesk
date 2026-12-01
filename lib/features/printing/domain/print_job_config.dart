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
  });

  final String? printerName;
  final int copies;
  final String pageRangeText;
  final PaperSizeOption paperSize;
  final PrintOrientation orientation;
  final PrintColorOption colorOption;
  final PrintDuplexMode duplexMode;
  final PrintScaleMode scaleMode;

  double get targetSheetWidthPt => orientation == PrintOrientation.portrait
      ? paperSize.widthPt
      : paperSize.heightPt;

  double get targetSheetHeightPt => orientation == PrintOrientation.portrait
      ? paperSize.heightPt
      : paperSize.widthPt;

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
    final resolvedCopies = copies.clamp(1, caps.maxCopies.clamp(1, 999));

    return copyWith(
      printerName: printer.name,
      paperSize: resolvedPaper,
      colorOption: resolvedColor,
      duplexMode: resolvedDuplex,
      copies: resolvedCopies,
    );
  }
}
