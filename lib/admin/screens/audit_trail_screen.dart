// lib/admin/screens/audit_trail_screen.dart
//
// Super-admin Audit log: searchable, filterable ledger grouped by day with
// expandable details. Strictly real data from public.audit_logs.

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:scholaris/features/provider/presentation/workspace/ws_components.dart';
import 'package:scholaris/features/provider/presentation/workspace/ws_format.dart';
import 'package:scholaris/features/provider/presentation/workspace/ws_reports_widgets.dart';
import 'package:scholaris/features/provider/presentation/workspace/ws_tokens.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:scholaris/shared/theme/scholaris_colors.dart';

/// Readable label for a stored audit action key. Known actions get a past-
/// tense phrase; anything else becomes sentence case ("user_created" →
/// "User created"). Blank values never throw.
String formatAuditActionLabel(String action) {
  const known = {
    'provider_verify': 'Provider verified',
    'scholarship_create': 'Program created',
    'scholarship_flagged': 'Program flagged',
    'status_transition_approved': 'Application approved',
    'role_and_status_updated': 'Role and status updated',
  };
  final label = known[action] ?? action.replaceAll('_', ' ').trim();
  if (label.isEmpty) return action;
  return label[0].toUpperCase() + label.substring(1);
}

// =============================================================================
// 1. Domain Model: AuditLogEntry
// =============================================================================

class AuditLogEntry {
  const AuditLogEntry({
    required this.id,
    required this.actorId,
    required this.actorEmail,
    required this.actorRole,
    required this.action,
    required this.targetType,
    required this.targetId,
    required this.details,
    required this.ipAddress,
    required this.createdAt,
  });

  final String id;
  final String? actorId;
  final String? actorEmail;
  final String actorRole;
  final String action;
  final String targetType;
  final String? targetId;
  final Map<String, dynamic>? details;
  final String? ipAddress;
  final DateTime createdAt;

  factory AuditLogEntry.fromMap(Map<String, dynamic> row) {
    Map<String, dynamic>? detailsMap;
    final rawDetails = row['details'];
    if (rawDetails != null) {
      if (rawDetails is Map<String, dynamic>) {
        detailsMap = rawDetails;
      } else if (rawDetails is String && rawDetails.isNotEmpty) {
        try {
          detailsMap = jsonDecode(rawDetails) as Map<String, dynamic>?;
        } catch (_) {}
      }
    }

    final createdAtStr = row['created_at'] as String?;
    final createdAt = createdAtStr != null && createdAtStr.isNotEmpty
        ? DateTime.parse(createdAtStr)
        : DateTime.now();

    return AuditLogEntry(
      id: row['id'] as String,
      actorId: row['actor_id'] as String?,
      actorEmail: row['actor_email'] as String?,
      actorRole: row['actor_role'] as String? ?? 'system',
      action: row['action'] as String? ?? 'unknown',
      targetType: row['target_type'] as String? ?? 'unknown',
      targetId: row['target_id'] as String?,
      details: detailsMap,
      ipAddress: row['ip_address'] as String?,
      createdAt: createdAt,
    );
  }
}

// =============================================================================
// 2. Data Providers
// =============================================================================

final auditTrailLogsProvider = FutureProvider<List<AuditLogEntry>>((ref) async {
  final supabase = Supabase.instance.client;
  final response = await supabase
      .from('audit_logs')
      .select('*')
      .order('created_at', ascending: false);

  final list = List<Map<String, dynamic>>.from(response);
  return list.map(AuditLogEntry.fromMap).toList();
});

final auditRoleFilterProvider = StateProvider<String>((ref) => 'all');
final auditActionFilterProvider = StateProvider<String>((ref) => 'all');
final auditSearchQueryProvider = StateProvider<String>((ref) => '');
final auditDateFromProvider = StateProvider<DateTime?>((ref) => null);
final auditDateToProvider = StateProvider<DateTime?>((ref) => null);

// =============================================================================
// 3. UI: AuditTrailScreen
// =============================================================================

const _pageSize = 50;

class AuditTrailScreen extends ConsumerStatefulWidget {
  const AuditTrailScreen({super.key});

  @override
  ConsumerState<AuditTrailScreen> createState() => _AuditTrailScreenState();
}

class _AuditTrailScreenState extends ConsumerState<AuditTrailScreen> {
  final TextEditingController _searchController = TextEditingController();
  final Set<String> _expanded = {};
  int _visible = _pageSize;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  // --- Formatting helpers ---------------------------------------------------

  String _formatDateTime(DateTime dt) {
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    final local = dt.toLocal();
    return '${months[local.month - 1]} ${local.day}, ${local.year} · ${_clock(dt)}';
  }

  String _clock(DateTime dt) {
    final local = dt.toLocal();
    final hour = local.hour == 0
        ? 12
        : (local.hour > 12 ? local.hour - 12 : local.hour);
    final ampm = local.hour >= 12 ? 'PM' : 'AM';
    final minute = local.minute.toString().padLeft(2, '0');
    return '$hour:$minute $ampm';
  }

  String _dayLabel(DateTime day, DateTime now) {
    final today = DateTime(now.year, now.month, now.day);
    final diff = today.difference(day).inDays;
    if (diff == 0) return 'Today';
    if (diff == 1) return 'Yesterday';
    final base = wsLongDate(day);
    return day.year == now.year ? base : '$base, ${day.year}';
  }

  String _truncateId(String? id) {
    if (id == null || id.isEmpty) return '—';
    if (id.length <= 8) return id;
    return '${id.substring(0, 8)}...';
  }

  /// Readable label for a stored action/role key. Known actions get a past-
  /// tense phrase; anything else becomes sentence case ("user_created" →
  /// "User created"). Exports keep the raw key.
  String _formatActionName(String action) => formatAuditActionLabel(action);

  void _resetPaging() => _visible = _pageSize;

  void _clearFilters() {
    ref.read(auditRoleFilterProvider.notifier).state = 'all';
    ref.read(auditActionFilterProvider.notifier).state = 'all';
    ref.read(auditSearchQueryProvider.notifier).state = '';
    ref.read(auditDateFromProvider.notifier).state = null;
    ref.read(auditDateToProvider.notifier).state = null;
    _searchController.clear();
    setState(_resetPaging);
  }

  List<AuditLogEntry> _applyFilters(
    List<AuditLogEntry> all, {
    required String role,
    required String action,
    required String query,
    required DateTime? from,
    required DateTime? to,
  }) {
    return all.where((log) {
      if (role != 'all' && log.actorRole != role) return false;
      if (action != 'all' && log.action != action) return false;
      if (query.isNotEmpty) {
        final q = query.toLowerCase();
        final hit =
            log.action.toLowerCase().contains(q) ||
            // Match what the row shows too ("approved" finds "Application approved").
            _formatActionName(log.action).toLowerCase().contains(q) ||
            log.targetType.toLowerCase().contains(q) ||
            (log.targetId ?? '').toLowerCase().contains(q) ||
            (log.actorEmail ?? '').toLowerCase().contains(q) ||
            (log.ipAddress ?? '').toLowerCase().contains(q);
        if (!hit) return false;
      }
      if (from != null &&
          log.createdAt.isBefore(DateTime(from.year, from.month, from.day))) {
        return false;
      }
      if (to != null &&
          log.createdAt.isAfter(
            DateTime(to.year, to.month, to.day, 23, 59, 59),
          )) {
        return false;
      }
      return true;
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final logsAsync = ref.watch(auditTrailLogsProvider);
    final roleFilter = ref.watch(auditRoleFilterProvider);
    final actionFilter = ref.watch(auditActionFilterProvider);
    final searchQuery = ref.watch(auditSearchQueryProvider);
    final dateFrom = ref.watch(auditDateFromProvider);
    final dateTo = ref.watch(auditDateToProvider);

    return logsAsync.when(
      loading: () => const WsPage(
        maxWidth: 1100,
        children: [
          WsPageHeader(title: 'Audit log'),
          SizedBox(height: 32),
          WsLoadingRows(count: 6),
        ],
      ),
      error: (_, _) => WsPage(
        maxWidth: 1100,
        children: [
          const WsPageHeader(title: 'Audit log'),
          const SizedBox(height: 32),
          WsError(
            message: 'Failed to load audit logs. Check your connection and try again.',
            onRetry: () => ref.invalidate(auditTrailLogsProvider),
          ),
        ],
      ),
      data: (allLogs) {
        final roles = <String>{for (final l in allLogs) l.actorRole}.toList()
          ..sort();
        final actions = <String>{for (final l in allLogs) l.action}.toList()
          ..sort();
        final filtered = _applyFilters(
          allLogs,
          role: roleFilter,
          action: actionFilter,
          query: searchQuery,
          from: dateFrom,
          to: dateTo,
        );
        final hasFilters =
            roleFilter != 'all' ||
            actionFilter != 'all' ||
            searchQuery.isNotEmpty ||
            dateFrom != null ||
            dateTo != null;
        final shown = filtered.take(_visible).toList();

        return WsPage(
          maxWidth: 1100,
          children: [
            WsPageHeader(
              title: 'Audit log',
              subtitle: '${wsPlural(allLogs.length, 'audit event')} recorded',
              actions: [
                WsButton(
                  label: 'Refresh',
                  icon: Icons.refresh_rounded,
                  busy: logsAsync.isRefreshing,
                  onPressed: () => ref.invalidate(auditTrailLogsProvider),
                ),
                WsButton(
                  label: 'Copy report (${wsCount(filtered.length)})',
                  icon: Icons.copy_rounded,
                  tooltip: 'Copy the filtered entries to the clipboard as text',
                  onPressed: filtered.isEmpty
                      ? null
                      : () => _copyReport(context, filtered),
                ),
              ],
            ),
            const SizedBox(height: 24),
            _filterRow(
              context,
              roles: roles,
              actions: actions,
              role: roleFilter,
              action: actionFilter,
              from: dateFrom,
              to: dateTo,
              hasFilters: hasFilters,
            ),
            const SizedBox(height: 24),
            if (filtered.isEmpty)
              Container(
                decoration: wsPanel(context: context),
                child: WsEmpty(
                  icon: Icons.search_off_rounded,
                  title: 'No audit events found',
                  message: hasFilters
                      ? 'Try adjusting or clearing your filters to see more events.'
                      : 'Audited actions will appear here as they happen.',
                ),
              )
            else ...[
              ..._groups(shown),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      shown.length == filtered.length
                          ? wsPlural(filtered.length, 'event')
                          : 'Showing ${shown.length} of ${filtered.length} events',
                      style: WsText.tabular(WsText.small(context.adapt(WsColors.n500))),
                    ),
                  ),
                  if (shown.length < filtered.length)
                    WsButton(
                      label: 'Show more',
                      small: true,
                      onPressed: () => setState(() => _visible += _pageSize),
                    ),
                ],
              ),
            ],
          ],
        );
      },
    );
  }

  List<Widget> _groups(List<AuditLogEntry> entries) {
    final now = DateTime.now();
    final out = <Widget>[];
    DateTime? current;
    var bucket = <AuditLogEntry>[];

    void flush() {
      if (current == null) return;
      if (out.isNotEmpty) out.add(const SizedBox(height: 32));
      out.add(
        WsSectionHeader(
          title: _dayLabel(current, now),
          meta: wsPlural(bucket.length, 'event'),
        ),
      );
      out.add(WsList(children: [for (final e in bucket) _entryRow(e)]));
    }

    for (final e in entries) {
      final l = e.createdAt.toLocal();
      final day = DateTime(l.year, l.month, l.day);
      if (current == null || day != current) {
        flush();
        current = day;
        bucket = [];
      }
      bucket.add(e);
    }
    flush();
    return out;
  }

  // --- Filter row -----------------------------------------------------------

  Widget _filterRow(
    BuildContext context, {
    required List<String> roles,
    required List<String> actions,
    required String role,
    required String action,
    required DateTime? from,
    required DateTime? to,
    required bool hasFilters,
  }) {
    List<(String, String)> opts(List<String> items) => [
      ('all', 'All'),
      for (final i in items) (i, _formatActionName(i)),
    ];
    return LayoutBuilder(
      builder: (context, box) {
        final scaler = MediaQuery.textScalerOf(context);
        double fit(double w) =>
            scaler.scale(w).clamp(0.0, box.maxWidth).toDouble();
        return Wrap(
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            WsSearchField(
              controller: _searchController,
              hint: 'Search action, target, actor or IP',
              width: box.maxWidth < 300 ? box.maxWidth : 300,
              onChanged: (v) {
                ref.read(auditSearchQueryProvider.notifier).state = v.trim();
                setState(_resetPaging);
              },
            ),
            WsSelect<String>(
              label: 'Role',
              width: fit(180),
              value: roles.contains(role) ? role : 'all',
              options: opts(roles),
              onChanged: (v) {
                ref.read(auditRoleFilterProvider.notifier).state = v;
                setState(_resetPaging);
              },
            ),
            WsSelect<String>(
              label: 'Action',
              width: fit(260),
              value: actions.contains(action) ? action : 'all',
              options: opts(actions),
              onChanged: (v) {
                ref.read(auditActionFilterProvider.notifier).state = v;
                setState(_resetPaging);
              },
            ),
            WsButton(
              icon: Icons.date_range_outlined,
              label: from != null && to != null
                  ? '${wsShortDate(from)} – ${wsShortDate(to)}'
                  : 'Date range',
              onPressed: () => _pickRange(context, from, to),
            ),
            if (hasFilters)
              WsButton(
                label: 'Clear filters',
                variant: WsButtonVariant.ghost,
                onPressed: _clearFilters,
              ),
            // Refresh lives in the page header: a bare icon here, beside
            // "Date range", read like "reset filters".
          ],
        );
      },
    );
  }

  Future<void> _pickRange(
    BuildContext context,
    DateTime? from,
    DateTime? to,
  ) async {
    // Snapshot the palette: this body uses colors after awaits.
    final palette = context.colors;
    Color adaptNow(Color c) =>
        palette.isDark ? scholarisDarkVariant(c) : c;
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2025),
      lastDate: DateTime(2030),
      initialDateRange: from != null && to != null
          ? DateTimeRange(start: from, end: to)
          : null,
      builder: (context, child) => Theme(
        data: Theme.of(context).copyWith(
          colorScheme: ColorScheme.light(
            primary: adaptNow(WsColors.brand600),
            onPrimary: adaptNow(Colors.white),
          ),
        ),
        child: child!,
      ),
    );
    if (picked != null) {
      ref.read(auditDateFromProvider.notifier).state = picked.start;
      ref.read(auditDateToProvider.notifier).state = picked.end;
      setState(_resetPaging);
    }
  }

  // --- Export ---------------------------------------------------------------

  Future<void> _copyReport(
    BuildContext context,
    List<AuditLogEntry> logs,
  ) async {
    final now = DateTime.now();
    final dateStr =
        '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
    final timeStr =
        '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}';
    const rule =
        '================================================================================';
    final buffer = StringBuffer()
      ..writeln(rule)
      ..writeln('SCHOLARIS - SYSTEM AUDIT TRAIL REPORT')
      ..writeln('Export Timestamp: $dateStr $timeStr UTC')
      ..writeln('Filtered Entries Count: ${logs.length}')
      ..writeln(rule)
      ..writeln(
        'DATE | ACTION | ACTOR | ROLE | TARGET TYPE | TARGET ID | IP ADDRESS',
      )
      ..writeln(
        '--------------------------------------------------------------------------------',
      );
    for (final e in logs) {
      buffer.writeln(
        '${_formatDateTime(e.createdAt)} | ${e.action} | ${e.actorEmail ?? "system"} | ${e.actorRole} | ${e.targetType} | ${e.targetId ?? "—"} | ${e.ipAddress ?? "—"}',
      );
    }
    try {
      await Clipboard.setData(ClipboardData(text: buffer.toString()));
      if (context.mounted) {
        showWsToast(
          context,
          'Copied ${wsPlural(logs.length, 'audit entry', 'audit entries')} to the clipboard.',
        );
      }
    } catch (_) {
      if (context.mounted) {
        showWsToast(context, 'Could not copy the report.', error: true);
      }
    }
  }

  // --- Entry rows -----------------------------------------------------------

  Widget _entryRow(AuditLogEntry e) {
    final open = _expanded.contains(e.id);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        WsRow(
          selected: open,
          semanticLabel: '${open ? 'Hide' : 'Show'} details for ${e.action}',
          onTap: () => setState(() {
            if (!_expanded.remove(e.id)) _expanded.add(e.id);
          }),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          child: LayoutBuilder(
            builder: (context, c) {
              final wide = c.maxWidth >= 560;
              final subtitle =
                  '${e.actorEmail ?? 'System'} · ${e.targetType} · ${_truncateId(e.targetId)}';
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: MediaQuery.textScalerOf(context).scale(72),
                    child: Text(
                      _clock(e.createdAt),
                      style: WsText.tabular(WsText.small(context.adapt(WsColors.n400))),
                    ),
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _formatActionName(e.action),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: WsText.rowTitle(context.adapt(WsColors.n900)),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          wide
                              ? subtitle
                              : '$subtitle · ${_formatActionName(e.actorRole)}',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: WsText.small(context.adapt(WsColors.n500)),
                        ),
                      ],
                    ),
                  ),
                  if (wide) ...[
                    const SizedBox(width: 12),
                    WsBadge(_formatActionName(e.actorRole), dot: false),
                  ],
                  const SizedBox(width: 8),
                  Icon(
                    open
                        ? Icons.expand_less_rounded
                        : Icons.expand_more_rounded,
                    size: 18,
                    color: context.adapt(WsColors.n400),
                  ),
                ],
              );
            },
          ),
        ),
        if (open) _details(e),
      ],
    );
  }

  Widget _details(AuditLogEntry e) {
    final details = e.details;
    Widget field(String label, String value) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(width: 120, child: Text(label, style: WsText.small(context.adapt(WsColors.n500)))),
          Expanded(
            child: SelectableText(
              value,
              style: WsText.tabular(WsText.body(context.adapt(WsColors.n900))),
            ),
          ),
        ],
      ),
    );
    return Container(
      color: context.adapt(WsColors.n50),
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          field('Event ID', e.id),
          field('Timestamp', _formatDateTime(e.createdAt)),
          field('Actor email', e.actorEmail ?? 'System'),
          field('Actor role', e.actorRole),
          field('Actor ID', e.actorId ?? '—'),
          field('Target type', e.targetType),
          field('Target ID', e.targetId ?? '—'),
          field('IP address', e.ipAddress ?? '—'),
          const SizedBox(height: 12),
          Text('Event details', style: WsText.label(context.adapt(WsColors.n700))),
          const SizedBox(height: 6),
          if (details != null && details.isNotEmpty)
            for (final kv in details.entries)
              field(kv.key, kv.value?.toString() ?? 'null')
          else
            Text('No details recorded.', style: WsText.small(context.adapt(WsColors.n500))),
        ],
      ),
    );
  }
}
