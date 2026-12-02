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

class _StubPrinterService implements PrinterDiscoveryService {
  @override
  Future<List<PrinterDevice>> listPrinters() async => const [
    PrinterDevice(
      name: 'Office LaserJet',
      driverName: 'HP Universal',
      portName: 'USB001',
      isSystemDefault: true,
      availability: PrinterAvailability.ready,
      capabilities: PrinterCapabilities(
        supportedPaperSizes: PaperSizeOption.standardDefaults,
        supportsColor: false,
        supportsDuplex: true,
        maxCopies: 99,
      ),
    ),
  ];

  @override
  Future<SpoolerJobLifecycle> checkSpoolerJobStatus({
    required String printerName,
    required int spoolerJobId,
  }) async => SpoolerJobLifecycle.clearedFromSpooler;
}

class _StubPrintEngine implements PrintSpoolerEngine {
  @override
  Future<PrintSubmissionResult> submitDocument({
    required String documentName,
    required List<int> selectedZeroBasedPages,
    required Uint8List? pdfBytes,
    required Uint8List? imageBytes,
    required PrintJobConfig config,
    required PrinterDevice printer,
  }) async {
    return PrintSubmissionResult(
      outcome: PrintDispatchOutcome.spoolerAccepted,
      printerName: printer.name,
      pagesSubmitted: selectedZeroBasedPages.length,
      copiesSubmitted: config.copies,
      spoolerJobId: 42,
    );
  }
}

class _StubBgEngine implements BackgroundRemovalEngine {
  @override
  Future<BackgroundRemovalStatus> inspectStatus({
    String? configuredModelPath,
  }) async => const BackgroundRemovalStatus(
    availability: BackgroundRemovalAvailability.modelMissing,
    detail: 'Test stub: model missing',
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
  Future<void> setDesktopViewport(
    WidgetTester tester, {
    Size size = const Size(1280, 720),
  }) async {
    await tester.binding.setSurfaceSize(size);
    addTearDown(() => tester.binding.setSurfaceSize(null));
  }

  Widget buildTestApp({AppShellController? controller}) {
    return PrintDeskApp(
      shellController: controller,
      printerService: _StubPrinterService(),
      printEngine: _StubPrintEngine(),
      settingsStore: MemoryLocalSettingsStore(),
      backgroundRemovalEngine: _StubBgEngine(),
    );
  }

  testWidgets('launches with Print Queue as the primary workspace', (
    tester,
  ) async {
    await setDesktopViewport(tester);

    await tester.pumpWidget(buildTestApp());
    await tester.pumpAndSettle();

    expect(find.text('PrintDesk'), findsOneWidget);
    expect(find.text('by xweet'), findsOneWidget);
    expect(find.text('Drop files to print'), findsOneWidget);
    expect(find.text('Add Files'), findsOneWidget);
    expect(find.text('Office LaserJet'), findsOneWidget);
  });

  testWidgets('navigates across all six sidebar destinations', (tester) async {
    await setDesktopViewport(tester);
    final controller = AppShellController();
    addTearDown(controller.dispose);

    await tester.pumpWidget(buildTestApp(controller: controller));
    await tester.pumpAndSettle();

    for (final destination in AppDestination.values) {
      await tester.tap(find.byKey(ValueKey('nav_${destination.name}')));
      await tester.pumpAndSettle();
      expect(controller.activeDestination, destination);
    }

    await tester.tap(find.byKey(const ValueKey('nav_overview')));
    await tester.pumpAndSettle();
    expect(find.text('No recent workstation activity'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('nav_photoStudio')));
    await tester.pumpAndSettle();
    expect(find.text('Upload a portrait photo'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('nav_documentTools')));
    await tester.pumpAndSettle();
    expect(find.text('No files staged for Merge PDFs'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('nav_history')));
    await tester.pumpAndSettle();
    expect(find.text('No print history recorded (Today)'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('nav_settings')));
    await tester.pumpAndSettle();
    expect(find.text('Installed Windows Printers'), findsOneWidget);
    expect(find.text('Printer & Paper Defaults'), findsOneWidget);
  });

  testWidgets('collapses and expands sidebar via toggle control', (
    tester,
  ) async {
    await setDesktopViewport(tester, size: const Size(1280, 720));

    await tester.pumpWidget(buildTestApp());
    await tester.pumpAndSettle();

    expect(find.text('Local Workspace'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.keyboard_double_arrow_left));
    await tester.pumpAndSettle();

    expect(find.text('Local Workspace'), findsNothing);
    expect(find.byIcon(Icons.keyboard_double_arrow_right), findsOneWidget);

    await tester.tap(find.byIcon(Icons.keyboard_double_arrow_right));
    await tester.pumpAndSettle();

    expect(find.text('Local Workspace'), findsOneWidget);
  });

  testWidgets('updates top breadcrumb when shop name is entered in Settings', (
    tester,
  ) async {
    await setDesktopViewport(tester);

    await tester.pumpWidget(buildTestApp());
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('nav_settings')));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.widgetWithText(TextField, 'e.g. City Print & Stationery'),
      'Alpha Cyber Cafe',
    );
    await tester.pumpAndSettle();

    expect(
      find.byWidgetPredicate(
        (widget) => widget is Text && widget.data == 'Alpha Cyber Cafe',
      ),
      findsOneWidget,
    );
  });
}
