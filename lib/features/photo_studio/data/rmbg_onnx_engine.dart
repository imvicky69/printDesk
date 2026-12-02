import 'dart:io';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_onnxruntime/flutter_onnxruntime.dart';
import 'package:image/image.dart' as img;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../domain/background_removal_engine.dart';

/// Native Windows ONNX Runtime implementation of xweet-bg-web's `briaai/RMBG-1.4` (q8)
/// background removal pipeline.
///
/// Executes tensor prep and mask resizing inside `Isolate.run` and inference
/// asynchronously on ONNX Runtime's C++ worker threads (`intraOpNumThreads: 2`)
/// so low-spec Windows machines stay responsive.
class RmbgOnnxEngine implements BackgroundRemovalEngine {
  RmbgOnnxEngine({
    OnnxRuntime? runtime,
    String? overrideModelsDirectory,
    Uri? modelDownloadUri,
  }) : _runtime = runtime ?? OnnxRuntime(),
       _overrideModelsDirectory = overrideModelsDirectory,
       _modelDownloadUri = modelDownloadUri ?? defaultModelDownloadUri;

  static final Uri defaultModelDownloadUri = Uri.parse(
    'https://huggingface.co/briaai/RMBG-1.4/resolve/main/onnx/model_quantized.onnx',
  );
  static const int modelInputSize = 1024;
  static const List<String> defaultModelFilenames = [
    'rmbg-1.4-q8.onnx',
    'model_quantized.onnx',
    'rmbg-1.4.onnx',
  ];

  final OnnxRuntime _runtime;
  final String? _overrideModelsDirectory;
  final Uri _modelDownloadUri;

  OrtSession? _cachedSession;
  String? _cachedModelPath;

  Future<List<String>> candidateModelPaths({String? configuredModelPath}) async {
    final candidates = <String>[];
    if (configuredModelPath != null && configuredModelPath.trim().isNotEmpty) {
      candidates.add(configuredModelPath.trim());
    }

    final searchDirs = <String>[];
    if (_overrideModelsDirectory != null) {
      searchDirs.add(_overrideModelsDirectory);
    }

    try {
      final exeDir = p.dirname(Platform.resolvedExecutable);
      searchDirs.add(p.join(exeDir, 'models'));
    } catch (_) {}

    try {
      final supportDir = await getApplicationSupportDirectory();
      searchDirs.add(p.join(supportDir.path, 'models'));
    } catch (_) {}

    try {
      final cwd = Directory.current.path;
      searchDirs.add(p.join(cwd, 'models'));
      searchDirs.add(p.join(cwd, '..', 'xweet-bg-web', 'models'));
    } catch (_) {}

    for (final dir in searchDirs) {
      for (final filename in defaultModelFilenames) {
        candidates.add(p.join(dir, filename));
      }
    }

    return candidates.toSet().toList(growable: false);
  }

  /// Copies a user-selected `.onnx` model into AppSupport `models/rmbg-1.4-q8.onnx`
  /// for reliable offline reuse, returning the stored path.
  Future<String> installLocalModelFile(String sourcePath) async {
    final sourceFile = File(sourcePath);
    if (!await sourceFile.exists()) {
      throw FileSystemException('Model file does not exist', sourcePath);
    }
    if (p.extension(sourcePath).toLowerCase() != '.onnx') {
      throw const FormatException('Select a valid .onnx model file.');
    }

    final targetDirPath = _overrideModelsDirectory ??
        p.join((await getApplicationSupportDirectory()).path, 'models');
    final targetDir = Directory(targetDirPath);
    if (!await targetDir.exists()) {
      await targetDir.create(recursive: true);
    }
    final destPath = p.join(targetDir.path, 'rmbg-1.4-q8.onnx');
    if (p.canonicalize(sourcePath) != p.canonicalize(destPath)) {
      await sourceFile.copy(destPath);
    }
    return destPath;
  }

  @override
  Future<String> downloadModel({
    void Function(int receivedBytes, int? totalBytes)? onProgress,
    bool Function()? isCancelled,
  }) async {
    final targetDirPath = _overrideModelsDirectory ??
        p.join((await getApplicationSupportDirectory()).path, 'models');
    final targetDir = Directory(targetDirPath);
    if (!await targetDir.exists()) {
      await targetDir.create(recursive: true);
    }

    final destFile = File(p.join(targetDir.path, 'rmbg-1.4-q8.onnx'));
    final tempFile = File('${destFile.path}.tmp');
    if (await tempFile.exists()) {
      await tempFile.delete();
    }

    final client = HttpClient()..connectionTimeout = const Duration(seconds: 20);
    try {
      var currentUri = _modelDownloadUri;
      HttpClientResponse? response;

      for (var hop = 0; hop < 6; hop++) {
        if (isCancelled?.call() == true) {
          throw StateError('Download cancelled.');
        }
        final request = await client.getUrl(currentUri);
        request.followRedirects = false;
        request.headers.set(HttpHeaders.userAgentHeader, 'PrintDesk-by-xweet/1.0');
        final res = await request.close();
        if (res.isRedirect) {
          final location = res.headers.value(HttpHeaders.locationHeader);
          await res.drain<void>();
          if (location == null || location.isEmpty) {
            throw HttpException('Redirect without location', uri: currentUri);
          }
          currentUri = currentUri.resolve(location);
          continue;
        }
        response = res;
        break;
      }

      if (response == null) {
        throw HttpException('Too many redirects', uri: currentUri);
      }
      if (response.statusCode != HttpStatus.ok) {
        await response.drain<void>();
        throw HttpException(
          'Model server returned HTTP ${response.statusCode}',
          uri: currentUri,
        );
      }

      final totalBytes =
          response.contentLength > 0 ? response.contentLength : null;
      var receivedBytes = 0;
      final sink = tempFile.openWrite();
      try {
        await for (final chunk in response) {
          if (isCancelled?.call() == true) {
            throw StateError('Download cancelled.');
          }
          sink.add(chunk);
          receivedBytes += chunk.length;
          onProgress?.call(receivedBytes, totalBytes);
        }
        await sink.flush();
      } finally {
        await sink.close();
      }

      if (receivedBytes < 1024 * 1024 && _modelDownloadUri == defaultModelDownloadUri) {
        throw const FormatException(
          'Downloaded model file appears incomplete (< 1 MB).',
        );
      }

      if (await destFile.exists()) {
        await destFile.delete();
      }
      await tempFile.rename(destFile.path);
      return destFile.path;
    } catch (_) {
      if (await tempFile.exists()) {
        await tempFile.delete();
      }
      rethrow;
    } finally {
      client.close(force: true);
    }
  }

  @override
  Future<BackgroundRemovalStatus> inspectStatus({
    String? configuredModelPath,
  }) async {
    if (!Platform.isWindows) {
      return const BackgroundRemovalStatus(
        availability: BackgroundRemovalAvailability.runtimeUnavailable,
        detail: 'ONNX Runtime Windows inference requires a Windows host.',
      );
    }

    try {
      await _runtime.getAvailableProviders();
    } catch (error) {
      return BackgroundRemovalStatus(
        availability: BackgroundRemovalAvailability.runtimeUnavailable,
        detail: 'ONNX Runtime failed to initialize: $error',
      );
    }

    final candidates = await candidateModelPaths(
      configuredModelPath: configuredModelPath,
    );
    for (final path in candidates) {
      final file = File(path);
      if (await file.exists() && await file.length() > 1024 * 1024) {
        return BackgroundRemovalStatus(
          availability: BackgroundRemovalAvailability.ready,
          detail: 'Offline model loaded (${p.basename(path)})',
          modelPath: path,
        );
      }
    }

    return const BackgroundRemovalStatus(
      availability: BackgroundRemovalAvailability.modelMissing,
      detail:
          'Place briaai/RMBG-1.4 quantized model (rmbg-1.4-q8.onnx / model_quantized.onnx) in the local models folder or locate it from disk.',
    );
  }

  Future<OrtSession> _getOrCreateSession(String modelPath) async {
    if (_cachedSession != null && _cachedModelPath == modelPath) {
      return _cachedSession!;
    }
    await _cachedSession?.close();
    _cachedSession = null;
    _cachedModelPath = null;

    final options = OrtSessionOptions(
      intraOpNumThreads: 2,
      interOpNumThreads: 1,
      providers: const [OrtProvider.CPU],
      useArena: true,
    );

    final session = await _runtime.createSession(modelPath, options: options);
    _cachedSession = session;
    _cachedModelPath = modelPath;
    return session;
  }

  @override
  Future<BackgroundRemovalResult> removeBackground({
    required Uint8List rgbaBytes,
    required int width,
    required int height,
    required String modelPath,
    void Function(String statusText, double progress)? onProgress,
  }) async {
    final stopwatch = Stopwatch()..start();

    onProgress?.call('Loading ONNX session…', 0.15);
    final session = await _getOrCreateSession(modelPath);

    onProgress?.call('Preparing 1024×1024 portrait tensor…', 0.35);
    final nchwTensor = await Isolate.run(
      () => _prepareRmbgInputTensor(rgbaBytes, width, height),
    );

    final inputName =
        session.inputNames.isNotEmpty ? session.inputNames.first : 'input';
    final inputValue = await OrtValue.fromList(
      nchwTensor,
      [1, 3, modelInputSize, modelInputSize],
    );

    Map<String, OrtValue>? outputs;
    try {
      onProgress?.call('Running on-device AI segmentation…', 0.65);
      outputs = await session.run({inputName: inputValue});

      final outputName =
          session.outputNames.isNotEmpty ? session.outputNames.first : outputs.keys.first;
      final outputTensor = outputs[outputName] ?? outputs.values.first;
      final flatOutput = await outputTensor.asFlattenedList();

      onProgress?.call('Resizing full-resolution alpha matte…', 0.88);
      final alphaMask = await Isolate.run(
        () => _extractAndResizeAlphaMask(flatOutput, width, height),
      );

      stopwatch.stop();
      onProgress?.call('Done', 1.0);

      return BackgroundRemovalResult(
        alphaMask: alphaMask,
        width: width,
        height: height,
        elapsedMs: stopwatch.elapsedMilliseconds,
      );
    } finally {
      await inputValue.dispose();
      if (outputs != null) {
        for (final val in outputs.values) {
          await val.dispose();
        }
      }
    }
  }

  @override
  Future<void> dispose() async {
    await _cachedSession?.close();
    _cachedSession = null;
    _cachedModelPath = null;
  }

  /// Matches `xweet-bg-web/src/app/worker.ts` AutoProcessor config:
  /// resize to 1024×1024, rescale 1/255, normalize mean=0.5, std=1.0 -> NCHW float32.
  static Float32List _prepareRmbgInputTensor(
    Uint8List rgbaBytes,
    int width,
    int height,
  ) {
    final src = img.Image.fromBytes(
      width: width,
      height: height,
      bytes: rgbaBytes.buffer,
      numChannels: 4,
      order: img.ChannelOrder.rgba,
    );
    final resized = (width == modelInputSize && height == modelInputSize)
        ? src
        : img.copyResize(
            src,
            width: modelInputSize,
            height: modelInputSize,
            interpolation: img.Interpolation.linear,
          );

    final bytes = resized.getBytes(order: img.ChannelOrder.rgba);
    const planeSize = modelInputSize * modelInputSize;
    final tensor = Float32List(3 * planeSize);
    const inv255 = 1.0 / 255.0;

    for (var i = 0; i < planeSize; i++) {
      final pIdx = i * 4;
      tensor[i] = bytes[pIdx] * inv255 - 0.5;
      tensor[planeSize + i] = bytes[pIdx + 1] * inv255 - 0.5;
      tensor[2 * planeSize + i] = bytes[pIdx + 2] * inv255 - 0.5;
    }
    return tensor;
  }

  static Uint8List _extractAndResizeAlphaMask(
    List<dynamic> flatOutput,
    int targetW,
    int targetH,
  ) {
    const planeSize = modelInputSize * modelInputSize;
    final mask1024 = img.Image(
      width: modelInputSize,
      height: modelInputSize,
      numChannels: 1,
    );

    final count = math.min(planeSize, flatOutput.length);
    for (var i = 0; i < count; i++) {
      final raw = (flatOutput[i] as num).toDouble();
      final v = (raw * 255.0).round().clamp(0, 255);
      final x = i % modelInputSize;
      final y = i ~/ modelInputSize;
      mask1024.setPixelR(x, y, v);
    }

    final resized = (targetW == modelInputSize && targetH == modelInputSize)
        ? mask1024
        : img.copyResize(
            mask1024,
            width: targetW,
            height: targetH,
            interpolation: img.Interpolation.linear,
          );

    return resized.getBytes(order: img.ChannelOrder.red);
  }
}

