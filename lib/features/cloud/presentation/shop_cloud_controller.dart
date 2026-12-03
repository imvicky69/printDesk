import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../photo_studio/presentation/photo_studio_controller.dart';
import '../../print_queue/presentation/print_queue_controller.dart';
import '../../settings/presentation/settings_controller.dart';
import '../data/cloud_session_store.dart';
import '../data/firebase_auth_rest_client.dart';
import '../data/printdesk_cloud_client.dart';
import '../domain/cloud_models.dart';

enum CloudAuthGateState {
  checking,
  unauthenticated,
  needsOnboarding,
  authenticated,
  offlineLocalOnly,
}

/// Manages Firebase Auth (`xweet-in`), 15-day shop trial status, and live
/// customer QR intake polling for Windows PrintDesk.
class ShopCloudController extends ChangeNotifier {
  ShopCloudController({
    CloudSessionStore? sessionStore,
    FirebaseAuthRestClient? authClient,
    PrintDeskCloudClient? cloudClient,
    this.enableCloudSync = true,
  })  : _sessionStore = sessionStore ?? FileCloudSessionStore(),
        _authClient = authClient ?? FirebaseAuthRestClient(),
        _cloudClient = cloudClient ?? PrintDeskCloudClient();

  final CloudSessionStore _sessionStore;
  final FirebaseAuthRestClient _authClient;
  final PrintDeskCloudClient _cloudClient;
  final bool enableCloudSync;

  CloudAuthGateState _gateState = CloudAuthGateState.checking;
  AuthSession? _session;
  CloudShopProfile? _shop;
  bool _isBusy = false;
  bool _isSyncingJobs = false;
  String? _error;
  String? _notice;
  Timer? _pollTimer;
  final Set<String> _handledJobIds = <String>{};
  int _cloudReceivedCount = 0;
  bool _disposed = false;

  PrintQueueController? _printQueueController;
  PhotoStudioController? _photoStudioController;
  SettingsController? _settingsController;

  CloudAuthGateState get gateState => _gateState;
  AuthSession? get session => _session;
  CloudShopProfile? get shop => _shop;
  bool get isBusy => _isBusy;
  bool get isSyncingJobs => _isSyncingJobs;
  String? get error => _error;
  String? get notice => _notice;
  int get cloudReceivedCount => _cloudReceivedCount;
  bool get supportsGoogleDesktopSignIn =>
      _authClient.supportsDesktopGoogleSignIn;

  void attachWorkspaces({
    required PrintQueueController printQueueController,
    required PhotoStudioController photoStudioController,
    required SettingsController settingsController,
  }) {
    _printQueueController = printQueueController;
    _photoStudioController = photoStudioController;
    _settingsController = settingsController;
    printQueueController.onFinishCloudJob = finishCloudJob;
  }

  /// Marks a customer cloud job as `printed` in Firestore and deletes its
  /// temporary uploaded file(s) from Cloudflare R2 (preserving the Firestore doc).
  Future<bool> finishCloudJob(String cloudJobId) async {
    if (_gateState != CloudAuthGateState.authenticated) {
      return false;
    }
    try {
      final token = await _ensureValidIdToken();
      await _cloudClient.ackJob(
        idToken: token,
        jobId: cloudJobId,
        status: 'printed',
        purgeFromCloud: true,
      );
      return true;
    } catch (e) {
      if (kDebugMode) {
        debugPrint('Cloud finish job failed: $e');
      }
      return false;
    }
  }

  Future<void> initialize() async {
    if (!enableCloudSync) {
      _gateState = CloudAuthGateState.offlineLocalOnly;
      _safeNotify();
      return;
    }

    _gateState = CloudAuthGateState.checking;
    _safeNotify();

    final saved = await _sessionStore.load();
    if (saved == null) {
      _gateState = CloudAuthGateState.unauthenticated;
      _safeNotify();
      return;
    }

    _session = saved;
    await _refreshSessionAndLoadShop();
  }

  void continueOfflineOnly() {
    _pollTimer?.cancel();
    _error = null;
    _notice = null;
    _gateState = CloudAuthGateState.offlineLocalOnly;
    _safeNotify();
  }

  void openLoginFromOffline() {
    _error = null;
    _notice = null;
    _gateState = CloudAuthGateState.unauthenticated;
    _safeNotify();
  }

  Future<void> signInWithEmailPassword({
    required String email,
    required String password,
    required bool isSignUp,
  }) async {
    _isBusy = true;
    _error = null;
    _notice = null;
    _safeNotify();

    try {
      final session = isSignUp
          ? await _authClient.signUpWithEmailPassword(
              email: email,
              password: password,
            )
          : await _authClient.signInWithEmailPassword(
              email: email,
              password: password,
            );
      _session = session;
      await _sessionStore.save(session);
      await _refreshSessionAndLoadShop();
    } catch (e) {
      _error = e.toString();
      _isBusy = false;
      _safeNotify();
    }
  }

  Future<void> signInWithGoogle() async {
    _isBusy = true;
    _error = null;
    _notice = null;
    _safeNotify();

    try {
      final session = await _authClient.signInWithGoogleLoopback();
      _session = session;
      await _sessionStore.save(session);
      await _refreshSessionAndLoadShop();
    } catch (e) {
      _error = e.toString();
      _isBusy = false;
      _safeNotify();
    }
  }

  Future<void> sendPasswordReset(String email) async {
    _isBusy = true;
    _error = null;
    _notice = null;
    _safeNotify();
    try {
      await _authClient.sendPasswordResetEmail(email);
      _notice = 'Password reset link sent to $email.';
    } catch (e) {
      _error = e.toString();
    } finally {
      _isBusy = false;
      _safeNotify();
    }
  }

  Future<void> createShop({
    required String shopName,
    required String slug,
    String city = '',
    String phone = '',
  }) async {
    _isBusy = true;
    _error = null;
    _safeNotify();

    try {
      final token = await _ensureValidIdToken();
      final createdShop = await _cloudClient.bootstrapShop(
        idToken: token,
        shopName: shopName,
        slug: slug,
        city: city,
        phone: phone,
      );
      _shop = createdShop;
      _settingsController?.updateShopName(createdShop.shopName);
      _gateState = CloudAuthGateState.authenticated;
      _startPolling();
    } catch (e) {
      _error = e.toString();
    } finally {
      _isBusy = false;
      _safeNotify();
    }
  }

  Future<void> toggleCounterAcceptingJobs() async {
    final current = _shop;
    if (current == null) return;
    _error = null;
    try {
      final token = await _ensureValidIdToken();
      _shop = await _cloudClient.updateMyShop(
        idToken: token,
        isAcceptingJobs: !current.isAcceptingJobs,
      );
      _safeNotify();
    } catch (e) {
      _error = e.toString();
      _safeNotify();
    }
  }

  Future<void> signOut() async {
    _pollTimer?.cancel();
    _session = null;
    _shop = null;
    _handledJobIds.clear();
    await _sessionStore.save(null);
    _gateState = CloudAuthGateState.unauthenticated;
    _safeNotify();
  }

  Future<int> syncIncomingJobs() async {
    if (_gateState != CloudAuthGateState.authenticated || _isSyncingJobs) {
      return 0;
    }
    _isSyncingJobs = true;
    _safeNotify();

    var importedTotal = 0;
    try {
      final token = await _ensureValidIdToken();
      final queuedJobs = await _cloudClient.fetchQueuedJobs(token);
      for (final job in queuedJobs) {
        if (_handledJobIds.contains(job.jobId)) continue;
        _handledJobIds.add(job.jobId);

        final docPaths = <String>[];
        final cloudJobIdsByPath = <String, String>{};
        String? passportPhotoPath;

        for (final item in job.items) {
          final url = item.downloadUrl;
          if (url == null || url.isEmpty) continue;
          final localPath = await _cloudClient.downloadJobItemToLocal(
            downloadUrl: url,
            tokenCode: job.tokenCode,
            fileName: item.fileName,
          );
          if (item.isPassportPhoto) {
            passportPhotoPath ??= localPath;
          } else {
            docPaths.add(localPath);
            cloudJobIdsByPath[localPath] = job.jobId;
          }
        }

        if (docPaths.isNotEmpty && _printQueueController != null) {
          await _printQueueController!.importFiles(
            docPaths,
            cloudJobIdsByPath: cloudJobIdsByPath,
          );
          importedTotal += docPaths.length;
        }
        if (passportPhotoPath != null && _photoStudioController != null) {
          await _photoStudioController!.importPortraitFile(passportPhotoPath);
          importedTotal += 1;
        }

        // Mark downloaded without deleting R2 yet so operator finishes printing
        // and taps Finish Job to purge R2 while keeping Firestore history.
        await _cloudClient.ackJob(
          idToken: token,
          jobId: job.jobId,
          status: 'downloaded',
          purgeFromCloud: docPaths.isEmpty,
        );
      }

      if (importedTotal > 0) {
        _cloudReceivedCount += importedTotal;
        _notice = 'Received $importedTotal file(s) from customer counter QR.';
      }
    } catch (e) {
      if (kDebugMode) {
        debugPrint('Cloud job sync failed: $e');
      }
    } finally {
      _isSyncingJobs = false;
      _safeNotify();
    }
    return importedTotal;
  }

  Future<void> _refreshSessionAndLoadShop() async {
    try {
      final token = await _ensureValidIdToken();
      final shopProfile = await _cloudClient.fetchMyShop(token);
      _shop = shopProfile;
      _settingsController?.updateShopName(shopProfile.shopName);
      _gateState = CloudAuthGateState.authenticated;
      _startPolling();
    } on PrintDeskCloudException catch (e) {
      if (e.needsOnboarding) {
        _shop = null;
        _gateState = CloudAuthGateState.needsOnboarding;
      } else if (e.statusCode == 401) {
        await signOut();
        _error = 'Session expired. Please sign in again.';
      } else {
        _error = e.message;
        _gateState = CloudAuthGateState.unauthenticated;
      }
    } catch (e) {
      _error = 'Unable to connect to cloud counter: $e';
      _gateState = CloudAuthGateState.unauthenticated;
    } finally {
      _isBusy = false;
      _safeNotify();
    }
  }

  Future<String> _ensureValidIdToken() async {
    final current = _session;
    if (current == null) {
      throw StateError('Not signed in');
    }
    if (!current.isTokenExpiringSoon) {
      return current.idToken;
    }
    final refreshed = await _authClient.refreshSession(current);
    _session = refreshed;
    await _sessionStore.save(refreshed);
    return refreshed.idToken;
  }

  void _startPolling() {
    _pollTimer?.cancel();
    syncIncomingJobs();
    _pollTimer = Timer.periodic(
      const Duration(seconds: 7),
      (_) => syncIncomingJobs(),
    );
  }

  void clearError() {
    _error = null;
    _notice = null;
    _safeNotify();
  }

  void _safeNotify() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _pollTimer?.cancel();
    super.dispose();
  }
}
