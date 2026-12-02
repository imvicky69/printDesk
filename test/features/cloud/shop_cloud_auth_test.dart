import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:printdesk/app/app.dart';
import 'package:printdesk/features/cloud/data/cloud_session_store.dart';
import 'package:printdesk/features/cloud/data/firebase_auth_rest_client.dart';
import 'package:printdesk/features/cloud/data/printdesk_cloud_client.dart';
import 'package:printdesk/features/cloud/domain/cloud_models.dart';
import 'package:printdesk/features/cloud/presentation/shop_cloud_controller.dart';
import 'package:printdesk/features/photo_studio/domain/background_removal_engine.dart';
import 'package:printdesk/features/printing/data/local_settings_store.dart';
import 'package:printdesk/features/printing/domain/print_job_config.dart';
import 'package:printdesk/features/printing/domain/print_service.dart';
import 'package:printdesk/features/printing/domain/print_submission_result.dart';
import 'package:printdesk/features/printing/domain/printer_device.dart';

class _StubPrinterService implements PrinterDiscoveryService {
  @override
  Future<List<PrinterDevice>> listPrinters() async => const [];

  @override
  Future<SpoolerJobLifecycle> checkSpoolerJobStatus({
    required String printerName,
    required int spoolerJobId,
  }) async => SpoolerJobLifecycle.unknown;
}

class _StubPrintEngine implements PrintSpoolerEngine {
  @override
  Future<PrintSubmissionResult> submitDocument({
    required String documentName,
    required List<int> selectedZeroBasedPages,
    required pdfBytes,
    required imageBytes,
    required PrintJobConfig config,
    required PrinterDevice printer,
  }) async => throw UnimplementedError();
}

class _StubBgEngine implements BackgroundRemovalEngine {
  @override
  Future<BackgroundRemovalStatus> inspectStatus({
    String? configuredModelPath,
  }) async => const BackgroundRemovalStatus(
    availability: BackgroundRemovalAvailability.modelMissing,
    detail: 'Stub',
  );

  @override
  Future<String> downloadModel({
    void Function(int receivedBytes, int? totalBytes)? onProgress,
    bool Function()? isCancelled,
  }) async => throw UnimplementedError();

  @override
  Future<BackgroundRemovalResult> removeBackground({
    required rgbaBytes,
    required int width,
    required int height,
    required String modelPath,
    void Function(String statusText, double progress)? onProgress,
  }) async => throw UnimplementedError();

  @override
  Future<void> dispose() async {}
}

class _FakeAuthClient extends FirebaseAuthRestClient {
  @override
  Future<AuthSession> signInWithEmailPassword({
    required String email,
    required String password,
  }) async {
    return AuthSession(
      uid: 'uid_shop_1',
      email: email.trim(),
      displayName: 'Sharma Shop',
      idToken: 'fake_id_token',
      refreshToken: 'fake_refresh',
      expiresAtEpochMs: DateTime.now().millisecondsSinceEpoch + 3600000,
    );
  }
}

class _FakeCloudClient extends PrintDeskCloudClient {
  CloudShopProfile? _createdShop;

  @override
  Future<CloudShopProfile> fetchMyShop(String idToken) async {
    final s = _createdShop;
    if (s == null) {
      throw PrintDeskCloudException(
        'No shop yet',
        statusCode: 404,
        needsOnboarding: true,
      );
    }
    return s;
  }

  @override
  Future<CloudShopProfile> bootstrapShop({
    required String idToken,
    required String shopName,
    required String slug,
    String city = '',
    String phone = '',
  }) async {
    _createdShop = CloudShopProfile(
      shopId: 'shp_demo1',
      shopName: shopName,
      slug: slug,
      city: city,
      phone: phone,
      isAcceptingJobs: true,
      plan: const ShopPlanInfo(
        planId: 'trial_15d',
        planName: '15-Day Shop Trial',
        status: 'trialing',
        isTrial: true,
        isExpired: false,
        canAcceptCloudUploads: true,
        daysRemaining: 15,
      ),
    );
    return _createdShop!;
  }

  @override
  Future<List<CloudPrintJob>> fetchQueuedJobs(String idToken) async => const [];
}

void main() {
  testWidgets(
    'shows login gate, signs in with xweet-in auth, creates 15-day trial shop, and opens QR dialog',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1380, 860));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final cloud = ShopCloudController(
        sessionStore: MemoryCloudSessionStore(),
        authClient: _FakeAuthClient(),
        cloudClient: _FakeCloudClient(),
        enableCloudSync: true,
      );
      await cloud.initialize();
      addTearDown(cloud.dispose);

      await tester.pumpWidget(
        PrintDeskApp(
          cloudController: cloud,
          enableAuthGate: true,
          printerService: _StubPrinterService(),
          printEngine: _StubPrintEngine(),
          settingsStore: MemoryLocalSettingsStore(),
          backgroundRemovalEngine: _StubBgEngine(),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Sign in to PrintDesk'), findsOneWidget);
      expect(find.text('Continue with Google'), findsOneWidget);
      expect(find.text('Use Offline Mode'), findsOneWidget);

      await tester.enterText(find.byType(TextField).at(0), 'owner@sharmaprints.in');
      await tester.enterText(find.byType(TextField).at(1), 'secret123');
      await tester.tap(find.text('Sign In'));
      await tester.pumpAndSettle();

      expect(find.text('Set up your Print Shop'), findsOneWidget);
      await tester.enterText(find.byType(TextField).at(0), 'Sharma Prints');
      await tester.pump();
      await tester.tap(find.text('Start 15-Day Free Shop Trial'));
      await tester.pumpAndSettle();

      expect(find.text('QR • 15d left'), findsOneWidget);
      expect(find.text('Drop files to print'), findsOneWidget);

      await tester.tap(find.text('QR • 15d left'));
      await tester.pumpAndSettle();
      expect(find.text('Customer Counter QR Code'), findsOneWidget);
      expect(find.text('https://print.xweet.in/s/sharma-prints'), findsOneWidget);

      // Sign out cleanly inside dialog cancels polling timer before disposal.
      await tester.tap(find.text('Sign Out'));
      await tester.pumpAndSettle();
      expect(find.text('Sign in to PrintDesk'), findsOneWidget);
    },
  );

  testWidgets('allows switching straight to Offline Mode from login page', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1380, 860));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final cloud = ShopCloudController(
      sessionStore: MemoryCloudSessionStore(),
      authClient: _FakeAuthClient(),
      cloudClient: _FakeCloudClient(),
      enableCloudSync: true,
    );
    await cloud.initialize();
    addTearDown(cloud.dispose);

    await tester.pumpWidget(
      PrintDeskApp(
        cloudController: cloud,
        enableAuthGate: true,
        printerService: _StubPrinterService(),
        printEngine: _StubPrintEngine(),
        settingsStore: MemoryLocalSettingsStore(),
        backgroundRemovalEngine: _StubBgEngine(),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Use Offline Mode'));
    await tester.pumpAndSettle();

    expect(find.text('Cloud QR'), findsOneWidget);
    expect(find.text('Drop files to print'), findsOneWidget);
  });
}
