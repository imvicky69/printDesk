import 'package:flutter/foundation.dart';

import '../../printing/data/local_settings_store.dart';
import '../../printing/domain/print_job_config.dart';
import '../../printing/domain/print_service.dart';
import '../../printing/domain/printer_device.dart';

/// Coordinates persisted shop settings, installed Windows printers, and defaults.
class SettingsController extends ChangeNotifier {
  SettingsController({
    LocalSettingsStore? store,
    PrinterDiscoveryService? printerService,
  }) : _store = store ?? FileLocalSettingsStore(),
       _printerService = printerService;

  final LocalSettingsStore _store;
  final PrinterDiscoveryService? _printerService;

  PersistedSettingsData _data = const PersistedSettingsData();
  List<PrinterDevice> _printers = const [];
  bool _isLoadingPrinters = false;
  String? _printerError;
  bool _initialized = false;

  bool get initialized => _initialized;
  String get shopName => _data.shopName;
  String? get savedDefaultPrinterName => _data.defaultPrinterName;
  int get defaultPaperId => _data.defaultPaperId;
  String get defaultPaper => _data.defaultPaperName;
  String get defaultColorMode => _data.defaultColorMode;
  bool get duplexDefault => _data.duplexDefault;
  bool get fitToPageDefault => _data.fitToPageDefault;
  String get currencySymbol => _data.currencySymbol;
  String get bwPerPageRate => _data.bwPerPageRate;
  String get colorPerPageRate => _data.colorPerPageRate;
  String get passportSheetRate => _data.passportSheetRate;
  String? get rmbgModelPath => _data.rmbgModelPath;

  List<PrinterDevice> get printers => _printers;
  bool get isLoadingPrinters => _isLoadingPrinters;
  String? get printerError => _printerError;

  PrinterDevice? findPrinterByName(String? name) {
    if (name == null || name.isEmpty) {
      return null;
    }
    for (final printer in _printers) {
      if (printer.name == name) {
        return printer;
      }
    }
    return null;
  }

  /// Resolves PrintDesk's configured default printer, falling back to the
  /// Windows system default printer if no custom default is saved.
  PrinterDevice? get effectiveDefaultPrinter {
    final saved = findPrinterByName(_data.defaultPrinterName);
    if (saved != null) {
      return saved;
    }
    for (final printer in _printers) {
      if (printer.isSystemDefault) {
        return printer;
      }
    }
    return _printers.isNotEmpty ? _printers.first : null;
  }

  bool get isSavedDefaultPrinterMissing {
    final savedName = _data.defaultPrinterName;
    if (savedName == null || savedName.isEmpty) {
      return false;
    }
    return findPrinterByName(savedName) == null;
  }

  PrintJobConfig buildDefaultJobConfig({PrinterDevice? targetPrinter}) {
    final printer = targetPrinter ?? effectiveDefaultPrinter;
    final paper =
        printer?.capabilities.resolvePaperSize(_data.defaultPaperId) ??
        PaperSizeOption.standardDefaults.firstWhere(
          (p) => p.paperId == _data.defaultPaperId,
          orElse: () => PaperSizeOption.a4,
        );

    final color = _data.defaultColorMode == 'Color'
        ? PrintColorOption.color
        : PrintColorOption.grayscale;
    final duplex = _data.duplexDefault
        ? PrintDuplexMode.longEdge
        : PrintDuplexMode.simplex;
    final scale = _data.fitToPageDefault
        ? PrintScaleMode.fitToPage
        : PrintScaleMode.actualSize;

    final raw = PrintJobConfig(
      printerName: printer?.name ?? _data.defaultPrinterName,
      copies: 1,
      pageRangeText: '',
      paperSize: paper,
      orientation: PrintOrientation.portrait,
      colorOption: color,
      duplexMode: duplex,
      scaleMode: scale,
    );

    return raw.constrainTo(printer);
  }

  Future<void> initialize() async {
    _data = await _store.loadSettings();
    _initialized = true;
    notifyListeners();
    await refreshPrinters();
  }

  Future<void> refreshPrinters() async {
    final service = _printerService;
    if (service == null) {
      return;
    }
    _isLoadingPrinters = true;
    _printerError = null;
    notifyListeners();

    try {
      _printers = await service.listPrinters();
    } catch (error) {
      _printerError = 'Failed to query Windows printers: $error';
    } finally {
      _isLoadingPrinters = false;
      notifyListeners();
    }
  }

  Future<void> setDefaultPrinter(String? printerName) async {
    if (printerName == null || printerName.isEmpty) {
      _data = _data.copyWith(clearDefaultPrinter: true);
    } else {
      _data = _data.copyWith(defaultPrinterName: printerName);
    }
    notifyListeners();
    await _store.saveSettings(_data);
  }

  void updateShopName(String value) {
    _data = _data.copyWith(shopName: value);
    notifyListeners();
    _store.saveSettings(_data);
  }

  void updateDefaultPaper(String value) {
    final matched = PaperSizeOption.standardDefaults.firstWhere(
      (p) => p.name == value,
      orElse: () => PaperSizeOption.a4,
    );
    _data = _data.copyWith(
      defaultPaperId: matched.paperId,
      defaultPaperName: matched.name,
    );
    notifyListeners();
    _store.saveSettings(_data);
  }

  void updateDefaultColorMode(String value) {
    _data = _data.copyWith(defaultColorMode: value);
    notifyListeners();
    _store.saveSettings(_data);
  }

  void updateDuplexDefault(bool value) {
    _data = _data.copyWith(duplexDefault: value);
    notifyListeners();
    _store.saveSettings(_data);
  }

  void updateFitToPageDefault(bool value) {
    _data = _data.copyWith(fitToPageDefault: value);
    notifyListeners();
    _store.saveSettings(_data);
  }

  void updateCurrencySymbol(String value) {
    _data = _data.copyWith(currencySymbol: value);
    notifyListeners();
    _store.saveSettings(_data);
  }

  void updateBwRate(String value) {
    _data = _data.copyWith(bwPerPageRate: value);
    notifyListeners();
    _store.saveSettings(_data);
  }

  void updateColorRate(String value) {
    _data = _data.copyWith(colorPerPageRate: value);
    notifyListeners();
    _store.saveSettings(_data);
  }

  void updatePassportSheetRate(String value) {
    _data = _data.copyWith(passportSheetRate: value);
    notifyListeners();
    _store.saveSettings(_data);
  }

  Future<void> setRmbgModelPath(String? path) async {
    if (path == null || path.isEmpty) {
      _data = _data.copyWith(clearRmbgModelPath: true);
    } else {
      _data = _data.copyWith(rmbgModelPath: path);
    }
    notifyListeners();
    await _store.saveSettings(_data);
  }
}
