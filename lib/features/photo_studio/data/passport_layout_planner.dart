import 'dart:math' as math;

import '../domain/passport_presets.dart';
import '../domain/passport_sheet_plan.dart';

class _CandidateLayout {
  const _CandidateLayout({
    required this.sheetWmm,
    required this.sheetHmm,
    required this.orientation,
    required this.tiles,
    required this.usedWmm,
    required this.usedHmm,
    required this.reusableRectMm,
    required this.hasRotated,
    required this.score,
  });

  final double sheetWmm;
  final double sheetHmm;
  final SheetPlanOrientation orientation;
  final List<PlacedTile> tiles;
  final double usedWmm;
  final double usedHmm;
  final ReusableOffcutRect? reusableRectMm;
  final bool hasRotated;
  final double score;
}

class _RowSpec {
  const _RowSpec({
    required this.cols,
    required this.w,
    required this.h,
    required this.rotated,
  });

  final int cols;
  final double w;
  final double h;
  final bool rotated;
}

/// Pure-Dart port of xweet-bg-web's optimal passport sheet shelf packer.
abstract final class PassportLayoutPlanner {
  static int mmToPx(double mm, {int dpi = 300}) {
    return math.max(1, ((mm / 25.4) * dpi).round());
  }

  static double _roundTo(double value, int decimals) {
    final factor = math.pow(10, decimals);
    return (value * factor).round() / factor;
  }

  static int getMaxCapacity({
    required double pageWmm,
    required double pageHmm,
    required double photoWmm,
    required double photoHmm,
    required double marginMm,
    required double gapMm,
  }) {
    const eps = 1e-6;
    int calc(double w, double h) {
      final uw = w - 2 * marginMm;
      final uh = h - 2 * marginMm;
      if (uw <= 0 || uh <= 0) return 0;

      final colsU = photoWmm <= uw + eps
          ? ((uw + gapMm + eps) / (photoWmm + gapMm)).floor()
          : 0;
      final colsR = photoHmm <= uw + eps
          ? ((uw + gapMm + eps) / (photoHmm + gapMm)).floor()
          : 0;
      final maxRowsU = colsU > 0 && photoHmm <= uh + eps
          ? ((uh + gapMm + eps) / (photoHmm + gapMm)).floor()
          : 0;
      final maxRowsR = colsR > 0 && photoWmm <= uh + eps
          ? ((uh + gapMm + eps) / (photoWmm + gapMm)).floor()
          : 0;

      var best = 0;
      for (var ru = 0; ru <= maxRowsU; ru++) {
        for (var rr = 0; rr <= maxRowsR; rr++) {
          if (ru == 0 && rr == 0) continue;
          final totalH = ru * photoHmm + rr * photoWmm + (ru + rr - 1) * gapMm;
          if (totalH <= uh + eps) {
            best = math.max(best, ru * colsU + rr * colsR);
          }
        }
      }
      return best;
    }

    return math.max(calc(pageWmm, pageHmm), calc(pageHmm, pageWmm));
  }

  static List<_CandidateLayout> _buildShelfCandidates({
    required double sheetWmm,
    required double sheetHmm,
    required SheetPlanOrientation orientation,
    required double photoWmm,
    required double photoHmm,
    required double marginMm,
    required double gapMm,
    required int targetCount,
    required SheetAlignment alignment,
    required double preferPortraitBonus,
  }) {
    final usableW = sheetWmm - 2 * marginMm;
    final usableH = sheetHmm - 2 * marginMm;
    if (usableW <= 0 || usableH <= 0) return const [];

    const eps = 1e-6;
    final colsU = photoWmm <= usableW + eps
        ? ((usableW + gapMm + eps) / (photoWmm + gapMm)).floor()
        : 0;
    final colsR = photoHmm <= usableW + eps
        ? ((usableW + gapMm + eps) / (photoHmm + gapMm)).floor()
        : 0;

    final maxRowsU = colsU > 0 && photoHmm <= usableH + eps
        ? ((usableH + gapMm + eps) / (photoHmm + gapMm)).floor()
        : 0;
    final maxRowsR = colsR > 0 && photoWmm <= usableH + eps
        ? ((usableH + gapMm + eps) / (photoWmm + gapMm)).floor()
        : 0;

    final candidates = <_CandidateLayout>[];

    for (var ru = 0; ru <= maxRowsU; ru++) {
      for (var rr = 0; rr <= maxRowsR; rr++) {
        if (ru == 0 && rr == 0) continue;
        final totalRows = ru + rr;
        final totalH = ru * photoHmm + rr * photoWmm + (totalRows - 1) * gapMm;
        if (totalH > usableH + eps) continue;

        final cap = ru * colsU + rr * colsR;
        if (cap < targetCount) continue;

        final orders = (ru > 0 && rr > 0)
            ? const ['U-first', 'R-first']
            : const ['U-first'];

        for (final order in orders) {
          final rowSpecs = <_RowSpec>[];
          if (order == 'U-first') {
            for (var i = 0; i < ru; i++) {
              rowSpecs.add(
                _RowSpec(cols: colsU, w: photoWmm, h: photoHmm, rotated: false),
              );
            }
            for (var i = 0; i < rr; i++) {
              rowSpecs.add(
                _RowSpec(cols: colsR, w: photoHmm, h: photoWmm, rotated: true),
              );
            }
          } else {
            for (var i = 0; i < rr; i++) {
              rowSpecs.add(
                _RowSpec(cols: colsR, w: photoHmm, h: photoWmm, rotated: true),
              );
            }
            for (var i = 0; i < ru; i++) {
              rowSpecs.add(
                _RowSpec(cols: colsU, w: photoWmm, h: photoHmm, rotated: false),
              );
            }
          }

          final tiles = <PlacedTile>[];
          var curY = 0.0;
          var maxUsedW = 0.0;
          var actualUsedH = 0.0;
          var placedRotated = false;

          for (final row in rowSpecs) {
            if (tiles.length >= targetCount) break;
            final remaining = targetCount - tiles.length;
            final countInRow = math.min(row.cols, remaining);
            for (var c = 0; c < countInRow; c++) {
              final xRel = c * (row.w + gapMm);
              tiles.add(
                PlacedTile(
                  xMm: xRel,
                  yMm: curY,
                  wMm: row.w,
                  hMm: row.h,
                  rotated: row.rotated,
                ),
              );
              if (row.rotated) placedRotated = true;
              maxUsedW = math.max(maxUsedW, xRel + row.w);
            }
            actualUsedH = curY + row.h;
            curY += row.h + gapMm;
          }

          if (tiles.length < targetCount) continue;

          final offsetX = alignment == SheetAlignment.center
              ? math.max(marginMm, (sheetWmm - maxUsedW) / 2)
              : marginMm;
          final offsetY = alignment == SheetAlignment.center
              ? math.max(marginMm, (sheetHmm - actualUsedH) / 2)
              : marginMm;

          final shiftedTiles = tiles
              .map(
                (t) => PlacedTile(
                  xMm: _roundTo(t.xMm + offsetX, 3),
                  yMm: _roundTo(t.yMm + offsetY, 3),
                  wMm: t.wMm,
                  hMm: t.hMm,
                  rotated: t.rotated,
                ),
              )
              .toList(growable: false);

          final remRightW = math.max(0.0, usableW - maxUsedW - gapMm);
          final remBottomH = math.max(0.0, usableH - actualUsedH - gapMm);
          final rightArea = remRightW * usableH;
          final bottomArea = usableW * remBottomH;
          final maxCleanArea = math.max(rightArea, bottomArea);
          final sheetArea = sheetWmm * sheetHmm;

          ReusableOffcutRect? reusableRectMm;
          if (alignment == SheetAlignment.compact &&
              sheetArea > 0 &&
              maxCleanArea / sheetArea >= 0.12) {
            if (bottomArea >= rightArea && remBottomH >= 12) {
              reusableRectMm = ReusableOffcutRect(
                xMm: marginMm,
                yMm: _roundTo(marginMm + actualUsedH + gapMm, 2),
                wMm: _roundTo(usableW, 2),
                hMm: _roundTo(remBottomH, 2),
                areaPct: ((bottomArea / sheetArea) * 100).round(),
              );
            } else if (remRightW >= 12) {
              reusableRectMm = ReusableOffcutRect(
                xMm: _roundTo(marginMm + maxUsedW + gapMm, 2),
                yMm: marginMm,
                wMm: _roundTo(remRightW, 2),
                hMm: _roundTo(usableH, 2),
                areaPct: ((rightArea / sheetArea) * 100).round(),
              );
            }
          }

          final uprightBonus = placedRotated ? 0.0 : sheetArea * 0.045;
          final portraitBonus = orientation == SheetPlanOrientation.portrait
              ? sheetArea * preferPortraitBonus
              : 0.0;
          final compactBoxPenalty = maxUsedW * actualUsedH * 0.08;
          final score =
              maxCleanArea + uprightBonus + portraitBonus - compactBoxPenalty;

          candidates.add(
            _CandidateLayout(
              sheetWmm: sheetWmm,
              sheetHmm: sheetHmm,
              orientation: orientation,
              tiles: shiftedTiles,
              usedWmm: _roundTo(maxUsedW, 2),
              usedHmm: _roundTo(actualUsedH, 2),
              reusableRectMm: reusableRectMm,
              hasRotated: placedRotated,
              score: score,
            ),
          );
        }
      }
    }

    return candidates;
  }

  static SheetPlan computeOptimalSheetPlan({
    required double pageWmm,
    required double pageHmm,
    required double photoWmm,
    required double photoHmm,
    required int requestedCount,
    required double marginMm,
    required double gapMm,
    required SheetAlignment alignment,
    bool isSinglePhoto = false,
  }) {
    if (isSinglePhoto) {
      return SheetPlan(
        sheetWmm: photoWmm,
        sheetHmm: photoHmm,
        orientation: SheetPlanOrientation.single,
        maxPerSheet: 1,
        borderlessMaxPerSheet: 1,
        pages: [
          SheetPage(
            pageIndex: 0,
            tiles: [
              PlacedTile(
                xMm: 0,
                yMm: 0,
                wMm: photoWmm,
                hMm: photoHmm,
                rotated: false,
              ),
            ],
            usedWmm: photoWmm,
            usedHmm: photoHmm,
          ),
        ],
        totalPhotos: 1,
        usedAreaPct: 100,
        reusablePct: 0,
        hasRotatedTiles: false,
        summaryLabel:
            'Single ${_roundTo(photoWmm, 1)} × ${_roundTo(photoHmm, 1)} mm • 300 DPI',
      );
    }

    final maxPerSheet = getMaxCapacity(
      pageWmm: pageWmm,
      pageHmm: pageHmm,
      photoWmm: photoWmm,
      photoHmm: photoHmm,
      marginMm: marginMm,
      gapMm: gapMm,
    );
    final borderlessMaxPerSheet = getMaxCapacity(
      pageWmm: pageWmm,
      pageHmm: pageHmm,
      photoWmm: photoWmm,
      photoHmm: photoHmm,
      marginMm: 0,
      gapMm: 0,
    );

    if (maxPerSheet <= 0) {
      return SheetPlan(
        sheetWmm: pageWmm,
        sheetHmm: pageHmm,
        orientation: SheetPlanOrientation.portrait,
        maxPerSheet: 0,
        borderlessMaxPerSheet: borderlessMaxPerSheet,
        pages: const [
          SheetPage(pageIndex: 0, tiles: [], usedWmm: 0, usedHmm: 0),
        ],
        totalPhotos: 0,
        usedAreaPct: 0,
        reusablePct: 100,
        hasRotatedTiles: false,
        summaryLabel: 'Photo exceeds selected sheet dimensions',
      );
    }

    final count = math.max(1, requestedCount);
    final isLargeOfficeSheet = math.min(pageWmm, pageHmm) >= 145;
    final preferPortraitBonus = isLargeOfficeSheet ? 0.025 : 0.005;

    final firstPageTarget = math.min(count, maxPerSheet);
    final firstCandidates = <_CandidateLayout>[
      ..._buildShelfCandidates(
        sheetWmm: pageWmm,
        sheetHmm: pageHmm,
        orientation: SheetPlanOrientation.portrait,
        photoWmm: photoWmm,
        photoHmm: photoHmm,
        marginMm: marginMm,
        gapMm: gapMm,
        targetCount: firstPageTarget,
        alignment: alignment,
        preferPortraitBonus: preferPortraitBonus,
      ),
      if ((pageWmm - pageHmm).abs() > 0.5)
        ..._buildShelfCandidates(
          sheetWmm: pageHmm,
          sheetHmm: pageWmm,
          orientation: SheetPlanOrientation.landscape,
          photoWmm: photoWmm,
          photoHmm: photoHmm,
          marginMm: marginMm,
          gapMm: gapMm,
          targetCount: firstPageTarget,
          alignment: alignment,
          preferPortraitBonus: preferPortraitBonus,
        ),
    ];

    firstCandidates.sort((a, b) => b.score.compareTo(a.score));
    final bestFirst = firstCandidates.first;

    final chosenW = bestFirst.sheetWmm;
    final chosenH = bestFirst.sheetHmm;
    final chosenOrientation = bestFirst.orientation;

    final pages = <SheetPage>[];
    var remaining = count;
    var pageIdx = 0;

    while (remaining > 0) {
      final batch = math.min(remaining, maxPerSheet);
      _CandidateLayout? pageBest;

      if (pageIdx == 0 && batch == firstPageTarget) {
        pageBest = bestFirst;
      } else {
        final sameOri = _buildShelfCandidates(
          sheetWmm: chosenW,
          sheetHmm: chosenH,
          orientation: chosenOrientation,
          photoWmm: photoWmm,
          photoHmm: photoHmm,
          marginMm: marginMm,
          gapMm: gapMm,
          targetCount: batch,
          alignment: alignment,
          preferPortraitBonus: 0,
        )..sort((a, b) => b.score.compareTo(a.score));

        pageBest = sameOri.isNotEmpty ? sameOri.first : null;
        if (pageBest == null) {
          final altOri = _buildShelfCandidates(
            sheetWmm: chosenH,
            sheetHmm: chosenW,
            orientation: chosenOrientation == SheetPlanOrientation.portrait
                ? SheetPlanOrientation.landscape
                : SheetPlanOrientation.portrait,
            photoWmm: photoWmm,
            photoHmm: photoHmm,
            marginMm: marginMm,
            gapMm: gapMm,
            targetCount: batch,
            alignment: alignment,
            preferPortraitBonus: 0,
          )..sort((a, b) => b.score.compareTo(a.score));
          pageBest = altOri.isNotEmpty ? altOri.first : null;
        }
      }

      if (pageBest == null) break;

      pages.add(
        SheetPage(
          pageIndex: pageIdx,
          tiles: pageBest.tiles,
          usedWmm: pageBest.usedWmm,
          usedHmm: pageBest.usedHmm,
          reusableRectMm: pageBest.reusableRectMm,
        ),
      );

      remaining -= batch;
      pageIdx++;
    }

    final totalPlaced = pages.fold<int>(0, (acc, p) => acc + p.tiles.length);
    final singleSheetArea = chosenW * chosenH;
    final totalPhotoArea = totalPlaced * photoWmm * photoHmm;
    final totalSheetArea = pages.length * singleSheetArea;
    final usedAreaPct = totalSheetArea > 0
        ? math.min(100, ((totalPhotoArea / totalSheetArea) * 100).round())
        : 0;
    final lastPageReusable =
        pages.isNotEmpty ? (pages.last.reusableRectMm?.areaPct ?? 0) : 0;
    final hasRotatedTiles =
        pages.any((p) => p.tiles.any((t) => t.rotated));

    final oriLabel = (chosenW - chosenH).abs() < 0.5
        ? 'Square'
        : chosenW > chosenH
        ? 'Landscape'
        : 'Portrait';

    final summaryLabel = pages.length == 1
        ? '$oriLabel • $totalPlaced ${totalPlaced == 1 ? 'photo' : 'photos'} • ${lastPageReusable >= 15 ? '$lastPageReusable% offcut saved' : '$usedAreaPct% sheet fill'}'
        : '$oriLabel • $totalPlaced photos across ${pages.length} sheets';

    return SheetPlan(
      sheetWmm: chosenW,
      sheetHmm: chosenH,
      orientation: chosenOrientation,
      maxPerSheet: maxPerSheet,
      borderlessMaxPerSheet: borderlessMaxPerSheet,
      pages: pages,
      totalPhotos: totalPlaced,
      usedAreaPct: usedAreaPct,
      reusablePct: lastPageReusable,
      hasRotatedTiles: hasRotatedTiles,
      summaryLabel: summaryLabel,
    );
  }
}

