import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:path/path.dart' as p;
import 'package:printdesk/features/printing/data/print_layout_renderer.dart';
import 'package:printdesk/features/printing/domain/print_job_config.dart';
import 'package:printdesk/features/printing/domain/printer_device.dart';

void main() {
  group('PrintLayoutRenderer', () {
    const renderer = PrintLayoutRenderer();

    test('computePagePlacement scales proportionally in fitToPage mode', () {
      final rect = PrintLayoutRenderer.computePagePlacement(
        sheetWidthPx: 1000,
        sheetHeightPx: 1414,
        sheetWidthPt: 595,
        sheetHeightPt: 842,
        sourceWidthPt: 200,
        sourceHeightPt: 200,
        scaleMode: PrintScaleMode.fitToPage,
        marginPt: 10,
      );

      expect(rect.destWidth, rect.destHeight);
      expect(rect.destWidth, greaterThan(900));
      expect(rect.destX, greaterThanOrEqualTo(0));
    });

    test('computePagePlacement preserves physical 100% scale in actualSize mode', () {
      final rect = PrintLayoutRenderer.computePagePlacement(
        sheetWidthPx: 595,
        sheetHeightPx: 842,
        sheetWidthPt: 595,
        sheetHeightPt: 842,
        sourceWidthPt: 200,
        sourceHeightPt: 100,
        scaleMode: PrintScaleMode.actualSize,
      );

      expect(rect.destWidth, 200);
      expect(rect.destHeight, 100);
      expect(rect.destX, 198);
      expect(rect.destY, 371);
    });

    test('inspects JPG and PNG files and renders grayscale/color previews', () async {
      final tempDir = await Directory.systemTemp.createTemp('printdesk_test_');
      addTearDown(() => tempDir.delete(recursive: true));

      final sample = img.Image(width: 80, height: 60);
      img.fill(sample, color: img.ColorRgba8(220, 40, 40, 255));
      final pngPath = p.join(tempDir.path, 'sample.png');
      final jpgPath = p.join(tempDir.path, 'sample.jpg');
      await File(pngPath).writeAsBytes(img.encodePng(sample));
      await File(jpgPath).writeAsBytes(img.encodeJpg(sample));

      final inspectedPng = await renderer.inspectFile(pngPath);
      final inspectedJpg = await renderer.inspectFile(jpgPath);

      expect(inspectedPng.format, DocumentSourceFormat.png);
      expect(inspectedPng.pageCount, 1);
      expect(inspectedPng.thumbnailPng, isNotNull);
      expect(inspectedJpg.format, DocumentSourceFormat.jpg);

      const grayConfig = PrintJobConfig(
        printerName: 'Test Printer',
        copies: 1,
        pageRangeText: '',
        paperSize: PaperSizeOption.a4,
        orientation: PrintOrientation.portrait,
        colorOption: PrintColorOption.grayscale,
        duplexMode: PrintDuplexMode.simplex,
        scaleMode: PrintScaleMode.fitToPage,
      );

      final previewPng = await renderer.renderPreviewSheetPng(
        pdfBytes: null,
        imageBytes: inspectedPng.imageBytes,
        zeroBasedPageIndex: 0,
        config: grayConfig,
        previewDpi: 36,
      );
      final decodedPreview = img.decodePng(previewPng)!;
      final centerPixel = decodedPreview.getPixel(
        decodedPreview.width ~/ 2,
        decodedPreview.height ~/ 2,
      );
      // In grayscale mode, R == G == B for the red sample image.
      expect(centerPixel.r, centerPixel.g);
      expect(centerPixel.g, centerPixel.b);

      final bgraSheet = await renderer.renderPrintSheetBgra(
        pdfBytes: null,
        imageBytes: Uint8List.fromList(img.encodePng(sample)),
        zeroBasedPageIndex: 0,
        config: grayConfig,
        printDpi: 36,
      );
      expect(
        bgraSheet.bottomUpBgraBytes.length,
        bgraSheet.width * bgraSheet.height * 4,
      );
    });

    test('centered clip keeps 130% scaled image flush without top-left shift', () async {
      final redSample = img.Image(width: 120, height: 160);
      img.fill(redSample, color: img.ColorRgba8(200, 40, 40, 255));
      final pngBytes = Uint8List.fromList(img.encodePng(redSample));

      const zoomedConfig = PrintJobConfig(
        printerName: 'Microsoft Print to PDF',
        copies: 3,
        pageRangeText: '',
        paperSize: PaperSizeOption.a4,
        orientation: PrintOrientation.portrait,
        colorOption: PrintColorOption.color,
        duplexMode: PrintDuplexMode.simplex,
        scaleMode: PrintScaleMode.fitToPage,
        marginMm: 0.0,
        customScalePercent: 130,
      );

      // Verify copies > 1 are preserved even when driver DC_COPIES == 1.
      const pdfPrinter = PrinterDevice(
        name: 'Microsoft Print to PDF',
        driverName: 'Microsoft Print to PDF',
        portName: 'PORTPROMPT:',
        isSystemDefault: true,
        availability: PrinterAvailability.ready,
        capabilities: PrinterCapabilities(
          supportedPaperSizes: PaperSizeOption.standardDefaults,
          supportsColor: true,
          supportsDuplex: false,
          maxCopies: 1,
        ),
      );
      expect(zoomedConfig.constrainTo(pdfPrinter).copies, 3);

      final sheetPng = await renderer.renderPreviewSheetPng(
        pdfBytes: null,
        imageBytes: pngBytes,
        zeroBasedPageIndex: 0,
        config: zoomedConfig,
        previewDpi: 36,
      );
      final sheet = img.decodePng(sheetPng)!;

      // Both top-left and bottom-right corners of the sheet must contain the
      // expanded red artwork instead of leaving white right/bottom bands.
      final topLeft = sheet.getPixel(4, 4);
      final bottomRight = sheet.getPixel(sheet.width - 5, sheet.height - 5);
      expect(topLeft.r, greaterThan(150));
      expect(bottomRight.r, greaterThan(150));
    });
  });
}
