import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/utils/responsive_layout.dart';
import '../../../core/widgets/empty_state_view.dart';
import '../../../core/widgets/key_value_row.dart';
import '../../../core/widgets/section_panel.dart';
import '../../../core/widgets/status_badge.dart';
import '../../../core/widgets/workspace_header.dart';
import '../../printing/domain/printer_device.dart';
import 'settings_controller.dart';

/// Workstation configuration page for printers, defaults, shop details, and pricing.
class SettingsPage extends StatefulWidget {
  const SettingsPage({
    required this.controller,
    super.key,
  });

  final SettingsController controller;

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  late final TextEditingController _shopNameController;
  late final TextEditingController _bwRateController;
  late final TextEditingController _colorRateController;
  late final TextEditingController _passportRateController;

  @override
  void initState() {
    super.initState();
    _shopNameController = TextEditingController(text: widget.controller.shopName);
    _bwRateController = TextEditingController(text: widget.controller.bwPerPageRate);
    _colorRateController = TextEditingController(text: widget.controller.colorPerPageRate);
    _passportRateController = TextEditingController(
      text: widget.controller.passportSheetRate,
    );
    widget.controller.addListener(_syncControllersFromModel);
  }

  void _syncControllersFromModel() {
    if (_shopNameController.text != widget.controller.shopName &&
        widget.controller.shopName.isNotEmpty &&
        _shopNameController.text.isEmpty) {
      _shopNameController.text = widget.controller.shopName;
    }
    if (_bwRateController.text != widget.controller.bwPerPageRate &&
        widget.controller.bwPerPageRate.isNotEmpty &&
        _bwRateController.text.isEmpty) {
      _bwRateController.text = widget.controller.bwPerPageRate;
    }
    if (_colorRateController.text != widget.controller.colorPerPageRate &&
        widget.controller.colorPerPageRate.isNotEmpty &&
        _colorRateController.text.isEmpty) {
      _colorRateController.text = widget.controller.colorPerPageRate;
    }
    if (_passportRateController.text != widget.controller.passportSheetRate &&
        widget.controller.passportSheetRate.isNotEmpty &&
        _passportRateController.text.isEmpty) {
      _passportRateController.text = widget.controller.passportSheetRate;
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_syncControllersFromModel);
    _shopNameController.dispose();
    _bwRateController.dispose();
    _colorRateController.dispose();
    _passportRateController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final printers = widget.controller.printers;
        final savedDefault = widget.controller.savedDefaultPrinterName;
        final effectiveDefault = widget.controller.effectiveDefaultPrinter;

        return LayoutBuilder(
          builder: (context, constraints) {
            final padding = ResponsiveLayout.pagePaddingForWidth(
              constraints.maxWidth,
            );

            return SingleChildScrollView(
              padding: padding,
              child: Align(
                alignment: Alignment.topLeft,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 820),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      WorkspaceHeader(
                        title: 'Settings',
                        subtitle:
                            'Manage installed Windows printers, persisted defaults, shop details, and pricing.',
                        badge: const StatusBadge(
                          label: 'Saved Locally',
                          tone: StatusBadgeTone.neutral,
                        ),
                        actions: [
                          OutlinedButton.icon(
                            onPressed: widget.controller.isLoadingPrinters
                                ? null
                                : widget.controller.refreshPrinters,
                            icon: const Icon(Icons.refresh, size: 16),
                            label: Text(
                              widget.controller.isLoadingPrinters
                                  ? 'Scanning...'
                                  : 'Refresh Printers',
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.md),
                      SectionPanel(
                        title: 'Installed Windows Printers',
                        subtitle:
                            'Select which printer PrintDesk uses by default across new jobs',
                        trailing: StatusBadge(
                          label: '${printers.length} Detected',
                          tone: printers.isEmpty
                              ? StatusBadgeTone.warning
                              : StatusBadgeTone.accent,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            if (widget.controller.isSavedDefaultPrinterMissing) ...[
                              _MissingPrinterNotice(
                                savedName: savedDefault!,
                                onClear: () =>
                                    widget.controller.setDefaultPrinter(null),
                              ),
                              const SizedBox(height: AppSpacing.sm),
                            ],
                            if (widget.controller.printerError != null) ...[
                              Text(
                                widget.controller.printerError!,
                                style: AppTypography.bodyMuted.copyWith(
                                  color: AppColors.warningText,
                                ),
                              ),
                              const SizedBox(height: AppSpacing.sm),
                            ],
                            if (printers.isEmpty)
                              EmptyStateView(
                                compact: true,
                                icon: Icons.print_disabled_outlined,
                                title: 'No Windows printers detected',
                                description:
                                    'Connect a USB or network printer in Windows Settings, then click Refresh Printers.',
                                primaryAction: OutlinedButton.icon(
                                  onPressed: widget.controller.refreshPrinters,
                                  icon: const Icon(Icons.refresh, size: 16),
                                  label: const Text('Scan Printers'),
                                ),
                              )
                            else
                              Column(
                                children: [
                                  for (final printer in printers) ...[
                                    _PrinterDeviceRow(
                                      printer: printer,
                                      isPrintDeskDefault:
                                          effectiveDefault?.name == printer.name,
                                      isExplicitlySaved:
                                          savedDefault == printer.name,
                                      onSelectAsDefault: () => widget.controller
                                          .setDefaultPrinter(printer.name),
                                    ),
                                    if (printer != printers.last)
                                      const SizedBox(height: AppSpacing.xs),
                                  ],
                                ],
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(height: AppSpacing.md),
                      SectionPanel(
                        title: 'Printer & Paper Defaults',
                        subtitle: 'Applied automatically to newly queued files',
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            KeyValueRow(
                              label: 'Active Default Printer',
                              value: effectiveDefault?.name ?? 'None available',
                              valueColor: effectiveDefault == null
                                  ? AppColors.textMuted
                                  : AppColors.textPrimary,
                            ),
                            const Divider(
                              height: 16,
                              thickness: 1,
                              color: AppColors.divider,
                            ),
                            _SettingDropdownRow(
                              label: 'Default Paper Size',
                              value: widget.controller.defaultPaper,
                              items: const ['A4', 'A5', 'Letter'],
                              onChanged: (value) {
                                if (value != null) {
                                  widget.controller.updateDefaultPaper(value);
                                }
                              },
                            ),
                            const SizedBox(height: AppSpacing.sm),
                            _SettingDropdownRow(
                              label: 'Default Color Mode',
                              value: widget.controller.defaultColorMode,
                              items: const ['B&W / Grayscale', 'Color'],
                              onChanged: (value) {
                                if (value != null) {
                                  widget.controller.updateDefaultColorMode(value);
                                }
                              },
                            ),
                            const SizedBox(height: AppSpacing.xs),
                            SwitchListTile.adaptive(
                              contentPadding: EdgeInsets.zero,
                              dense: true,
                              title: const Text(
                                'Fit documents to printable page by default',
                                style: AppTypography.body,
                              ),
                              subtitle: const Text(
                                'Turn off to default to Actual size (100% scale).',
                                style: AppTypography.caption,
                              ),
                              value: widget.controller.fitToPageDefault,
                              onChanged: widget.controller.updateFitToPageDefault,
                            ),
                            SwitchListTile.adaptive(
                              contentPadding: EdgeInsets.zero,
                              dense: true,
                              title: const Text(
                                'Enable duplex (double-sided) by default',
                                style: AppTypography.body,
                              ),
                              subtitle: const Text(
                                'Applied only when the target printer driver supports duplex.',
                                style: AppTypography.caption,
                              ),
                              value: widget.controller.duplexDefault,
                              onChanged: widget.controller.updateDuplexDefault,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: AppSpacing.md),
                      SectionPanel(
                        title: 'Shop & Workstation',
                        subtitle: 'Local counter name and currency preference',
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            _SettingFieldRow(
                              label: 'Shop / Counter Name',
                              hint: 'e.g. City Print & Stationery',
                              controller: _shopNameController,
                              onChanged: widget.controller.updateShopName,
                            ),
                            const SizedBox(height: AppSpacing.sm),
                            _SettingDropdownRow(
                              label: 'Currency Symbol',
                              value: widget.controller.currencySymbol,
                              items: const ['₹', '\$', '€', '£'],
                              onChanged: (value) {
                                if (value != null) {
                                  widget.controller.updateCurrencySymbol(value);
                                }
                              },
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: AppSpacing.md),
                      SectionPanel(
                        title: 'Custom Pricing Rules',
                        subtitle:
                            'Rates stored locally in ${widget.controller.currencySymbol} (optional)',
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            _SettingFieldRow(
                              label: 'B&W Print (per page)',
                              hint: 'Not set',
                              controller: _bwRateController,
                              onChanged: widget.controller.updateBwRate,
                            ),
                            const SizedBox(height: AppSpacing.sm),
                            _SettingFieldRow(
                              label: 'Color Print (per page)',
                              hint: 'Not set',
                              controller: _colorRateController,
                              onChanged: widget.controller.updateColorRate,
                            ),
                            const SizedBox(height: AppSpacing.sm),
                            _SettingFieldRow(
                              label: 'Passport Photo Sheet (4×6 in)',
                              hint: 'Not set',
                              controller: _passportRateController,
                              onChanged: widget.controller.updatePassportSheetRate,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: AppSpacing.md),
                      const SectionPanel(
                        title: 'About PrintDesk',
                        child: Column(
                          children: [
                            KeyValueRow(
                              label: 'Application',
                              value: 'PrintDesk by xweet',
                            ),
                            KeyValueRow(
                              label: 'Target Platform',
                              value: 'Windows Desktop (Offline)',
                            ),
                            KeyValueRow(
                              label: 'Build Stage',
                              value: 'Phase 1B — Local Printing Engine',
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

class _PrinterDeviceRow extends StatelessWidget {
  const _PrinterDeviceRow({
    required this.printer,
    required this.isPrintDeskDefault,
    required this.isExplicitlySaved,
    required this.onSelectAsDefault,
  });

  final PrinterDevice printer;
  final bool isPrintDeskDefault;
  final bool isExplicitlySaved;
  final VoidCallback onSelectAsDefault;

  @override
  Widget build(BuildContext context) {
    final caps = printer.capabilities;
    final capabilitySummary = [
      caps.supportsColor ? 'Color' : 'Mono',
      caps.supportsDuplex ? 'Duplex' : 'Simplex',
      '${caps.supportedPaperSizes.length} paper sizes',
      if (printer.portName.isNotEmpty) printer.portName,
    ].join(' • ');

    final availabilityTone = switch (printer.availability) {
      PrinterAvailability.ready => StatusBadgeTone.success,
      PrinterAvailability.paused ||
      PrinterAvailability.offline ||
      PrinterAvailability.error ||
      PrinterAvailability.unavailable => StatusBadgeTone.warning,
    };

    return Container(
      padding: const EdgeInsets.all(AppSpacing.sm),
      decoration: BoxDecoration(
        color: isPrintDeskDefault ? AppColors.accentTint : AppColors.surfaceSubtle,
        borderRadius: AppSpacing.borderRadiusSm,
        border: Border.all(
          color: isPrintDeskDefault ? AppColors.accentBorder : AppColors.border,
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Icon(
            printer.availability.canAcceptJobs
                ? Icons.print_outlined
                : Icons.print_disabled_outlined,
            size: 18,
            color: isPrintDeskDefault
                ? AppColors.accent
                : AppColors.textSecondary,
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: AppSpacing.xs,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      printer.name,
                      style: AppTypography.cardTitle,
                    ),
                    StatusBadge(
                      label: printer.availability.label,
                      tone: availabilityTone,
                    ),
                    if (printer.isSystemDefault)
                      const StatusBadge(
                        label: 'Windows Default',
                        tone: StatusBadgeTone.neutral,
                      ),
                    if (isExplicitlySaved)
                      const StatusBadge(
                        label: 'PrintDesk Default',
                        tone: StatusBadgeTone.accent,
                      ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  printer.statusDetail != null
                      ? '${printer.statusDetail!} • $capabilitySummary'
                      : capabilitySummary,
                  style: AppTypography.caption,
                ),
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          if (!isExplicitlySaved)
            OutlinedButton(
              onPressed: onSelectAsDefault,
              child: const Text('Set Default'),
            )
          else
            const Text('Active Default', style: AppTypography.caption),
        ],
      ),
    );
  }
}

class _MissingPrinterNotice extends StatelessWidget {
  const _MissingPrinterNotice({
    required this.savedName,
    required this.onClear,
  });

  final String savedName;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(AppSpacing.sm),
      decoration: BoxDecoration(
        color: AppColors.warningBg,
        borderRadius: AppSpacing.borderRadiusSm,
        border: Border.all(color: AppColors.warningBorder),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.warning_amber_outlined,
            size: 16,
            color: AppColors.warningText,
          ),
          const SizedBox(width: AppSpacing.xs),
          Expanded(
            child: Text(
              'Saved default printer "$savedName" is currently not installed on this PC. Falling back to system default.',
              style: AppTypography.caption.copyWith(color: AppColors.warningText),
            ),
          ),
          TextButton(
            onPressed: onClear,
            child: const Text('Use System Default'),
          ),
        ],
      ),
    );
  }
}

class _SettingFieldRow extends StatelessWidget {
  const _SettingFieldRow({
    required this.label,
    required this.hint,
    required this.controller,
    required this.onChanged,
  });

  final String label;
  final String hint;
  final TextEditingController controller;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final stack = constraints.maxWidth < 520;
        final field = SizedBox(
          width: stack ? double.infinity : 260,
          height: AppSpacing.controlHeight,
          child: TextField(
            controller: controller,
            onChanged: onChanged,
            style: AppTypography.body,
            decoration: InputDecoration(hintText: hint),
          ),
        );

        if (stack) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: AppTypography.label),
              const SizedBox(height: AppSpacing.xxs),
              field,
            ],
          );
        }

        return Row(
          children: [
            Expanded(child: Text(label, style: AppTypography.label)),
            const SizedBox(width: AppSpacing.md),
            field,
          ],
        );
      },
    );
  }
}

class _SettingDropdownRow extends StatelessWidget {
  const _SettingDropdownRow({
    required this.label,
    required this.value,
    required this.items,
    required this.onChanged,
  });

  final String label;
  final String value;
  final List<String> items;
  final ValueChanged<String?> onChanged;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final stack = constraints.maxWidth < 520;
        final dropdown = SizedBox(
          width: stack ? double.infinity : 260,
          height: AppSpacing.controlHeight,
          child: DropdownButtonFormField<String>(
            initialValue: value,
            isDense: true,
            decoration: const InputDecoration(
              contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            ),
            style: AppTypography.body,
            items: [
              for (final item in items)
                DropdownMenuItem<String>(value: item, child: Text(item)),
            ],
            onChanged: onChanged,
          ),
        );

        if (stack) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: AppTypography.label),
              const SizedBox(height: AppSpacing.xxs),
              dropdown,
            ],
          );
        }

        return Row(
          children: [
            Expanded(child: Text(label, style: AppTypography.label)),
            const SizedBox(width: AppSpacing.md),
            dropdown,
          ],
        );
      },
    );
  }
}
