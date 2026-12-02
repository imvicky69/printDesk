import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/widgets/status_badge.dart';
import '../shop_cloud_controller.dart';

/// Shows the shop's dedicated Customer Counter QR code, 15-day trial status,
/// online pause/resume switch, and manual sync button.
class CounterQrDialog extends StatelessWidget {
  const CounterQrDialog({
    required this.controller,
    super.key,
  });

  final ShopCloudController controller;

  @override
  Widget build(BuildContext context) {
    return Dialog(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440),
        child: ListenableBuilder(
          listenable: controller,
          builder: (context, _) {
            final shop = controller.shop;
            if (shop == null) {
              return Padding(
                padding: const EdgeInsets.all(AppSpacing.lg),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text(
                      'Cloud Counter Offline',
                      style: AppTypography.sectionTitle,
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    const Text(
                      'Sign in with your xweet-in account to enable your customer QR code and receive files directly from phones.',
                      style: AppTypography.bodyMuted,
                    ),
                    const SizedBox(height: AppSpacing.md),
                    Wrap(
                      alignment: WrapAlignment.end,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: AppSpacing.xs,
                      runSpacing: AppSpacing.xs,
                      children: [
                        TextButton(
                          onPressed: () => Navigator.of(context).pop(),
                          child: const Text('Close'),
                        ),
                        FilledButton(
                          onPressed: () {
                            Navigator.of(context).pop();
                            controller.openLoginFromOffline();
                          },
                          child: const Text('Sign In / Start 15-Day Trial'),
                        ),
                      ],
                    ),
                  ],
                ),
              );
            }

            final url = shop.publicCounterUrl();
            final plan = shop.plan;

            return Padding(
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 34,
                        height: 34,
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
                      const SizedBox(width: AppSpacing.xs + 2),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              shop.shopName,
                              style: AppTypography.sectionTitle,
                              overflow: TextOverflow.ellipsis,
                            ),
                            Text(
                              'Customer Counter QR Code',
                              style: AppTypography.caption,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: AppSpacing.xs),
                      StatusBadge(
                        label: plan.isExpired
                            ? 'Plan Expired'
                            : '${plan.daysRemaining}d left',
                        tone: plan.isExpired
                            ? StatusBadgeTone.warning
                            : StatusBadgeTone.accent,
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.md),
                  Container(
                    padding: const EdgeInsets.all(AppSpacing.md),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: AppSpacing.borderRadiusMd,
                      border: Border.all(color: AppColors.border),
                    ),
                    child: QrImageView(
                      data: url,
                      size: 196,
                      backgroundColor: Colors.white,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.sm,
                      vertical: AppSpacing.xs,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.surfaceMuted,
                      borderRadius: AppSpacing.borderRadiusSm,
                      border: Border.all(color: AppColors.border),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            url,
                            style: AppTypography.mono,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        IconButton(
                          tooltip: 'Copy Counter Link',
                          onPressed: () async {
                            await Clipboard.setData(ClipboardData(text: url));
                          },
                          icon: const Icon(Icons.copy_outlined, size: 16),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: controller.toggleCounterAcceptingJobs,
                          icon: Icon(
                            shop.isAcceptingJobs
                                ? Icons.pause_circle_outline
                                : Icons.play_circle_outline,
                            size: 16,
                          ),
                          label: Text(
                            shop.isAcceptingJobs
                                ? 'Counter: Open'
                                : 'Counter: Paused',
                          ),
                        ),
                      ),
                      const SizedBox(width: AppSpacing.xs),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: controller.isSyncingJobs
                              ? null
                              : controller.syncIncomingJobs,
                          icon: const Icon(Icons.sync, size: 16),
                          label: Text(
                            controller.isSyncingJobs ? 'Syncing...' : 'Sync Now',
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      TextButton(
                        onPressed: () {
                          Navigator.of(context).pop();
                          controller.signOut();
                        },
                        style: TextButton.styleFrom(
                          foregroundColor: AppColors.textSecondary,
                        ),
                        child: const Text('Sign Out'),
                      ),
                      FilledButton(
                        onPressed: () => Navigator.of(context).pop(),
                        child: const Text('Done'),
                      ),
                    ],
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}
