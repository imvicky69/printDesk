import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:printdesk/app/app.dart';
import 'package:printdesk/app/navigation/app_destination.dart';
import 'package:printdesk/app/navigation/app_shell_controller.dart';
import 'package:printdesk/features/photo_studio/domain/background_removal_engine.dart';
import 'package:printdesk/features/printing/data/local_settings_store.dart';
import 'package:printdesk/features/printing/domain/print_job_config.dart';
import 'package:printdesk/features/printing/domain/print_service.dart';
import 'package:printdesk/features/printing/domain/print_submission_result.dart';
import 'package:printdesk/features/printing/domain/printer_device.dart';

class _EmptyPrinterService implements PrinterDiscoveryService {
  @override
  Future<List<PrinterDevice>> listPrinters() async => const [];

  @override
  Future<SpoolerJobLifecycle> checkSpoolerJobStatus({
    required String printerName,
    required int spoolerJobId,
  }) async => SpoolerJobLifecycle.unknown;
}

class _NoopPrintEngine implements PrintSpoolerEngine {
  @override
  Future<PrintSubmissionResult> submitDocument({
    required String documentName,
    required List<int> selectedZeroBasedPages,
    required Uint8List? pdfBytes,
    required Uint8List? imageBytes,
    required PrintJobConfig config,
    required PrinterDevice printer,
  }) async {
    throw UnimplementedError();
  }
}

class _StubBgEngine implements BackgroundRemovalEngine {
  @override
  Future<BackgroundRemovalStatus> inspectStatus({
    String? configuredModelPath,
  }) async => const BackgroundRemovalStatus(
    availability: BackgroundRemovalAvailability.modelMissing,
    detail: 'Model missing in test',
  );

  @override
  Future<String> downloadModel({
    void Function(int receivedBytes, int? totalBytes)? onProgress,
    bool Function()? isCancelled,
  }) async => throw UnimplementedError();

  @override
  Future<BackgroundRemovalResult> removeBackground({
    required Uint8List rgbaBytes,
    required int width,
    required int height,
    required String modelPath,
    void Function(String statusText, double progress)? onProgress,
  }) async => throw UnimplementedError();

  @override
  Future<void> dispose() async {}
}

void main() {
  const monitorSizes = <String, Size>{
    'Small Legacy (800x600)': Size(800, 600),
    'Older 4:3 Monitor (1024x768)': Size(1024, 768),
    'Standard Laptop (1280x720)': Size(1280, 720),
    'Desktop HD (1366x768)': Size(1366, 768),
    'Full HD (1920x1080)': Size(1920, 1080),
  };

  for (final entry in monitorSizes.entries) {
    testWidgets(
      'renders all workspaces without overflow at ${entry.key}',
      (tester) async {
        await tester.binding.setSurfaceSize(entry.value);
        addTearDown(() => tester.binding.setSurfaceSize(null));

        final controller = AppShellController();
        addTearDown(controller.dispose);

        await tester.pumpWidget(
          PrintDeskApp(
            shellController: controller,
            printerService: _EmptyPrinterService(),
            printEngine: _NoopPrintEngine(),
            settingsStore: MemoryLocalSettingsStore(),
            backgroundRemovalEngine: _StubBgEngine(),
          ),
        );
        await tester.pumpAndSettle();

        for (final destination in AppDestination.values) {
          controller.selectDestination(destination);
          await tester.pumpAndSettle();
          expect(
            tester.takeException(),
            isNull,
            reason:
                'Unexpected layout exception on ${destination.label} at ${entry.key}',
          );
        }
      },
    );
  }
}
