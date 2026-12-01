import 'package:flutter/material.dart';

/// Consistent spacing, radius, and layout tokens for PrintDesk.
abstract final class AppSpacing {
  // Base 4px spacing scale
  static const double xxs = 4;
  static const double xs = 8;
  static const double sm = 12;
  static const double md = 16;
  static const double lg = 20;
  static const double xl = 24;
  static const double xxl = 32;

  // Desktop chrome dimensions
  static const double sidebarExpandedWidth = 224;
  static const double sidebarCollapsedWidth = 64;
  static const double topBarHeight = 52;
  static const double statusBarHeight = 28;
  static const double inspectorPanelWidth = 310;

  // Compact control heights
  static const double controlHeight = 34;
  static const double compactButtonHeight = 32;
  static const double navItemHeight = 36;

  // Subtle corner radii (avoiding overly rounded cards)
  static const double radiusXs = 4;
  static const double radiusSm = 6;
  static const double radiusMd = 8;

  static const BorderRadius borderRadiusXs = BorderRadius.all(
    Radius.circular(radiusXs),
  );
  static const BorderRadius borderRadiusSm = BorderRadius.all(
    Radius.circular(radiusSm),
  );
  static const BorderRadius borderRadiusMd = BorderRadius.all(
    Radius.circular(radiusMd),
  );

  // Responsive breakpoints for desktop windows
  static const double compactDesktopMaxWidth = 960;
  static const double mediumDesktopMaxWidth = 1160;
}
