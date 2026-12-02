import 'package:flutter/material.dart';

import '../core/theme/app_theme.dart';
import '../features/photo_studio/domain/background_removal_engine.dart';
import '../features/printing/data/local_settings_store.dart';
import '../features/printing/domain/print_service.dart';
import 'navigation/app_shell.dart';
import 'navigation/app_shell_controller.dart';

/// Root application widget for PrintDesk by xweet.
class PrintDeskApp extends StatelessWidget {
  const PrintDeskApp({
    super.key,
    this.shellController,
    this.printerService,
    this.printEngine,
    this.settingsStore,
    this.backgroundRemovalEngine,
    this.autoInitializeSettings = true,
  });

  final AppShellController? shellController;
  final PrinterDiscoveryService? printerService;
  final PrintSpoolerEngine? printEngine;
  final LocalSettingsStore? settingsStore;
  final BackgroundRemovalEngine? backgroundRemovalEngine;
  final bool autoInitializeSettings;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'PrintDesk by xweet',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      home: AppShell(
        shellController: shellController,
        printerService: printerService,
        printEngine: printEngine,
        settingsStore: settingsStore,
        backgroundRemovalEngine: backgroundRemovalEngine,
        autoInitializeSettings: autoInitializeSettings,
      ),
    );
  }
}
