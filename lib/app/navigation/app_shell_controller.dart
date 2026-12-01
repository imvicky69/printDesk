import 'package:flutter/foundation.dart';

import 'app_destination.dart';

/// Coordinates active workspace destination and desktop sidebar state.
class AppShellController extends ChangeNotifier {
  AppShellController({
    AppDestination initialDestination = AppDestination.printQueue,
  }) : _activeDestination = initialDestination;

  AppDestination _activeDestination;
  bool? _manualSidebarCollapsed;

  AppDestination get activeDestination => _activeDestination;

  /// Returns whether the sidebar should render in compact icon-rail mode.
  ///
  /// When the user has not explicitly toggled the sidebar, it automatically
  /// adapts to narrower desktop windows.
  bool isSidebarCollapsedForWidth(double width) {
    return _manualSidebarCollapsed ?? width < 960;
  }

  void selectDestination(AppDestination destination) {
    if (_activeDestination == destination) {
      return;
    }
    _activeDestination = destination;
    notifyListeners();
  }

  void toggleSidebar({required bool currentlyCollapsed}) {
    _manualSidebarCollapsed = !currentlyCollapsed;
    notifyListeners();
  }

  void resetSidebarAutoMode() {
    if (_manualSidebarCollapsed == null) {
      return;
    }
    _manualSidebarCollapsed = null;
    notifyListeners();
  }
}
