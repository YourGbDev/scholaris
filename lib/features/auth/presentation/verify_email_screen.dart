// lib/features/auth/presentation/verify_email_screen.dart
//
// Shown after signup when Supabase email confirmation is enabled (the
// signUp call returns no session). White canvas, sentence-case copy, a
// neutral "Sent to" row and a generic spam-folder tip.
//
// Preserves local validation, Supabase resend, and test suite contracts.

import 'package:scholaris/shared/theme/app_typography.dart';

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:scholaris/app/confirmation_redirect.dart';
import 'package:scholaris/app/recovery_redirect.dart';
import 'package:scholaris/app/router.dart';
import 'package:scholaris/core/security/captcha_challenge.dart';
import 'package:scholaris/shared/theme/app_motion.dart';
import 'package:scholaris/shared/theme/app_theme.dart';
import 'package:scholaris/shared/widgets/mascot_pose_view.dart';
import 'package:scholaris/shared/widgets/scholaris_logo.dart';

class VerifyEmailScreen extends StatefulWidget {
  const VerifyEmailScreen({
    super.key,
    this.email,
    this.recovery = false,
    this.client,
    this.successLocation,
  });

  /// The address the confirmation code was sent to. When null (e.g. the user
  /// reached this screen without signing up) the resend action is disabled.
  final String? email;
  final bool recovery;
  final GoTrueClient? client;
  final String? successLocation;

  @override
  State<VerifyEmailScreen> createState() => _VerifyEmailScreenState();
}

class _VerifyEmailScreenState extends State<VerifyEmailScreen> {
  bool _isLoading = false;
  bool _resent = false;
  final _formKey = GlobalKey<FormState>();
  final _code = TextEditingController();
  Timer? _resendTimer;
  int _secondsLeft = 0;
  int _failedAttempts = 0;

  GoTrueClient get _client => widget.client ?? Supabase.instance.client.auth;

  @override
  void dispose() {
    _resendTimer?.cancel();
    _code.dispose();
    super.dispose();
  }

  Future<void> _onVerify() async {
    if (_isLoading || !_formKey.currentState!.validate()) return;
    if (_failedAttempts >= 3) {
      ScaffoldMessenger.of(context).showSnackBar(
        _snackBar(
          'Maximum verification attempts reached (3/3). Please request a new code.',
        ),
      );
      return;
    }
    final email = widget.email;
    if (email == null || email.isEmpty) return;
    setState(() => _isLoading = true);
    try {
      final captcha = await acquireCaptcha(context);
      if (!mounted || !captcha.allowed) return;
      final response = await _client.verifyOTP(
        email: email,
        token: _code.text.trim(),
        type: widget.recovery ? OtpType.recovery : OtpType.email,
        captchaToken: captcha.token,
      );
      if (!mounted) return;
      if (response.session == null) {
        throw const AuthException(
          'Verification did not create a session. Request a new code.',
        );
      }
      // The recovery event is emitted by verifyOTP before navigating.
      if (widget.recovery) {
        context.go('/reset-password');
      } else {
        context.go(widget.successLocation ?? ProfileSetupRoute.personal);
      }
    } on AuthException catch (error) {
      _failedAttempts++;
      if (mounted) {
        final msg = _failedAttempts >= 3
            ? 'Maximum verification attempts reached (3/3). Please request a new code.'
            : _friendlyError(error);
        ScaffoldMessenger.of(context).clearSnackBars();
        ScaffoldMessenger.of(context).showSnackBar(_snackBar(msg));
      }
    } catch (_) {
      _failedAttempts++;
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          _snackBar(
            'Could not verify the code. Check your connection and try again.',
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _startCooldown() {
    _resendTimer?.cancel();
    setState(() => _secondsLeft = 60);
    _resendTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) return timer.cancel();
      setState(() => _secondsLeft--);
      if (_secondsLeft == 0) timer.cancel();
    });
  }

  Future<void> _onResend() async {
    final email = widget.email;
    if (email == null || email.isEmpty || _isLoading || _secondsLeft > 0) {
      return;
    }

    setState(() => _isLoading = true);
    try {
      final captcha = await acquireCaptcha(context);
      if (!mounted || !captcha.allowed) return;
      if (widget.recovery) {
        await _client.resetPasswordForEmail(
          email,
          redirectTo: resetPasswordRedirect,
          captchaToken: captcha.token,
        );
      } else {
        await _client.resend(
          type: OtpType.signup,
          email: email,
          emailRedirectTo: emailConfirmationRedirect,
          captchaToken: captcha.token,
        );
      }
      if (!mounted) return;
      setState(() {
        _resent = true;
        _failedAttempts = 0;
      });
      _startCooldown();
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(_snackBar('Verification email sent. Check your inbox.'));
    } on AuthException catch (error) {
      _failedAttempts++;
      if (mounted) {
        final msg = _failedAttempts >= 3
            ? 'Maximum verification attempts reached (3/3). Please request a new code.'
            : _friendlyError(error);
        ScaffoldMessenger.of(context).clearSnackBars();
        ScaffoldMessenger.of(context).showSnackBar(_snackBar(msg));
      }
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(_snackBar('Something went wrong. Please try again.'));
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  String _friendlyError(AuthException error) {
    final msg = error.message.toLowerCase();
    if (error.code == 'otp_expired' ||
        error.code == 'otp_invalid' ||
        error.statusCode == '403' ||
        msg.contains('invalid') ||
        msg.contains('expired')) {
      return 'That code is invalid or has expired. Try again or request a new code.';
    }
    if (error.statusCode == '429' ||
        error.code == 'over_email_send_rate_limit' ||
        msg.contains('rate limit') ||
        msg.contains('too many')) {
      return 'Too many attempts. Please wait before trying again.';
    }
    return error.message;
  }

  SnackBar _snackBar(String message) => SnackBar(
    content: Text(
      message,
      style: AppTypography.style(
        AppTextRole.body,
        color: context.adapt(Colors.white),
        fontSize: 13,
        height: 1.4,
        letterSpacing: 0,
      ),
    ),
    backgroundColor: context.adapt(Color(0xFF161C27)),
    behavior: SnackBarBehavior.floating,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
  );

  @override
  Widget build(BuildContext context) {
    final email = widget.email;
    final hasEmail = email != null && email.isNotEmpty;

    return Scaffold(
      backgroundColor: context.adapt(Colors.white),
      body: SafeArea(
        child: Column(
          children: [
            // Top Navigation Bar (Stitch V2 Header)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
              child: Row(
                children: [
                  IconButton(
                    icon: Icon(
                      Icons.arrow_back_rounded,
                      color: context.colors.textPrimary,
                    ),
                    onPressed: () {
                      if (Navigator.of(context).canPop()) {
                        Navigator.of(context).pop();
                      } else {
                        context.go('/login');
                      }
                    },
                    tooltip: 'Go back',
                  ),
                  const SizedBox(width: 4),
                  const Expanded(
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: ScholarisLogo(compact: true),
                    ),
                  ),
                  IconButton(
                    icon: Icon(
                      Icons.help_outline_rounded,
                      size: 22,
                      color: context.colors.textSecondary,
                    ),
                    tooltip: 'Help and support',
                    onPressed: () => _showSupportSheet(context),
                  ),
                ],
              ),
            ),

            // Scrollable Content
            Expanded(
              child: SingleChildScrollView(
                physics: const AppleBouncingScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 420),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const SizedBox(height: 8),

                        // Mascot Celebrating Hero Graphic
                        const Center(
                          child: MascotPoseView(
                            pose: MascotPose.celebrating,
                            // No student profile exists before confirmation.
                            gender: '',
                            height: 165,
                          ),
                        ),
                        const SizedBox(height: 16),

                        // Heading: Verify your email
                        Text(
                          widget.recovery
                              ? 'Verify your recovery code'
                              : 'Verify your email',
                          textAlign: TextAlign.center,
                          style: AppTypography.style(
                            AppTextRole.screenTitle,
                            fontSize: 24,
                            color: context.colors.textPrimary,
                            height: 1.25,
                            letterSpacing: -.3,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          widget.recovery
                              ? 'If an account exists, a recovery code is on its way to:'
                              : 'Enter the verification code sent to:',
                          textAlign: TextAlign.center,
                          style: AppTypography.style(
                            AppTextRole.subtitle,
                            fontSize: 14,
                            color: context.colors.textSecondary,
                            height: 1.45,
                            letterSpacing: 0,
                          ),
                        ),
                        const SizedBox(height: 24),

                        // "Sent to" row: neutral inset, email wraps in full
                        Container(
                          padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
                          decoration: BoxDecoration(
                            color: context.colors.surfaceSubtle,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: context.colors.divider),
                          ),
                          child: Row(
                            children: [
                              Icon(
                                Icons.mail_outline_rounded,
                                color: context.colors.textSupporting,
                                size: 20,
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Sent to',
                                      style: AppTypography.style(
                                        AppTextRole.label,
                                        fontSize: 12,
                                        color: context.colors.textSupporting,
                                        height: 1.4,
                                        letterSpacing: 0,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      hasEmail
                                          ? email
                                          : 'No email address specified',
                                      style: AppTypography.style(
                                        AppTextRole.bodyEmphasis,
                                        fontSize: 13,
                                        color: context.colors.textPrimary,
                                        height: 1.4,
                                        letterSpacing: 0,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              if (hasEmail)
                                TextButton.icon(
                                  onPressed: () {
                                    if (Navigator.of(context).canPop()) {
                                      Navigator.of(context).pop();
                                    } else {
                                      context.go('/signup');
                                    }
                                  },
                                  style: TextButton.styleFrom(
                                    minimumSize: const Size(44, 44),
                                    foregroundColor: context.colors.brand,
                                  ),
                                  icon: const Icon(
                                    Icons.edit_outlined,
                                    size: 16,
                                  ),
                                  label: Text(
                                    'Edit',
                                    style: AppTypography.style(
                                      AppTextRole.button,
                                      fontSize: 13,
                                      height: 1.4,
                                      letterSpacing: 0,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 12),

                        // Impact Guarantee Notice
                        Text(
                          'Use the latest code in your inbox. Check your spam folder if it has not arrived.',
                          textAlign: TextAlign.center,
                          style: AppTypography.style(
                            AppTextRole.caption,
                            fontSize: 12,
                            color: context.colors.textSecondary,
                            height: 1.45,
                            letterSpacing: 0,
                          ),
                        ),
                        const SizedBox(height: 20),

                        Form(
                          key: _formKey,
                          child: TextFormField(
                            controller: _code,
                            enabled: hasEmail && !_isLoading,
                            keyboardType: TextInputType.number,
                            autofillHints: const [AutofillHints.oneTimeCode],
                            inputFormatters: [
                              FilteringTextInputFormatter.digitsOnly,
                              LengthLimitingTextInputFormatter(8),
                            ],
                            decoration: const InputDecoration(
                              labelText: '8-digit code',
                              border: OutlineInputBorder(),
                            ),
                            validator: (value) =>
                                RegExp(r'^\d{8}$').hasMatch(value?.trim() ?? '')
                                ? null
                                : 'Enter the 8-digit code from your email.',
                            onFieldSubmitted: (_) => _onVerify(),
                          ),
                        ),
                        const SizedBox(height: 12),
                        ElevatedButton(
                          onPressed:
                              (hasEmail && !_isLoading && _failedAttempts < 3)
                              ? _onVerify
                              : null,
                          child: const Text('Verify code'),
                        ),
                        const SizedBox(height: 12),

                        // Primary Action: Resend email
                        ElevatedButton(
                          onPressed:
                              (hasEmail && !_isLoading && _secondsLeft == 0)
                              ? _onResend
                              : null,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: context.colors.brand,
                            foregroundColor: context.adapt(Colors.white),
                            elevation: 2,
                            padding: const EdgeInsets.symmetric(vertical: 14),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          child: _isLoading
                              ? SizedBox(
                                  height: 20,
                                  width: 20,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: context.adapt(Colors.white),
                                  ),
                                )
                              : Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    const Icon(
                                      Icons.schedule_rounded,
                                      size: 18,
                                    ),
                                    const SizedBox(width: 8),
                                    // Wraps at large text instead of
                                    // overflowing the button.
                                    Flexible(
                                      child: Text(
                                        _secondsLeft > 0
                                            ? 'Resend in ${_secondsLeft}s'
                                            : 'Resend email',
                                        textAlign: TextAlign.center,
                                        style: AppTypography.style(
                                          AppTextRole.button,
                                          fontSize: 15,
                                          color: context.adapt(Colors.white),
                                          height: 1.2,
                                          letterSpacing: -0.15,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                        ),

                        if (_resent) ...[
                          const SizedBox(height: 12),
                          Container(
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: context.colors.brandSoft.withValues(alpha: 0.3),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  Icons.check_circle_rounded,
                                  color: context.colors.brand,
                                  size: 18,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    'If eligible, a fresh code is on its way. Check your inbox.',
                                    style: AppTypography.style(
                                      AppTextRole.caption,
                                      fontSize: 12,
                                      color: context.colors.brand,
                                      height: 1.4,
                                      letterSpacing: 0,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                        const SizedBox(height: 16),

                        // Generic spam-folder tip (neutral inset)
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: context.colors.surfaceSubtle,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: context.colors.divider),
                          ),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Padding(
                                padding: EdgeInsets.only(top: 1),
                                child: Icon(
                                  Icons.info_outline_rounded,
                                  size: 18,
                                  color: context.colors.textSupporting,
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Code not arriving?',
                                      style: AppTypography.style(
                                        AppTextRole.cardTitle,
                                        fontSize: 13,
                                        color: context.colors.textPrimary,
                                        height: 1.4,
                                        letterSpacing: 0,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      'Some school and work mail servers move automated emails to spam or quarantine. Check those folders and allow 1–2 minutes before requesting a resend.',
                                      style: AppTypography.style(
                                        AppTextRole.caption,
                                        fontSize: 12,
                                        color: context.colors.textSecondary,
                                        height: 1.4,
                                        letterSpacing: 0,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 24),

                        // Back to sign in link
                        Center(
                          child: TextButton.icon(
                            onPressed: () => context.go('/login'),
                            style: TextButton.styleFrom(
                              minimumSize: const Size(44, 44),
                              foregroundColor: context.colors.brand,
                            ),
                            icon: const Icon(
                              Icons.keyboard_backspace_rounded,
                              size: 16,
                            ),
                            label: Text(
                              'Back to sign in',
                              style: AppTypography.style(
                                AppTextRole.button,
                                fontSize: 13,
                                height: 1.4,
                                letterSpacing: 0,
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
          ],
        ),
      ),
    );
  }

  void _showSupportSheet(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: context.adapt(Colors.white),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 16, 24, 28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: context.adapt(kSurfaceContainerHighest),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                'Verification help and support',
                style: AppTypography.style(
                  AppTextRole.sectionTitle,
                  fontSize: 17,
                  color: context.colors.textPrimary,
                  height: 1.2,
                  letterSpacing: -0.15,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Having trouble receiving your 8-digit confirmation code?',
                style: AppTypography.style(
                  AppTextRole.subtitle,
                  fontSize: 13,
                  color: context.colors.textSecondary,
                  height: 1.4,
                  letterSpacing: 0,
                ),
              ),
              const SizedBox(height: 16),
              _buildSupportOption(
                icon: Icons.mark_email_unread_outlined,
                title: 'Check your spam or promotions folder',
                description: 'Some school and work mail servers route automated emails to spam or quarantine.',
              ),
              const SizedBox(height: 12),
              _buildSupportOption(
                icon: Icons.alternate_email_rounded,
                title: 'Entered the wrong email?',
                description: 'You can return to the registration screen to sign up with the correct address.',
                onTap: () {
                  Navigator.of(ctx).pop();
                  context.go('/signup');
                },
              ),
              const SizedBox(height: 12),
              _buildSupportOption(
                icon: Icons.support_agent_rounded,
                title: 'Contact Scholaris support',
                description: 'Email support@scholaris.ph • Operational Mon–Fri 8:00 AM – 5:00 PM PHT.',
                onTap: () {
                  Navigator.of(ctx).pop();
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text(
                        'Support email copied: support@scholaris.ph',
                      ),
                      duration: Duration(seconds: 3),
                    ),
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSupportOption({
    required IconData icon,
    required String title,
    required String description,
    VoidCallback? onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: context.colors.surfaceSubtle,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: context.colors.divider),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: context.colors.brand.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(icon, size: 20, color: context.colors.brand),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: AppTypography.style(
                      AppTextRole.cardTitle,
                      fontSize: 13,
                      color: context.colors.textPrimary,
                      height: 1.2,
                      letterSpacing: -0.15,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    description,
                    style: AppTypography.style(
                      AppTextRole.body,
                      fontSize: 12,
                      color: context.colors.textSecondary,
                      height: 1.4,
                      letterSpacing: 0,
                    ),
                  ),
                ],
              ),
            ),
            if (onTap != null)
              Icon(
                Icons.chevron_right_rounded,
                size: 20,
                color: context.colors.textSecondary,
              ),
          ],
        ),
      ),
    );
  }
}
