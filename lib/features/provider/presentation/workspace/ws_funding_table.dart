// Funding table: one row per recipient with program, amount, schedule, status
// and actions. Collapses to stacked rows on narrow widths.

import 'package:scholaris/shared/theme/scholaris_colors.dart';
import 'package:flutter/material.dart';

import '../../../applications/models/application.dart';
import '../../../profile/models/applicant_profile.dart';
import '../../../scholarships/models/scholarship.dart';
import 'ws_components.dart';
import 'ws_format.dart';
import 'ws_tokens.dart';

/// One recipient in the funding ledger (application + resolved display data).
class FundingRecord {
  FundingRecord({
    required this.app,
    required this.profile,
    required this.scholarship,
  });

  final Application app;
  final ApplicantProfile profile;
  final Scholarship? scholarship;

  String get shortUserId =>
      app.userId.length >= 8 ? app.userId.substring(0, 8) : app.userId;
  String get shortId => app.id.length >= 8 ? app.id.substring(0, 8) : app.id;
  String get appCode => 'APP-$shortId';
  String get name =>
      profile.fullName.isNotEmpty ? profile.fullName : 'Applicant #$shortUserId';
  String get school => (profile.school != null && profile.school!.isNotEmpty)
      ? profile.school!
      : 'School pending';
  String get course =>
      profile.course.isNotEmpty ? profile.course : 'Course pending';
  String get programTitle => scholarship?.title ?? 'Scholarship grant';
  bool get awaitingRelease => app.status == ApplicationStatus.approved;
  bool get released => app.status == ApplicationStatus.awarded;
}

const double _kTableBreakpoint = 760;
const double _kActionsWidth = 236;

class FundingTable extends StatelessWidget {
  const FundingTable({
    super.key,
    required this.records,
    required this.trancheAmount,
    required this.onAuthorize,
    required this.onLedger,
  });

  final List<FundingRecord> records;
  final int trancheAmount;
  final ValueChanged<FundingRecord> onAuthorize;
  final ValueChanged<FundingRecord> onLedger;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, c) {
      final scale = MediaQuery.textScalerOf(context).scale(1);
      final wide = c.maxWidth / scale >= _kTableBreakpoint;
      return WsList(
        header: wide ? const _HeaderRow() : null,
        children: [
          for (final r in records)
            wide
                ? _WideRow(
                    record: r,
                    amount: trancheAmount,
                    onAuthorize: onAuthorize,
                    onLedger: onLedger,
                  )
                : _StackedRow(
                    record: r,
                    amount: trancheAmount,
                    onAuthorize: onAuthorize,
                    onLedger: onLedger,
                  ),
        ],
      );
    },
  );
}

class _HeaderRow extends StatelessWidget {
  const _HeaderRow();

  @override
  Widget build(BuildContext context) {
    Widget h(String t, int flex, {TextAlign align = TextAlign.left}) =>
        Expanded(flex: flex, child: Text(t, textAlign: align, style: WsText.label(context.adapt(WsColors.n500))));
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
      child: Row(
        children: [
          h('Recipient', 30),
          const SizedBox(width: 16),
          h('Program', 22),
          const SizedBox(width: 16),
          h('Amount', 14),
          const SizedBox(width: 16),
          h('Schedule', 22),
          const SizedBox(width: 16),
          h('Status', 18),
          const SizedBox(width: 16),
          const SizedBox(width: _kActionsWidth),
        ],
      ),
    );
  }
}

class _Recipient extends StatelessWidget {
  const _Recipient(this.record);
  final FundingRecord record;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      WsAvatar(name: record.name, size: 32),
      const SizedBox(width: 12),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              record.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: WsText.rowTitle(context.adapt(WsColors.n900)),
            ),
            Text(
              '${record.appCode} • ${record.school} (${record.course})',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: WsText.small(context.adapt(WsColors.n500)),
            ),
          ],
        ),
      ),
    ],
  );
}

class _Status extends StatelessWidget {
  const _Status(this.record);
  final FundingRecord record;

  @override
  Widget build(BuildContext context) {
    if (record.awaitingRelease) {
      return const WsBadge('Awaiting release', tone: WsTone.warning);
    }
    if (record.released) {
      return const WsBadge('Released', tone: WsTone.success);
    }
    return const WsBadge('Not yet approved', tone: WsTone.muted);
  }
}

class _Schedule extends StatelessWidget {
  const _Schedule();

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text('Tranche 1 · released Aug 28', style: WsText.small(context.adapt(WsColors.n700))),
      Text('Tranche 2 · releasing Nov 15', style: WsText.small(context.adapt(WsColors.n500))),
    ],
  );
}

class _Actions extends StatelessWidget {
  const _Actions({
    required this.record,
    required this.onAuthorize,
    required this.onLedger,
    this.alignEnd = true,
  });
  final FundingRecord record;
  final ValueChanged<FundingRecord> onAuthorize;
  final ValueChanged<FundingRecord> onLedger;
  final bool alignEnd;

  @override
  Widget build(BuildContext context) => Wrap(
    alignment: alignEnd ? WrapAlignment.end : WrapAlignment.start,
    crossAxisAlignment: WrapCrossAlignment.center,
    spacing: 12,
    runSpacing: 8,
    children: [
      if (record.awaitingRelease)
        WsButton.primary(
          label: 'Authorize release',
          small: true,
          tooltip: 'Authorize award and release tranche',
          onPressed: () => onAuthorize(record),
        ),
      WsLink(label: 'View ledger', onTap: () => onLedger(record)),
    ],
  );
}

class _WideRow extends StatelessWidget {
  const _WideRow({
    required this.record,
    required this.amount,
    required this.onAuthorize,
    required this.onLedger,
  });
  final FundingRecord record;
  final int amount;
  final ValueChanged<FundingRecord> onAuthorize;
  final ValueChanged<FundingRecord> onLedger;

  @override
  Widget build(BuildContext context) => WsRow(
    onTap: () => onLedger(record),
    semanticLabel: 'Ledger for ${record.name}',
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(flex: 30, child: _Recipient(record)),
        const SizedBox(width: 16),
        Expanded(
          flex: 22,
          child: Text(
            record.programTitle,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: WsText.body(context.adapt(WsColors.n700)),
          ),
        ),
        const SizedBox(width: 16),
        Expanded(
          flex: 14,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                wsPeso(amount),
                style: WsText.tabular(WsText.rowTitle(context.adapt(WsColors.n900))),
              ),
              Text('per tranche', style: WsText.small(context.adapt(WsColors.n500))),
            ],
          ),
        ),
        const SizedBox(width: 16),
        const Expanded(flex: 22, child: _Schedule()),
        const SizedBox(width: 16),
        Expanded(
          flex: 18,
          child: Align(alignment: Alignment.centerLeft, child: _Status(record)),
        ),
        const SizedBox(width: 16),
        SizedBox(
          width: _kActionsWidth,
          child: _Actions(
            record: record,
            onAuthorize: onAuthorize,
            onLedger: onLedger,
          ),
        ),
      ],
    ),
  );
}

class _StackedRow extends StatelessWidget {
  const _StackedRow({
    required this.record,
    required this.amount,
    required this.onAuthorize,
    required this.onLedger,
  });
  final FundingRecord record;
  final int amount;
  final ValueChanged<FundingRecord> onAuthorize;
  final ValueChanged<FundingRecord> onLedger;

  @override
  Widget build(BuildContext context) => WsRow(
    onTap: () => onLedger(record),
    semanticLabel: 'Ledger for ${record.name}',
    padding: const EdgeInsets.all(16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _Recipient(record),
        const SizedBox(height: 12),
        Wrap(
          spacing: 12,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            _Status(record),
            Text(
              '${wsPeso(amount)} per tranche',
              style: WsText.tabular(WsText.rowTitle(context.adapt(WsColors.n900))),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Text(record.programTitle, style: WsText.body(context.adapt(WsColors.n700))),
        const SizedBox(height: 4),
        const _Schedule(),
        const SizedBox(height: 12),
        _Actions(
          record: record,
          onAuthorize: onAuthorize,
          onLedger: onLedger,
          alignEnd: false,
        ),
      ],
    ),
  );
}
