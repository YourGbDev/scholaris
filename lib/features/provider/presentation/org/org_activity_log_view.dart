// lib/features/provider/presentation/org/org_activity_log_view.dart
//
// Organization "Activity log": immutable audit trail of evaluations,
// endorsements, approvals and reviewer assignments, grouped by day.

import 'package:scholaris/shared/theme/scholaris_colors.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../models/organization_activity_log.dart';
import '../../providers/organization_activity_provider.dart';
import '../workspace/ws_components.dart';
import '../workspace/ws_format.dart';
import '../workspace/ws_overview.dart' show wsActivityVerb;
import '../workspace/ws_tokens.dart';

class OrgActivityLogView extends ConsumerStatefulWidget {
  const OrgActivityLogView({super.key});

  @override
  ConsumerState<OrgActivityLogView> createState() => _OrgActivityLogViewState();
}

class _OrgActivityLogViewState extends ConsumerState<OrgActivityLogView> {
  final _search = TextEditingController();
  String _searchQuery = '';
  final Set<String> _expanded = {};

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  static String _clock(DateTime d) {
    final l = d.toLocal();
    final h = l.hour % 12 == 0 ? 12 : l.hour % 12;
    final m = l.minute.toString().padLeft(2, '0');
    return '$h:$m ${l.hour < 12 ? 'AM' : 'PM'}';
  }

  static String _dayLabel(DateTime d) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final l = d.toLocal();
    final day = DateTime(l.year, l.month, l.day);
    final diff = today.difference(day).inDays;
    if (diff <= 0) return 'Today';
    if (diff == 1) return 'Yesterday';
    return wsLongDate(l);
  }

  @override
  Widget build(BuildContext context) {
    final logsAsync = ref.watch(organizationActivityLogsProvider);
    final actionFilter = ref.watch(organizationActivityActionFilterProvider);

    return RefreshIndicator(
      onRefresh: () async {
        ref.invalidate(organizationActivityLogsProvider);
        await ref.read(organizationActivityLogsProvider.future);
      },
      color: context.adapt(WsColors.brand600),
      child: WsPage(
        children: [
          const WsPageHeader(
            title: 'Activity log',
            subtitle:
                'Review recorded decisions, endorsements, and reviewer assignments.',
          ),
          const SizedBox(height: WsSpace.x8),
          Wrap(
            spacing: 12,
            runSpacing: 12,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              WsSearchField(
                controller: _search,
                hint: 'Search by name, action, or target',
                onChanged: (v) => setState(() => _searchQuery = v),
              ),
              WsSegmented<String?>(
                segments: const [
                  WsSegment<String?>(null, 'All actions'),
                  WsSegment<String?>('approve', 'Approvals'),
                  WsSegment<String?>('endorse', 'Endorsements'),
                  WsSegment<String?>('reject', 'Rejections'),
                  WsSegment<String?>('assign', 'Assignments'),
                ],
                value: actionFilter,
                onChanged: (v) =>
                    ref
                            .read(organizationActivityActionFilterProvider.notifier)
                            .state =
                        v,
              ),
            ],
          ),
          const SizedBox(height: WsSpace.x6),
          ...logsAsync.when(
            loading: () => const [WsLoadingRows(count: 5)],
            error: (err, _) => [
              WsError(
                message: 'Could not load activity logs',
                onRetry: () => ref.invalidate(organizationActivityLogsProvider),
              ),
            ],
            data: (logs) => _content(logs, actionFilter),
          ),
        ],
      ),
    );
  }

  List<Widget> _content(
    List<OrganizationActivityLog> logs,
    String? actionFilter,
  ) {
    var filtered = logs;
    if (actionFilter != null) {
      final target = actionFilter.toLowerCase();
      filtered = filtered
          .where((l) => l.action.toLowerCase().contains(target))
          .toList();
    }
    final q = _searchQuery.trim().toLowerCase();
    if (q.isNotEmpty) {
      filtered = filtered.where((l) {
        return l.actorName.toLowerCase().contains(q) ||
            l.action.toLowerCase().contains(q) ||
            l.targetType.toLowerCase().contains(q) ||
            l.details.toString().toLowerCase().contains(q);
      }).toList();
    }

    if (filtered.isEmpty) {
      return [
        Container(
          decoration: wsPanel(context: context),
          child: const WsEmpty(
            icon: Icons.receipt_long_outlined,
            title: 'No activity recorded',
            message:
                'Decisions, endorsements and reviewer assignments will appear here as they happen.',
          ),
        ),
      ];
    }

    // Group by calendar day, newest first (list order is preserved).
    final groups = <String, List<OrganizationActivityLog>>{};
    for (final l in filtered) {
      groups.putIfAbsent(_dayLabel(l.createdAt), () => []).add(l);
    }

    return [
      for (final e in groups.entries) ...[
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Text(e.key, style: WsText.label(context.adapt(WsColors.n500))),
        ),
        WsList(
          children: [
            for (final log in e.value)
              _LogRow(
                key: ValueKey(log.id),
                log: log,
                time: _clock(log.createdAt),
                expanded: _expanded.contains(log.id),
                onToggle: () => setState(() {
                  if (!_expanded.remove(log.id)) _expanded.add(log.id);
                }),
              ),
          ],
        ),
        const SizedBox(height: WsSpace.x6),
      ],
    ];
  }
}

class _LogRow extends StatelessWidget {
  const _LogRow({
    super.key,
    required this.log,
    required this.time,
    required this.expanded,
    required this.onToggle,
  });

  final OrganizationActivityLog log;
  final String time;
  final bool expanded;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final id = log.targetId;
    final targetLine =
        'Target: ${log.targetType}${id != null ? ' · #${id.substring(0, id.length > 8 ? 8 : id.length)}' : ''}';
    final hasDetails = log.details.isNotEmpty;

    return WsRow(
      onTap: hasDetails ? onToggle : null,
      semanticLabel: hasDetails
          ? '${expanded ? 'Hide' : 'Show'} details for ${log.actorName}'
          : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              WsAvatar(name: log.actorName, size: 28),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text.rich(
                      TextSpan(
                        children: [
                          TextSpan(
                            text: log.actorName,
                            style: WsText.rowTitle(context.adapt(WsColors.n900)),
                          ),
                          TextSpan(
                            text: ' ${wsActivityVerb(log)}',
                            style: WsText.body(context.adapt(WsColors.n600)),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(targetLine, style: WsText.small(context.adapt(WsColors.n400))),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              // Non-flex with a cap: a Flexible here split the row's free
              // space with the summary and left the time floating mid-row.
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 140),
                child: Text(
                  time,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.end,
                  style: WsText.tabular(WsText.small(context.adapt(WsColors.n400))),
                ),
              ),
              if (hasDetails) ...[
                const SizedBox(width: 4),
                Icon(
                  expanded
                      ? Icons.keyboard_arrow_up_rounded
                      : Icons.keyboard_arrow_down_rounded,
                  size: 16,
                  color: context.adapt(WsColors.n400),
                ),
              ],
            ],
          ),
          if (hasDetails && expanded)
            Padding(
              padding: const EdgeInsets.only(left: 40, top: 10),
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: context.adapt(WsColors.n50),
                  borderRadius: BorderRadius.circular(WsRadius.control),
                  border: Border.all(color: context.adapt(WsColors.n100)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (final e in log.details.entries)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 2),
                        child: Text.rich(
                          TextSpan(
                            children: [
                              TextSpan(
                                text: '${e.key}: ',
                                style: WsText.small(context.adapt(WsColors.n500)),
                              ),
                              TextSpan(
                                text: '${e.value}',
                                style: WsText.small(context.adapt(WsColors.n800)),
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}
