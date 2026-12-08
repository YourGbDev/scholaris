import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:scholaris/shared/theme/app_theme.dart';
import 'package:scholaris/shared/theme/app_typography.dart';

import '../../provider/repositories/support_concern_repository.dart';

class StudentSupportConcerns extends ConsumerStatefulWidget {
  const StudentSupportConcerns({super.key, required this.applicationId});
  final String applicationId;
  @override
  ConsumerState<StudentSupportConcerns> createState() =>
      _StudentSupportConcernsState();
}

class _StudentSupportConcernsState
    extends ConsumerState<StudentSupportConcerns> {
  Future<void> _report() async {
    await showDialog<void>(
      context: context,
      builder: (_) => _ReportConcernDialog(applicationId: widget.applicationId),
    );
  }

  @override
  Widget build(BuildContext context) {
    final concerns = ref.watch(supportConcernsProvider(widget.applicationId));
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: context.colors.cardDecoration,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Need help with this scholarship?',
            style: AppTypography.style(
              AppTextRole.sectionTitle,
              fontSize: 15,
              color: context.colors.onSurface,
              height: 1.25,
              letterSpacing: 0,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Report an unsafe request, a release fee, or a payment problem. Your report details are shared with platform admins, not the provider. Reports are reviewed; this is not a live emergency service.',
            style: AppTypography.style(
              AppTextRole.body,
              fontSize: 13,
              color: context.adapt(kOnSurfaceVariant),
              height: 1.4,
              letterSpacing: 0,
            ),
          ),
          const SizedBox(height: 12),
          TextButton.icon(
            onPressed: _report,
            style: TextButton.styleFrom(
              minimumSize: const Size(44, 44),
              foregroundColor: context.colors.brand,
            ),
            icon: const Icon(Icons.flag_outlined),
            label: Text(
              'Report a problem',
              style: AppTypography.style(
                AppTextRole.button,
                fontSize: 13,
                height: 1.25,
                letterSpacing: 0,
              ),
            ),
          ),
          concerns.when(
            loading: () => Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(
                'Loading your reports…',
                style: AppTypography.style(
                  AppTextRole.caption,
                  fontSize: 12,
                  color: context.adapt(kOnSurfaceVariant),
                  height: 1.4,
                  letterSpacing: 0,
                ),
              ),
            ),
            error: (_, _) => Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Wrap(
                spacing: 12,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    'Reports are unavailable right now.',
                    style: AppTypography.style(
                      AppTextRole.caption,
                      fontSize: 12,
                      color: context.adapt(kOnSurfaceVariant),
                      height: 1.4,
                      letterSpacing: 0,
                    ),
                  ),
                  TextButton(
                    onPressed: () => ref.invalidate(
                      supportConcernsProvider(widget.applicationId),
                    ),
                    style: TextButton.styleFrom(
                      minimumSize: const Size(44, 44),
                      foregroundColor: context.colors.brand,
                    ),
                    child: Text(
                      'Try again',
                      style: AppTypography.style(
                        AppTextRole.button,
                        fontSize: 13,
                        height: 1.25,
                        letterSpacing: 0,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            data: (rows) => Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final row in rows)
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Wrap(
                          spacing: 8,
                          runSpacing: 6,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              supportConcernCategories[row['category']] ??
                                  'Other concern',
                              style: AppTypography.style(
                                AppTextRole.bodyEmphasis,
                                fontSize: 13,
                                color: context.colors.onSurface,
                                height: 1.4,
                                letterSpacing: 0,
                              ),
                            ),
                            _ConcernStatusPill(status: '${row['status']}'),
                          ],
                        ),
                        if (row['resolution_note'] != null) ...[
                          const SizedBox(height: 4),
                          Text(
                            'Admin update: ${row['resolution_note']}',
                            style: AppTypography.style(
                              AppTextRole.body,
                              fontSize: 13,
                              color: context.adapt(kOnSurfaceVariant),
                              height: 1.4,
                              letterSpacing: 0,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ConcernStatusPill extends StatelessWidget {
  const _ConcernStatusPill({required this.status});
  final String status;

  @override
  Widget build(BuildContext context) {
    final (String label, Color fg, Color bg) = switch (status) {
      'under_review' || 'in_review' => (
        'In review',
        context.adapt(Color(0xFF6B4A00)),
        context.adapt(Color(0xFFFFF1CC)),
      ),
      'resolved' => (
        'Resolved',
        context.adapt(Color(0xFF145131)),
        context.adapt(Color(0xFFDCF3E5)),
      ),
      'open' => ('Open', context.adapt(kOnSurfaceVariant), context.colors.surfaceSubtle),
      'dismissed' => ('Dismissed', context.adapt(kOnSurfaceVariant), context.colors.surfaceSubtle),
      _ => ('Update pending', context.adapt(kOnSurfaceVariant), context.colors.surfaceSubtle),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: context.colors.divider),
      ),
      child: Text(
        label,
        style: AppTypography.style(
          AppTextRole.badge,
          fontSize: 12,
          color: fg,
          height: 1.25,
          letterSpacing: 0,
        ),
      ),
    );
  }
}

class _ReportConcernDialog extends ConsumerStatefulWidget {
  const _ReportConcernDialog({required this.applicationId});
  final String applicationId;
  @override
  ConsumerState<_ReportConcernDialog> createState() =>
      _ReportConcernDialogState();
}

class _ReportConcernDialogState extends ConsumerState<_ReportConcernDialog> {
  final _form = GlobalKey<FormState>();
  final _description = TextEditingController();
  String _category = 'payment_not_received';
  bool _busy = false;
  String? _error;
  @override
  void dispose() {
    _description.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref
          .read(supportConcernRepositoryProvider)
          .report(widget.applicationId, _category, _description.text.trim());
      ref.invalidate(supportConcernsProvider(widget.applicationId));
      if (mounted) Navigator.pop(context);
    } catch (_) {
      if (mounted) {
        setState(
          () => _error = 'Could not submit. Check your existing reports before retrying; one open report per category is allowed.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_busy,
    child: AlertDialog(
      title: const Text('Report a problem'),
      content: SizedBox(
        width: 440,
        child: SingleChildScrollView(
          child: Form(
            key: _form,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'Share only what admins need to understand the concern. Do not include account passwords, PINs or OTPs. The provider cannot read this report.',
                ),
                const SizedBox(height: 16),
                DropdownButtonFormField<String>(
                  initialValue: _category,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Concern'),
                  items: supportConcernCategories.entries
                      .map(
                        (e) => DropdownMenuItem(
                          value: e.key,
                          child: Text(e.value),
                        ),
                      )
                      .toList(),
                  onChanged: _busy
                      ? null
                      : (v) => setState(() => _category = v!),
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _description,
                  enabled: !_busy,
                  minLines: 3,
                  maxLines: 6,
                  maxLength: 2000,
                  decoration: const InputDecoration(
                    labelText: 'What happened?',
                    alignLabelWithHint: true,
                  ),
                  validator: (v) => (v?.trim().length ?? 0) < 10
                      ? 'Please include at least 10 characters'
                      : null,
                ),
                if (_error != null)
                  Text(
                    _error!,
                    style: AppTypography.style(
                      AppTextRole.caption,
                      color: context.colors.error,
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _busy ? null : _save,
          child: Text(_busy ? 'Submitting…' : 'Submit private report'),
        ),
      ],
    ),
  );
}
