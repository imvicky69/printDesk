import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:image/image.dart' as img;
import 'package:path/path.dart' as p;
import 'package:printing/printing.dart' as pkg_printing;

import '../domain/print_job_config.dart';

enum DocumentSourceFormat {
  pdf('PDF'),
  jpg('JPG'),
  png('PNG');

  const DocumentSourceFormat(this.label);

  final String label;

  static DocumentSourceFormat? fromExtension(String path) {
    final ext = p.extension(path).toLowerCase();
    return switch (ext) {
      '.pdf' => DocumentSourceFormat.pdf,
      '.jpg' || '.jpeg' => DocumentSourceFormat.jpg,
      '.png' => DocumentSourceFormat.png,
      _ => null,
    };
  }
}

class InspectedDocument {
  const InspectedDocument({
    required this.filePath,
    required this.fileName,
    required this.format,
    required this.fileSizeBytes,
    required this.pageCount,
    required this.thumbnailPng,
    required this.pdfBytes,
    required this.imageBytes,
    required this.sourceWidthPt,
    required this.sourceHeightPt,
  });

  final String filePath;
  final String fileName;
  final DocumentSourceFormat format;
  final int fileSizeBytes;
  final int pageCount;
  final Uint8List? thumbnailPng;
  final Uint8List? pdfBytes;
  final Uint8List? imageBytes;
  final double sourceWidthPt;
  final double sourceHeightPt;
}

class SheetPlacementRect {
  const SheetPlacementRect({
    required this.destX,
    required this.destY,
    required this.destWidth,
    required this.destHeight,
  });

  final int destX;
  final int destY;
  final int destWidth;
  final int destHeight;
}

class RenderedBitmapSheet {
  const RenderedBitmapSheet({
    required this.width,
    required this.height,
    required this.bottomUpBgraBytes,
  });

  final int width;
  final int height;
  final Uint8List bottomUpBgraBytes;
}

/// Inspects imported PDF/JPG/PNG files and renders WYSIWYG sheets for preview
/// and direct Windows printing.
class PrintLayoutRenderer {
  const PrintLayoutRenderer();

  /// Loads and validates a local PDF, JPG, or PNG file from disk.
  Future<InspectedDocument> inspectFile(String filePath) async {
    final format = DocumentSourceFormat.fromExtension(filePath);
    if (format == null) {
      throw FormatException(
        'Unsupported file type "${p.extension(filePath)}". Only PDF, JPG, and PNG are supported.',
      );
    }

    final file = File(filePath);
    if (!await file.exists()) {
      throw FileSystemException('File does not exist', filePath);
    }

    final bytes = await file.readAsBytes();
    if (bytes.isEmpty) {
      throw FormatException('File "${p.basename(filePath)}" is empty.');
    }

    if (format == DocumentSourceFormat.pdf) {
      return _inspectPdf(
        filePath: filePath,
        fileName: p.basename(filePath),
        bytes: bytes,
      );
    }

    return _inspectImage(
      filePath: filePath,
      fileName: p.basename(filePath),
      format: format,
      bytes: bytes,
    );
  }

  Future<InspectedDocument> _inspectPdf({
    required String filePath,
    required String fileName,
    required Uint8List bytes,
  }) async {
    const inspectionDpi = 48.0;
    var pageCount = 0;
    Uint8List? thumbnailPng;
    var firstWidthPt = 595.0;
    var firstHeightPt = 842.0;

    await for (final page in pkg_printing.Printing.raster(
      bytes,
      dpi: inspectionDpi,
    )) {
      if (pageCount == 0) {
        firstWidthPt = page.width * 72.0 / inspectionDpi;
        firstHeightPt = page.height * 72.0 / inspectionDpi;
        thumbnailPng = await page.toPng();
      }
      pageCount++;
    }

    if (pageCount == 0) {
      throw const FormatException('Could not read any pages from PDF.');
    }

    return InspectedDocument(
      filePath: filePath,
      fileName: fileName,
      format: DocumentSourceFormat.pdf,
      fileSizeBytes: bytes.length,
      pageCount: pageCount,
      thumbnailPng: thumbnailPng,
      pdfBytes: bytes,
      imageBytes: null,
      sourceWidthPt: firstWidthPt,
      sourceHeightPt: firstHeightPt,
    );
  }

  Future<InspectedDocument> _inspectImage({
    required String filePath,
    required String fileName,
    required DocumentSourceFormat format,
    required Uint8List bytes,
  }) async {
    final decoded = img.decodeImage(bytes);
    if (decoded == null || decoded.width <= 0 || decoded.height <= 0) {
      throw FormatException('Could not decode image "$fileName".');
    }

    // Standard screen/image baseline (96 DPI -> 72 PDF points) for Actual Size.
    final sourceWidthPt = decoded.width * 72.0 / 96.0;
    final sourceHeightPt = decoded.height * 72.0 / 96.0;

    final thumb = img.copyResize(
      decoded,
      width: decoded.width >= decoded.height ? 160 : null,
      height: decoded.height > decoded.width ? 160 : null,
      interpolation: img.Interpolation.average,
    );
    final thumbnailPng = Uint8List.fromList(img.encodePng(thumb));

    return InspectedDocument(
      filePath: filePath,
      fileName: fileName,
      format: format,
      fileSizeBytes: bytes.length,
      pageCount: 1,
      thumbnailPng: thumbnailPng,
      pdfBytes: null,
      imageBytes: bytes,
      sourceWidthPt: sourceWidthPt,
      sourceHeightPt: sourceHeightPt,
    );
  }

  /// Computes exact destination placement on a target paper canvas.
  static SheetPlacementRect computePagePlacement({
    required int sheetWidthPx,
    required int sheetHeightPx,
    required double sheetWidthPt,
    required double sheetHeightPt,
    required double sourceWidthPt,
    required double sourceHeightPt,
    required PrintScaleMode scaleMode,
    double marginPt = 12.0,
  }) {
    final safeSheetW = math.max(1, sheetWidthPx);
    final safeSheetH = math.max(1, sheetHeightPx);
    final pxPerPtX = safeSheetW / math.max(1.0, sheetWidthPt);
    final pxPerPtY = safeSheetH / math.max(1.0, sheetHeightPt);

    if (scaleMode == PrintScaleMode.actualSize) {
      final destW = math.max(1, (sourceWidthPt * pxPerPtX).round());
      final destH = math.max(1, (sourceHeightPt * pxPerPtY).round());
      return SheetPlacementRect(
        destX: ((safeSheetW - destW) / 2).round(),
        destY: ((safeSheetH - destH) / 2).round(),
        destWidth: destW,
        destHeight: destH,
      );
    }

    // Fit to page inside printable margins while preserving aspect ratio.
    final usableW = math.max(1.0, sheetWidthPt - marginPt * 2);
    final usableH = math.max(1.0, sheetHeightPt - marginPt * 2);
    final scale = math.min(
      usableW / math.max(1.0, sourceWidthPt),
      usableH / math.max(1.0, sourceHeightPt),
    );
    final fittedWPt = sourceWidthPt * scale;
    final fittedHPt = sourceHeightPt * scale;
    final destW = math.max(1, (fittedWPt * pxPerPtX).round());
    final destH = math.max(1, (fittedHPt * pxPerPtY).round());

    return SheetPlacementRect(
      destX: ((safeSheetW - destW) / 2).round(),
      destY: ((safeSheetH - destH) / 2).round(),
      destWidth: destW,
      destHeight: destH,
    );
  }

  /// Renders a WYSIWYG PNG preview image for one page inside the configured sheet.
  Future<Uint8List> renderPreviewSheetPng({
    required Uint8List? pdfBytes,
    required Uint8List? imageBytes,
    required int zeroBasedPageIndex,
    required PrintJobConfig config,
    double previewDpi = 120.0,
  }) async {
    final sheet = await _composeSheetImage(
      pdfBytes: pdfBytes,
      imageBytes: imageBytes,
      zeroBasedPageIndex: zeroBasedPageIndex,
      config: config,
      dpi: previewDpi,
      marginPt: 12.0,
    );
    return Uint8List.fromList(img.encodePng(sheet));
  }

  /// Renders one selected page to a bottom-up BGRA DIB buffer for Win32 `StretchDIBits`.
  Future<RenderedBitmapSheet> renderPrintSheetBgra({
    required Uint8List? pdfBytes,
    required Uint8List? imageBytes,
    required int zeroBasedPageIndex,
    required PrintJobConfig config,
    double printDpi = 300.0,
    double marginPt = 0.0,
  }) async {
    final sheet = await _composeSheetImage(
      pdfBytes: pdfBytes,
      imageBytes: imageBytes,
      zeroBasedPageIndex: zeroBasedPageIndex,
      config: config,
      dpi: printDpi,
      marginPt: marginPt,
    );
    final bgra = _toBottomUpBgra(sheet);
    return RenderedBitmapSheet(
      width: sheet.width,
      height: sheet.height,
      bottomUpBgraBytes: bgra,
    );
  }

  Future<img.Image> _composeSheetImage({
    required Uint8List? pdfBytes,
    required Uint8List? imageBytes,
    required int zeroBasedPageIndex,
    required PrintJobConfig config,
    required double dpi,
    required double marginPt,
  }) async {
    final sheetWidthPt = config.targetSheetWidthPt;
    final sheetHeightPt = config.targetSheetHeightPt;
    final sheetWidthPx = math.max(1, (sheetWidthPt * dpi / 72.0).round());
    final sheetHeightPx = math.max(1, (sheetHeightPt * dpi / 72.0).round());

    final canvas = img.Image(
      width: sheetWidthPx,
      height: sheetHeightPx,
      numChannels: 4,
    );
    img.fill(canvas, color: img.ColorRgba8(255, 255, 255, 255));

    img.Image? sourceImage;
    double sourceWidthPt;
    double sourceHeightPt;

    if (pdfBytes != null) {
      pkg_printing.PdfRaster? rasterPage;
      await for (final page in pkg_printing.Printing.raster(
        pdfBytes,
        pages: [zeroBasedPageIndex],
        dpi: dpi,
      )) {
        rasterPage = page;
        break;
      }
      if (rasterPage == null) {
        throw StateError('Failed to rasterize PDF page ${zeroBasedPageIndex + 1}.');
      }
      sourceWidthPt = rasterPage.width * 72.0 / dpi;
      sourceHeightPt = rasterPage.height * 72.0 / dpi;
      sourceImage = img.Image.fromBytes(
        width: rasterPage.width,
        height: rasterPage.height,
        bytes: rasterPage.pixels.buffer,
        numChannels: 4,
        order: img.ChannelOrder.rgba,
      );
    } else if (imageBytes != null) {
      final decoded = img.decodeImage(imageBytes);
      if (decoded == null) {
        throw const FormatException('Failed to decode source image.');
      }
      sourceImage = decoded;
      sourceWidthPt = decoded.width * 72.0 / 96.0;
      sourceHeightPt = decoded.height * 72.0 / 96.0;
    } else {
      throw StateError('Document has neither PDF nor image payload.');
    }

    final placement = computePagePlacement(
      sheetWidthPx: sheetWidthPx,
      sheetHeightPx: sheetHeightPx,
      sheetWidthPt: sheetWidthPt,
      sheetHeightPt: sheetHeightPt,
      sourceWidthPt: sourceWidthPt,
      sourceHeightPt: sourceHeightPt,
      scaleMode: config.scaleMode,
      marginPt: marginPt,
    );

    final resized = img.copyResize(
      sourceImage,
      width: placement.destWidth,
      height: placement.destHeight,
      interpolation: img.Interpolation.linear,
    );

    if (config.colorOption == PrintColorOption.grayscale) {
      img.grayscale(resized);
    }

    img.compositeImage(
      canvas,
      resized,
      dstX: placement.destX,
      dstY: placement.destY,
    );

    return canvas;
  }

  /// Converts an `img.Image` into bottom-up 32bpp BGRA bytes for Windows GDI DIBs.
  static Uint8List _toBottomUpBgra(img.Image image) {
    final width = image.width;
    final height = image.height;
    final out = Uint8List(width * height * 4);

    for (var y = 0; y < height; y++) {
      final destRow = height - 1 - y;
      var outIndex = destRow * width * 4;
      for (var x = 0; x < width; x++) {
        final pixel = image.getPixel(x, y);
        final a = pixel.a.toInt();
        if (a == 255) {
          out[outIndex++] = pixel.b.toInt();
          out[outIndex++] = pixel.g.toInt();
          out[outIndex++] = pixel.r.toInt();
          out[outIndex++] = 255;
        } else {
          // Composite onto white paper background.
          final inv = 255 - a;
          out[outIndex++] = ((pixel.b.toInt() * a + 255 * inv) ~/ 255);
          out[outIndex++] = ((pixel.g.toInt() * a + 255 * inv) ~/ 255);
          out[outIndex++] = ((pixel.r.toInt() * a + 255 * inv) ~/ 255);
          out[outIndex++] = 255;
        }
      }
    }
    return out;
  }
}
