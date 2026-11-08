// lib/features/provider/presentation/provider_login_screen.dart
//
// Scholaris Provider Portal Login Screen.
// Designed with 100% fidelity to the Stitch Apple Sequoia Provider Console mockups:
// - scholaris_institutional_provider_portal_apple_design
// - scholaris_individual_provider_portal_apple_design

import 'package:scholaris/shared/theme/app_typography.dart';
import 'package:scholaris/shared/theme/app_theme.dart';

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:scholaris/core/security/login_lockout_service.dart';
import 'package:scholaris/core/security/captcha_challenge.dart';
import 'package:scholaris/shared/widgets/scholaris_logo.dart';

import '../providers/provider_type_provider.dart';

final _emailPattern = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

enum ProviderPortalTab { organization, individual }

class ProviderLoginScreen extends ConsumerStatefulWidget {
  const ProviderLoginScreen({super.key, this.initialType});

  final String? initialType;

  @override
  ConsumerState<ProviderLoginScreen> createState() =>
      _ProviderLoginScreenState();
}

class _ProviderLoginScreenState extends ConsumerState<ProviderLoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();

  late ProviderPortalTab _activeTab;
  bool _obscurePassword = true;
  bool _rememberMe = true;
  bool _isLoading = false;
  bool _accordionExpanded = false;

  LockoutStatus? _lockoutStatus;
  Timer? _lockoutTimer;

  @override
  void initState() {
    super.initState();
    // Default to organization unless explicitly requested as individual
    final typeParam = widget.initialType?.toLowerCase();
    _activeTab = (typeParam == 'individual')
        ? ProviderPortalTab.individual
        : ProviderPortalTab.organization;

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

  Future<void> _handleLogin() async {
    if (!_formKey.currentState!.validate()) return;

    final email = _emailController.text.trim();
    final lockoutCheck = await LoginLockoutService.instance.checkLockoutRemote(
      email,
    );
    if (!mounted) return;
    if (lockoutCheck.isLocked) {
      _startLockoutCountdown(lockoutCheck);
      _showSnackBar(lockoutCheck.lockoutMessage, isError: true);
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

      // 1. Role verification check
      final profileRes = await client
          .from('profiles')
          .select('role, provider_type')
          .eq('id', user.id)
          .maybeSingle();

      final role = (profileRes?['role'] as String?)?.toLowerCase() ?? 'student';

      if (role == 'student') {
        // Disallow student login on provider portal
        await client.auth.signOut();
        LoginLockoutService.instance.recordFailedAttempt(email);

        if (!mounted) return;
        _showStudentRoleGateDialog();
        return;
      }

      // Successful login
      LoginLockoutService.instance.recordSuccessfulLogin(email);
      _lockoutTimer?.cancel();
      if (mounted) {
        setState(() => _lockoutStatus = null);
      }

      // Refresh provider type state
      ref.invalidate(activeProviderTypeProvider);

      if (!mounted) return;
      if (role == 'admin') {
        context.go('/admin-home');
      } else {
        final redirectTab = GoRouterState.of(context)
            .uri
            .queryParameters['tab'];
        if (redirectTab != null && redirectTab.isNotEmpty) {
          context.go('/provider-home?tab=$redirectTab');
        } else {
          context.go('/provider-home');
        }
      }
    } on AuthException catch (error) {
      if (!LoginLockoutService.isCredentialFailure(error)) {
        if (mounted) _showSnackBar(_friendlyError(error), isError: true);
        return;
      }
      final newStatus = LoginLockoutService.instance.recordFailedAttempt(email);
      if (newStatus.isLocked) {
        _startLockoutCountdown(newStatus);
      } else {
        if (mounted) setState(() => _lockoutStatus = newStatus);
      }
      if (!mounted) return;
      final msg = newStatus.isLocked
          ? newStatus.lockoutMessage
          : (newStatus.failedAttempts > 0 && newStatus.failedAttempts < 3)
          ? '${_friendlyError(error)} (${3 - newStatus.failedAttempts} attempt${3 - newStatus.failedAttempts == 1 ? '' : 's'} remaining)'
          : _friendlyError(error);
      _showSnackBar(msg, isError: true);
    } catch (e) {
      if (!mounted) return;
      _showSnackBar(
        'An unexpected error occurred. Please try again.',
        isError: true,
      );
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _showStudentRoleGateDialog() {
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: [
            Icon(
              Icons.school_rounded,
              color: context.adapt(Color(0xFF0F4D2E)),
              size: 24,
            ),
            const SizedBox(width: 8),
            Text(
              'Provider Portal',
              style: AppTypography.style(
                AppTextRole.cardTitle,
                fontSize: 18,
                height: 1.4,
                letterSpacing: 0,
              ),
            ),
          ],
        ),
        content: Text(
          'This portal is for providers. Use the Scholaris app.',
          style: AppTypography.style(
            AppTextRole.body,
            fontSize: 14,
            color: context.adapt(Color(0xFF1A1B1F)),
            height: 1.4,
            letterSpacing: 0,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.of(ctx).pop();
            },
            child: Text(
              'Dismiss',
              style: AppTypography.style(
                AppTextRole.button,
                color: context.adapt(Color(0xFF707971)),
                height: 1.4,
                letterSpacing: 0,
              ),
            ),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.of(ctx).pop();
              context.go('/login');
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: context.adapt(Color(0xFF0F4D2E)),
              foregroundColor: context.adapt(Colors.white),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
            child: Text(
              'Go to Student Login',
              style: AppTypography.style(
                AppTextRole.button,
                height: 1.4,
                letterSpacing: 0,
              ),
            ),
          ),
        ],
      ),
    );
  }

  String _friendlyError(AuthException error) {
    if (error.message.contains('Invalid login credentials')) {
      return 'Incorrect email or password. Please verify your credentials.';
    }
    if (error.message.contains('Email not confirmed') ||
        error.message.contains('email_not_confirmed')) {
      return 'Your provider email is pending verification. Please check your inbox.';
    }
    return error.message;
  }

  void _showSnackBar(String message, {bool isError = false}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          message,
          style: AppTypography.style(
            AppTextRole.body,
            color: context.adapt(Colors.white),
            fontSize: 13.5,
            height: 1.4,
            letterSpacing: 0,
          ),
        ),
        backgroundColor: isError
            ? context.adapt(Color(0xFFBA1A1A))
            : context.adapt(Color(0xFF1A1B1F)),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        margin: const EdgeInsets.all(16),
        duration: const Duration(seconds: 4),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isOrg = _activeTab == ProviderPortalTab.organization;
    final isLocked = _lockoutStatus?.isLocked ?? false;

    return Scaffold(
      backgroundColor: context.adapt(Colors.white),
      body: SafeArea(
        child: Stack(
          children: [
            // Main scrollable canvas
            SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 580),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // Topbar Chrome
                      _buildTopChrome(isOrg),
                      const SizedBox(height: 20),

                      // Main Workstation Card
                      Container(
                        decoration: context.colors.cardDecoration,
                        padding: const EdgeInsets.all(24),
                        child: Form(
                          key: _formKey,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              // 1. Role Switcher Tabs
                              _buildRoleSwitcher(isOrg),
                              const SizedBox(height: 20),

                              // 2. Header & Badges
                              _buildCardHeader(isOrg),
                              const SizedBox(height: 24),

                              // 3. Lockout Banner (if triggered)
                              if (isLocked) ...[
                                _buildLockoutBanner(),
                                const SizedBox(height: 16),
                              ],

                              // 4. Email Field
                              _buildEmailField(isOrg),
                              const SizedBox(height: 16),

                              // 5. Password Field
                              _buildPasswordField(),
                              const SizedBox(height: 14),

                              // 6. Remember Me & Security Pill
                              _buildKeepSignedInRow(isOrg),
                              const SizedBox(height: 20),

                              // 7. Submit Button CTA
                              _buildSubmitButton(isOrg, isLocked),
                              const SizedBox(height: 24),

                              // 8. Onboarding Trigger (Accordion or Callout)
                              if (isOrg)
                                _buildOrgAccreditationCallout()
                              else
                                _buildIndividualOnboardingAccordion(),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 20),

                      // Supported Remittance Rails (Individual)
                      if (!isOrg) ...[
                        _buildRemittanceRails(),
                        const SizedBox(height: 20),
                      ],

                      // 12. Footer
                      _buildFooter(isOrg),
                      const SizedBox(height: 24),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTopChrome(bool isOrg) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: BoxDecoration(
        color: context.adapt(Colors.white).withValues(alpha: 0.85),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: context.colors.cardBorder),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            children: [
              const ScholarisLogo(badgeSize: 28, fontSize: 17, compact: true),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: context.adapt(Color(0xFFB3F1C6)).withValues(alpha: 0.35),
                  borderRadius: BorderRadius.circular(100),
                ),
                child: Text(
                  isOrg ? 'ORGANIZATION PORTAL' : 'INDIVIDUAL PROVIDER PORTAL',
                  style: AppTypography.style(
                    AppTextRole.label,
                    fontSize: 9.5,
                    color: context.adapt(Color(0xFF00351C)),
                    letterSpacing: 0.5,
                    height: 1.4,
                  ),
                ),
              ),
            ],
          ),
          Flexible(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 6,
                  height: 6,
                  decoration: BoxDecoration(
                    color: context.adapt(Color(0xFF0F4D2E)),
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    isOrg
                        ? 'AY 2026–2027 • Clearance Engine'
                        : 'Direct Disbursement Rail',
                    overflow: TextOverflow.ellipsis,
                    style: AppTypography.style(
                      AppTextRole.caption,
                      fontSize: 11,
                      color: context.adapt(Color(0xFF404942)),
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
    );
  }

  Widget _buildRoleSwitcher(bool isOrg) {
    return Column(
      children: [
        Container(
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            color: context.adapt(Color(0xFFE8ECE8)),
            borderRadius: BorderRadius.circular(14),
            border: Border.fromBorderSide(context.colors.hairline),
          ),
          child: Row(
            children: [
              // Organization Tab
              Expanded(
                child: GestureDetector(
                  onTap: () {
                    if (!isOrg) {
                      setState(() {
                        _activeTab = ProviderPortalTab.organization;
                      });
                    }
                  },
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    decoration: BoxDecoration(
                      color: isOrg
                          ? context.adapt(Color(0xFF0F4D2E))
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(10),
                      boxShadow: isOrg
                          ? [
                              const BoxShadow(
                                color: Color(0x1A000000),
                                blurRadius: 4,
                                offset: Offset(0, 1),
                              ),
                            ]
                          : null,
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.apartment_rounded,
                          size: 15,
                          color: isOrg ? context.adapt(Colors.white) : context.adapt(Color(0xFF404942)),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          'Organization',
                          style: AppTypography.style(
                            AppTextRole.navigation,
                            fontSize: 12.5,
                            color: isOrg
                                ? context.adapt(Colors.white)
                                : context.adapt(Color(0xFF404942)),
                            height: 1.4,
                            letterSpacing: 0,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),

              // Individual Tab
              Expanded(
                child: GestureDetector(
                  onTap: () {
                    if (isOrg) {
                      setState(() {
                        _activeTab = ProviderPortalTab.individual;
                      });
                    }
                  },
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    decoration: BoxDecoration(
                      color: !isOrg
                          ? context.adapt(Color(0xFF0F4D2E))
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(10),
                      boxShadow: !isOrg
                          ? [
                              const BoxShadow(
                                color: Color(0x1A000000),
                                blurRadius: 4,
                                offset: Offset(0, 1),
                              ),
                            ]
                          : null,
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.person_rounded,
                          size: 15,
                          color: !isOrg
                              ? context.adapt(Colors.white)
                              : context.adapt(Color(0xFF404942)),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          'Individual',
                          style: AppTypography.style(
                            AppTextRole.navigation,
                            fontSize: 12.5,
                            color: !isOrg
                                ? context.adapt(Colors.white)
                                : context.adapt(Color(0xFF404942)),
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
        const SizedBox(height: 6),
        Text(
          isOrg ? 'For foundations, corporate endowments, SUCs & LGUs' : 'For private philanthropists, alumni sponsors & independent grant providers',
          textAlign: TextAlign.center,
          style: AppTypography.style(
            AppTextRole.subtitle,
            fontSize: 11,
            color: context.adapt(Color(0xFF404942)),
            height: 1.4,
            letterSpacing: 0,
          ),
        ),
      ],
    );
  }

  Widget _buildCardHeader(bool isOrg) {
    return Column(
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(
            color: context.adapt(Color(0xFFB3F1C6)).withValues(alpha: 0.3),
            borderRadius: BorderRadius.circular(100),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                isOrg ? Icons.security_rounded : Icons.assured_workload_rounded,
                size: 13,
                color: context.adapt(Color(0xFF00351C)),
              ),
              const SizedBox(width: 5),
              Flexible(
                child: Text(
                  isOrg ? 'AUTHORIZED PHILANTHROPIC & CORPORATE PARTNERS ONLY' : 'DIRECT SCHOLAR GRANT FUNDING · FULL 100% TRANCHE TRANSPARENCY',
                  style: AppTypography.style(
                    AppTextRole.label,
                    fontSize: 9.5,
                    color: context.adapt(Color(0xFF00351C)),
                    letterSpacing: 0.4,
                    height: 1.4,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        Text(
          isOrg ? 'Organization Provider Portal' : 'Individual Provider Portal',
          textAlign: TextAlign.center,
          style: AppTypography.style(
            AppTextRole.screenTitle,
            fontSize: 20,
            color: context.adapt(Color(0xFF1A1B1F)),
            letterSpacing: -0.5,
            height: 1.4,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          isOrg
              ? 'Sign in to manage institutional endowments, verify applicant LRNs, and disburse education grants via automated clearing rails.'
              : 'Fund a student directly. As an individual provider, you choose who you support and see every single peso reach their tuition and living allowance.',
          textAlign: TextAlign.center,
          style: AppTypography.style(
            AppTextRole.subtitle,
            fontSize: 13,
            color: context.adapt(Color(0xFF404942)),
            height: 1.45,
            letterSpacing: 0,
          ),
        ),
      ],
    );
  }

  Widget _buildLockoutBanner() {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: context.adapt(Color(0xFFFFDAD6)),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: context.adapt(Color(0xFFBA1A1A)).withValues(alpha: 0.3),
        ),
      ),
      child: Row(
        children: [
          Icon(
            Icons.lock_clock_rounded,
            color: context.adapt(Color(0xFFBA1A1A)),
            size: 18,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              _lockoutStatus!.lockoutMessage,
              style: AppTypography.style(
                AppTextRole.body,
                fontSize: 12,
                color: context.adapt(Color(0xFF93000A)),
                height: 1.4,
                letterSpacing: 0,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmailField(bool isOrg) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              isOrg ? 'ORGANIZATION EMAIL' : 'PROVIDER EMAIL',
              style: AppTypography.style(
                AppTextRole.label,
                fontSize: 10.5,
                color: context.adapt(Color(0xFF404942)),
                letterSpacing: 0.8,
                height: 1.4,
              ),
            ),
            if (isOrg)
              Text(
                'Gov / Org domain',
                style: AppTypography.style(
                  AppTextRole.badge,
                  fontSize: 10.5,
                  color: context.adapt(Color(0xFF707971)),
                  height: 1.4,
                  letterSpacing: 0,
                ),
              ),
          ],
        ),
        const SizedBox(height: 6),
        TextFormField(
          key: const ValueKey('provider-login-email-field'),
          controller: _emailController,
          keyboardType: TextInputType.emailAddress,
          autocorrect: false,
          style: AppTypography.style(
            AppTextRole.input,
            fontSize: 14,
            color: context.adapt(Color(0xFF1A1B1F)),
            height: 1.4,
            letterSpacing: 0,
          ),
          validator: (val) {
            final email = val?.trim() ?? '';
            if (email.isEmpty) return 'Enter your provider email.';
            if (!_emailPattern.hasMatch(email)) {
              return 'Enter a valid email address.';
            }
            return null;
          },
          decoration: InputDecoration(
            hintText: isOrg
                ? 'endowments@partnerfoundation.org.ph'
                : 'provider@example.com or sponsor@gmail.com',
            hintStyle: AppTypography.style(
              AppTextRole.placeholder,
              fontSize: 13,
              color: context.adapt(Color(0xFF707971)).withValues(alpha: 0.6),
              height: 1.4,
              letterSpacing: 0,
            ),
            prefixIcon: Icon(
              Icons.mail_outline_rounded,
              size: 18,
              color: context.adapt(Color(0xFF707971)),
            ),
            filled: true,
            fillColor: context.adapt(Color(0xFFF2F4F2)),
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 14,
              vertical: 12,
            ),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: context.colors.hairline,
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: context.colors.hairline,
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: BorderSide(
                color: context.adapt(Color(0xFF0F4D2E)),
                width: 1.5,
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildPasswordField() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'PASSWORD',
              style: AppTypography.style(
                AppTextRole.label,
                fontSize: 10.5,
                color: context.adapt(Color(0xFF404942)),
                letterSpacing: 0.8,
                height: 1.4,
              ),
            ),
            GestureDetector(
              onTap: () => context.go('/forgot-password'),
              child: Text(
                'Forgot password?',
                style: AppTypography.style(
                  AppTextRole.button,
                  fontSize: 12,
                  color: context.adapt(Color(0xFF0F4D2E)),
                  height: 1.4,
                  letterSpacing: 0,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        TextFormField(
          key: const ValueKey('provider-login-password-field'),
          controller: _passwordController,
          obscureText: _obscurePassword,
          style: AppTypography.style(
            AppTextRole.input,
            fontSize: 14,
            color: context.adapt(Color(0xFF1A1B1F)),
            height: 1.4,
            letterSpacing: 0,
          ),
          validator: (val) {
            if (val == null || val.isEmpty) return 'Enter your password.';
            return null;
          },
          decoration: InputDecoration(
            hintText: '••••••••••••',
            hintStyle: AppTypography.style(
              AppTextRole.placeholder,
              fontSize: 13,
              color: context.adapt(Color(0xFF707971)).withValues(alpha: 0.6),
              height: 1.4,
              letterSpacing: 0,
            ),
            prefixIcon: Icon(
              Icons.lock_outline_rounded,
              size: 18,
              color: context.adapt(Color(0xFF707971)),
            ),
            suffixIcon: IconButton(
              icon: Icon(
                _obscurePassword
                    ? Icons.visibility_rounded
                    : Icons.visibility_off_rounded,
                size: 18,
                color: context.adapt(Color(0xFF707971)),
              ),
              onPressed: () {
                setState(() => _obscurePassword = !_obscurePassword);
              },
            ),
            filled: true,
            fillColor: context.adapt(Color(0xFFF2F4F2)),
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 14,
              vertical: 12,
            ),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: context.colors.hairline,
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: context.colors.hairline,
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: BorderSide(
                color: context.adapt(Color(0xFF0F4D2E)),
                width: 1.5,
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildKeepSignedInRow(bool isOrg) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Row(
          children: [
            SizedBox(
              width: 20,
              height: 20,
              child: Checkbox(
                value: _rememberMe,
                onChanged: (v) => setState(() => _rememberMe = v ?? true),
                activeColor: context.adapt(Color(0xFF0F4D2E)),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Text(
              isOrg ? 'Remember this workstation' : 'Keep me signed in',
              style: AppTypography.style(
                AppTextRole.label,
                fontSize: 12,
                color: context.adapt(Color(0xFF404942)),
                height: 1.4,
                letterSpacing: 0,
              ),
            ),
          ],
        ),
        Flexible(
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                isOrg ? Icons.key_rounded : Icons.verified_user_rounded,
                size: 13,
                color: context.adapt(Color(0xFF0F4D2E)),
              ),
              const SizedBox(width: 4),
              Flexible(
                child: Text(
                  'Encrypted Session',
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.style(
                    AppTextRole.badge,
                    fontSize: 10.5,
                    color: context.adapt(Color(0xFF707971)),
                    height: 1.4,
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

  Widget _buildSubmitButton(bool isOrg, bool isLocked) {
    return SizedBox(
      height: 48,
      child: ElevatedButton(
        key: const ValueKey('provider-login-submit-button'),
        onPressed: (isLocked || _isLoading) ? null : _handleLogin,
        style: ElevatedButton.styleFrom(
          backgroundColor: context.adapt(Color(0xFF0F4D2E)),
          foregroundColor: context.adapt(Colors.white),
          disabledBackgroundColor: context.adapt(Color(0xFFDAD9DF)),
          elevation: 1,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
        child: _isLoading
            ? SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: context.adapt(Colors.white),
                ),
              )
            : Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    isOrg
                        ? 'Access Provider Console'
                        : 'Access Individual Provider Console',
                    style: AppTypography.style(
                      AppTextRole.button,
                      fontSize: 14,
                      height: 1.4,
                      letterSpacing: 0,
                    ),
                  ),
                  const SizedBox(width: 8),
                  const Icon(Icons.arrow_forward_rounded, size: 16),
                ],
              ),
      ),
    );
  }

  Widget _buildOrgAccreditationCallout() {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: context.adapt(Color(0xFFF2F4F2)),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'New endowment partner or educational foundation?',
                  style: AppTypography.style(
                    AppTextRole.body,
                    fontSize: 12,
                    color: context.adapt(Color(0xFF1A1B1F)),
                    height: 1.4,
                    letterSpacing: 0,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'SEC & BIR-verified institutional clearing status.',
                  style: AppTypography.style(
                    AppTextRole.caption,
                    fontSize: 11,
                    color: context.adapt(Color(0xFF404942)),
                    height: 1.4,
                    letterSpacing: 0,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          TextButton(
            onPressed: () => context.go('/become-provider?type=organization'),
            style: TextButton.styleFrom(
              backgroundColor: context.adapt(Colors.white),
              foregroundColor: context.adapt(Color(0xFF0F4D2E)),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
            child: Text(
              'Accreditation Fast Track →',
              style: AppTypography.style(
                AppTextRole.button,
                fontSize: 11.5,
                height: 1.4,
                letterSpacing: 0,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildIndividualOnboardingAccordion() {
    return Container(
      decoration: BoxDecoration(
        color: context.adapt(Color(0xFFF2F4F2)),
        borderRadius: BorderRadius.circular(14),
      ),
      padding: const EdgeInsets.all(14),
      child: Column(
        children: [
          InkWell(
            onTap: () {
              setState(() => _accordionExpanded = !_accordionExpanded);
            },
            borderRadius: BorderRadius.circular(10),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Want to sponsor a scholar independently?',
                        style: AppTypography.style(
                          AppTextRole.body,
                          fontSize: 12,
                          color: context.adapt(Color(0xFF404942)),
                          height: 1.4,
                          letterSpacing: 0,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              'Register as an Individual Provider (2-Step Quick Setup)',
                              style: AppTypography.style(
                                AppTextRole.cardTitle,
                                fontSize: 12.5,
                                color: context.adapt(Color(0xFF0F4D2E)),
                                height: 1.4,
                                letterSpacing: 0,
                              ),
                            ),
                          ),
                          Icon(
                            _accordionExpanded
                                ? Icons.expand_less_rounded
                                : Icons.expand_more_rounded,
                            size: 18,
                            color: context.adapt(Color(0xFF0F4D2E)),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                Container(
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(
                    color: context.adapt(Color(0xFFB3F1C6)).withValues(alpha: 0.4),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    Icons.person_add_rounded,
                    size: 17,
                    color: context.adapt(Color(0xFF0F4D2E)),
                  ),
                ),
              ],
            ),
          ),
          if (_accordionExpanded) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: context.adapt(Colors.white),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 20,
                    height: 20,
                    decoration: BoxDecoration(
                      color: context.adapt(Color(0xFF0F4D2E)),
                      shape: BoxShape.circle,
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      '1',
                      style: AppTypography.style(
                        AppTextRole.label,
                        fontSize: 10.5,
                        color: context.adapt(Colors.white),
                        height: 1.4,
                        letterSpacing: 0,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Personal Profile & Verification',
                          style: AppTypography.style(
                            AppTextRole.sectionTitle,
                            fontSize: 12,
                            color: context.adapt(Color(0xFF1A1B1F)),
                            height: 1.4,
                            letterSpacing: 0,
                          ),
                        ),
                        Text(
                          'Instant PhilSys National ID, passport, or alumni credential check with e-KYC instant validation.',
                          style: AppTypography.style(
                            AppTextRole.caption,
                            fontSize: 11,
                            color: context.adapt(Color(0xFF404942)),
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
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: context.adapt(Colors.white),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 20,
                    height: 20,
                    decoration: BoxDecoration(
                      color: context.adapt(Color(0xFF0F4D2E)),
                      shape: BoxShape.circle,
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      '2',
                      style: AppTypography.style(
                        AppTextRole.label,
                        fontSize: 10.5,
                        color: context.adapt(Colors.white),
                        height: 1.4,
                        letterSpacing: 0,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Giving Preferences & Scholar Match',
                          style: AppTypography.style(
                            AppTextRole.sectionTitle,
                            fontSize: 12,
                            color: context.adapt(Color(0xFF1A1B1F)),
                            height: 1.4,
                            letterSpacing: 0,
                          ),
                        ),
                        Text(
                          'Select STEM, Agriculture, or State University criteria, set recurring tranche amounts, and link instant wallets.',
                          style: AppTypography.style(
                            AppTextRole.caption,
                            fontSize: 11,
                            color: context.adapt(Color(0xFF404942)),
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
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: () => context.go('/become-provider?type=individual'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: context.adapt(Color(0xFFDEE4DE)),
                  foregroundColor: context.adapt(Color(0xFF0F4D2E)),
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                child: Text(
                  'Begin 2-Minute Onboarding Now →',
                  style: AppTypography.style(
                    AppTextRole.button,
                    fontSize: 12,
                    height: 1.4,
                    letterSpacing: 0,
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildRemittanceRails() {
    return Column(
      children: [
        Text(
          'SUPPORTED INSTANT REMITTANCE RAILS',
          style: AppTypography.style(
            AppTextRole.label,
            fontSize: 9.5,
            color: context.adapt(Color(0xFF707971)),
            letterSpacing: 0.8,
            height: 1.4,
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          alignment: WrapAlignment.center,
          children: [
            _railChip('GCash Verified', context.adapt(Color(0xFF0058BC))),
            _railChip('LandBank Direct', context.adapt(Color(0xFF0F4D2E))),
            _railChip('Maya', context.adapt(Color(0xFF0D9488))),
            _railChip('InstaPay / PESONet', context.adapt(Color(0xFF623A00))),
          ],
        ),
      ],
    );
  }

  Widget _railChip(String label, Color dotColor) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: context.adapt(Colors.white),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: context.colors.cardBorder),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(color: dotColor, shape: BoxShape.circle),
          ),
          const SizedBox(width: 6),
          Text(
            label,
            style: AppTypography.style(
              AppTextRole.badge,
              fontSize: 11,
              color: context.adapt(Color(0xFF1A1B1F)),
              height: 1.4,
              letterSpacing: 0,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFooter(bool isOrg) {
    return Column(
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.shield_outlined,
              size: 13,
              color: context.adapt(Color(0xFF0F4D2E)),
            ),
            const SizedBox(width: 5),
            Flexible(
              child: Text(
                'RA 10173 Philippine Data Privacy Act Compliant · Encrypted Identity Verification',
                textAlign: TextAlign.center,
                style: AppTypography.style(
                  AppTextRole.caption,
                  fontSize: 10,
                  color: context.adapt(Color(0xFF707971)),
                  height: 1.4,
                  letterSpacing: 0,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 6,
          runSpacing: 4,
          alignment: WrapAlignment.center,
          children: [
            Text(
              '© 2026 Scholaris Philippines',
              style: AppTypography.style(
                AppTextRole.caption,
                fontSize: 10.5,
                color: context.adapt(Color(0xFF707971)),
                height: 1.4,
                letterSpacing: 0,
              ),
            ),
            Text(
              '•',
              style: TextStyle(fontSize: 10, color: context.adapt(Color(0xFF707971))),
            ),
            Text(
              'Privacy Charter',
              style: AppTypography.style(
                AppTextRole.navigation,
                fontSize: 10.5,
                color: context.adapt(Color(0xFF707971)),
                height: 1.4,
                letterSpacing: 0,
              ),
            ),
            Text(
              '•',
              style: TextStyle(fontSize: 10, color: context.adapt(Color(0xFF707971))),
            ),
            Text(
              'Legal Terms',
              style: AppTypography.style(
                AppTextRole.navigation,
                fontSize: 10.5,
                color: context.adapt(Color(0xFF707971)),
                height: 1.4,
                letterSpacing: 0,
              ),
            ),
            Text(
              '•',
              style: TextStyle(fontSize: 10, color: context.adapt(Color(0xFF707971))),
            ),
            Text(
              isOrg ? 'Security Disclosure' : 'Program Terms',
              style: AppTypography.style(
                AppTextRole.navigation,
                fontSize: 10.5,
                color: context.adapt(Color(0xFF707971)),
                height: 1.4,
                letterSpacing: 0,
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'Compliance Rails: RA 10173 Philippine Data Privacy Act',
              style: AppTypography.style(
                AppTextRole.caption,
                fontSize: 9.5,
                color: context.adapt(Color(0xFF707971)),
                height: 1.4,
                letterSpacing: 0,
              ),
            ),
            Text(
              isOrg
                  ? 'Scholaris Institutional Security Architecture'
                  : 'Scholaris Individual Provider Portal',
              style: AppTypography.style(
                AppTextRole.caption,
                fontSize: 9.5,
                color: context.adapt(Color(0xFF707971)),
                height: 1.4,
                letterSpacing: 0,
              ),
            ),
          ],
        ),
      ],
    );
  }
}
