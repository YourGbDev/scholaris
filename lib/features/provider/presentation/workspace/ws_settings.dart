// Workspace Settings: left-aligned, max 720px, headed groups of fields and
// rows. Only the organization name is persisted today; other fields stay
// visible but unavailable, exactly as before.

import 'package:scholaris/shared/theme/scholaris_colors.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:scholaris/features/auth/controllers/auth_controller.dart';
import 'package:scholaris/features/profile/providers/profile_setup_provider.dart';
import 'package:scholaris/features/scholarships/models/scholarship.dart';

import '../../../../core/auth/landing_redirect.dart';
import '../../../../shared/theme/app_motion.dart';
import '../../providers/provider_scholarships_provider.dart';
import 'ws_appearance.dart';
import 'ws_components.dart';
import 'ws_settings_parts.dart';
import 'ws_tokens.dart';

class WsSettings extends ConsumerStatefulWidget {
  const WsSettings({super.key});

  @override
  ConsumerState<WsSettings> createState() => _WsSettingsState();
}

class _WsSettingsState extends ConsumerState<WsSettings> {
  final _legalEntityNameController = TextEditingController();
  final _secRegController = TextEditingController();
  final _tinController = TextEditingController();
  final _websiteController = TextEditingController();
  final _addressController = TextEditingController();
  final _missionController = TextEditingController();
  final _repNameController = TextEditingController();
  final _repTitleController = TextEditingController();
  final _emailController = TextEditingController();
  final _phoneController = TextEditingController();

  final _scrollController = ScrollController();
  final _keys = List.generate(5, (_) => GlobalKey());
  int _section = 0;

  // Notification preferences are display-only until the backend supports them.
  bool _alertGwa150 = true;
  bool _weeklyDigest = true;
  bool _duplicateLrnAlert = true;
  bool _smsClearanceReminders = false;

  bool _isSaving = false;
  bool _initialized = false;

  @override
  void dispose() {
    _legalEntityNameController.dispose();
    _secRegController.dispose();
    _tinController.dispose();
    _websiteController.dispose();
    _addressController.dispose();
    _missionController.dispose();
    _repNameController.dispose();
    _repTitleController.dispose();
    _emailController.dispose();
    _phoneController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _initFields(String fullName, String? email, String? phone) {
    if (!_initialized) {
      _legalEntityNameController.text = fullName.isNotEmpty ? fullName : 'Organization';
      // Registration/address fields are unrecorded; they stay empty with honest hints.
      _secRegController.text = '';
      _tinController.text = '';
      _websiteController.text = '';
      _addressController.text = '';
      _missionController.text = '';
      _repNameController.text = '';
      _repTitleController.text = '';
      _emailController.text = email ?? '';
      _phoneController.text = phone ?? '';
      _initialized = true;
    }
  }

  void _resetFields() {
    final profile = ref.read(currentProfileProvider).valueOrNull;
    setState(() {
      _legalEntityNameController.text = profile?.fullName ?? 'Organization';
      _secRegController.text = '';
      _tinController.text = '';
      _websiteController.text = '';
      _addressController.text = '';
      _missionController.text = '';
      _repNameController.text = '';
      _emailController.text =
          ref.read(currentUserEmailProvider) ?? profile?.email ?? '';
      _phoneController.text = '';
      _alertGwa150 = true;
      _weeklyDigest = true;
      _duplicateLrnAlert = true;
      _smsClearanceReminders = false;
    });
    showWsToast(context, 'Draft discarded. Reverted to saved database state.');
  }

  Future<void> _handleSave() async {
    if (_isSaving) return;
    if (_legalEntityNameController.text.trim().isEmpty) {
      showWsToast(context, 'Enter an organization name before saving.', error: true);
      return;
    }
    setState(() => _isSaving = true);
    try {
      final client = Supabase.instance.client;
      final user = client.auth.currentUser;
      if (user == null) {
        throw StateError('Please sign in to save your profile.');
      }
      // Only verified, available fields are saved to the profiles table.
      final updates = <String, dynamic>{
        'full_name': _legalEntityNameController.text.trim(),
      };
      await client
          .from('profiles')
          .update(updates)
          .eq('id', user.id)
          .select('id')
          .single();
      ref.invalidate(currentProfileProvider);

      if (!mounted) return;
      showWsToast(context, 'Organization name saved.');
    } catch (e) {
      if (!mounted) return;
      showWsToast(
        context,
        'Could not save the organization name. Your changes are still here; try again.',
        error: true,
      );
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  void _scrollToSection(int index) {
    setState(() => _section = index);
    final target = _keys[index].currentContext;
    if (target != null) {
      Scrollable.ensureVisible(
        target,
        duration: isReducedMotion(context) ? Duration.zero : const Duration(milliseconds: 250),
        curve: WsMotion.easeOut,
      );
    }
  }

  Future<void> _signOut() async {
    final confirmed = await showWsConfirm(
      context,
      title: 'Sign out of all consoles?',
      message: 'You will be signed out and returned to the Scholaris landing page.',
      confirmLabel: 'Sign out',
    );
    if (confirmed) {
      await handleProviderSignOut();
    }
  }

  Widget _section_(int index, String title, Widget body, {String? meta}) =>
      Column(
        key: _keys[index],
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          WsSectionHeader(title: title, meta: meta),
          body,
        ],
      );

  @override
  Widget build(BuildContext context) {
    final profileAsync = ref.watch(currentProfileProvider);
    final myScholarshipsAsync = ref.watch(providerScholarshipsProvider);

    final profile = profileAsync.valueOrNull;
    final userEmail = ref.watch(currentUserEmailProvider) ?? profile?.email ?? '';
    if (profileAsync.hasValue) {
      _initFields(profile?.fullName ?? '', userEmail, null);
    }

    final orgName = (profile?.fullName.trim().isNotEmpty == true)
        ? profile!.fullName.trim()
        : 'Organization';

    // Live total of listed program award amounts.
    final scholarships = myScholarshipsAsync.valueOrNull ?? [];
    final programTotal = scholarships.fold<int>(0, (sum, s) => sum + s.awardAmount);

    return WsPage(
      maxWidth: 720,
      controller: _scrollController,
      children: [
        const WsPageHeader(
          title: 'Settings',
          subtitle:
              'Save your organization name. Other profile fields, contact phone and notification preferences are not available yet.',
        ),
        const SizedBox(height: 24),
        Align(
          alignment: Alignment.centerLeft,
          child: WsSegmented<int>(
            value: _section,
            onChanged: _scrollToSection,
            segments: const [
              WsSegment(0, 'Profile'),
              WsSegment(1, 'Representative'),
              WsSegment(2, 'Verification'),
              WsSegment(3, 'Notifications'),
              WsSegment(4, 'Account'),
            ],
          ),
        ),
        const SizedBox(height: 32),
        _section_(
          0,
          'Organization profile',
          SettingsGroup(
            children: [
              _SealRow(orgName: orgName),
              const SizedBox(height: 20),
              SettingsField(
                label: 'Legal entity name',
                controller: _legalEntityNameController,
              ),
              const SizedBox(height: 16),
              SettingsPair(
                SettingsField(
                  label: 'SEC registration number',
                  controller: _secRegController,
                  hint: 'Not yet registered / incomplete',
                  enabled: false,
                ),
                SettingsField(
                  label: 'Tax identification number (TIN)',
                  controller: _tinController,
                  hint: 'Not yet provided',
                  enabled: false,
                ),
              ),
              const SizedBox(height: 16),
              SettingsField(
                label: 'Official organization website',
                controller: _websiteController,
                hint: 'example.org (not yet provided)',
                enabled: false,
              ),
              const SizedBox(height: 16),
              SettingsField(
                label: 'Registered corporate address',
                controller: _addressController,
                hint: 'Not yet provided (corporate address unlisted)',
                enabled: false,
              ),
              const SizedBox(height: 16),
              SettingsField(
                label: 'Mission statement & granting mandate',
                controller: _missionController,
                hint:
                    'Enter your organization\'s mission statement and granting mandate for Filipino scholars (up to 500 characters)...',
                enabled: false,
                maxLines: 4,
                onChanged: (_) => setState(() {}),
                trailing: Text(
                  '${_missionController.text.length} / 500',
                  style: WsText.tabular(WsText.small(context.adapt(WsColors.n400))),
                ),
              ),
              const SizedBox(height: 20),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  WsButton.primary(
                    label: 'Save organization name',
                    busy: _isSaving,
                    onPressed: _initialized ? _handleSave : null,
                  ),
                  WsButton(
                    label: 'Discard draft',
                    variant: WsButtonVariant.ghost,
                    onPressed: _isSaving ? null : _resetFields,
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 40),
        _section_(
          1,
          'Authorized representative',
          SettingsGroup(
            children: [
              SettingsPair(
                SettingsField(
                  label: 'Representative legal name',
                  controller: _repNameController,
                  hint: 'Lead administrator (not yet specified)',
                  enabled: false,
                ),
                SettingsField(
                  label: 'Designation / executive title',
                  controller: _repTitleController,
                  hint: 'Lead grant administrator',
                  enabled: false,
                ),
              ),
              const SizedBox(height: 16),
              SettingsPair(
                SettingsField(
                  label: 'Work email address',
                  controller: _emailController,
                  readOnly: true,
                  trailing: const WsBadge('Verified', tone: WsTone.success),
                ),
                SettingsField(
                  label: 'Official telephone / extension',
                  controller: _phoneController,
                  hint: 'Not yet provided',
                  enabled: false,
                ),
              ),
              const SizedBox(height: 20),
              const _PkiRow(),
            ],
          ),
        ),
        const SizedBox(height: 40),
        _section_(2, 'Verification', SettingsVerification(programTotal: programTotal)),
        const SizedBox(height: 40),
        _section_(
          3,
          'Notifications',
          SettingsNotifications(
            alertGwa: _alertGwa150,
            weeklyDigest: _weeklyDigest,
            duplicateLrn: _duplicateLrnAlert,
            smsReminders: _smsClearanceReminders,
          ),
        ),
        const SizedBox(height: 40),
        _section_(
          4,
          'Account',
          SettingsAccount(
            onContactSupport: () => showWsToast(
              context,
              'Contact institutional support at support@scholaris.ph',
            ),
          ),
        ),
        const SizedBox(height: 40),
        const WsAppearanceSetting(),
        const SizedBox(height: 40),
        const WsSectionHeader(title: 'Danger zone'),
        SettingsDangerZone(onSignOut: _signOut),
      ],
    );
  }
}

class _SealRow extends StatelessWidget {
  const _SealRow({required this.orgName});
  final String orgName;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, c) {
      final text = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text('Organization seal & insignia', style: WsText.rowTitle(context.adapt(WsColors.n900))),
              const WsBadge('Demo seal', tone: WsTone.muted, dot: false),
            ],
          ),
          const SizedBox(height: 2),
          Text(
            'PNG, SVG or WEBP vector format. Recommended 800x800px. Appears on formal grant offer letters and certifications.',
            style: WsText.small(context.adapt(WsColors.n500)),
          ),
          const SizedBox(height: 10),
          const Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              WsButton(label: 'Upload unavailable', small: true, onPressed: null),
              WsButton(
                label: 'Remove unavailable',
                small: true,
                variant: WsButtonVariant.ghost,
                onPressed: null,
              ),
            ],
          ),
        ],
      );
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Column(
            children: [
              WsAvatar(name: orgName, size: 56),
              const SizedBox(height: 6),
              Text('NCR, PH', style: WsText.small(context.adapt(WsColors.n400))),
            ],
          ),
          const SizedBox(width: 16),
          Expanded(child: text),
        ],
      );
    },
  );
}

class _PkiRow extends StatelessWidget {
  const _PkiRow();

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: context.adapt(WsColors.n50),
      borderRadius: BorderRadius.circular(WsRadius.control),
      border: Border.all(color: context.adapt(WsColors.n200)),
    ),
    child: Wrap(
      spacing: 16,
      runSpacing: 10,
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Registered digital PKI signature', style: WsText.rowTitle(context.adapt(WsColors.n900))),
              const SizedBox(height: 2),
              Text(
                'Digital signature: not enrolled with PNPKI • pending administrative registration',
                style: WsText.small(context.adapt(WsColors.n500)),
              ),
            ],
          ),
        ),
        const WsButton(label: 'Registration unavailable', small: true, onPressed: null),
      ],
    ),
  );
}
