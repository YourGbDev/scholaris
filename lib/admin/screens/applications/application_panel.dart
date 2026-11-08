// Right-side detail panel for one application (read-only, plus the award and
// disbursement action for approved applications).

import 'package:scholaris/shared/theme/scholaris_colors.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:scholaris/features/admin/presentation/widgets/admin_table_kit.dart';
import 'package:scholaris/features/applications/providers/applications_provider.dart';
import 'package:scholaris/features/provider/presentation/workspace/ws_components.dart';
import 'package:scholaris/features/provider/presentation/workspace/ws_format.dart';
import 'package:scholaris/features/provider/presentation/workspace/ws_tokens.dart';

import 'application_record.dart';
import 'application_status.dart';
import 'award_dialog.dart';

String? applicationCourseYear(String? course, int? yearLevel) {
  final hasCourse = course != null && course.trim().isNotEmpty;
  final hasYear = yearLevel != null && yearLevel > 0;
  if (hasCourse && hasYear) return '$course · Year $yearLevel';
  if (hasCourse) return course;
  if (hasYear) return 'Year $yearLevel';
  return null;
}

/// Opens the panel; resolves when it is dismissed.
Future<void> showApplicationPanel(
  BuildContext context,
  ApplicationRecord item, {
  required String providerName,
}) {
  return showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Close application details',
    barrierColor: const Color(0x40171717),
    transitionDuration: Duration.zero,
    pageBuilder: (ctx, _, _) =>
        ApplicationPanel(item: item, providerName: providerName),
  );
}

class ApplicationPanel extends ConsumerWidget {
  const ApplicationPanel({
    super.key,
    required this.item,
    required this.providerName,
  });

  final ApplicationRecord item;
  final String providerName;

  Widget _row(String label, String? value) => AdminDetailRow(
    label,
    value ?? kApplicationNotRecorded,
    muted: value == null,
  );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final width = MediaQuery.sizeOf(context).width;
    final panelWidth = width < 520 ? width : 480.0;
    final courseYear = applicationCourseYear(item.course, item.yearLevel);
    final hasNotes = item.notes != null && item.notes!.trim().isNotEmpty;

    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.escape): () =>
            Navigator.of(context).maybePop(),
      },
      child: Focus(
        autofocus: true,
        child: Align(
          alignment: Alignment.centerRight,
          child: Material(
            color: context.adapt(Colors.white),
            child: Container(
              width: panelWidth,
              height: double.infinity,
              decoration: BoxDecoration(
                border: Border(left: BorderSide(color: context.adapt(WsColors.n200))),
              ),
              child: SafeArea(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(24, 20, 16, 12),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  item.applicantName ?? 'Name not set',
                                  style: WsText.section(context.adapt(WsColors.n950)).copyWith(fontSize: 17),
                                ),
                                const SizedBox(height: 4),
                                StatusBadge(status: item.status),
                              ],
                            ),
                          ),
                          WsIconButton(
                            icon: Icons.close_rounded,
                            tooltip: 'Close panel',
                            onPressed: () => Navigator.of(context).maybePop(),
                          ),
                        ],
                      ),
                    ),
                    Divider(height: 1, color: context.adapt(WsColors.n100)),
                    Expanded(
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const AdminGroupTitle('Applicant'),
                            _row('Email', item.email),
                            _row('School', item.school),
                            _row('Course and year', courseYear),
                            _row(
                              'GWA',
                              item.gpa != null && item.gpa! > 0
                                  ? item.gpa!.toStringAsFixed(2)
                                  : null,
                            ),
                            _row('Region', item.region),
                            _row('City or municipality', item.cityMunicipality),
                            const AdminGroupTitle('Program'),
                            _row('Program', item.scholarshipTitle),
                            _row(
                              'Provider',
                              providerName == kApplicationNotRecorded
                                  ? null
                                  : providerName,
                            ),
                            _row(
                              'Award amount',
                              item.scholarshipAmount == null
                                  ? null
                                  : wsPeso(item.scholarshipAmount!),
                            ),
                            _row('Program ID', item.scholarshipId),
                            const AdminGroupTitle('Timeline'),
                            _row(
                              'Submitted',
                              item.appliedAt == null
                                  ? null
                                  : wsShortDate(item.appliedAt!),
                            ),
                            _row('Last updated', wsShortDate(item.updatedAt)),
                            _row('Application ID', item.id),
                            _row('User ID', item.userId),
                            const AdminGroupTitle('Notes'),
                            const SizedBox(height: 6),
                            Container(
                              width: double.infinity,
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: context.adapt(WsColors.n50),
                                borderRadius:
                                    BorderRadius.circular(WsRadius.control),
                                border: Border.all(color: context.adapt(WsColors.n200)),
                              ),
                              child: Text(
                                hasNotes ? item.notes! : 'No notes',
                                style: WsText.body(
                                  hasNotes ? context.adapt(WsColors.n900) : context.adapt(WsColors.n400),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.fromLTRB(24, 14, 24, 16),
                      decoration: BoxDecoration(
                        border: Border(top: BorderSide(color: context.adapt(WsColors.n100))),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (applicationStatusKey(item.status) == 'approved') ...[
                            _AwardAction(item: item),
                            const SizedBox(height: 8),
                          ],
                          WsButton(
                            label: 'Close',
                            onPressed: () => Navigator.of(context).maybePop(),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Disbursement lookup for an approved application: loading, error with
/// retry, existing record, or the award action.
class _AwardAction extends ConsumerWidget {
  const _AwardAction({required this.item});
  final ApplicationRecord item;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final disb = ref.watch(applicationDisbursementProvider(item.id));
    return disb.when(
      loading: () => Padding(
        padding: EdgeInsets.symmetric(vertical: 8),
        child: Center(
          child: SizedBox(
            width: 18,
            height: 18,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: context.adapt(WsColors.n500),
            ),
          ),
        ),
      ),
      error: (err, _) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: context.adapt(WsColors.red50),
          borderRadius: BorderRadius.circular(WsRadius.control),
          border: Border.all(color: context.adapt(WsColors.red200)),
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(
                'Unable to verify disbursement record. Please try again.',
                style: WsText.small(context.adapt(WsColors.red700)),
              ),
            ),
            const SizedBox(width: 8),
            WsButton(
              label: 'Retry',
              small: true,
              onPressed: () =>
                  ref.invalidate(applicationDisbursementProvider(item.id)),
            ),
          ],
        ),
      ),
      data: (existing) {
        if (existing != null) {
          return const Align(
            alignment: Alignment.centerLeft,
            child: WsBadge('Disbursement on record', tone: WsTone.success),
          );
        }
        return WsButton.primary(
          label: 'Confirm Award & Disburse',
          icon: Icons.verified_outlined,
          onPressed: () async {
            final panelContext = context;
            final done = await showAwardDialog(context, item);
            if (!done || !panelContext.mounted) return;
            ref.invalidate(adminApplicationsProvider);
            ref.invalidate(applicationDisbursementProvider(item.id));
            showWsToast(panelContext, 'Disbursement created.');
            Navigator.of(panelContext).pop();
          },
        );
      },
    );
  }
}
