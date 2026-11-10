// Three-pane applicant review (prototype "Review"): queue on the left, the
// application in the middle, Endorsement / Decision on the right.
//
// Uses the same repository call, role rules, confirmation and budget-impact
// copy as the previous review drawer. Evaluators endorse; only an org admin
// (or an individual provider for their own programs) records a decision.

import 'package:scholaris/features/profile/models/academic_level.dart';
import 'package:scholaris/shared/theme/scholaris_colors.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:scholaris/shared/theme/app_typography.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../applications/models/application.dart';
import '../../../applications/models/application_document.dart';
import '../../../applications/models/application_verification.dart';
import '../../../applications/repositories/verification_repository.dart';
import '../../../applications/providers/application_document_provider.dart';
import '../../../applications/providers/applications_provider.dart';
import '../../../applications/repositories/application_document_repository.dart';
import '../../../profile/models/applicant_profile.dart';
import '../../../scholarships/models/scholarship.dart';
import '../../models/support_ledger.dart';
import '../../providers/provider_scholarships_provider.dart';
import '../../providers/provider_sub_role_provider.dart';
import '../../repositories/support_repository.dart';
import 'ws_components.dart';
import 'ws_format.dart';
import 'ws_tokens.dart';

/// Rubric criteria recorded by `reviewApplication` (scores 0–10).
const _rubric = <(String key, String label, String hint, double weight)>[
  ('academic', 'Academic excellence', 'GWA, course load and academic record', 0.4),
  ('financial', 'Financial need', 'Household income and circumstances', 0.3),
  ('leadership', 'Leadership & community', 'Service, organizations and responsibilities', 0.2),
  ('vision', 'Goals & vision', 'Clarity of plans and motivation', 0.1),
];

class WsReviewPage extends ConsumerStatefulWidget {
  const WsReviewPage({
    super.key,
    required this.initialId,
    required this.queueIds,
  });

  final String initialId;
  final List<String> queueIds;

  static Future<void> open(
    BuildContext context, {
    required Application app,
    List<Application>? queue,
  }) {
    final ids = (queue == null || queue.isEmpty)
        ? [app.id]
        : [
            for (final a in queue) a.id,
            if (!queue.any((a) => a.id == app.id)) app.id,
          ];
    return Navigator.of(context).push(
      PageRouteBuilder<void>(
        transitionDuration: const Duration(milliseconds: 180),
        reverseTransitionDuration: const Duration(milliseconds: 120),
        pageBuilder: (_, _, _) =>
            WsReviewPage(initialId: app.id, queueIds: ids),
        transitionsBuilder: (context, animation, _, child) {
          if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) {
            return child;
          }
          final curved = CurvedAnimation(
            parent: animation,
            curve: WsMotion.easeOut,
          );
          return FadeTransition(
            opacity: curved,
            child: SlideTransition(
              position: Tween(
                begin: const Offset(0, 0.008),
                end: Offset.zero,
              ).animate(curved),
              child: child,
            ),
          );
        },
      ),
    );
  }

  @override
  ConsumerState<WsReviewPage> createState() => _WsReviewPageState();
}

class _WsReviewPageState extends ConsumerState<WsReviewPage> {
  late String _activeId = widget.initialId;
  final _scroll = ScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _go(String id) {
    if (id == _activeId) return;
    setState(() => _activeId = id);
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  @override
  Widget build(BuildContext context) {
    final apps = ref.watch(incomingApplicationsProvider).valueOrNull ?? const [];
    final byId = {for (final a in apps) a.id: a};
    final queue = [for (final id in widget.queueIds) ?byId[id]];
    final profiles =
        ref.watch(providerApplicantProfilesProvider).valueOrNull ?? const {};
    final scholarships =
        ref.watch(providerScholarshipsProvider).valueOrNull ?? const [];
    final active = byId[_activeId];
    final idx = queue.indexWhere((a) => a.id == _activeId);
    String? prevId = idx > 0 ? queue[idx - 1].id : null;
    String? nextId = idx >= 0 && idx < queue.length - 1 ? queue[idx + 1].id : null;

    String nameOf(Application a) {
      final n = profiles[a.userId]?.fullName.trim() ?? '';
      return n.isEmpty ? 'Applicant profile unavailable' : n;
    }

    final scholarship = active == null
        ? null
        : scholarships.where((s) => s.id == active.scholarshipId).firstOrNull;
    final wide = MediaQuery.sizeOf(context).width >= 1200;
    final medium = MediaQuery.sizeOf(context).width >= 900;

    final body = active == null
        ? const Center(
            child: WsEmpty(
              title: 'Application not available',
              message: 'It may have been withdrawn or you may no longer have access.',
            ),
          )
        : Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (wide && queue.length > 1)
                SizedBox(
                  width: 264,
                  child: _QueuePane(
                    queue: queue,
                    activeId: _activeId,
                    nameOf: nameOf,
                    courseOf: (a) => profiles[a.userId]?.course ?? '',
                    onSelect: _go,
                  ),
                ),
              Expanded(
                child: _ApplicationBody(
                  key: ValueKey(active.id),
                  controller: _scroll,
                  app: active,
                  name: nameOf(active),
                  profile: profiles[active.userId],
                  scholarship: scholarship,
                  inlinePanel: medium
                      ? null
                      : _ReviewPanel(
                          key: ValueKey('panel-inline-${active.id}'),
                          app: active,
                          name: nameOf(active),
                          scholarship: scholarship,
                          onNext: nextId == null ? null : () => _go(nextId),
                        ),
                ),
              ),
              if (medium)
                Container(
                  width: 380,
                  decoration: BoxDecoration(border: Border(left: BorderSide(color: context.adapt(WsColors.n200)))),
                  child: _ReviewPanel(
                    key: ValueKey('panel-${active.id}'),
                    app: active,
                    name: nameOf(active),
                    scholarship: scholarship,
                    onNext: nextId == null ? null : () => _go(nextId),
                  ),
                ),
            ],
          );

    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.escape): () =>
            Navigator.of(context).maybePop(),
        const SingleActivator(LogicalKeyboardKey.keyJ): () {
          if (nextId != null && !_typing()) _go(nextId);
        },
        const SingleActivator(LogicalKeyboardKey.keyK): () {
          if (prevId != null && !_typing()) _go(prevId);
        },
      },
      child: Focus(
        autofocus: true,
        child: Scaffold(
          backgroundColor: context.adapt(Colors.white),
          body: SafeArea(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _TopBar(
                  programTitle: scholarship?.title,
                  name: active == null ? null : nameOf(active),
                  index: idx,
                  total: queue.length,
                  onPrev: prevId == null ? null : () => _go(prevId),
                  onNext: nextId == null ? null : () => _go(nextId),
                ),
                Expanded(child: body),
              ],
            ),
          ),
        ),
      ),
    );
  }

  bool _typing() {
    final focus = FocusManager.instance.primaryFocus;
    return focus?.context?.widget is EditableText;
  }
}

// ---------------------------------------------------------------------------
// Top bar
// ---------------------------------------------------------------------------

class _TopBar extends StatelessWidget {
  const _TopBar({
    required this.programTitle,
    required this.name,
    required this.index,
    required this.total,
    required this.onPrev,
    required this.onNext,
  });

  final String? programTitle;
  final String? name;
  final int index;
  final int total;
  final VoidCallback? onPrev;
  final VoidCallback? onNext;

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 760;
    final sep = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10),
      child: Text('/', style: WsText.small(context.adapt(WsColors.n300))),
    );
    return Container(
      constraints: const BoxConstraints(minHeight: 56),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: BoxDecoration(border: Border(bottom: BorderSide(color: context.adapt(WsColors.n200)))),
      child: Row(
        children: [
          if (!wide)
            WsIconButton(
              icon: Icons.arrow_back_rounded,
              tooltip: 'Back to applications',
              size: 36,
              onPressed: () => Navigator.of(context).maybePop(),
            )
          else
          WsButton(
            label: 'Applications',
            icon: Icons.arrow_back_rounded,
            variant: WsButtonVariant.ghost,
            small: true,
            onPressed: () => Navigator.of(context).maybePop(),
          ),
          if (wide && programTitle != null) ...[
            sep,
            Flexible(
              child: Text(
                programTitle!,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: WsText.small(context.adapt(WsColors.n600)).copyWith(fontSize: 13),
              ),
            ),
          ],
          if (wide && name != null) ...[
            sep,
            Flexible(
              child: Text(
                name!,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: WsText.label(context.adapt(WsColors.n900)).copyWith(fontSize: 13),
              ),
            ),
          ],
          const Spacer(),
          if (total > 1) ...[
            if (wide) ...[
              const WsKbd('K'),
              const SizedBox(width: 3),
              const WsKbd('J'),
              const SizedBox(width: 6),
              Text('to navigate', style: WsText.small(context.adapt(WsColors.n400)).copyWith(fontSize: 12)),
              const SizedBox(width: 12),
            ],
            Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(WsRadius.control),
                border: Border.all(color: context.adapt(WsColors.n200)),
              ),
              child: Row(
                children: [
                  WsIconButton(
                    icon: Icons.keyboard_arrow_up_rounded,
                    tooltip: 'Previous (K)',
                    onPressed: onPrev,
                  ),
                  Container(
                    height: 28,
                    alignment: Alignment.center,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    decoration: BoxDecoration(
                      border: Border.symmetric(vertical: BorderSide(color: context.adapt(WsColors.n200))),
                    ),
                    child: Text(
                      '${index + 1} of $total',
                      style: WsText.tabular(WsText.small(context.adapt(WsColors.n600)).copyWith(fontSize: 12)),
                    ),
                  ),
                  WsIconButton(
                    icon: Icons.keyboard_arrow_down_rounded,
                    tooltip: 'Next (J)',
                    onPressed: onNext,
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Queue
// ---------------------------------------------------------------------------

class _QueuePane extends StatelessWidget {
  const _QueuePane({
    required this.queue,
    required this.activeId,
    required this.nameOf,
    required this.courseOf,
    required this.onSelect,
  });

  final List<Application> queue;
  final String activeId;
  final String Function(Application) nameOf;
  final String Function(Application) courseOf;
  final ValueChanged<String> onSelect;

  @override
  Widget build(BuildContext context) {
    final done = queue.where((a) => !a.status.isPending || a.endorsedBy != null).length;
    return Container(
      decoration: BoxDecoration(
        color: context.adapt(WsColors.sidebar),
        border: Border(right: BorderSide(color: context.adapt(WsColors.n200))),
      ),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(8, 16, 8, 16),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
            child: Row(
              children: [
                Expanded(child: Text('Queue', style: WsText.label(context.adapt(WsColors.n500)))),
                Text(
                  '${wsCount(done)}/${wsCount(queue.length)} reviewed',
                  style: WsText.tabular(WsText.small(context.adapt(WsColors.n400)).copyWith(fontSize: 12)),
                ),
              ],
            ),
          ),
          for (final a in queue)
            Padding(
              padding: const EdgeInsets.only(bottom: 1),
              child: _QueueItem(
                name: nameOf(a),
                course: courseOf(a),
                status: a,
                selected: a.id == activeId,
                onTap: () => onSelect(a.id),
              ),
            ),
        ],
      ),
    );
  }
}

class _QueueItem extends StatefulWidget {
  const _QueueItem({
    required this.name,
    required this.course,
    required this.status,
    required this.selected,
    required this.onTap,
  });
  final String name;
  final String course;
  final Application status;
  final bool selected;
  final VoidCallback onTap;

  @override
  State<_QueueItem> createState() => _QueueItemState();
}

class _QueueItemState extends State<_QueueItem> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final a = widget.status;
    final trailing = switch (a.status) {
      ApplicationStatus.approved || ApplicationStatus.awarded =>
        Icon(Icons.check_rounded, size: 15, color: context.adapt(WsColors.brand600)),
      ApplicationStatus.rejected =>
        Icon(Icons.remove_rounded, size: 15, color: context.adapt(WsColors.n400)),
      ApplicationStatus.underReview when a.endorsedBy != null =>
        Text('Endorsed', style: WsText.small(context.adapt(WsColors.brand700)).copyWith(fontSize: 11.5)),
      _ => null,
    };
    final hoverFill = context.adapt(WsColors.n100);
    return Semantics(
      button: true,
      selected: widget.selected,
      label: widget.name,
      // Pointer-driven hover (see _SidebarButton in ws_shell.dart).
      child: MouseRegion(
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        child: FocusableActionDetector(
        mouseCursor: SystemMouseCursors.click,
        actions: {
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) {
              widget.onTap();
              return null;
            },
          ),
        },
        child: GestureDetector(
          onTap: widget.onTap,
          child: AnimatedContainer(
            // Instant in, quick fade out (see _SidebarButton in ws_shell.dart).
            duration: _hover ? Duration.zero : WsMotion.hover,
            curve: WsMotion.hoverCurve,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
            decoration: BoxDecoration(
              color: widget.selected
                  ? context.adapt(Colors.white)
                  : (_hover ? hoverFill : wsClear(hoverFill)),
              borderRadius: BorderRadius.circular(WsRadius.control),
              boxShadow: widget.selected ? kWsSelectedShadow : null,
            ),
            child: Row(
              children: [
                WsAvatar(name: widget.name, size: 30),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        widget.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTypography.style(
                          widget.selected ? AppTextRole.bodyEmphasis : AppTextRole.body,
                          fontSize: 13,
                          height: 1.3,
                          color: widget.selected ? context.adapt(WsColors.n950) : context.adapt(WsColors.n800),
                        ),
                      ),
                      if (widget.course.isNotEmpty)
                        Text(
                          widget.course,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: WsText.small(context.adapt(WsColors.n500)).copyWith(fontSize: 11.5),
                        ),
                    ],
                  ),
                ),
                if (trailing != null) ...[const SizedBox(width: 8), trailing],
              ],
            ),
          ),
        ),
      ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Application body
// ---------------------------------------------------------------------------

WsBadge wsStatusBadge(Application a, {bool individual = false}) => switch (a.status) {
  ApplicationStatus.submitted => WsBadge(
    individual ? 'Awaiting your decision' : 'Awaiting endorsement',
    tone: WsTone.neutral,
  ),
  ApplicationStatus.underReview => WsBadge(
    a.endorsedBy != null ? 'Endorsed' : 'In review',
    tone: WsTone.warning,
  ),
  ApplicationStatus.approved => const WsBadge('Approved', tone: WsTone.success),
  ApplicationStatus.awarded => const WsBadge('Awarded', tone: WsTone.success),
  ApplicationStatus.rejected => const WsBadge('Not selected', tone: WsTone.muted),
  ApplicationStatus.withdrawn => const WsBadge('Withdrawn', tone: WsTone.muted),
  ApplicationStatus.draft => const WsBadge('Draft', tone: WsTone.muted),
};

class _ApplicationBody extends ConsumerStatefulWidget {
  const _ApplicationBody({
    super.key,
    required this.controller,
    required this.app,
    required this.name,
    required this.profile,
    required this.scholarship,
    this.inlinePanel,
  });

  final ScrollController controller;
  final Application app;
  final String name;
  final ApplicantProfile? profile;
  final Scholarship? scholarship;
  final Widget? inlinePanel;

  @override
  ConsumerState<_ApplicationBody> createState() => _ApplicationBodyState();
}

class _ApplicationBodyState extends ConsumerState<_ApplicationBody> {
  final _keys = {
    'Profile': GlobalKey(),
    'Eligibility': GlobalKey(),
    'Statement': GlobalKey(),
    'Documents': GlobalKey(),
  };

  void _jump(String section) {
    final ctx = _keys[section]?.currentContext;
    if (ctx == null) return;
    Scrollable.ensureVisible(
      ctx,
      duration: (MediaQuery.maybeDisableAnimationsOf(context) ?? false)
          ? Duration.zero
          : const Duration(milliseconds: 240),
      curve: WsMotion.easeOut,
    );
  }

  @override
  Widget build(BuildContext context) {
    final app = widget.app;
    final p = widget.profile;
    final s = widget.scholarship;
    final identity = ref.watch(providerSubRoleProvider);
    final individual = identity.isIndividualBenefactor;
    // Reviewers verify evidence before a decision; finance cannot. The
    // database enforces the same rule (set_application_verification, 0041).
    final canVerify =
        (identity.isEvaluator || identity.isOrgAdmin || individual) &&
        (app.status == ApplicationStatus.submitted ||
            app.status == ApplicationStatus.underReview);
    final verifications =
        ref.watch(applicationVerificationsProvider(app.id)).valueOrNull ??
        const <ApplicationVerification>[];
    final incomeCheck = verifications.income;
    final location = [p?.cityMunicipality, p?.province, (p?.region.isEmpty ?? true) ? null : p!.region]
        .whereType<String>()
        .where((e) => e.trim().isNotEmpty)
        .join(', ');
    final yearLabel = p == null ? null : yearLevelLabel(p.yearLevel);
    final school = (p?.school?.trim().isNotEmpty ?? false) ? p!.school!.trim() : 'School not recorded';
    final gutter = MediaQuery.sizeOf(context).width < 700 ? 20.0 : 48.0;
    final sections = [
      'Profile',
      'Eligibility',
      if ((app.notes ?? '').trim().isNotEmpty) 'Statement',
      'Documents',
    ];

    return SingleChildScrollView(
      controller: widget.controller,
      padding: EdgeInsets.fromLTRB(gutter, 36, gutter, 96),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  WsAvatar(name: widget.name, size: 52),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Semantics(
                          header: true,
                          child: Text(
                            widget.name,
                            style: AppTypography.style(
                              AppTextRole.screenTitle,
                              fontSize: 24,
                              height: 1.2,
                              color: context.adapt(WsColors.n950),
                            ),
                          ),
                        ),
                        const SizedBox(height: 4),
                        Wrap(
                          spacing: 12,
                          runSpacing: 2,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              [?yearLabel, school].join(' · '),
                              style: WsText.small(context.adapt(WsColors.n500)).copyWith(fontSize: 13.5),
                            ),
                            if (location.isNotEmpty)
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(Icons.place_outlined, size: 14, color: context.adapt(WsColors.n400)),
                                  const SizedBox(width: 3),
                                  Text(location, style: WsText.small(context.adapt(WsColors.n500)).copyWith(fontSize: 13.5)),
                                ],
                              ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Wrap(
                          spacing: 8,
                          runSpacing: 6,
                          children: [
                            wsStatusBadge(app, individual: individual),
                            // Raw bracket keys ("low") read as noise on their
                            // own; say what they measure.
                            if (p?.incomeBracket != null)
                              WsBadge(
                                switch (p!.incomeBracket!) {
                                  'low' => 'Low income',
                                  'mid' => 'Middle income',
                                  'high' => 'Higher income',
                                  final other => other,
                                },
                                tone: WsTone.neutral,
                                dot: false,
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 32),
              KeyedSubtree(
                key: _keys['Profile'],
                child: WsMetricStrip(
                  metrics: [
                    WsMetric(
                      label: 'GWA',
                      value: (p?.gpa ?? 0) > 0 ? p!.gpa.toStringAsFixed(2) : '—',
                      available: (p?.gpa ?? 0) > 0,
                      caption: 'Self-reported',
                    ),
                    WsMetric(
                      label: 'Course',
                      value: (p?.course.trim().isNotEmpty ?? false) ? p!.course.trim() : '—',
                      available: p?.course.trim().isNotEmpty ?? false,
                    ),
                    WsMetric(
                      label: 'Monthly family income',
                      value: p?.monthlyFamilyIncome == null ? '—' : wsPeso(p!.monthlyFamilyIncome!),
                      available: p?.monthlyFamilyIncome != null,
                      caption: p?.monthlyFamilyIncome == null
                          ? 'Not disclosed'
                          : (incomeCheck == null ? 'Declared' : 'Verified'),
                      captionTone: incomeCheck == null ? WsTone.neutral : WsTone.success,
                    ),
                    WsMetric(
                      label: 'Submitted',
                      value: app.appliedAt == null ? '—' : wsShortDate(app.appliedAt!),
                      available: app.appliedAt != null,
                      caption: app.appliedAt?.toLocal().year.toString(),
                    ),
                  ],
                ),
              ),
              if (p?.monthlyFamilyIncome != null) ...[
                const SizedBox(height: 12),
                _IncomeVerification(
                  applicationId: app.id,
                  verification: incomeCheck,
                  canVerify: canVerify,
                ),
              ],
              const SizedBox(height: 24),
              _JumpNav(sections: sections, onJump: _jump),
              if (widget.inlinePanel != null) ...[
                const SizedBox(height: 16),
                Container(
                  height: (MediaQuery.sizeOf(context).height * 0.85).clamp(420.0, 760.0),
                  decoration: wsPanel(context: context),
                  clipBehavior: Clip.antiAlias,
                  child: widget.inlinePanel,
                ),
              ],
              const SizedBox(height: 24),
              KeyedSubtree(
                key: _keys['Eligibility'],
                child: _Eligibility(profile: p, scholarship: s),
              ),
              if ((app.notes ?? '').trim().isNotEmpty) ...[
                const SizedBox(height: 48),
                KeyedSubtree(
                  key: _keys['Statement'],
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const _BodyHead(title: 'Applicant note'),
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
                        decoration: BoxDecoration(
                          color: context.adapt(WsColors.n50),
                          borderRadius: BorderRadius.circular(WsRadius.panel),
                        ),
                        child: Text(
                          app.notes!.trim(),
                          style: AppTypography.style(
                            AppTextRole.body,
                            fontSize: 15,
                            height: 1.7,
                            color: context.adapt(WsColors.n800),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 48),
              KeyedSubtree(
                key: _keys['Documents'],
                child: _Documents(
                  applicationId: app.id,
                  canVerify: canVerify,
                  verifications: verifications,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _JumpNav extends StatelessWidget {
  const _JumpNav({required this.sections, required this.onJump});
  final List<String> sections;
  final ValueChanged<String> onJump;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 4,
    children: [
      for (final s in sections)
        WsButton(
          label: s,
          small: true,
          variant: WsButtonVariant.ghost,
          onPressed: () => onJump(s),
        ),
    ],
  );
}

class _BodyHead extends StatelessWidget {
  const _BodyHead({required this.title, this.meta});
  final String title;
  final String? meta;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.baseline,
    textBaseline: TextBaseline.alphabetic,
    children: [
      Expanded(
        child: Semantics(
          header: true,
          child: Text(
            title,
            style: AppTypography.style(
              AppTextRole.sectionTitle,
              fontSize: 16,
              height: 1.3,
              color: context.adapt(WsColors.n950),
            ),
          ),
        ),
      ),
      if (meta != null)
        ConstrainedBox(constraints: const BoxConstraints(maxWidth: 240), child: Text(meta!, textAlign: TextAlign.end, style: WsText.small(context.adapt(WsColors.n400)))),
    ],
  );
}

/// Program requirements next to what the applicant declared. Describes the
/// criteria only; it does not compute eligibility or a match percentage.
class _Eligibility extends StatelessWidget {
  const _Eligibility({required this.profile, required this.scholarship});
  final ApplicantProfile? profile;
  final Scholarship? scholarship;

  @override
  Widget build(BuildContext context) {
    final s = scholarship;
    final p = profile;
    final rows = <(String, String, String)>[
      if (s != null && s.minGpa > 0)
        ('GWA requirement', s.minGpa.toStringAsFixed(2), (p?.gpa ?? 0) > 0 ? p!.gpa.toStringAsFixed(2) : 'Not recorded'),
      if (s?.maxMonthlyIncome != null)
        (
          'Monthly family income',
          'Up to ${wsPeso(s!.maxMonthlyIncome!)}',
          p?.monthlyFamilyIncome == null ? 'Not disclosed' : wsPeso(p!.monthlyFamilyIncome!),
        ),
      if (s?.requiredYearLevels?.isNotEmpty ?? false)
        ('Year level', s!.requiredYearLevels!.map(yearLevelLabel).join(', '), p == null ? 'Not recorded' : yearLevelLabel(p.yearLevel)),
      if (s?.requiredCourses?.isNotEmpty ?? false)
        ('Course', s!.requiredCourses!.join(', '), (p?.course.isNotEmpty ?? false) ? p!.course : 'Not recorded'),
      if ((s?.locationRestriction ?? '').trim().isNotEmpty)
        (
          'Location',
          s!.locationRestriction!,
          [p?.cityMunicipality, p?.province].whereType<String>().where((e) => e.isNotEmpty).join(', ').ifEmpty('Not recorded'),
        ),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _BodyHead(title: 'Program criteria', meta: s?.title),
        const SizedBox(height: 4),
        Text(
          'What this program asks for, next to what the applicant declared. Declarations are self-reported until verified.',
          style: WsText.small(context.adapt(WsColors.n500)).copyWith(fontSize: 13),
        ),
        const SizedBox(height: 12),
        if (rows.isEmpty)
          Container(
            decoration: wsPanel(context: context),
            padding: const EdgeInsets.all(16),
            child: Text('This program lists no specific criteria.', style: WsText.small(context.adapt(WsColors.n500)).copyWith(fontSize: 13)),
          )
        else
          WsList(
            header: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Row(
                children: [
                  Expanded(flex: 4, child: Text('Criterion', style: WsText.label(context.adapt(WsColors.n500)))),
                  Expanded(flex: 4, child: Text('Program asks for', style: WsText.label(context.adapt(WsColors.n500)))),
                  Expanded(flex: 4, child: Text('Applicant declared', style: WsText.label(context.adapt(WsColors.n500)))),
                ],
              ),
            ),
            children: [
              for (final r in rows)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(flex: 4, child: Text(r.$1, style: WsText.rowTitle(context.adapt(WsColors.n900)).copyWith(fontSize: 13))),
                      Expanded(flex: 4, child: Text(r.$2, style: WsText.small(context.adapt(WsColors.n600)).copyWith(fontSize: 13))),
                      Expanded(flex: 4, child: Text(r.$3, style: WsText.tabular(WsText.small(context.adapt(WsColors.n900)).copyWith(fontSize: 13)))),
                    ],
                  ),
                ),
            ],
          ),
      ],
    );
  }
}

extension on String {
  String ifEmpty(String fallback) => isEmpty ? fallback : this;
}

class _Documents extends ConsumerWidget {
  const _Documents({
    required this.applicationId,
    required this.canVerify,
    required this.verifications,
  });
  final String applicationId;
  final bool canVerify;
  final List<ApplicationVerification> verifications;

  Future<void> _open(BuildContext context, WidgetRef ref, ApplicationDocument doc) async {
    final url = await ref
        .read(applicationDocumentRepositoryProvider)
        .getSecureDocumentUrl(doc.filePath, expiresIn: 300);
    if (!context.mounted) return;
    if (url == null || !await launchUrl(Uri.parse(url))) {
      if (context.mounted) showWsToast(context, 'Could not open the document. Try again.', error: true);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final docs = ref.watch(applicationDocumentsProvider(applicationId));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _BodyHead(
          title: 'Documents',
          meta: docs.valueOrNull == null
              ? null
              : _documentsMeta(docs.valueOrNull!),
        ),
        const SizedBox(height: 12),
        docs.when(
          loading: () => const WsLoadingRows(count: 2),
          error: (_, _) => WsError(
            message: 'Documents could not load.',
            onRetry: () => ref.invalidate(applicationDocumentsProvider(applicationId)),
          ),
          data: (list) => list.isEmpty
              ? Container(
                  decoration: wsPanel(context: context),
                  child: const WsEmpty(
                    icon: Icons.description_outlined,
                    title: 'No documents on file',
                    message: 'The applicant has not uploaded supporting documents for this application.',
                  ),
                )
              : LayoutBuilder(
                  builder: (context, c) {
                    // With verify controls, two columns would truncate the
                    // file names a reviewer is checking, so keep one column
                    // unless there is room for both.
                    final two = c.maxWidth >= (canVerify ? 900 : 520);
                    final tileWidth = two ? (c.maxWidth - 8) / 2 : c.maxWidth;
                    return Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final d in list)
                          SizedBox(
                            width: tileWidth,
                            child: _DocTile(
                              doc: d,
                              onOpen: () => _open(context, ref, d),
                              verification: verifications.forDocument(d.id),
                              canVerify: canVerify,
                            ),
                          ),
                      ],
                    );
                  },
                ),
        ),
      ],
    );
  }

  /// "4 files" or, once any are checked, "2 of 4 verified".
  String _documentsMeta(List<ApplicationDocument> docs) {
    final verified = docs.where((d) => verifications.forDocument(d.id) != null).length;
    if (docs.isEmpty || verified == 0) return wsPlural(docs.length, 'file');
    return '$verified of ${docs.length} verified';
  }
}

/// Verify controls move under their text when type is enlarged (130%+).
bool _stacked(BuildContext context) =>
    MediaQuery.textScalerOf(context).scale(10) > 13;

/// "Verified by Marco · Nov 10".
String _verifiedLine(ApplicationVerification v) {
  final name = (v.verifierName ?? '').trim();
  final who = name.isEmpty ? 'a reviewer' : wsFirstName(name);
  return 'Verified by $who · ${wsShortDate(v.verifiedAt)}';
}

/// Declared family income with its verification state and control.
class _IncomeVerification extends StatelessWidget {
  const _IncomeVerification({
    required this.applicationId,
    required this.verification,
    required this.canVerify,
  });
  final String applicationId;
  final ApplicationVerification? verification;
  final bool canVerify;

  @override
  Widget build(BuildContext context) {
    final v = verification;
    return Container(
      key: const ValueKey('ws-income-verification'),
      padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
      decoration: BoxDecoration(
        color: context.adapt(v == null ? WsColors.n50 : WsColors.brand50),
        borderRadius: BorderRadius.circular(WsRadius.panel),
      ),
      child: Row(
        children: [
          Icon(
            v == null ? Icons.shield_outlined : Icons.verified_outlined,
            size: 18,
            color: context.adapt(v == null ? WsColors.n500 : WsColors.brand600),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  v == null ? 'Declared income is self-reported' : 'Income verified',
                  style: WsText.rowTitle(context.adapt(v == null ? WsColors.n900 : WsColors.brand700)).copyWith(fontSize: 13),
                ),
                const SizedBox(height: 2),
                Text(
                  v != null
                      ? '${_verifiedLine(v)}, against the proof of income on file.'
                      : canVerify
                      ? 'Check it against the proof of income in Documents, then mark it verified.'
                      : 'Not verified by a reviewer yet.',
                  style: WsText.small(context.adapt(WsColors.n600)).copyWith(fontSize: 12.5),
                ),
                if (canVerify && _stacked(context)) ...[
                  const SizedBox(height: 8),
                  _VerifyControl(
                    applicationId: applicationId,
                    kind: VerificationKind.income,
                    verification: v,
                    itemLabel: 'declared income',
                  ),
                ],
              ],
            ),
          ),
          if (canVerify && !_stacked(context)) ...[
            const SizedBox(width: 12),
            _VerifyControl(
              applicationId: applicationId,
              kind: VerificationKind.income,
              verification: v,
              itemLabel: 'declared income',
            ),
          ],
        ],
      ),
    );
  }
}

/// "Mark verified" / "Undo" for one item. Marking is immediate (and
/// reversible); undoing asks first so a stray tap can't erase a check.
class _VerifyControl extends ConsumerStatefulWidget {
  const _VerifyControl({
    required this.applicationId,
    required this.kind,
    required this.verification,
    required this.itemLabel,
    this.documentId,
    this.compact = false,
  });
  final String applicationId;
  final VerificationKind kind;
  final String? documentId;
  final ApplicationVerification? verification;
  final String itemLabel;

  /// Narrow document tiles say "Verify" instead of "Mark verified".
  final bool compact;

  @override
  ConsumerState<_VerifyControl> createState() => _VerifyControlState();
}

class _VerifyControlState extends ConsumerState<_VerifyControl> {
  bool _busy = false;

  Future<void> _toggle() async {
    final verify = widget.verification == null;
    if (!verify) {
      final ok = await showWsConfirm(
        context,
        title: 'Remove verification?',
        message:
            'The ${widget.itemLabel} goes back to unverified. The earlier check stays in the record.',
        confirmLabel: 'Remove',
      );
      if (!ok || !mounted) return;
    }
    setState(() => _busy = true);
    try {
      await ref.read(verificationRepositoryProvider).setVerified(
        applicationId: widget.applicationId,
        kind: widget.kind,
        documentId: widget.documentId,
        verified: verify,
      );
      ref.invalidate(applicationVerificationsProvider(widget.applicationId));
      if (mounted) {
        showWsToast(
          context,
          verify
              ? '${widget.itemLabel[0].toUpperCase()}${widget.itemLabel.substring(1)} marked verified.'
              : 'Verification removed.',
        );
      }
    } catch (_) {
      if (mounted) {
        showWsToast(context, 'Could not save the verification. Try again.', error: true);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => WsButton(
    label: widget.verification == null
        ? (widget.compact ? 'Verify' : 'Mark verified')
        : 'Undo',
    small: true,
    icon: widget.verification == null ? Icons.check_rounded : null,
    variant: widget.verification == null
        ? WsButtonVariant.secondary
        : WsButtonVariant.ghost,
    busy: _busy,
    tooltip: widget.verification == null
        ? 'Record that you checked the ${widget.itemLabel}'
        : 'Remove your verification',
    onPressed: _toggle,
  );
}

class _DocTile extends StatelessWidget {
  const _DocTile({
    required this.doc,
    required this.onOpen,
    required this.verification,
    required this.canVerify,
  });
  final ApplicationDocument doc;
  final VoidCallback onOpen;
  final ApplicationVerification? verification;
  final bool canVerify;

  @override
  Widget build(BuildContext context) => Material(
    color: context.adapt(Colors.white),
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(WsRadius.panel),
      side: BorderSide(color: context.adapt(WsColors.n200)),
    ),
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: onOpen,
      hoverColor: context.adapt(WsColors.n50),
      splashColor: Colors.transparent,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          children: [
            Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                color: context.adapt(verification == null ? WsColors.n100 : WsColors.brand50),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(
                verification == null ? Icons.description_outlined : Icons.verified_outlined,
                size: 16,
                color: context.adapt(verification == null ? WsColors.n500 : WsColors.brand600),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(doc.humanType, maxLines: 1, overflow: TextOverflow.ellipsis, style: WsText.rowTitle(context.adapt(WsColors.n900)).copyWith(fontSize: 13)),
                  Text(
                    '${doc.fileName} · ${wsShortDate(doc.uploadedAt)}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: WsText.small(context.adapt(WsColors.n500)).copyWith(fontSize: 12),
                  ),
                  if (verification != null)
                    Text(
                      _verifiedLine(verification!),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: WsText.small(context.adapt(WsColors.brand700)).copyWith(fontSize: 12),
                    ),
                  // Enlarged text: the control drops below instead of
                  // squeezing the file name.
                  if (canVerify && _stacked(context)) ...[
                    const SizedBox(height: 8),
                    _VerifyControl(
                      applicationId: doc.applicationId,
                      kind: VerificationKind.document,
                      documentId: doc.id,
                      verification: verification,
                      itemLabel: 'document',
                      compact: true,
                    ),
                  ],
                ],
              ),
            ),
            if (canVerify && !_stacked(context)) ...[
              const SizedBox(width: 8),
              _VerifyControl(
                applicationId: doc.applicationId,
                kind: VerificationKind.document,
                documentId: doc.id,
                verification: verification,
                itemLabel: 'document',
                compact: true,
              ),
            ],
            const SizedBox(width: 8),
            Tooltip(
              message: 'Open document',
              child: Icon(Icons.open_in_new_rounded, size: 15, color: context.adapt(WsColors.n400)),
            ),
          ],
        ),
      ),
    ),
  );
}

// ---------------------------------------------------------------------------
// Right panel: Endorsement / Decision
// ---------------------------------------------------------------------------

class _ReviewPanel extends ConsumerStatefulWidget {
  const _ReviewPanel({
    super.key,
    required this.app,
    required this.name,
    required this.scholarship,
    required this.onNext,
  });

  final Application app;
  final String name;
  final Scholarship? scholarship;
  final VoidCallback? onNext;

  @override
  ConsumerState<_ReviewPanel> createState() => _ReviewPanelState();
}

enum _Tab { endorse, decide }

class _ReviewPanelState extends ConsumerState<_ReviewPanel> {
  late _Tab _tab;
  final _scores = <String, int>{};
  final _endorseNotes = TextEditingController();
  final _decisionNotes = TextEditingController();
  ApplicationStatus? _pick;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    final identity = ref.read(providerSubRoleProvider);
    final owesEndorsement = identity.isEvaluator && widget.app.status == ApplicationStatus.submitted;
    _tab = identity.isIndividualBenefactor
        ? _Tab.decide
        : (owesEndorsement || !identity.isOrgAdmin ? _Tab.endorse : _Tab.decide);
  }

  @override
  void dispose() {
    _endorseNotes.dispose();
    _decisionNotes.dispose();
    super.dispose();
  }

  double? get _weighted => _scores.length == _rubric.length
      ? _rubric.fold<double>(0, (sum, c) => sum + _scores[c.$1]! * c.$4)
      : null;

  Future<void> _submit(String action) async {
    // Snapshot the palette: this body uses colors after awaits.
    final palette = context.colors;
    Color adaptNow(Color c) =>
        palette.isDark ? scholarisDarkVariant(c) : c;
    if (_busy) return;
    final identity = ref.read(providerSubRoleProvider);
    final app = widget.app;
    final approve = action == 'approve';
    final reject = action == 'reject';

    String? budgetImpact;
    if (identity.isIndividualBenefactor && approve) {
      try {
        final ledger = await ref.read(supportLedgerProvider.future);
        final program = widget.scholarship;
        final remaining = ledger.unallocated(app.scholarshipId);
        if (program != null && remaining != null) {
          final after = remaining - (program.amount * 100).round();
          budgetImpact =
              'This approval commits ${supportMoney((program.amount * 100).round())}. ${after < 0 ? 'It exceeds your remaining allocation by ${supportMoney(-after)}.' : 'Unallocated budget afterwards: ${supportMoney(after)}.'} No money will be sent.';
        } else {
          budgetImpact =
              'No cycle budget is set. Check Budget & support before making further commitments. Approval does not send money.';
        }
      } catch (_) {
        budgetImpact =
            'Budget impact could not be checked. Review your funding before confirming. Approval does not send money.';
      }
      if (!mounted) return;
    }

    final title = switch (action) {
      'endorse' => 'Endorse ${widget.name}?',
      'approve' => 'Approve ${widget.name}?',
      _ => identity.isIndividualBenefactor ? 'Decline ${widget.name}?' : 'Mark ${widget.name} as not selected?',
    };
    final message = switch (action) {
      'endorse' =>
        'Your rubric scores and notes are saved and sent to the organization admin, who records the final decision.',
      'approve' => 'The approval and the student notification are saved together.',
      _ => identity.isIndividualBenefactor
          ? 'The student will receive your decision. This does not judge their eligibility for other scholarships.'
          : 'The application is recorded as not selected and the student is notified.',
    };
    final confirmed = await showWsConfirm(
      context,
      title: title,
      message: message,
      danger: reject,
      confirmLabel: switch (action) {
        'endorse' => 'Submit endorsement',
        'approve' => 'Approve',
        _ => identity.isIndividualBenefactor ? 'Decline' : 'Mark not selected',
      },
      body: budgetImpact == null
          ? null
          : Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: adaptNow(WsColors.n50),
                  borderRadius: BorderRadius.circular(WsRadius.control),
                ),
                child: Text(budgetImpact, style: WsText.small(adaptNow(WsColors.n800)).copyWith(fontSize: 13)),
              ),
            ),
    );
    if (!confirmed || !mounted) return;

    setState(() => _busy = true);
    try {
      final notes = (action == 'endorse' ? _endorseNotes : _decisionNotes).text.trim();
      await ref.read(applicationRepositoryProvider).reviewApplication(
        applicationId: app.id,
        expectedStatus: app.status,
        action: action,
        scores: action == 'endorse'
            ? {for (final c in _rubric) c.$1: _scores[c.$1]!.toDouble()}
            : null,
        notes: notes.isEmpty ? null : notes,
      );
      ref.invalidate(incomingApplicationsProvider);
      ref.invalidate(supportLedgerProvider);
      ref.invalidate(endorsedEvaluationProvider(app.id));
      if (!mounted) return;
      showWsToast(
        context,
        switch (action) {
          'endorse' => 'Endorsement saved and sent to the organization admin.',
          'approve' => 'Application approved. Student notification saved.',
          _ => 'Decision saved. The student has been notified.',
        },
      );
      widget.onNext?.call();
    } catch (_) {
      if (mounted) {
        showWsToast(
          context,
          'Could not save. Check your connection, refresh the application, and try again.',
          error: true,
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final identity = ref.watch(providerSubRoleProvider);
    final app = widget.app;
    final individual = identity.isIndividualBenefactor;
    final owesEndorsement = identity.isEvaluator && app.status == ApplicationStatus.submitted;
    final canDecide = identity.isOrgAdmin || individual;

    final content = individual
        ? _decision(identity)
        : (_tab == _Tab.endorse
              ? (owesEndorsement ? _endorseForm() : _endorsementSummary(identity))
              : _decision(identity));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!individual)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
            child: Container(
              padding: const EdgeInsets.all(3),
              decoration: BoxDecoration(color: context.adapt(WsColors.n100), borderRadius: BorderRadius.circular(10)),
              child: Row(
                children: [
                  Expanded(
                    child: _PanelTab(
                      label: 'Endorsement',
                      meta: owesEndorsement
                          ? 'Your turn'
                          : (app.endorsedBy != null ? 'Endorsed' : 'Pending'),
                      dot: owesEndorsement,
                      selected: _tab == _Tab.endorse,
                      onTap: () => setState(() => _tab = _Tab.endorse),
                    ),
                  ),
                  const SizedBox(width: 3),
                  Expanded(
                    child: _PanelTab(
                      label: 'Decision',
                      meta: switch (app.status) {
                        ApplicationStatus.approved || ApplicationStatus.awarded => 'Approved',
                        ApplicationStatus.rejected => 'Not selected',
                        _ => 'Org admin',
                      },
                      locked: !canDecide,
                      selected: _tab == _Tab.decide,
                      onTap: () => setState(() => _tab = _Tab.decide),
                    ),
                  ),
                ],
              ),
            ),
          ),
        Expanded(child: content),
        Container(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 14),
          decoration: BoxDecoration(border: Border(top: BorderSide(color: context.adapt(WsColors.n200)))),
          child: SizedBox(
            height: 36,
            child: WsButton(
              label: widget.onNext == null ? 'End of queue' : 'Next application',
              variant: widget.onNext == null ? WsButtonVariant.ghost : WsButtonVariant.secondary,
              onPressed: widget.onNext,
              trailingIcon: widget.onNext == null ? null : Icons.keyboard_arrow_down_rounded,
            ),
          ),
        ),
      ],
    );
  }

  Widget _endorseForm() {
    final weighted = _weighted;
    final missing = [
      for (final c in _rubric)
        if (_scores[c.$1] == null) c.$2,
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
            children: [
              Row(
                children: [
                  Expanded(child: Text('Your evaluation', style: WsText.section(context.adapt(WsColors.n950)))),
                  Text(
                    '${_scores.length}/${_rubric.length} scored',
                    style: WsText.tabular(WsText.small(context.adapt(WsColors.n400)).copyWith(fontSize: 12)),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text('Score each criterion from 1 to 10.', style: WsText.small(context.adapt(WsColors.n500))),
              const SizedBox(height: 20),
              for (final c in _rubric) ...[
                _Criterion(
                  label: c.$2,
                  hint: c.$3,
                  weight: c.$4,
                  value: _scores[c.$1],
                  onChanged: (v) => setState(() => _scores[c.$1] = v),
                ),
                const SizedBox(height: 22),
              ],
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                decoration: BoxDecoration(color: context.adapt(WsColors.n50), borderRadius: BorderRadius.circular(WsRadius.panel)),
                child: Row(
                  children: [
                    Expanded(child: Text('Weighted score', style: WsText.small(context.adapt(WsColors.n600)).copyWith(fontSize: 13))),
                    Text(
                      weighted == null ? '–' : weighted.toStringAsFixed(1),
                      style: WsText.metric(weighted == null ? context.adapt(WsColors.n300) : context.adapt(WsColors.n950)),
                    ),
                    Text(' /10', style: WsText.small(context.adapt(WsColors.n400)).copyWith(fontSize: 13)),
                  ],
                ),
              ),
              const SizedBox(height: 22),
              Text('Notes for the org admin', style: WsText.rowTitle(context.adapt(WsColors.n900))),
              const SizedBox(height: 8),
              TextField(
                controller: _endorseNotes,
                minLines: 4,
                maxLines: 8,
                style: WsText.body(context.adapt(WsColors.n900)),
                decoration: wsInputDecoration(hint: 'What stood out? Anything to verify before a decision?', context: context),
              ),
            ],
          ),
        ),
        Container(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 12),
          decoration: BoxDecoration(border: Border(top: BorderSide(color: context.adapt(WsColors.n200)))),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                height: 36,
                child: WsButton.primary(
                  label: 'Submit endorsement',
                  busy: _busy,
                  onPressed: missing.isEmpty ? () => _submit('endorse') : null,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                missing.isEmpty
                    ? 'Submitting does not record a decision.'
                    : 'Still needed: ${missing.join(', ')}',
                textAlign: TextAlign.center,
                style: WsText.small(context.adapt(WsColors.n400)).copyWith(fontSize: 12),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _endorsementSummary(ProviderIdentityInfo identity) {
    final app = widget.app;
    final evaluation = app.endorsedBy == null
        ? null
        : ref.watch(endorsedEvaluationProvider(app.id)).valueOrNull;
    double? score(String key) => (evaluation?['score_$key'] as num?)?.toDouble();
    final composite = evaluation == null
        ? null
        : _rubric.fold<double>(0, (sum, c) => sum + (score(c.$1) ?? 0) * c.$4);
    final notes = (evaluation?['notes'] ?? evaluation?['comments'])?.toString().trim();

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
      children: [
        if (app.endorsedBy == null) ...[
          _PanelNotice(
            icon: Icons.hourglass_empty_rounded,
            title: 'Not endorsed yet',
            message: identity.isOrgAdmin
                ? 'An evaluator in your team scores this application against the rubric before you decide.'
                : 'This application is waiting for an evaluator.',
          ),
        ] else ...[
          Row(
            children: [
              Icon(Icons.verified_outlined, size: 16, color: context.adapt(WsColors.brand700)),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  app.endorsedAt == null ? 'Endorsed' : 'Endorsed ${wsShortDate(app.endorsedAt!)}',
                  style: WsText.label(context.adapt(WsColors.brand700)).copyWith(fontSize: 13),
                ),
              ),
              if (composite != null)
                Text(composite.toStringAsFixed(1), style: WsText.tabular(WsText.rowTitle(context.adapt(WsColors.n950)))),
              if (composite != null) Text(' /10', style: WsText.small(context.adapt(WsColors.n400))),
            ],
          ),
          const SizedBox(height: 16),
          Text('Rubric scores', style: WsText.rowTitle(context.adapt(WsColors.n900))),
          const SizedBox(height: 8),
          WsList(
            children: [
              for (final c in _rubric)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  child: Row(
                    children: [
                      Expanded(child: Text(c.$2, style: WsText.small(context.adapt(WsColors.n700)).copyWith(fontSize: 13))),
                      Text('${(c.$4 * 100).round()}%  ', style: WsText.small(context.adapt(WsColors.n400)).copyWith(fontSize: 12)),
                      Text(
                        score(c.$1)?.toStringAsFixed(1) ?? '—',
                        style: WsText.tabular(WsText.label(context.adapt(WsColors.n900)).copyWith(fontSize: 13)),
                      ),
                    ],
                  ),
                ),
            ],
          ),
          if (notes != null && notes.isNotEmpty) ...[
            const SizedBox(height: 16),
            Text('Evaluator notes', style: WsText.rowTitle(context.adapt(WsColors.n900))),
            const SizedBox(height: 6),
            Text(notes, style: WsText.body(context.adapt(WsColors.n700))),
          ],
          const SizedBox(height: 16),
          Text(
            'Endorsements are recommendations. Only an org admin can approve or decline.',
            style: WsText.small(context.adapt(WsColors.n400)).copyWith(fontSize: 12),
          ),
        ],
      ],
    );
  }

  Widget _decision(ProviderIdentityInfo identity) {
    final app = widget.app;
    final individual = identity.isIndividualBenefactor;
    final canDecide = identity.isOrgAdmin || individual;

    if (!canDecide) {
      return ListView(
        padding: const EdgeInsets.fromLTRB(20, 32, 20, 24),
        children: [
          _PanelNotice(
            icon: Icons.lock_outline_rounded,
            title: 'Decisions are made by org admins',
            message: 'Your endorsement is your input. The outcome appears here once it is recorded.',
            footer: wsStatusBadge(app),
          ),
        ],
      );
    }

    if (!app.status.isPending) {
      final approved = app.status == ApplicationStatus.approved || app.status == ApplicationStatus.awarded;
      return ListView(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: approved ? context.adapt(WsColors.brand50) : context.adapt(WsColors.n50),
              borderRadius: BorderRadius.circular(WsRadius.panel),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      approved ? Icons.check_circle_outline_rounded : Icons.do_not_disturb_on_outlined,
                      size: 16,
                      color: approved ? context.adapt(WsColors.brand700) : context.adapt(WsColors.n700),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        switch (app.status) {
                          ApplicationStatus.approved =>
                            'Approved${widget.scholarship == null ? '' : ' · ${widget.scholarship!.formattedAmount}'}',
                          ApplicationStatus.awarded => 'Awarded',
                          ApplicationStatus.withdrawn => 'Withdrawn by the student',
                          _ => individual ? 'Declined' : 'Not selected',
                        },
                        style: WsText.rowTitle(approved ? context.adapt(WsColors.brand700) : context.adapt(WsColors.n800)).copyWith(fontSize: 14),
                      ),
                    ),
                  ],
                ),
                if (app.decidedAt != null) ...[
                  const SizedBox(height: 4),
                  Text('Recorded ${wsShortDate(app.decidedAt!)}', style: WsText.small(context.adapt(WsColors.n600))),
                ],
              ],
            ),
          ),
          if (approved) ...[
            const SizedBox(height: 12),
            Text(
              'Approval does not mean money has been sent. Track disbursements under Funding.',
              style: WsText.small(context.adapt(WsColors.n400)).copyWith(fontSize: 12),
            ),
          ],
        ],
      );
    }

    final ready = individual || (app.status == ApplicationStatus.underReview && app.endorsedBy != null);
    if (!ready) {
      return ListView(
        padding: const EdgeInsets.fromLTRB(20, 32, 20, 24),
        children: [
          _PanelNotice(
            icon: Icons.hourglass_empty_rounded,
            title: 'Waiting for an endorsement',
            message: 'You can record a decision once an evaluator has scored and endorsed this application.',
            footer: WsButton(
              label: 'View endorsement',
              small: true,
              onPressed: () => setState(() => _tab = _Tab.endorse),
            ),
          ),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
            children: [
              Text('Record a decision', style: WsText.section(context.adapt(WsColors.n950))),
              const SizedBox(height: 4),
              Text(
                individual
                    ? 'Approving commits this program’s award amount. It does not send money.'
                    : 'Evaluators have finished. Only an org admin can approve or decline.',
                style: WsText.small(context.adapt(WsColors.n500)),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: _ChoiceCard(
                      icon: Icons.check_rounded,
                      label: 'Approve',
                      caption: widget.scholarship?.formattedAmount ?? 'Award this applicant',
                      selected: _pick == ApplicationStatus.approved,
                      onTap: () => setState(() => _pick = ApplicationStatus.approved),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _ChoiceCard(
                      icon: Icons.close_rounded,
                      label: individual ? 'Decline' : 'Not selected',
                      caption: 'Student is notified',
                      selected: _pick == ApplicationStatus.rejected,
                      onTap: () => setState(() => _pick = ApplicationStatus.rejected),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              Text('Decision note', style: WsText.rowTitle(context.adapt(WsColors.n900))),
              const SizedBox(height: 2),
              Text('Optional. Saved with the decision record.', style: WsText.small(context.adapt(WsColors.n400)).copyWith(fontSize: 12)),
              const SizedBox(height: 8),
              TextField(
                controller: _decisionNotes,
                minLines: 3,
                maxLines: 6,
                style: WsText.body(context.adapt(WsColors.n900)),
                decoration: wsInputDecoration(hint: 'Reason or context for this decision', context: context),
              ),
            ],
          ),
        ),
        Container(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 12),
          decoration: BoxDecoration(border: Border(top: BorderSide(color: context.adapt(WsColors.n200)))),
          child: SizedBox(
            height: 36,
            child: WsButton(
              label: _pick == ApplicationStatus.rejected
                  ? (individual ? 'Decline application' : 'Mark not selected')
                  : 'Approve application',
              variant: _pick == ApplicationStatus.rejected
                  ? WsButtonVariant.danger
                  : WsButtonVariant.primary,
              busy: _busy,
              onPressed: _pick == null
                  ? null
                  : () => _submit(_pick == ApplicationStatus.approved ? 'approve' : 'reject'),
            ),
          ),
        ),
      ],
    );
  }
}

class _PanelTab extends StatelessWidget {
  const _PanelTab({
    required this.label,
    required this.meta,
    required this.selected,
    required this.onTap,
    this.dot = false,
    this.locked = false,
  });
  final String label;
  final String meta;
  final bool selected;
  final VoidCallback onTap;
  final bool dot;
  final bool locked;

  @override
  Widget build(BuildContext context) => Semantics(
    selected: selected,
    button: true,
    child: Material(
      color: selected ? context.adapt(Colors.white) : Colors.transparent,
      borderRadius: BorderRadius.circular(7),
      elevation: 0,
      child: InkWell(
        borderRadius: BorderRadius.circular(7),
        onTap: onTap,
        hoverColor: context.adapt(Colors.white).withValues(alpha: 0.6),
        splashColor: Colors.transparent,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: selected
              ? BoxDecoration(borderRadius: BorderRadius.circular(7), boxShadow: kWsSelectedShadow, color: context.adapt(Colors.white))
              : null,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Flexible(child: Text(label, style: WsText.label(selected ? context.adapt(WsColors.n950) : context.adapt(WsColors.n600)).copyWith(fontSize: 13))),
                  if (dot) ...[const SizedBox(width: 6), WsDot(color: context.adapt(WsColors.brand500))],
                  if (locked) ...[const SizedBox(width: 6), Icon(Icons.lock_outline_rounded, size: 12, color: context.adapt(WsColors.n400))],
                ],
              ),
              Text(meta, style: WsText.small(context.adapt(WsColors.n500)).copyWith(fontSize: 11.5)),
            ],
          ),
        ),
      ),
    ),
  );
}

class _Criterion extends StatelessWidget {
  const _Criterion({
    required this.label,
    required this.hint,
    required this.weight,
    required this.value,
    required this.onChanged,
  });
  final String label;
  final String hint;
  final double weight;
  final int? value;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Row(
        children: [
          Expanded(child: Text(label, style: WsText.rowTitle(context.adapt(WsColors.n900)))),
          Text('${(weight * 100).round()}%', style: WsText.tabular(WsText.small(context.adapt(WsColors.n400)).copyWith(fontSize: 12))),
        ],
      ),
      Text(hint, style: WsText.small(context.adapt(WsColors.n500)).copyWith(fontSize: 12)),
      const SizedBox(height: 10),
      Semantics(
        label: '$label score',
        child: Row(
          children: [
            for (var n = 1; n <= 10; n++) ...[
              if (n > 1) const SizedBox(width: 4),
              Expanded(
                child: _ScoreButton(
                  n: n,
                  selected: value == n,
                  below: value != null && n < value!,
                  onTap: () => onChanged(n),
                ),
              ),
            ],
          ],
        ),
      ),
    ],
  );
}

class _ScoreButton extends StatelessWidget {
  const _ScoreButton({
    required this.n,
    required this.selected,
    required this.below,
    required this.onTap,
  });
  final int n;
  final bool selected;
  final bool below;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final (bg, border, fg) = selected
        ? (context.adapt(WsColors.brand600), context.adapt(WsColors.brand600), context.adapt(Colors.white))
        : below
        ? (context.adapt(WsColors.brand50), context.adapt(WsColors.brand100), context.adapt(WsColors.brand700))
        : (context.adapt(Colors.white), context.adapt(WsColors.n200), context.adapt(WsColors.n600));
    return Semantics(
      inMutuallyExclusiveGroup: true,
      checked: selected,
      label: '$n',
      child: Material(
        color: bg,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(6),
          side: BorderSide(color: border),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          hoverColor: selected ? Colors.transparent : context.adapt(WsColors.n50),
          splashColor: Colors.transparent,
          child: SizedBox(
            height: 32,
            child: Center(
              child: Text(
                '$n',
                style: WsText.tabular(
                  AppTypography.style(AppTextRole.label, fontSize: 12.5, height: 1, color: fg),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ChoiceCard extends StatelessWidget {
  const _ChoiceCard({
    required this.icon,
    required this.label,
    required this.caption,
    required this.selected,
    required this.onTap,
  });
  final IconData icon;
  final String label;
  final String caption;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    inMutuallyExclusiveGroup: true,
    checked: selected,
    child: Material(
      color: context.adapt(Colors.white),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(WsRadius.control),
        side: BorderSide(color: selected ? context.adapt(WsColors.n900) : context.adapt(WsColors.n200), width: selected ? 1.5 : 1),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        hoverColor: context.adapt(WsColors.n50),
        splashColor: Colors.transparent,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, size: 16, color: selected ? context.adapt(WsColors.n900) : context.adapt(WsColors.n400)),
              const SizedBox(height: 6),
              Text(label, style: WsText.label(context.adapt(WsColors.n900)).copyWith(fontSize: 13)),
              Text(caption, maxLines: 1, overflow: TextOverflow.ellipsis, style: WsText.small(context.adapt(WsColors.n500)).copyWith(fontSize: 11.5)),
            ],
          ),
        ),
      ),
    ),
  );
}

class _PanelNotice extends StatelessWidget {
  const _PanelNotice({
    required this.icon,
    required this.title,
    required this.message,
    this.footer,
  });
  final IconData icon;
  final String title;
  final String message;
  final Widget? footer;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(color: context.adapt(WsColors.n100), shape: BoxShape.circle),
        child: Icon(icon, size: 17, color: context.adapt(WsColors.n500)),
      ),
      const SizedBox(height: 12),
      Text(title, textAlign: TextAlign.center, style: WsText.rowTitle(context.adapt(WsColors.n900)).copyWith(fontSize: 14)),
      const SizedBox(height: 4),
      ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 280),
        child: Text(message, textAlign: TextAlign.center, style: WsText.small(context.adapt(WsColors.n500))),
      ),
      if (footer != null) ...[const SizedBox(height: 16), footer!],
    ],
  );
}
