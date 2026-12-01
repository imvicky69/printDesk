import 'package:flutter/widgets.dart';

import '../theme/app_spacing.dart';

/// Desktop viewport size tiers for adapting layouts to older or smaller monitors.
enum DesktopViewportSize {
  /// Narrower desktop windows (e.g., 800-960px or tiled half-screen).
  compact,

  /// Standard laptop / older monitor widths (e.g., 1024-1160px).
  medium,

  /// Full desktop widths (1160px+, e.g., 1280x720, 1366x768, 1920x1080).
  expanded,
}

abstract final class ResponsiveLayout {
  static DesktopViewportSize tierForWidth(double width) {
    if (width < AppSpacing.compactDesktopMaxWidth) {
      return DesktopViewportSize.compact;
    }
    if (width < AppSpacing.mediumDesktopMaxWidth) {
      return DesktopViewportSize.medium;
    }
    return DesktopViewportSize.expanded;
  }

  static bool shouldAutoCollapseSidebar(double width) =>
      width < AppSpacing.compactDesktopMaxWidth;

  static EdgeInsets pagePaddingForWidth(double width) {
    if (width < AppSpacing.compactDesktopMaxWidth) {
      return const EdgeInsets.all(AppSpacing.md);
    }
    return const EdgeInsets.all(AppSpacing.lg);
  }
}
