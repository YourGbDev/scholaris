import 'package:scholaris/shared/theme/scholaris_colors.dart';
// lib/features/provider/presentation/individual/individual_settings_tab.dart
//
// Personal benefactor Profile & settings: your details, verification and
// notification status, the console view mode, and sign out (last).

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:scholaris/features/auth/controllers/auth_controller.dart';
import 'package:scholaris/features/profile/providers/profile_setup_provider.dart';
import 'package:scholaris/shared/widgets/logout_confirmation_dialog.dart';
import 'package:scholaris/shared/widgets/mascot_pose_view.dart';

import '../../../../core/auth/landing_redirect.dart';
import '../../providers/provider_type_provider.dart';
import '../workspace/ws_components.dart';
import '../workspace/ws_appearance.dart';
import '../workspace/ws_settings_parts.dart';
import '../workspace/ws_tokens.dart';

final individualProfileNameSaverProvider =
    Provider<Future<void> Function(String)>((ref) {
      return (name) async {
        final client = Supabase.instance.client;
        final user = client.auth.currentUser;
        if (user == null) {
          throw const AuthException('Sign in again to save your profile.');
        }
        await client
            .from('profiles')
            .update({'full_name': name})
            .eq('id', user.id)
            .select('id')
            .single();
      };
    });

class IndividualSettingsTab extends ConsumerStatefulWidget {
  const IndividualSettingsTab({super.key});

  @override
  ConsumerState<IndividualSettingsTab> createState() =>
      _IndividualSettingsTabState();
}

class _IndividualSettingsTabState extends ConsumerState<IndividualSettingsTab> {
  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _bioController = TextEditingController();

  bool _isSaving = false;
  bool _initialized = false;

  /// The provider-type switch exists for evaluation/demo; it stays collapsed
  /// by default (as before the redesign) so individuals don't open the
  /// organization console by accident.
  bool _showWorkspaceOptions = false;
  final _nameForm = GlobalKey<FormState>();
  String? _saveError;

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _bioController.dispose();
    super.dispose();
  }

  void _initFields(String fullName, String? email) {
    if (!_initialized) {
      _nameController.text = fullName;
      _emailController.text = email ?? '';
      _bioController.text = '';
      _initialized = true;
    }
  }

  Future<void> _handleSave() async {
    if (_isSaving || !_nameForm.currentState!.validate()) return;
    if (ref.read(currentUserIdProvider) == null) {
      setState(
        () => _saveError =
            'Your session ended. Sign in again to save your profile.',
      );
      return;
    }
    setState(() {
      _isSaving = true;
      _saveError = null;
    });
    try {
      await ref.read(individualProfileNameSaverProvider)(
        _nameController.text.trim(),
      );
      ref.invalidate(currentProfileProvider);
      if (!mounted) return;
      showWsToast(context, 'Your profile is up to date.');
    } on AuthException {
      if (!mounted) return;
      setState(
        () => _saveError =
            'Your session ended. Sign in again to save your profile.',
      );
    } catch (_) {
      if (!mounted) return;
      setState(
        () => _saveError = 'Your profile could not be saved. Check your connection and try again.',
      );
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Future<void> _signOut() async {
    final confirmed = await showLogoutConfirmationDialog(context);
    if (confirmed) {
      await handleProviderSignOut();
    }
  }

  @override
  Widget build(BuildContext context) {
    final profileAsync = ref.watch(currentProfileProvider);
    final activeType = ref.watch(activeProviderTypeProvider);
    final profile = profileAsync.valueOrNull;

    const header = WsPageHeader(
      title: 'Profile & settings',
      subtitle:
          'Keep your details up to date and manage how you use Scholaris.',
    );

    if (profileAsync.isLoading) {
      return const WsPage(
        maxWidth: 720,
        children: [header, SizedBox(height: 32), WsLoadingRows(count: 3)],
      );
    }
    if (profileAsync.hasError || profile == null) {
      return WsPage(
        maxWidth: 720,
        children: [
          header,
          const SizedBox(height: 32),
          WsError(
            message: 'Your profile could not load.',
            onRetry: () => ref.invalidate(currentProfileProvider),
          ),
        ],
      );
    }

    _initFields(profile.fullName, profile.email);
    final displayName = profile.fullName.trim().isEmpty
        ? 'Benefactor'
        : profile.fullName.trim();
    final guide = getMascotName(gender: profile.gender);

    Widget section(String title, Widget body, {String? meta}) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        WsSectionHeader(title: title, meta: meta),
        body,
      ],
    );

    return WsPage(
      maxWidth: 720,
      children: [
        header,
        const SizedBox(height: 32),
        section(
          'Your profile',
          SettingsGroup(
            children: [
              _ProfileIntro(name: displayName, guide: guide),
              const SizedBox(height: 20),
              Form(
                key: _nameForm,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Full name / display title',
                      style: WsText.label(context.adapt(WsColors.n700)),
                    ),
                    const SizedBox(height: 6),
                    TextFormField(
                      controller: _nameController,
                      enabled: !_isSaving,
                      maxLength: 100,
                      cursorColor: context.adapt(WsColors.n900),
                      validator: (value) =>
                          value == null || value.trim().isEmpty
                          ? 'Enter your display name'
                          : value.trim().length > 100
                          ? 'Use 100 characters or fewer'
                          : null,
                      style: WsText.body(context.adapt(WsColors.n900)),
                      decoration: wsInputDecoration(hint: 'Your name', context: context).copyWith(
                        counterText: '',
                        helperText:
                            'Students see this name on your scholarships.',
                        helperStyle: WsText.small(context.adapt(WsColors.n500)),
                        errorStyle: WsText.small(context.adapt(WsColors.red700)),
                        errorBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.all(
                            Radius.circular(WsRadius.control),
                          ),
                          borderSide: BorderSide(color: context.adapt(WsColors.red600)),
                        ),
                        focusedErrorBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.all(
                            Radius.circular(WsRadius.control),
                          ),
                          borderSide: BorderSide(color: context.adapt(WsColors.red600)),
                        ),
                        disabledBorder: wsInputDecoration(context: context).enabledBorder,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              SettingsField(
                label: 'Email',
                controller: _emailController,
                readOnly: true,
              ),
              const SizedBox(height: 16),
              SettingsField(
                label: 'Personal statement (not available yet)',
                controller: _bioController,
                readOnly: true,
                maxLines: 3,
                hint: 'Coming soon',
              ),
              if (_saveError != null)
                Padding(
                  padding: const EdgeInsets.only(top: 16),
                  child: Semantics(
                    liveRegion: true,
                    child: Text(
                      _saveError!,
                      style: WsText.body(context.adapt(WsColors.red700)),
                    ),
                  ),
                ),
              const SizedBox(height: 20),
              Align(
                alignment: Alignment.centerLeft,
                child: WsButton.primary(
                  label: 'Save profile changes',
                  icon: Icons.check_rounded,
                  busy: _isSaving,
                  onPressed: _handleSave,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 40),
        section(
          'Verification',
          const WsList(
            children: [
              SettingsInfoRow(
                title: 'Benefactor verification',
                body: 'Identity documents cannot be uploaded in this workspace yet.',
                trailing: WsBadge('Not recorded', tone: WsTone.muted),
              ),
            ],
          ),
        ),
        const SizedBox(height: 40),
        section(
          'Notifications',
          const WsList(
            children: [
              SettingsInfoRow(
                title: 'Notification preferences',
                body: 'Notification preferences are not available yet.',
                trailing: WsBadge(
                  'Not available',
                  tone: WsTone.muted,
                  dot: false,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 40),
        section(
          'Account',
          WsList(
            children: [
              WsRow(
                onTap: () => setState(
                  () => _showWorkspaceOptions = !_showWorkspaceOptions,
                ),
                semanticLabel: 'Workspace options',
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Workspace options', style: WsText.rowTitle(context.adapt(WsColors.n900))),
                          Text('Provider view settings', style: WsText.small(context.adapt(WsColors.n500))),
                        ],
                      ),
                    ),
                    Icon(
                      _showWorkspaceOptions
                          ? Icons.expand_less_rounded
                          : Icons.expand_more_rounded,
                      size: 18,
                      color: context.adapt(WsColors.n400),
                    ),
                  ],
                ),
              ),
              if (_showWorkspaceOptions)
                SettingsInfoRow(
                  title: 'Console view mode',
                  body: 'Switch between the individual benefactor view and the organization console.',
                  trailing: WsSegmented<String>(
                    value: activeType,
                    onChanged: (v) => setProviderType(ref, v),
                    segments: const [
                      WsSegment('individual', 'Individual'),
                      WsSegment('organization', 'Organization'),
                    ],
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 40),
        const WsAppearanceSetting(),
        const SizedBox(height: 40),
        section(
          'Sign out',
          Container(
            decoration: BoxDecoration(
              color: context.adapt(Colors.white),
              borderRadius: BorderRadius.circular(WsRadius.panel),
              border: Border.all(color: context.adapt(WsColors.red200)),
            ),
            clipBehavior: Clip.antiAlias,
            child: SettingsInfoRow(
              title: 'Sign out of your benefactor portal',
              body: 'You can sign back in any time with your email.',
              trailing: WsButton(
                label: 'Sign out',
                icon: Icons.logout_rounded,
                small: true,
                onPressed: _signOut,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// A warm hello with the gender-matched guide (still image, one per screen).
class _ProfileIntro extends StatelessWidget {
  const _ProfileIntro({required this.name, required this.guide});
  final String name;
  final String guide;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.center,
    children: [
      const ExcludeSemantics(
        child: MascotPoseView(pose: MascotPose.celebrating, height: 96),
      ),
      const SizedBox(width: 16),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Hello, $name', style: WsText.rowTitle(context.adapt(WsColors.n900))),
            const SizedBox(height: 2),
            Text(
              '$guide is glad you are helping students reach their goals.',
              style: WsText.small(context.adapt(WsColors.n500)),
            ),
          ],
        ),
      ),
    ],
  );
}
