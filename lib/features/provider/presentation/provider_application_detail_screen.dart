// lib/features/provider/presentation/provider_application_detail_screen.dart
//
// Dedicated full-screen applicant dossier review for scholarship providers.
// Built to match Stitch design reference: scholaris_application_detail_provider_view.

import 'package:scholaris/features/profile/models/academic_level.dart';
import 'package:scholaris/shared/theme/app_typography.dart';
import 'package:flutter/material.dart';

import 'widgets/applicant_review_drawer.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:scholaris/features/applications/models/application.dart';
import 'package:scholaris/features/applications/presentation/application_status_chip.dart';
import 'package:scholaris/features/applications/providers/applications_provider.dart';
import 'package:scholaris/features/profile/models/applicant_profile.dart';
import 'package:scholaris/features/profile/providers/profile_setup_provider.dart';
import 'package:scholaris/features/scholarships/models/scholarship.dart';
import 'package:scholaris/features/scholarships/providers/scholarships_provider.dart';
import 'package:scholaris/shared/theme/app_motion.dart';
import 'package:scholaris/shared/theme/app_theme.dart';
import 'package:scholaris/shared/widgets/responsive_container.dart';
import 'package:scholaris/shared/widgets/state_views.dart';

class ProviderApplicationDetailScreen extends ConsumerStatefulWidget {
  const ProviderApplicationDetailScreen({
    super.key,
    required this.applicationId,
    this.initialApplication,
    this.initialScholarship,
    this.initialProfile,
  });

  final String applicationId;
  final Application? initialApplication;
  final Scholarship? initialScholarship;
  final ApplicantProfile? initialProfile;

  @override
  ConsumerState<ProviderApplicationDetailScreen> createState() =>
      _ProviderApplicationDetailScreenState();
}

class _ProviderApplicationDetailScreenState
    extends ConsumerState<ProviderApplicationDetailScreen> {
  final TextEditingController _noteController = TextEditingController();
  final List<String> _localRemarks = [];
  bool _isSavingRemark = false;

  @override
  void dispose() {
    _noteController.dispose();
    super.dispose();
  }

  void _addRemark() {
    final text = _noteController.text.trim();
    if (text.isEmpty) return;
    setState(() {
      _isSavingRemark = true;
    });
    Future.delayed(const Duration(milliseconds: 300), () {
      if (mounted) {
        setState(() {
          _localRemarks.add(text);
          _noteController.clear();
          _isSavingRemark = false;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Draft remark added. Use Application Review to submit.',
            ),
          ),
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final incomingAppsAsync = ref.watch(incomingApplicationsProvider);
    final scholarshipsAsync = ref.watch(scholarshipsProvider);

    final app =
        widget.initialApplication ??
        incomingAppsAsync.valueOrNull?.cast<Application?>().firstWhere(
          (a) => a?.id == widget.applicationId,
          orElse: () => null,
        );

    if (app == null) {
      if (incomingAppsAsync.isLoading) {
        return Scaffold(
          backgroundColor: context.adapt(Colors.white),
          body: Center(child: LoadingView()),
        );
      }
      return Scaffold(
        backgroundColor: context.adapt(Colors.white),
        appBar: AppBar(title: const Text('Application Review')),
        body: const Center(
          child: EmptyView(
            icon: Icons.search_off_rounded,
            title: 'Application not found',
            message: 'This application is unavailable or has been removed.',
          ),
        ),
      );
    }

    final scholarship =
        widget.initialScholarship ??
        scholarshipsAsync.valueOrNull?.cast<Scholarship?>().firstWhere(
          (s) => s?.id == app.scholarshipId,
          orElse: () => null,
        );

    return Scaffold(
      backgroundColor: context.adapt(Colors.white),
      appBar: AppBar(
        title: Text(
          'Application Review',
          style: AppTypography.style(
            AppTextRole.screenTitle,
            fontSize: 18,
            color: context.colors.brand,
            height: 1.2,
            letterSpacing: -0.15,
          ),
        ),
        backgroundColor: context.adapt(Colors.white),
        elevation: 0,
        scrolledUnderElevation: 1,
        leading: IconButton(
          icon: Icon(Icons.arrow_back_rounded, color: context.adapt(Colors.black87)),
          tooltip: 'Back to Console',
          onPressed: () => Navigator.of(context).pop(),
        ),
        actions: [
          Container(
            width: 32,
            height: 32,
            margin: const EdgeInsets.only(right: 16),
            decoration: BoxDecoration(
              color: context.adapt(kPrimarySoft),
              shape: BoxShape.circle,
              border: Border.all(color: context.colors.brand.withValues(alpha: 0.2)),
            ),
            alignment: Alignment.center,
            child: Text(
              'DO',
              style: AppTypography.style(
                AppTextRole.label,
                fontSize: 12,
                color: context.colors.brand,
                height: 1.2,
                letterSpacing: -0.15,
              ),
            ),
          ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Container(
            color: context.adapt(Colors.black).withValues(alpha: 0.06),
            height: 1,
          ),
        ),
      ),
      body: widget.initialProfile != null
          ? _buildReviewContent(
              context,
              app,
              scholarship,
              widget.initialProfile!,
            )
          : FutureBuilder<ApplicantProfile?>(
              future: ref
                  .read(profileRepositoryProvider)
                  .fetchApplicantProfile(app.userId),
              builder: (context, snapshot) {
                if (snapshot.connectionState != ConnectionState.done) {
                  return const Center(child: LoadingView());
                }
                final profile =
                    snapshot.data ??
                    ApplicantProfile(
                      id: app.userId,
                      fullName:
                          'Applicant #${app.id.length >= 5 ? app.id.substring(0, 5).toUpperCase() : app.id}',
                      course: 'Degree Program Pending',
                      yearLevel: 1,
                      gpa: 0.0,
                      region: 'Philippines',
                      setupComplete: false,
                    );
                return _buildReviewContent(context, app, scholarship, profile);
              },
            ),
      bottomNavigationBar: _buildStickyActionBar(context, app),
    );
  }

  Widget _buildReviewContent(
    BuildContext context,
    Application app,
    Scholarship? scholarship,
    ApplicantProfile profile,
  ) {
    final refCode =
        '#SCH-2024-${app.id.hashCode.abs().toString().padLeft(4, '0').substring(0, 4)}';
    final programTitle = scholarship?.title ?? 'Scholarship Grant';
    final gpa = profile.gpa;
    final cutoffGpa = scholarship?.minGpa;

    return ResponsiveContainer(
      child: ListView(
        physics: const AppleBouncingScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 100),
        children: [
          // Sub-Header Context
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              InkWell(
                onTap: () => Navigator.of(context).pop(),
                borderRadius: BorderRadius.circular(6),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.arrow_back_rounded,
                      size: 16,
                      color: context.adapt(kNavyTrust),
                    ),
                    const SizedBox(width: 4),
                    Text(
                      'Back to Console',
                      style: AppTypography.style(
                        AppTextRole.button,
                        fontSize: 12,
                        color: context.adapt(kNavyTrust),
                        height: 1.2,
                        letterSpacing: -0.15,
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: context.adapt(Colors.white),
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: context.adapt(Colors.black12)),
                ),
                child: Text(
                  'Ref: $refCode',
                  style: AppTypography.style(
                    AppTextRole.caption,
                    fontSize: 11,
                    color: context.adapt(Colors.black54),
                    height: 1.4,
                    letterSpacing: 0,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // Applicant Title & Match Score Header
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      profile.fullName,
                      style: AppTypography.style(
                        AppTextRole.screenTitle,
                        fontSize: 17,
                        color: context.adapt(Colors.black87),
                        height: 1.2,
                        letterSpacing: -0.15,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      programTitle,
                      style: AppTypography.style(
                        AppTextRole.subtitle,
                        fontSize: 13,
                        color: context.adapt(Colors.black54),
                        height: 1.4,
                        letterSpacing: 0,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: context.adapt(kPrimarySoft),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: context.colors.brand.withValues(alpha: 0.2)),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 6,
                      height: 6,
                      decoration: BoxDecoration(
                        color: context.colors.brand,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 5),
                    Text(
                      'Insufficient Pool Data',
                      style: AppTypography.style(
                        AppTextRole.badge,
                        fontSize: 12,
                        color: context.colors.brand,
                        height: 1.2,
                        letterSpacing: -0.15,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // Active Stage Badge
          Align(
            alignment: Alignment.centerLeft,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: context.adapt(kNavyTrust),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.sync_rounded, size: 15, color: context.adapt(Colors.white)),
                  const SizedBox(width: 6),
                  Text(
                    'STAGE: ${ApplicationStatusUi.of(app.status).label.toUpperCase()}',
                    style: AppTypography.style(
                      AppTextRole.badge,
                      fontSize: 11,
                      color: context.adapt(Colors.white),
                      letterSpacing: 0.5,
                      height: 1.2,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 20),

          // Section 1: Academic Credentials
          _buildCard(
            title: 'Academic Credentials',
            icon: Icons.school_rounded,
            badge: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: context.adapt(kPrimarySoft),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.verified_rounded, size: 13, color: context.colors.brand),
                  const SizedBox(width: 4),
                  Text(
                    profile.setupComplete
                        ? 'Profile Complete'
                        : 'Pending Setup',
                    style: AppTypography.style(
                      AppTextRole.badge,
                      fontSize: 10,
                      color: profile.setupComplete ? context.colors.brand : context.adapt(Colors.black54),
                      height: 1.2,
                      letterSpacing: -0.15,
                    ),
                  ),
                ],
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // GWA Highlight Box
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: context.adapt(kPrimarySoft).withValues(alpha: 0.5),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: context.colors.brand.withValues(alpha: 0.15)),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'CUMULATIVE GWA',
                              style: AppTypography.style(
                                AppTextRole.sectionTitle,
                                fontSize: 10,
                                color: context.adapt(Colors.black54),
                                letterSpacing: 0.5,
                                height: 1.2,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.baseline,
                              textBaseline: TextBaseline.alphabetic,
                              children: [
                                Text(
                                  gpa > 0 ? gpa.toStringAsFixed(2) : 'N/A',
                                  style: AppTypography.style(
                                    AppTextRole.metric,
                                    fontSize: 26,
                                    color: gpa > 0 ? context.colors.brand : context.adapt(Colors.black45),
                                    height: 1.2,
                                    letterSpacing: -0.4,
                                  ),
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  '/ 1.0–5.0 Scale',
                                  style: AppTypography.style(
                                    AppTextRole.label,
                                    fontSize: 12,
                                    color: context.adapt(Colors.black45),
                                    height: 1.4,
                                    letterSpacing: 0,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            Row(
                              children: [
                                Icon(
                                  Icons.military_tech_rounded,
                                  size: 15,
                                  color: context.adapt(Color(0xFFD97706)),
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  gpa > 0 && cutoffGpa != null
                                      ? (gpa <= cutoffGpa
                                            ? 'Meets ${cutoffGpa.toStringAsFixed(2)} Cutoff'
                                            : 'Below ${cutoffGpa.toStringAsFixed(2)} Cutoff')
                                      : (gpa > 0
                                            ? 'GWA on File'
                                            : 'GWA Record Pending'),
                                  style: AppTypography.style(
                                    AppTextRole.badge,
                                    fontSize: 11,
                                    color:
                                        gpa > 0 &&
                                            (cutoffGpa == null ||
                                                gpa <= cutoffGpa)
                                        ? context.colors.brand
                                        : context.adapt(Colors.black54),
                                    height: 1.2,
                                    letterSpacing: -0.15,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          color: context.adapt(Colors.white),
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: context.colors.brand.withValues(alpha: 0.2),
                          ),
                        ),
                        child: Icon(
                          Icons.workspace_premium_rounded,
                          color: context.colors.brand,
                          size: 24,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),

                // Detail Rows
                _infoRow(
                  'Enrolled Institution',
                  profile.school?.trim().isNotEmpty == true
                      ? profile.school!.trim()
                      : 'Institution Pending',
                ),
                const SizedBox(height: 8),
                _infoRow(
                  'Degree & Academic Major',
                  profile.course.trim().isNotEmpty == true
                      ? profile.course.trim()
                      : 'Degree Program Pending',
                ),
                const SizedBox(height: 8),
                _infoRow('Academic Standing', yearLevelLabel(profile.yearLevel)),
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: context.adapt(Colors.black).withValues(alpha: 0.03),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        profile.setupComplete
                            ? Icons.verified_user_rounded
                            : Icons.info_outline_rounded,
                        size: 16,
                        color: profile.setupComplete
                            ? context.colors.brand
                            : context.adapt(Colors.black45),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          profile.setupComplete
                              ? 'Profile Setup Completed by Candidate'
                              : 'Self-Reported Student Academic Record',
                          style: AppTypography.style(
                            AppTextRole.label,
                            fontSize: 12,
                            color: context.adapt(Colors.black87),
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
          const SizedBox(height: 16),

          // Section 2: Socioeconomic Assessment
          _buildCard(
            title: 'Socioeconomic Assessment',
            icon: Icons.policy_rounded,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // RA 10173 Compliance notice
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: context.adapt(Colors.amber).withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: context.adapt(Colors.amber).withValues(alpha: 0.2),
                    ),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        Icons.shield_outlined,
                        size: 16,
                        color: context.adapt(Colors.amber),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Income privacy: this is the applicant\'s self-declared family income. Use it only to assess this application.',
                          style: AppTypography.style(
                            AppTextRole.caption,
                            fontSize: 11,
                            color: context.adapt(Colors.black87),
                            height: 1.4,
                            letterSpacing: 0,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),

                // Tier Box
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: context.adapt(Colors.black).withValues(alpha: 0.02),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: context.adapt(Colors.black).withValues(alpha: 0.06),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            'HOUSEHOLD INCOME TIER',
                            style: AppTypography.style(
                              AppTextRole.sectionTitle,
                              fontSize: 10,
                              color: context.adapt(Colors.black54),
                              height: 1.2,
                              letterSpacing: -0.15,
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: context.adapt(kNavyTrust).withValues(alpha: 0.1),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              'Need Priority',
                              style: AppTypography.style(
                                AppTextRole.badge,
                                fontSize: 9,
                                color: context.adapt(kNavyTrust),
                                height: 1.2,
                                letterSpacing: -0.15,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        profile.incomeBracket != null
                            ? '${profile.incomeBracket!.toUpperCase()} Income Tier'
                            : (profile.monthlyFamilyIncome != null
                                  ? '₱${((profile.monthlyFamilyIncome!) / 1000).toStringAsFixed(0)}k Monthly Family Income'
                                  : 'Income Record Pending'),
                        style: AppTypography.style(
                          AppTextRole.label,
                          fontSize: 14,
                          color: context.adapt(Colors.black87),
                          height: 1.2,
                          letterSpacing: -0.15,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        profile.monthlyFamilyIncome != null
                            ? 'Self-declared household earnings.'
                            : 'Applicant has not declared household earnings for this cycle.',
                        style: AppTypography.style(
                          AppTextRole.caption,
                          fontSize: 11,
                          color: context.adapt(Colors.black54),
                          height: 1.4,
                          letterSpacing: 0,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),

                // Indicators
                _indicatorTile(
                  'Declared Regional Residency: ${profile.region.isNotEmpty ? profile.region : 'Philippines'}',
                  profile.region.isNotEmpty,
                ),
                const SizedBox(height: 6),
                _indicatorTile(
                  'Academic Registration: ${profile.setupComplete ? 'Profile Complete' : 'Self-Declared'}',
                  profile.setupComplete,
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // Section 3: Document Audit Checklist
          _buildCard(
            title: 'Document Audit Checklist',
            icon: Icons.folder_shared_rounded,
            badge: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(
                color: context.adapt(Colors.black).withValues(alpha: 0.05),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                'Awaiting Uploads',
                style: AppTypography.style(
                  AppTextRole.badge,
                  fontSize: 11,
                  color: context.adapt(Colors.black54),
                  height: 1.2,
                  letterSpacing: -0.15,
                ),
              ),
            ),
            child: Column(
              children: [
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: context.adapt(Colors.black).withValues(alpha: 0.02),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: context.adapt(Colors.black).withValues(alpha: 0.06),
                    ),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          color: context.adapt(Colors.black).withValues(alpha: 0.04),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        alignment: Alignment.center,
                        child: Icon(
                          Icons.folder_open_rounded,
                          color: context.adapt(Colors.black45),
                          size: 24,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        'No verification documents on file',
                        style: AppTypography.style(
                          AppTextRole.cardTitle,
                          fontSize: 13,
                          color: context.adapt(Colors.black87),
                          height: 1.2,
                          letterSpacing: -0.15,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'The applicant has not uploaded digital attachments (such as certified Form 5, BIR 2316, or personal statement PDF) for this application cycle.',
                        textAlign: TextAlign.center,
                        style: AppTypography.style(
                          AppTextRole.body,
                          fontSize: 11.5,
                          color: context.adapt(Colors.black54),
                          height: 1.4,
                          letterSpacing: 0,
                        ),
                      ),
                    ],
                  ),
                ),
                if (app.notes != null && app.notes!.trim().isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: context.adapt(kPrimarySoft).withValues(alpha: 0.3),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: context.colors.brand.withValues(alpha: 0.15),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Applicant Statement / Note',
                          style: AppTypography.style(
                            AppTextRole.sectionTitle,
                            fontSize: 11,
                            color: context.colors.brand,
                            height: 1.2,
                            letterSpacing: -0.15,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          app.notes!,
                          style: AppTypography.style(
                            AppTextRole.body,
                            fontSize: 12,
                            color: context.adapt(Colors.black87),
                            height: 1.4,
                            letterSpacing: 0,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 16),

          // Section 4: Reviewer Notes & Committee Log
          _buildCard(
            title: 'Reviewer Notes & Audit Log',
            icon: Icons.rate_review_rounded,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (_localRemarks.isEmpty)
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: context.adapt(Colors.black).withValues(alpha: 0.02),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: context.adapt(Colors.black).withValues(alpha: 0.06),
                      ),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(
                          Icons.rate_review_outlined,
                          color: context.adapt(Colors.black45),
                          size: 18,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'No committee remarks recorded yet',
                                style: AppTypography.style(
                                  AppTextRole.cardTitle,
                                  fontSize: 12,
                                  color: context.adapt(Colors.black87),
                                  height: 1.2,
                                  letterSpacing: -0.15,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                'Remarks entered below will be recorded with your application review decisions.',
                                style: AppTypography.style(
                                  AppTextRole.body,
                                  fontSize: 11,
                                  color: context.adapt(Colors.black54),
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

                // Dynamically added local remarks
                for (final remark in _localRemarks) ...[
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: context.adapt(kPrimarySoft).withValues(alpha: 0.4),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: context.colors.brand.withValues(alpha: 0.15),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Container(
                              width: 24,
                              height: 24,
                              decoration: BoxDecoration(
                                color: context.colors.brand,
                                shape: BoxShape.circle,
                              ),
                              alignment: Alignment.center,
                              child: Text(
                                'DO',
                                style: AppTypography.style(
                                  AppTextRole.label,
                                  fontSize: 10,
                                  color: context.adapt(Colors.white),
                                  height: 1.2,
                                  letterSpacing: -0.15,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              'Review Committee Remark',
                              style: AppTypography.style(
                                AppTextRole.label,
                                fontSize: 12,
                                color: context.colors.brand,
                                height: 1.2,
                                letterSpacing: -0.15,
                              ),
                            ),
                            const Spacer(),
                            Text(
                              'Just now',
                              style: AppTypography.style(
                                AppTextRole.caption,
                                fontSize: 11,
                                color: context.adapt(Colors.black45),
                                height: 1.4,
                                letterSpacing: 0,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(
                          remark,
                          style: AppTypography.style(
                            AppTextRole.body,
                            fontSize: 12,
                            color: context.adapt(Colors.black87),
                            height: 1.4,
                            letterSpacing: 0,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],

                const SizedBox(height: 14),
                // Textarea for new deliberation remark
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'NEW DELIBERATION NOTE',
                      style: AppTypography.style(
                        AppTextRole.sectionTitle,
                        fontSize: 10,
                        color: context.adapt(Colors.black54),
                        height: 1.2,
                        letterSpacing: -0.15,
                      ),
                    ),
                    Row(
                      children: [
                        Icon(
                          Icons.lock_rounded,
                          size: 11,
                          color: context.adapt(Colors.black45),
                        ),
                        const SizedBox(width: 3),
                        Text(
                          'Private to Committee',
                          style: AppTypography.style(
                            AppTextRole.badge,
                            fontSize: 10,
                            color: context.adapt(Colors.black45),
                            height: 1.4,
                            letterSpacing: 0,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                TextField(
                  controller: _noteController,
                  maxLines: 3,
                  style: AppTypography.style(
                    AppTextRole.input,
                    fontSize: 13,
                    height: 1.4,
                    letterSpacing: 0,
                  ),
                  decoration: InputDecoration(
                    hintText: 'Add internal reviewer evaluation or conditional remarks...',
                    hintStyle: AppTypography.style(
                      AppTextRole.placeholder,
                      fontSize: 12,
                      color: context.adapt(Colors.black38),
                      height: 1.4,
                      letterSpacing: 0,
                    ),
                    filled: true,
                    fillColor: context.adapt(Colors.black).withValues(alpha: 0.02),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: BorderSide(
                        color: context.adapt(Colors.black).withValues(alpha: 0.08),
                      ),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: BorderSide(
                        color: context.adapt(Colors.black).withValues(alpha: 0.08),
                      ),
                    ),
                    contentPadding: const EdgeInsets.all(12),
                  ),
                ),
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerRight,
                  child: ElevatedButton(
                    onPressed: _isSavingRemark ? null : _addRemark,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: context.colors.brand,
                      foregroundColor: context.adapt(Colors.white),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 8,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                    child: _isSavingRemark
                        ? SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: context.adapt(Colors.white),
                            ),
                          )
                        : Text(
                            'Save Remark',
                            style: AppTypography.style(
                              AppTextRole.button,
                              fontSize: 12,
                              height: 1.2,
                              letterSpacing: -0.15,
                            ),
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

  Widget _buildCard({
    required String title,
    required IconData icon,
    Widget? badge,
    required Widget child,
  }) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: context.adapt(Colors.white),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: context.adapt(Colors.black).withValues(alpha: 0.05)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Row(
                  children: [
                    Icon(icon, size: 20, color: context.colors.brand),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        title,
                        style: AppTypography.style(
                          AppTextRole.cardTitle,
                          fontSize: 15,
                          color: context.adapt(Colors.black87),
                          height: 1.2,
                          letterSpacing: -0.15,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
              if (badge != null) ...[const SizedBox(width: 8), badge],
            ],
          ),
          const SizedBox(height: 14),
          child,
        ],
      ),
    );
  }

  Widget _infoRow(String label, String value) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: context.adapt(Colors.black).withValues(alpha: 0.02),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: AppTypography.style(
              AppTextRole.label,
              fontSize: 11,
              color: context.adapt(Colors.black54),
              height: 1.4,
              letterSpacing: 0,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            value,
            style: AppTypography.style(
              AppTextRole.bodyEmphasis,
              fontSize: 13,
              color: context.adapt(Colors.black87),
              height: 1.2,
              letterSpacing: -0.15,
            ),
          ),
        ],
      ),
    );
  }

  Widget _indicatorTile(String text, bool verified) {
    return Row(
      children: [
        Container(
          width: 20,
          height: 20,
          decoration: BoxDecoration(
            color: verified ? context.adapt(kPrimarySoft) : context.adapt(Colors.black12),
            shape: BoxShape.circle,
          ),
          child: Icon(
            verified ? Icons.check_rounded : Icons.remove_rounded,
            size: 14,
            color: verified ? context.colors.brand : context.adapt(Colors.black54),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            text,
            style: AppTypography.style(
              AppTextRole.body,
              fontSize: 12,
              color: context.adapt(Colors.black87),
              height: 1.4,
              letterSpacing: 0,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildStickyActionBar(BuildContext context, Application app) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: FilledButton.icon(
          onPressed: () => ApplicantReviewDrawer.show(
            context,
            application: app,
            scholarship: widget.initialScholarship,
            applicantProfile: widget.initialProfile,
          ),
          icon: const Icon(Icons.rate_review_outlined),
          label: const Text('Open Application Review'),
        ),
      ),
    );
  }
}
