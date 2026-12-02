import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// Persisted offline workstation configuration stored in local app data.
class PersistedSettingsData {
  const PersistedSettingsData({
    this.shopName = '',
    this.defaultPrinterName,
    this.defaultPaperId = 9,
    this.defaultPaperName = 'A4',
    this.defaultColorMode = 'B&W / Grayscale',
    this.duplexDefault = false,
    this.fitToPageDefault = true,
    this.currencySymbol = '₹',
    this.bwPerPageRate = '',
    this.colorPerPageRate = '',
    this.passportSheetRate = '',
    this.rmbgModelPath,
  });

  final String shopName;
  final String? defaultPrinterName;
  final int defaultPaperId;
  final String defaultPaperName;
  final String defaultColorMode;
  final bool duplexDefault;
  final bool fitToPageDefault;
  final String currencySymbol;
  final String bwPerPageRate;
  final String colorPerPageRate;
  final String passportSheetRate;
  final String? rmbgModelPath;

  PersistedSettingsData copyWith({
    String? shopName,
    String? defaultPrinterName,
    bool clearDefaultPrinter = false,
    int? defaultPaperId,
    String? defaultPaperName,
    String? defaultColorMode,
    bool? duplexDefault,
    bool? fitToPageDefault,
    String? currencySymbol,
    String? bwPerPageRate,
    String? colorPerPageRate,
    String? passportSheetRate,
    String? rmbgModelPath,
    bool clearRmbgModelPath = false,
  }) {
    return PersistedSettingsData(
      shopName: shopName ?? this.shopName,
      defaultPrinterName: clearDefaultPrinter
          ? null
          : (defaultPrinterName ?? this.defaultPrinterName),
      defaultPaperId: defaultPaperId ?? this.defaultPaperId,
      defaultPaperName: defaultPaperName ?? this.defaultPaperName,
      defaultColorMode: defaultColorMode ?? this.defaultColorMode,
      duplexDefault: duplexDefault ?? this.duplexDefault,
      fitToPageDefault: fitToPageDefault ?? this.fitToPageDefault,
      currencySymbol: currencySymbol ?? this.currencySymbol,
      bwPerPageRate: bwPerPageRate ?? this.bwPerPageRate,
      colorPerPageRate: colorPerPageRate ?? this.colorPerPageRate,
      passportSheetRate: passportSheetRate ?? this.passportSheetRate,
      rmbgModelPath: clearRmbgModelPath
          ? null
          : (rmbgModelPath ?? this.rmbgModelPath),
    );
  }

  Map<String, Object?> toJson() => {
    'shopName': shopName,
    'defaultPrinterName': defaultPrinterName,
    'defaultPaperId': defaultPaperId,
    'defaultPaperName': defaultPaperName,
    'defaultColorMode': defaultColorMode,
    'duplexDefault': duplexDefault,
    'fitToPageDefault': fitToPageDefault,
    'currencySymbol': currencySymbol,
    'bwPerPageRate': bwPerPageRate,
    'colorPerPageRate': colorPerPageRate,
    'passportSheetRate': passportSheetRate,
    'rmbgModelPath': rmbgModelPath,
  };

  factory PersistedSettingsData.fromJson(Map<String, dynamic> json) {
    return PersistedSettingsData(
      shopName: (json['shopName'] as String?) ?? '',
      defaultPrinterName: json['defaultPrinterName'] as String?,
      defaultPaperId: (json['defaultPaperId'] as num?)?.toInt() ?? 9,
      defaultPaperName: (json['defaultPaperName'] as String?) ?? 'A4',
      defaultColorMode:
          (json['defaultColorMode'] as String?) ?? 'B&W / Grayscale',
      duplexDefault: (json['duplexDefault'] as bool?) ?? false,
      fitToPageDefault: (json['fitToPageDefault'] as bool?) ?? true,
      currencySymbol: (json['currencySymbol'] as String?) ?? '₹',
      bwPerPageRate: (json['bwPerPageRate'] as String?) ?? '',
      colorPerPageRate: (json['colorPerPageRate'] as String?) ?? '',
      passportSheetRate: (json['passportSheetRate'] as String?) ?? '',
      rmbgModelPath: json['rmbgModelPath'] as String?,
    );
  }
}

abstract interface class LocalSettingsStore {
  Future<PersistedSettingsData> loadSettings();
  Future<void> saveSettings(PersistedSettingsData data);
}

/// File-backed JSON store inside the Windows Application Support directory.
class FileLocalSettingsStore implements LocalSettingsStore {
  FileLocalSettingsStore({String? overrideDirectoryPath})
    : _overrideDirectoryPath = overrideDirectoryPath;

  final String? _overrideDirectoryPath;
  Future<void> _writeQueue = Future<void>.value();

  Future<File?> _resolveFile() async {
    try {
      final dirPath = _overrideDirectoryPath ??
          (await getApplicationSupportDirectory()).path;
      final dir = Directory(dirPath);
      if (!await dir.exists()) {
        await dir.create(recursive: true);
      }
      return File(p.join(dir.path, 'printdesk_settings.json'));
    } catch (_) {
      return null;
    }
  }

  @override
  Future<PersistedSettingsData> loadSettings() async {
    await _writeQueue;
    try {
      final file = await _resolveFile();
      if (file == null || !await file.exists()) {
        return const PersistedSettingsData();
      }
      final raw = await file.readAsString();
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        return PersistedSettingsData.fromJson(decoded);
      }
      return const PersistedSettingsData();
    } catch (_) {
      return const PersistedSettingsData();
    }
  }

  @override
  Future<void> saveSettings(PersistedSettingsData data) {
    final next = _writeQueue.then((_) async {
      try {
        final file = await _resolveFile();
        if (file == null) {
          return;
        }
        await file.writeAsString(jsonEncode(data.toJson()), flush: true);
      } catch (_) {
        // Ignore storage errors gracefully in restricted/test environments.
      }
    });
    _writeQueue = next.catchError((_) {});
    return next;
  }
}

/// Lightweight in-memory store useful for isolated unit and widget tests.
class MemoryLocalSettingsStore implements LocalSettingsStore {
  MemoryLocalSettingsStore([
    PersistedSettingsData initial = const PersistedSettingsData(),
  ]) : _data = initial;

  PersistedSettingsData _data;

  @override
  Future<PersistedSettingsData> loadSettings() async => _data;

  @override
  Future<void> saveSettings(PersistedSettingsData data) async {
    _data = data;
  }
}
