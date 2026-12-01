import 'dart:ffi';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:ffi/ffi.dart';

import '../domain/print_job_config.dart';
import '../domain/print_service.dart';
import '../domain/print_submission_result.dart';
import '../domain/printer_device.dart';
import 'print_layout_renderer.dart';
import 'win32_bindings.dart';

/// Direct Windows GDI / Spooler print engine (`winspool.drv` + `gdi32.dll`).
///
/// Submits jobs directly to the selected Windows printer using a driver-merged
/// `DEVMODEW` without opening the system print dialog.
class Win32PrintEngine implements PrintSpoolerEngine {
  Win32PrintEngine({
    Win32PrintBindings? bindings,
    PrintLayoutRenderer? renderer,
  }) : _bindings = bindings,
       _renderer = renderer ?? const PrintLayoutRenderer();

  Win32PrintBindings? _bindings;
  final PrintLayoutRenderer _renderer;

  Win32PrintBindings get _win32 => _bindings ??= Win32PrintBindings.instance;

  @override
  Future<PrintSubmissionResult> submitDocument({
    required String documentName,
    required List<int> selectedZeroBasedPages,
    required Uint8List? pdfBytes,
    required Uint8List? imageBytes,
    required PrintJobConfig config,
    required PrinterDevice printer,
  }) async {
    if (!Platform.isWindows) {
      return PrintSubmissionResult(
        outcome: PrintDispatchOutcome.submissionFailed,
        printerName: printer.name,
        pagesSubmitted: 0,
        copiesSubmitted: 0,
        errorMessage: 'Direct Windows printing is only supported on Windows.',
      );
    }

    if (!printer.availability.canAcceptJobs) {
      return PrintSubmissionResult(
        outcome: PrintDispatchOutcome.rejectedUnavailablePrinter,
        printerName: printer.name,
        pagesSubmitted: 0,
        copiesSubmitted: 0,
        errorMessage:
            printer.statusDetail ??
            'Printer "${printer.name}" is ${printer.availability.label.toLowerCase()}.',
      );
    }

    if (selectedZeroBasedPages.isEmpty) {
      return PrintSubmissionResult(
        outcome: PrintDispatchOutcome.submissionFailed,
        printerName: printer.name,
        pagesSubmitted: 0,
        copiesSubmitted: 0,
        errorMessage: 'No pages selected for printing.',
      );
    }

    final constrainedConfig = config.constrainTo(printer);
    final driverHandlesCopies =
        printer.capabilities.maxCopies >= constrainedConfig.copies &&
        constrainedConfig.copies > 1;
    final softwareCopyLoops =
        driverHandlesCopies ? 1 : constrainedConfig.copies;
    final devModeCopies = driverHandlesCopies ? constrainedConfig.copies : 1;

    final printerNamePtr = printer.name.toNativeUtf16();
    final driverWinspoolPtr = 'WINSPOOL'.toNativeUtf16();
    final docNamePtr = documentName.toNativeUtf16();
    final hPrinterPtr = calloc<IntPtr>();
    Pointer<Uint8> devModePtr = nullptr;
    var hdc = 0;

    try {
      if (_win32.openPrinter(printerNamePtr, hPrinterPtr, nullptr) != 0) {
        final hPrinter = hPrinterPtr.value;
        try {
          devModePtr = _buildDriverDevMode(
            hPrinter: hPrinter,
            printerNamePtr: printerNamePtr,
            config: constrainedConfig,
            printer: printer,
            devModeCopies: devModeCopies,
          );
        } finally {
          _win32.closePrinter(hPrinter);
        }
      }

      hdc = _win32.createDC(
        driverWinspoolPtr,
        printerNamePtr,
        nullptr,
        devModePtr,
      );
      if (hdc == 0) {
        final err = _win32.getLastError();
        return PrintSubmissionResult(
          outcome: PrintDispatchOutcome.submissionFailed,
          printerName: printer.name,
          pagesSubmitted: 0,
          copiesSubmitted: 0,
          errorMessage:
              'Could not initialize printer device context for "${printer.name}" (Win32 error $err).',
        );
      }

      final logPixelsX = math.max(72, _win32.getDeviceCaps(hdc, Win32PrintConstants.logPixelsX));
      final logPixelsY = math.max(72, _win32.getDeviceCaps(hdc, Win32PrintConstants.logPixelsY));
      final physicalWidth = _win32.getDeviceCaps(hdc, Win32PrintConstants.physicalWidth);
      final physicalHeight = _win32.getDeviceCaps(hdc, Win32PrintConstants.physicalHeight);
      final offsetX = _win32.getDeviceCaps(hdc, Win32PrintConstants.physicalOffsetX);
      final offsetY = _win32.getDeviceCaps(hdc, Win32PrintConstants.physicalOffsetY);

      final renderDpi = math.min(300, math.min(logPixelsX, logPixelsY)).toDouble();

      final docInfo = calloc<DocInfoW>();
      try {
        docInfo.ref.cbSize = sizeOf<DocInfoW>();
        docInfo.ref.lpszDocName = docNamePtr;
        docInfo.ref.lpszOutput = nullptr;
        docInfo.ref.lpszDatatype = nullptr;
        docInfo.ref.fwType = 0;

        final jobId = _win32.startDoc(hdc, docInfo);
        if (jobId <= 0) {
          final err = _win32.getLastError();
          return PrintSubmissionResult(
            outcome: PrintDispatchOutcome.submissionFailed,
            printerName: printer.name,
            pagesSubmitted: 0,
            copiesSubmitted: 0,
            errorMessage:
                'Windows spooler rejected StartDoc for "${printer.name}" (Win32 error $err).',
          );
        }

        var docEnded = false;
        try {
          for (var copy = 0; copy < softwareCopyLoops; copy++) {
            for (final pageIndex in selectedZeroBasedPages) {
              final startPageResult = _win32.startPage(hdc);
              if (startPageResult <= 0) {
                throw StateError('StartPage failed (code $startPageResult).');
              }

              final rendered = await _renderer.renderPrintSheetBgra(
                pdfBytes: pdfBytes,
                imageBytes: imageBytes,
                zeroBasedPageIndex: pageIndex,
                config: constrainedConfig,
                printDpi: renderDpi,
                marginPt: 0.0,
              );

              _blitPageToDc(
                hdc: hdc,
                rendered: rendered,
                destX: -offsetX,
                destY: -offsetY,
                destWidth: physicalWidth,
                destHeight: physicalHeight,
              );

              final endPageResult = _win32.endPage(hdc);
              if (endPageResult <= 0) {
                throw StateError('EndPage failed (code $endPageResult).');
              }
            }
          }

          final endDocResult = _win32.endDoc(hdc);
          docEnded = true;
          if (endDocResult <= 0) {
            final err = _win32.getLastError();
            return PrintSubmissionResult(
              outcome: PrintDispatchOutcome.submissionFailed,
              printerName: printer.name,
              pagesSubmitted: 0,
              copiesSubmitted: 0,
              spoolerJobId: jobId,
              errorMessage:
                  'EndDoc failed while finalizing spool job #$jobId (Win32 error $err).',
            );
          }

          return PrintSubmissionResult(
            outcome: PrintDispatchOutcome.spoolerAccepted,
            printerName: printer.name,
            pagesSubmitted: selectedZeroBasedPages.length,
            copiesSubmitted: constrainedConfig.copies,
            spoolerJobId: jobId,
            physicalCompletionConfirmed: false,
          );
        } catch (error) {
          if (!docEnded) {
            _win32.abortDoc(hdc);
          }
          return PrintSubmissionResult(
            outcome: PrintDispatchOutcome.submissionFailed,
            printerName: printer.name,
            pagesSubmitted: 0,
            copiesSubmitted: 0,
            spoolerJobId: jobId,
            errorMessage: 'Printing aborted: $error',
          );
        }
      } finally {
        calloc.free(docInfo);
      }
    } finally {
      if (hdc != 0) {
        _win32.deleteDC(hdc);
      }
      if (devModePtr != nullptr) {
        calloc.free(devModePtr);
      }
      calloc.free(hPrinterPtr);
      calloc.free(printerNamePtr);
      calloc.free(driverWinspoolPtr);
      calloc.free(docNamePtr);
    }
  }

  Pointer<Uint8> _buildDriverDevMode({
    required int hPrinter,
    required Pointer<Utf16> printerNamePtr,
    required PrintJobConfig config,
    required PrinterDevice printer,
    required int devModeCopies,
  }) {
    final neededBytes = _win32.documentProperties(
      0,
      hPrinter,
      printerNamePtr,
      nullptr,
      nullptr,
      0,
    );
    if (neededBytes <= 0) {
      return nullptr;
    }

    final devModePtr = calloc<Uint8>(neededBytes);
    final res = _win32.documentProperties(
      0,
      hPrinter,
      printerNamePtr,
      devModePtr,
      nullptr,
      Win32PrintConstants.dmOutBuffer,
    );
    if (res != 1) {
      calloc.free(devModePtr);
      return nullptr;
    }

    final byteData = ByteData.sublistView(
      devModePtr.asTypedList(neededBytes),
    );
    var dmFields = byteData.getUint32(DevModeOffsets.dmFields, Endian.little);

    // Orientation
    dmFields |= Win32PrintConstants.dmOrientationBit;
    byteData.setInt16(
      DevModeOffsets.dmOrientation,
      config.orientation == PrintOrientation.landscape
          ? Win32PrintConstants.dmOrientLandscape
          : Win32PrintConstants.dmOrientPortrait,
      Endian.little,
    );

    // Paper Size (clear custom width/length flags so standard DMPAPER ID applies)
    dmFields &= ~(Win32PrintConstants.dmPaperLengthBit |
        Win32PrintConstants.dmPaperWidthBit);
    dmFields |= Win32PrintConstants.dmPaperSizeBit;
    byteData.setInt16(
      DevModeOffsets.dmPaperSize,
      config.paperSize.paperId,
      Endian.little,
    );

    // Copies
    dmFields |= Win32PrintConstants.dmCopiesBit;
    byteData.setInt16(DevModeOffsets.dmCopies, devModeCopies, Endian.little);

    // Color / Monochrome
    if (printer.capabilities.supportsColor) {
      dmFields |= Win32PrintConstants.dmColorBit;
      byteData.setInt16(
        DevModeOffsets.dmColor,
        config.colorOption == PrintColorOption.color
            ? Win32PrintConstants.dmColorColor
            : Win32PrintConstants.dmColorMonochrome,
        Endian.little,
      );
    }

    // Duplex
    if (printer.capabilities.supportsDuplex) {
      dmFields |= Win32PrintConstants.dmDuplexBit;
      final duplexValue = switch (config.duplexMode) {
        PrintDuplexMode.simplex => Win32PrintConstants.dmDupSimplex,
        PrintDuplexMode.longEdge => Win32PrintConstants.dmDupVertical,
        PrintDuplexMode.shortEdge => Win32PrintConstants.dmDupHorizontal,
      };
      byteData.setInt16(DevModeOffsets.dmDuplex, duplexValue, Endian.little);
    }

    byteData.setUint32(DevModeOffsets.dmFields, dmFields, Endian.little);

    // Ask the driver to validate & merge its private DEVMODE state.
    _win32.documentProperties(
      0,
      hPrinter,
      printerNamePtr,
      devModePtr,
      devModePtr,
      Win32PrintConstants.dmInBuffer | Win32PrintConstants.dmOutBuffer,
    );

    return devModePtr;
  }

  void _blitPageToDc({
    required int hdc,
    required RenderedBitmapSheet rendered,
    required int destX,
    required int destY,
    required int destWidth,
    required int destHeight,
  }) {
    final bmi = calloc<BitmapInfoHeader>();
    final pixelPtr = calloc<Uint8>(rendered.bottomUpBgraBytes.length);
    try {
      pixelPtr
          .asTypedList(rendered.bottomUpBgraBytes.length)
          .setAll(0, rendered.bottomUpBgraBytes);

      bmi.ref.biSize = sizeOf<BitmapInfoHeader>();
      bmi.ref.biWidth = rendered.width;
      bmi.ref.biHeight = rendered.height;
      bmi.ref.biPlanes = 1;
      bmi.ref.biBitCount = 32;
      bmi.ref.biCompression = Win32PrintConstants.biRgb;
      bmi.ref.biSizeImage = rendered.bottomUpBgraBytes.length;

      _win32.setStretchBltMode(hdc, Win32PrintConstants.halftone);
      _win32.setBrushOrgEx(hdc, 0, 0, nullptr);

      final scanLines = _win32.stretchDIBits(
        hdc,
        destX,
        destY,
        destWidth,
        destHeight,
        0,
        0,
        rendered.width,
        rendered.height,
        pixelPtr,
        bmi,
        Win32PrintConstants.dibRgbColors,
        Win32PrintConstants.srcCopy,
      );
      if (scanLines <= 0) {
        final err = _win32.getLastError();
        throw StateError('StretchDIBits failed (Win32 error $err).');
      }
    } finally {
      calloc.free(bmi);
      calloc.free(pixelPtr);
    }
  }
}
