import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/theme/app_typography.dart';
import '../shop_cloud_controller.dart';

/// Dedicated Sign-In, Account Creation & First-Time Shop Onboarding screen
/// powered by the shared `xweet-in` Firebase Auth project.
class ShopLoginPage extends StatefulWidget {
  const ShopLoginPage({
    required this.controller,
    super.key,
  });

  final ShopCloudController controller;

  @override
  State<ShopLoginPage> createState() => _ShopLoginPageState();
}

class _ShopLoginPageState extends State<ShopLoginPage> {
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _shopNameController = TextEditingController();
  final _slugController = TextEditingController();
  final _cityController = TextEditingController();
  final _phoneController = TextEditingController();

  bool _isSignUp = false;
  bool _obscurePassword = true;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    _shopNameController.dispose();
    _slugController.dispose();
    _cityController.dispose();
    _phoneController.dispose();
    super.dispose();
  }

  String _slugify(String raw) {
    return raw
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
        .replaceAll(RegExp(r'^-+|-+$'), '');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.canvas,
      body: ListenableBuilder(
        listenable: widget.controller,
        builder: (context, _) {
          final c = widget.controller;
          final isOnboarding =
              c.gateState == CloudAuthGateState.needsOnboarding;

          return Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 920),
                child: Container(
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    borderRadius: AppSpacing.borderRadiusMd,
                    border: Border.all(color: AppColors.border),
                  ),
                  child: LayoutBuilder(
                    builder: (context, box) {
                      final wide = box.maxWidth >= 740;
                      if (!wide) {
                        return Padding(
                          padding: const EdgeInsets.all(AppSpacing.xl),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.stretch,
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
                                  const Text(
                                    'PrintDesk by xweet',
                                    style: AppTypography.sectionTitle,
                                  ),
                                ],
                              ),
                              const SizedBox(height: AppSpacing.md),
                              if (isOnboarding)
                                _buildOnboardingForm(c)
                              else
                                _buildAuthForm(c),
                            ],
                          ),
                        );
                      }
                      return IntrinsicHeight(
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Expanded(
                              flex: 5,
                              child: _BrandShowcasePanel(
                                isOnboarding: isOnboarding,
                              ),
                            ),
                            Expanded(
                              flex: 6,
                              child: Padding(
                                padding: const EdgeInsets.all(AppSpacing.xxl),
                                child: isOnboarding
                                    ? _buildOnboardingForm(c)
                                    : _buildAuthForm(c),
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildAuthForm(ShopCloudController c) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          _isSignUp ? 'Create PrintDesk Shop Account' : 'Sign in to PrintDesk',
          style: AppTypography.pageTitle,
        ),
        const SizedBox(height: 6),
        Text(
          _isSignUp
              ? 'Sign up with xweet-in to unlock your 15-day shop trial & QR upload counter.'
              : 'Use your xweet-in account to sync customer QR uploads and manage your shop.',
          style: AppTypography.bodyMuted,
        ),
        const SizedBox(height: AppSpacing.lg),
        OutlinedButton.icon(
          onPressed: c.isBusy ? null : c.signInWithGoogle,
          style: OutlinedButton.styleFrom(
            minimumSize: const Size.fromHeight(42),
            side: const BorderSide(color: AppColors.borderStrong),
          ),
          icon: const Icon(Icons.g_mobiledata, size: 22),
          label: const Text('Continue with Google'),
        ),
        const SizedBox(height: AppSpacing.md),
        Row(
          children: [
            const Expanded(child: Divider(color: AppColors.divider)),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
              child: Text('or with email', style: AppTypography.caption),
            ),
            const Expanded(child: Divider(color: AppColors.divider)),
          ],
        ),
        const SizedBox(height: AppSpacing.md),
        if (c.error != null) ...[
          _AlertBanner(message: c.error!, isError: true),
          const SizedBox(height: AppSpacing.sm),
        ],
        if (c.notice != null) ...[
          _AlertBanner(message: c.notice!, isError: false),
          const SizedBox(height: AppSpacing.sm),
        ],
        const Text('Email address', style: AppTypography.label),
        const SizedBox(height: 6),
        TextField(
          controller: _emailController,
          keyboardType: TextInputType.emailAddress,
          decoration: const InputDecoration(
            hintText: 'owner@yourprintshop.com',
            prefixIcon: Icon(Icons.mail_outline, size: 17),
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text('Password', style: AppTypography.label),
            if (!_isSignUp)
              TextButton(
                onPressed: c.isBusy
                    ? null
                    : () {
                        final email = _emailController.text.trim();
                        if (email.isEmpty) return;
                        c.sendPasswordReset(email);
                      },
                style: TextButton.styleFrom(
                  minimumSize: const Size(0, 24),
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                ),
                child: const Text('Forgot password?'),
              ),
          ],
        ),
        const SizedBox(height: 6),
        TextField(
          controller: _passwordController,
          obscureText: _obscurePassword,
          decoration: InputDecoration(
            hintText: 'Minimum 6 characters',
            prefixIcon: const Icon(Icons.lock_outline, size: 17),
            suffixIcon: IconButton(
              onPressed: () =>
                  setState(() => _obscurePassword = !_obscurePassword),
              icon: Icon(
                _obscurePassword
                    ? Icons.visibility_outlined
                    : Icons.visibility_off_outlined,
                size: 17,
              ),
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        FilledButton(
          onPressed: c.isBusy
              ? null
              : () => c.signInWithEmailPassword(
                    email: _emailController.text,
                    password: _passwordController.text,
                    isSignUp: _isSignUp,
                  ),
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(42)),
          child: Text(
            c.isBusy
                ? 'Please wait...'
                : _isSignUp
                    ? 'Create Account & Start 15-Day Trial'
                    : 'Sign In',
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: AppSpacing.xs,
          runSpacing: AppSpacing.xs,
          children: [
            TextButton(
              onPressed: c.isBusy
                  ? null
                  : () {
                      c.clearError();
                      setState(() => _isSignUp = !_isSignUp);
                    },
              child: Text(
                _isSignUp
                    ? 'Already have an account? Sign in'
                    : 'New shop? Create account',
              ),
            ),
            TextButton(
              onPressed: c.isBusy ? null : c.continueOfflineOnly,
              style: TextButton.styleFrom(
                foregroundColor: AppColors.textSecondary,
              ),
              child: const Text('Use Offline Mode'),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildOnboardingForm(ShopCloudController c) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          'Set up your Print Shop',
          style: AppTypography.pageTitle,
        ),
        const SizedBox(height: 6),
        Text(
          'Claim your customer QR upload link and activate your 15-day free shop trial.',
          style: AppTypography.bodyMuted,
        ),
        const SizedBox(height: AppSpacing.md),
        if (c.error != null) ...[
          _AlertBanner(message: c.error!, isError: true),
          const SizedBox(height: AppSpacing.sm),
        ],
        const Text('Shop Name *', style: AppTypography.label),
        const SizedBox(height: 6),
        TextField(
          controller: _shopNameController,
          onChanged: (value) {
            _slugController.text = _slugify(value);
          },
          decoration: const InputDecoration(
            hintText: 'e.g. Sharma Cyber & Prints',
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        const Text('Customer Counter Link (Slug) *', style: AppTypography.label),
        const SizedBox(height: 6),
        TextField(
          controller: _slugController,
          decoration: const InputDecoration(
            prefixText: 'print.xweet.in/s/',
            hintText: 'sharma-prints',
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('City (Optional)', style: AppTypography.label),
                  const SizedBox(height: 6),
                  TextField(
                    controller: _cityController,
                    decoration: const InputDecoration(hintText: 'Patna'),
                  ),
                ],
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Phone (Optional)', style: AppTypography.label),
                  const SizedBox(height: 6),
                  TextField(
                    controller: _phoneController,
                    decoration: const InputDecoration(hintText: '+91 98...'),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.lg),
        FilledButton(
          onPressed: c.isBusy
              ? null
              : () => c.createShop(
                    shopName: _shopNameController.text,
                    slug: _slugController.text,
                    city: _cityController.text,
                    phone: _phoneController.text,
                  ),
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(42)),
          child: Text(
            c.isBusy ? 'Creating Shop...' : 'Start 15-Day Free Shop Trial',
          ),
        ),
        const SizedBox(height: AppSpacing.xs),
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: AppSpacing.xs,
          runSpacing: AppSpacing.xs,
          children: [
            TextButton(
              onPressed: c.isBusy ? null : c.signOut,
              child: const Text('Switch account'),
            ),
            TextButton(
              onPressed: c.isBusy ? null : c.continueOfflineOnly,
              style: TextButton.styleFrom(
                foregroundColor: AppColors.textSecondary,
              ),
              child: const Text('Skip to Offline Printing'),
            ),
          ],
        ),
      ],
    );
  }
}

class _BrandShowcasePanel extends StatelessWidget {
  const _BrandShowcasePanel({required this.isOnboarding});

  final bool isOnboarding;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(AppSpacing.xxl),
      decoration: const BoxDecoration(
        color: Color(0xFF0F172A),
        borderRadius: BorderRadius.only(
          topLeft: Radius.circular(AppSpacing.radiusMd),
          bottomLeft: Radius.circular(AppSpacing.radiusMd),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: AppSpacing.borderRadiusSm,
                    ),
                    child: Image.asset(
                      'assets/images/printdesk_mark.png',
                      fit: BoxFit.contain,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  const Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'PrintDesk',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          color: Colors.white,
                        ),
                      ),
                      Text(
                        'by xweet',
                        style: TextStyle(
                          fontSize: 12,
                          color: Color(0xFF94A3B8),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.xl),
              Text(
                isOnboarding
                    ? 'Almost ready.\nClaim your shop QR.'
                    : 'Your Windows print counter, automated.',
                style: const TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w600,
                  height: 1.28,
                  color: Colors.white,
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              const Text(
                'Receive customer PDFs and photos straight from a QR scan without touching WhatsApp.',
                style: TextStyle(
                  fontSize: 13.5,
                  height: 1.5,
                  color: Color(0xFFCBD5E1),
                ),
              ),
              const SizedBox(height: AppSpacing.lg),
              const _FeatureBullet(
                icon: Icons.qr_code_2,
                title: '15-Day Free Trial Included',
                subtitle: 'No card needed to start accepting QR jobs.',
              ),
              const SizedBox(height: AppSpacing.sm),
              const _FeatureBullet(
                icon: Icons.face_retouching_natural,
                title: 'Offline Passport Photo Studio',
                subtitle: '300 DPI sheets & local AI background removal.',
              ),
              const SizedBox(height: AppSpacing.sm),
              const _FeatureBullet(
                icon: Icons.lock_outline,
                title: 'Private 24h Auto-Purge Storage',
                subtitle: 'Customer Aadhaar, PAN & docs delete automatically.',
              ),
            ],
          ),
          const Text(
            'xweet-in Unified Account',
            style: TextStyle(fontSize: 11.5, color: Color(0xFF64748B)),
          ),
        ],
      ),
    );
  }
}

class _FeatureBullet extends StatelessWidget {
  const _FeatureBullet({
    required this.icon,
    required this.title,
    required this.subtitle,
  });

  final IconData icon;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 18, color: const Color(0xFF60A5FA)),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: Colors.white,
                ),
              ),
              Text(
                subtitle,
                style: const TextStyle(
                  fontSize: 12,
                  color: Color(0xFF94A3B8),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _AlertBanner extends StatelessWidget {
  const _AlertBanner({required this.message, required this.isError});

  final String message;
  final bool isError;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: isError ? AppColors.warningBg : AppColors.successBg,
        borderRadius: AppSpacing.borderRadiusXs,
        border: Border.all(
          color: isError ? AppColors.warningBorder : AppColors.successBorder,
        ),
      ),
      child: Text(
        message,
        style: AppTypography.caption.copyWith(
          color: isError ? AppColors.warningText : AppColors.successText,
        ),
      ),
    );
  }
}
