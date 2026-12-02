import 'package:flutter/material.dart';

/// Standard international passport & ID photo dimension presets (in mm).
class PassportSizePreset {
  const PassportSizePreset({
    required this.id,
    required this.name,
    required this.widthMm,
    required this.heightMm,
    required this.region,
  });

  final String id;
  final String name;
  final double widthMm;
  final double heightMm;
  final String region;

  static const List<PassportSizePreset> defaults = [
    PassportSizePreset(
      id: '35x45',
      name: '35 × 45 mm',
      widthMm: 35,
      heightMm: 45,
      region: 'IN · UK · EU · ICAO',
    ),
    PassportSizePreset(
      id: '2x2',
      name: '2 × 2 in',
      widthMm: 50.8,
      heightMm: 50.8,
      region: 'US · OCI · Visa',
    ),
    PassportSizePreset(
      id: '35x35',
      name: '35 × 35 mm',
      widthMm: 35,
      heightMm: 35,
      region: 'Square ID · PAN',
    ),
    PassportSizePreset(
      id: '33x48',
      name: '33 × 48 mm',
      widthMm: 33,
      heightMm: 48,
      region: 'China · Visa',
    ),
    PassportSizePreset(
      id: '50x70',
      name: '50 × 70 mm',
      widthMm: 50,
      heightMm: 70,
      region: 'Canada',
    ),
    PassportSizePreset(
      id: '25x35',
      name: '25 × 35 mm',
      widthMm: 25,
      heightMm: 35,
      region: 'Mini · Stamp',
    ),
  ];
}

/// Target paper sheet presets for arranging multiple passport photo copies.
class SheetSizePreset {
  const SheetSizePreset({
    required this.id,
    required this.name,
    required this.widthMm,
    required this.heightMm,
    required this.defaultMarginMm,
    required this.tag,
    this.windowsPaperId,
    this.isSingle = false,
  });

  final String id;
  final String name;
  final double widthMm;
  final double heightMm;
  final double defaultMarginMm;
  final String tag;
  final int? windowsPaperId;
  final bool isSingle;

  static const List<SheetSizePreset> defaults = [
    SheetSizePreset(
      id: '4x6',
      name: '4 × 6 in',
      widthMm: 101.6,
      heightMm: 152.4,
      defaultMarginMm: 2.5,
      tag: 'Photo Paper',
    ),
    SheetSizePreset(
      id: '5x7',
      name: '5 × 7 in',
      widthMm: 127,
      heightMm: 177.8,
      defaultMarginMm: 3.0,
      tag: 'Photo Card',
    ),
    SheetSizePreset(
      id: 'a4',
      name: 'A4',
      widthMm: 210,
      heightMm: 297,
      defaultMarginMm: 5.0,
      tag: '210 × 297 mm',
      windowsPaperId: 9,
    ),
    SheetSizePreset(
      id: 'letter',
      name: 'Letter',
      widthMm: 215.9,
      heightMm: 279.4,
      defaultMarginMm: 5.0,
      tag: '8.5 × 11 in',
      windowsPaperId: 1,
    ),
    SheetSizePreset(
      id: 'a5',
      name: 'A5',
      widthMm: 148,
      heightMm: 210,
      defaultMarginMm: 4.0,
      tag: 'Half A4',
      windowsPaperId: 11,
    ),
    SheetSizePreset(
      id: 'single',
      name: 'Single Photo',
      widthMm: 35,
      heightMm: 45,
      defaultMarginMm: 0,
      tag: 'Digital 300 DPI',
      isSingle: true,
    ),
  ];
}

/// Standard backdrop color presets for passport/ID photos.
class PassportBackgroundPreset {
  const PassportBackgroundPreset({
    required this.id,
    required this.name,
    required this.color,
  });

  final String id;
  final String name;
  final Color color;

  static const List<PassportBackgroundPreset> defaults = [
    PassportBackgroundPreset(
      id: 'pure-white',
      name: 'Pure White',
      color: Color(0xFFFFFFFF),
    ),
    PassportBackgroundPreset(
      id: 'studio-white',
      name: 'Studio White',
      color: Color(0xFFF4F6F9),
    ),
    PassportBackgroundPreset(
      id: 'light-grey',
      name: 'Light Grey',
      color: Color(0xFFEAECEF),
    ),
    PassportBackgroundPreset(
      id: 'passport-blue',
      name: 'Passport Blue',
      color: Color(0xFFE4EFFA),
    ),
    PassportBackgroundPreset(
      id: 'sky-blue',
      name: 'Sky Blue',
      color: Color(0xFFCDE2F7),
    ),
  ];
}

enum CutGuideStyle {
  hairline('Hairline'),
  corners('Corner Marks'),
  none('None');

  const CutGuideStyle(this.label);

  final String label;
}

enum SheetAlignment {
  compact('Compact (Save Offcut)'),
  center('Centered');

  const SheetAlignment(this.label);

  final String label;
}

enum PhotoExportFormat {
  pdf('PDF'),
  jpg('JPG'),
  png('PNG');

  const PhotoExportFormat(this.label);

  final String label;
}

