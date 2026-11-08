// lib/features/auth/presentation/signup_screen.dart
//
// Account creation against Supabase. White canvas, login-style outlined
// floating-label fields, Philippine context (₱480M+ active grants,
// RA 10173 compliance, University/School & PH phone inputs).
//
// Preserves local validation, Supabase sign up flow, and test suite contracts.

import 'package:scholaris/shared/theme/app_typography.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:scholaris/app/confirmation_redirect.dart';
import 'package:scholaris/core/security/password_validator.dart';
import 'package:scholaris/core/security/captcha_challenge.dart';
import 'package:scholaris/shared/theme/app_motion.dart';
import 'package:scholaris/shared/theme/app_theme.dart';
import 'package:scholaris/shared/widgets/scholaris_logo.dart';
import 'package:scholaris/shared/widgets/success_overlay.dart';

final _emailPattern = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

class SignupScreen extends StatefulWidget {
  const SignupScreen({super.key, this.client});

  final GoTrueClient? client;

  @override
  State<SignupScreen> createState() => _SignupScreenState();
}

class _SignupScreenState extends State<SignupScreen> {
  final _formKey = GlobalKey<FormState>();
  final _fullNameController = TextEditingController();
  final _schoolController = TextEditingController();
  final _emailController = TextEditingController();
  final _phoneController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();

  bool _obscurePassword = true;
  bool _obscureConfirm = true;
  bool _isLoading = false;
  bool _agreedToPrivacy = true;

  GoTrueClient get _client => widget.client ?? Supabase.instance.client.auth;

  @override
  void dispose() {
    _fullNameController.dispose();
    _schoolController.dispose();
    _emailController.dispose();
    _phoneController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  int _calculatePasswordStrength(String password) =>
      PasswordValidator.strengthScore(password);

  Future<void> _onSignUp() async {
    if (!_formKey.currentState!.validate()) return;

    if (!_agreedToPrivacy) {
      ScaffoldMessenger.of(context).showSnackBar(
        _snackBar('Please agree to the Terms of Service & Privacy Policy.'),
      );
      return;
    }

    setState(() => _isLoading = true);
    try {
      final captcha = await acquireCaptcha(context);
      if (!mounted || !captcha.allowed) return;
      final metadata = <String, dynamic>{
        'full_name': _fullNameController.text.trim(),
        'role': 'student',
      };
      if (_schoolController.text.trim().isNotEmpty) {
        metadata['school'] = _schoolController.text.trim();
      }
      final phoneRaw = _phoneController.text.trim();
      if (phoneRaw.isNotEmpty) {
        final phoneDigits = phoneRaw.replaceAll(RegExp(r'\D'), '');
        String? formattedPhone;
        if (phoneDigits.length == 10 && phoneDigits.startsWith('9')) {
          formattedPhone = '+63$phoneDigits';
        } else if (phoneDigits.length == 11 && phoneDigits.startsWith('09')) {
          formattedPhone = '+63${phoneDigits.substring(1)}';
        } else if (phoneDigits.length == 12 && phoneDigits.startsWith('639')) {
          formattedPhone = '+$phoneDigits';
        }

        if (formattedPhone == null) {
          ScaffoldMessenger.of(context).showSnackBar(
            _snackBar('Enter a valid 10-digit mobile number or leave blank.'),
          );
          return;
        }
        metadata['phone'] = formattedPhone;
      }

      final response = await _client.signUp(
        email: _emailController.text.trim(),
        password: _passwordController.text,
        data: metadata,
        emailRedirectTo: emailConfirmationRedirect,
        captchaToken: captcha.token,
      );

      if (!mounted) return;

      await SuccessOverlay.show(
        context,
        title: 'Continue to email verification',
        subtitle: 'Use the code from your email to finish signing up.',
        pose: MascotPose.celebrating,
      );
      if (!mounted) return;

      if (response.session == null) {
        context.go(
          '/verify-email?email=${Uri.encodeQueryComponent(_emailController.text.trim())}',
        );
        return;
      }
      context.go(
        '/verify-email?email=${Uri.encodeQueryComponent(_emailController.text.trim())}',
      );
    } on AuthException catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(_snackBar(_friendlyError(error)));
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(_snackBar('Could not complete the security check. Please try again.'));
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  String _friendlyError(AuthException error) {
    if (error.message.contains('already registered') ||
        error.message.toLowerCase().contains('already exists')) {
      return 'An account with this email already exists. Please sign in instead.';
    }
    return error.message;
  }

  String? _validateFullName(String? value) {
    if (value == null || value.trim().isEmpty) return 'Enter your full name.';
    return null;
  }

  String? _validateEmail(String? value) {
    final email = value?.trim() ?? '';
    if (email.isEmpty) return 'Enter your email.';
    if (!_emailPattern.hasMatch(email)) return 'Enter a valid email address.';
    return null;
  }

  String? _validatePassword(String? value) =>
      PasswordValidator.validatePassword(value);

  String? _validateConfirmPassword(String? value) =>
      PasswordValidator.validateConfirmPassword(
        value,
        _passwordController.text,
      );

  Widget _requirementRow(String label, bool met) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Icon(
              met
                  ? Icons.check_circle_rounded
                  : Icons.radio_button_unchecked_rounded,
              size: 14,
              color: met ? context.colors.brand : context.colors.textSupporting,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              label,
              style: AppTypography.style(
                AppTextRole.caption,
                fontSize: 12,
                color: met ? context.colors.brand : context.colors.textSupporting,
                height: 1.4,
                letterSpacing: 0,
              ),
            ),
          ),
        ],
      ),
    );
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

  /// Strength color: neutral before input, amber while weak/fair, green when
  /// strong. Red is reserved for validation errors.
  Color _strengthColor(int score) {
    if (score <= 0) return context.colors.divider;
    if (score >= 3) return context.colors.brand;
    return context.adapt(_kStrengthAmber);
  }

  Widget _promoRow() {
    Widget item(
      IconData icon,
      String text, {
      AppTextRole role = AppTextRole.label,
    }) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16, color: context.colors.textSupporting),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              text,
              style: AppTypography.style(
                role,
                fontSize: 13,
                color: context.colors.textPrimary,
                height: 1.4,
                letterSpacing: 0,
              ),
            ),
          ),
        ],
      );
    }

    return Container(
      key: const ValueKey('signup-promo-row'),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: context.colors.surfaceSubtle,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: context.colors.divider),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 16,
            runSpacing: 8,
            children: [
              item(
                Icons.payments_outlined,
                '₱480M+ active grants',
                role: AppTextRole.metric,
              ),
              item(Icons.verified_outlined, 'Free forever for students'),
              item(Icons.check_circle_outline_rounded, '100% free'),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            'Vetted opportunities spanning Luzon, Visayas & Mindanao',
            style: AppTypography.style(
              AppTextRole.caption,
              fontSize: 12,
              color: context.colors.textSupporting,
              height: 1.4,
              letterSpacing: 0,
            ),
          ),
        ],
      ),
    );
  }

  Widget _footer() {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ElevatedButton(
          onPressed: _isLoading ? null : _onSignUp,
          style: ElevatedButton.styleFrom(
            backgroundColor: context.colors.brand,
            foregroundColor: context.adapt(Colors.white),
            disabledBackgroundColor: _isLoading ? context.colors.brand : null,
            elevation: 0,
            minimumSize: const Size(double.infinity, 48),
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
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
                  'Sign up',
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
        const SizedBox(height: 8),
        Wrap(
          alignment: WrapAlignment.center,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              'Already have an account?',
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
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final password = _passwordController.text;
    final passwordStrength = _calculatePasswordStrength(password);
    final passwordsMatch =
        password.isNotEmpty && password == _confirmPasswordController.text;
    final strengthColor = _strengthColor(passwordStrength);
    // At enlarged text the pinned footer would eat the viewport, so it joins
    // the scrolling content instead.
    final footerScrolls =
        MediaQuery.textScalerOf(context).scale(14) > 14 * 1.3;

    final form = Form(
      key: _formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Create your account',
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
            'Access thousands of verified scholarships across the Philippines tailored to your background.',
            style: AppTypography.style(
              AppTextRole.subtitle,
              fontSize: 14,
              color: context.colors.textSecondary,
              height: 1.45,
              letterSpacing: 0,
            ),
          ),
          const SizedBox(height: 24),
          _promoRow(),
          const SizedBox(height: 24),

          // TextFormField index 0
          _formTextField(
            controller: _fullNameController,
            label: 'Full name',
            hintText: 'e.g. Maya Santos Dela Cruz',
            helperText: 'As on your PSA birth certificate',
            textInputAction: TextInputAction.next,
            autofillHints: const [AutofillHints.name],
            validator: _validateFullName,
          ),
          const SizedBox(height: 24),

          // TextField (not a FormField; keeps FormField indices stable)
          _auxTextField(
            controller: _schoolController,
            label: 'University, college, or high school',
            hintText: 'e.g. UP Diliman, PUP, UST, DLSU, or high school',
            textInputAction: TextInputAction.next,
          ),
          const SizedBox(height: 24),

          // TextFormField index 1
          _formTextField(
            controller: _emailController,
            label: 'Email',
            hintText: 'e.g. maya.santos@up.edu.ph',
            helperText: 'School or personal email',
            keyboardType: TextInputType.emailAddress,
            textInputAction: TextInputAction.next,
            autofillHints: const [AutofillHints.email],
            validator: _validateEmail,
          ),
          const SizedBox(height: 24),

          // TextField
          _auxTextField(
            controller: _phoneController,
            label: 'Mobile number (optional)',
            hintText: '917 890 1234',
            prefixText: '+63 ',
            keyboardType: TextInputType.phone,
            textInputAction: TextInputAction.next,
          ),
          const SizedBox(height: 24),

          // TextFormField index 2
          _formTextField(
            controller: _passwordController,
            label: 'Password',
            hintText: 'Minimum 8 characters',
            obscureText: _obscurePassword,
            textInputAction: TextInputAction.next,
            autofillHints: const [AutofillHints.newPassword],
            onChanged: (_) => setState(() {}),
            validator: _validatePassword,
            suffixIcon: IconButton(
              tooltip: _obscurePassword ? 'Show password' : 'Hide password',
              icon: Icon(
                _obscurePassword
                    ? Icons.visibility_outlined
                    : Icons.visibility_off_outlined,
                color: context.colors.textSecondary,
                size: 20,
              ),
              onPressed: () =>
                  setState(() => _obscurePassword = !_obscurePassword),
            ),
          ),
          const SizedBox(height: 12),
          if (password.isNotEmpty) ...[
            Row(
              key: const ValueKey('signup-strength-meter'),
              children: [
                for (var i = 1; i <= 3; i++) ...[
                  if (i > 1) const SizedBox(width: 4),
                  Expanded(
                    child: Container(
                      height: 4,
                      decoration: BoxDecoration(
                        color: passwordStrength >= i
                            ? strengthColor
                            : context.colors.divider,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 8),
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              spacing: 8,
              runSpacing: 4,
              children: [
                Text(
                  'Password complexity',
                  style: AppTypography.style(
                    AppTextRole.label,
                    fontSize: 12,
                    color: context.colors.textSecondary,
                    height: 1.4,
                    letterSpacing: 0,
                  ),
                ),
                Text(
                  PasswordValidator.strengthLabel(passwordStrength),
                  style: AppTypography.style(
                    AppTextRole.label,
                    fontSize: 12,
                    color: passwordStrength >= 3 ? context.colors.brand : context.adapt(_kStrengthAmber),
                    height: 1.4,
                    letterSpacing: 0,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
          ],
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: context.colors.surfaceSubtle,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: context.colors.divider),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _requirementRow(
                  'At least 8 characters',
                  PasswordValidator.hasMinLength(password),
                ),
                _requirementRow(
                  'Uppercase & lowercase letters',
                  PasswordValidator.hasUppercase(password) &&
                      PasswordValidator.hasLowercase(password),
                ),
                _requirementRow(
                  'At least one number (0-9)',
                  PasswordValidator.hasDigit(password),
                ),
                _requirementRow(
                  'Special character (!@#\$%^&*)',
                  PasswordValidator.hasSpecialChar(password),
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),

          // TextFormField index 3
          _formTextField(
            controller: _confirmPasswordController,
            label: 'Confirm password',
            hintText: 'Re-enter your password',
            obscureText: _obscureConfirm,
            textInputAction: TextInputAction.done,
            autofillHints: const [AutofillHints.newPassword],
            onChanged: (_) => setState(() {}),
            onFieldSubmitted: (_) => _onSignUp(),
            validator: _validateConfirmPassword,
            suffixIcon: IconButton(
              tooltip: _obscureConfirm ? 'Show password' : 'Hide password',
              icon: Icon(
                _obscureConfirm
                    ? Icons.visibility_outlined
                    : Icons.visibility_off_outlined,
                color: context.colors.textSecondary,
                size: 20,
              ),
              onPressed: () =>
                  setState(() => _obscureConfirm = !_obscureConfirm),
            ),
          ),
          if (passwordsMatch) ...[
            const SizedBox(height: 8),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: EdgeInsets.only(top: 1),
                  child: Icon(
                    Icons.check_circle_rounded,
                    size: 14,
                    color: context.colors.brand,
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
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
          const SizedBox(height: 12),

          // RA 10173 consent: the whole row is one 44px+ tap target.
          MergeSemantics(
            child: InkWell(
              borderRadius: BorderRadius.circular(8),
              onTap: () =>
                  setState(() => _agreedToPrivacy = !_agreedToPrivacy),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 44),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(
                        width: 24,
                        height: 24,
                        child: Checkbox(
                          value: _agreedToPrivacy,
                          activeColor: context.colors.brand,
                          materialTapTargetSize:
                              MaterialTapTargetSize.shrinkWrap,
                          visualDensity: VisualDensity.compact,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(4),
                          ),
                          onChanged: (val) => setState(
                            () => _agreedToPrivacy = val ?? false,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          'I agree to the Terms of Service and Data Privacy Policy in accordance with the Philippine Data Privacy Act of 2012 (RA 10173).',
                          style: AppTypography.style(
                            AppTextRole.caption,
                            fontSize: 13,
                            color: context.colors.textSecondary,
                            height: 1.4,
                            letterSpacing: 0,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          if (footerScrolls) ...[
            const SizedBox(height: 24),
            _footer(),
          ],
        ],
      ),
    );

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
                    child: AutofillGroup(child: form),
                  ),
                ),
              ),
            ),
            if (!footerScrolls)
              Container(
                padding: const EdgeInsets.fromLTRB(24, 12, 24, 12),
                decoration: BoxDecoration(
                  color: context.adapt(Colors.white),
                  border: Border(top: BorderSide(color: context.colors.divider)),
                ),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 440),
                    child: _footer(),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  /// Login's outlined floating-label decoration, shared by every field.
  InputDecoration _fieldDecoration({
    required String label,
    required String hintText,
    String? helperText,
    String? prefixText,
    Widget? suffixIcon,
  }) => InputDecoration(
    labelText: label,
    floatingLabelBehavior: FloatingLabelBehavior.always,
    labelStyle: AppTypography.style(
      AppTextRole.label,
      fontSize: 14,
      color: context.colors.textPrimary,
      height: 1.4,
      letterSpacing: 0,
    ),
    hintText: hintText,
    hintStyle: AppTypography.style(
      AppTextRole.placeholder,
      fontSize: 14,
      color: context.colors.textSecondary,
      height: 1.4,
      letterSpacing: 0,
    ),
    helperText: helperText,
    helperMaxLines: 3,
    helperStyle: AppTypography.style(
      AppTextRole.caption,
      fontSize: 12,
      color: context.colors.textSupporting,
      height: 1.4,
      letterSpacing: 0,
    ),
    prefixText: prefixText,
    prefixStyle: AppTypography.style(
      AppTextRole.input,
      fontSize: 14,
      color: context.colors.textPrimary,
      height: 1.4,
      letterSpacing: 0,
    ),
    suffixIcon: suffixIcon,
    filled: true,
    fillColor: context.adapt(Colors.white),
    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: BorderSide(color: context.adapt(Color(0xFFCDD5CF))),
    ),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: BorderSide(color: context.adapt(Color(0xFFCDD5CF))),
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
    errorStyle: AppTypography.style(
      AppTextRole.caption,
      fontSize: 12,
      color: context.colors.error,
      height: 1.4,
      letterSpacing: 0,
    ),
    errorMaxLines: 3,
  );

  Widget _formTextField({
    required TextEditingController controller,
    required String label,
    required String hintText,
    required FormFieldValidator<String> validator,
    String? helperText,
    Widget? suffixIcon,
    bool obscureText = false,
    TextInputAction? textInputAction,
    TextInputType? keyboardType,
    Iterable<String>? autofillHints,
    void Function(String)? onChanged,
    void Function(String)? onFieldSubmitted,
  }) {
    return TextFormField(
      controller: controller,
      obscureText: obscureText,
      autocorrect: !obscureText,
      enableSuggestions: !obscureText,
      textInputAction: textInputAction,
      keyboardType: keyboardType,
      autofillHints: autofillHints,
      onChanged: onChanged,
      onFieldSubmitted: onFieldSubmitted,
      style: AppTypography.style(
        AppTextRole.input,
        fontSize: 14,
        color: context.colors.textPrimary,
        height: 1.4,
        letterSpacing: 0,
      ),
      validator: validator,
      decoration: _fieldDecoration(
        label: label,
        hintText: hintText,
        helperText: helperText,
        suffixIcon: suffixIcon,
      ),
    );
  }

  Widget _auxTextField({
    required TextEditingController controller,
    required String label,
    required String hintText,
    String? prefixText,
    TextInputAction? textInputAction,
    TextInputType? keyboardType,
  }) {
    return TextField(
      controller: controller,
      textInputAction: textInputAction,
      keyboardType: keyboardType,
      style: AppTypography.style(
        AppTextRole.input,
        fontSize: 14,
        color: context.colors.textPrimary,
        height: 1.4,
        letterSpacing: 0,
      ),
      decoration: _fieldDecoration(
        label: label,
        hintText: hintText,
        prefixText: prefixText,
      ),
    );
  }
}

const Color _kStrengthAmber = Color(0xFFB26B00);
