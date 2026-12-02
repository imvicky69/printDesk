import 'package:flutter/material.dart';

import '../../app/navigation/app_destination.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import '../theme/app_typography.dart';

/// Compact Windows desktop navigation sidebar.
///
/// Supports expanded (224px) and collapsed icon-rail (64px) layouts for
/// comfortable use on both modern and smaller legacy monitors.
class AppSidebar extends StatelessWidget {
  const AppSidebar({
    required this.activeDestination,
    required this.collapsed,
    required this.onSelectDestination,
    required this.onToggleCollapse,
    super.key,
    this.queueCount = 0,
  });

  final AppDestination activeDestination;
  final bool collapsed;
  final ValueChanged<AppDestination> onSelectDestination;
  final VoidCallback onToggleCollapse;
  final int queueCount;

  @override
  Widget build(BuildContext context) {
    final width = collapsed
        ? AppSpacing.sidebarCollapsedWidth
        : AppSpacing.sidebarExpandedWidth;

    return Container(
      width: width,
      decoration: const BoxDecoration(
        color: AppColors.sidebarBackground,
        border: Border(
          right: BorderSide(color: AppColors.border),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _BrandHeader(collapsed: collapsed),
          const Divider(height: 1, thickness: 1, color: AppColors.divider),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.xs,
                vertical: AppSpacing.sm,
              ),
              children: [
                if (!collapsed)
                  const Padding(
                    padding: EdgeInsets.fromLTRB(
                      AppSpacing.xs,
                      0,
                      AppSpacing.xs,
                      AppSpacing.xs,
                    ),
                    child: Text('WORKSTATION', style: AppTypography.tableHeader),
                  ),
                for (final destination in AppDestination.values) ...[
                  if (destination == AppDestination.settings) ...[
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: AppSpacing.xs),
                      child: Divider(
                        height: 1,
                        thickness: 1,
                        color: AppColors.divider,
                      ),
                    ),
                  ],
                  _SidebarNavItem(
                    destination: destination,
                    selected: destination == activeDestination,
                    collapsed: collapsed,
                    badgeCount:
                        destination == AppDestination.printQueue ? queueCount : null,
                    onTap: () => onSelectDestination(destination),
                  ),
                  const SizedBox(height: 2),
                ],
              ],
            ),
          ),
          const Divider(height: 1, thickness: 1, color: AppColors.divider),
          _SidebarFooter(
            collapsed: collapsed,
            onToggleCollapse: onToggleCollapse,
          ),
        ],
      ),
    );
  }
}

class _BrandHeader extends StatelessWidget {
  const _BrandHeader({required this.collapsed});

  final bool collapsed;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: AppSpacing.topBarHeight,
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: collapsed ? 0 : AppSpacing.sm,
        ),
        child: Row(
          mainAxisAlignment:
              collapsed ? MainAxisAlignment.center : MainAxisAlignment.start,
          children: [
            Container(
              width: 30,
              height: 30,
              padding: const EdgeInsets.all(3),
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: AppSpacing.borderRadiusSm,
                border: Border.all(color: AppColors.border),
              ),
              child: Image.asset(
                'assets/images/printdesk_mark.png',
                fit: BoxFit.contain,
              ),
            ),
            if (!collapsed) ...[
              const SizedBox(width: AppSpacing.xs + 2),
              const Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'PrintDesk',
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        height: 1.15,
                        color: AppColors.textPrimary,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                    Text(
                      'by xweet',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w400,
                        height: 1.15,
                        color: AppColors.textMuted,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _SidebarNavItem extends StatelessWidget {
  const _SidebarNavItem({
    required this.destination,
    required this.selected,
    required this.collapsed,
    required this.onTap,
    this.badgeCount,
  });

  final AppDestination destination;
  final bool selected;
  final bool collapsed;
  final VoidCallback onTap;
  final int? badgeCount;

  @override
  Widget build(BuildContext context) {
    final content = Material(
      color: selected ? AppColors.surface : Colors.transparent,
      borderRadius: AppSpacing.borderRadiusSm,
      child: InkWell(
        onTap: onTap,
        borderRadius: AppSpacing.borderRadiusSm,
        hoverColor: selected ? AppColors.surface : AppColors.hoverSurface,
        child: Container(
          height: AppSpacing.navItemHeight,
          padding: EdgeInsets.symmetric(
            horizontal: collapsed ? 0 : AppSpacing.xs + 2,
          ),
          decoration: BoxDecoration(
            borderRadius: AppSpacing.borderRadiusSm,
            border: Border.all(
              color: selected ? AppColors.border : Colors.transparent,
            ),
          ),
          child: Row(
            mainAxisAlignment:
                collapsed ? MainAxisAlignment.center : MainAxisAlignment.start,
            children: [
              if (!collapsed)
                Container(
                  width: 3,
                  height: 16,
                  margin: const EdgeInsets.only(right: AppSpacing.xs),
                  decoration: BoxDecoration(
                    color: selected ? AppColors.accent : Colors.transparent,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              Icon(
                selected ? destination.activeIcon : destination.icon,
                size: 17,
                color: selected ? AppColors.accent : AppColors.textSecondary,
              ),
              if (!collapsed) ...[
                const SizedBox(width: AppSpacing.xs + 2),
                Expanded(
                  child: Text(
                    destination.label,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                      color: selected
                          ? AppColors.textPrimary
                          : AppColors.textSecondary,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (badgeCount != null)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: selected
                          ? AppColors.accentTint
                          : AppColors.surfaceMuted,
                      borderRadius: AppSpacing.borderRadiusXs,
                      border: Border.all(
                        color: selected
                            ? AppColors.accentBorder
                            : AppColors.border,
                      ),
                    ),
                    child: Text(
                      '$badgeCount',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: selected
                            ? AppColors.accent
                            : AppColors.textMuted,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
              ],
            ],
          ),
        ),
      ),
    );

    return Tooltip(
      message: collapsed
          ? '${destination.label} (${destination.shortcutHint})'
          : destination.shortcutHint,
      excludeFromSemantics: true,
      waitDuration: const Duration(milliseconds: 450),
      child: Semantics(
        button: true,
        selected: selected,
        label: destination.label,
        excludeSemantics: true,
        child: KeyedSubtree(
          key: ValueKey('nav_${destination.name}'),
          child: content,
        ),
      ),
    );
  }
}

class _SidebarFooter extends StatelessWidget {
  const _SidebarFooter({
    required this.collapsed,
    required this.onToggleCollapse,
  });

  final bool collapsed;
  final VoidCallback onToggleCollapse;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(AppSpacing.xs),
      child: Row(
        mainAxisAlignment:
            collapsed ? MainAxisAlignment.center : MainAxisAlignment.spaceBetween,
        children: [
          if (!collapsed)
            const Expanded(
              child: Padding(
                padding: EdgeInsets.only(left: AppSpacing.xs),
                child: Text(
                  'Local Workspace',
                  style: AppTypography.caption,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ),
          Tooltip(
            message: collapsed ? 'Expand sidebar (Ctrl+B)' : 'Collapse sidebar (Ctrl+B)',
            excludeFromSemantics: true,
            child: InkWell(
              onTap: onToggleCollapse,
              borderRadius: AppSpacing.borderRadiusSm,
              child: Container(
                width: 30,
                height: 30,
                decoration: BoxDecoration(
                  borderRadius: AppSpacing.borderRadiusSm,
                  border: Border.all(color: Colors.transparent),
                ),
                child: Icon(
                  collapsed
                      ? Icons.keyboard_double_arrow_right
                      : Icons.keyboard_double_arrow_left,
                  size: 16,
                  color: AppColors.textSecondary,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
