import 'dart:io';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:image/image.dart' as img;
import 'package:path/path.dart' as p;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../domain/passport_presets.dart';
import '../domain/passport_sheet_plan.dart';
import 'passport_layout_planner.dart';

class LoadedPortrait {
  const LoadedPortrait({
    required this.filePath,
    required this.fileName,
    required this.fileSizeBytes,
    required this.originalWidth,
    required this.originalHeight,
    required this.originalRgba,
    required this.previewWidth,
    required this.previewHeight,
    required this.previewRgba,
    required this.hasAlphaMask,
    required this.initialCrop,
  });

  final String filePath;
  final String fileName;
  final int fileSizeBytes;
  final int originalWidth;
  final int originalHeight;
  final Uint8List originalRgba;
  final int previewWidth;
  final int previewHeight;
  final Uint8List previewRgba;
  final bool hasAlphaMask;
  final PortraitCropFrame initialCrop;
}

class RenderedSheetOutput {
  const RenderedSheetOutput({
    required this.pageIndex,
    required this.widthPx,
    required this.heightPx,
    required this.widthMm,
    required this.heightMm,
    required this.rgbaBytes,
    required this.encodedBytes,
  });

  final int pageIndex;
  final int widthPx;
  final int heightPx;
  final double widthMm;
  final double heightMm;
  final Uint8List rgbaBytes;
  final Uint8List encodedBytes;
}

/// Non-blocking Isolate-powered portrait inspection, defringing, auto-framing,
/// preview rendering, and 300 DPI sheet generation.
class PortraitImageProcessor {
  const PortraitImageProcessor();

  static const Set<String> supportedExtensions = {
    '.jpg',
    '.jpeg',
    '.png',
    '.webp',
    '.bmp',
  };

  Future<LoadedPortrait> loadPortraitFile(String filePath) async {
    final ext = p.extension(filePath).toLowerCase();
    if (!supportedExtensions.contains(ext)) {
      throw FormatException(
        'Unsupported image format "$ext". Select a JPG, PNG, WEBP, or BMP portrait.',
      );
    }

    final file = File(filePath);
    if (!await file.exists()) {
      throw FileSystemException('Image file does not exist', filePath);
    }

    final fileBytes = await file.readAsBytes();
    if (fileBytes.isEmpty) {
      throw FormatException('Image "${p.basename(filePath)}" is empty.');
    }

    final fileName = p.basename(filePath);
    final fileSize = fileBytes.length;

    return Isolate.run(() {
      final decoded = img.decodeImage(fileBytes);
      if (decoded == null || decoded.width <= 0 || decoded.height <= 0) {
        throw FormatException('Could not decode portrait "$fileName".');
      }

      final baked = img.bakeOrientation(decoded);
      final rgbaImage = baked.numChannels == 4
          ? baked
          : baked.convert(numChannels: 4);
      final origW = rgbaImage.width;
      final origH = rgbaImage.height;
      final origRgba = rgbaImage.getBytes(order: img.ChannelOrder.rgba);

      // Build lightweight preview proxy (<= 1100px) so live slider/drag stays responsive on low-spec PCs.
      const maxPreviewDim = 1100;
      late final int prevW;
      late final int prevH;
      late final Uint8List prevRgba;
      if (origW <= maxPreviewDim && origH <= maxPreviewDim) {
        prevW = origW;
        prevH = origH;
        prevRgba = Uint8List.fromList(origRgba);
      } else {
        final scale = math.min(maxPreviewDim / origW, maxPreviewDim / origH);
        prevW = math.max(1, (origW * scale).round());
        prevH = math.max(1, (origH * scale).round());
        final resized = img.copyResize(
          rgbaImage,
          width: prevW,
          height: prevH,
          interpolation: img.Interpolation.linear,
        );
        prevRgba = resized.getBytes(order: img.ChannelOrder.rgba);
      }

      final hasAlpha = _detectMeaningfulAlpha(prevRgba);
      final crop = hasAlpha
          ? analyzePortraitFromAlpha(prevRgba, prevW, prevH)
          : analyzeOpaquePortrait(prevRgba, prevW, prevH);

      return LoadedPortrait(
        filePath: filePath,
        fileName: fileName,
        fileSizeBytes: fileSize,
        originalWidth: origW,
        originalHeight: origH,
        originalRgba: origRgba,
        previewWidth: prevW,
        previewHeight: prevH,
        previewRgba: prevRgba,
        hasAlphaMask: hasAlpha,
        initialCrop: crop,
      );
    });
  }

  /// Applies an alpha matte (`0..255`, [width]×[height]) onto [originalRgba],
  /// produces both clean and defringed RGBA buffers plus updated preview proxies,
  /// and runs passport silhouette detection off the UI thread.
  Future<({
    Uint8List rawCutoutRgba,
    Uint8List defringedCutoutRgba,
    Uint8List previewRawRgba,
    Uint8List previewDefringedRgba,
    int previewWidth,
    int previewHeight,
    PortraitCropFrame cropFrame,
  })> applyAlphaMaskAndAnalyze({
    required Uint8List originalRgba,
    required Uint8List alphaMask,
    required int width,
    required int height,
    required int previewWidth,
    required int previewHeight,
  }) {
    return Isolate.run(() {
      final raw = Uint8List.fromList(originalRgba);
      final pixelCount = math.min(alphaMask.length, width * height);
      for (var i = 0; i < pixelCount; i++) {
        raw[i * 4 + 3] = alphaMask[i];
      }

      final defringed = defringeRgba(raw, width, height);

      final rawImg = img.Image.fromBytes(
        width: width,
        height: height,
        bytes: raw.buffer,
        numChannels: 4,
        order: img.ChannelOrder.rgba,
      );
      final defringedImg = img.Image.fromBytes(
        width: width,
        height: height,
        bytes: defringed.buffer,
        numChannels: 4,
        order: img.ChannelOrder.rgba,
      );

      final Uint8List prevRaw;
      final Uint8List prevDefringed;
      if (previewWidth == width && previewHeight == height) {
        prevRaw = Uint8List.fromList(raw);
        prevDefringed = Uint8List.fromList(defringed);
      } else {
        prevRaw = img.copyResize(
          rawImg,
          width: previewWidth,
          height: previewHeight,
          interpolation: img.Interpolation.linear,
        ).getBytes(order: img.ChannelOrder.rgba);
        prevDefringed = img.copyResize(
          defringedImg,
          width: previewWidth,
          height: previewHeight,
          interpolation: img.Interpolation.linear,
        ).getBytes(order: img.ChannelOrder.rgba);
      }

      final cropFrame = analyzePortraitFromAlpha(
        prevDefringed,
        previewWidth,
        previewHeight,
      );

      return (
        rawCutoutRgba: raw,
        defringedCutoutRgba: defringed,
        previewRawRgba: prevRaw,
        previewDefringedRgba: prevDefringed,
        previewWidth: previewWidth,
        previewHeight: previewHeight,
        cropFrame: cropFrame,
      );
    });
  }

  Future<Uint8List> renderSinglePreviewPng({
    required Uint8List subjectRgba,
    required int subjectWidth,
    required int subjectHeight,
    required double photoWmm,
    required double photoHmm,
    required PortraitAdjustments adjustments,
    int targetHeightPx = 380,
  }) {
    return Isolate.run(() {
      final targetW = math.max(
        100,
        (targetHeightPx * (photoWmm / photoHmm)).round(),
      );
      final tile = renderPassportTileImage(
        tileW: targetW,
        tileH: targetHeightPx,
        subjectRgba: subjectRgba,
        subjectW: subjectWidth,
        subjectH: subjectHeight,
        adjustments: adjustments,
      );
      return Uint8List.fromList(img.encodePng(tile));
    });
  }

  Future<Uint8List> renderSheetPreviewPng({
    required Uint8List subjectRgba,
    required int subjectWidth,
    required int subjectHeight,
    required SheetPlan plan,
    required int pageIndex,
    required double photoWmm,
    required double photoHmm,
    required PortraitAdjustments adjustments,
    required CutGuideStyle cutGuides,
    bool showReusableOffcut = true,
    double maxBoxW = 620,
    double maxBoxH = 440,
  }) {
    return Isolate.run(() {
      final page = plan.pages[pageIndex.clamp(0, plan.pages.length - 1)];
      final scale = math.min(
        maxBoxW / plan.sheetWmm,
        maxBoxH / plan.sheetHmm,
      );
      final outW = math.max(180, (plan.sheetWmm * scale).round());
      final outH = math.max(180, (plan.sheetHmm * scale).round());

      final sheet = img.Image(width: outW, height: outH, numChannels: 4);
      img.fill(sheet, color: img.ColorRgba8(255, 255, 255, 255));

      final tileW = math.max(16, (photoWmm * scale).round());
      final tileH = math.max(16, (photoHmm * scale).round());
      final uprightTile = renderPassportTileImage(
        tileW: tileW,
        tileH: tileH,
        subjectRgba: subjectRgba,
        subjectW: subjectWidth,
        subjectH: subjectHeight,
        adjustments: adjustments,
      );
      final rotatedTile = plan.hasRotatedTiles
          ? img.copyRotate(uprightTile, angle: -90)
          : null;

      for (final tile in page.tiles) {
        final dx = (tile.xMm * scale).round();
        final dy = (tile.yMm * scale).round();
        final src = tile.rotated ? rotatedTile! : uprightTile;
        img.compositeImage(sheet, src, dstX: dx, dstY: dy);
      }

      if (plan.orientation != SheetPlanOrientation.single) {
        _drawCutGuides(sheet, page.tiles, scale, cutGuides);

        if (showReusableOffcut && page.reusableRectMm != null) {
          final r = page.reusableRectMm!;
          final rx = (r.xMm * scale).round();
          final ry = (r.yMm * scale).round();
          final rw = (r.wMm * scale).round();
          final rh = (r.hMm * scale).round();
          if (rw > 4 && rh > 4) {
            img.fillRect(
              sheet,
              x1: rx,
              y1: ry,
              x2: rx + rw,
              y2: ry + rh,
              color: img.ColorRgba8(239, 246, 255, 180),
            );
            img.drawRect(
              sheet,
              x1: rx,
              y1: ry,
              x2: rx + rw - 1,
              y2: ry + rh - 1,
              color: img.ColorRgba8(147, 197, 253, 255),
            );
          }
        }
      }

      return Uint8List.fromList(img.encodePng(sheet));
    });
  }

  /// Generates full 300 DPI pages ready for JPG/PNG/PDF export or direct printing.
  Future<List<RenderedSheetOutput>> render300DpiSheets({
    required Uint8List subjectRgba,
    required int subjectWidth,
    required int subjectHeight,
    required SheetPlan plan,
    required double photoWmm,
    required double photoHmm,
    required PortraitAdjustments adjustments,
    required CutGuideStyle cutGuides,
    required PhotoExportFormat format,
  }) {
    return Isolate.run(() {
      const dpi = 300;
      const pxPerMm = dpi / 25.4;

      final tileW = PassportLayoutPlanner.mmToPx(photoWmm, dpi: dpi);
      final tileH = PassportLayoutPlanner.mmToPx(photoHmm, dpi: dpi);
      final uprightTile = renderPassportTileImage(
        tileW: tileW,
        tileH: tileH,
        subjectRgba: subjectRgba,
        subjectW: subjectWidth,
        subjectH: subjectHeight,
        adjustments: adjustments,
      );
      final rotatedTile = plan.hasRotatedTiles
          ? img.copyRotate(uprightTile, angle: -90)
          : null;

      final outputs = <RenderedSheetOutput>[];
      for (final page in plan.pages) {
        final sheetWpx = PassportLayoutPlanner.mmToPx(plan.sheetWmm, dpi: dpi);
        final sheetHpx = PassportLayoutPlanner.mmToPx(plan.sheetHmm, dpi: dpi);
        final sheet = img.Image(
          width: sheetWpx,
          height: sheetHpx,
          numChannels: 4,
        );
        img.fill(sheet, color: img.ColorRgba8(255, 255, 255, 255));

        for (final tile in page.tiles) {
          final dx = (tile.xMm * pxPerMm).round();
          final dy = (tile.yMm * pxPerMm).round();
          final src = tile.rotated ? rotatedTile! : uprightTile;
          img.compositeImage(sheet, src, dstX: dx, dstY: dy);
        }

        if (plan.orientation != SheetPlanOrientation.single) {
          _drawCutGuides(sheet, page.tiles, pxPerMm, cutGuides);
        }

        final encoded = switch (format) {
          PhotoExportFormat.png => Uint8List.fromList(img.encodePng(sheet)),
          PhotoExportFormat.jpg || PhotoExportFormat.pdf => Uint8List.fromList(
            img.encodeJpg(sheet, quality: 96),
          ),
        };

        outputs.add(
          RenderedSheetOutput(
            pageIndex: page.pageIndex,
            widthPx: sheetWpx,
            heightPx: sheetHpx,
            widthMm: plan.sheetWmm,
            heightMm: plan.sheetHmm,
            rgbaBytes: sheet.getBytes(order: img.ChannelOrder.rgba),
            encodedBytes: encoded,
          ),
        );
      }
      return outputs;
    });
  }

  /// Builds a print-ready 300 DPI multi-page PDF preserving exact physical mm dimensions.
  Future<Uint8List> build300DpiPdf(List<RenderedSheetOutput> sheets) async {
    final doc = pw.Document();
    for (final sheet in sheets) {
      final pageFormat = PdfPageFormat(
        sheet.widthMm * PdfPageFormat.mm,
        sheet.heightMm * PdfPageFormat.mm,
        marginAll: 0,
      );
      final image = pw.MemoryImage(sheet.encodedBytes);
      doc.addPage(
        pw.Page(
          pageFormat: pageFormat,
          margin: pw.EdgeInsets.zero,
          build: (_) => pw.SizedBox.expand(
            child: pw.Image(image, fit: pw.BoxFit.fill),
          ),
        ),
      );
    }
    return doc.save();
  }

  static bool _detectMeaningfulAlpha(Uint8List rgba) {
    final len = rgba.length;
    var transparentCount = 0;
    var sampled = 0;
    for (var i = 3; i < len; i += 16) {
      sampled++;
      if (rgba[i] < 245) {
        transparentCount++;
      }
    }
    return sampled > 0 && transparentCount > sampled * 0.02;
  }

  /// Port of xweet-bg-web `defringeCanvas`: shifts RGB of semi-transparent edge
  /// pixels (`alpha 5..234`) toward nearby opaque foreground pixels.
  static Uint8List defringeRgba(Uint8List source, int w, int h) {
    final out = Uint8List.fromList(source);
    const radius = 2;

    for (var y = 0; y < h; y++) {
      for (var x = 0; x < w; x++) {
        final idx = (y * w + x) * 4;
        final a = source[idx + 3];
        if (a > 4 && a < 235) {
          var rSum = 0;
          var gSum = 0;
          var bSum = 0;
          var weightSum = 0;

          for (var dy = -radius; dy <= radius; dy++) {
            final ny = y + dy;
            if (ny < 0 || ny >= h) continue;
            for (var dx = -radius; dx <= radius; dx++) {
              final nx = x + dx;
              if (nx < 0 || nx >= w) continue;
              final nIdx = (ny * w + nx) * 4;
              final na = source[nIdx + 3];
              if (na >= 235) {
                rSum += source[nIdx] * na;
                gSum += source[nIdx + 1] * na;
                bSum += source[nIdx + 2] * na;
                weightSum += na;
              }
            }
          }

          if (weightSum > 0) {
            final blend = math.min(0.85, (235 - a) / 235.0);
            out[idx] = (source[idx] * (1 - blend) + (rSum / weightSum) * blend)
                .round()
                .clamp(0, 255);
            out[idx + 1] =
                (source[idx + 1] * (1 - blend) + (gSum / weightSum) * blend)
                    .round()
                    .clamp(0, 255);
            out[idx + 2] =
                (source[idx + 2] * (1 - blend) + (bSum / weightSum) * blend)
                    .round()
                    .clamp(0, 255);
          }
        }
      }
    }
    return out;
  }

  /// Exact port of xweet-bg-web `analyzePortraitForPassport` for alpha cutouts.
  static PortraitCropFrame analyzePortraitFromAlpha(
    Uint8List rgba,
    int w,
    int h,
  ) {
    if (w < 8 || h < 8) {
      return PortraitCropFrame.fallback;
    }

    const maxAnalysisH = 240;
    final scale = math.min(1.0, maxAnalysisH / h);
    final aw = math.max(8, (w * scale).round());
    final ah = math.max(8, (h * scale).round());

    final srcImg = img.Image.fromBytes(
      width: w,
      height: h,
      bytes: rgba.buffer,
      numChannels: 4,
      order: img.ChannelOrder.rgba,
    );
    final small = (aw == w && ah == h)
        ? srcImg
        : img.copyResize(
            srcImg,
            width: aw,
            height: ah,
            interpolation: img.Interpolation.linear,
          );
    final data = small.getBytes(order: img.ChannelOrder.rgba);

    const alphaThresh = 24;
    final minRowPixels = math.max(2, (aw * 0.015).round());

    final rowCounts = List<int>.filled(ah, 0);
    final rowCenters = List<double>.filled(ah, aw / 2);

    for (var y = 0; y < ah; y++) {
      var count = 0;
      var sumX = 0;
      final rowBase = y * aw * 4;
      for (var x = 0; x < aw; x++) {
        if (data[rowBase + x * 4 + 3] > alphaThresh) {
          count++;
          sumX += x;
        }
      }
      rowCounts[y] = count;
      rowCenters[y] = count > 0 ? sumX / count : aw / 2;
    }

    var topY = -1;
    for (var y = 0; y < ah - 2; y++) {
      if (rowCounts[y] >= minRowPixels) {
        var support = 0;
        if (rowCounts[y + 1] >= minRowPixels) support++;
        if (rowCounts[y + 2] >= minRowPixels) support++;
        if (y + 3 < ah && rowCounts[y + 3] >= minRowPixels) support++;
        if (support >= 2) {
          topY = y;
          break;
        }
      }
    }

    var bottomY = -1;
    for (var y = ah - 1; y >= 0; y--) {
      if (rowCounts[y] >= minRowPixels) {
        bottomY = y;
        break;
      }
    }

    if (topY < 0 || bottomY <= topY + 6) {
      return PortraitCropFrame.fallback;
    }

    final subjH = bottomY - topY;
    final topSampleEnd = math.min(
      bottomY,
      topY + math.max(6, (subjH * 0.14).round()),
    );
    final topCs = <double>[];
    for (var y = topY; y <= topSampleEnd; y++) {
      if (rowCounts[y] >= minRowPixels) topCs.add(rowCenters[y]);
    }
    topCs.sort();
    final initialCenterX =
        topCs.isNotEmpty ? topCs[topCs.length ~/ 2] : aw / 2;

    final spanW = List<double>.filled(ah, 0);
    final spanC = List<double>.filled(ah, 0);
    final maxGap = math.max(3, (aw * 0.02).round());

    for (var y = topY; y <= bottomY; y++) {
      final rowBase = y * aw * 4;
      var bestStart = -1;
      var bestEnd = -1;
      var bestDist = double.infinity;

      var x = 0;
      while (x < aw) {
        if (data[rowBase + x * 4 + 3] > alphaThresh) {
          final start = x;
          var end = x;
          var gap = 0;
          while (x < aw) {
            if (data[rowBase + x * 4 + 3] > alphaThresh) {
              end = x;
              gap = 0;
            } else {
              gap++;
              if (gap > maxGap) break;
            }
            x++;
          }
          final mid = (start + end) / 2;
          final dist = (mid - initialCenterX).abs();
          if (end - start + 1 >= minRowPixels && dist < bestDist) {
            bestDist = dist;
            bestStart = start;
            bestEnd = end;
          }
        }
        x++;
      }

      if (bestStart >= 0) {
        spanW[y] = (bestEnd - bestStart + 1).toDouble();
        spanC[y] = (bestStart + bestEnd) / 2;
      } else {
        spanW[y] = rowCounts[y].toDouble();
        spanC[y] = initialCenterX;
      }
    }

    final smoothW = List<double>.filled(ah, 0);
    for (var y = topY; y <= bottomY; y++) {
      var sum = 0.0;
      var cnt = 0;
      for (var k = -2; k <= 2; k++) {
        final yy = y + k;
        if (yy >= topY && yy <= bottomY) {
          sum += spanW[yy];
          cnt++;
        }
      }
      smoothW[y] = cnt > 0 ? sum / cnt : spanW[y];
    }

    var runningHeadW = 0.0;
    var shoulderY = -1;
    for (var y = topY; y <= bottomY; y++) {
      final dy = y - topY;
      final curW = smoothW[y];
      if (dy <= math.max(8.0, runningHeadW * 0.8)) {
        if (curW > runningHeadW) runningHeadW = curW;
      } else if (runningHeadW > 0 && curW >= runningHeadW * 1.35) {
        var persist = 0;
        for (var k = 1; k <= 3 && y + k <= bottomY; k++) {
          if (smoothW[y + k] >= runningHeadW * 1.25) persist++;
        }
        if (persist >= 2) {
          shoulderY = y;
          break;
        }
      }
    }

    if (runningHeadW < 6) runningHeadW = math.max(8.0, aw * 0.2);

    var estHeadH = shoulderY > topY
        ? math.min(
            runningHeadW * 1.45,
            math.max(runningHeadW * 1.12, (shoulderY - topY) * 0.86),
          )
        : math.min(
            subjH * 0.78,
            math.max(runningHeadW * 1.28, subjH * 0.56),
          );
    estHeadH = math.max(14.0, estHeadH);

    final faceCs = <double>[];
    final fStart = (topY + estHeadH * 0.12).round();
    final fEnd = math.min(bottomY, (topY + estHeadH * 0.78).round());
    for (var y = fStart; y <= fEnd; y++) {
      if (spanW[y] > 0) faceCs.add(spanC[y]);
    }
    faceCs.sort();
    final faceCenterX =
        faceCs.isNotEmpty ? faceCs[faceCs.length ~/ 2] : initialCenterX;

    var frameH = estHeadH / 0.6;
    var cropTop = topY <= 2 ? 0.0 : topY - 0.1 * frameH;
    var cropBottom = cropTop + frameH;

    if (cropBottom > bottomY && subjH >= estHeadH * 0.82) {
      cropBottom = bottomY.toDouble();
      frameH = topY <= 2 ? subjH.toDouble() : subjH / 0.89;
      cropTop = cropBottom - frameH;
    }

    return PortraitCropFrame(
      centerXNorm: (faceCenterX / aw).clamp(0.05, 0.95),
      centerYNorm: ((cropTop + cropBottom) / 2 / ah).clamp(0.05, 0.95),
      heightNorm: (frameH / ah).clamp(0.14, 1.4),
      detected: true,
      source: CropDetectionSource.alphaMask,
    );
  }

  /// Lightweight YCbCr skin-chrominance portrait detector used for unmasked RGB
  /// photos before AI background segmentation runs.
  static PortraitCropFrame analyzeOpaquePortrait(
    Uint8List rgba,
    int w,
    int h,
  ) {
    if (w < 16 || h < 16) {
      return PortraitCropFrame.fallback;
    }

    const targetH = 160;
    final scale = math.min(1.0, targetH / h);
    final aw = math.max(16, (w * scale).round());
    final ah = math.max(16, (h * scale).round());

    final srcImg = img.Image.fromBytes(
      width: w,
      height: h,
      bytes: rgba.buffer,
      numChannels: 4,
      order: img.ChannelOrder.rgba,
    );
    final small = (aw == w && ah == h)
        ? srcImg
        : img.copyResize(
            srcImg,
            width: aw,
            height: ah,
            interpolation: img.Interpolation.linear,
          );
    final data = small.getBytes(order: img.ChannelOrder.rgba);

    var skinCount = 0;
    var sumX = 0.0;
    var minY = ah;
    var maxY = 0;

    // Focus scan in upper 70% where face normally resides.
    final scanMaxY = (ah * 0.72).round();
    final marginX = (aw * 0.1).round();

    for (var y = (ah * 0.04).round(); y < scanMaxY; y++) {
      for (var x = marginX; x < aw - marginX; x++) {
        final idx = (y * aw + x) * 4;
        final r = data[idx];
        final g = data[idx + 1];
        final b = data[idx + 2];

        // Standard YCbCr skin chrominance bounds.
        final cb = 128 - 0.168736 * r - 0.331264 * g + 0.5 * b;
        final cr = 128 + 0.5 * r - 0.418688 * g - 0.081312 * b;
        if (r > 60 && g > 40 && b > 20 && cb >= 77 && cb <= 127 && cr >= 133 && cr <= 173) {
          skinCount++;
          sumX += x;
          if (y < minY) minY = y;
          if (y > maxY) maxY = y;
        }
      }
    }

    if (skinCount < (aw * ah * 0.01)) {
      return const PortraitCropFrame(
        centerXNorm: 0.5,
        centerYNorm: 0.44,
        heightNorm: 0.85,
        detected: false,
        source: CropDetectionSource.none,
      );
    }

    final faceCenterX = (sumX / skinCount) / aw;
    final faceH = math.max(18.0, (maxY - minY).toDouble());
    // Estimate hair crown slightly above detected skin top.
    final crownY = math.max(0.0, minY - faceH * 0.28);
    final estHeadH = faceH * 1.32;
    final frameH = estHeadH / 0.6;
    final cropTop = crownY - frameH * 0.1;
    final centerYNorm = ((cropTop + frameH / 2) / ah).clamp(0.15, 0.85);
    final heightNorm = (frameH / ah).clamp(0.28, 1.15);

    return PortraitCropFrame(
      centerXNorm: faceCenterX.clamp(0.15, 0.85),
      centerYNorm: centerYNorm,
      heightNorm: heightNorm,
      detected: true,
      source: CropDetectionSource.heuristic,
    );
  }

  /// Renders a cropped passport photo tile onto a solid backdrop at [tileW]×[tileH].
  static img.Image renderPassportTileImage({
    required int tileW,
    required int tileH,
    required Uint8List subjectRgba,
    required int subjectW,
    required int subjectH,
    required PortraitAdjustments adjustments,
  }) {
    final tile = img.Image(width: tileW, height: tileH, numChannels: 4);
    final bg = adjustments.backgroundColor;
    final bgR = (bg.r * 255).round().clamp(0, 255);
    final bgG = (bg.g * 255).round().clamp(0, 255);
    final bgB = (bg.b * 255).round().clamp(0, 255);

    img.fill(tile, color: img.ColorRgba8(bgR, bgG, bgB, 255));

    final crop = adjustments.crop;
    final effectiveHeightNorm = crop.heightNorm / math.max(0.25, adjustments.zoom);
    final cropH = effectiveHeightNorm * subjectH;
    final scale = tileH / math.max(1.0, cropH);

    final targetCenterX = (crop.centerXNorm - adjustments.panXNorm) * subjectW;
    final targetCenterY = (crop.centerYNorm - adjustments.panYNorm) * subjectH;

    final drawX = tileW / 2 - targetCenterX * scale;
    final drawY = tileH / 2 - targetCenterY * scale;

    final brightnessOffset = adjustments.brightness * 1.4;
    final contrastFactor = (100 + adjustments.contrast * 1.2) / 100.0;
    final applyTone = adjustments.brightness != 0 || adjustments.contrast != 0;

    final invScale = 1.0 / math.max(0.0001, scale);

    // Sample directly from original subjectRgba onto tile using bilinear interpolation
    // so arbitrary zoom/pan stays crisp without allocating an oversized scaled buffer.
    for (var dy = 0; dy < tileH; dy++) {
      final sy = (dy - drawY) * invScale;
      if (sy < 0 || sy >= subjectH - 1) continue;
      final y0 = sy.floor();
      final fy = sy - y0;
      final row0 = y0 * subjectW * 4;
      final row1 = (y0 + 1) * subjectW * 4;

      for (var dx = 0; dx < tileW; dx++) {
        final sx = (dx - drawX) * invScale;
        if (sx < 0 || sx >= subjectW - 1) continue;
        final x0 = sx.floor();
        final fx = sx - x0;

        final i00 = row0 + x0 * 4;
        final i10 = i00 + 4;
        final i01 = row1 + x0 * 4;
        final i11 = i01 + 4;

        final w00 = (1 - fx) * (1 - fy);
        final w10 = fx * (1 - fy);
        final w01 = (1 - fx) * fy;
        final w11 = fx * fy;

        var r = subjectRgba[i00] * w00 +
            subjectRgba[i10] * w10 +
            subjectRgba[i01] * w01 +
            subjectRgba[i11] * w11;
        var g = subjectRgba[i00 + 1] * w00 +
            subjectRgba[i10 + 1] * w10 +
            subjectRgba[i01 + 1] * w01 +
            subjectRgba[i11 + 1] * w11;
        var b = subjectRgba[i00 + 2] * w00 +
            subjectRgba[i10 + 2] * w10 +
            subjectRgba[i01 + 2] * w01 +
            subjectRgba[i11 + 2] * w11;
        final a = subjectRgba[i00 + 3] * w00 +
            subjectRgba[i10 + 3] * w10 +
            subjectRgba[i01 + 3] * w01 +
            subjectRgba[i11 + 3] * w11;

        if (a <= 1) continue;

        if (applyTone) {
          r = ((r - 128) * contrastFactor + 128 + brightnessOffset).clamp(0, 255);
          g = ((g - 128) * contrastFactor + 128 + brightnessOffset).clamp(0, 255);
          b = ((b - 128) * contrastFactor + 128 + brightnessOffset).clamp(0, 255);
        }

        final alpha = (a / 255.0).clamp(0.0, 1.0);
        final invA = 1.0 - alpha;
        final outR = (r * alpha + bgR * invA).round().clamp(0, 255);
        final outG = (g * alpha + bgG * invA).round().clamp(0, 255);
        final outB = (b * alpha + bgB * invA).round().clamp(0, 255);

        tile.setPixelRgba(dx, dy, outR, outG, outB, 255);
      }
    }

    return tile;
  }

  static void _drawCutGuides(
    img.Image sheet,
    List<PlacedTile> tiles,
    double pxPerMm,
    CutGuideStyle style,
  ) {
    if (style == CutGuideStyle.none) return;

    if (style == CutGuideStyle.hairline) {
      final color = img.ColorRgba8(100, 116, 139, 130);
      final thickness = math.max(1, (pxPerMm * 0.14).round());
      for (final t in tiles) {
        final x1 = (t.xMm * pxPerMm).round();
        final y1 = (t.yMm * pxPerMm).round();
        final x2 = ((t.xMm + t.wMm) * pxPerMm).round();
        final y2 = ((t.yMm + t.hMm) * pxPerMm).round();
        img.drawRect(
          sheet,
          x1: x1,
          y1: y1,
          x2: x2,
          y2: y2,
          color: color,
          thickness: thickness,
        );
      }
    } else if (style == CutGuideStyle.corners) {
      final color = img.ColorRgba8(23, 24, 21, 165);
      final thickness = math.max(1, (pxPerMm * 0.22).round());
      final arm = math.max(4, (2.4 * pxPerMm).round());
      for (final t in tiles) {
        final x1 = (t.xMm * pxPerMm).round();
        final y1 = (t.yMm * pxPerMm).round();
        final x2 = ((t.xMm + t.wMm) * pxPerMm).round();
        final y2 = ((t.yMm + t.hMm) * pxPerMm).round();

        // Top-left
        img.drawLine(sheet, x1: x1, y1: y1, x2: x1 + arm, y2: y1, color: color, thickness: thickness);
        img.drawLine(sheet, x1: x1, y1: y1, x2: x1, y2: y1 + arm, color: color, thickness: thickness);
        // Top-right
        img.drawLine(sheet, x1: x2 - arm, y1: y1, x2: x2, y2: y1, color: color, thickness: thickness);
        img.drawLine(sheet, x1: x2, y1: y1, x2: x2, y2: y1 + arm, color: color, thickness: thickness);
        // Bottom-left
        img.drawLine(sheet, x1: x1, y1: y2 - arm, x2: x1, y2: y2, color: color, thickness: thickness);
        img.drawLine(sheet, x1: x1, y1: y2, x2: x1 + arm, y2: y2, color: color, thickness: thickness);
        // Bottom-right
        img.drawLine(sheet, x1: x2 - arm, y1: y2, x2: x2, y2: y2, color: color, thickness: thickness);
        img.drawLine(sheet, x1: x2, y1: y2 - arm, x2: x2, y2: y2, color: color, thickness: thickness);
      }
    }
  }
}

