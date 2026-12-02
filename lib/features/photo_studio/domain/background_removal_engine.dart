import 'dart:typed_data';

enum BackgroundRemovalAvailability {
  ready('AI Ready (RMBG-1.4)'),
  modelMissing('Offline Model Required'),
  runtimeUnavailable('ONNX Runtime Unavailable');

  const BackgroundRemovalAvailability(this.label);

  final String label;
}

class BackgroundRemovalStatus {
  const BackgroundRemovalStatus({
    required this.availability,
    required this.detail,
    this.modelPath,
  });

  final BackgroundRemovalAvailability availability;
  final String detail;
  final String? modelPath;

  bool get isReady => availability == BackgroundRemovalAvailability.ready;
}

class BackgroundRemovalResult {
  const BackgroundRemovalResult({
    required this.alphaMask,
    required this.width,
    required this.height,
    required this.elapsedMs,
  });

  /// Single-channel alpha matte (`width * height` bytes, 0..255) at full source resolution.
  final Uint8List alphaMask;
  final int width;
  final int height;
  final int elapsedMs;
}

/// Interface for offline on-device portrait background segmentation.
abstract interface class BackgroundRemovalEngine {
  Future<BackgroundRemovalStatus> inspectStatus({String? configuredModelPath});

  /// Downloads the quantized RMBG-1.4 ONNX model to local storage for offline use.
  Future<String> downloadModel({
    void Function(int receivedBytes, int? totalBytes)? onProgress,
    bool Function()? isCancelled,
  });

  Future<BackgroundRemovalResult> removeBackground({
    required Uint8List rgbaBytes,
    required int width,
    required int height,
    required String modelPath,
    void Function(String statusText, double progress)? onProgress,
  });

  Future<void> dispose();
}

