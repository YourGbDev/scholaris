// lib/features/provider/presentation/provider_scholarships_tab.dart
//
// "My Scholarships" management tab for the Provider Console.
// Built to match Stitch design reference: scholaris_provider_dashboard.

import 'package:scholaris/shared/theme/app_typography.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../shared/theme/app_theme.dart';
import '../../../shared/utils/constants.dart';
import '../../../shared/widgets/responsive_container.dart';
import '../../../shared/widgets/state_views.dart';
import '../../applications/providers/applications_provider.dart';
import '../../scholarships/models/scholarship.dart';
import '../providers/provider_scholarships_provider.dart';
import 'scholarship_form_screen.dart';
import 'widgets/scholarship_qr_dialog.dart';

class ProviderScholarshipsTab extends ConsumerStatefulWidget {
  const ProviderScholarshipsTab({super.key});

  @override
  ConsumerState<ProviderScholarshipsTab> createState() =>
      _ProviderScholarshipsTabState();
}

class _ProviderScholarshipsTabState
    extends ConsumerState<ProviderScholarshipsTab> {
  final TextEditingController _searchController = TextEditingController();

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _openCreateScreen() {
    Navigator.of(context).push(
      MaterialPageRoute<bool>(builder: (_) => const ScholarshipFormScreen()),
    );
  }

  void _openEditScreen(Scholarship scholarship) {
    Navigator.of(context).push(
      MaterialPageRoute<bool>(
        builder: (_) => ScholarshipFormScreen(
          scholarshipId: scholarship.id,
          initialScholarship: scholarship,
        ),
      ),
    );
  }

  Future<void> _confirmDelete(
    Scholarship scholarship,
    int applicantCount,
  ) async {
    // Snapshot the palette: this body uses colors after awaits.
    final palette = context.colors;
    Color adaptNow(Color c) =>
        palette.isDark ? scholarisDarkVariant(c) : c;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          'Delete Scholarship?',
          style: AppTypography.style(
            AppTextRole.cardTitle,
            fontSize: 18,
            height: 1.2,
            letterSpacing: -0.15,
          ),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Are you sure you want to delete "${scholarship.title}"?',
              style: AppTypography.style(
                AppTextRole.body,
                fontSize: 14,
                height: 1.4,
                letterSpacing: 0,
              ),
            ),
            if (applicantCount > 0) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: palette.errorSoft,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.warning_amber_rounded,
                      color: palette.error,
                      size: 20,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'This scholarship has $applicantCount student application(s). '
                        'Deactivating instead of deleting is strongly recommended.',
                        style: AppTypography.style(
                          AppTextRole.body,
                          fontSize: 12,
                          color: palette.error,
                          height: 1.4,
                          letterSpacing: 0,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(
              'Cancel',
              style: AppTypography.style(
                AppTextRole.button,
                color: adaptNow(Colors.black54),
                height: 1.4,
                letterSpacing: 0,
              ),
            ),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: palette.error),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(
              'Delete',
              style: AppTypography.style(
                AppTextRole.button,
                color: adaptNow(Colors.white),
                height: 1.4,
                letterSpacing: 0,
              ),
            ),
          ),
        ],
      ),
    );

    if (confirmed == true && mounted) {
      try {
        await ref
            .read(providerScholarshipsProvider.notifier)
            .deleteScholarship(scholarship.id);
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Deleted "${scholarship.title}".')),
        );
      } catch (e) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not delete this scholarship. Check your connection and try again.')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final scholarshipsAsync = ref.watch(providerScholarshipsProvider);
    final filteredAsync = ref.watch(filteredProviderScholarshipsProvider);
    final statusFilter = ref.watch(providerScholarshipStatusFilterProvider);
    final applicationsAsync = ref.watch(incomingApplicationsProvider);

    final incomingApps = applicationsAsync.valueOrNull ?? const [];

    return ResponsiveContainer(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Organization Overview Header & Create Program button
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: context.adapt(kPrimarySoft),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.verified_rounded,
                                size: 13,
                                color: context.colors.brand,
                              ),
                              const SizedBox(width: 4),
                              Text(
                                'Accredited Govt Agency',
                                style: AppTypography.style(
                                  AppTextRole.badge,
                                  fontSize: 10,
                                  color: context.colors.brand,
                                  height: 1.2,
                                  letterSpacing: -0.15,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: context.adapt(Colors.black).withValues(alpha: 0.04),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Text(
                            'DOST-SEI Portal',
                            style: AppTypography.style(
                              AppTextRole.badge,
                              fontSize: 10,
                              color: context.adapt(Colors.black54),
                              height: 1.4,
                              letterSpacing: 0,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'My Scholarships',
                            style: AppTypography.style(
                              AppTextRole.screenTitle,
                              fontSize: 15,
                              color: context.colors.brand,
                              height: 1.2,
                              letterSpacing: -0.15,
                            ),
                          ),
                          const SizedBox(height: 1),
                          Text(
                            'Scholarship programs',
                            style: AppTypography.style(
                              AppTextRole.subtitle,
                              fontSize: 11,
                              color: context.adapt(Colors.black54),
                              height: 1.4,
                              letterSpacing: 0,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    ElevatedButton.icon(
                      onPressed: _openCreateScreen,
                      icon: const Icon(Icons.add_rounded, size: 18),
                      label: Text(
                        'New Program',
                        style: AppTypography.style(
                          AppTextRole.button,
                          fontSize: 13,
                          height: 1.4,
                          letterSpacing: 0,
                        ),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: context.colors.brand,
                        foregroundColor: context.adapt(Colors.white),
                        elevation: 0,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),

          // Overview Metrics Bento Grid (when data loaded)
          scholarshipsAsync.maybeWhen(
            data: (all) {
              if (all.isEmpty) return const SizedBox.shrink();
              final activeCount = all.where((s) => s.isActive).length;
              final closedCount = all.length - activeCount;

              return Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                child: Row(
                  children: [
                    _MetricPill(
                      label: 'Total',
                      count: all.length,
                      color: context.colors.brand,
                    ),
                    const SizedBox(width: 8),
                    _MetricPill(
                      label: 'Active',
                      count: activeCount,
                      color: context.adapt(Color(0xFF1B7A43)),
                    ),
                    const SizedBox(width: 8),
                    _MetricPill(
                      label: 'Closed',
                      count: closedCount,
                      color: context.adapt(Colors.black54),
                    ),
                    const SizedBox(width: 8),
                    _MetricPill(
                      label: 'Applicants',
                      count: incomingApps.length,
                      color: context.adapt(kNavyTrust),
                    ),
                  ],
                ),
              );
            },
            orElse: () => const SizedBox.shrink(),
          ),

          // Search and Filter Bar
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
            child: Row(
              children: [
                Expanded(
                  child: SizedBox(
                    height: 38,
                    child: TextField(
                      controller: _searchController,
                      style: AppTypography.style(
                        AppTextRole.input,
                        fontSize: 13,
                        height: 1.4,
                        letterSpacing: 0,
                      ),
                      decoration: InputDecoration(
                        hintText: 'Search programs...',
                        hintStyle: AppTypography.style(
                          AppTextRole.placeholder,
                          fontSize: 12,
                          color: context.adapt(Colors.black38),
                          height: 1.4,
                          letterSpacing: 0,
                        ),
                        prefixIcon: Icon(
                          Icons.search_rounded,
                          size: 18,
                          color: context.adapt(Colors.black45),
                        ),
                        suffixIcon: _searchController.text.isNotEmpty
                            ? IconButton(
                                icon: const Icon(Icons.close_rounded, size: 16),
                                onPressed: () {
                                  _searchController.clear();
                                  ref
                                          .read(
                                            providerScholarshipSearchQueryProvider
                                                .notifier,
                                          )
                                          .state =
                                      '';
                                  setState(() {});
                                },
                              )
                            : null,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 0,
                        ),
                        filled: true,
                        fillColor: context.adapt(Colors.white),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                          borderSide: BorderSide(color: context.adapt(Colors.black12)),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                          borderSide: BorderSide(color: context.adapt(Colors.black12)),
                        ),
                      ),
                      onChanged: (val) {
                        ref
                                .read(
                                  providerScholarshipSearchQueryProvider
                                      .notifier,
                                )
                                .state =
                            val;
                        setState(() {});
                      },
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                _FilterChip(
                  label: 'All',
                  selected: statusFilter == 'all',
                  onTap: () =>
                      ref
                              .read(
                                providerScholarshipStatusFilterProvider
                                    .notifier,
                              )
                              .state =
                          'all',
                ),
                const SizedBox(width: 6),
                _FilterChip(
                  label: 'Active',
                  selected: statusFilter == 'active',
                  onTap: () =>
                      ref
                              .read(
                                providerScholarshipStatusFilterProvider
                                    .notifier,
                              )
                              .state =
                          'active',
                ),
                const SizedBox(width: 6),
                _FilterChip(
                  label: 'Closed',
                  selected: statusFilter == 'closed',
                  onTap: () =>
                      ref
                              .read(
                                providerScholarshipStatusFilterProvider
                                    .notifier,
                              )
                              .state =
                          'closed',
                ),
              ],
            ),
          ),

          const SizedBox(height: 6),

          // Scholarships List
          Expanded(
            child: filteredAsync.when(
              loading: () => const LoadingView(),
              error: (err, _) => ErrorView(
                message: 'Could not load your scholarships.',
                onRetry: () =>
                    ref.read(providerScholarshipsProvider.notifier).refresh(),
              ),
              data: (scholarships) {
                if (scholarships.isEmpty) {
                  final query = ref.watch(
                    providerScholarshipSearchQueryProvider,
                  );
                  if (query.isNotEmpty || statusFilter != 'all') {
                    return const EmptyView(
                      icon: Icons.search_off_rounded,
                      title: 'No matching scholarships',
                      message: 'Try adjusting your search query or filter.',
                    );
                  }
                  return Center(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              color: context.adapt(kPrimarySoft),
                              shape: BoxShape.circle,
                            ),
                            child: Icon(
                              Icons.school_outlined,
                              size: 36,
                              color: context.colors.brand,
                            ),
                          ),
                          const SizedBox(height: 14),
                          Text(
                            'No scholarship programs yet',
                            style: AppTypography.style(
                              AppTextRole.cardTitle,
                              fontSize: 18,
                              color: context.colors.brand,
                              height: 1.2,
                              letterSpacing: -0.15,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            'Publish your organization\'s scholarships so eligible Filipino students can discover and apply for them.',
                            textAlign: TextAlign.center,
                            style: AppTypography.style(
                              AppTextRole.body,
                              fontSize: 13,
                              color: context.adapt(Colors.black54),
                              height: 1.4,
                              letterSpacing: 0,
                            ),
                          ),
                          const SizedBox(height: 16),
                          ElevatedButton.icon(
                            onPressed: _openCreateScreen,
                            icon: const Icon(Icons.add_rounded),
                            label: const Text('Create First Scholarship'),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: context.colors.brand,
                              foregroundColor: context.adapt(Colors.white),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 20,
                                vertical: 12,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                }

                return ListView.separated(
                  padding: const EdgeInsets.fromLTRB(20, 6, 20, 24),
                  itemCount: scholarships.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 12),
                  itemBuilder: (context, index) {
                    final s = scholarships[index];
                    final applicantCount = incomingApps
                        .where((app) => app.scholarshipId == s.id)
                        .length;

                    return _ScholarshipCard(
                      scholarship: s,
                      applicantCount: applicantCount,
                      onEdit: () => _openEditScreen(s),
                      onToggleActive: (val) async {
                        final messenger = ScaffoldMessenger.of(context);
                        try {
                          await ref
                              .read(providerScholarshipsProvider.notifier)
                              .toggleActive(s.id, val);
                        } on PublishNeedsVerificationException {
                          messenger.showSnackBar(
                            const SnackBar(
                              content: Text(
                                PublishNeedsVerificationException.message,
                              ),
                            ),
                          );
                        } catch (_) {
                          messenger.showSnackBar(
                            const SnackBar(
                              content: Text(
                                'Could not update this scholarship. Try again.',
                              ),
                            ),
                          );
                        }
                      },
                      onDelete: () => _confirmDelete(s, applicantCount),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _MetricPill extends StatelessWidget {
  const _MetricPill({
    required this.label,
    required this.count,
    required this.color,
  });

  final String label;
  final int count;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withValues(alpha: 0.2)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            '$count',
            style: AppTypography.style(
              AppTextRole.metric,
              fontSize: 13,
              color: color,
              height: 1.4,
              letterSpacing: 0,
            ),
          ),
          const SizedBox(width: 4),
          Text(
            label,
            style: AppTypography.style(
              AppTextRole.label,
              fontSize: 11,
              color: color,
              height: 1.4,
              letterSpacing: 0,
            ),
          ),
        ],
      ),
    );
  }
}

class _FilterChip extends StatelessWidget {
  const _FilterChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: selected ? context.adapt(Color(0xFF25282A)) : context.adapt(Colors.white),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: selected ? context.adapt(Color(0xFF25282A)) : context.colors.cardBorder,
          ),
        ),
        child: Text(
          label,
          style: AppTypography.style(
            AppTextRole.label,
            fontSize: 12,
            color: selected ? context.adapt(Colors.white) : context.adapt(Colors.black87),
            height: 1.4,
            letterSpacing: 0,
          ),
        ),
      ),
    );
  }
}

class _ScholarshipCard extends StatelessWidget {
  const _ScholarshipCard({
    required this.scholarship,
    required this.applicantCount,
    required this.onEdit,
    required this.onToggleActive,
    required this.onDelete,
  });

  final Scholarship scholarship;
  final int applicantCount;
  final VoidCallback onEdit;
  final ValueChanged<bool> onToggleActive;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final s = scholarship;
    final isActive = s.isActive;
    final deadlineStr = deadlineLabel(s.deadline);

    return Container(
      decoration: BoxDecoration(
        color: context.adapt(Colors.white),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isActive
              ? context.adapt(Colors.black12)
              : context.adapt(Colors.black).withValues(alpha: 0.06),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Top Row: Title + Status Pill
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        s.title,
                        style: AppTypography.style(
                          AppTextRole.cardTitle,
                          fontSize: 15,
                          color: isActive ? context.colors.brand : context.adapt(Colors.black54),
                          height: 1.2,
                          letterSpacing: -0.15,
                        ),
                      ),
                      if (s.provider != null) ...[
                        const SizedBox(height: 2),
                        Text(
                          s.provider!,
                          style: AppTypography.style(
                            AppTextRole.caption,
                            fontSize: 12,
                            color: context.adapt(Colors.black54),
                            height: 1.4,
                            letterSpacing: 0,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: isActive
                        ? context.adapt(Color(0xFF1B7A43)).withValues(alpha: 0.12)
                        : context.adapt(Colors.black).withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    isActive ? 'Active' : 'Closed',
                    style: AppTypography.style(
                      AppTextRole.badge,
                      fontSize: 11,
                      color: isActive
                          ? context.adapt(Color(0xFF1B7A43))
                          : context.adapt(Colors.black54),
                      height: 1.4,
                      letterSpacing: 0,
                    ),
                  ),
                ),
              ],
            ),

            const SizedBox(height: 10),

            // Statistics Strip
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: context.adapt(Colors.black).withValues(alpha: 0.02),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Row(
                      children: [
                        Icon(
                          Icons.group_rounded,
                          size: 16,
                          color: context.colors.brand,
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Candidates',
                                style: AppTypography.style(
                                  AppTextRole.label,
                                  fontSize: 10,
                                  color: context.adapt(Colors.black45),
                                  height: 1.4,
                                  letterSpacing: 0,
                                ),
                              ),
                              Text(
                                '$applicantCount Total',
                                style: AppTypography.style(
                                  AppTextRole.metric,
                                  fontSize: 12,
                                  color: context.adapt(Colors.black87),
                                  height: 1.2,
                                  letterSpacing: -0.15,
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Row(
                      children: [
                        Icon(
                          Icons.event_available_rounded,
                          size: 16,
                          color: context.adapt(Color(0xFFD97706)),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Deadline',
                                style: AppTypography.style(
                                  AppTextRole.label,
                                  fontSize: 10,
                                  color: context.adapt(Colors.black45),
                                  height: 1.4,
                                  letterSpacing: 0,
                                ),
                              ),
                              Text(
                                deadlineStr,
                                style: AppTypography.style(
                                  AppTextRole.caption,
                                  fontSize: 12,
                                  color: context.adapt(Colors.black87),
                                  height: 1.2,
                                  letterSpacing: -0.15,
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 12),

            // Action bar
            Row(
              children: [
                OutlinedButton.icon(
                  onPressed: onEdit,
                  icon: const Icon(Icons.edit_outlined, size: 14),
                  label: const Text('Edit'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: context.colors.brand,
                    side: BorderSide(color: context.colors.brand.withValues(alpha: 0.3)),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    visualDensity: VisualDensity.compact,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(6),
                    ),
                  ),
                ),
                const SizedBox(width: 4),
                IconButton(
                  icon: const Icon(Icons.qr_code_rounded, size: 18),
                  tooltip: 'Show QR Code',
                  color: context.colors.brand,
                  onPressed: () =>
                      showScholarshipQrDialog(context, scholarship),
                  visualDensity: VisualDensity.compact,
                ),
                IconButton(
                  icon: const Icon(Icons.delete_outline_rounded, size: 18),
                  tooltip: 'Delete Scholarship',
                  color: context.colors.error,
                  onPressed: onDelete,
                  visualDensity: VisualDensity.compact,
                ),
                const Spacer(),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      isActive ? 'Active' : 'Closed',
                      style: AppTypography.style(
                        AppTextRole.badge,
                        fontSize: 11,
                        color: isActive ? context.colors.brand : context.adapt(Colors.black45),
                        height: 1.4,
                        letterSpacing: 0,
                      ),
                    ),
                    const SizedBox(width: 4),
                    Switch.adaptive(
                      value: isActive,
                      activeTrackColor: context.colors.brand,
                      onChanged: onToggleActive,
                      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                  ],
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
