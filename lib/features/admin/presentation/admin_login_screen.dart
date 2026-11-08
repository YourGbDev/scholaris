import 'package:scholaris/shared/theme/app_typography.dart';
import 'package:scholaris/shared/theme/app_theme.dart';
import 'package:scholaris/shared/widgets/scholaris_logo.dart';
// lib/features/admin/presentation/admin_login_screen.dart
//
// Dedicated Super Admin Login Portal for Scholaris.
// Institutional Governance & Disbursement Console aesthetic:
// - Command-center aesthetic with deep emerald (#0B291A) & dark slate (#0F172A)
// - Strictly internal: no social logins, no student signups, no provider marketing
// - Direct authentication & role-gated access to Admin HomeScreen

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:scholaris/core/security/login_lockout_service.dart';
import 'package:scholaris/core/security/captcha_challenge.dart';
import 'package:scholaris/shared/theme/app_motion.dart';

class AdminLoginScreen extends ConsumerStatefulWidget {
  const AdminLoginScreen({super.key});

  @override
  ConsumerState<AdminLoginScreen> createState() => _AdminLoginScreenState();
}

class _AdminLoginScreenState extends ConsumerState<AdminLoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();

  bool _obscurePassword = true;
  bool _isLoading = false;

  LockoutStatus? _lockoutStatus;
  Timer? _lockoutTimer;

  @override
  void initState() {
    super.initState();
    _emailController.addListener(_onEmailChanged);
  }

  void _onEmailChanged() async {
    final email = _emailController.text.trim();
    if (email.isNotEmpty) {
      var status = LoginLockoutService.instance.checkLockout(email);
      if (status.isLocked) {
        status = await LoginLockoutService.instance.checkLockoutRemote(email);
        if (!mounted || email != _emailController.text.trim()) return;
      }
      if (status.isLocked) {
        if (_lockoutStatus?.isLocked != true ||
            _lockoutStatus?.lockedUntil != status.lockedUntil) {
          _startLockoutCountdown(status);
        }
      } else {
        if (_lockoutStatus?.isLocked == true) {
          _lockoutTimer?.cancel();
          setState(() => _lockoutStatus = status);
        } else if (_lockoutStatus?.failedAttempts != status.failedAttempts) {
          setState(() => _lockoutStatus = status);
        }
      }
    } else {
      _lockoutTimer?.cancel();
      if (_lockoutStatus != null) {
        setState(() => _lockoutStatus = null);
      }
    }
  }

  void _startLockoutCountdown(LockoutStatus initialStatus) {
    _lockoutTimer?.cancel();
    setState(() => _lockoutStatus = initialStatus);
    var refreshing = false;
    _lockoutTimer = Timer.periodic(const Duration(seconds: 1), (timer) async {
      if (!mounted) {
        timer.cancel();
        return;
      }
      if (refreshing) return;
      final email = _emailController.text.trim();
      refreshing = true;
      final currentStatus = timer.tick % 5 == 0
          ? await LoginLockoutService.instance.checkLockoutRemote(email)
          : LoginLockoutService.instance.checkLockout(email);
      refreshing = false;
      if (!mounted ||
          !timer.isActive ||
          email != _emailController.text.trim()) {
        return;
      }
      if (!currentStatus.isLocked) {
        timer.cancel();
        setState(() => _lockoutStatus = currentStatus);
      } else {
        setState(() => _lockoutStatus = currentStatus);
      }
    });
  }

  @override
  void dispose() {
    _lockoutTimer?.cancel();
    _emailController.removeListener(_onEmailChanged);
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _handleAdminLogin() async {
    if (!_formKey.currentState!.validate()) return;

    final email = _emailController.text.trim();
    final lockoutCheck = await LoginLockoutService.instance.checkLockoutRemote(
      email,
    );
    if (!mounted) return;
    if (lockoutCheck.isLocked) {
      _startLockoutCountdown(lockoutCheck);
      _showErrorSnackBar(lockoutCheck.lockoutMessage);
      return;
    }

    setState(() => _isLoading = true);

    try {
      final captcha = await acquireCaptcha(context);
      if (!mounted || !captcha.allowed) return;
      final client = Supabase.instance.client;
      final authResponse = await client.auth.signInWithPassword(
        email: email,
        password: _passwordController.text,
        captchaToken: captcha.token,
      );

      final user = authResponse.user;
      if (user == null) {
        throw const AuthException('Authentication failed. User not found.');
      }

      // Verify admin role in public.profiles
      final profileRes = await client
          .from('profiles')
          .select('role')
          .eq('id', user.id)
          .maybeSingle();

      final role = (profileRes?['role'] as String?)?.toLowerCase();

      if (role != 'admin') {
        // Sign out unauthorized non-admin attempts
        await client.auth.signOut();
        LoginLockoutService.instance.recordFailedAttempt(email);

        if (!mounted) return;
        _showAccessDeniedDialog();
        return;
      }

      // Success
      LoginLockoutService.instance.recordSuccessfulLogin(email);
      _lockoutTimer?.cancel();
      if (mounted) {
        setState(() => _lockoutStatus = null);
        context.go('/admin-home');
      }
    } on AuthException catch (e) {
      if (!LoginLockoutService.isCredentialFailure(e)) {
        if (mounted) _showErrorSnackBar(e.message);
        return;
      }
      LoginLockoutService.instance.recordFailedAttempt(email);
      final updatedStatus = LoginLockoutService.instance.checkLockout(email);
      if (updatedStatus.isLocked) {
        _startLockoutCountdown(updatedStatus);
      }
      if (mounted) {
        _showErrorSnackBar(e.message);
      }
    } catch (e) {
      if (mounted) {
        _showErrorSnackBar('Could not complete sign in. Please try again.');
      }
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  void _showErrorSnackBar(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            Icon(
              Icons.error_outline_rounded,
              color: context.adapt(Colors.white),
              size: 20,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                message,
                style: AppTypography.style(
                  AppTextRole.body,
                  fontSize: 13,
                  color: context.adapt(Colors.white),
                  height: 1.4,
                  letterSpacing: 0,
                ),
              ),
            ),
          ],
        ),
        backgroundColor: context.adapt(Color(0xFFC62828)),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        margin: const EdgeInsets.all(16),
      ),
    );
  }

  void _showAccessDeniedDialog() {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: context.adapt(Colors.white),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: [
            Icon(
              Icons.gpp_bad_rounded,
              color: context.adapt(Color(0xFFFF6F59)),
              size: 24,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                'Access Restricted',
                style: AppTypography.style(
                  AppTextRole.sectionTitle,
                  color: context.colors.textPrimary,
                  fontSize: 18,
                  height: 1.4,
                  letterSpacing: 0,
                ),
              ),
            ),
          ],
        ),
        content: Text(
          'This account does not have Super Administrator privileges.\n\nOnly authorized institutional governance officers can sign in to the Scholaris Admin Console.',
          style: AppTypography.style(
            AppTextRole.body,
            color: context.colors.textSecondary,
            fontSize: 13,
            height: 1.5,
            letterSpacing: 0,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(
              'Acknowledge',
              style: AppTypography.style(
                AppTextRole.button,
                color: context.colors.brand,
                height: 1.4,
                letterSpacing: 0,
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _submitIfAvailable() {
    if (_isLoading || (_lockoutStatus?.isLocked ?? false)) return;
    _handleAdminLogin();
  }

  InputDecoration _inputDecoration(
    String hint,
    IconData icon, {
    Widget? suffix,
  }) => InputDecoration(
    hintText: hint,
    hintStyle: AppTypography.style(
      AppTextRole.placeholder,
      fontSize: 13,
      color: context.colors.textSecondary,
      height: 1.4,
      letterSpacing: 0,
    ),
    prefixIcon: Icon(icon, size: 19, color: context.colors.textSecondary),
    suffixIcon: suffix,
    filled: true,
    fillColor: context.adapt(Colors.white),
    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(kRadiusInput),
      borderSide: BorderSide(color: context.colors.cardBorder),
    ),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(kRadiusInput),
      borderSide: BorderSide(color: context.colors.cardBorder),
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(kRadiusInput),
      borderSide: BorderSide(color: context.colors.brand, width: 1.5),
    ),
    errorMaxLines: 3,
    errorStyle: AppTypography.style(
      AppTextRole.caption,
      fontSize: 12,
      height: 1.4,
    ),
  );

  Widget _fieldLabel(String label) => Text(
    label,
    style: AppTypography.style(
      AppTextRole.label,
      fontSize: 11,
      height: 1.4,
      letterSpacing: 0,
      color: context.colors.textPrimary,
    ),
  );

  @override
  Widget build(BuildContext context) {
    final isLocked = _lockoutStatus?.isLocked ?? false;
    final enabled = !_isLoading && !isLocked;
    return Scaffold(
      backgroundColor: context.adapt(Colors.white),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 32),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Align(
                    alignment: Alignment.centerLeft,
                    child: ScholarisLogo(
                      badgeSize: 32,
                      fontSize: 20,
                      compact: true,
                    ),
                  ),
                  const SizedBox(height: 28),
                  Container(
                    decoration: context.colors.cardDecoration,
                    padding: const EdgeInsets.all(36),
                    child: AutofillGroup(
                      child: Form(
                        key: _formKey,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              'Admin sign in',
                              style: AppTypography.style(
                                AppTextRole.screenTitle,
                                fontSize: 20,
                                color: context.colors.textPrimary,
                                height: 1.4,
                                letterSpacing: -0.3,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              'Access provider reviews, safety reports and platform records.',
                              style: AppTypography.style(
                                AppTextRole.body,
                                fontSize: 13,
                                height: 1.5,
                                color: context.colors.textSecondary,
                                letterSpacing: 0,
                              ),
                            ),
                            const SizedBox(height: 28),
                            if (isLocked) ...[
                              Container(
                                padding: const EdgeInsets.all(14),
                                decoration: BoxDecoration(
                                  color: context.adapt(Color(0xFFFFF3F0)),
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(
                                    color: context.adapt(Color(0xFFC62828)),
                                  ),
                                ),
                                child: Text(
                                  _lockoutStatus?.lockoutMessage ??
                                      'Too many attempts.',
                                  style: AppTypography.style(
                                    AppTextRole.body,
                                    fontSize: 12.5,
                                    color: context.adapt(Color(0xFFC62828)),
                                    height: 1.4,
                                    letterSpacing: 0,
                                  ),
                                ),
                              ),
                              const SizedBox(height: 20),
                            ],
                            _fieldLabel('Email address'),
                            const SizedBox(height: 8),
                            TextFormField(
                              controller: _emailController,
                              enabled: enabled,
                              keyboardType: TextInputType.emailAddress,
                              textInputAction: TextInputAction.next,
                              autofillHints: const [
                                AutofillHints.username,
                                AutofillHints.email,
                              ],
                              autocorrect: false,
                              style: AppTypography.style(
                                AppTextRole.input,
                                fontSize: 14,
                                color: context.colors.textPrimary,
                                height: 1.4,
                                letterSpacing: 0,
                              ),
                              decoration: _inputDecoration(
                                'you@example.com',
                                Icons.alternate_email_rounded,
                              ),
                              onFieldSubmitted: (_) =>
                                  FocusScope.of(context).nextFocus(),
                              validator: (value) {
                                if (value == null || value.trim().isEmpty) {
                                  return 'Admin email is required';
                                }
                                if (!value.contains('@')) {
                                  return 'Please enter a valid email address';
                                }
                                return null;
                              },
                            ),
                            const SizedBox(height: 20),
                            _fieldLabel('Password'),
                            const SizedBox(height: 8),
                            TextFormField(
                              controller: _passwordController,
                              enabled: enabled,
                              obscureText: _obscurePassword,
                              textInputAction: TextInputAction.done,
                              autofillHints: const [AutofillHints.password],
                              autocorrect: false,
                              enableSuggestions: false,
                              style: AppTypography.style(
                                AppTextRole.input,
                                fontSize: 14,
                                color: context.colors.textPrimary,
                                height: 1.4,
                                letterSpacing: 0,
                              ),
                              decoration: _inputDecoration(
                                'Enter your password',
                                Icons.key_rounded,
                                suffix: IconButton(
                                  tooltip: _obscurePassword
                                      ? 'Show password'
                                      : 'Hide password',
                                  onPressed: enabled
                                      ? () => setState(
                                          () => _obscurePassword =
                                              !_obscurePassword,
                                        )
                                      : null,
                                  icon: Icon(
                                    _obscurePassword
                                        ? Icons.visibility_outlined
                                        : Icons.visibility_off_outlined,
                                    size: 19,
                                    color: context.colors.textSecondary,
                                  ),
                                ),
                              ),
                              onFieldSubmitted: (_) => _submitIfAvailable(),
                              validator: (value) =>
                                  value == null || value.isEmpty
                                  ? 'Password is required'
                                  : null,
                            ),
                            const SizedBox(height: 28),
                            PressableScale(
                              enabled: enabled,
                              child: FilledButton(
                                onPressed: enabled ? _submitIfAvailable : null,
                                style: FilledButton.styleFrom(
                                  backgroundColor: context.colors.brand,
                                  foregroundColor: context.adapt(Colors.white),
                                  minimumSize: const Size(0, 48),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 16,
                                    vertical: 14,
                                  ),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                ),
                                child: _isLoading
                                    ? SizedBox(
                                        width: 22,
                                        height: 22,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2.2,
                                          color: context.adapt(Colors.white),
                                        ),
                                      )
                                    : Text(
                                        'Sign in',
                                        textAlign: TextAlign.center,
                                        style: AppTypography.style(
                                          AppTextRole.button,
                                          fontSize: 14,
                                          height: 1.4,
                                          letterSpacing: 0.3,
                                        ),
                                      ),
                              ),
                            ),
                            const SizedBox(height: 24),
                            Text(
                              'Only authorized administrators can access this workspace.',
                              style: AppTypography.style(
                                AppTextRole.caption,
                                fontSize: 10.5,
                                color: context.colors.textSecondary,
                                height: 1.4,
                                letterSpacing: 0,
                              ),
                            ),
                          ],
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
