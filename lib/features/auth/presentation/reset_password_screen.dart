// lib/features/auth/presentation/reset_password_screen.dart
//
// Set-new-password screen shown after the user opens a password-recovery link.
// White canvas, sentence-case copy, a neutral verified-account row and
// guideline panel, and a neutral -> amber -> green strength meter.
//
// Preserves local validation, Supabase update user, and test suite contracts.

import 'package:scholaris/shared/theme/app_typography.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:scholaris/core/security/password_validator.dart';
import 'package:scholaris/shared/theme/app_motion.dart';
import 'package:scholaris/shared/theme/app_theme.dart';
import 'package:scholaris/shared/widgets/scholaris_logo.dart';
import 'package:scholaris/shared/widgets/success_overlay.dart';

class ResetPasswordScreen extends StatefulWidget {
  const ResetPasswordScreen({super.key});

  @override
  State<ResetPasswordScreen> createState() => _ResetPasswordScreenState();
}

class _ResetPasswordScreenState extends State<ResetPasswordScreen> {
  final _formKey = GlobalKey<FormState>();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();

  bool _obscurePassword = true;
  bool _obscureConfirm = true;
  bool _isLoading = false;

  @override
  void dispose() {
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  String get _userEmail {
    try {
      final email = Supabase.instance.client.auth.currentUser?.email;
      if (email != null && email.trim().isNotEmpty) {
        return email;
      }
      return 'your email';
    } catch (_) {
      return 'your email';
    }
  }

  int _calculateStrength(String pwd) => PasswordValidator.strengthScore(pwd);

  String _strengthLabel(int score) => PasswordValidator.strengthLabel(score);

  Future<void> _onSubmit() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isLoading = true);
    bool othersRevoked = true;
    try {
      await Supabase.instance.client.auth.updateUser(
        UserAttributes(password: _passwordController.text),
      );
      try {
        await Supabase.instance.client.auth.signOut(scope: SignOutScope.others);
      } catch (_) {
        // Non-fatal: session revocation failure does not invalidate local password update
        othersRevoked = false;
      }
      if (!mounted) return;

      await SuccessOverlay.show(
        context,
        title: 'Password reset',
        subtitle: 'Your new password is set. Please sign in with your new credentials.',
        pose: MascotPose.celebrating,
      );
      if (!mounted) return;
      if (!othersRevoked) {
        ScaffoldMessenger.of(context).showSnackBar(
          _snackBar(
            'Password reset successfully. Other active sessions could not be signed out; please verify other devices.',
          ),
        );
      }
    } on AuthException catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(_snackBar(_friendlyError(error)));
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        _snackBar(
          'Could not update your password. Check your connection and try again.',
        ),
      );
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  String _friendlyError(AuthException error) {
    if (error.message.contains('Password should be')) {
      return 'Password must be at least 8 characters.';
    }
    return error.message;
  }

  String? _validatePassword(String? value) =>
      PasswordValidator.validatePassword(
        value,
        emptyMessage: 'Enter a new password.',
      );

  String? _validateConfirmPassword(String? value) =>
      PasswordValidator.validateConfirmPassword(
        value,
        _passwordController.text,
        emptyMessage: 'Confirm your new password.',
      );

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
    final userEmail = _userEmail;
    final pwd = _passwordController.text;
    final confirmPwd = _confirmPasswordController.text;
    final strength = _calculateStrength(pwd);

    final hasMinLength = PasswordValidator.hasMinLength(pwd);
    final hasUppercase = PasswordValidator.hasUppercase(pwd);
    final hasLowercase = PasswordValidator.hasLowercase(pwd);
    final hasNumber = PasswordValidator.hasDigit(pwd);
    final hasSpecial = PasswordValidator.hasSpecialChar(pwd);
    final passwordsMatch = pwd.isNotEmpty && pwd == confirmPwd;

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
                    tooltip: 'Go back',
                    onPressed: () {
                      if (Navigator.of(context).canPop()) {
                        Navigator.of(context).pop();
                      } else {
                        try {
                          Supabase.instance.client.auth.signOut();
                        } catch (_) {}
                      }
                    },
                  ),
                  const SizedBox(width: 4),
                  // Dead help button and decorative avatar removed (hidden
                  // dead features); the shared compact logo matches login.
                  const Flexible(child: ScholarisLogo(compact: true)),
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
                    child: Form(
                      key: _formKey,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          // Heading: Create new password
                          Text(
                            'Create new password',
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
                            'Your identity has been verified via the security link. Please choose a strong new password for your Scholaris account.',
                            style: AppTypography.style(
                              AppTextRole.subtitle,
                              fontSize: 14,
                              color: context.colors.textSecondary,
                              height: 1.45,
                              letterSpacing: 0,
                            ),
                          ),
                          const SizedBox(height: 24),

                          // Verified account row (neutral; email wraps)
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
                                  padding: EdgeInsets.only(top: 2),
                                  child: Icon(
                                    Icons.verified_rounded,
                                    color: context.colors.brand,
                                    size: 20,
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'Verified account',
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
                                        userEmail,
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
                              ],
                            ),
                          ),
                          const SizedBox(height: 24),

                          // Field 0: New password
                          Wrap(
                            alignment: WrapAlignment.spaceBetween,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            spacing: 8,
                            runSpacing: 4,
                            children: [
                              Text(
                                'New password',
                                style: AppTypography.style(
                                  AppTextRole.label,
                                  fontSize: 13,
                                  color: context.colors.textPrimary,
                                  height: 1.4,
                                  letterSpacing: 0,
                                ),
                              ),
                              if (pwd.isNotEmpty)
                                Text(
                                  _strengthLabel(strength),
                                  style: AppTypography.style(
                                    AppTextRole.label,
                                    fontSize: 12,
                                    color: strength >= 3
                                        ? context.colors.brand
                                        : context.adapt(_kStrengthAmber),
                                    height: 1.4,
                                    letterSpacing: 0,
                                  ),
                                ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          _textField(
                            controller: _passwordController,
                            hintText: 'Enter new secure password',
                            prefixIcon: Icons.lock_outline_rounded,
                            obscureText: _obscurePassword,
                            textInputAction: TextInputAction.next,
                            onChanged: (_) => setState(() {}),
                            validator: _validatePassword,
                            suffixIcon: IconButton(
                              icon: Icon(
                                _obscurePassword
                                    ? Icons.visibility_off
                                    : Icons.visibility,
                                color: context.colors.textSecondary,
                                size: 20,
                              ),
                              onPressed: () => setState(
                                () => _obscurePassword = !_obscurePassword,
                              ),
                            ),
                          ),
                          const SizedBox(height: 6),

                          // Segmented strength meter: neutral before input,
                          // amber while weak/fair, green when strong.
                          Row(
                            children: [
                              for (var i = 1; i <= 3; i++) ...[
                                if (i > 1) const SizedBox(width: 4),
                                Expanded(
                                  child: Container(
                                    height: 4,
                                    decoration: BoxDecoration(
                                      color: strength >= i
                                          ? (strength >= 3
                                                ? context.colors.brand
                                                : context.adapt(_kStrengthAmber))
                                          : context.colors.divider,
                                      borderRadius: BorderRadius.circular(2),
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                          const SizedBox(height: 12),

                          // Security guidelines checklist
                          Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: context.colors.surfaceSubtle,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: context.colors.divider),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Security guidelines',
                                  style: AppTypography.style(
                                    AppTextRole.sectionTitle,
                                    fontSize: 13,
                                    color: context.colors.textPrimary,
                                    letterSpacing: 0,
                                    height: 1.4,
                                  ),
                                ),
                                const SizedBox(height: 8),
                                _guidelineRow(
                                  'At least 8 characters long',
                                  hasMinLength,
                                ),
                                const SizedBox(height: 6),
                                _guidelineRow(
                                  'Uppercase & lowercase letters',
                                  hasUppercase && hasLowercase,
                                ),
                                const SizedBox(height: 6),
                                _guidelineRow(
                                  'Includes at least one number (0-9)',
                                  hasNumber,
                                ),
                                const SizedBox(height: 6),
                                _guidelineRow(
                                  'Special character (!@#\$%^&*)',
                                  hasSpecial,
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 24),

                          // Field 1: Confirm new password
                          Wrap(
                            alignment: WrapAlignment.spaceBetween,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            spacing: 8,
                            runSpacing: 4,
                            children: [
                              Text(
                                'Confirm new password',
                                style: AppTypography.style(
                                  AppTextRole.label,
                                  fontSize: 13,
                                  color: context.colors.textPrimary,
                                  height: 1.4,
                                  letterSpacing: 0,
                                ),
                              ),
                              if (passwordsMatch)
                                Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      Icons.check_circle_rounded,
                                      size: 14,
                                      color: context.colors.brand,
                                    ),
                                    const SizedBox(width: 4),
                                    Flexible(
                                      child: Text(
                                        'Passwords match',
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
                            ],
                          ),
                          const SizedBox(height: 6),
                          _textField(
                            controller: _confirmPasswordController,
                            hintText: 'Re-enter new secure password',
                            prefixIcon: Icons.lock_clock_outlined,
                            obscureText: _obscureConfirm,
                            textInputAction: TextInputAction.done,
                            onChanged: (_) => setState(() {}),
                            onFieldSubmitted: (_) => _onSubmit(),
                            validator: _validateConfirmPassword,
                            suffixIcon: IconButton(
                              icon: Icon(
                                _obscureConfirm
                                    ? Icons.visibility_off
                                    : Icons.visibility,
                                color: context.colors.textSecondary,
                                size: 20,
                              ),
                              onPressed: () => setState(
                                () => _obscureConfirm = !_obscureConfirm,
                              ),
                            ),
                          ),
                          const SizedBox(height: 24),

                          // Submit CTA button: Reset password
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
                                    'Reset password',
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
                          const SizedBox(height: 12),

                          // Cancel and back to sign in
                          Center(
                            child: TextButton(
                              onPressed: () {
                                try {
                                  Supabase.instance.client.auth.signOut();
                                } catch (_) {}
                                if (Navigator.of(context).canPop()) {
                                  Navigator.of(context).pop();
                                }
                              },
                              style: TextButton.styleFrom(
                                minimumSize: const Size(44, 44),
                                foregroundColor: context.colors.textSecondary,
                              ),
                              child: Text(
                                'Cancel and back to sign in',
                                textAlign: TextAlign.center,
                                style: AppTypography.style(
                                  AppTextRole.button,
                                  fontSize: 13,
                                  height: 1.4,
                                  letterSpacing: 0,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 12),

                          // Security revocation notice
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
                                    Icons.security_update_good_rounded,
                                    size: 16,
                                    color: context.colors.textSupporting,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    'This action attempts to sign out active sessions on other devices for your security. Existing sessions remain valid until their token expires.',
                                    style: AppTypography.style(
                                      AppTextRole.caption,
                                      fontSize: 12,
                                      color: context.colors.textSecondary,
                                      height: 1.4,
                                      letterSpacing: 0,
                                    ),
                                  ),
                                ),
                              ],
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

  Widget _guidelineRow(String text, bool met) {
    return Row(
      children: [
        Container(
          width: 16,
          height: 16,
          decoration: BoxDecoration(
            color: met ? context.colors.brandSoft : context.colors.divider,
            shape: BoxShape.circle,
          ),
          child: Icon(
            met ? Icons.check_rounded : Icons.remove_rounded,
            size: 11,
            color: met ? context.colors.brand : context.colors.textSupporting,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            text,
            style: AppTypography.style(
              AppTextRole.body,
              fontSize: 12,
              color: met ? context.colors.brand : context.colors.textSecondary,
              height: 1.4,
              letterSpacing: 0,
            ),
          ),
        ),
      ],
    );
  }

  Widget _textField({
    required TextEditingController controller,
    required String hintText,
    required FormFieldValidator<String> validator,
    IconData? prefixIcon,
    Widget? suffixIcon,
    bool obscureText = false,
    TextInputAction? textInputAction,
    TextInputType? keyboardType,
    void Function(String)? onChanged,
    void Function(String)? onFieldSubmitted,
  }) {
    return TextFormField(
      controller: controller,
      obscureText: obscureText,
      textInputAction: textInputAction,
      keyboardType: keyboardType,
      onChanged: onChanged,
      onFieldSubmitted: onFieldSubmitted,
      style: AppTypography.style(
        AppTextRole.input,
        fontSize: 13,
        color: context.colors.textPrimary,
        height: 1.4,
        letterSpacing: 0,
      ),
      validator: validator,
      decoration: InputDecoration(
        hintText: hintText,
        hintStyle: AppTypography.style(
          AppTextRole.placeholder,
          fontSize: 13,
          color: context.colors.textSecondary,
          height: 1.4,
          letterSpacing: 0,
        ),
        prefixIcon: prefixIcon != null
            ? Icon(prefixIcon, size: 20, color: context.colors.textSecondary)
            : null,
        suffixIcon: suffixIcon,
        filled: true,
        fillColor: context.adapt(Colors.white),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 12,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: context.colors.cardBorder),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: context.colors.cardBorder),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: context.colors.brand, width: 1.5),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: context.colors.error),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: context.colors.error, width: 1.5),
        ),
      ),
    );
  }
}

const Color _kStrengthAmber = Color(0xFFB26B00);
