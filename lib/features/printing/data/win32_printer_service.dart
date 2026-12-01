import 'dart:ffi';
import 'dart:io';

import 'package:ffi/ffi.dart';
import 'package:printing/printing.dart' as pkg_printing;

import '../domain/print_service.dart';
import '../domain/print_submission_result.dart';
import '../domain/printer_device.dart';
import 'win32_bindings.dart';

/// Discovers installed Windows printers and queries driver capabilities via `winspool.drv`.
class Win32PrinterService implements PrinterDiscoveryService {
  Win32PrinterService({Win32PrintBindings? bindings}) : _bindings = bindings;

  Win32PrintBindings? _bindings;

  Win32PrintBindings get _win32 => _bindings ??= Win32PrintBindings.instance;

  @override
  Future<List<PrinterDevice>> listPrinters() async {
    if (!Platform.isWindows) {
      return const [];
    }

    final rawPrinters = await pkg_printing.Printing.listPrinters();
    final devices = <PrinterDevice>[];

    for (final raw in rawPrinters) {
      devices.add(_inspectPrinter(raw));
    }

    devices.sort((a, b) {
      if (a.isSystemDefault != b.isSystemDefault) {
        return a.isSystemDefault ? -1 : 1;
      }
      return a.name.toLowerCase().compareTo(b.name.toLowerCase());
    });

    return devices;
  }

  PrinterDevice _inspectPrinter(pkg_printing.Printer raw) {
    var driverName = raw.model ?? '';
    var portName = '';
    var queuedJobCount = 0;
    var availability = raw.isAvailable
        ? PrinterAvailability.ready
        : PrinterAvailability.unavailable;
    String? statusDetail;

    final namePtr = raw.name.toNativeUtf16();
    final handlePtr = calloc<IntPtr>();
    try {
      if (_win32.openPrinter(namePtr, handlePtr, nullptr) != 0) {
        final hPrinter = handlePtr.value;
        try {
          final neededPtr = calloc<Uint32>();
          try {
            _win32.getPrinter(hPrinter, 2, nullptr, 0, neededPtr);
            final needed = neededPtr.value;
            if (needed > 0) {
              final buf = calloc<Uint8>(needed);
              try {
                if (_win32.getPrinter(hPrinter, 2, buf, needed, neededPtr) != 0) {
                  final info = buf.cast<PrinterInfo2W>().ref;
                  if (info.pDriverName != nullptr) {
                    driverName = info.pDriverName.toDartString();
                  }
                  if (info.pPortName != nullptr) {
                    portName = info.pPortName.toDartString();
                  }
                  queuedJobCount = info.cJobs;
                  final status = info.status;
                  (availability, statusDetail) = _mapPrinterStatus(
                    status,
                    fallbackAvailable: raw.isAvailable,
                  );
                }
              } finally {
                calloc.free(buf);
              }
            }
          } finally {
            calloc.free(neededPtr);
          }
        } finally {
          _win32.closePrinter(hPrinter);
        }
      }

      final capabilities = _queryCapabilities(
        namePtr: namePtr,
        portName: portName,
      );

      return PrinterDevice(
        name: raw.name,
        driverName: driverName,
        portName: portName,
        isSystemDefault: raw.isDefault,
        availability: availability,
        capabilities: capabilities,
        statusDetail: statusDetail,
        queuedJobCount: queuedJobCount,
      );
    } finally {
      calloc.free(namePtr);
      calloc.free(handlePtr);
    }
  }

  (PrinterAvailability, String?) _mapPrinterStatus(
    int status, {
    required bool fallbackAvailable,
  }) {
    if ((status & Win32PrintConstants.printerStatusPaperJam) != 0) {
      return (PrinterAvailability.error, 'Paper jam reported by driver');
    }
    if ((status & Win32PrintConstants.printerStatusPaperOut) != 0) {
      return (PrinterAvailability.error, 'Out of paper');
    }
    if ((status & Win32PrintConstants.printerStatusDoorOpen) != 0) {
      return (PrinterAvailability.error, 'Printer cover or door open');
    }
    if ((status & Win32PrintConstants.printerStatusError) != 0) {
      return (PrinterAvailability.error, 'Printer driver error state');
    }
    if ((status & Win32PrintConstants.printerStatusOffline) != 0) {
      return (PrinterAvailability.offline, 'Printer is offline');
    }
    if ((status & Win32PrintConstants.printerStatusPaused) != 0) {
      return (PrinterAvailability.paused, 'Printer queue is paused');
    }
    if ((status & Win32PrintConstants.printerStatusNotAvailable) != 0 ||
        !fallbackAvailable) {
      return (PrinterAvailability.unavailable, 'Printer currently unavailable');
    }
    return (PrinterAvailability.ready, null);
  }

  PrinterCapabilities _queryCapabilities({
    required Pointer<Utf16> namePtr,
    required String portName,
  }) {
    final portPtr = portName.isNotEmpty ? portName.toNativeUtf16() : nullptr;
    try {
      final duplexRaw = _win32.deviceCapabilities(
        namePtr,
        portPtr,
        Win32PrintConstants.dcDuplex,
        nullptr,
        nullptr,
      );
      final supportsDuplex =
          duplexRaw != Win32PrintConstants.dcError && duplexRaw >= 1;

      final colorRaw = _win32.deviceCapabilities(
        namePtr,
        portPtr,
        Win32PrintConstants.dcColorDevice,
        nullptr,
        nullptr,
      );
      final supportsColor = colorRaw == Win32PrintConstants.dcError
          ? true
          : colorRaw >= 1;

      final copiesRaw = _win32.deviceCapabilities(
        namePtr,
        portPtr,
        Win32PrintConstants.dcCopies,
        nullptr,
        nullptr,
      );
      final maxCopies = (copiesRaw == Win32PrintConstants.dcError || copiesRaw < 1)
          ? 99
          : copiesRaw.clamp(1, 999);

      final paperOptions = _queryPaperSizes(namePtr: namePtr, portPtr: portPtr);

      return PrinterCapabilities(
        supportedPaperSizes: paperOptions,
        supportsColor: supportsColor,
        supportsDuplex: supportsDuplex,
        maxCopies: maxCopies,
        capabilitiesVerified: true,
      );
    } finally {
      if (portPtr != nullptr) {
        calloc.free(portPtr);
      }
    }
  }

  List<PaperSizeOption> _queryPaperSizes({
    required Pointer<Utf16> namePtr,
    required Pointer<Utf16> portPtr,
  }) {
    final count = _win32.deviceCapabilities(
      namePtr,
      portPtr,
      Win32PrintConstants.dcPapers,
      nullptr,
      nullptr,
    );

    if (count == Win32PrintConstants.dcError || count == 0 || count > 256) {
      return PaperSizeOption.standardDefaults;
    }

    final idsBuf = calloc<Uint16>(count);
    final namesBuf = calloc<Uint16>(count * 64);
    final sizesBuf = calloc<WinPoint>(count);

    try {
      final idsRead = _win32.deviceCapabilities(
        namePtr,
        portPtr,
        Win32PrintConstants.dcPapers,
        idsBuf.cast<Uint8>(),
        nullptr,
      );
      final namesRead = _win32.deviceCapabilities(
        namePtr,
        portPtr,
        Win32PrintConstants.dcPaperNames,
        namesBuf.cast<Uint8>(),
        nullptr,
      );
      final sizesRead = _win32.deviceCapabilities(
        namePtr,
        portPtr,
        Win32PrintConstants.dcPaperSize,
        sizesBuf.cast<Uint8>(),
        nullptr,
      );

      if (idsRead == Win32PrintConstants.dcError ||
          namesRead == Win32PrintConstants.dcError ||
          sizesRead == Win32PrintConstants.dcError) {
        return PaperSizeOption.standardDefaults;
      }

      final n = [count, idsRead, namesRead, sizesRead].reduce(
        (a, b) => a < b ? a : b,
      );

      final parsed = <PaperSizeOption>[];
      final seenIds = <int>{};

      for (var i = 0; i < n; i++) {
        final paperId = idsBuf[i];
        if (!seenIds.add(paperId)) {
          continue;
        }

        final nameSlicePtr = namesBuf + (i * 64);
        final rawName = nameSlicePtr.cast<Utf16>().toDartString().trim();
        final pt = (sizesBuf + i).ref;
        final widthMm = pt.x / 10.0;
        final heightMm = pt.y / 10.0;

        if (rawName.isEmpty || widthMm <= 10 || heightMm <= 10) {
          continue;
        }

        parsed.add(
          PaperSizeOption(
            paperId: paperId,
            name: rawName,
            widthMm: widthMm,
            heightMm: heightMm,
          ),
        );
      }

      if (parsed.isEmpty) {
        return PaperSizeOption.standardDefaults;
      }

      // Prioritize A4, A5, and Letter at the top for fast shop selection.
      const preferredOrder = [9, 11, 1, 5];
      parsed.sort((a, b) {
        final ia = preferredOrder.indexOf(a.paperId);
        final ib = preferredOrder.indexOf(b.paperId);
        if (ia != -1 || ib != -1) {
          if (ia == -1) return 1;
          if (ib == -1) return -1;
          return ia.compareTo(ib);
        }
        return a.name.compareTo(b.name);
      });

      return parsed;
    } finally {
      calloc.free(idsBuf);
      calloc.free(namesBuf);
      calloc.free(sizesBuf);
    }
  }

  @override
  Future<SpoolerJobLifecycle> checkSpoolerJobStatus({
    required String printerName,
    required int spoolerJobId,
  }) async {
    if (!Platform.isWindows || spoolerJobId <= 0) {
      return SpoolerJobLifecycle.unknown;
    }

    final namePtr = printerName.toNativeUtf16();
    final handlePtr = calloc<IntPtr>();
    try {
      if (_win32.openPrinter(namePtr, handlePtr, nullptr) == 0) {
        return SpoolerJobLifecycle.unknown;
      }
      final hPrinter = handlePtr.value;
      try {
        final neededPtr = calloc<Uint32>();
        try {
          _win32.getJob(hPrinter, spoolerJobId, 1, nullptr, 0, neededPtr);
          final needed = neededPtr.value;
          if (needed == 0) {
            // Once a GDI job finishes spooling to the printer, Windows removes it from GetJob.
            return SpoolerJobLifecycle.clearedFromSpooler;
          }
          final buf = calloc<Uint8>(needed);
          try {
            if (_win32.getJob(hPrinter, spoolerJobId, 1, buf, needed, neededPtr) == 0) {
              return SpoolerJobLifecycle.clearedFromSpooler;
            }
            final status = buf.cast<JobInfo1W>().ref.status;
            if ((status & Win32PrintConstants.jobStatusError) != 0) {
              return SpoolerJobLifecycle.error;
            }
            if ((status & Win32PrintConstants.jobStatusPaperOut) != 0) {
              return SpoolerJobLifecycle.paperOut;
            }
            if ((status & Win32PrintConstants.jobStatusOffline) != 0) {
              return SpoolerJobLifecycle.offline;
            }
            if ((status & Win32PrintConstants.jobStatusPrinting) != 0) {
              return SpoolerJobLifecycle.printing;
            }
            if ((status & Win32PrintConstants.jobStatusSpooling) != 0) {
              return SpoolerJobLifecycle.spooling;
            }
            if ((status & Win32PrintConstants.jobStatusPrinted) != 0) {
              return SpoolerJobLifecycle.clearedFromSpooler;
            }
            return SpoolerJobLifecycle.spooling;
          } finally {
            calloc.free(buf);
          }
        } finally {
          calloc.free(neededPtr);
        }
      } finally {
        _win32.closePrinter(hPrinter);
      }
    } finally {
      calloc.free(namePtr);
      calloc.free(handlePtr);
    }
  }
}
