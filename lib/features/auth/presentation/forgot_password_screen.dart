// lib/features/auth/presentation/forgot_password_screen.dart
//
// Requests a password-reset email against Supabase. White canvas,
// left-aligned like login, with a white outlined email field.
//
// Preserves local validation, Supabase password reset, and test suite contracts.

import 'package:scholaris/shared/theme/app_typography.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:scholaris/app/recovery_redirect.dart';
import 'package:scholaris/core/security/captcha_challenge.dart';
import 'package:scholaris/shared/theme/app_motion.dart';
import 'package:scholaris/shared/theme/app_theme.dart';
import 'package:scholaris/shared/widgets/scholaris_logo.dart';

final _emailPattern = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

class ForgotPasswordScreen extends StatefulWidget {
  const ForgotPasswordScreen({super.key});

  @override
  State<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends State<ForgotPasswordScreen> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();

  bool _isLoading = false;
  bool _linkSent = false;

  @override
  void dispose() {
    _emailController.dispose();
    super.dispose();
  }

  Future<void> _onSubmit() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isLoading = true);
    try {
      final captcha = await acquireCaptcha(context);
      if (!mounted || !captcha.allowed) return;
      await Supabase.instance.client.auth.resetPasswordForEmail(
        _emailController.text.trim(),
        redirectTo: resetPasswordRedirect,
        captchaToken: captcha.token,
      );
      if (!mounted) return;
      setState(() => _linkSent = true);
      context.push(
        '/verify-email?purpose=recovery&email=${Uri.encodeQueryComponent(_emailController.text.trim())}',
      );
    } on AuthException catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(_snackBar(_friendlyError(error)));
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        _snackBar(
          'Could not send the code. Check your connection and try again.',
        ),
      );
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  String _friendlyError(AuthException error) {
    if (error.message.contains('User not found')) {
      return 'If an account exists, a recovery code will be sent. Please check your inbox.';
    }
    return error.message;
  }

  String? _validateEmail(String? value) {
    final email = value?.trim() ?? '';
    if (email.isEmpty) return 'Enter your email.';
    if (!_emailPattern.hasMatch(email)) return 'Enter a valid email address.';
    return null;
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
    return Scaffold(
      backgroundColor: context.adapt(Colors.white),
      body: SafeArea(
        child: Column(
          children: [
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 480),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  child: Row(
                    children: [
                      IconButton(
                        icon: const Icon(Icons.arrow_back_rounded, size: 20),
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
                      const Flexible(child: ScholarisLogo(compact: true)),
                    ],
                  ),
                ),
              ),
            ),
            Expanded(
              child: SingleChildScrollView(
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                physics: const AppleBouncingScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(24, 12, 24, 24),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 440),
                    child: Form(
                      key: _formKey,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Align(
                            alignment: Alignment.centerLeft,
                            child: Container(
                              width: 48,
                              height: 48,
                              decoration: BoxDecoration(
                                color: context.colors.surfaceSubtle,
                                shape: BoxShape.circle,
                                border: Border.all(color: context.colors.divider),
                              ),
                              child: Icon(
                                Icons.lock_reset_rounded,
                                color: context.colors.textPrimary,
                                size: 24,
                              ),
                            ),
                          ),
                          const SizedBox(height: 16),
                          Text(
                            'Forgot password?',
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
                            'Enter the email associated with your Scholaris account. We\'ll send you a one-time code to recover your access.',
                            style: AppTypography.style(
                              AppTextRole.subtitle,
                              fontSize: 14,
                              color: context.colors.textSecondary,
                              height: 1.45,
                              letterSpacing: 0,
                            ),
                          ),
                          const SizedBox(height: 28),
                          TextFormField(
                            controller: _emailController,
                            keyboardType: TextInputType.emailAddress,
                            textInputAction: TextInputAction.done,
                            autofillHints: const [AutofillHints.email],
                            autocorrect: false,
                            onFieldSubmitted: (_) => _onSubmit(),
                            style: AppTypography.style(
                              AppTextRole.input,
                              fontSize: 14,
                              color: context.colors.textPrimary,
                              height: 1.4,
                              letterSpacing: 0,
                            ),
                            validator: _validateEmail,
                            decoration: InputDecoration(
                              labelText: 'Email',
                              floatingLabelBehavior:
                                  FloatingLabelBehavior.always,
                              labelStyle: AppTypography.style(
                                AppTextRole.label,
                                fontSize: 14,
                                color: context.colors.textPrimary,
                                height: 1.4,
                                letterSpacing: 0,
                              ),
                              hintText: 'e.g. maya.santos@up.edu.ph',
                              hintStyle: AppTypography.style(
                                AppTextRole.placeholder,
                                fontSize: 14,
                                color: context.colors.textSecondary,
                                height: 1.4,
                                letterSpacing: 0,
                              ),
                              helperText: 'School or personal email',
                              helperMaxLines: 3,
                              helperStyle: AppTypography.style(
                                AppTextRole.caption,
                                fontSize: 12,
                                color: context.colors.textSupporting,
                                height: 1.4,
                                letterSpacing: 0,
                              ),
                              filled: true,
                              fillColor: context.adapt(Colors.white),
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 16,
                                vertical: 18,
                              ),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                                borderSide: BorderSide(
                                  color: context.adapt(Color(0xFFCDD5CF)),
                                ),
                              ),
                              enabledBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                                borderSide: BorderSide(
                                  color: context.adapt(Color(0xFFCDD5CF)),
                                ),
                              ),
                              focusedBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                                borderSide: BorderSide(
                                  color: context.colors.brand,
                                  width: 1.5,
                                ),
                              ),
                              errorBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                                borderSide: BorderSide(color: context.colors.error),
                              ),
                              focusedErrorBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                                borderSide: BorderSide(
                                  color: context.colors.error,
                                  width: 1.5,
                                ),
                              ),
                              errorStyle: AppTypography.style(
                                AppTextRole.caption,
                                fontSize: 12,
                                color: context.colors.error,
                                height: 1.4,
                                letterSpacing: 0,
                              ),
                              errorMaxLines: 3,
                            ),
                          ),
                          const SizedBox(height: 24),
                          ElevatedButton(
                            onPressed: _isLoading ? null : _onSubmit,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: context.colors.brand,
                              foregroundColor: context.adapt(Colors.white),
                              disabledBackgroundColor: _isLoading
                                  ? context.colors.brand
                                  : null,
                              elevation: 0,
                              minimumSize: const Size(double.infinity, 48),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 20,
                                vertical: 14,
                              ),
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
                                : Text(
                                    'Send reset code',
                                    textAlign: TextAlign.center,
                                    style: AppTypography.style(
                                      AppTextRole.button,
                                      fontSize: 14,
                                      color: context.adapt(Colors.white),
                                      height: 1.4,
                                      letterSpacing: 0,
                                    ),
                                  ),
                          ),

                          if (_linkSent) ...[
                            const SizedBox(height: 16),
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
                                  Icon(
                                    Icons.mark_email_read_rounded,
                                    color: context.colors.brand,
                                    size: 20,
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Text(
                                      'Recovery code requested. Please check your inbox and spam folder.',
                                      style: AppTypography.style(
                                        AppTextRole.caption,
                                        fontSize: 13,
                                        color: context.colors.textPrimary,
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
                          Wrap(
                            alignment: WrapAlignment.center,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Text(
                                'Remember your password?',
                                style: AppTypography.style(
                                  AppTextRole.body,
                                  fontSize: 13,
                                  color: context.colors.textSecondary,
                                  height: 1.4,
                                  letterSpacing: 0,
                                ),
                              ),
                              TextButton(
                                onPressed: () => context.go('/login'),
                                style: TextButton.styleFrom(
                                  minimumSize: const Size(44, 44),
                                  foregroundColor: context.colors.brand,
                                ),
                                child: Text(
                                  'Sign in',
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
                          const SizedBox(height: 24),

                          // Trust note (neutral; wraps rather than ellipsizing)
                          Center(
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 6,
                              ),
                              decoration: BoxDecoration(
                                color: context.colors.surfaceSubtle,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: context.colors.divider),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Padding(
                                    padding: EdgeInsets.only(top: 2),
                                    child: Icon(
                                      Icons.shield_outlined,
                                      size: 14,
                                      color: context.colors.textSupporting,
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  Flexible(
                                    child: Text(
                                      'We only use your email to send the reset link.',
                                      style: AppTypography.style(
                                        AppTextRole.caption,
                                        fontSize: 12,
                                        color: context.colors.textSupporting,
                                        height: 1.4,
                                        letterSpacing: 0,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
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
}
