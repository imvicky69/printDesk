# PrintDesk Windows Printing Engine — Driver Limitations & Testing Checklist

## Architecture Overview
- **Printer Discovery & Capabilities**: `Win32PrinterService` combines `EnumPrinters` / `GetDefaultPrinter` with Win32 `OpenPrinterW`, `GetPrinterW`, and `DeviceCapabilitiesW` (`DC_PAPERS`, `DC_PAPERNAMES`, `DC_PAPERSIZE`, `DC_DUPLEX`, `DC_COLORDEVICE`, `DC_COPIES`).
- **Direct Printing Engine**: `Win32PrintEngine` builds a driver-merged `DEVMODEW` via `DocumentPropertiesW` (`DM_IN_BUFFER | DM_OUT_BUFFER`), opens a `WINSPOOL` device context via `CreateDCW`, and streams rasterized sheets via `StartDocW` → `StartPage` → `StretchDIBits` → `EndPage` → `EndDoc`.
- **WYSIWYG Consistency**: `PrintLayoutRenderer` uses the same `computePagePlacement` geometry and grayscale luminance conversion for both on-screen preview and physical GDI printing.

## Known Windows Printer-Driver Limitations
1. **Spooler Acceptance vs. Physical Completion**:
   - Windows `EndDoc` confirms only that the Windows Print Spooler accepted the job (returning `spoolerJobId`). Most GDI/consumer USB and network drivers do not report guaranteed physical page exit once the job leaves the Windows spooler (`GetJobW` removes completed jobs immediately after spooling).
2. **Virtual Prompt Drivers (`Microsoft Print to PDF`, `Microsoft XPS Document Writer`)**:
   - Because these drivers use `PORTPROMPT:`, Windows itself displays a file-save dialog when `DOCINFO.lpszOutput` is `NULL`. Physical hardware printers (`USB001`, `WSD-*`, `IP_*`) print silently without any dialog.
3. **Driver `DEVMODE` Compliance**:
   - Some legacy or host-based GDI printer drivers ignore `dmColor = DMCOLOR_MONOCHROME` or `dmCopies > 1` when `DC_COLORDEVICE` / `DC_COPIES` are misreported. PrintDesk mitigates this by:
     - Converting image pixels to true grayscale in `PrintLayoutRenderer` when **Grayscale** is selected.
     - Falling back to software page-loop copies when `DC_COPIES <= 1`.
4. **Unprintable Hardware Margins**:
   - `Win32PrintEngine` maps sheets to `PHYSICALWIDTH × PHYSICALHEIGHT` offset by `-PHYSICALOFFSETX / -PHYSICALOFFSETY`. In **Actual size** mode, content extending into a printer's non-printable hardware edge (~3–5 mm on most laser/inkjet units) is clipped by the hardware.
5. **Memory Footprint for High-Page PDFs**:
   - Pages are rasterized sequentially at up to 300 DPI via PDFium (`Printing.raster`) one page at a time to bound memory usage (~35–70 MB per page), rather than sending raw PostScript/PCL pass-through.

## Physical Printer Testing Checklist
- [ ] **Printer Discovery**: Open **Settings** and confirm all local USB, network/WSD, and virtual printers appear with accurate availability (`Ready`, `Offline`, `Paused`, `Error`) and **Windows Default** badge.
- [ ] **Persistent Default Printer**: Select a different printer in **Settings → Set Default**, close and relaunch `printdesk.exe`, and confirm the saved default printer persists.
- [ ] **Capability Enforcement**:
  - [ ] Select a monochrome-only printer and verify **Color** mode is disabled/locked to **Grayscale**.
  - [ ] Select a simplex-only printer and verify **Duplex** options are disabled.
  - [ ] Verify supported paper sizes (`A4`, `A5`, `Letter`, etc.) match the driver's tray capabilities.
- [ ] **Multi-File Import & Drag-and-Drop**:
  - [ ] Click **Add Files** and import multiple `.pdf`, `.jpg`, and `.png` files simultaneously.
  - [ ] Drag and drop mixed valid + unsupported files from Windows Explorer; verify valid files enqueue with thumbnails and page counts while unsupported files show a non-crashing warning.
- [ ] **Accurate Preview Verification**:
  - [ ] Toggle **Portrait / Landscape**, **Grayscale / Color**, **Fit to page / Actual size**, and custom **Page Range** (e.g. `1-2, 4`) and confirm preview updates accurately before printing.
- [ ] **Direct Silent Printing (No System Dialog)**:
  - [ ] Click **Print** on a physical printer and confirm it spools immediately without opening the Windows print dialog, displaying `Spooler Accepted • Job #<id>`.
- [ ] **Copies, Duplex & Scaling on Paper**:
  - [ ] Print 2 copies of a 2-page PDF in **Portrait**, **Fit to page**, **Grayscale**, and verify physical output matches preview.
  - [ ] Repeat with **Landscape**, **Actual size**, and **Duplex (Long edge)** on a duplex-capable printer.
- [ ] **Error Handling, Retries & Duplicate Guard**:
  - [ ] Pause or disconnect a printer, click **Refresh Printers**, and verify PrintDesk blocks submission cleanly.
  - [ ] Simulate a failed submission, reconnect the printer, and click **Retry Direct Print**.
  - [ ] Click **Print Again** on an already-accepted job and confirm the **Confirm Repeat Print** guard dialog prevents accidental double-printing.
