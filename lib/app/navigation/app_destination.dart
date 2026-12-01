import 'package:flutter/material.dart';

/// Top-level workstation destinations shown in the desktop sidebar.
enum AppDestination {
  overview(
    label: 'Overview',
    subtitle: 'Workstation readiness and quick launch',
    icon: Icons.dashboard_outlined,
    activeIcon: Icons.dashboard,
    shortcutHint: 'Ctrl+1',
  ),
  printQueue(
    label: 'Print Queue',
    subtitle: 'Primary workspace for incoming customer files and print prep',
    icon: Icons.print_outlined,
    activeIcon: Icons.print,
    shortcutHint: 'Ctrl+2',
    isPrimary: true,
  ),
  photoStudio(
    label: 'Photo Studio',
    subtitle: 'Passport, visa, and ID photo layout templates',
    icon: Icons.photo_camera_front_outlined,
    activeIcon: Icons.photo_camera_front,
    shortcutHint: 'Ctrl+3',
  ),
  documentTools(
    label: 'Document Tools',
    subtitle: 'PDF merge, split, compress, and page utilities',
    icon: Icons.description_outlined,
    activeIcon: Icons.description,
    shortcutHint: 'Ctrl+4',
  ),
  history(
    label: 'History',
    subtitle: 'Completed print jobs and billing records',
    icon: Icons.history_outlined,
    activeIcon: Icons.history,
    shortcutHint: 'Ctrl+5',
  ),
  settings(
    label: 'Settings',
    subtitle: 'Shop profile, printer defaults, and pricing rules',
    icon: Icons.settings_outlined,
    activeIcon: Icons.settings,
    shortcutHint: 'Ctrl+6',
  );

  const AppDestination({
    required this.label,
    required this.subtitle,
    required this.icon,
    required this.activeIcon,
    required this.shortcutHint,
    this.isPrimary = false,
  });

  final String label;
  final String subtitle;
  final IconData icon;
  final IconData activeIcon;
  final String shortcutHint;
  final bool isPrimary;
}
