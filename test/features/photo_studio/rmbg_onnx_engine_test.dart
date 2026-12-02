import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:printdesk/features/photo_studio/data/rmbg_onnx_engine.dart';

void main() {
  group('RmbgOnnxEngine.downloadModel', () {
    test('follows redirect, streams bytes, reports progress, and saves atomically', () async {
      final tempDir = await Directory.systemTemp.createTemp('printdesk_dl_');
      addTearDown(() => tempDir.delete(recursive: true));

      final payload = List<int>.generate(4096, (i) => i % 256);
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));

      server.listen((request) async {
        if (request.uri.path == '/start') {
          request.response.statusCode = HttpStatus.movedTemporarily;
          request.response.headers.set(
            HttpHeaders.locationHeader,
            'http://127.0.0.1:${server.port}/model.onnx',
          );
          await request.response.close();
          return;
        }
        request.response.statusCode = HttpStatus.ok;
        request.response.contentLength = payload.length;
        request.response.add(payload);
        await request.response.close();
      });

      final engine = RmbgOnnxEngine(
        overrideModelsDirectory: tempDir.path,
        modelDownloadUri: Uri.parse('http://127.0.0.1:${server.port}/start'),
      );

      var lastReceived = 0;
      int? reportedTotal;
      final savedPath = await engine.downloadModel(
        onProgress: (received, total) {
          lastReceived = received;
          reportedTotal = total;
        },
      );

      expect(savedPath, p.join(tempDir.path, 'rmbg-1.4-q8.onnx'));
      expect(File(savedPath).readAsBytesSync(), payload);
      expect(File('$savedPath.tmp').existsSync(), isFalse);
      expect(lastReceived, payload.length);
      expect(reportedTotal, payload.length);
    });

    test('cleans up temporary file when cancelled', () async {
      final tempDir = await Directory.systemTemp.createTemp('printdesk_dl_cancel_');
      addTearDown(() => tempDir.delete(recursive: true));

      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));
      server.listen((request) async {
        request.response.statusCode = HttpStatus.ok;
        request.response.contentLength = 1024;
        request.response.add(List<int>.filled(1024, 1));
        await request.response.close();
      });

      final engine = RmbgOnnxEngine(
        overrideModelsDirectory: tempDir.path,
        modelDownloadUri: Uri.parse('http://127.0.0.1:${server.port}/model.onnx'),
      );

      await expectLater(
        () => engine.downloadModel(isCancelled: () => true),
        throwsStateError,
      );

      expect(
        File(p.join(tempDir.path, 'rmbg-1.4-q8.onnx')).existsSync(),
        isFalse,
      );
      expect(
        File(p.join(tempDir.path, 'rmbg-1.4-q8.onnx.tmp')).existsSync(),
        isFalse,
      );
    });
  });
}
