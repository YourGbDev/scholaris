// lib/features/account/presentation/account_settings_screen.dart
//
// Self-service account & app settings screen migrated to 100% Stitch V2 visual,
// structural, and literal fidelity:
// `design-reference/stitch_scholaris_mobile_app/scholaris_account_app_settings/code.html`
//
// Sections:
//   1. Account & security — email, verification badge, collapsible re-auth
//      password change form, phone SMS alerts (hidden), and SUC SSO status.
//   2. Notification preferences — deadline, match, status, digest and email
//      toggles (hidden until a channel delivers).
//   3. Privacy & data shield — data usage banner and privacy policy.
//   4. Support & about — tour replay and app build details.
//   5. Account actions & trust footer — quiet sign out, deactivation, and
//      security facts.
//
// Owner-approved November 9, 2026: rows whose only action was a snackbar
// promising something that never happens (emailed data export, advisor live
// chat, third-party permissions) stay hidden until the feature is real.
//
// November 10, 2026: the notification toggles and the phone/SMS row only
// saved a local preference; no push, SMS, digest or email channel delivers
// yet. They stay hidden until [kNotificationChannelsLive] is turned on with
// a real channel behind it.

import 'package:scholaris/shared/theme/app_typography.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:scholaris/core/security/password_validator.dart';
import 'package:scholaris/core/security/captcha_challenge.dart';
import 'package:scholaris/features/account/providers/account_provider.dart';
import 'package:scholaris/features/account/presentation/change_email_dialog.dart';
import 'package:scholaris/features/account/repositories/account_repository.dart';
import 'package:scholaris/features/auth/controllers/auth_controller.dart';
import 'package:scholaris/shared/theme/app_theme.dart';
import 'package:scholaris/shared/theme/appearance_provider.dart';

import '../../home/presentation/widgets/student_app_tour.dart';

import 'package:scholaris/shared/widgets/logout_confirmation_dialog.dart';
import 'package:scholaris/shared/widgets/responsive_container.dart';
import 'package:scholaris/shared/widgets/success_overlay.dart';

/// Whether notification channels (push, SMS, digest, email) actually deliver.
const bool kNotificationChannelsLive = false;

class AccountSettingsScreen extends ConsumerStatefulWidget {
  const AccountSettingsScreen({
    super.key,
    this.showNotificationChannels = kNotificationChannelsLive,
  });

  /// Tests flip this to cover the toggles; production follows the flag.
  @visibleForTesting
  final bool showNotificationChannels;

  @override
  ConsumerState<AccountSettingsScreen> createState() =>
      _AccountSettingsScreenState();
}

class _AccountSettingsScreenState extends ConsumerState<AccountSettingsScreen> {
  final _formKey = GlobalKey<FormState>();
  final _currentPasswordController = TextEditingController();
  final _newPasswordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();

  bool _obscureCurrent = true;
  bool _obscureNew = true;
  bool _obscureConfirm = true;

  bool _passwordExpanded = false;
  bool _isSubmitting = false;
  bool _isResending = false;
  bool _passwordChanged = false;
  String? _passwordError;
  String? _resendError;
  String? _resendSuccess;

  // Notification toggle states
  bool _alertDeadline = true;
  bool _alertMatches = true;
  bool _alertStatus = true;
  bool _alertWeeklyDigest = false;
  bool _alertEmail = true;

  @override
  void initState() {
    super.initState();
    _loadNotificationPreferences();
  }

  Future<void> _loadNotificationPreferences() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final userId = ref.read(currentUserIdProvider) ?? 'anon';
      if (!mounted) return;
      setState(() {
        _alertDeadline = prefs.getBool('pref_alert_deadline_$userId') ?? true;
        _alertMatches = prefs.getBool('pref_alert_matches_$userId') ?? true;
        _alertStatus = prefs.getBool('pref_alert_status_$userId') ?? true;
        _alertWeeklyDigest =
            prefs.getBool('pref_alert_weekly_$userId') ?? false;
        _alertEmail = prefs.getBool('pref_alert_email_$userId') ?? true;
      });
    } catch (_) {}
  }

  Future<void> _savePreference(String key, bool value) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final userId = ref.read(currentUserIdProvider) ?? 'anon';
      await prefs.setBool('pref_${key}_$userId', value);
    } catch (_) {}
  }

  @override
  void dispose() {
    _currentPasswordController.dispose();
    _newPasswordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  // --- Verification resend --------------------------------------------------

  Future<void> _onResend() async {
    if (_isResending) return;
    setState(() {
      _isResending = true;
      _resendError = null;
      _resendSuccess = null;
    });
    try {
      final captcha = await acquireCaptcha(context);
      if (!mounted || !captcha.allowed) return;
      await ref
          .read(accountRepositoryProvider)
          .resendVerificationEmail(captchaToken: captcha.token);
      if (!mounted) return;
      setState(
        () => _resendSuccess =
            'Verification email sent. '
            'Check your inbox.',
      );
    } on AccountNotAuthenticatedException {
      if (!mounted) return;
      setState(
        () => _resendError = 'You must be signed in to resend the email.',
      );
    } on AuthException catch (error) {
      if (!mounted) return;
      setState(() => _resendError = _friendlyAuthError(error));
    } catch (_) {
      if (!mounted) return;
      setState(
        () => _resendError = 'We couldn\'t resend the email. Please try again.',
      );
    } finally {
      if (mounted) setState(() => _isResending = false);
    }
  }

  // --- Password change ------------------------------------------------------

  Future<void> _onChangePassword() async {
    if (_isSubmitting) return;
    setState(() {
      _passwordError = null;
      _passwordChanged = false;
    });
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isSubmitting = true);
    try {
      final captcha = await acquireCaptcha(context);
      if (!mounted) return;
      if (!captcha.allowed) {
        setState(() => _isSubmitting = false);
        return;
      }
      final othersRevoked = await ref
          .read(accountRepositoryProvider)
          .changePassword(
            currentPassword: _currentPasswordController.text,
            newPassword: _newPasswordController.text,
            captchaToken: captcha.token,
          );
      if (!mounted) return;
      setState(() {
        _isSubmitting = false;
        _passwordChanged = true;
        // Clear sensitive fields
        _currentPasswordController.clear();
        _newPasswordController.clear();
        _confirmPasswordController.clear();
      });
      await SuccessOverlay.show(
        context,
        title: 'Password changed successfully',
        subtitle: 'Your account credentials have been updated securely.',
        pose: MascotPose.celebrating,
      );
      if (!mounted) return;
      if (!othersRevoked) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Password changed successfully. Other active sessions could not be verified signed out.',
            ),
            duration: Duration(seconds: 4),
          ),
        );
      }
    } on AccountNotAuthenticatedException {
      if (!mounted) return;
      setState(() {
        _isSubmitting = false;
        _passwordError = 'You must be signed in to change your password.';
      });
    } on AccountSessionChangedException {
      if (!mounted) return;
      setState(() {
        _isSubmitting = false;
        _passwordError = 'Your session changed. Please sign in and try again.';
      });
    } on AuthException catch (error) {
      if (!mounted) return;
      setState(() {
        _isSubmitting = false;
        _passwordError = _friendlyAuthError(error);
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isSubmitting = false;
        _passwordError = 'Failed to change your password. Please try again.';
      });
    }
  }

  String _friendlyAuthError(AuthException error) {
    final message = error.message.toLowerCase();
    if (message.contains('invalid login credentials')) {
      return 'Current password is incorrect.';
    }
    if (message.contains('rate limit')) {
      return 'Too many requests. Please wait a moment and try again.';
    }
    if (message.contains('password should be') ||
        message.contains('at least 6')) {
      return 'Password must be at least 6 characters.';
    }
    if (message.contains('not found') || message.contains('no user')) {
      return 'We couldn\'t find your account.';
    }
    return 'We couldn\'t complete that. Please try again.';
  }

  String? _validateCurrentPassword(String? value) {
    if (value == null || value.isEmpty) return 'Enter your current password.';
    return null;
  }

  String? _validateNewPassword(String? value) {
    if (value != null &&
        value.isNotEmpty &&
        value == _currentPasswordController.text) {
      return 'New password must be different from your current password.';
    }
    return PasswordValidator.validatePassword(
      value,
      emptyMessage: 'Enter a new password.',
    );
  }

  String? _validateConfirmPassword(String? value) {
    if (value == null || value.isEmpty) return 'Confirm your new password.';
    if (value != _newPasswordController.text) {
      return 'Passwords do not match.';
    }
    return null;
  }

  // --- Build ----------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final email = ref.watch(currentUserEmailProvider);
    final emailConfirmed = ref.watch(emailConfirmedProvider);

    return Scaffold(
      backgroundColor: context.colors.canvas,
      appBar: AppBar(
        backgroundColor: context.colors.surface,
        elevation: 0.5,
        centerTitle: true,
        leading: BackButton(color: context.colors.textPrimary),
        title: Text(
          'Account settings',
          style: AppTypography.style(
            AppTextRole.screenTitle,
            fontSize: 17,
            color: context.colors.textPrimary,
            height: 1.25,
            letterSpacing: -0.15,
          ),
        ),
        actions: [
          IconButton(
            icon: Icon(
              Icons.help_outline_rounded,
              color: context.colors.textSecondary,
              size: 22,
            ),
            tooltip: 'Help and support',
            onPressed: () {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text(
                    'Scholaris Support: support@scholaris.ph • Mon-Fri 8AM-5PM PHT',
                  ),
                  duration: Duration(seconds: 3),
                ),
              );
            },
          ),
        ],
      ),
      body: ResponsiveContainer(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 36),
          children: [
            // Group 1: Account & Security
            _buildAccountAndSecuritySection(email, emailConfirmed),
            const SizedBox(height: 24),

            // Appearance (only while dark mode is offered in this build)
            if (ref.watch(darkModeAvailableProvider)) ...[
              _buildAppearanceSection(),
              const SizedBox(height: 24),
            ],

            // Group 2: Notification Preferences (hidden until a channel delivers)
            if (widget.showNotificationChannels) ...[
              _buildNotificationPreferencesSection(),
              const SizedBox(height: 24),
            ],

            // Group 3: Privacy & Data Protection
            _buildPrivacyDataShieldSection(),
            const SizedBox(height: 24),

            // Group 4: Support & About
            _buildSupportAndAboutSection(),
            const SizedBox(height: 24),

            // Group 5: Bottom Account Actions & Security Footer
            _buildBottomAccountActionsSection(),
          ],
        ),
      ),
    );
  }

  // --- Shared section title -------------------------------------------------

  /// Sentence-case charcoal section title used by every settings group.
  Widget _sectionTitle(String title, {Widget? trailing}) {
    final text = Text(
      title,
      style: AppTypography.style(
        AppTextRole.sectionTitle,
        fontSize: 15,
        color: context.colors.textPrimary,
        height: 1.3,
        letterSpacing: 0,
      ),
    );
    if (trailing == null) return text;
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [text, trailing],
    );
  }

  // --- Group 1: Account & Security ------------------------------------------

  Widget _buildAccountAndSecuritySection(String? email, bool emailConfirmed) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _sectionTitle(
          'Account & security',
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.verified_user_outlined,
                size: 14,
                color: context.colors.textSecondary,
              ),
              const SizedBox(width: 4),
              Text(
                'Secured',
                style: AppTypography.style(
                  AppTextRole.badge,
                  fontSize: 12,
                  color: context.colors.textSecondary,
                  height: 1.25,
                  letterSpacing: 0,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        Container(
          decoration: context.colors.cardDecoration,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Email Row
              _buildEmailRow(email, emailConfirmed),
              Divider(height: 1, color: context.colors.divider),

              // Change Password Card
              _buildChangePasswordSection(),
              Divider(height: 1, color: context.colors.divider),

              // Phone Number Row (hard-coded number, no SMS yet)
              if (widget.showNotificationChannels) ...[
                _buildPhoneRow(),
                Divider(height: 1, color: context.colors.divider),
              ],

              // SUC Integration Row
              _buildSucIntegrationRow(),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildEmailRow(String? email, bool emailConfirmed) {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(
                child: Text(
                  'Email address',
                  style: AppTypography.style(
                    AppTextRole.label,
                    fontSize: 12,
                    color: context.colors.textSecondary,
                    height: 1.4,
                    letterSpacing: 0,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: emailConfirmed ? context.colors.brandSoft : context.colors.goldSurface,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  emailConfirmed ? 'Verified' : 'Not verified',
                  style: AppTypography.style(
                    AppTextRole.badge,
                    fontSize: 12,
                    color: emailConfirmed
                        ? context.colors.brandSoftInk
                        : context.colors.goldInk,
                    height: 1.25,
                    letterSpacing: 0,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            email ?? 'Unknown',
            style: AppTypography.style(
              AppTextRole.bodyEmphasis,
              fontSize: 15,
              color: context.colors.textPrimary,
              height: 1.25,
              letterSpacing: 0,
            ),
            // Long addresses wrap instead of being cut off.
            softWrap: true,
          ),
          if (email != null && email.isNotEmpty)
            TextButton(
              onPressed: () => showDialog<void>(
                context: context,
                builder: (_) => ChangeEmailDialog(currentEmail: email),
              ),
              child: const Text('Change email'),
            ),
          if (!emailConfirmed) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                Flexible(
                  child: OutlinedButton(
                    onPressed: _isResending || email == null || email.isEmpty
                        ? null
                        : _onResend,
                    style: OutlinedButton.styleFrom(
                      side: BorderSide(color: context.colors.brand),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 6,
                      ),
                      minimumSize: const Size(44, 44),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                    child: Text(
                      _isResending ? 'Sending…' : 'Resend verification email',
                      style: AppTypography.style(
                        AppTextRole.button,
                        fontSize: 12,
                        color: context.colors.brand,
                        height: 1.25,
                        letterSpacing: 0,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            if (_resendSuccess != null) ...[
              const SizedBox(height: 6),
              Text(
                _resendSuccess!,
                style: AppTypography.style(
                  AppTextRole.caption,
                  fontSize: 12,
                  color: context.colors.brand,
                  height: 1.4,
                  letterSpacing: 0,
                ),
              ),
            ],
            if (_resendError != null) ...[
              const SizedBox(height: 6),
              Text(
                _resendError!,
                style: AppTypography.style(
                  AppTextRole.caption,
                  fontSize: 12,
                  color: context.colors.error,
                  height: 1.4,
                  letterSpacing: 0,
                ),
              ),
            ],
          ],
        ],
      ),
    );
  }

  Widget _buildChangePasswordSection() {
    final header = Semantics(
      button: true,
      expanded: _passwordExpanded,
      child: InkWell(
        key: const ValueKey('settings-change-password-toggle'),
        onTap: () => setState(() => _passwordExpanded = !_passwordExpanded),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 44),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Icon(
                  Icons.lock_outline_rounded,
                  size: 20,
                  color: context.colors.textSecondary,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Change password',
                        style: AppTypography.style(
                          AppTextRole.navigation,
                          fontSize: 13,
                          color: context.colors.textPrimary,
                          height: 1.25,
                          letterSpacing: 0,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Confirm your current password to set a new one.',
                        style: AppTypography.style(
                          AppTextRole.subtitle,
                          fontSize: 12,
                          color: context.colors.textSecondary,
                          height: 1.4,
                          letterSpacing: 0,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                AnimatedRotation(
                  turns: _passwordExpanded ? 0.5 : 0,
                  duration: const Duration(milliseconds: 200),
                  child: Icon(
                    Icons.expand_more_rounded,
                    size: 20,
                    color: context.colors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (!_passwordExpanded) return header;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        header,
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: _buildChangePasswordForm(),
        ),
      ],
    );
  }

  Widget _buildChangePasswordForm() {
    return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Use at least 8 characters, including uppercase, lowercase, a number, and a special character.',
            style: AppTypography.style(
              AppTextRole.caption,
              fontSize: 12,
              color: context.colors.textSecondary,
              height: 1.4,
              letterSpacing: 0,
            ),
          ),
          const SizedBox(height: 14),

          Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _passwordInputField(
                  controller: _currentPasswordController,
                  label: 'Current password',
                  obscure: _obscureCurrent,
                  onToggle: () =>
                      setState(() => _obscureCurrent = !_obscureCurrent),
                  validator: _validateCurrentPassword,
                ),
                const SizedBox(height: 12),

                _passwordInputField(
                  controller: _newPasswordController,
                  label: 'New password',
                  obscure: _obscureNew,
                  onToggle: () => setState(() => _obscureNew = !_obscureNew),
                  validator: _validateNewPassword,
                ),
                const SizedBox(height: 12),

                _passwordInputField(
                  controller: _confirmPasswordController,
                  label: 'Confirm new password',
                  obscure: _obscureConfirm,
                  onToggle: () =>
                      setState(() => _obscureConfirm = !_obscureConfirm),
                  validator: _validateConfirmPassword,
                ),

                if (_passwordError != null) ...[
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: context.colors.errorSoft,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: context.colors.error.withValues(alpha: 0.3)),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.error_outline_rounded,
                          size: 16,
                          color: context.colors.error,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            _passwordError!,
                            style: AppTypography.style(
                              AppTextRole.caption,
                              fontSize: 12,
                              color: context.colors.error,
                              height: 1.4,
                              letterSpacing: 0,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],

                if (_passwordChanged) ...[
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: context.colors.surfaceSubtle,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: context.colors.brand.withValues(alpha: 0.3),
                      ),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.check_circle_rounded,
                          size: 16,
                          color: context.colors.brand,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Password updated successfully.',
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
                const SizedBox(height: 14),

                ElevatedButton(
                  onPressed: _isSubmitting ? null : _onChangePassword,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: context.colors.brandFill,
                    foregroundColor: context.colors.onBrand,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: _isSubmitting
                      ? SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: context.colors.onBrand,
                          ),
                        )
                      : Text(
                          'Update password',
                          style: AppTypography.style(
                            AppTextRole.button,
                            fontSize: 13,
                            color: context.colors.onBrand,
                            height: 1.25,
                            letterSpacing: 0,
                          ),
                        ),
                ),
              ],
            ),
          ),
        ],
    );
  }

  Widget _passwordInputField({
    required TextEditingController controller,
    required String label,
    required bool obscure,
    required VoidCallback onToggle,
    required FormFieldValidator<String> validator,
  }) {
    return TextFormField(
      controller: controller,
      obscureText: obscure,
      validator: validator,
      style: AppTypography.style(
        AppTextRole.input,
        fontSize: 13,
        color: context.colors.textPrimary,
        height: 1.4,
        letterSpacing: 0,
      ),
      decoration: InputDecoration(
        labelText: label,
        labelStyle: AppTypography.style(
          AppTextRole.label,
          color: context.colors.textSecondary,
          fontSize: 13,
          height: 1.4,
          letterSpacing: 0,
        ),
        prefixIcon: Icon(
          Icons.lock_outline_rounded,
          size: 18,
          color: context.colors.textSecondary,
        ),
        suffixIcon: IconButton(
          icon: Icon(
            obscure ? Icons.visibility_off_outlined : Icons.visibility_outlined,
            size: 18,
            color: context.colors.textSecondary,
          ),
          onPressed: onToggle,
        ),
        filled: true,
        fillColor: context.colors.surfaceSubtle,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 10,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: context.colors.divider),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: context.colors.divider),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: context.colors.brand, width: 1.5),
        ),
      ),
    );
  }

  Widget _buildPhoneRow() {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Phone number',
                  style: AppTypography.style(
                    AppTextRole.label,
                    fontSize: 12,
                    color: context.colors.textSecondary,
                    height: 1.4,
                    letterSpacing: 0,
                  ),
                ),
                const SizedBox(height: 2),
                Wrap(
                  spacing: 6,
                  runSpacing: 2,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      '+63 917 ••• •421',
                      style: AppTypography.style(
                        AppTextRole.bodyEmphasis,
                        fontSize: 13,
                        color: context.colors.textPrimary,
                        height: 1.25,
                        letterSpacing: 0,
                      ),
                    ),
                    Text(
                      '•',
                      style: AppTypography.style(
                        AppTextRole.caption,
                        color: context.colors.textSecondary,
                        height: 1.4,
                        letterSpacing: 0,
                      ),
                    ),
                    Text(
                      'SMS alerts active',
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
              ],
            ),
          ),
          // No chevron: this row has no action.
        ],
      ),
    );
  }

  Widget _buildSucIntegrationRow() {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Academic institution SSO',
                  style: AppTypography.style(
                    AppTextRole.label,
                    fontSize: 12,
                    color: context.colors.textSecondary,
                    height: 1.4,
                    letterSpacing: 0,
                  ),
                ),
                const SizedBox(height: 2),
                Row(
                  children: [
                    Container(
                      width: 7,
                      height: 7,
                      decoration: BoxDecoration(
                        color: context.colors.textSupporting,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        'Not connected • Coming soon',
                        style: AppTypography.style(
                          AppTextRole.bodyEmphasis,
                          fontSize: 13,
                          color: context.colors.textPrimary,
                          height: 1.25,
                          letterSpacing: 0,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  'University record sync is not available yet.',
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
          IconButton(
            tooltip: 'University record sync information',
            icon: Icon(
              Icons.sync_rounded,
              color: context.colors.textSecondary,
              size: 20,
            ),
            onPressed: () {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text('University record sync is not available yet.'),
                  duration: Duration(seconds: 2),
                ),
              );
            },
          ),
        ],
      ),
    );
  }

  // --- Group 2: Notification Preferences ------------------------------------

  Widget _buildAppearanceSection() {
    final mode = ref.watch(appearanceModeProvider);
    const options = [
      (ThemeMode.system, 'System', 'Match your device setting'),
      (ThemeMode.light, 'Light', null),
      (ThemeMode.dark, 'Dark', null),
    ];
    return Column(
      key: const ValueKey('settings-appearance'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _sectionTitle('Appearance'),
        const SizedBox(height: 12),
        Container(
          decoration: context.colors.cardDecoration,
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              for (final (i, (value, label, hint)) in options.indexed) ...[
                if (i > 0) Divider(height: 1, color: context.colors.divider),
                Semantics(
                  selected: mode == value,
                  inMutuallyExclusiveGroup: true,
                  child: InkWell(
                    key: ValueKey('appearance-${value.name}'),
                    onTap: () => ref
                        .read(appearanceModeProvider.notifier)
                        .select(value),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 14,
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  label,
                                  style: AppTypography.style(
                                    AppTextRole.bodyEmphasis,
                                    fontSize: 14,
                                    height: 1.3,
                                    color: context.colors.textPrimary,
                                  ),
                                ),
                                if (hint != null) ...[
                                  const SizedBox(height: 2),
                                  Text(
                                    hint,
                                    style: AppTypography.style(
                                      AppTextRole.caption,
                                      fontSize: 12,
                                      height: 1.4,
                                      color: context.colors.textSecondary,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                          const SizedBox(width: 12),
                          Icon(
                            mode == value
                                ? Icons.check_circle_rounded
                                : Icons.circle_outlined,
                            size: 22,
                            color: mode == value
                                ? context.colors.brand
                                : context.colors.textSupporting,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildNotificationPreferencesSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _sectionTitle('Notification preferences'),
        const SizedBox(height: 12),

        Container(
          decoration: context.colors.cardDecoration,
          child: Column(
            children: [
              _notificationSwitch(
                title: 'Deadline approaching alerts',
                subtitle: 'Push & SMS notifications 48 hours before grant submission cutoff.',
                badge: 'Priority',
                value: _alertDeadline,
                onChanged: (v) {
                  setState(() => _alertDeadline = v);
                  _savePreference('alert_deadline', v);
                },
              ),
              Divider(height: 1, color: context.colors.divider),

              _notificationSwitch(
                title: 'New scholarship matches',
                subtitle: 'Instant alerts when an opportunity fits your exact academic profile.',
                value: _alertMatches,
                onChanged: (v) {
                  setState(() => _alertMatches = v);
                  _savePreference('alert_matches', v);
                },
              ),
              Divider(height: 1, color: context.colors.divider),

              _notificationSwitch(
                title: 'Application status updates',
                subtitle: 'Real-time alerts when screening panels advance your dossier.',
                value: _alertStatus,
                onChanged: (v) {
                  setState(() => _alertStatus = v);
                  _savePreference('alert_status', v);
                },
              ),
              Divider(height: 1, color: context.colors.divider),

              _notificationSwitch(
                title: 'Weekly grant digest',
                subtitle: 'A curated Friday summary of regional grants and university aids.',
                value: _alertWeeklyDigest,
                onChanged: (v) {
                  setState(() => _alertWeeklyDigest = v);
                  _savePreference('alert_weekly', v);
                },
              ),
              Divider(height: 1, color: context.colors.divider),

              _notificationSwitch(
                title: 'Email notifications',
                subtitle: 'Receive formal notices, receipt confirmations, and interview invites.',
                value: _alertEmail,
                onChanged: (v) {
                  setState(() => _alertEmail = v);
                  _savePreference('alert_email', v);
                },
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _notificationSwitch({
    required String title,
    required String subtitle,
    String? badge,
    required bool value,
    required ValueChanged<bool> onChanged,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Titles wrap; the neutral badge drops to the next line when
                // space runs out.
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      title,
                      style: AppTypography.style(
                        AppTextRole.label,
                        fontSize: 13,
                        color: context.colors.textPrimary,
                        height: 1.25,
                        letterSpacing: 0,
                      ),
                    ),
                    if (badge != null)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 1,
                        ),
                        decoration: BoxDecoration(
                          color: context.colors.surfaceSubtle,
                          borderRadius: BorderRadius.circular(4),
                          border: Border.all(color: context.colors.divider),
                        ),
                        child: Text(
                          badge,
                          style: AppTypography.style(
                            AppTextRole.badge,
                            fontSize: 12,
                            color: context.colors.textSecondary,
                            height: 1.25,
                            letterSpacing: 0,
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: AppTypography.style(
                    AppTextRole.subtitle,
                    fontSize: 12,
                    color: context.colors.textSecondary,
                    height: 1.35,
                    letterSpacing: 0,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Switch(
            value: value,
            activeTrackColor: context.colors.brand,
            onChanged: onChanged,
          ),
        ],
      ),
    );
  }

  // --- Group 3: Privacy & Data Shield ---------------------------------------

  Widget _buildPrivacyDataShieldSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // No law-name badge: Scholaris cannot self-declare compliance.
        _sectionTitle('Privacy & data shield'),
        const SizedBox(height: 12),

        Container(
          decoration: context.colors.cardDecoration,
          child: Column(
            children: [
              // Shielding Banner
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: context.colors.surfaceSubtle,
                  borderRadius: BorderRadius.vertical(
                    top: Radius.circular(kRadiusCard - .5),
                  ),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 32,
                      height: 32,
                      decoration: BoxDecoration(
                        color: context.colors.surface,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: context.colors.divider),
                      ),
                      child: Icon(
                        Icons.shield_outlined,
                        color: context.colors.textSecondary,
                        size: 18,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Data usage & income shielding',
                            style: AppTypography.style(
                              AppTextRole.cardTitle,
                              fontSize: 13,
                              color: context.colors.textPrimary,
                              height: 1.25,
                              letterSpacing: 0,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Providers you apply to see the family income you declared, so they can check need-based eligibility. Scholaris does not sell your data.',
                            style: AppTypography.style(
                              AppTextRole.body,
                              fontSize: 12,
                              color: context.colors.textSecondary,
                              height: 1.35,
                              letterSpacing: 0,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),

              // Action Items
              _actionListTile(
                icon: Icons.description_outlined,
                title: 'Privacy policy & student rights',
                subtitle:
                    'Review terms, statutory rights, and data processing basis',
                trailingIcon: Icons.open_in_new_rounded,
                onTap: () {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text(
                        'The full privacy notice is being prepared and will open here.',
                      ),
                      duration: Duration(seconds: 2),
                    ),
                  );
                },
              ),
              // Data export and third-party permissions rows are hidden until
              // those features exist (owner decision, November 9).
            ],
          ),
        ),
      ],
    );
  }

  Widget _actionListTile({
    required IconData icon,
    required String title,
    required String subtitle,
    required IconData trailingIcon,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            Icon(icon, size: 20, color: context.colors.textSecondary),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: AppTypography.style(
                      AppTextRole.navigation,
                      fontSize: 13,
                      color: context.colors.textPrimary,
                      height: 1.25,
                      letterSpacing: 0,
                    ),
                  ),
                  Text(
                    subtitle,
                    style: AppTypography.style(
                      AppTextRole.subtitle,
                      fontSize: 12,
                      color: context.colors.textSecondary,
                      height: 1.4,
                      letterSpacing: 0,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Icon(trailingIcon, size: 18, color: context.colors.textSecondary),
          ],
        ),
      ),
    );
  }

  // --- Group 4: Support & About ---------------------------------------------

  Widget _buildSupportAndAboutSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _sectionTitle('Support & about'),
        const SizedBox(height: 12),

        Container(
          decoration: context.colors.cardDecoration,
          child: Column(
            children: [
              _actionListTile(
                icon: Icons.explore_outlined,
                title: 'Replay application guide',
                subtitle: 'See the steps from scholarship details to Tracker',
                trailingIcon: Icons.chevron_right_rounded,
                onTap: () {
                  ref.read(studentTourReplayProvider.notifier).state++;
                  Navigator.of(context).pop();
                },
              ),
              // Advisor live chat row is hidden until live chat exists.
              Divider(height: 1, color: context.colors.divider),

              Padding(
                padding: const EdgeInsets.all(14),
                child: Row(
                  children: [
                    Icon(
                      Icons.info_outline_rounded,
                      size: 20,
                      color: context.colors.textSecondary,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Scholaris app version',
                            style: AppTypography.style(
                              AppTextRole.label,
                              fontSize: 13,
                              color: context.colors.textPrimary,
                              height: 1.25,
                              letterSpacing: 0,
                            ),
                          ),
                          Text(
                            'AY 2024–2025 Edition • Build 489',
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
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: context.colors.surfaceSubtle,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        'v2.4.0',
                        style: AppTypography.style(
                          AppTextRole.badge,
                          fontSize: 12,
                          color: context.colors.textSecondary,
                          height: 1.25,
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
      ],
    );
  }

  // --- Group 5: Bottom Account Actions --------------------------------------

  Widget _buildBottomAccountActionsSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Calm Log Out Button
        OutlinedButton.icon(
          key: const ValueKey('settings-logout-button'),
          onPressed: () async {
            final confirmed = await showLogoutConfirmationDialog(context);
            if (confirmed) {
              try {
                await Supabase.instance.client.auth.signOut();
              } catch (_) {}
            }
          },
          icon: Icon(
            Icons.logout_rounded,
            size: 18,
            color: context.colors.textSecondary,
          ),
          label: Text(
            'Sign out',
            style: AppTypography.style(
              AppTextRole.button,
              fontSize: 13,
              color: context.colors.textPrimary,
              height: 1.25,
              letterSpacing: 0,
            ),
          ),
          style: OutlinedButton.styleFrom(
            side: BorderSide(color: context.colors.divider, width: 1.5),
            backgroundColor: context.colors.surface,
            minimumSize: const Size.fromHeight(48),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
        ),
        const SizedBox(height: 14),

        // Deactivate / Delete Link
        Center(
          child: TextButton(
            onPressed: () {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text(
                    'To delete or deactivate your account, please submit a request via support@scholaris.ph.',
                  ),
                  duration: Duration(seconds: 3),
                ),
              );
            },
            style: TextButton.styleFrom(minimumSize: const Size(44, 44)),
            child: Text(
              'Delete or deactivate account',
              textAlign: TextAlign.center,
              style: AppTypography.style(
                AppTextRole.button,
                fontSize: 12,
                color: context.colors.textSecondary,
                decoration: TextDecoration.underline,
                height: 1.4,
                letterSpacing: 0,
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),

        // Security & Data Protection Footer
        Wrap(
          alignment: WrapAlignment.center,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 4,
          children: [
            Icon(
              Icons.lock_outline_rounded,
              size: 14,
              color: context.colors.textSecondary,
            ),
            Text(
              'Encrypted in transit (TLS)',
              textAlign: TextAlign.center,
              style: AppTypography.style(
                AppTextRole.caption,
                fontSize: 12,
                letterSpacing: 0,
                color: context.colors.textSecondary,
                height: 1.25,
              ),
            ),
          ],
        ),
        const SizedBox(height: 2),
        Center(
          child: Text(
            'Access-controlled storage',
            textAlign: TextAlign.center,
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
    );
  }
}
