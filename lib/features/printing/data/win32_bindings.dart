import 'dart:ffi';
import 'dart:io';

import 'package:ffi/ffi.dart';

/// Native Win32 struct definitions for Windows Spooler and GDI printing APIs.
final class PrinterInfo2W extends Struct {
  external Pointer<Utf16> pServerName;
  external Pointer<Utf16> pPrinterName;
  external Pointer<Utf16> pShareName;
  external Pointer<Utf16> pPortName;
  external Pointer<Utf16> pDriverName;
  external Pointer<Utf16> pComment;
  external Pointer<Utf16> pLocation;
  external Pointer<Uint8> pDevMode;
  external Pointer<Utf16> pSepFile;
  external Pointer<Utf16> pPrintProcessor;
  external Pointer<Utf16> pDatatype;
  external Pointer<Utf16> pParameters;
  external Pointer<Void> pSecurityDescriptor;
  @Uint32()
  external int attributes;
  @Uint32()
  external int priority;
  @Uint32()
  external int defaultPriority;
  @Uint32()
  external int startTime;
  @Uint32()
  external int untilTime;
  @Uint32()
  external int status;
  @Uint32()
  external int cJobs;
  @Uint32()
  external int averagePpm;
}

final class WinPoint extends Struct {
  @Int32()
  external int x;
  @Int32()
  external int y;
}

final class DocInfoW extends Struct {
  @Int32()
  external int cbSize;
  external Pointer<Utf16> lpszDocName;
  external Pointer<Utf16> lpszOutput;
  external Pointer<Utf16> lpszDatatype;
  @Uint32()
  external int fwType;
}

final class BitmapInfoHeader extends Struct {
  @Uint32()
  external int biSize;
  @Int32()
  external int biWidth;
  @Int32()
  external int biHeight;
  @Uint16()
  external int biPlanes;
  @Uint16()
  external int biBitCount;
  @Uint32()
  external int biCompression;
  @Uint32()
  external int biSizeImage;
  @Int32()
  external int biXPelsPerMeter;
  @Int32()
  external int biYPelsPerMeter;
  @Uint32()
  external int biClrUsed;
  @Uint32()
  external int biClrImportant;
}

final class SystemTime extends Struct {
  @Uint16()
  external int wYear;
  @Uint16()
  external int wMonth;
  @Uint16()
  external int wDayOfWeek;
  @Uint16()
  external int wDay;
  @Uint16()
  external int wHour;
  @Uint16()
  external int wMinute;
  @Uint16()
  external int wSecond;
  @Uint16()
  external int wMilliseconds;
}

final class JobInfo1W extends Struct {
  @Uint32()
  external int jobId;
  external Pointer<Utf16> pPrinterName;
  external Pointer<Utf16> pMachineName;
  external Pointer<Utf16> pUserName;
  external Pointer<Utf16> pDocument;
  external Pointer<Utf16> pDatatype;
  external Pointer<Utf16> pStatus;
  @Uint32()
  external int status;
  @Uint32()
  external int priority;
  @Uint32()
  external int position;
  @Uint32()
  external int totalPages;
  @Uint32()
  external int pagesPrinted;
  external SystemTime submitted;
}

// Win32 DEVMODEW byte offsets (Unicode, 64-bit & 32-bit Windows).
abstract final class DevModeOffsets {
  static const int dmFields = 72;
  static const int dmOrientation = 76;
  static const int dmPaperSize = 78;
  static const int dmPaperLength = 80;
  static const int dmPaperWidth = 82;
  static const int dmScale = 84;
  static const int dmCopies = 86;
  static const int dmColor = 92;
  static const int dmDuplex = 94;
}

abstract final class Win32PrintConstants {
  // DeviceCapabilitiesW flags
  static const int dcPapers = 2;
  static const int dcPaperSize = 3;
  static const int dcDuplex = 7;
  static const int dcPaperNames = 16;
  static const int dcOrientation = 17;
  static const int dcCopies = 18;
  static const int dcColorDevice = 32;
  static const int dcError = 0xFFFFFFFF;

  // DocumentPropertiesW flags
  static const int dmOutBuffer = 2;
  static const int dmInBuffer = 8;

  // DEVMODE dmFields bits
  static const int dmOrientationBit = 0x00000001;
  static const int dmPaperSizeBit = 0x00000002;
  static const int dmPaperLengthBit = 0x00000004;
  static const int dmPaperWidthBit = 0x00000008;
  static const int dmCopiesBit = 0x00000100;
  static const int dmColorBit = 0x00000800;
  static const int dmDuplexBit = 0x00001000;

  // DEVMODE values
  static const int dmOrientPortrait = 1;
  static const int dmOrientLandscape = 2;
  static const int dmColorMonochrome = 1;
  static const int dmColorColor = 2;
  static const int dmDupSimplex = 1;
  static const int dmDupVertical = 2;
  static const int dmDupHorizontal = 3;

  // PRINTER_INFO_2 Status flags
  static const int printerStatusPaused = 0x00000001;
  static const int printerStatusError = 0x00000002;
  static const int printerStatusPaperJam = 0x00000008;
  static const int printerStatusPaperOut = 0x00000010;
  static const int printerStatusOffline = 0x00000080;
  static const int printerStatusDoorOpen = 0x00400000;
  static const int printerStatusNotAvailable = 0x00001000;

  // JOB_INFO_1 Status flags
  static const int jobStatusPaused = 0x00000001;
  static const int jobStatusError = 0x00000002;
  static const int jobStatusSpooling = 0x00000008;
  static const int jobStatusPrinting = 0x00000010;
  static const int jobStatusOffline = 0x00000020;
  static const int jobStatusPaperOut = 0x00000040;
  static const int jobStatusPrinted = 0x00000080;

  // GDI GetDeviceCaps indices
  static const int horzRes = 8;
  static const int vertRes = 10;
  static const int logPixelsX = 88;
  static const int logPixelsY = 90;
  static const int physicalWidth = 110;
  static const int physicalHeight = 111;
  static const int physicalOffsetX = 112;
  static const int physicalOffsetY = 113;

  // StretchDIBits / DIB constants
  static const int biRgb = 0;
  static const int dibRgbColors = 0;
  static const int srcCopy = 0x00CC0020;
  static const int halftone = 4;

  // Win32 error codes
  static const int errorInsufficientBuffer = 122;
}

typedef _OpenPrinterNative = Int32 Function(
  Pointer<Utf16> pPrinterName,
  Pointer<IntPtr> phPrinter,
  Pointer<Void> pDefault,
);
typedef OpenPrinterDart = int Function(
  Pointer<Utf16> pPrinterName,
  Pointer<IntPtr> phPrinter,
  Pointer<Void> pDefault,
);

typedef _ClosePrinterNative = Int32 Function(IntPtr hPrinter);
typedef ClosePrinterDart = int Function(int hPrinter);

typedef _GetPrinterNative = Int32 Function(
  IntPtr hPrinter,
  Uint32 level,
  Pointer<Uint8> pPrinter,
  Uint32 cbBuf,
  Pointer<Uint32> pcbNeeded,
);
typedef GetPrinterDart = int Function(
  int hPrinter,
  int level,
  Pointer<Uint8> pPrinter,
  int cbBuf,
  Pointer<Uint32> pcbNeeded,
);

typedef _GetJobNative = Int32 Function(
  IntPtr hPrinter,
  Uint32 jobId,
  Uint32 level,
  Pointer<Uint8> pJob,
  Uint32 cbBuf,
  Pointer<Uint32> pcbNeeded,
);
typedef GetJobDart = int Function(
  int hPrinter,
  int jobId,
  int level,
  Pointer<Uint8> pJob,
  int cbBuf,
  Pointer<Uint32> pcbNeeded,
);

typedef _DeviceCapabilitiesNative = Uint32 Function(
  Pointer<Utf16> pDevice,
  Pointer<Utf16> pPort,
  Uint16 fwCapability,
  Pointer<Uint8> pOutput,
  Pointer<Uint8> pDevMode,
);
typedef DeviceCapabilitiesDart = int Function(
  Pointer<Utf16> pDevice,
  Pointer<Utf16> pPort,
  int fwCapability,
  Pointer<Uint8> pOutput,
  Pointer<Uint8> pDevMode,
);

typedef _DocumentPropertiesNative = Int32 Function(
  IntPtr hWnd,
  IntPtr hPrinter,
  Pointer<Utf16> pDeviceName,
  Pointer<Uint8> pDevModeOutput,
  Pointer<Uint8> pDevModeInput,
  Uint32 fMode,
);
typedef DocumentPropertiesDart = int Function(
  int hWnd,
  int hPrinter,
  Pointer<Utf16> pDeviceName,
  Pointer<Uint8> pDevModeOutput,
  Pointer<Uint8> pDevModeInput,
  int fMode,
);

typedef _CreateDCNative = IntPtr Function(
  Pointer<Utf16> pwszDriver,
  Pointer<Utf16> pwszDevice,
  Pointer<Utf16> pszPort,
  Pointer<Uint8> pdm,
);
typedef CreateDCDart = int Function(
  Pointer<Utf16> pwszDriver,
  Pointer<Utf16> pwszDevice,
  Pointer<Utf16> pszPort,
  Pointer<Uint8> pdm,
);

typedef _DeleteDCNative = Int32 Function(IntPtr hdc);
typedef DeleteDCDart = int Function(int hdc);

typedef _GetDeviceCapsNative = Int32 Function(IntPtr hdc, Int32 index);
typedef GetDeviceCapsDart = int Function(int hdc, int index);

typedef _StartDocNative = Int32 Function(IntPtr hdc, Pointer<DocInfoW> lpdi);
typedef StartDocDart = int Function(int hdc, Pointer<DocInfoW> lpdi);

typedef _EndDocNative = Int32 Function(IntPtr hdc);
typedef EndDocDart = int Function(int hdc);

typedef _AbortDocNative = Int32 Function(IntPtr hdc);
typedef AbortDocDart = int Function(int hdc);

typedef _StartPageNative = Int32 Function(IntPtr hdc);
typedef StartPageDart = int Function(int hdc);

typedef _EndPageNative = Int32 Function(IntPtr hdc);
typedef EndPageDart = int Function(int hdc);

typedef _SetStretchBltModeNative = Int32 Function(IntPtr hdc, Int32 mode);
typedef SetStretchBltModeDart = int Function(int hdc, int mode);

typedef _SetBrushOrgExNative = Int32 Function(
  IntPtr hdc,
  Int32 x,
  Int32 y,
  Pointer<WinPoint> lppt,
);
typedef SetBrushOrgExDart = int Function(
  int hdc,
  int x,
  int y,
  Pointer<WinPoint> lppt,
);

typedef _StretchDIBitsNative = Int32 Function(
  IntPtr hdc,
  Int32 xDest,
  Int32 yDest,
  Int32 destWidth,
  Int32 destHeight,
  Int32 xSrc,
  Int32 ySrc,
  Int32 srcWidth,
  Int32 srcHeight,
  Pointer<Uint8> lpBits,
  Pointer<BitmapInfoHeader> lpbmi,
  Uint32 iUsage,
  Uint32 rop,
);
typedef StretchDIBitsDart = int Function(
  int hdc,
  int xDest,
  int yDest,
  int destWidth,
  int destHeight,
  int xSrc,
  int ySrc,
  int srcWidth,
  int srcHeight,
  Pointer<Uint8> lpBits,
  Pointer<BitmapInfoHeader> lpbmi,
  int iUsage,
  int rop,
);

typedef _GetLastErrorNative = Uint32 Function();
typedef GetLastErrorDart = int Function();

/// Lazy-loaded Win32 printing bindings for `winspool.drv`, `gdi32.dll`, and `kernel32.dll`.
class Win32PrintBindings {
  Win32PrintBindings._() {
    final winspool = DynamicLibrary.open('winspool.drv');
    final gdi32 = DynamicLibrary.open('gdi32.dll');
    final kernel32 = DynamicLibrary.open('kernel32.dll');

    openPrinter = winspool
        .lookupFunction<_OpenPrinterNative, OpenPrinterDart>('OpenPrinterW');
    closePrinter = winspool
        .lookupFunction<_ClosePrinterNative, ClosePrinterDart>('ClosePrinter');
    getPrinter = winspool
        .lookupFunction<_GetPrinterNative, GetPrinterDart>('GetPrinterW');
    getJob = winspool.lookupFunction<_GetJobNative, GetJobDart>('GetJobW');
    deviceCapabilities = winspool.lookupFunction<_DeviceCapabilitiesNative,
        DeviceCapabilitiesDart>('DeviceCapabilitiesW');
    documentProperties = winspool.lookupFunction<_DocumentPropertiesNative,
        DocumentPropertiesDart>('DocumentPropertiesW');

    createDC = gdi32.lookupFunction<_CreateDCNative, CreateDCDart>('CreateDCW');
    deleteDC = gdi32.lookupFunction<_DeleteDCNative, DeleteDCDart>('DeleteDC');
    getDeviceCaps = gdi32
        .lookupFunction<_GetDeviceCapsNative, GetDeviceCapsDart>('GetDeviceCaps');
    startDoc = gdi32.lookupFunction<_StartDocNative, StartDocDart>('StartDocW');
    endDoc = gdi32.lookupFunction<_EndDocNative, EndDocDart>('EndDoc');
    abortDoc = gdi32.lookupFunction<_AbortDocNative, AbortDocDart>('AbortDoc');
    startPage =
        gdi32.lookupFunction<_StartPageNative, StartPageDart>('StartPage');
    endPage = gdi32.lookupFunction<_EndPageNative, EndPageDart>('EndPage');
    setStretchBltMode = gdi32.lookupFunction<_SetStretchBltModeNative,
        SetStretchBltModeDart>('SetStretchBltMode');
    setBrushOrgEx = gdi32
        .lookupFunction<_SetBrushOrgExNative, SetBrushOrgExDart>('SetBrushOrgEx');
    stretchDIBits = gdi32
        .lookupFunction<_StretchDIBitsNative, StretchDIBitsDart>('StretchDIBits');

    getLastError = kernel32
        .lookupFunction<_GetLastErrorNative, GetLastErrorDart>('GetLastError');
  }

  static Win32PrintBindings? _instance;

  static Win32PrintBindings get instance {
    if (!Platform.isWindows) {
      throw UnsupportedError('Win32PrintBindings is only supported on Windows.');
    }
    return _instance ??= Win32PrintBindings._();
  }

  late final OpenPrinterDart openPrinter;
  late final ClosePrinterDart closePrinter;
  late final GetPrinterDart getPrinter;
  late final GetJobDart getJob;
  late final DeviceCapabilitiesDart deviceCapabilities;
  late final DocumentPropertiesDart documentProperties;

  late final CreateDCDart createDC;
  late final DeleteDCDart deleteDC;
  late final GetDeviceCapsDart getDeviceCaps;
  late final StartDocDart startDoc;
  late final EndDocDart endDoc;
  late final AbortDocDart abortDoc;
  late final StartPageDart startPage;
  late final EndPageDart endPage;
  late final SetStretchBltModeDart setStretchBltMode;
  late final SetBrushOrgExDart setBrushOrgEx;
  late final StretchDIBitsDart stretchDIBits;

  late final GetLastErrorDart getLastError;
}
