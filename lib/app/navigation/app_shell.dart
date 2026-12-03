import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_typography.dart';
import '../../core/widgets/app_sidebar.dart';
import '../../core/widgets/status_badge.dart';
import '../../features/cloud/presentation/shop_cloud_controller.dart';
import '../../features/cloud/presentation/widgets/counter_qr_dialog.dart';
import '../../features/document_tools/presentation/document_tools_page.dart';
import '../../features/history/presentation/history_controller.dart';
import '../../features/history/presentation/history_page.dart';
import '../../features/overview/presentation/overview_page.dart';
import '../../features/photo_studio/data/rmbg_onnx_engine.dart';
import '../../features/photo_studio/domain/background_removal_engine.dart';
import '../../features/photo_studio/presentation/photo_studio_controller.dart';
import '../../features/photo_studio/presentation/photo_studio_page.dart';
import '../../features/print_queue/presentation/print_queue_controller.dart';
import '../../features/print_queue/presentation/print_queue_page.dart';
import '../../features/printing/data/local_settings_store.dart';
import '../../features/printing/data/win32_print_engine.dart';
import '../../features/printing/data/win32_printer_service.dart';
import '../../features/printing/domain/print_service.dart';
import '../../features/settings/presentation/settings_controller.dart';
import '../../features/settings/presentation/settings_page.dart';
import 'app_destination.dart';
import 'app_shell_controller.dart';

/// Primary desktop shell combining sidebar navigation, top utility bar,
/// active workspace view, and bottom workstation status strip.
class AppShell extends StatefulWidget {
  const AppShell({
    super.key,
    this.shellController,
    this.printerService,
    this.printEngine,
    this.settingsStore,
    this.backgroundRemovalEngine,
    this.cloudController,
    this.autoInitializeSettings = true,
  });

  final AppShellController? shellController;
  final PrinterDiscoveryService? printerService;
  final PrintSpoolerEngine? printEngine;
  final LocalSettingsStore? settingsStore;
  final BackgroundRemovalEngine? backgroundRemovalEngine;
  final ShopCloudController? cloudController;
  final bool autoInitializeSettings;

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  late final AppShellController _shellController;
  late final bool _ownsShellController;
  late final PrinterDiscoveryService _printerService;
  late final PrintSpoolerEngine _printEngine;
  late final HistoryController _historyController;
  late final SettingsController _settingsController;
  late final PrintQueueController _printQueueController;
  late final PhotoStudioController _photoStudioController;
  late final ShopCloudController _cloudController;
  late final bool _ownsCloudController;

  @override
  void initState() {
    super.initState();
    _ownsShellController = widget.shellController == null;
    _shellController = widget.shellController ?? AppShellController();
    _ownsCloudController = widget.cloudController == null;
    _cloudController = widget.cloudController ??
        ShopCloudController(enableCloudSync: false);
    _printerService = widget.printerService ?? Win32PrinterService();
    _printEngine = widget.printEngine ?? Win32PrintEngine();
    _historyController = HistoryController(printerService: _printerService);
    _settingsController = SettingsController(
      store: widget.settingsStore ?? FileLocalSettingsStore(),
      printerService: _printerService,
    );
    _printQueueController = PrintQueueController(
      settingsController: _settingsController,
      historyController: _historyController,
      printEngine: _printEngine,
      printerService: _printerService,
    );
    _photoStudioController = PhotoStudioController(
      settingsController: _settingsController,
      printQueueController: _printQueueController,
      backgroundRemovalEngine:
          widget.backgroundRemovalEngine ?? RmbgOnnxEngine(),
    );

    _cloudController.attachWorkspaces(
      printQueueController: _printQueueController,
      photoStudioController: _photoStudioController,
      settingsController: _settingsController,
    );

    if (widget.autoInitializeSettings) {
      _settingsController.initialize().then((_) {
        if (mounted) {
          _photoStudioController.initialize();
        }
      });
    } else {
      _photoStudioController.initialize();
    }
  }

  @override
  void dispose() {
    if (_ownsShellController) {
      _shellController.dispose();
    }
    if (_ownsCloudController) {
      _cloudController.dispose();
    }
    _photoStudioController.dispose();
    _printQueueController.dispose();
    _settingsController.dispose();
    _historyController.dispose();
    super.dispose();
  }

  void _openCounterQrDialog() {
    showDialog<void>(
      context: context,
      builder: (context) => CounterQrDialog(controller: _cloudController),
    );
  }

  Widget _buildWorkspace(AppDestination destination) {
    return switch (destination) {
      AppDestination.overview => OverviewPage(
        printQueueController: _printQueueController,
        historyController: _historyController,
        settingsController: _settingsController,
        onNavigate: _shellController.selectDestination,
      ),
      AppDestination.printQueue => PrintQueuePage(
        controller: _printQueueController,
        settingsController: _settingsController,
        onOpenSettings: () =>
            _shellController.selectDestination(AppDestination.settings),
        onOpenImageInPhotoStudio: (filePath) {
          _shellController.selectDestination(AppDestination.photoStudio);
          _photoStudioController.importPortraitFile(filePath);
        },
      ),
      AppDestination.photoStudio => PhotoStudioPage(
        controller: _photoStudioController,
        onGoToQueue: () =>
            _shellController.selectDestination(AppDestination.printQueue),
      ),
      AppDestination.documentTools => const DocumentToolsPage(),
      AppDestination.history => HistoryPage(
        controller: _historyController,
        onGoToQueue: () =>
            _shellController.selectDestination(AppDestination.printQueue),
      ),
      AppDestination.settings => SettingsPage(
        controller: _settingsController,
      ),
    };
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        return ListenableBuilder(
          listenable: Listenable.merge([
            _shellController,
            _printQueueController,
            _settingsController,
            _cloudController,
          ]),
          builder: (context, _) {
            final collapsed = _shellController.isSidebarCollapsedForWidth(
              constraints.maxWidth,
            );
            final destination = _shellController.activeDestination;
            final shopName = _cloudController.shop?.shopName ??
                _settingsController.shopName.trim();
            final defaultPrinter = _settingsController.effectiveDefaultPrinter;

            return CallbackShortcuts(
              bindings: {
                const SingleActivator(LogicalKeyboardKey.digit1, control: true):
                    () => _shellController.selectDestination(AppDestination.overview),
                const SingleActivator(LogicalKeyboardKey.digit2, control: true):
                    () => _shellController.selectDestination(AppDestination.printQueue),
                const SingleActivator(LogicalKeyboardKey.digit3, control: true):
                    () => _shellController.selectDestination(AppDestination.photoStudio),
                const SingleActivator(LogicalKeyboardKey.digit4, control: true):
                    () => _shellController.selectDestination(AppDestination.documentTools),
                const SingleActivator(LogicalKeyboardKey.digit5, control: true):
                    () => _shellController.selectDestination(AppDestination.history),
                const SingleActivator(LogicalKeyboardKey.digit6, control: true):
                    () => _shellController.selectDestination(AppDestination.settings),
                const SingleActivator(LogicalKeyboardKey.keyB, control: true):
                    () => _shellController.toggleSidebar(
                      currentlyCollapsed: collapsed,
                    ),
              },
              child: Focus(
                autofocus: true,
                child: Scaffold(
                  body: Row(
                    children: [
                      AppSidebar(
                        activeDestination: destination,
                        collapsed: collapsed,
                        queueCount: _printQueueController.jobs.length,
                        onSelectDestination: _shellController.selectDestination,
                        onToggleCollapse: () => _shellController.toggleSidebar(
                          currentlyCollapsed: collapsed,
                        ),
                      ),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            _TopUtilityBar(
                              destination: destination,
                              shopName: shopName,
                              queueCount: _printQueueController.jobs.length,
                              printerLabel: defaultPrinter?.name,
                              printerReady:
                                  defaultPrinter?.availability.canAcceptJobs ??
                                  false,
                              cloudController: _cloudController,
                              onOpenCounterQr: _openCounterQrDialog,
                              onOpenSettings: () => _shellController
                                  .selectDestination(AppDestination.settings),
                            ),
                            Expanded(
                              child: Container(
                                color: AppColors.canvas,
                                child: IndexedStack(
                                  index: destination.index,
                                  children: [
                                    for (final item in AppDestination.values)
                                      _buildWorkspace(item),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }
}

class _TopUtilityBar extends StatelessWidget {
  const _TopUtilityBar({
    required this.destination,
    required this.shopName,
    required this.queueCount,
    required this.printerLabel,
    required this.printerReady,
    required this.cloudController,
    required this.onOpenCounterQr,
    required this.onOpenSettings,
  });

  final AppDestination destination;
  final String shopName;
  final int queueCount;
  final String? printerLabel;
  final bool printerReady;
  final ShopCloudController cloudController;
  final VoidCallback onOpenCounterQr;
  final VoidCallback onOpenSettings;

  @override
  Widget build(BuildContext context) {
    final cloudShop = cloudController.shop;
    final trialDays = cloudShop?.plan.daysRemaining;
    final trialExpired = cloudShop?.plan.isExpired ?? false;

    return Container(
      height: AppSpacing.topBarHeight,
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
      decoration: const BoxDecoration(
        color: AppColors.surface,
        border: Border(
          bottom: BorderSide(color: AppColors.border),
        ),
      ),
      child: Row(
        children: [
          Flexible(
            flex: 2,
            child: Row(
              children: [
                Flexible(
                  child: Text(
                    shopName.isEmpty ? 'Workstation' : shopName,
                    style: AppTypography.caption,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 6),
                  child: Text('/', style: AppTypography.caption),
                ),
                Flexible(
                  child: Text(
                    destination.label,
                    style: AppTypography.label.copyWith(
                      color: AppColors.textPrimary,
                      fontWeight: FontWeight.w600,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          Flexible(
            flex: 3,
            child: Align(
              alignment: Alignment.centerRight,
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                  OutlinedButton.icon(
                    onPressed: onOpenCounterQr,
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(0, 32),
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                    ),
                    icon: const Icon(Icons.qr_code_2, size: 15),
                    label: Text(
                      cloudShop == null
                          ? 'Cloud QR'
                          : trialExpired
                              ? 'QR (Expired)'
                              : 'QR • ${trialDays ?? 0}d left',
                    ),
                  ),
                  const SizedBox(width: AppSpacing.xs),
                  StatusBadge(
                    label: 'Queue: $queueCount',
                    tone: queueCount > 0
                        ? StatusBadgeTone.accent
                        : StatusBadgeTone.neutral,
                  ),
                  const SizedBox(width: AppSpacing.xs),
                  InkWell(
                    onTap: onOpenSettings,
                    borderRadius: AppSpacing.borderRadiusXs,
                    child: StatusBadge(
                      icon: printerReady
                          ? Icons.print_outlined
                          : Icons.print_disabled_outlined,
                      label: printerLabel != null
                          ? printerLabel!
                          : 'Printer: Not detected',
                      tone: printerLabel == null
                          ? StatusBadgeTone.neutral
                          : printerReady
                              ? StatusBadgeTone.success
                              : StatusBadgeTone.warning,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        ],
      ),
    );
  }
}
