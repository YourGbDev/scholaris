import 'package:scholaris/shared/theme/scholaris_colors.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:scholaris/features/provider/presentation/workspace/ws_components.dart';
import 'package:scholaris/features/provider/presentation/workspace/ws_format.dart';
import 'package:scholaris/features/provider/presentation/workspace/ws_tokens.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../features/admin/presentation/admin_analytics_provider.dart';
import '../../features/community/presentation/admin_moderation_queue_screen.dart';
import '../../features/provider/repositories/support_concern_repository.dart';
import '../../features/safety/data/safety_report_repository.dart';
import '../../features/safety/models/safety_report.dart';
import '../../features/scholarships/providers/scholarships_provider.dart';
import '../../shared/theme/app_motion.dart';
import '../models/safety_report_presentation.dart';
import 'support_concerns_screen.dart';

enum _View { safety, support, moderation }

enum _Status { open, urgent, resolved, all }

/// One report row in the queue, with its scholarship context.
class _Item {
  _Item(this.group, this.row);
  final SafetyReportGroup group;
  final Map<String, dynamic> row;

  bool get open => isOpenSafetyReport(row);
  bool get urgent => isUrgentSafetyReport(row);
  DateTime? get received => safetyReportDate(row);
}

class ReportsSafetyScreen extends ConsumerStatefulWidget {
  const ReportsSafetyScreen({super.key});
  @override
  ConsumerState<ReportsSafetyScreen> createState() =>
      _ReportsSafetyScreenState();
}

class _ReportsSafetyScreenState extends ConsumerState<ReportsSafetyScreen> {
  final _searchCtl = TextEditingController();
  String _search = '', _provider = '';
  _Status _status = _Status.open;
  _View _view = _View.safety;

  @override
  void dispose() {
    _searchCtl.dispose();
    super.dispose();
  }

  static const _categoryLabels = {
    'unsafe_meetup': 'Unsafe meetup request',
    'unsafe_request': 'Unsafe meetup request',
    'harassment': 'Harassment',
    'threat': 'Threat or coercion',
    'fraud': 'Suspected fraud',
    'release_fee': 'Demand for fee',
    'payment_problem': 'Payment problem',
    'payment_not_received': 'Payment problem',
    'other': 'Other concern',
  };
  static const _relationshipLabels = {
    'experienced': 'First-hand experience',
    'first_hand': 'First-hand experience',
    'witnessed': 'Witnessed incident',
    'told': 'Someone told the reporter',
  };

  void _openSupport() => setState(() => _view = _View.support);

  Future<void> _openEvidence(BuildContext ctx, String path) async {
    try {
      final url = await ref
          .read(safetyReportRepositoryProvider)
          .getEvidenceSignedUrl(path);
      await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
    } catch (e) {
      if (ctx.mounted) {
        showWsToast(
          ctx,
          'Could not open the evidence file. Please try again.',
          error: true,
        );
      }
    }
  }

  /// Update-status dialog. Resolves true when a review was recorded.
  Future<bool> _openReview(BuildContext parentCtx, String reportId) async {
    final saved = await showDialog<String>(
      context: parentCtx,
      barrierColor: const Color(0x40171717),
      animationStyle: isReducedMotion(parentCtx)
          ? AnimationStyle.noAnimation
          : null,
      builder: (_) => _ReviewDialog(reportId: reportId),
    );
    if (saved != null && mounted) {
      showWsToast(
        context,
        'Safety report updated to ${saved.replaceAll('_', ' ')}.',
      );
    }
    return saved != null;
  }

  void _detail(_Item item, Map<String, String> names) {
    final g = item.group;
    final row = item.row;
    final category = _categoryLabels[row['category']] ??
        adminConcernLabel(row['category']);
    final (statusLabel, tone) = adminConcernStatus(row['status']);
    final evidence = row['evidence'] is List ? row['evidence'] as List : const [];
    final canReview = row['is_safety_report'] == true &&
        row['id'] != null &&
        item.open;
    final reporter = names[row['reporter_id']] ?? 'Not recorded';

    showDialog<void>(
      animationStyle: isReducedMotion(context)
          ? AnimationStyle.noAnimation
          : null,
      context: context,
      barrierColor: const Color(0x40171717),
      builder: (ctx) => WsDialog(
        title: category,
        subtitle: '${g.scholarshipTitle} · ${g.providerName}',
        width: 600,
        footer: [
          WsButton(label: 'Close', onPressed: () => Navigator.pop(ctx)),
          if (!canReview)
            WsButton(
              label: 'Open in Payment & support',
              onPressed: () {
                Navigator.pop(ctx);
                _openSupport();
              },
            ),
          if (canReview)
            WsButton(
              label: 'Update report status',
              variant: WsButtonVariant.primary,
              onPressed: () async {
                final done = await _openReview(ctx, row['id'].toString());
                if (done && ctx.mounted) Navigator.pop(ctx);
              },
            ),
        ],
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: WsSpace.x2,
              runSpacing: WsSpace.x2,
              children: [
                if (item.urgent) const WsBadge('Urgent', tone: WsTone.danger),
                WsBadge(statusLabel, tone: tone),
              ],
            ),
            const SizedBox(height: WsSpace.x4),
            _Fact('Reporter', reporter),
            _Fact('Reported', adminStamp(item.received)),
            _Fact(
              'Relationship',
              _relationshipLabels[row['relationship']] ?? 'Not recorded',
            ),
            _Fact(
              'Application',
              (row['application_id']?.toString() ?? '').isEmpty
                  ? 'Direct scholarship concern (no application)'
                  : 'Linked to an application',
            ),
            _Fact(
              'This scholarship',
              '${wsPlural(g.totalReports, 'report')} from '
                  '${wsPlural(g.distinctReporters, 'distinct reporter')}, '
                  '${g.openReports} unresolved',
            ),
            const SizedBox(height: WsSpace.x3),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(WsSpace.x3),
              decoration: BoxDecoration(
                color: context.adapt(WsColors.n50),
                borderRadius: BorderRadius.circular(WsRadius.control),
                border: Border.all(color: context.adapt(WsColors.n200)),
              ),
              child: SelectableText(
                row['description']?.toString() ?? 'Description unavailable',
                style: WsText.body(context.adapt(WsColors.n700)),
              ),
            ),
            if (row['resolution_note'] != null)
              Padding(
                padding: const EdgeInsets.only(top: WsSpace.x3),
                child: Text(
                  'Latest update: ${row['resolution_note']}',
                  style: WsText.rowTitle(context.adapt(WsColors.n900)),
                ),
              ),
            if (evidence.isNotEmpty) ...[
              const SizedBox(height: WsSpace.x4),
              Text('Attached evidence', style: WsText.section(context.adapt(WsColors.n950))),
              const SizedBox(height: WsSpace.x2),
              Wrap(
                spacing: WsSpace.x2,
                runSpacing: WsSpace.x2,
                children: [
                  for (final ev in evidence)
                    Builder(
                      builder: (_) {
                        final name = ev is SafetyReportEvidence
                            ? ev.fileName
                            : (ev is Map ? ev['file_name'] : 'Evidence file');
                        final path = ev is SafetyReportEvidence
                            ? ev.filePath
                            : (ev is Map ? ev['file_path'] : '');
                        final hasPath =
                            path != null && path.toString().isNotEmpty;
                        return WsButton(
                          label: name.toString(),
                          icon: Icons.attach_file_rounded,
                          small: true,
                          onPressed: hasPath
                              ? () => _openEvidence(ctx, path.toString())
                              : null,
                        );
                      },
                    ),
                ],
              ),
            ],
            const SizedBox(height: WsSpace.x4),
            Text(
              'Private admin review. Counts indicate review priorities, not '
              'findings of wrongdoing. Student reports and attached evidence '
              'are confidential to authorized administrators.',
              style: WsText.small(context.adapt(WsColors.n500)),
            ),
          ],
        ),
      ),
    );
  }

  void _retry() {
    ref.invalidate(adminSafetyReportsProvider);
    ref.invalidate(supportConcernsProvider(null));
    ref.invalidate(adminAllApplicationsProvider);
    ref.invalidate(scholarshipsProvider);
  }

  @override
  Widget build(BuildContext context) {
    final safetyReportsAsync = ref.watch(adminSafetyReportsProvider);
    final concerns = ref.watch(supportConcernsProvider(null));
    final apps = ref.watch(adminAllApplicationsProvider);
    final programs = ref.watch(scholarshipsProvider);
    final names = adminProfileNames(ref);

    final failed = safetyReportsAsync.hasError ||
        concerns.hasError ||
        apps.hasError ||
        programs.hasError;
    final loading = safetyReportsAsync.isLoading ||
        concerns.isLoading ||
        apps.isLoading ||
        programs.isLoading;

    // Safety reports (migration 0032) combined with legacy support concerns.
    final combinedRows = <Map<String, dynamic>>[];
    if (safetyReportsAsync.hasValue) {
      for (final report in safetyReportsAsync.requireValue) {
        combinedRows.add({
          'id': report.id,
          'scholarship_id': report.scholarshipId,
          'provider_id': report.providerId,
          'reporter_id': report.reporterId,
          'category': report.category,
          'relationship': report.relationship,
          'description': report.description,
          'status': report.status,
          'resolution_note': report.resolutionNote,
          'created_at': report.createdAt?.toIso8601String(),
          'scholarship_title': report.scholarshipTitle,
          'is_safety_report': true,
          'evidence': report.evidence,
        });
      }
    }
    if (concerns.hasValue) combinedRows.addAll(concerns.requireValue);

    final support = _view == _View.support;
    return WsPage(
      children: [
        WsPageHeader(
          title: 'Reports & safety',
          subtitle:
              'Private student concerns. One serious report deserves '
              'attention; report volume does not establish wrongdoing.',
          actions: [
            WsSegmented<_View>(
              segments: const [
                WsSegment(_View.safety, 'Safety reports'),
                WsSegment(_View.support, 'Payment & support'),
                WsSegment(_View.moderation, 'Moderation'),
              ],
              value: _view,
              onChanged: (v) => setState(() => _view = v),
            ),
          ],
        ),
        const SizedBox(height: WsSpace.x8),
        if (_view == _View.moderation) ...[
          const WsSectionHeader(title: 'Community & review moderation'),
          const AdminModerationQueueBody(),
        ] else ...[
          if (support) ...[
            const WsSectionHeader(title: 'Support concerns'),
            const SupportConcernsBody(),
          ] else if (failed)
            WsError(message: 'Reports could not be loaded.', onRetry: _retry)
          else if (loading)
            const WsLoadingRows()
          else
            ..._queue(
              groupSafetyReports(
                combinedRows,
                apps.requireValue,
                programs.requireValue,
              ),
              names,
            ),
          const SizedBox(height: WsSpace.x6),
          WsList(
            children: [
              WsRow(
                onTap: () => setState(() => _view = _View.moderation),
                semanticLabel: 'Open community and review moderation',
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Community & review moderation',
                            style: WsText.rowTitle(context.adapt(WsColors.n900)),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Approve student community posts and hide or restore scholarship reviews.',
                            style: WsText.small(context.adapt(WsColors.n500)),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: WsSpace.x3),
                    Icon(
                      Icons.arrow_forward_rounded,
                      size: 16,
                      color: context.adapt(WsColors.n400),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }

  List<Widget> _queue(List<SafetyReportGroup> groups, Map<String, String> names) {
    final all = <_Item>[
      for (final g in groups)
        for (final r in g.reports) _Item(g, r),
    ];
    // Urgent first, then other open reports, then closed; newest first inside.
    int rank(_Item i) => i.open ? (i.urgent ? 0 : 1) : 2;
    all.sort((a, b) {
      final byRank = rank(a).compareTo(rank(b));
      if (byRank != 0) return byRank;
      return (b.received ?? DateTime(1970)).compareTo(
        a.received ?? DateTime(1970),
      );
    });

    final providerNames = <String, String>{};
    for (final g in groups) {
      if (g.providerId != null) providerNames[g.providerId!] = g.providerName;
    }
    final effectiveProvider =
        providerNames.containsKey(_provider) ? _provider : '';
    final query = _search.trim().toLowerCase();

    bool inStatus(_Item i) => switch (_status) {
      _Status.open => i.open,
      _Status.urgent => i.urgent,
      _Status.resolved => !i.open,
      _Status.all => true,
    };
    final filtered = all.where((i) {
      final haystack = '${i.group.scholarshipTitle} ${i.group.providerName} '
              '${names[i.row['reporter_id']] ?? ''} '
              '${_categoryLabels[i.row['category']] ?? ''}'
          .toLowerCase();
      return haystack.contains(query) &&
          (effectiveProvider.isEmpty ||
              i.group.providerId == effectiveProvider) &&
          inStatus(i);
    }).toList();

    return [
      Wrap(
        spacing: WsSpace.x3,
        runSpacing: WsSpace.x3,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          WsSegmented<_Status>(
            segments: [
              WsSegment(_Status.open, 'Open', count: all.where((i) => i.open).length),
              WsSegment(_Status.urgent, 'Urgent', count: all.where((i) => i.urgent).length),
              WsSegment(_Status.resolved, 'Resolved', count: all.where((i) => !i.open).length),
              WsSegment(_Status.all, 'All', count: all.length),
            ],
            value: _status,
            onChanged: (v) => setState(() => _status = v),
          ),
          WsSearchField(
            controller: _searchCtl,
            hint: 'Search scholarship, provider or reporter',
            width: 300,
            onChanged: (v) => setState(() => _search = v),
          ),
          if (providerNames.isNotEmpty)
            _ProviderFilter(
              value: effectiveProvider,
              providers: providerNames,
              onChanged: (v) => setState(() => _provider = v),
            ),
        ],
      ),
      const SizedBox(height: WsSpace.x4),
      if (filtered.isEmpty)
        Container(
          decoration: wsPanel(context: context),
          child: WsEmpty(
            icon: Icons.shield_outlined,
            title: all.isEmpty
                ? 'No reports have been filed'
                : 'No reports match these filters.',
            message: all.isEmpty
                ? 'Reports from students will appear here.'
                : 'Try clearing your search or choosing a different status.',
          ),
        )
      else
        WsList(
          header: const _QueueHeader(),
          children: [
            for (final item in filtered)
              _ReportRow(
                item: item,
                reporter: names[item.row['reporter_id']],
                category: _categoryLabels[item.row['category']] ??
                    adminConcernLabel(item.row['category']),
                onTap: () => _detail(item, names),
              ),
          ],
        ),
      const SizedBox(height: WsSpace.x4),
      Text(
        'Provider payment correction requests stay in Payment & support and '
        'are excluded from this queue. ${wsPlural(filtered.length, 'report')} shown.',
        style: WsText.small(context.adapt(WsColors.n500)),
      ),
    ];
  }
}

class _Fact extends StatelessWidget {
  const _Fact(this.label, this.value);
  final String label, value;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: WsSpace.x1 + 2),
    child: Wrap(
      crossAxisAlignment: WrapCrossAlignment.start,
      children: [
        SizedBox(width: 128, child: Text(label, style: WsText.small(context.adapt(WsColors.n500)))),
        Text(value, style: WsText.body(context.adapt(WsColors.n900))),
      ],
    ),
  );
}

class _ProviderFilter extends StatelessWidget {
  const _ProviderFilter({
    required this.value,
    required this.providers,
    required this.onChanged,
  });
  final String value;
  final Map<String, String> providers;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) => Container(
    height: 34,
    padding: const EdgeInsets.symmetric(horizontal: 10),
    width: 220,
    decoration: BoxDecoration(
      color: context.adapt(Colors.white),
      borderRadius: BorderRadius.circular(WsRadius.control),
      border: Border.all(color: context.adapt(WsColors.n200)),
    ),
    child: DropdownButtonHideUnderline(
      child: DropdownButton<String>(
        value: value,
        isDense: true,
        isExpanded: true,
        icon: Icon(
          Icons.expand_more_rounded,
          size: 16,
          color: context.adapt(WsColors.n400),
        ),
        style: WsText.body(context.adapt(WsColors.n900)),
        items: [
          const DropdownMenuItem(value: '', child: Text('All providers')),
          for (final e in providers.entries)
            DropdownMenuItem(
              value: e.key,
              child: Text(
                e.value,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
        ],
        onChanged: (v) => onChanged(v ?? ''),
      ),
    ),
  );
}

const _wideBreak = 760.0;

class _QueueHeader extends StatelessWidget {
  const _QueueHeader();
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, c) {
      if (c.maxWidth < _wideBreak) {
        return const SizedBox(height: 0);
      }
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
        child: Row(
          children: [
            Expanded(flex: 5, child: Text('Report', style: WsText.label(context.adapt(WsColors.n500)))),
            Expanded(flex: 3, child: Text('Reporter', style: WsText.label(context.adapt(WsColors.n500)))),
            SizedBox(width: 120, child: Text('Status', style: WsText.label(context.adapt(WsColors.n500)))),
            SizedBox(width: 130, child: Text('Received', style: WsText.label(context.adapt(WsColors.n500)))),
          ],
        ),
      );
    },
  );
}

class _ReportRow extends StatelessWidget {
  const _ReportRow({
    required this.item,
    required this.reporter,
    required this.category,
    required this.onTap,
  });
  final _Item item;
  final String? reporter;
  final String category;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final g = item.group;
    final (statusLabel, tone) = adminConcernStatus(item.row['status']);
    final badge = item.urgent
        ? const WsBadge('Urgent', tone: WsTone.danger)
        : WsBadge(statusLabel, tone: tone);
    final received = adminStamp(item.received);
    final reporterText = reporter ?? 'Not recorded';

    final title = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(category, style: WsText.rowTitle(context.adapt(WsColors.n900))),
        const SizedBox(height: 2),
        Text('${g.scholarshipTitle} · ${g.providerName}', style: WsText.small(context.adapt(WsColors.n500))),
      ],
    );

    return WsRow(
      onTap: onTap,
      semanticLabel: '$category, $statusLabel',
      child: LayoutBuilder(
        builder: (context, c) {
          if (c.maxWidth >= _wideBreak - 40) {
            return Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(flex: 5, child: title),
                Expanded(
                  flex: 3,
                  child: Text(reporterText, style: WsText.body(context.adapt(WsColors.n700))),
                ),
                SizedBox(
                  width: 120,
                  child: Align(alignment: Alignment.centerLeft, child: badge),
                ),
                SizedBox(
                  width: 130,
                  child: Text(received, style: WsText.tabular(WsText.small(context.adapt(WsColors.n500)))),
                ),
              ],
            );
          }
          final enlargedText = MediaQuery.textScalerOf(context).scale(14) > 18;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (enlargedText) ...[
                // At enlarged text the status pill can be wider than the row,
                // so it sits under the title instead of beside it.
                title,
                const SizedBox(height: WsSpace.x2),
                Align(alignment: Alignment.centerLeft, child: badge),
              ] else
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: title),
                    const SizedBox(width: WsSpace.x3),
                    badge,
                  ],
                ),
              const SizedBox(height: WsSpace.x2),
              Text(
                'Reporter: $reporterText · $received',
                style: WsText.small(context.adapt(WsColors.n500)),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _ReviewDialog extends ConsumerStatefulWidget {
  const _ReviewDialog({required this.reportId});
  final String reportId;
  @override
  ConsumerState<_ReviewDialog> createState() => _ReviewDialogState();
}

class _ReviewDialogState extends ConsumerState<_ReviewDialog> {
  final _note = TextEditingController();
  String _status = 'under_review';
  String? _error;
  bool _saving = false;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _confirm() async {
    final note = _note.text.trim();
    if (note.length < 10 || note.length > 1000) {
      setState(
        () => _error =
            'A review explanation between 10 and 1000 characters is required.',
      );
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await ref
          .read(adminSafetyReportsProvider.notifier)
          .review(reportId: widget.reportId, status: _status, note: note);
      if (!mounted) return;
      Navigator.pop(context, _status);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error =
            'The review could not be recorded. Check your connection and try again.';
      });
    }
  }

  @override
  Widget build(BuildContext context) => WsDialog(
    title: 'Update report status',
    footer: [
      WsButton(
        label: 'Cancel',
        onPressed: _saving ? null : () => Navigator.pop(context),
      ),
      WsButton(
        label: 'Confirm decision',
        variant: WsButtonVariant.primary,
        busy: _saving,
        onPressed: _saving ? null : _confirm,
      ),
    ],
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Review outcome', style: WsText.label(context.adapt(WsColors.n500))),
        const SizedBox(height: WsSpace.x2),
        DropdownButtonFormField<String>(
          initialValue: _status,
          style: WsText.body(context.adapt(WsColors.n900)),
          decoration: wsInputDecoration(context: context),
          items: const [
            DropdownMenuItem(value: 'under_review', child: Text('Under review')),
            DropdownMenuItem(value: 'resolved', child: Text('Resolved')),
            DropdownMenuItem(value: 'dismissed', child: Text('Dismissed')),
          ],
          onChanged: _saving
              ? null
              : (val) {
                  if (val != null) setState(() => _status = val);
                },
        ),
        const SizedBox(height: WsSpace.x4),
        Text(
          'Explanation note (required, 10–1000 characters)',
          style: WsText.label(context.adapt(WsColors.n500)),
        ),
        const SizedBox(height: WsSpace.x2),
        TextField(
          controller: _note,
          minLines: 3,
          maxLines: 5,
          enabled: !_saving,
          style: WsText.body(context.adapt(WsColors.n900)),
          decoration: wsInputDecoration(
            context: context,
            hint:
                'Explain the inquiry findings, registrar verification, or resolution for this report.',
          ),
        ),
        if (_error != null) ...[
          const SizedBox(height: WsSpace.x2),
          Text(_error!, style: WsText.small(context.adapt(WsColors.red700))),
        ],
      ],
    ),
  );
}
