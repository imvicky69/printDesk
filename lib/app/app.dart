import 'package:flutter/material.dart';

import '../core/theme/app_colors.dart';
import '../core/theme/app_theme.dart';
import '../features/cloud/presentation/shop_cloud_controller.dart';
import '../features/cloud/presentation/widgets/shop_login_page.dart';
import '../features/photo_studio/domain/background_removal_engine.dart';
import '../features/printing/data/local_settings_store.dart';
import '../features/printing/domain/print_service.dart';
import 'navigation/app_shell.dart';
import 'navigation/app_shell_controller.dart';

/// Root application widget for PrintDesk by xweet.
class PrintDeskApp extends StatefulWidget {
  const PrintDeskApp({
    super.key,
    this.shellController,
    this.printerService,
    this.printEngine,
    this.settingsStore,
    this.backgroundRemovalEngine,
    this.cloudController,
    this.enableAuthGate = false,
    this.autoInitializeSettings = true,
  });

  final AppShellController? shellController;
  final PrinterDiscoveryService? printerService;
  final PrintSpoolerEngine? printEngine;
  final LocalSettingsStore? settingsStore;
  final BackgroundRemovalEngine? backgroundRemovalEngine;
  final ShopCloudController? cloudController;
  final bool enableAuthGate;
  final bool autoInitializeSettings;

  @override
  State<PrintDeskApp> createState() => _PrintDeskAppState();
}

class _PrintDeskAppState extends State<PrintDeskApp> {
  late final ShopCloudController _cloudController;
  late final bool _ownsCloudController;

  @override
  void initState() {
    super.initState();
    _ownsCloudController = widget.cloudController == null;
    _cloudController = widget.cloudController ??
        ShopCloudController(enableCloudSync: widget.enableAuthGate);
    if (widget.enableAuthGate && widget.cloudController == null) {
      _cloudController.initialize();
    }
  }

  @override
  void dispose() {
    if (_ownsCloudController) {
      _cloudController.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'PrintDesk by xweet',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      home: widget.enableAuthGate
          ? ListenableBuilder(
              listenable: _cloudController,
              builder: (context, _) {
                final gate = _cloudController.gateState;
                if (gate == CloudAuthGateState.checking) {
                  return const Scaffold(
                    backgroundColor: AppColors.canvas,
                    body: Center(
                      child: CircularProgressIndicator(),
                    ),
                  );
                }
                if (gate == CloudAuthGateState.unauthenticated ||
                    gate == CloudAuthGateState.needsOnboarding) {
                  return ShopLoginPage(controller: _cloudController);
                }
                return AppShell(
                  shellController: widget.shellController,
                  printerService: widget.printerService,
                  printEngine: widget.printEngine,
                  settingsStore: widget.settingsStore,
                  backgroundRemovalEngine: widget.backgroundRemovalEngine,
                  cloudController: _cloudController,
                  autoInitializeSettings: widget.autoInitializeSettings,
                );
              },
            )
          : AppShell(
              shellController: widget.shellController,
              printerService: widget.printerService,
              printEngine: widget.printEngine,
              settingsStore: widget.settingsStore,
              backgroundRemovalEngine: widget.backgroundRemovalEngine,
              cloudController: _cloudController,
              autoInitializeSettings: widget.autoInitializeSettings,
            ),
    );
  }
}
