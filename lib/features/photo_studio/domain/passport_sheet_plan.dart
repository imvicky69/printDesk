import 'dart:ui';

/// Position and physical dimensions (in mm) of a single photo copy on a sheet.
class PlacedTile {
  const PlacedTile({
    required this.xMm,
    required this.yMm,
    required this.wMm,
    required this.hMm,
    required this.rotated,
  });

  final double xMm;
  final double yMm;
  final double wMm;
  final double hMm;
  final bool rotated;
}

class ReusableOffcutRect {
  const ReusableOffcutRect({
    required this.xMm,
    required this.yMm,
    required this.wMm,
    required this.hMm,
    required this.areaPct,
  });

  final double xMm;
  final double yMm;
  final double wMm;
  final double hMm;
  final int areaPct;
}

class SheetPage {
  const SheetPage({
    required this.pageIndex,
    required this.tiles,
    required this.usedWmm,
    required this.usedHmm,
    this.reusableRectMm,
  });

  final int pageIndex;
  final List<PlacedTile> tiles;
  final double usedWmm;
  final double usedHmm;
  final ReusableOffcutRect? reusableRectMm;
}

enum SheetPlanOrientation { portrait, landscape, single }

class SheetPlan {
  const SheetPlan({
    required this.sheetWmm,
    required this.sheetHmm,
    required this.orientation,
    required this.maxPerSheet,
    required this.borderlessMaxPerSheet,
    required this.pages,
    required this.totalPhotos,
    required this.usedAreaPct,
    required this.reusablePct,
    required this.hasRotatedTiles,
    required this.summaryLabel,
  });

  final double sheetWmm;
  final double sheetHmm;
  final SheetPlanOrientation orientation;
  final int maxPerSheet;
  final int borderlessMaxPerSheet;
  final List<SheetPage> pages;
  final int totalPhotos;
  final int usedAreaPct;
  final int reusablePct;
  final bool hasRotatedTiles;
  final String summaryLabel;
}

enum CropDetectionSource {
  none('Manual / Default'),
  heuristic('Auto-framed (Portrait)'),
  alphaMask('Auto-framed (AI Cutout)');

  const CropDetectionSource(this.label);

  final String label;
}

/// Normalized portrait crop frame relative to the original portrait image.
class PortraitCropFrame {
  const PortraitCropFrame({
    required this.centerXNorm,
    required this.centerYNorm,
    required this.heightNorm,
    required this.detected,
    this.source = CropDetectionSource.none,
  });

  final double centerXNorm;
  final double centerYNorm;
  final double heightNorm;
  final bool detected;
  final CropDetectionSource source;

  static const PortraitCropFrame fallback = PortraitCropFrame(
    centerXNorm: 0.5,
    centerYNorm: 0.45,
    heightNorm: 0.85,
    detected: false,
    source: CropDetectionSource.none,
  );
}

/// Color, framing, and tonal adjustments for a passport portrait.
class PortraitAdjustments {
  const PortraitAdjustments({
    required this.crop,
    this.zoom = 1.0,
    this.panXNorm = 0.0,
    this.panYNorm = 0.0,
    this.brightness = 0,
    this.contrast = 0,
    this.backgroundColor = const Color(0xFFFFFFFF),
    this.cleanEdges = true,
  });

  final PortraitCropFrame crop;
  final double zoom;
  final double panXNorm;
  final double panYNorm;

  /// Brightness offset in [-40, +40] (0 = neutral).
  final int brightness;

  /// Contrast offset in [-40, +40] (0 = neutral).
  final int contrast;

  final Color backgroundColor;
  final bool cleanEdges;

  PortraitAdjustments copyWith({
    PortraitCropFrame? crop,
    double? zoom,
    double? panXNorm,
    double? panYNorm,
    int? brightness,
    int? contrast,
    Color? backgroundColor,
    bool? cleanEdges,
  }) {
    return PortraitAdjustments(
      crop: crop ?? this.crop,
      zoom: zoom ?? this.zoom,
      panXNorm: panXNorm ?? this.panXNorm,
      panYNorm: panYNorm ?? this.panYNorm,
      brightness: brightness ?? this.brightness,
      contrast: contrast ?? this.contrast,
      backgroundColor: backgroundColor ?? this.backgroundColor,
      cleanEdges: cleanEdges ?? this.cleanEdges,
    );
  }
}

