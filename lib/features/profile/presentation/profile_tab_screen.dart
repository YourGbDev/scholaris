import 'package:scholaris/features/profile/models/academic_level.dart';
import 'package:scholaris/shared/theme/app_typography.dart';
import 'package:scholaris/features/home/presentation/widgets/student_tab_entrance.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:scholaris/features/account/presentation/account_settings_screen.dart';
import 'package:scholaris/features/applications/presentation/applications_screen.dart';
import 'package:scholaris/features/applications/presentation/widgets/document_upload_sheet.dart';
import 'package:scholaris/features/vault/presentation/vault_screen.dart';
import 'package:scholaris/features/dashboard/presentation/widgets/student_notifications_sheet.dart';
import 'package:scholaris/shared/theme/app_motion.dart';
import 'package:scholaris/shared/theme/app_theme.dart';
import 'package:scholaris/shared/widgets/logout_confirmation_dialog.dart';
import 'package:scholaris/shared/widgets/responsive_container.dart';
import 'package:scholaris/shared/widgets/scholaris_logo.dart';
import 'package:scholaris/shared/widgets/state_views.dart';

import '../models/residency.dart';
import '../models/student_profile.dart';
import '../providers/avatar_provider.dart';
import '../providers/profile_setup_provider.dart';
import '../services/matching_power_service.dart';
import 'matching_power_sheet.dart';
import 'widgets/avatar_display.dart';
import 'widgets/avatar_selector_sheet.dart';
import 'widgets/showcase_card.dart';
import 'widgets/sponsor_opt_in_card.dart';

class ProfileTabScreen extends ConsumerWidget {
  const ProfileTabScreen({
    super.key,
    this.guideTargets = const [],
    this.scrollController,
  });
  final List<GlobalKey> guideTargets;
  final ScrollController? scrollController;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profileAsync = ref.watch(currentProfileProvider);

    return Scaffold(
      backgroundColor: context.colors.canvas,
      body: SafeArea(
        bottom: false,
        child: ResponsiveContainer(
          child: profileAsync.when(
            loading: () => StudentTabReveal(
              order: 3,
              child: CrossFadeLoading(
                isLoading: true,
                skeleton: _buildProfileSkeleton(context),
                child: const SizedBox.shrink(),
              ),
            ),
            error: (error, stackTrace) => StudentTabReveal(
              order: 3,
              child: ErrorView(
                message: 'We could not load your profile.',
                onRetry: () => ref.invalidate(currentProfileProvider),
              ),
            ),
            data: (profile) => profile == null
                ? const StudentTabReveal(
                    order: 3,
                    child: EmptyView(
                      icon: Icons.person_outline_rounded,
                      title: 'No profile yet',
                      message: 'Complete your profile to start matching.',
                    ),
                  )
                : _buildProfileContent(context, ref, profile),
          ),
        ),
      ),
    );
  }

  Widget _buildProfileSkeleton(BuildContext context) {
    return SingleChildScrollView(
      physics: const AppleBouncingScrollPhysics(),
      padding: EdgeInsets.fromLTRB(
        20,
        16,
        20,
        MediaQuery.of(context).padding.bottom + 64 + 16,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: const [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              SkeletonBand(width: 120, height: 24, borderRadius: 6),
              SkeletonBand(width: 32, height: 32, borderRadius: 16),
            ],
          ),
          SizedBox(height: 24),
          SkeletonBand(width: 150, height: 28, borderRadius: 6),
          SizedBox(height: 12),
          SkeletonBand(height: 140, borderRadius: kRadiusCard),
          SizedBox(height: 12),
          SkeletonBand(height: 120, borderRadius: kRadiusCard),
          SizedBox(height: 24),
          SkeletonBand(height: 160, borderRadius: kRadiusCard),
        ],
      ),
    );
  }

  Widget _buildProfileContent(
    BuildContext context,
    WidgetRef ref,
    StudentProfile profile,
  ) {
    return SingleChildScrollView(
      controller: scrollController,
      physics: const AppleBouncingScrollPhysics(),
      padding: EdgeInsets.fromLTRB(
        20,
        16,
        20,
        MediaQuery.of(context).padding.bottom + 64 + 16,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Stitch Top Bar
          StudentTabReveal(
            order: 0,
            immediate: true,
            child: _buildTopBar(context),
          ),
          const SizedBox(height: 24),

          // Section Title & Settings Button
          StudentTabReveal(
            order: 0,
            immediate: true,
            child: _buildHeader(context),
          ),
          const SizedBox(height: 12),

          // Profile Hero Card
          StudentTabReveal(
            order: 1,
            structural: true,
            child: _buildHeroCard(context, ref, profile),
          ),
          const SizedBox(height: 12),

          // Matching Power Milestone Card
          StudentTabReveal(
            order: 2,
            structural: true,
            child: _ProfileMilestoneCard(profile: profile),
          ),
          const SizedBox(height: 24),

          // Verified Credentials Section (3 Stitch Cards)
          _buildVerifiedCredentials(context, profile),
          const SizedBox(height: 12),

          // Optional showcase and sponsor discoverability (never counted
          // toward profile completeness).
          ShowcaseCard(profile: profile),
          const SizedBox(height: 12),
          SponsorOptInCard(profile: profile),
          const SizedBox(height: 24),

          // Documents & Quick Actions Section
          _buildDocumentsAndQuickActions(context),
          const SizedBox(height: 24),

          // Account & Settings Section
          _buildAccountSection(
            context,
            showVault: ref.watch(documentUploadLiveProvider),
          ),
        ],
      ),
    );
  }

  Widget _buildTopBar(BuildContext context) {
    final actions = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(
          tooltip: 'Notifications',
          icon: const Icon(Icons.notifications_none_rounded, size: 20),
          color: context.colors.textSecondary,
          constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
          onPressed: () => showStudentNotificationsSheet(context),
        ),
      ],
    );
    if (MediaQuery.textScalerOf(context).scale(18) > 25) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const ScholarisLogo(compact: true),
          Align(alignment: Alignment.centerRight, child: actions),
        ],
      );
    }
    return Row(
      children: [
        const Expanded(child: ScholarisLogo(compact: true)),
        const SizedBox(width: 8),
        actions,
      ],
    );
  }

  Widget _buildHeader(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(
          child: StudentTabReveal(
            order: 0,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'My profile',
                  style: AppTypography.style(
                    AppTextRole.screenTitle,
                    fontSize: 20,
                    color: context.colors.onSurface,
                    height: 1.25,
                    letterSpacing: -0.3,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'Your details and account',
                  style: AppTypography.style(
                    AppTextRole.caption,
                    fontSize: 12,
                    color: context.adapt(kOnSurfaceVariant),
                    height: 1.4,
                    letterSpacing: 0,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildHeroCard(
    BuildContext context,
    WidgetRef ref,
    StudentProfile profile,
  ) {
    final avatarState = ref.watch(avatarProvider(profile.id));
    final identity = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          profile.fullName,
          style: AppTypography.style(
            AppTextRole.cardTitle,
            fontSize: 17,
            color: context.colors.onSurface,
            height: 1.25,
            letterSpacing: -0.15,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          (profile.school != null && profile.school!.trim().isNotEmpty)
              ? profile.school!
              : 'Institution not set',
          style: AppTypography.style(
            AppTextRole.subtitle,
            fontSize: 13,
            color: context.adapt(kOnSurfaceVariant),
            height: 1.4,
            letterSpacing: 0,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          '${profile.course} (${yearLevelLabel(profile.yearLevel)})',
          style: AppTypography.style(
            AppTextRole.subtitle,
            fontSize: 12,
            color: context.colors.textSecondary,
            height: 1.4,
            letterSpacing: 0,
          ),
        ),
      ],
    );
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: context.colors.cardDecoration,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          LayoutBuilder(
            builder: (context, constraints) {
              final stackIdentity =
                  MediaQuery.textScalerOf(context).scale(14) > 20;
              return Wrap(
                spacing: 14,
                runSpacing: 12,
                children: [
                  AvatarDisplay(
                    key: const ValueKey('profile-hero-avatar'),
                    avatarId: avatarState.avatarId,
                    isRealPhoto: avatarState.isRealPhoto,
                    photoPath: avatarState.photoPath,
                    size: 64,
                    showEditOverlay: true,
                    onTap: () => AvatarSelectorSheet.show(context, profile.id),
                  ),
                  SizedBox(
                    width: stackIdentity
                        ? constraints.maxWidth
                        : constraints.maxWidth - 78,
                    child: identity,
                  ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildVerifiedCredentials(
    BuildContext context,
    StudentProfile profile,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Section Header
        StudentTabReveal(
          order: 2,
          structural: true,
          child: Text(
            'Profile details',
            style: AppTypography.style(
              AppTextRole.sectionTitle,
              fontSize: 17,
              color: context.colors.onSurface,
              height: 1.4,
              letterSpacing: 0,
            ),
          ),
        ),
        const SizedBox(height: 12),

        // Card 1: Academic Information
        StudentTabReveal(
          order: 1,
          child: KeyedSubtree(
            key: guideTargets.isNotEmpty ? guideTargets[0] : null,
            child: _buildAcademicCard(context, profile),
          ),
        ),
        const SizedBox(height: 12),

        // Card 2: Location & Residency
        StudentTabReveal(
          order: 2,
          child: KeyedSubtree(
            key: guideTargets.length > 1 ? guideTargets[1] : null,
            child: _buildLocationCard(context, profile),
          ),
        ),
        const SizedBox(height: 12),

        // Card 3: Financial Background
        StudentTabReveal(
          order: 3,
          child: KeyedSubtree(
            key: guideTargets.length > 2 ? guideTargets[2] : null,
            child: _buildFinancialCard(context, profile),
          ),
        ),
      ],
    );
  }

  Widget _buildAcademicCard(BuildContext context, StudentProfile profile) {
    return _buildDetailsCard(context, 
      title: 'Academic information',
      icon: Icons.school_outlined,
      onEdit: () => context.go('/profile-setup/academic'),
      children: [
        _buildGridItem(context, 
          label: 'Reported grade',
          value: profile.gpa > 0
              ? profile.gpa.toStringAsFixed(2)
              : 'Not provided',
          subtitle: [
            if (GpaBasis.fromCode(profile.gpaBasis) case final basis?)
              basis.label,
            if (profile.gpaScale != null) gradingScaleLabel(profile.gpaScale),
          ].join(' · '),
        ),
        _buildGridItem(context,
          label: isSeniorHighLevel(profile.yearLevel)
              ? 'Strand'
              : 'Course / degree program',
          value: profile.course.trim().isNotEmpty
              ? profile.course
              : 'Not provided',
          subtitle: '',
        ),
        _buildGridItem(context, 
          label: 'Year level',
          value: profile.yearLevel > 0
              ? yearLevelLabel(profile.yearLevel)
              : 'Not provided',
          subtitle: '',
        ),
        _buildGridItem(context, 
          label: 'School or university',
          value: profile.school?.trim().isNotEmpty == true
              ? profile.school!
              : 'Not provided',
          subtitle: '',
        ),
      ],
    );
  }

  Widget _buildLocationCard(BuildContext context, StudentProfile profile) {
    final barangayCity = [
      cleanPlaceName(profile.barangay),
      cleanPlaceName(profile.cityMunicipality),
    ].whereType<String>().join(', ');
    final address = [
      barangayCity,
      profile.province,
    ].whereType<String>().where((value) => value.trim().isNotEmpty).join(', ');
    return _buildDetailsCard(context, 
      title: 'Location & residency',
      icon: Icons.location_on_outlined,
      onEdit: () => context.go('/profile-setup/financial'),
      children: [
        _buildGridItem(context, 
          label: 'Barangay, city / municipality & province',
          value: address.isNotEmpty ? address : 'Not added (optional)',
          subtitle: '',
        ),
        _buildGridItem(context, 
          label: 'Region',
          value: profile.region.trim().isNotEmpty
              ? profile.region
              : 'Not provided',
          subtitle: '',
        ),
      ],
    );
  }

  Widget _buildFinancialCard(BuildContext context, StudentProfile profile) {
    final demographics = [
      if (profile.isIndigenous) 'Indigenous Peoples (IP)',
      if (profile.hasDisability) 'Person with Disability (PWD)',
    ].join(', ');
    return _buildDetailsCard(context, 
      title: 'Financial background',
      icon: Icons.account_balance_outlined,
      onEdit: () => context.go('/profile-setup/financial'),
      children: [
        _buildGridItem(context, 
          label: 'Monthly family income',
          value: _incomeLabel(profile),
          subtitle: 'Scholarship requirements vary by program.',
        ),
        _buildGridItem(context, 
          label: 'Self-declared demographic details',
          value: demographics.isNotEmpty
              ? demographics
              : 'No special demographic status declared',
          subtitle: '',
        ),
      ],
    );
  }

  Widget _buildDetailsCard(BuildContext context, {
    required String title,
    required IconData icon,
    required VoidCallback onEdit,
    required List<Widget> children,
  }) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: context.colors.cardDecoration,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 20, color: context.colors.textSecondary),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  title,
                  style: AppTypography.style(
                    AppTextRole.cardTitle,
                    fontSize: 15,
                    color: context.colors.onSurface,
                    height: 1.4,
                    letterSpacing: 0,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              _buildEditBadge(context, onTap: onEdit),
            ],
          ),
          const SizedBox(height: 8),
          ...children,
        ],
      ),
    );
  }

  Widget _buildDocumentsAndQuickActions(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        StudentTabReveal(
          order: 0,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 2),
            child: Text(
              'Documents & quick actions',
              style: AppTypography.style(
                AppTextRole.sectionTitle,
                fontSize: 17,
                color: context.colors.onSurface,
                height: 1.25,
                letterSpacing: -0.15,
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),

        _buildComingSoonRow(context, 
          Icons.card_membership_outlined,
          'Scholaris Passport',
        ),
        const SizedBox(height: 12),
        _buildComingSoonRow(context, Icons.sync_rounded, 'University transcript sync'),
      ],
    );
  }

  Widget _buildComingSoonRow(BuildContext context, IconData icon, String title) {
    return Semantics(
      enabled: false,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        // Quiet inset row, not a full content card.
        decoration: BoxDecoration(
          color: context.colors.surfaceSubtle,
          borderRadius: BorderRadius.circular(kRadiusInput),
        ),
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
                      AppTextRole.cardTitle,
                      fontSize: 13,
                      color: context.colors.textSecondary,
                      height: 1.4,
                      letterSpacing: 0,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Coming soon',
                    style: AppTypography.style(
                      AppTextRole.badge,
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
    );
  }

  Widget _buildAccountSection(
    BuildContext context, {
    required bool showVault,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        StudentTabReveal(
          order: 0,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 2),
            child: Text(
              'Account & settings',
              style: AppTypography.style(
                AppTextRole.sectionTitle,
                fontSize: 17,
                color: context.colors.onSurface,
                height: 1.25,
                letterSpacing: -0.15,
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),

        // My Applications Navigation Card
        StudentTabReveal(
          order: 6,
          child: _buildNavCard(
            context: context,
            icon: Icons.send_outlined,
            title: 'My applications',
            subtitle: 'Track your applications and their status',
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => const ApplicationsScreen(),
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),

        // Student Vault (shown once document upload is live)
        if (showVault) ...[
          StudentTabReveal(
            order: 6,
            child: _buildNavCard(
              key: const ValueKey('profile-vault-card'),
              context: context,
              icon: Icons.inventory_2_outlined,
              title: 'Document vault',
              subtitle: 'Save documents once, attach them to any application',
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(builder: (_) => const VaultScreen()),
              ),
            ),
          ),
          const SizedBox(height: 12),
        ],

        // Account Settings Navigation Card
        StudentTabReveal(
          order: 6,
          child: _buildNavCard(
            context: context,
            icon: Icons.manage_accounts_outlined,
            title: 'Account settings',
            subtitle: 'Email, verification and password',
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => const AccountSettingsScreen(),
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),

        // Action Buttons
        StudentTabReveal(
          order: 6,
          child: PressableScale(
            child: OutlinedButton.icon(
              onPressed: () => context.go('/profile-setup/personal'),
              icon: const Icon(Icons.edit_outlined, size: 18),
              label: Text(
                'Update profile',
                style: AppTypography.style(
                  AppTextRole.button,
                  fontSize: 13,
                  height: 1.25,
                  letterSpacing: 0,
                ),
              ),
              style: OutlinedButton.styleFrom(
                foregroundColor: context.colors.brand,
                side: BorderSide(color: context.colors.brand, width: 1.5),
                minimumSize: const Size.fromHeight(48),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        StudentTabReveal(
          order: 6,
          child: Center(
            child: TextButton.icon(
              key: const ValueKey('profile-logout-button'),
              onPressed: () async {
                // Red appears only on the confirm action inside the dialog.
                final confirmed = await showLogoutConfirmationDialog(context);
                if (confirmed) {
                  try {
                    await Supabase.instance.client.auth.signOut();
                  } catch (_) {}
                }
              },
              icon: const Icon(Icons.logout_rounded, size: 18),
              label: Text(
                'Sign out',
                style: AppTypography.style(
                  AppTextRole.button,
                  fontSize: 13,
                  height: 1.25,
                  letterSpacing: 0,
                ),
              ),
              style: TextButton.styleFrom(
                foregroundColor: context.colors.textSecondary,
                minimumSize: const Size(44, 44),
                padding: const EdgeInsets.symmetric(horizontal: 16),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildGridItem(BuildContext context, {
    required String label,
    required String value,
    required String subtitle,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 10),
      decoration: BoxDecoration(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: AppTypography.style(
              AppTextRole.label,
              fontSize: 12,
              color: context.colors.textSecondary,
              height: 1.4,
              letterSpacing: 0,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            value,
            style: AppTypography.style(
              AppTextRole.bodyEmphasis,
              fontSize: 15,
              color: context.colors.onSurface,
              height: 1.25,
              letterSpacing: 0,
            ),
          ),
          if (subtitle.isNotEmpty) const SizedBox(height: 4),
          if (subtitle.isNotEmpty)
            Text(
              subtitle,
              style: AppTypography.style(
                AppTextRole.subtitle,
                fontSize: 12,
                color: context.colors.textSecondary,
                height: 1.45,
                letterSpacing: 0,
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildEditBadge(BuildContext context, {required VoidCallback onTap}) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
        alignment: Alignment.center,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: context.colors.surfaceSubtle,
          borderRadius: BorderRadius.circular(14),
          border: Border.fromBorderSide(context.colors.hairline),
        ),
        child: Text(
          'Edit',
          style: AppTypography.style(
            AppTextRole.button,
            fontSize: 13,
            color: context.colors.brand,
            height: 1.25,
            letterSpacing: 0,
          ),
        ),
      ),
    );
  }

  Widget _buildNavCard({
    Key? key,
    required BuildContext context,
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    return PressableScale(
      key: key,
      child: Material(
        color: context.adapt(Colors.white),
        borderRadius: BorderRadius.circular(kRadiusCard),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(kRadiusCard),
          child: Container(
            decoration: context.colors.cardDecoration,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: context.colors.surfaceSubtle,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(icon, size: 18, color: context.colors.brand),
                ),
                const SizedBox(width: 14),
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
                      const SizedBox(height: 2),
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
                Icon(
                  Icons.chevron_right_rounded,
                  color: context.colors.textSecondary,
                  size: 20,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  String _incomeLabel(StudentProfile profile) {
    if (profile.monthlyFamilyIncome == null) {
      return 'Income undisclosed';
    }
    final amount = profile.monthlyFamilyIncome!;
    final formatted = amount >= 1000
        ? '${(amount / 1000).toStringAsFixed(amount >= 10000 ? 0 : 1)}k'
        : amount.toStringAsFixed(0);
    return '₱$formatted / month';
  }
}

class _ProfileMilestoneCard extends StatelessWidget {
  const _ProfileMilestoneCard({required this.profile});
  final StudentProfile profile;

  @override
  Widget build(BuildContext context) {
    final report = MatchingPowerService.evaluate(profile);
    return PressableScale(
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(kRadiusCard),
        child: InkWell(
          key: const ValueKey('profile-milestone-card'),
          borderRadius: BorderRadius.circular(kRadiusCard),
          onTap: () => showMatchingPowerSheet(context, profile),
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: context.colors.cardDecoration,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 12,
                  runSpacing: 6,
                  children: [
                    Text(
                      'Profile completeness',
                      style: AppTypography.style(
                        AppTextRole.sectionTitle,
                        fontSize: 15,
                        color: context.colors.onSurface,
                        height: 1.4,
                        letterSpacing: 0,
                      ),
                    ),
                    CountUpAnimation(
                      targetValue: report.percentage,
                      suffix: '%',
                      style: AppTypography.style(
                        AppTextRole.metric,
                        fontSize: 15,
                        color: context.colors.brand,
                        height: 1.4,
                        letterSpacing: 0,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: report.ratio,
                    minHeight: 4,
                    backgroundColor: context.colors.divider,
                    valueColor: AlwaysStoppedAnimation<Color>(context.colors.brand),
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  '${report.completedCount} of ${report.totalCount} details provided',
                  style: AppTypography.style(
                    AppTextRole.caption,
                    fontSize: 12,
                    color: context.colors.textSecondary,
                    height: 1.4,
                    letterSpacing: 0,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  report.isFullyComplete
                      ? 'Your profile details are complete. Keep them up to date.'
                      : 'Add your missing details to keep your profile up to date.',
                  style: AppTypography.style(
                    AppTextRole.body,
                    fontSize: 12,
                    color: context.colors.textSecondary,
                    height: 1.45,
                    letterSpacing: 0,
                  ),
                ),
                const SizedBox(height: 6),
                ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 44),
                  child: Row(
                    children: [
                      Flexible(
                        child: Text(
                          report.isFullyComplete
                              ? 'View details'
                              : 'Add missing details',
                          style: AppTypography.style(
                            AppTextRole.button,
                            fontSize: 13,
                            color: context.colors.brand,
                            height: 1.4,
                            letterSpacing: 0,
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Icon(
                        Icons.arrow_forward_rounded,
                        size: 16,
                        color: context.colors.brand,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
