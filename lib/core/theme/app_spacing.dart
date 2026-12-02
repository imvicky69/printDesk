import 'package:flutter/material.dart';

/// Consistent spacing, radius, and layout tokens for PrintDesk.
abstract final class AppSpacing {
  // Base 4px spacing scale
  static const double xxs = 4;
  static const double xs = 8;
  static const double sm = 12;
  static const double md = 16;
  static const double lg = 24;
  static const double xl = 28;
  static const double xxl = 36;

  // Desktop chrome dimensions
  static const double sidebarExpandedWidth = 228;
  static const double sidebarCollapsedWidth = 68;
  static const double topBarHeight = 54;
  static const double statusBarHeight = 0;
  static const double inspectorPanelWidth = 320;

  // Comfortable desktop control heights
  static const double controlHeight = 38;
  static const double compactButtonHeight = 36;
  static const double navItemHeight = 38;

  // Clean modern corner radii
  static const double radiusXs = 6;
  static const double radiusSm = 8;
  static const double radiusMd = 10;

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
  static const double mediumDesktopMaxWidth = 1220;
}
