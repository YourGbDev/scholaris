import 'package:scholaris/shared/theme/app_typography.dart';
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
      if (!mounted || !timer.isActive || email != _emailController.text.trim()) return;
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
            const Icon(
              Icons.error_outline_rounded,
              color: Colors.white,
              size: 20,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                message,
                style: AppTypography.style(
                  AppTextRole.body,
                  fontSize: 13,
                  color: Colors.white,
                  height: 1.4,
                  letterSpacing: 0,
                ),
              ),
            ),
          ],
        ),
        backgroundColor: const Color(0xFFC62828),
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
        backgroundColor: const Color(0xFF1E293B),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: [
            const Icon(
              Icons.gpp_bad_rounded,
              color: Color(0xFFFF6F59),
              size: 24,
            ),
            const SizedBox(width: 10),
            Text(
              'Access Restricted',
              style: AppTypography.style(
                AppTextRole.sectionTitle,
                color: Colors.white,
                fontSize: 18,
                height: 1.4,
                letterSpacing: 0,
              ),
            ),
          ],
        ),
        content: Text(
          'This account does not have Super Administrator privileges.\n\nOnly authorized institutional governance officers can sign in to the Scholaris Admin Console.',
          style: AppTypography.style(
            AppTextRole.body,
            color: const Color(0xFF94A3B8),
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
                color: const Color(0xFF34D399),
                height: 1.4,
                letterSpacing: 0,
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isLocked = _lockoutStatus?.isLocked ?? false;

    return Scaffold(
      backgroundColor: const Color(
        0xFF0F172A,
      ), // Deep Slate Governance Background
      body: Stack(
        children: [
          // Background ambient gradient
          Positioned(
            top: -120,
            right: -100,
            child: Container(
              width: 500,
              height: 500,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [
                    const Color(0xFF0F4D2E).withValues(alpha: 0.35),
                    Colors.transparent,
                  ],
                ),
              ),
            ),
          ),
          Positioned(
            bottom: -150,
            left: -100,
            child: Container(
              width: 550,
              height: 550,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [
                    const Color(0xFF1E3A5F).withValues(alpha: 0.3),
                    Colors.transparent,
                  ],
                ),
              ),
            ),
          ),

          // Main Center Console Card
          Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 32),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 480),
                child: Container(
                  decoration: BoxDecoration(
                    color: const Color(0xFF1E293B), // Elevated Command Surface
                    borderRadius: BorderRadius.circular(24),
                    border: Border.all(
                      color: const Color(0xFF334155),
                      width: 1.2,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.4),
                        blurRadius: 32,
                        offset: const Offset(0, 16),
                      ),
                    ],
                  ),
                  padding: const EdgeInsets.all(36),
                  child: Form(
                    key: _formKey,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        // Restricted Access Badge
                        Center(
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFF064E3B)
                                  .withValues(alpha: 0.6),
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(
                                color: const Color(0xFF059669)
                                    .withValues(alpha: 0.5),
                                width: 1,
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(
                                  Icons.lock_outline_rounded,
                                  size: 13,
                                  color: Color(0xFF34D399),
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  'RESTRICTED ACCESS • CENTRAL GOVERNANCE & AUDIT',
                                  style: AppTypography.style(
                                    AppTextRole.badge,
                                    fontSize: 10.5,
                                    letterSpacing: 0.8,
                                    color: const Color(0xFF34D399),
                                    height: 1.4,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),

                        const SizedBox(height: 24),

                        // Title & Shield Icon
                        Row(
                          children: [
                            Container(
                              width: 48,
                              height: 48,
                              decoration: BoxDecoration(
                                color: const Color(0xFF0F4D2E),
                                borderRadius: BorderRadius.circular(14),
                                boxShadow: [
                                  BoxShadow(
                                    color: const Color(0xFF0F4D2E)
                                        .withValues(alpha: 0.4),
                                    blurRadius: 12,
                                    offset: const Offset(0, 4),
                                  ),
                                ],
                              ),
                              child: const Icon(
                                Icons.admin_panel_settings_rounded,
                                color: Colors.white,
                                size: 28,
                              ),
                            ),
                            const SizedBox(width: 16),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Scholaris Admin Console',
                                    style: AppTypography.style(
                                      AppTextRole.screenTitle,
                                      fontSize: 20,
                                      color: Colors.white,
                                      letterSpacing: -0.3,
                                      height: 1.4,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    'Central Platform Oversight & Grant Disbursement',
                                    style: AppTypography.style(
                                      AppTextRole.subtitle,
                                      fontSize: 12,
                                      color: const Color(0xFF94A3B8),
                                      height: 1.4,
                                      letterSpacing: 0,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),

                        const SizedBox(height: 16),

                        // Subtitle
                        Text(
                          'Sign in to verify scholarship providers, audit application lifecycle approvals, and authorize official grant disbursements.',
                          style: AppTypography.style(
                            AppTextRole.body,
                            fontSize: 13,
                            height: 1.5,
                            color: const Color(0xFFCBD5E1),
                            letterSpacing: 0,
                          ),
                        ),

                        const SizedBox(height: 28),

                        // Lockout Alert Banner
                        if (isLocked) ...[
                          Container(
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: const Color(0xFF7F1D1D)
                                  .withValues(alpha: 0.4),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: const Color(0xFFEF4444),
                              ),
                            ),
                            child: Row(
                              children: [
                                const Icon(
                                  Icons.timer_outlined,
                                  color: Color(0xFFFCA5A5),
                                  size: 20,
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    _lockoutStatus?.lockoutMessage ??
                                        'Too many attempts.',
                                    style: AppTypography.style(
                                      AppTextRole.body,
                                      color: const Color(0xFFFCA5A5),
                                      fontSize: 12.5,
                                      height: 1.4,
                                      letterSpacing: 0,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 20),
                        ],

                        // Email Field
                        Text(
                          'ADMINISTRATOR EMAIL',
                          style: AppTypography.style(
                            AppTextRole.label,
                            fontSize: 11,
                            letterSpacing: 1.0,
                            color: const Color(0xFF94A3B8),
                            height: 1.4,
                          ),
                        ),
                        const SizedBox(height: 8),
                        TextFormField(
                          controller: _emailController,
                          enabled: !_isLoading && !isLocked,
                          style: AppTypography.style(
                            AppTextRole.input,
                            color: Colors.white,
                            fontSize: 14,
                            height: 1.4,
                            letterSpacing: 0,
                          ),
                          keyboardType: TextInputType.emailAddress,
                          decoration: InputDecoration(
                            hintText: 'e.g. admin@scholaris.edu.ph',
                            hintStyle: AppTypography.style(
                              AppTextRole.placeholder,
                              color: const Color(0xFF64748B),
                              fontSize: 13,
                              height: 1.4,
                              letterSpacing: 0,
                            ),
                            prefixIcon: const Icon(
                              Icons.alternate_email_rounded,
                              color: Color(0xFF94A3B8),
                              size: 19,
                            ),
                            filled: true,
                            fillColor: const Color(0xFF0F172A),
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 14,
                            ),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: const BorderSide(
                                color: Color(0xFF334155),
                              ),
                            ),
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: const BorderSide(
                                color: Color(0xFF334155),
                              ),
                            ),
                            focusedBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: const BorderSide(
                                color: Color(0xFF10B981),
                                width: 1.5,
                              ),
                            ),
                          ),
                          validator: (val) {
                            if (val == null || val.trim().isEmpty) {
                              return 'Admin email is required';
                            }
                            if (!val.contains('@')) {
                              return 'Please enter a valid email address';
                            }
                            return null;
                          },
                        ),

                        const SizedBox(height: 20),

                        // Password Field
                        Text(
                          'SECURITY CREDENTIAL',
                          style: AppTypography.style(
                            AppTextRole.label,
                            fontSize: 11,
                            letterSpacing: 1.0,
                            color: const Color(0xFF94A3B8),
                            height: 1.4,
                          ),
                        ),
                        const SizedBox(height: 8),
                        TextFormField(
                          controller: _passwordController,
                          enabled: !_isLoading && !isLocked,
                          obscureText: _obscurePassword,
                          style: AppTypography.style(
                            AppTextRole.input,
                            color: Colors.white,
                            fontSize: 14,
                            height: 1.4,
                            letterSpacing: 0,
                          ),
                          decoration: InputDecoration(
                            hintText: '••••••••••••',
                            hintStyle: AppTypography.style(
                              AppTextRole.placeholder,
                              color: const Color(0xFF64748B),
                              fontSize: 13,
                              height: 1.4,
                              letterSpacing: 0,
                            ),
                            prefixIcon: const Icon(
                              Icons.key_rounded,
                              color: Color(0xFF94A3B8),
                              size: 19,
                            ),
                            suffixIcon: IconButton(
                              icon: Icon(
                                _obscurePassword
                                    ? Icons.visibility_outlined
                                    : Icons.visibility_off_outlined,
                                color: const Color(0xFF94A3B8),
                                size: 19,
                              ),
                              onPressed: () => setState(
                                () => _obscurePassword = !_obscurePassword,
                              ),
                            ),
                            filled: true,
                            fillColor: const Color(0xFF0F172A),
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 14,
                            ),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: const BorderSide(
                                color: Color(0xFF334155),
                              ),
                            ),
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: const BorderSide(
                                color: Color(0xFF334155),
                              ),
                            ),
                            focusedBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: const BorderSide(
                                color: Color(0xFF10B981),
                                width: 1.5,
                              ),
                            ),
                          ),
                          validator: (val) {
                            if (val == null || val.trim().isEmpty) {
                              return 'Security password is required';
                            }
                            return null;
                          },
                        ),

                        const SizedBox(height: 28),

                        // Authorize & Sign In Button
                        PressableScale(
                          onTap: (_isLoading || isLocked)
                              ? null
                              : _handleAdminLogin,
                          enabled: !_isLoading && !isLocked,
                          child: Container(
                            height: 48,
                            decoration: BoxDecoration(
                              gradient: const LinearGradient(
                                colors: [Color(0xFF059669), Color(0xFF0F4D2E)],
                              ),
                              borderRadius: BorderRadius.circular(12),
                              boxShadow: [
                                BoxShadow(
                                  color: const Color(0xFF059669)
                                      .withValues(alpha: 0.35),
                                  blurRadius: 14,
                                  offset: const Offset(0, 4),
                                ),
                              ],
                            ),
                            alignment: Alignment.center,
                            child: _isLoading
                                ? const SizedBox(
                                    width: 22,
                                    height: 22,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2.2,
                                      valueColor: AlwaysStoppedAnimation<Color>(
                                        Colors.white,
                                      ),
                                    ),
                                  )
                                : Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      const Icon(
                                        Icons.login_rounded,
                                        color: Colors.white,
                                        size: 18,
                                      ),
                                      const SizedBox(width: 10),
                                      Text(
                                        'Authorize & Sign In',
                                        style: AppTypography.style(
                                          AppTextRole.button,
                                          fontSize: 14,
                                          color: Colors.white,
                                          letterSpacing: 0.3,
                                          height: 1.4,
                                        ),
                                      ),
                                    ],
                                  ),
                          ),
                        ),

                        const SizedBox(height: 28),

                        // Security Audit Footer
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: const Color(0xFF0F172A)
                                .withValues(alpha: 0.6),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: const Color(0xFF334155)
                                  .withValues(alpha: 0.5),
                            ),
                          ),
                          child: Row(
                            children: [
                              const Icon(
                                Icons.verified_user_outlined,
                                size: 16,
                                color: Color(0xFF10B981),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  'Protected by Row-Level Security & Immutable Audit Logging (RA 10173).',
                                  style: AppTypography.style(
                                    AppTextRole.caption,
                                    fontSize: 10.5,
                                    color: const Color(0xFF64748B),
                                    height: 1.3,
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
    );
  }
}
