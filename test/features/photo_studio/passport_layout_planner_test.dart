import 'package:flutter_test/flutter_test.dart';
import 'package:printdesk/features/photo_studio/data/passport_layout_planner.dart';
import 'package:printdesk/features/photo_studio/domain/passport_presets.dart';

void main() {
  group('PassportLayoutPlanner', () {
    test('packs 8 standard 35x45mm photos onto a 4x6 in sheet cleanly', () {
      final plan = PassportLayoutPlanner.computeOptimalSheetPlan(
        pageWmm: 101.6,
        pageHmm: 152.4,
        photoWmm: 35,
        photoHmm: 45,
        requestedCount: 8,
        marginMm: 2.5,
        gapMm: 1.5,
        alignment: SheetAlignment.compact,
      );

      expect(plan.maxPerSheet, 8);
      expect(plan.pages.length, 1);
      expect(plan.totalPhotos, 8);
      expect(plan.pages.first.tiles.length, 8);
    });

    test('computes multi-page A4 sheet plans and reusable offcut rects', () {
      final plan = PassportLayoutPlanner.computeOptimalSheetPlan(
        pageWmm: 210,
        pageHmm: 297,
        photoWmm: 35,
        photoHmm: 45,
        requestedCount: 40,
        marginMm: 5,
        gapMm: 1.5,
        alignment: SheetAlignment.compact,
      );

      expect(plan.maxPerSheet, greaterThanOrEqualTo(25));
      expect(plan.pages.length, 2);
      expect(plan.totalPhotos, 40);
      expect(plan.pages.last.reusableRectMm, isNotNull);
      expect(plan.reusablePct, greaterThan(15));
    });

    test('calculates exact 300 DPI pixel dimensions', () {
      expect(PassportLayoutPlanner.mmToPx(101.6, dpi: 300), 1200);
      expect(PassportLayoutPlanner.mmToPx(152.4, dpi: 300), 1800);
      expect(PassportLayoutPlanner.mmToPx(210, dpi: 300), 2480);
    });
  });
}
