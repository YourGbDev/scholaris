import 'package:scholaris/shared/theme/app_typography.dart';
import 'package:scholaris/shared/theme/app_theme.dart' show kSoftCardDecoration;
// lib/features/provider/presentation/org/org_incoming_applications_tab.dart
//
// Institutional Incoming Applications Tab faithfully matching Stitch mockup
// (stitch_scholaris_provider_console_mockup/scholaris_provider_incoming_applications).
// Displays candidate intake dossiers, 4-KPI performance metrics, multi-parameter filtering,
// dossier squircle cards, and regulatory compliance footer.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../applications/models/application.dart';
import '../../../applications/providers/applications_provider.dart';
import '../../../profile/models/applicant_profile.dart';
import '../../../auth/controllers/auth_controller.dart';
import '../../../scholarships/models/scholarship.dart';
import '../../../scholarships/providers/scholarships_provider.dart';
import '../../providers/organization_team_provider.dart';
import '../../providers/provider_scholarships_provider.dart';
import '../widgets/applicant_review_drawer.dart';
import 'org_provider_theme.dart';
import '../widgets/org_metric_count.dart';
import '../widgets/org_summary_disclosure.dart';
import '../../../../shared/theme/app_motion.dart';

class OrgIncomingApplicationsTab extends ConsumerStatefulWidget {
  const OrgIncomingApplicationsTab({
    super.key,
    this.isDecisioningMode = false,
    this.initialScholarshipId,
  });
  final bool isDecisioningMode;
  final String? initialScholarshipId;
  @override
  ConsumerState<OrgIncomingApplicationsTab> createState() =>
      _OrgIncomingApplicationsTabState();
}

class _OrgIncomingApplicationsTabState
    extends ConsumerState<OrgIncomingApplicationsTab> {
  final _searchController = TextEditingController();
  bool _showFilters = false;
  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  int _selectedSegment =
      0; // 0: All, 1: Pending, 2: Interview, 3: Approved, 4: Rejected
  String _searchQuery = '';
  String? _selectedScholarshipId;
  String? _selectedHei;
  String _selectedGwaRange =
      'All'; // 'All', '1.00 - 1.50', '1.51 - 2.00', '2.01 - 3.00'
  bool _assignedToMe = false;
  @override
  void initState() {
    super.initState();
    _selectedScholarshipId = widget.initialScholarshipId;
    if (widget.isDecisioningMode) {
      _selectedSegment =
          1; // Default to Pending / Under Review in Decisioning mode
    }
  }

  @override
  void didUpdateWidget(OrgIncomingApplicationsTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialScholarshipId != widget.initialScholarshipId) {
      _selectedScholarshipId = widget.initialScholarshipId;
    }
    if (widget.isDecisioningMode != oldWidget.isDecisioningMode) {
      if (widget.isDecisioningMode) {
        _selectedSegment = 1;
      }
    }
  }

  String _formatCurrency(int amount) {
    return '₱${amount.toString().replaceAllMapped(RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'), (m) => '${m[1]},')}';
  }

  @override
  Widget build(BuildContext context) {
    final incomingAppsAsync = ref.watch(incomingApplicationsProvider);
    final scholarshipsAsync = ref.watch(scholarshipsProvider);
    final isDesktop = MediaQuery.sizeOf(context).width >= 768;
    if (incomingAppsAsync.hasError && incomingAppsAsync.valueOrNull == null) {
      return Container(
        color: kOrgCanvas,
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.error_outline_rounded,
                  size: 40,
                  color: kOrgError,
                ),
                const SizedBox(height: 12),
                Text(
                  'Error loading incoming applications',
                  style: AppTypography.style(
                    AppTextRole.cardTitle,
                    fontSize: 16,
                    height: 1.2,
                    color: kOrgTextPrimary,
                    letterSpacing: -0.15,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  '${incomingAppsAsync.error}',
                  style: AppTypography.style(
                    AppTextRole.body,
                    fontSize: 12,
                    color: kOrgTextSecondary,
                    height: 1.4,
                    letterSpacing: 0,
                  ),
                ),
                const SizedBox(height: 16),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(backgroundColor: kOrgPrimary),
                  onPressed: () =>
                      ref.refresh(incomingApplicationsProvider.future),
                  child: const Text(
                    'Retry',
                    style: TextStyle(color: Colors.white),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }
    final apps = incomingAppsAsync.valueOrNull ?? <Application>[];
    final isLoading =
        incomingAppsAsync.isLoading && incomingAppsAsync.valueOrNull == null;
    final profiles =
        ref.watch(providerApplicantProfilesProvider).valueOrNull ??
        <String, ApplicantProfile>{};
    final scholarships = scholarshipsAsync.valueOrNull ?? <Scholarship>[];
    final scholarshipsMap = <String, Scholarship>{
      for (final s in scholarships) s.id: s,
    };
    // Categorized Counts for 4 KPIs & Segment tabs
    final totalIntake = apps.length;
    final underReviewApps = apps
        .where((a) => a.status == ApplicationStatus.underReview)
        .toList();
    final pendingCategorizationApps = apps
        .where(
          (a) =>
              a.status == ApplicationStatus.submitted ||
              a.status == ApplicationStatus.draft,
        )
        .toList();
    final approvedApps = apps
        .where(
          (a) =>
              a.status == ApplicationStatus.approved ||
              a.status == ApplicationStatus.awarded,
        )
        .toList();
    final rejectedApps = apps
        .where(
          (a) =>
              a.status == ApplicationStatus.rejected ||
              a.status == ApplicationStatus.withdrawn,
        )
        .toList();
    // Listing values are estimates, not immutable commitments or payments.
    final missingAwardValues = approvedApps
        .where((a) => !scholarshipsMap.containsKey(a.scholarshipId))
        .length;
    final allocatedCapital = approvedApps.fold<int>(
      0,
      (sum, a) => sum + (scholarshipsMap[a.scholarshipId]?.awardAmount ?? 0),
    );
    // Segment filtering
    List<Application> segmentApps;
    switch (_selectedSegment) {
      case 1:
        segmentApps = underReviewApps;
        break;
      case 2:
        segmentApps = pendingCategorizationApps;
        break;
      case 3:
        segmentApps = approvedApps;
        break;
      case 4:
        segmentApps = rejectedApps;
        break;
      case 0:
      default:
        segmentApps = apps;
        break;
    }
    final currentUserId = ref.watch(currentUserIdProvider);
    final assignedScholarshipIds = <String>{};
    if (_assignedToMe && currentUserId != null) {
      for (final s in scholarships) {
        final assignments =
            ref
                .watch(scholarshipReviewerAssignmentsProvider(s.id))
                .valueOrNull ??
            [];
        if (assignments.any((a) => a.reviewerId == currentUserId)) {
          assignedScholarshipIds.add(s.id);
        }
      }
    }
    // Parameter Filtering (Search, Scholarship, HEI, GWA, Assigned to Me)
    final displayApps = segmentApps.where((app) {
      final prof = profiles[app.userId];
      final sch = scholarshipsMap[app.scholarshipId];
      // 1. Search Query
      if (_searchQuery.isNotEmpty) {
        final q = _searchQuery.toLowerCase();
        final nameMatch = prof?.fullName.toLowerCase().contains(q) ?? false;
        final schoolMatch = prof?.school?.toLowerCase().contains(q) ?? false;
        final courseMatch = prof?.course.toLowerCase().contains(q) ?? false;
        final schMatch = sch?.title.toLowerCase().contains(q) ?? false;
        if (!nameMatch && !schoolMatch && !courseMatch && !schMatch) {
          return false;
        }
      }
      // 2. Scholarship Dropdown
      if (_selectedScholarshipId != null &&
          app.scholarshipId != _selectedScholarshipId) {
        return false;
      }
      // 3. HEI Dropdown
      if (_selectedHei != null && _selectedHei != 'All') {
        if (prof?.school != _selectedHei) return false;
      }
      // 4. GWA Range
      if (_selectedGwaRange != 'All') {
        final gwa = prof?.gpa;
        if (gwa == null || gwa <= 0) return false;
        if (_selectedGwaRange == '1.00 - 1.50' && (gwa < 1.00 || gwa > 1.50)) {
          return false;
        }
        if (_selectedGwaRange == '1.51 - 2.00' && (gwa <= 1.50 || gwa > 2.00)) {
          return false;
        }
        if (_selectedGwaRange == '2.01 - 3.00' && (gwa <= 2.00 || gwa > 3.00)) {
          return false;
        }
      }
      // 5. Assigned to Me Filter
      if (_assignedToMe && currentUserId != null) {
        if (!assignedScholarshipIds.contains(app.scholarshipId)) {
          return false;
        }
      }
      return true;
    }).toList();
    return Container(
      color: kOrgCanvas,
      child: CrossFadeLoading(
        isLoading: isLoading,
        skeleton: _buildSkeleton(isDesktop: isDesktop),
        child: SizedBox.expand(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final isDesktop = constraints.maxWidth >= 768;
              return RefreshIndicator(
                color: kOrgPrimary,
                onRefresh: () async {
                  ref.invalidate(incomingApplicationsProvider);
                },
                child: SingleChildScrollView(
                  physics: const AppleBouncingScrollPhysics(
                    parent: AlwaysScrollableScrollPhysics(),
                  ),
                  padding: EdgeInsets.symmetric(
                    horizontal: isDesktop ? 32 : 16,
                    vertical: isDesktop ? 28 : 20,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // 1. Header Segment
                      _buildHeaderSection(context, isDesktop),
                      const SizedBox(height: 24),
                      // 3. Segment Filter Tabs & Multifunction Toolbar
                      _buildFilterAndToolbar(
                        allCount: totalIntake,
                        pendingCount: underReviewApps.length,
                        interviewCount: pendingCategorizationApps.length,
                        approvedCount: approvedApps.length,
                        rejectedCount: rejectedApps.length,
                        scholarships: scholarships,
                        profiles: profiles,
                        isDesktop: isDesktop,
                      ),
                      const SizedBox(height: 18),
                      // 4. Dossier Squircle Cards List
                      if (displayApps.isEmpty)
                        _buildEmptyState()
                      else
                        _buildDossierList(
                          apps: displayApps,
                          profiles: profiles,
                          scholarshipsMap: scholarshipsMap,
                          isDesktop: isDesktop,
                        ),
                      const SizedBox(height: 24),
                      // 2. 4-KPI Bento Strip
                      OrgSummaryDisclosure(
                        title: 'Application summary',
                        summary:
                            '$totalIntake ${totalIntake == 1 ? 'application' : 'applications'} · ${underReviewApps.length} under review',
                        child: _buildKpiBentoStrip(
                          constraints: constraints,
                          totalIntake: totalIntake,
                          underReviewCount: underReviewApps.length,
                          pendingCategorizationCount:
                              pendingCategorizationApps.length,
                          confirmedCount: approvedApps.length,
                          missingAwardValues: missingAwardValues,
                          allocatedCapital: allocatedCapital,
                        ),
                      ),
                      const SizedBox(height: 24),
                      // 5. Bottom Regulatory Compliance Notice & Pagination
                      _buildFooterAndPagination(
                        displayCount: displayApps.length,
                        totalCount: totalIntake,
                        isDesktop: isDesktop,
                      ),
                      const SizedBox(height: 24),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  // ===========================================================================
  // SECTION 1: Top Context & Header Row
  // ===========================================================================
  Widget _buildHeaderSection(BuildContext context, bool isDesktop) => Text(
    widget.isDecisioningMode
        ? 'Grant Intake & Decisioning'
        : 'Incoming Applications',
    style: AppTypography.style(
      AppTextRole.screenTitle,
      fontSize: isDesktop ? 24 : 20,
      color: kOrgTextPrimary,
      height: 1.2,
      letterSpacing: -.3,
    ),
  );
  // ===========================================================================
  // SECTION 2: 4-KPI Bento Strip
  // ===========================================================================
  Widget _buildKpiBentoStrip({
    required BoxConstraints constraints,
    required int totalIntake,
    required int underReviewCount,
    required int pendingCategorizationCount,
    required int confirmedCount,
    required int missingAwardValues,
    required int allocatedCapital,
  }) {
    final underReviewRatio = totalIntake > 0
        ? (underReviewCount / totalIntake).clamp(0.0, 1.0)
        : 0.0;
    final underReviewPercent = underReviewRatio * 100;
    final pendingRatio = totalIntake > 0
        ? (pendingCategorizationCount / totalIntake).clamp(0.0, 1.0)
        : 0.0;
    final card1 = _buildKpiCard(
      title: 'Total Intake',
      icon: Icons.mark_email_unread_outlined,
      value: '$totalIntake',
      numericValue: totalIntake,
      subtitle: 'Total applications received',
      progressValue: 1.0,
      progressColor: kOrgPrimary,
      isSelected: _selectedSegment == 0,
      tooltip: 'Show all $totalIntake applications',
      onTap: () => setState(() => _selectedSegment = 0),
    );
    final card2 = _buildKpiCard(
      title: 'Under Review',
      icon: Icons.hourglass_top_outlined,
      value: '$underReviewCount',
      numericValue: underReviewCount,
      badgeWidget: Text(
        '${underReviewPercent.toStringAsFixed(1)}% of pool',
        style: AppTypography.style(
          AppTextRole.badge,
          fontSize: 11,
          color: kOrgPrimary,
          height: 1.3,
          letterSpacing: 0,
        ),
      ),
      subtitle: '$underReviewCount awaiting evaluator consensus',
      progressValue: underReviewRatio,
      progressColor: kOrgPrimary,
      isSelected: _selectedSegment == 1,
      tooltip: 'Filter to under review ($underReviewCount)',
      onTap: () => setState(() => _selectedSegment = 1),
    );
    final card3 = _buildKpiCard(
      title: 'Pending Categorization',
      icon: Icons.pending_actions_outlined,
      value: '$pendingCategorizationCount',
      numericValue: pendingCategorizationCount,
      badgeWidget: Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        decoration: BoxDecoration(
          color: const Color(0xFFE8E8E8),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Text(
          'Intake Queue',
          style: AppTypography.style(
            AppTextRole.badge,
            fontSize: 10.5,
            color: kOrgTextPrimary,
            height: 1.3,
            letterSpacing: 0,
          ),
        ),
      ),
      subtitle: 'Applications awaiting stage assignment',
      progressValue: pendingRatio,
      progressColor: const Color(0xFF0070EB),
      isSelected: _selectedSegment == 2,
      tooltip: 'Filter to pending categorization ($pendingCategorizationCount)',
      onTap: () => setState(() => _selectedSegment = 2),
    );
    final card4 = _buildKpiCard(
      title: 'Approved / Awarded',
      icon: Icons.verified_outlined,
      value: '$confirmedCount',
      numericValue: confirmedCount,
      badgeWidget: Text(
        'Listing estimate only',
        style: AppTypography.style(
          AppTextRole.caption,
          fontSize: 11,
          color: kOrgPrimary,
          height: 1.3,
          letterSpacing: 0,
        ),
      ),
      subtitle:
          '${_formatCurrency(allocatedCapital)} known award estimate · ${missingAwardValues > 0 ? '$missingAwardValues award value unavailable' : 'Not a payment total'}',
      progressValue: 0.0,
      progressColor: kOrgPrimary,
      isSelected: _selectedSegment == 3,
      tooltip: 'Filter to approved / awarded ($confirmedCount)',
      onTap: () => setState(() => _selectedSegment = 3),
    );
    if (constraints.maxWidth >= 960) {
      return Row(
        children: [
          Expanded(child: card1),
          const SizedBox(width: 14),
          Expanded(child: card2),
          const SizedBox(width: 14),
          Expanded(child: card3),
          const SizedBox(width: 14),
          Expanded(child: card4),
        ],
      );
    } else if (constraints.maxWidth >= 540) {
      return Column(
        children: [
          Row(
            children: [
              Expanded(child: card1),
              const SizedBox(width: 14),
              Expanded(child: card2),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(child: card3),
              const SizedBox(width: 14),
              Expanded(child: card4),
            ],
          ),
        ],
      );
    } else {
      return Column(
        children: [
          card1,
          const SizedBox(height: 12),
          card2,
          const SizedBox(height: 12),
          card3,
          const SizedBox(height: 12),
          card4,
        ],
      );
    }
  }

  Widget _buildKpiCard({
    required String title,
    required IconData icon,
    required String value,
    int? numericValue,
    Widget? badgeWidget,
    required String subtitle,
    required double progressValue,
    required Color progressColor,
    VoidCallback? onTap,
    bool isSelected = false,
    String? tooltip,
  }) {
    final cardContent = AnimatedContainer(
      duration: isReducedMotion(context) ? Duration.zero : kDurationFast,
      curve: kEaseOut,
      padding: const EdgeInsets.all(18),
      decoration: kSoftCardDecoration.copyWith(
        border: isSelected
            ? Border.all(color: kWorkspaceSelected, width: .75)
            : kSoftCardDecoration.border,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  title,
                  style: AppTypography.style(
                    AppTextRole.cardTitle,
                    fontSize: 11.5,
                    color: isSelected ? kOrgPrimary : kOrgTextSecondary,
                    height: 1.3,
                    letterSpacing: 0,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 8),
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: isSelected
                      ? kOrgPrimary.withValues(alpha: 0.10)
                      : const Color(0xFFF6F6F6),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Center(
                  child: Icon(
                    icon,
                    size: 18,
                    color: isSelected ? kOrgPrimary : kOrgTextSecondary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              numericValue != null
                  ? OrgMetricCount(
                      motionId: 'applications.$title',
                      targetValue: numericValue,
                      style: orgTabularFigures(
                        AppTypography.style(
                          AppTextRole.metric,
                          fontSize: 24,
                          color: kOrgTextPrimary,
                          height: 1.2,
                          letterSpacing: -0.3,
                        ),
                      ),
                    )
                  : Text(
                      value,
                      style: orgTabularFigures(
                        AppTypography.style(
                          AppTextRole.metric,
                          fontSize: 24,
                          color: kOrgTextPrimary,
                          height: 1.2,
                          letterSpacing: -0.3,
                        ),
                      ),
                    ),
              if (badgeWidget != null) ...[badgeWidget],
            ],
          ),
          const SizedBox(height: 4),
          Text(
            subtitle,
            style: AppTypography.style(
              AppTextRole.caption,
              fontSize: 11.5,
              color: kOrgTextSecondary,
              height: 1.4,
              letterSpacing: 0,
            ),
          ),
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: progressValue,
              minHeight: 5,
              backgroundColor: const Color(0xFFE2E4E3),
              valueColor: AlwaysStoppedAnimation<Color>(progressColor),
            ),
          ),
        ],
      ),
    );
    if (onTap != null) {
      Widget interactive = PressableScale(
        scale: 0.985,
        child: Material(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(26),
          child: InkWell(
            borderRadius: BorderRadius.circular(26),
            onTap: onTap,
            hoverColor: const Color(0xFFF8F8F8),
            child: cardContent,
          ),
        ),
      );
      if (tooltip != null) {
        interactive = Tooltip(message: tooltip, child: interactive);
      }
      return interactive;
    }
    return cardContent;
  }

  // ===========================================================================
  // SECTION 3: Segment Filter Tabs & Multifunction Toolbar
  // ===========================================================================
  Widget _buildFilterAndToolbar({
    required int allCount,
    required int pendingCount,
    required int interviewCount,
    required int approvedCount,
    required int rejectedCount,
    required List<Scholarship> scholarships,
    required Map<String, ApplicantProfile> profiles,
    required bool isDesktop,
  }) {
    final labels = [
      'All Applications',
      'Under Review',
      'Pending Categorization',
      'Approved / Awarded',
      'Not Qualified',
    ];
    final counts = [
      allCount,
      pendingCount,
      interviewCount,
      approvedCount,
      rejectedCount,
    ];
    final schools = profiles.values
        .map((p) => p.school)
        .whereType<String>()
        .where((s) => s.trim().isNotEmpty)
        .toSet();
    final activeFilters =
        (_selectedScholarshipId != null ? 1 : 0) +
        (_selectedHei != null && _selectedHei != 'All' ? 1 : 0) +
        (_selectedGwaRange != 'All' ? 1 : 0) +
        (_assignedToMe ? 1 : 0);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (var i = 0; i < labels.length; i++)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text('${labels[i]} (${counts[i]})'),
                    selected: _selectedSegment == i,
                    onSelected: (_) => setState(() => _selectedSegment = i),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        LayoutBuilder(
          builder: (context, box) {
            final search = TextField(
              controller: _searchController,
              onChanged: (value) => setState(() => _searchQuery = value.trim()),
              style: AppTypography.style(
                AppTextRole.input,
                fontSize: 12.5,
                height: 1.4,
                color: kOrgTextPrimary,
                letterSpacing: 0,
              ),
              decoration: const InputDecoration(
                hintText: 'Search applicants or programs',
                prefixIcon: Icon(Icons.search_rounded),
                isDense: true,
                contentPadding: EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 12,
                ),
                border: OutlineInputBorder(),
              ),
            );
            final controls = Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                OutlinedButton.icon(
                  onPressed: () => setState(() => _showFilters = !_showFilters),
                  icon: const Icon(Icons.tune_rounded, size: 18),
                  label: Text(
                    activeFilters == 0 ? 'Filters' : 'Filters ($activeFilters)',
                  ),
                ),
                if (activeFilters > 0 || _searchQuery.isNotEmpty)
                  TextButton(
                    onPressed: () {
                      setState(() {
                        _searchController.clear();
                        _searchQuery = '';
                        _selectedScholarshipId = null;
                        _selectedHei = null;
                        _selectedGwaRange = 'All';
                        _assignedToMe = false;
                      });
                    },
                    child: const Text('Reset filters'),
                  ),
              ],
            );
            if (box.maxWidth < 600 ||
                MediaQuery.textScalerOf(context).scale(14) > 20) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [search, const SizedBox(height: 8), controls],
              );
            }
            return Row(
              children: [
                Expanded(child: search),
                const SizedBox(width: 12),
                controls,
              ],
            );
          },
        ),
        if (_showFilters || activeFilters > 0) ...[
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              _buildFilterDropdown<String>(
                label: 'Scholarship',
                valueText: _selectedScholarshipId == null
                    ? 'All Scholarships'
                    : scholarships
                              .where((s) => s.id == _selectedScholarshipId)
                              .map((s) => s.title)
                              .firstOrNull ??
                          'Selected program',
                items: [
                  const PopupMenuItem(
                    value: '',
                    child: Text('All Scholarships'),
                  ),
                  for (final s in scholarships)
                    PopupMenuItem(value: s.id, child: Text(s.title)),
                ],
                onSelected: (value) => setState(
                  () => _selectedScholarshipId = value.isEmpty ? null : value,
                ),
              ),
              _buildFilterDropdown<String>(
                label: 'HEI',
                valueText: _selectedHei ?? 'All',
                items: [
                  const PopupMenuItem(
                    value: 'All',
                    child: Text('All Universities'),
                  ),
                  for (final school in schools)
                    PopupMenuItem(value: school, child: Text(school)),
                ],
                onSelected: (value) => setState(() => _selectedHei = value),
              ),
              _buildFilterDropdown<String>(
                label: 'GWA',
                valueText: _selectedGwaRange,
                items: [
                  for (final range in [
                    'All',
                    '1.00 - 1.50',
                    '1.51 - 2.00',
                    '2.01 - 3.00',
                  ])
                    PopupMenuItem(value: range, child: Text(range)),
                ],
                onSelected: (value) =>
                    setState(() => _selectedGwaRange = value),
              ),
              FilterChip(
                label: const Text('Assigned to Me'),
                selected: _assignedToMe,
                onSelected: (value) => setState(() => _assignedToMe = value),
              ),
            ],
          ),
        ],
      ],
    );
  }

  Widget _buildFilterDropdown<T>({
    required String label,
    required String valueText,
    required List<PopupMenuEntry<T>> items,
    required void Function(T) onSelected,
  }) {
    return PopupMenuButton<T>(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      tooltip: 'Filter by $label',
      onSelected: onSelected,
      itemBuilder: (ctx) => items,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: const Color(0xFFF6F6F6),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              '$label: ',
              style: AppTypography.style(
                AppTextRole.label,
                fontSize: 11.5,
                color: kOrgTextSecondary,
                height: 1.3,
                letterSpacing: 0,
              ),
            ),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 140),
              child: Text(
                valueText,
                style: AppTypography.style(
                  AppTextRole.label,
                  fontSize: 11.5,
                  color: kOrgTextPrimary,
                  height: 1.2,
                  letterSpacing: -0.15,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const SizedBox(width: 4),
            const Icon(
              Icons.expand_more_rounded,
              size: 16,
              color: kOrgTextSecondary,
            ),
          ],
        ),
      ),
    );
  }

  // ===========================================================================
  // SECTION 4: Dossier Squircle Cards List
  // ===========================================================================
  Widget _buildDossierList({
    required List<Application> apps,
    required Map<String, ApplicantProfile> profiles,
    required Map<String, Scholarship> scholarshipsMap,
    required bool isDesktop,
  }) => LayoutBuilder(
    builder: (context, box) {
      final columns =
          box.maxWidth >= 850 &&
          MediaQuery.textScalerOf(context).scale(14) <= 20;
      Widget cell(String text, {bool heading = false}) => Text(
        text,
        style: AppTypography.style(
          heading ? AppTextRole.label : AppTextRole.body,
          fontSize: heading ? 12 : 13,
          height: 1.4,
          color: heading ? kOrgTextSecondary : kOrgTextPrimary,
          letterSpacing: 0,
        ),
      );
      return Container(
        decoration: kSoftCardDecoration,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (columns)
              Padding(
                padding: const EdgeInsets.all(20),
                child: Row(
                  children: [
                    Expanded(flex: 3, child: cell('Applicant', heading: true)),
                    const SizedBox(width: 20),
                    Expanded(flex: 3, child: cell('Program', heading: true)),
                    const SizedBox(width: 20),
                    Expanded(
                      flex: 2,
                      child: cell('Submitted / updated', heading: true),
                    ),
                    const SizedBox(width: 20),
                    Expanded(flex: 2, child: cell('Status', heading: true)),
                    const SizedBox(width: 20),
                    SizedBox(width: 130, child: cell('Review', heading: true)),
                  ],
                ),
              ),
            for (final app in apps) ...[
              if (columns || app != apps.first)
                const Divider(height: 1, color: kOrgBorder),
              Builder(
                builder: (context) {
                  final profile = profiles[app.userId];
                  final scholarship = scholarshipsMap[app.scholarshipId];
                  final date = app.appliedAt ?? app.updatedAt;
                  final applicant = Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        profile?.fullName.trim().isNotEmpty == true
                            ? profile!.fullName
                            : 'Applicant #${app.userId}',
                        style: AppTypography.style(
                          AppTextRole.cardTitle,
                          fontSize: 16.5,
                          height: 1.2,
                          color: kOrgTextPrimary,
                          letterSpacing: -.15,
                        ),
                      ),
                      const SizedBox(height: 5),
                      cell(
                        [profile?.school, profile?.course]
                            .whereType<String>()
                            .where((s) => s.isNotEmpty)
                            .join(' · '),
                      ),
                      if (profile != null && profile.gpa > 0)
                        cell('GWA ${profile.gpa.toStringAsFixed(2)}'),
                    ],
                  );
                  final program = cell(
                    scholarship?.title ?? 'Program unavailable',
                  );
                  final submitted = cell(
                    date == null
                        ? 'Date unavailable'
                        : MaterialLocalizations.of(context)
                              .formatMediumDate(date.toLocal()),
                  );
                  final status = Align(
                    alignment: Alignment.centerLeft,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color:
                            app.status == ApplicationStatus.rejected ||
                                app.status == ApplicationStatus.withdrawn
                            ? kOrgBadgeRejectedBg
                            : app.status == ApplicationStatus.approved ||
                                  app.status == ApplicationStatus.awarded
                            ? kOrgBadgeApprovedBg
                            : kWorkspaceSubtle,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        switch (app.status) {
                          ApplicationStatus.underReview => 'Under Review',
                          ApplicationStatus.submitted => 'Submitted',
                          ApplicationStatus.draft => 'Draft',
                          ApplicationStatus.approved => 'Approved',
                          ApplicationStatus.awarded => 'Awarded',
                          ApplicationStatus.rejected => 'Rejected',
                          ApplicationStatus.withdrawn => 'Withdrawn',
                        },
                        style: AppTypography.style(
                          AppTextRole.badge,
                          fontSize: 11,
                          height: 1.3,
                          color:
                              app.status == ApplicationStatus.rejected ||
                                  app.status == ApplicationStatus.withdrawn
                              ? kOrgBadgeRejectedText
                              : app.status == ApplicationStatus.approved ||
                                    app.status == ApplicationStatus.awarded
                              ? kOrgBadgeApprovedText
                              : kWorkspaceInk,
                          letterSpacing: 0,
                        ),
                      ),
                    ),
                  );
                  final review = FilledButton(
                    onPressed: () {
                      ApplicantReviewDrawer.show(
                        context,
                        application: app,
                        scholarship: scholarship,
                        applicantProfile: profile,
                        onStatusChanged: () {
                          ref
                              .read(incomingApplicationsProvider.notifier)
                              .refresh();
                        },
                      );
                    },
                    child: const Tooltip(
                      message: 'Review application',
                      child: Text('Review'),
                    ),
                  );
                  return Padding(
                    padding: const EdgeInsets.all(20),
                    child: columns
                        ? Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(flex: 3, child: applicant),
                              const SizedBox(width: 20),
                              Expanded(flex: 3, child: program),
                              const SizedBox(width: 20),
                              Expanded(flex: 2, child: submitted),
                              const SizedBox(width: 20),
                              Expanded(flex: 2, child: status),
                              const SizedBox(width: 20),
                              SizedBox(width: 130, child: review),
                            ],
                          )
                        : Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              applicant,
                              const SizedBox(height: 12),
                              program,
                              const SizedBox(height: 8),
                              submitted,
                              const SizedBox(height: 12),
                              status,
                              const SizedBox(height: 16),
                              review,
                            ],
                          ),
                  );
                },
              ),
            ],
          ],
        ),
      );
    },
  );
  // ===========================================================================
  // SECTION 5: Regulatory Compliance Notice & Pagination
  // ===========================================================================
  Widget _buildFooterAndPagination({
    required int displayCount,
    required int totalCount,
    required bool isDesktop,
  }) => Text(
    'Showing $displayCount of $totalCount applications',
    style: AppTypography.style(
      AppTextRole.caption,
      fontSize: 12,
      color: kOrgTextSecondary,
      height: 1.4,
      letterSpacing: 0,
    ),
  );
  Widget _buildEmptyState() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 48, horizontal: 24),
      decoration: kSoftCardDecoration,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              color: const Color(0xFFF6F6F6),
              borderRadius: BorderRadius.circular(26),
            ),
            child: const Center(
              child: Icon(
                Icons.inbox_outlined,
                size: 28,
                color: kOrgTextSecondary,
              ),
            ),
          ),
          const SizedBox(height: 14),
          Text(
            'No Applications in this View',
            style: AppTypography.style(
              AppTextRole.cardTitle,
              fontSize: 16,
              height: 1.2,
              color: kOrgTextPrimary,
              letterSpacing: -0.15,
            ),
          ),
          const SizedBox(height: 6),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Text(
              'No candidate applications match the selected filter criteria. Try adjusting or resetting the filters.',
              style: AppTypography.style(
                AppTextRole.body,
                fontSize: 13,
                color: kOrgTextSecondary,
                height: 1.4,
                letterSpacing: 0,
              ),
              textAlign: TextAlign.center,
            ),
          ),
        ],
      ),
    );
  }

  // ===========================================================================
  // Loading Skeleton Placeholder (Section 5.6)
  // ===========================================================================
  Widget _buildSkeleton({required bool isDesktop}) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final isWide = constraints.maxWidth >= 900;
        return SingleChildScrollView(
          physics: const NeverScrollableScrollPhysics(),
          padding: EdgeInsets.symmetric(
            horizontal: isWide ? 32 : 16,
            vertical: isWide ? 28 : 20,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Header Skeleton
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: const [
                        SkeletonBand(width: 140, height: 20, borderRadius: 10),
                        SizedBox(height: 8),
                        SkeletonBand(width: 260, height: 26, borderRadius: 6),
                        SizedBox(height: 8),
                        SkeletonBand(width: 380, height: 14, borderRadius: 6),
                      ],
                    ),
                  ),
                  if (isWide)
                    Row(
                      children: const [
                        SkeletonBand(width: 150, height: 40, borderRadius: 12),
                        SizedBox(width: 10),
                        SkeletonBand(width: 140, height: 40, borderRadius: 12),
                      ],
                    ),
                ],
              ),
              const SizedBox(height: 24),
              // 4-KPI Bento Strip Skeleton
              if (isWide)
                Row(
                  children: List.generate(
                    4,
                    (i) => Expanded(
                      child: Container(
                        margin: EdgeInsets.only(right: i < 3 ? 14 : 0),
                        padding: const EdgeInsets.all(18),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(26),
                          border: Border.all(color: const Color(0xFFE5E7EB)),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: const [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Flexible(
                                  child: SkeletonBand(width: 80, height: 12),
                                ),
                                SizedBox(width: 4),
                                SkeletonBand(
                                  width: 28,
                                  height: 28,
                                  borderRadius: 14,
                                ),
                              ],
                            ),
                            SizedBox(height: 12),
                            SkeletonBand(width: 60, height: 28),
                            SizedBox(height: 12),
                            SkeletonBand(
                              width: double.infinity,
                              height: 6,
                              borderRadius: 3,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                )
              else
                Column(
                  children: List.generate(
                    4,
                    (i) => Container(
                      margin: const EdgeInsets.only(bottom: 12),
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(26),
                        border: Border.all(color: const Color(0xFFE5E7EB)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: const [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Flexible(
                                child: SkeletonBand(width: 80, height: 12),
                              ),
                              SizedBox(width: 4),
                              SkeletonBand(
                                width: 28,
                                height: 28,
                                borderRadius: 14,
                              ),
                            ],
                          ),
                          SizedBox(height: 12),
                          SkeletonBand(width: 60, height: 28),
                          SizedBox(height: 12),
                          SkeletonBand(
                            width: double.infinity,
                            height: 6,
                            borderRadius: 3,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              const SizedBox(height: 24),
              // Toolbar Skeleton
              if (isWide)
                Row(
                  children: const [
                    Flexible(
                      child: SkeletonBand(
                        width: 320,
                        height: 36,
                        borderRadius: 12,
                      ),
                    ),
                    SizedBox(width: 12),
                    SkeletonBand(width: 220, height: 36, borderRadius: 10),
                  ],
                )
              else
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: const [
                    SkeletonBand(
                      width: double.infinity,
                      height: 36,
                      borderRadius: 12,
                    ),
                    SizedBox(height: 8),
                    SkeletonBand(width: 200, height: 36, borderRadius: 10),
                  ],
                ),
              const SizedBox(height: 18),
              // Dossier Cards Skeletons
              ...List.generate(
                3,
                (index) => Container(
                  margin: const EdgeInsets.only(bottom: 12),
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(26),
                    border: Border.all(color: const Color(0xFFE5E7EB)),
                  ),
                  child: isWide
                      ? Row(
                          children: [
                            const SkeletonBand(
                              width: 48,
                              height: 48,
                              borderRadius: 16,
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: const [
                                  SkeletonBand(width: 180, height: 18),
                                  SizedBox(height: 8),
                                  SkeletonBand(width: 280, height: 14),
                                ],
                              ),
                            ),
                            const SizedBox(width: 16),
                            const SkeletonBand(
                              width: 120,
                              height: 32,
                              borderRadius: 12,
                            ),
                            const SizedBox(width: 12),
                            const SkeletonBand(
                              width: 110,
                              height: 36,
                              borderRadius: 12,
                            ),
                          ],
                        )
                      : Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                const SkeletonBand(
                                  width: 44,
                                  height: 44,
                                  borderRadius: 14,
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: const [
                                      SkeletonBand(width: 140, height: 16),
                                      SizedBox(height: 6),
                                      SkeletonBand(width: 180, height: 12),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: const [
                                SkeletonBand(
                                  width: 100,
                                  height: 24,
                                  borderRadius: 12,
                                ),
                                SkeletonBand(
                                  width: 90,
                                  height: 32,
                                  borderRadius: 10,
                                ),
                              ],
                            ),
                          ],
                        ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
