import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:path/path.dart' as p;
import 'package:printdesk/features/photo_studio/data/passport_layout_planner.dart';
import 'package:printdesk/features/photo_studio/data/portrait_image_processor.dart';
import 'package:printdesk/features/photo_studio/domain/passport_presets.dart';
import 'package:printdesk/features/photo_studio/domain/passport_sheet_plan.dart';

void main() {
  group('PortraitImageProcessor', () {
    const processor = PortraitImageProcessor();

    test('detects head and shoulders from alpha cutout accurately', () {
      const w = 120;
      const h = 160;
      final canvas = img.Image(width: w, height: h, numChannels: 4);
      img.fill(canvas, color: img.ColorRgba8(0, 0, 0, 0));

      // Draw synthetic head (top y=20..70, narrow width 34px) and shoulders (y=75..155, wide 86px).
      img.fillRect(
        canvas,
        x1: 43,
        y1: 20,
        x2: 77,
        y2: 72,
        color: img.ColorRgba8(210, 170, 140, 255),
      );
      img.fillRect(
        canvas,
        x1: 17,
        y1: 73,
        x2: 103,
        y2: 155,
        color: img.ColorRgba8(40, 60, 110, 255),
      );

      final rgba = canvas.getBytes(order: img.ChannelOrder.rgba);
      final frame = PortraitImageProcessor.analyzePortraitFromAlpha(rgba, w, h);

      expect(frame.detected, isTrue);
      expect(frame.source, CropDetectionSource.alphaMask);
      expect(frame.centerXNorm, closeTo(0.5, 0.08));
      expect(frame.heightNorm, inInclusiveRange(0.4, 1.1));
    });

    test('defringeRgba shifts semi-transparent fringe toward opaque subject color', () {
      const w = 5;
      const h = 5;
      final canvas = img.Image(width: w, height: h, numChannels: 4);
      img.fill(canvas, color: img.ColorRgba8(0, 0, 0, 0));
      // Opaque blue foreground at center (2,2)
      canvas.setPixelRgba(2, 2, 20, 40, 220, 255);
      // Semi-transparent halo pixel at (2,1) with green background bleed
      canvas.setPixelRgba(2, 1, 0, 255, 0, 80);

      final before = canvas.getBytes(order: img.ChannelOrder.rgba);
      final after = PortraitImageProcessor.defringeRgba(before, w, h);

      final haloIdx = (1 * w + 2) * 4;
      // Green channel should decrease and blue channel should increase toward foreground.
      expect(after[haloIdx + 1], lessThan(before[haloIdx + 1]));
      expect(after[haloIdx + 2], greaterThan(before[haloIdx + 2]));
      expect(after[haloIdx + 3], 80);
    });

    test('loads portrait and produces 300 DPI JPG/PNG/PDF sheets', () async {
      final tempDir = await Directory.systemTemp.createTemp('printdesk_ps_');
      addTearDown(() => tempDir.delete(recursive: true));

      final sample = img.Image(width: 120, height: 160, numChannels: 4);
      img.fill(sample, color: img.ColorRgba8(240, 240, 245, 255));
      img.fillRect(
        sample,
        x1: 35,
        y1: 20,
        x2: 85,
        y2: 140,
        color: img.ColorRgba8(180, 120, 90, 255),
      );
      final jpgPath = p.join(tempDir.path, 'portrait.jpg');
      await File(jpgPath).writeAsBytes(img.encodeJpg(sample));

      final loaded = await processor.loadPortraitFile(jpgPath);
      expect(loaded.originalWidth, 120);
      expect(loaded.originalHeight, 160);

      final plan = PassportLayoutPlanner.computeOptimalSheetPlan(
        pageWmm: 101.6,
        pageHmm: 152.4,
        photoWmm: 35,
        photoHmm: 45,
        requestedCount: 4,
        marginMm: 2.5,
        gapMm: 1.5,
        alignment: SheetAlignment.compact,
      );

      final sheets = await processor.render300DpiSheets(
        subjectRgba: loaded.originalRgba,
        subjectWidth: loaded.originalWidth,
        subjectHeight: loaded.originalHeight,
        plan: plan,
        photoWmm: 35,
        photoHmm: 45,
        adjustments: PortraitAdjustments(
          crop: loaded.initialCrop,
          backgroundColor: Colors.white,
        ),
        cutGuides: CutGuideStyle.hairline,
        format: PhotoExportFormat.pdf,
      );

      expect(sheets.length, 1);
      expect(
        sheets.first.widthPx,
        PassportLayoutPlanner.mmToPx(plan.sheetWmm, dpi: 300),
      );
      expect(
        sheets.first.heightPx,
        PassportLayoutPlanner.mmToPx(plan.sheetHmm, dpi: 300),
      );

      final pdfBytes = await processor.build300DpiPdf(sheets);
      expect(String.fromCharCodes(pdfBytes.take(5)), '%PDF-');
    });
  });
}
