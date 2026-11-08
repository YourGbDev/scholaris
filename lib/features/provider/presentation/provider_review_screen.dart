// lib/features/provider/presentation/provider_review_screen.dart
//
// Static confirmation page shown after a provider account is created.
// Tells the user their application is under review and provides a back-to-login
// action. No approval workflow yet — this is the end of the provider signup
// flow for now.

import 'package:scholaris/shared/theme/app_typography.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'package:scholaris/shared/theme/app_motion.dart';
import 'package:scholaris/shared/theme/app_theme.dart';

class ProviderReviewScreen extends StatelessWidget {
  const ProviderReviewScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: context.adapt(Colors.white),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const SizedBox(height: 80),
                  Icon(
                    Icons.hourglass_empty_rounded,
                    size: 80,
                    color: context.colors.brand,
                  ),
                  const SizedBox(height: 32),
                  Text(
                    'Application Under Review',
                    textAlign: TextAlign.center,
                    style: AppTypography.style(
                      AppTextRole.screenTitle,
                      fontSize: 20,
                      color: context.colors.brand,
                      height: 1.2,
                      letterSpacing: -0.15,
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'Thanks for your interest in becoming a scholarship '
                    'provider. Our team will review your application and '
                    'get back to you within 3–5 business days.',
                    textAlign: TextAlign.center,
                    style: AppTypography.style(
                      AppTextRole.body,
                      fontSize: 15,
                      color: context.adapt(Colors.black54),
                      height: 1.5,
                      letterSpacing: 0,
                    ),
                  ),
                  const SizedBox(height: 32),
                  PressableScale(
                    scale: 0.98,
                    child: ElevatedButton(
                      onPressed: () => context.go('/provider/login'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: context.colors.brand,
                        foregroundColor: context.adapt(Colors.white),
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: Text(
                        'Back to Provider Sign In',
                        style: AppTypography.style(
                          AppTextRole.button,
                          height: 1.2,
                          letterSpacing: -0.4,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
