// Workspace Home: greeting, cycle snapshot, needs-attention list, programs in
// progress, review queue and team activity. Built from recorded data only.

import 'package:scholaris/shared/theme/scholaris_colors.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../applications/models/application.dart';
import '../../../applications/providers/applications_provider.dart';
import '../../../scholarships/models/scholarship.dart';
import '../../models/organization_activity_log.dart';
import '../../providers/organization_activity_provider.dart';
import '../../providers/provider_scholarships_provider.dart';
import '../../providers/provider_sub_role_provider.dart';
import 'ws_components.dart';
import 'ws_format.dart';
import 'ws_review_launcher.dart';
import 'ws_tokens.dart';
import 'ws_trend_chart.dart';

class WsOverview extends ConsumerWidget {
  const WsOverview({
    super.key,
    required this.individual,
    required this.onApplications,
    required this.onPrograms,
    this.onNewProgram,
    this.onProgram,
    this.onActivity,
    this.onFunding,
    this.mascotAsset,
  });

  /// Individual providers get a friendly greeting with their gender-matched
  /// mascot (Ariel / Ari); organizations keep the plain professional header.
  final String? mascotAsset;

  final bool individual;
  final VoidCallback onApplications;
  final VoidCallback onPrograms;
  final VoidCallback? onNewProgram;
  final ValueChanged<String>? onProgram;
  final VoidCallback? onActivity;
  final VoidCallback? onFunding;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scholarshipsAsync = ref.watch(providerScholarshipsProvider);
    final appsAsync = ref.watch(incomingApplicationsProvider);
    final identity = ref.watch(providerSubRoleProvider);
    final profiles = ref.watch(providerApplicantProfilesProvider).valueOrNull ?? {};

    if (scholarshipsAsync.hasError || appsAsync.hasError) {
      return WsPage(
        children: [
          WsError(
            message: 'Your workspace could not load. Check your connection and try again.',
            onRetry: () {
              ref.invalidate(providerScholarshipsProvider);
              ref.invalidate(incomingApplicationsProvider);
            },
          ),
        ],
      );
    }
    final loading = scholarshipsAsync.isLoading || appsAsync.isLoading;
    final scholarships = scholarshipsAsync.valueOrNull ?? const <Scholarship>[];
    final apps = (appsAsync.valueOrNull ?? const <Application>[])
        .where((a) => a.status != ApplicationStatus.draft)
        .toList();
    final byId = {for (final s in scholarships) s.id: s};
    final dotFor = _programDots(context, scholarships);
    String nameOf(Application a) {
      final n = profiles[a.userId]?.fullName.trim() ?? '';
      return n.isEmpty ? 'Applicant ${a.userId.substring(0, a.userId.length.clamp(0, 6))}' : n;
    }

    final canDecide = identity.isOrgAdmin || identity.isIndividualBenefactor;
    final decisions = apps.where(
      individual ? (a) => a.status.isPending : wsAwaitingDecision,
    ).toList();
    final endorsements = apps.where(wsAwaitingEndorsement).toList();
    final queue = identity.isEvaluator
        ? endorsements
        : (individual ? decisions : [...decisions, ...endorsements]);

    final now = DateTime.now();
    final weekAgo = now.subtract(const Duration(days: 7));
    final thisWeek = apps.where((a) => a.appliedAt?.isAfter(weekAgo) ?? false).length;
    // Rolling 7-day windows, so the sparkline's last point is exactly the
    // "+N this week" above it.
    final weekly = wsRollingWeekCounts(
      [for (final a in apps) ?a.appliedAt],
      now: now,
    );
    final hasTrend = weekly.any((c) => c > 0);
    final decided = apps.where(
      (a) => const [
        ApplicationStatus.approved,
        ApplicationStatus.rejected,
        ApplicationStatus.awarded,
      ].contains(a.status),
    ).toList();
    final reviewed = apps.where((a) => a.endorsedBy != null || decided.contains(a)).length;
    final committed = apps
        .where((a) => a.status == ApplicationStatus.approved || a.status == ApplicationStatus.awarded)
        .toList();
    final committedAmount = committed.fold<double>(
      0,
      (sum, a) => sum + (byId[a.scholarshipId]?.amount ?? 0),
    );
    final decisionDays = [
      for (final a in decided)
        if (a.decidedAt != null && a.appliedAt != null)
          a.decidedAt!.difference(a.appliedAt!).inHours / 24,
    ];
    final avgDays = decisionDays.isEmpty
        ? null
        : decisionDays.reduce((a, b) => a + b) / decisionDays.length;

    final active = scholarships.where((s) => s.isActive).toList();
    final closingSoon = active
        .where((s) {
          final days = s.deadline.difference(now).inDays;
          return days >= 0 && days <= 14;
        })
        .toList();

    final firstName = wsFirstName(identity.name);
    final subtitleParts = <String>[
      if (queue.isEmpty)
        'Nothing is waiting for you right now'
      else
        'You have ${wsPlural(queue.length, 'application')} waiting for your review',
      if (closingSoon.isNotEmpty)
        '${wsPlural(closingSoon.length, 'program')} closing in the next two weeks',
    ];

    final attention = <_Attention>[
      if (canDecide && decisions.isNotEmpty)
        _Attention(
          icon: Icons.gavel_rounded,
          tone: WsTone.success,
          title: individual
              ? '${wsPlural(decisions.length, 'application')} ${decisions.length == 1 ? 'is' : 'are'} waiting for your decision'
              : '${wsPlural(decisions.length, 'application')} ${decisions.length == 1 ? 'is' : 'are'} endorsed and awaiting your decision',
          body: _names(decisions.map(nameOf)) +
              (individual
                  ? '. Review each application, then approve or decline.'
                  : '. Evaluators have finished; only an org admin can approve or decline.'),
          action: 'Decide',
          onTap: () => openApplicantReview(context, ref, decisions.first, queue: decisions),
        ),
      if (!individual && endorsements.isNotEmpty)
        _Attention(
          icon: Icons.person_add_alt_outlined,
          tone: WsTone.info,
          title: identity.isEvaluator
              ? '${wsPlural(endorsements.length, 'application')} ${endorsements.length == 1 ? 'is' : 'are'} waiting for your endorsement'
              : '${wsPlural(endorsements.length, 'new application')} ${endorsements.length == 1 ? 'needs' : 'need'} an evaluator',
          body: identity.isEvaluator
              ? 'Score each one against the rubric, then endorse it. An org admin records the final decision.'
              : 'Submitted and not yet endorsed. Evaluators score them against the rubric before you decide.',
          action: identity.isEvaluator ? 'Start' : 'Open queue',
          onTap: identity.isEvaluator
              ? () => openApplicantReview(context, ref, endorsements.first, queue: endorsements)
              : onApplications,
        ),
      for (final s in closingSoon)
        _Attention(
          icon: Icons.schedule_rounded,
          tone: WsTone.warning,
          title: _closingTitle(s, now),
          body: '${wsPlural(apps.where((a) => a.scholarshipId == s.id).length, 'application')} received so far'
              '${s.slots != null ? ' for ${wsPlural(s.slots!, 'slot')}' : ''}.',
          action: 'Open program',
          onTap: () => onProgram?.call(s.id),
        ),
    ];

    return WsPage(
      maxWidth: 1180,
      children: [
        if (mascotAsset != null)
          _MascotGreeting(
            asset: mascotAsset!,
            date: wsLongDate(now),
            title: '${wsGreeting(now)}, $firstName',
            message: queue.isEmpty
                ? 'Nothing is waiting for you right now. Your programs are open and we will let you know when students apply.'
                : 'You have ${wsPlural(queue.length, 'application')} waiting. Take them one at a time; every decision is saved with care.',
            actions: [
              if (onNewProgram != null)
                WsButton(label: 'New program', icon: Icons.add_rounded, onPressed: onNewProgram),
              if (onFunding != null)
                WsButton(label: 'Budget & support', onPressed: onFunding),
              WsButton.primary(
                label: queue.isEmpty ? 'View programs' : 'Review applications',
                trailingIcon: Icons.arrow_forward_rounded,
                onPressed: queue.isEmpty
                    ? onPrograms
                    : () => openApplicantReview(context, ref, queue.first, queue: queue),
              ),
            ],
          )
        else ...[
        Text(wsLongDate(now), style: WsText.small(context.adapt(WsColors.n500)).copyWith(fontSize: 13)),
        const SizedBox(height: 4),
        WsPageHeader(
          greeting: true,
          title: individual ? '${wsGreeting(now)}, $firstName' : wsGreeting(now),
          subtitle: '${subtitleParts.join(', and ')}.',
          actions: [
            if (onNewProgram != null && !identity.isEvaluator)
              WsButton(label: 'New program', icon: Icons.add_rounded, onPressed: onNewProgram),
            WsButton.primary(
              label: 'Continue reviewing',
              trailingIcon: Icons.arrow_forward_rounded,
              onPressed: queue.isEmpty
                  ? null
                  : () => openApplicantReview(context, ref, queue.first, queue: queue),
            ),
          ],
        ),
        ],
        const SizedBox(height: 32),
        WsMetricStrip(
          metrics: [
            WsMetric(
              label: 'Applications received',
              value: loading ? '—' : '${apps.length}',
              caption: thisWeek > 0 ? '+${wsCount(thisWeek)} this week' : 'None new this week',
              captionTone: thisWeek > 0 ? WsTone.success : WsTone.neutral,
              trend: loading || !hasTrend ? null : WsSparkline(values: weekly),
              trendLabel: loading || !hasTrend
                  ? null
                  : 'Applications per week over the last 12 weeks, oldest to '
                        'newest: ${weekly.map(wsCount).join(', ')}',
            ),
            WsMetric(
              label: 'Reviews completed',
              value: apps.isEmpty ? '—' : '${(reviewed / apps.length * 100).round()}%',
              available: apps.isNotEmpty,
              progress: apps.isEmpty ? null : reviewed / apps.length,
              caption: '${wsCount(reviewed)} of ${wsCount(apps.length)} reviewed',
            ),
            WsMetric(
              label: 'Funding committed',
              value: wsPeso(committedAmount),
              caption: committed.isEmpty
                  ? 'No approvals yet'
                  : 'across ${wsPlural(committed.length, 'approval')}',
            ),
            WsMetric(
              label: 'Avg. time to decision',
              value: avgDays == null
                  ? '—'
                  : '${avgDays < 10 ? avgDays.toStringAsFixed(1) : avgDays.round()} days',
              available: avgDays != null,
              caption: avgDays == null
                  ? 'No decisions yet'
                  : 'from ${wsPlural(decisionDays.length, 'decision')}',
            ),
          ],
        ),
        const SizedBox(height: 40),
        LayoutBuilder(
          builder: (context, c) {
            final main = Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const WsSectionHeader(title: 'Needs attention'),
                if (loading)
                  const WsLoadingRows(count: 2)
                else if (attention.isEmpty)
                  const DecoratedBox(
                    decoration: BoxDecoration(),
                    child: _CaughtUp(),
                  )
                else
                  WsList(children: [for (final a in attention) _AttentionRow(item: a)]),
                const SizedBox(height: 40),
                // Count up front, way out at the bottom (only when the list is
                // cut off) — the same pattern as "Your review queue".
                WsSectionHeader(
                  title: 'Programs in progress',
                  meta: active.isEmpty ? null : wsCount(active.length),
                ),
                if (active.isEmpty)
                  Container(
                    decoration: wsPanel(context: context),
                    child: WsEmpty(
                      icon: Icons.folder_outlined,
                      title: 'No active programs',
                      message: 'Publish a program to start receiving applications.',
                      action: onNewProgram == null
                          ? null
                          : WsButton(label: 'New program', small: true, onPressed: onNewProgram),
                    ),
                  )
                else
                  WsList(
                    children: [
                      // Home is a summary: the soonest few, then a way out.
                      for (final s in active.take(_kHomeListLimit))
                        _ProgramRow(
                          scholarship: s,
                          color: dotFor(s.id),
                          apps: apps.where((a) => a.scholarshipId == s.id).toList(),
                          onTap: () => onProgram?.call(s.id),
                        ),
                      if (active.length > _kHomeListLimit)
                        _ViewAllRow(
                          label: 'View all ${wsPlural(active.length, 'program')}',
                          onTap: onPrograms,
                        ),
                    ],
                  ),
              ],
            );
            final side = Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                WsSectionHeader(
                  title: 'Your review queue',
                  meta: queue.isEmpty ? null : wsCount(queue.length),
                ),
                Container(
                  decoration: wsPanel(context: context),
                  clipBehavior: Clip.antiAlias,
                  child: queue.isEmpty
                      ? Padding(
                          padding: const EdgeInsets.symmetric(vertical: 28),
                          child: Text(
                            "You're all caught up.",
                            textAlign: TextAlign.center,
                            style: WsText.small(context.adapt(WsColors.n500)).copyWith(fontSize: 13),
                          ),
                        )
                      : Column(
                          children: [
                            for (final (i, a) in queue.take(6).indexed) ...[
                              if (i > 0)
                                Divider(height: 1, thickness: 1, color: context.adapt(WsColors.n100)),
                              _QueueRow(
                                name: nameOf(a),
                                program: byId[a.scholarshipId]?.title ?? 'Program',
                                color: dotFor(a.scholarshipId),
                                meta: wsAwaitingDecision(a)
                                    ? 'Endorsed'
                                    : (a.appliedAt == null ? '' : wsShortDate(a.appliedAt!)),
                                highlight: wsAwaitingDecision(a),
                                onTap: () => openApplicantReview(context, ref, a, queue: queue),
                              ),
                            ],
                            if (queue.length > 6) ...[
                              Divider(height: 1, thickness: 1, color: context.adapt(WsColors.n100)),
                              _ViewAllRow(
                                label: 'View all ${wsCount(queue.length)} in Applications',
                                onTap: onApplications,
                              ),
                            ],
                          ],
                        ),
                ),
                if (!individual && identity.isOrgAdmin) ...[
                  const SizedBox(height: 40),
                  const WsSectionHeader(title: 'Team activity'),
                  _TeamActivity(onOpen: onActivity),
                ],
              ],
            );
            if (c.maxWidth < 880) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [main, const SizedBox(height: 40), side],
              );
            }
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: main),
                const SizedBox(width: 32),
                SizedBox(width: 300, child: side),
              ],
            );
          },
        ),
      ],
    );
  }

  static String _names(Iterable<String> names) {
    final list = names.toList();
    if (list.length <= 3) return list.join(', ');
    return '${list.take(3).join(', ')} and ${list.length - 3} more';
  }

  static String _closingTitle(Scholarship s, DateTime now) {
    final days = s.deadline.difference(now).inDays;
    final when = days == 0 ? 'today' : (days == 1 ? 'tomorrow' : 'in $days days');
    return '${s.title} closes $when';
  }
}

Color Function(String) _programDots(BuildContext context, List<Scholarship> scholarships) {
  final active = scholarships.where((s) => s.isActive).map((s) => s.id).toList();
  return (id) {
    final i = active.indexOf(id);
    return i < 0 ? context.adapt(WsColors.n300) : context.adapt(WsColors.programDots[i % WsColors.programDots.length]);
  };
}

/// Friendly header for individual providers: mascot portrait beside the
/// greeting, on a soft brand-tinted panel. Static (no looping motion).
class _MascotGreeting extends StatelessWidget {
  const _MascotGreeting({
    required this.asset,
    required this.date,
    required this.title,
    required this.message,
    required this.actions,
  });
  final String asset;
  final String date;
  final String title;
  final String message;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, c) {
      // Open white hero, like the student Home: the mascot stands on the
      // canvas itself instead of inside a tinted box.
      final scale = MediaQuery.textScalerOf(context).scale(1);
      final compact = c.maxWidth < 620;
      final stacked = c.maxWidth / scale < 300;
      final size = compact ? 104.0 : 148.0;
      final portrait = Image.asset(
        asset,
        width: size,
        height: size,
        fit: BoxFit.contain,
        alignment: Alignment.bottomCenter,
        filterQuality: FilterQuality.high,
        excludeFromSemantics: true,
      );
      final copy = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(date, style: WsText.small(context.adapt(WsColors.n500)).copyWith(fontSize: 13)),
          const SizedBox(height: 4),
          Semantics(header: true, child: Text(title, style: WsText.greeting(context.adapt(WsColors.n950)))),
          const SizedBox(height: 6),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: Text(message, style: WsText.subtitle(context.adapt(WsColors.n600))),
          ),
          const SizedBox(height: 16),
          Wrap(spacing: 8, runSpacing: 8, children: actions),
        ],
      );
      if (stacked) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [portrait, const SizedBox(height: 12), copy],
        );
      }
      return Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          portrait,
          SizedBox(width: compact ? 16 : 28),
          Expanded(child: copy),
        ],
      );
    },
  );
}

class _Attention {
  const _Attention({
    required this.icon,
    required this.tone,
    required this.title,
    required this.body,
    required this.action,
    required this.onTap,
  });
  final IconData icon;
  final WsTone tone;
  final String title;
  final String body;
  final String action;
  final VoidCallback? onTap;
}

class _AttentionRow extends StatelessWidget {
  const _AttentionRow({required this.item});
  final _Attention item;

  @override
  Widget build(BuildContext context) {
    final (bg, fg) = switch (item.tone) {
      WsTone.success => (context.adapt(WsColors.brand50), context.adapt(WsColors.brand700)),
      WsTone.warning => (context.adapt(WsColors.amber50), context.adapt(WsColors.amber700)),
      WsTone.info => (context.adapt(WsColors.sky50), context.adapt(WsColors.sky600)),
      _ => (context.adapt(WsColors.n100), context.adapt(WsColors.n700)),
    };
    final icon = Container(
      width: 32,
      height: 32,
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(8)),
      child: Icon(item.icon, size: 16, color: fg),
    );
    final copy = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(item.title, style: WsText.rowTitle(context.adapt(WsColors.n900)).copyWith(fontSize: 14)),
        const SizedBox(height: 2),
        Text(item.body, style: WsText.small(context.adapt(WsColors.n500)).copyWith(fontSize: 13, height: 1.5)),
      ],
    );
    final button = WsButton(label: item.action, small: true, onPressed: item.onTap);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      child: LayoutBuilder(
        builder: (context, c) {
          final scale = MediaQuery.textScalerOf(context).scale(1);
          if (c.maxWidth / scale < 440) {
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                icon,
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [copy, const SizedBox(height: 10), button],
                  ),
                ),
              ],
            );
          }
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              icon,
              const SizedBox(width: 16),
              Expanded(child: copy),
              const SizedBox(width: 16),
              button,
            ],
          );
        },
      ),
    );
  }
}

class _CaughtUp extends StatelessWidget {
  const _CaughtUp();
  @override
  Widget build(BuildContext context) => Container(
    decoration: wsPanel(context: context),
    child: const WsEmpty(
      icon: Icons.check_rounded,
      title: "You're all caught up",
      message: 'New decisions, reviews and deadlines will appear here.',
    ),
  );
}

class _ProgramRow extends StatelessWidget {
  const _ProgramRow({
    required this.scholarship,
    required this.color,
    required this.apps,
    required this.onTap,
  });
  final Scholarship scholarship;
  final Color color;
  final List<Application> apps;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final s = scholarship;
    int count(bool Function(Application) f) => apps.where(f).length;
    final segments = <(String, int, Color)>[
      ('Submitted', count(wsAwaitingEndorsement), context.adapt(WsColors.n300)),
      ('In review', count((a) => a.status == ApplicationStatus.underReview), context.adapt(WsColors.amber500)),
      (
        'Approved',
        count((a) => a.status == ApplicationStatus.approved || a.status == ApplicationStatus.awarded),
        context.adapt(WsColors.brand500),
      ),
      ('Not selected', count((a) => a.status == ApplicationStatus.rejected), context.adapt(WsColors.n200)),
    ];
    final total = segments.fold<int>(0, (sum, e) => sum + e.$2);
    final reviewed = apps.isEmpty
        ? 0
        : (apps.where((a) => a.status != ApplicationStatus.submitted).length / apps.length * 100).round();
    final now = DateTime.now();
    final open = !s.deadline.isBefore(now);
    return WsRow(
      onTap: onTap,
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
      semanticLabel: 'Open ${s.title}',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Title (with its award size) on the left, deadline pinned right, so
          // every row reads the same way whatever the title length. Narrow or
          // enlarged text moves the deadline under the title.
          LayoutBuilder(
            builder: (context, c) {
              final title = Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: EdgeInsets.only(
                      top: MediaQuery.textScalerOf(context).scale(6),
                    ),
                    child: WsDot(color: color, size: 8, square: true),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text.rich(
                      TextSpan(
                        children: [
                          TextSpan(
                            text: s.title,
                            style: WsText.rowTitle(context.adapt(WsColors.n900)).copyWith(fontSize: 14),
                          ),
                          TextSpan(
                            text: '   ${s.slots != null ? '${wsCount(s.slots!)} × ${s.formattedAmount}' : s.formattedAmount}',
                            style: WsText.tabular(WsText.small(context.adapt(WsColors.n400))),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              );
              final deadline = Text(
                open
                    ? 'Accepting until ${wsShortDate(s.deadline)}'
                    : 'Closed ${wsShortDate(s.deadline)}',
                style: WsText.small(context.adapt(WsColors.n500)),
              );
              final scale = MediaQuery.textScalerOf(context).scale(1);
              if (c.maxWidth / scale < 440) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    title,
                    const SizedBox(height: 4),
                    Padding(padding: const EdgeInsets.only(left: 18), child: deadline),
                  ],
                );
              }
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: title),
                  const SizedBox(width: 16),
                  Padding(padding: const EdgeInsets.only(top: 1), child: deadline),
                ],
              );
            },
          ),
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(3),
            child: SizedBox(
              height: 6,
              child: total == 0
                  ? ColoredBox(color: context.adapt(WsColors.n100), child: SizedBox.expand())
                  : Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (final (i, seg) in segments.where((e) => e.$2 > 0).indexed) ...[
                          if (i > 0) const SizedBox(width: 2),
                          Expanded(flex: seg.$2, child: ColoredBox(color: seg.$3)),
                        ],
                      ],
                    ),
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: Wrap(
                  spacing: 18,
                  runSpacing: 4,
                  children: [
                    if (total == 0)
                      Text('No applications yet', style: WsText.small(context.adapt(WsColors.n500)))
                    else
                      for (final seg in segments.where((e) => e.$2 > 0))
                        Text.rich(
                          TextSpan(
                            children: [
                              WidgetSpan(
                                alignment: PlaceholderAlignment.middle,
                                child: Padding(
                                  padding: const EdgeInsets.only(right: 6),
                                  child: WsDot(color: seg.$3),
                                ),
                              ),
                              TextSpan(text: '${seg.$1} ', style: WsText.small(context.adapt(WsColors.n500))),
                              TextSpan(text: '${seg.$2}', style: WsText.tabular(WsText.small(context.adapt(WsColors.n900)))),
                            ],
                          ),
                        ),
                    if (total > 0)
                      Text.rich(
                        TextSpan(
                          children: [
                            TextSpan(text: 'Reviewed ', style: WsText.small(context.adapt(WsColors.n500))),
                            TextSpan(text: '$reviewed%', style: WsText.tabular(WsText.label(context.adapt(WsColors.n900)))),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Home lists show this many rows before handing off to the full page.
const _kHomeListLimit = 5;

/// Quiet footer row that leads from a Home summary to the full list.
class _ViewAllRow extends StatelessWidget {
  const _ViewAllRow({required this.label, required this.onTap});
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => WsRow(
    onTap: onTap,
    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
    semanticLabel: label,
    child: Row(
      children: [
        Expanded(
          child: Text(label, style: WsText.label(context.adapt(WsColors.n700))),
        ),
        Icon(Icons.arrow_forward_rounded, size: 16, color: context.adapt(WsColors.n400)),
      ],
    ),
  );
}

class _QueueRow extends StatelessWidget {
  const _QueueRow({
    required this.name,
    required this.program,
    required this.color,
    required this.meta,
    required this.onTap,
    this.highlight = false,
  });
  final String name;
  final String program;
  final Color color;
  final String meta;
  final bool highlight;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => WsRow(
    onTap: onTap,
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
    semanticLabel: 'Review $name',
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        WsAvatar(name: name, size: 30),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: WsText.rowTitle(context.adapt(WsColors.n900)),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    meta,
                    style: WsText.small(highlight ? context.adapt(WsColors.brand700) : context.adapt(WsColors.n400)).copyWith(fontSize: 12),
                  ),
                ],
              ),
              const SizedBox(height: 2),
              Row(
                children: [
                  WsDot(color: color),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      program,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: WsText.small(context.adapt(WsColors.n500)).copyWith(fontSize: 12),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

class _TeamActivity extends ConsumerWidget {
  const _TeamActivity({this.onOpen});
  final VoidCallback? onOpen;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final logs = ref.watch(organizationActivityLogsProvider).valueOrNull ?? const [];
    if (logs.isEmpty) {
      return Text('No team activity recorded yet.', style: WsText.small(context.adapt(WsColors.n500)).copyWith(fontSize: 13));
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final log in logs.take(5))
          Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                WsAvatar(name: log.actorName, size: 24),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text.rich(
                        TextSpan(
                          children: [
                            TextSpan(
                              text: wsFirstName(log.actorName),
                              style: WsText.rowTitle(context.adapt(WsColors.n900)).copyWith(fontSize: 13),
                            ),
                            TextSpan(text: ' ${wsActivityVerb(log)}', style: WsText.small(context.adapt(WsColors.n500)).copyWith(fontSize: 13)),
                          ],
                        ),
                      ),
                      Text(wsRelative(log.createdAt), style: WsText.small(context.adapt(WsColors.n400)).copyWith(fontSize: 12)),
                    ],
                  ),
                ),
              ],
            ),
          ),
        if (onOpen != null) WsLink(label: 'Open activity log', onTap: onOpen),
      ],
    );
  }
}

/// Human phrasing for recorded organization actions.
String wsActivityVerb(OrganizationActivityLog log) {
  final a = log.action.toLowerCase();
  final target = (log.details['target_label'] ?? log.details['title'] ?? log.details['name'])?.toString();
  final suffix = target == null || target.isEmpty ? '' : ' $target';
  if (a.contains('endorse')) return 'endorsed an application$suffix';
  if (a.contains('approve')) return 'approved an application$suffix';
  if (a.contains('reject') || a.contains('decline')) return 'declined an application$suffix';
  if (a.contains('invite')) return 'invited a team member$suffix';
  if (a.contains('role')) return 'changed a team role$suffix';
  if (a.contains('remove')) return 'removed a team member$suffix';
  if (a.contains('scholarship') || a.contains('program')) {
    if (a.contains('create') || a.contains('publish')) return 'published a program$suffix';
    return 'updated a program$suffix';
  }
  return a.replaceAll('_', ' ') + suffix;
}
