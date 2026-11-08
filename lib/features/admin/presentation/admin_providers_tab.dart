// Platform provider-review presentation. Decisions use the existing repository;
// returned-row checks and new review states require the backend handoff.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:scholaris/features/auth/controllers/auth_controller.dart';
import 'package:scholaris/features/provider/models/provider_verification.dart';
import 'package:scholaris/features/provider/presentation/workspace/ws_components.dart';
import 'package:scholaris/features/provider/presentation/workspace/ws_format.dart';
import 'package:scholaris/features/provider/presentation/workspace/ws_tokens.dart';
import 'package:scholaris/features/provider/providers/provider_verification_provider.dart';
import 'package:scholaris/shared/theme/scholaris_colors.dart';

class AdminProvidersTab extends ConsumerStatefulWidget {
  const AdminProvidersTab({super.key, this.initialSelectedUserId});
  final String? initialSelectedUserId;
  @override
  ConsumerState<AdminProvidersTab> createState() => _AdminProvidersTabState();
}

class _AdminProvidersTabState extends ConsumerState<AdminProvidersTab> {
  final _search = TextEditingController();
  String _status = 'pending', _type = 'all', _query = '';
  ProviderVerification? _selected;
  bool _reviewBusy = false;
  bool _initialSelectionApplied = false;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final data = ref.watch(adminProviderVerificationsProvider);
    if (!_initialSelectionApplied && data.valueOrNull != null) {
      _initialSelectionApplied = true;
      final target = widget.initialSelectedUserId;
      final match = data.valueOrNull
          ?.where((v) => v.userId == target)
          .firstOrNull;
      if (match != null) _selected = match;
    }
    final rows = data.valueOrNull ?? const <ProviderVerification>[];
    int count(String s) =>
        rows.where((v) => s == 'all' || v.status == s).length;

    return LayoutBuilder(
      builder: (context, constraints) {
        final split =
            constraints.maxWidth >= 1000 &&
            MediaQuery.textScalerOf(context).scale(14) < 24;
        final gutter = wsPageGutter(context);

        final header = WsPageHeader(
          title: 'Providers',
          subtitle:
              'Review organization and individual submissions. Pending submissions appear oldest first.',
          actions: [
            WsButton(
              label: 'Refresh',
              icon: Icons.refresh_rounded,
              onPressed: () =>
                  ref.invalidate(adminProviderVerificationsProvider),
            ),
          ],
        );
        final filters = Wrap(
          spacing: 12,
          runSpacing: 12,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            WsSegmented<String>(
              segments: [
                WsSegment('pending', 'Pending approval', count: count('pending')),
                WsSegment(
                  'changes_requested',
                  'Changes requested',
                  count: count('changes_requested'),
                ),
                WsSegment('approved', 'Approved', count: count('approved')),
                WsSegment('rejected', 'Rejected', count: count('rejected')),
                WsSegment('all', 'All', count: rows.length),
              ],
              value: _status,
              onChanged: (v) => setState(() => _status = v),
            ),
            WsSegmented<String>(
              segments: const [
                WsSegment('all', 'All types'),
                WsSegment('organization', 'Organization'),
                WsSegment('individual', 'Individual'),
              ],
              value: _type,
              onChanged: (v) => setState(() => _type = v),
            ),
            WsSearchField(
              controller: _search,
              hint: 'Search name or contact',
              onChanged: (v) => setState(() => _query = v.trim().toLowerCase()),
            ),
          ],
        );

        Widget list() => data.when(
          loading: () => const WsLoadingRows(),
          error: (_, _) => WsError(
            message: 'Could not load provider submissions. Try again.',
            onRetry: () => ref.invalidate(adminProviderVerificationsProvider),
          ),
          data: (all) {
            final filtered = all
                .where(
                  (v) =>
                      (_status == 'all' || v.status == _status) &&
                      (_type == 'all' || v.providerType == _type) &&
                      [
                        v.displayName,
                        v.email ?? '',
                        v.repName ?? '',
                        v.repEmail ?? '',
                      ].any((value) => value.toLowerCase().contains(_query)),
                )
                .toList();
            filtered.sort((a, b) {
              if (a.isPending != b.isPending) return a.isPending ? -1 : 1;
              if (a.submittedAt == null) return b.submittedAt == null ? 0 : 1;
              if (b.submittedAt == null) return -1;
              return a.isPending
                  ? a.submittedAt!.compareTo(b.submittedAt!)
                  : b.submittedAt!.compareTo(a.submittedAt!);
            });
            if (filtered.isEmpty) {
              return Container(
                decoration: wsPanel(context: context),
                child: const WsEmpty(
                  title: 'No submissions match these filters',
                  message: 'Try another status, provider type or search.',
                ),
              );
            }
            return WsList(
              children: [
                for (final v in filtered)
                  _ProviderRow(
                    key: ValueKey('review-${v.userId}'),
                    verification: v,
                    selected: split && _selected?.userId == v.userId,
                    onTap: _reviewBusy
                        ? null
                        : () {
                            if (split) {
                              setState(() => _selected = v);
                            } else {
                              showDialog<void>(
                                context: context,
                                barrierDismissible: false,
                                builder: (_) =>
                                    _ProviderReviewPane(verification: v),
                              );
                            }
                          },
                  ),
              ],
            );
          },
        );

        if (!split) {
          return WsPage(
            children: [
              header,
              const SizedBox(height: WsSpace.x6),
              filters,
              const SizedBox(height: WsSpace.x5),
              list(),
            ],
          );
        }
        return ColoredBox(
          color: context.adapt(Colors.white),
          child: Padding(
            padding: EdgeInsets.fromLTRB(gutter, WsSpace.pageTop, gutter, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                header,
                const SizedBox(height: WsSpace.x6),
                filters,
                const SizedBox(height: WsSpace.x5),
                Expanded(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(
                        child: SingleChildScrollView(
                          key: const PageStorageKey('provider-review-queue'),
                          child: list(),
                        ),
                      ),
                      const SizedBox(width: WsSpace.x6),
                      SizedBox(
                        width: 460,
                        child: _selected == null
                            ? Container(
                                decoration: wsPanel(context: context),
                                child: const Center(
                                  child: WsEmpty(
                                    icon: Icons.fact_check_outlined,
                                    title: 'Select a provider',
                                    message:
                                        'Submitted information, documents and the decision actions appear here.',
                                  ),
                                ),
                              )
                            : _ProviderReviewPane(
                                key: ValueKey(_selected!.userId),
                                verification: _selected!,
                                embedded: true,
                                onClose: () =>
                                    setState(() => _selected = null),
                                onBusy: (busy) {
                                  if (mounted) {
                                    setState(() => _reviewBusy = busy);
                                  }
                                },
                              ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

String _date(DateTime? date) =>
    date == null ? 'Not recorded' : wsShortDate(date);

String _statusLabel(String status) => switch (status) {
  'pending' => 'Pending review',
  'approved' => 'Approved',
  'rejected' => 'Rejected',
  'changes_requested' => 'Changes requested',
  _ => status,
};

WsTone _statusTone(String status) => switch (status) {
  'pending' => WsTone.warning,
  'approved' => WsTone.success,
  'rejected' => WsTone.danger,
  'changes_requested' => WsTone.info,
  _ => WsTone.neutral,
};

class _ProviderRow extends StatelessWidget {
  const _ProviderRow({
    super.key,
    required this.verification,
    required this.selected,
    required this.onTap,
  });
  final ProviderVerification verification;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final v = verification;
    final org = v.providerType == 'organization';
    final identity = Row(
      children: [
        WsAvatar(name: v.displayName, size: 32),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                v.displayName,
                style: WsText.rowTitle(context.adapt(WsColors.n900)),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              Text(
                v.email ?? v.repEmail ?? 'Contact not provided',
                style: WsText.small(context.adapt(WsColors.n500)),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
      ],
    );
    final type = Text(org ? 'Organization' : 'Individual', style: WsText.body(context.adapt(WsColors.n700)));
    final submitted = Text(
      'Submitted ${_date(v.submittedAt)}',
      style: WsText.tabular(WsText.small(context.adapt(WsColors.n500))),
    );
    final badge = WsBadge(_statusLabel(v.status), tone: _statusTone(v.status));
    return WsRow(
      onTap: onTap,
      selected: selected,
      semanticLabel: 'Review ${v.displayName}',
      child: LayoutBuilder(
        builder: (context, c) {
          if (c.maxWidth < 560 ||
              MediaQuery.textScalerOf(context).scale(14) >= 24) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                identity,
                const SizedBox(height: 8),
                Wrap(
                  spacing: 12,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [badge, type, submitted],
                ),
              ],
            );
          }
          return Row(
            children: [
              Expanded(flex: 3, child: identity),
              const SizedBox(width: 16),
              SizedBox(width: 96, child: type),
              const SizedBox(width: 12),
              SizedBox(width: 120, child: submitted),
              const SizedBox(width: 12),
              badge,
            ],
          );
        },
      ),
    );
  }
}

class _ProviderReviewPane extends ConsumerStatefulWidget {
  const _ProviderReviewPane({
    super.key,
    required this.verification,
    this.embedded = false,
    this.onClose,
    this.onBusy,
  });
  final bool embedded;
  final VoidCallback? onClose;
  final ValueChanged<bool>? onBusy;
  final ProviderVerification verification;
  @override
  ConsumerState<_ProviderReviewPane> createState() =>
      _ProviderReviewPaneState();
}

class _ProviderReviewPaneState extends ConsumerState<_ProviderReviewPane> {
  final _note = TextEditingController();
  bool _busy = false;
  String? _deciding;
  String? _error;
  final Set<String> _opening = {};

  @override
  void initState() {
    super.initState();
    _note.text = widget.verification.reviewNote ?? '';
  }

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _decide(String status) async {
    if (_busy || !widget.verification.isPending) return;
    final note = _note.text.trim();
    if (note.length < 10 || note.length > 1000) {
      setState(
        () => _error =
            'Explain the evidence reviewed and the reason for this decision.',
      );
      return;
    }
    final actor = ref.read(currentUserIdProvider);
    if (actor == null || actor.isEmpty) {
      setState(() => _error = 'Sign in again before making a decision.');
      return;
    }
    widget.onBusy?.call(true);
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final name = widget.verification.displayName;
      final confirmed = await showWsConfirm(
        context,
        title: switch (status) {
          'approved' => 'Approve provider?',
          'changes_requested' => 'Request changes from provider?',
          _ => 'Reject provider?',
        },
        message: status == 'changes_requested'
            ? 'Request changes from $name? The provider will be notified of your note and can resubmit with updated documents.'
            : '${status == 'approved' ? 'Approve' : 'Reject'} $name? This saves the review decision and note. Approval is not independent verification of funds or credentials.',
        confirmLabel:
            'Confirm ${status == 'approved' ? 'Approve' : (status == 'changes_requested' ? 'Request changes' : 'Reject')}',
        danger: status == 'rejected',
      );
      if (!confirmed || !mounted) return;
      if (ref.read(currentUserIdProvider) != actor) {
        setState(
          () => _error =
              'Your session changed. Sign in again before making a decision.',
        );
        return;
      }
      setState(() => _deciding = status);
      final notifier = ref.read(adminProviderVerificationsProvider.notifier);
      final ProviderVerification updated;
      if (status == 'approved') {
        updated = await notifier.approveVerification(
          userId: widget.verification.userId,
          adminId: actor,
          note: note,
          expectedStatus: widget.verification.status,
        );
      } else if (status == 'changes_requested') {
        updated = await notifier.requestChangesVerification(
          userId: widget.verification.userId,
          adminId: actor,
          note: note,
          expectedStatus: widget.verification.status,
        );
      } else {
        updated = await notifier.rejectVerification(
          userId: widget.verification.userId,
          adminId: actor,
          note: note,
          expectedStatus: widget.verification.status,
        );
      }
      if (!mounted) return;
      showWsToast(
        context,
        'Decision recorded: ${_statusLabel(updated.status)} for $name.',
      );
      if (widget.embedded) {
        widget.onClose?.call();
      } else {
        Navigator.pop(context);
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => _error =
              'Could not save the decision. Your note is preserved. Try again.',
        );
      }
    } finally {
      widget.onBusy?.call(false);
      if (mounted) {
        setState(() {
          _busy = false;
          _deciding = null;
        });
      }
    }
  }

  Future<void> _openDocument(String label, String path) async {
    if (_opening.contains(path)) return;
    setState(() {
      _opening.add(path);
      _error = null;
    });
    try {
      final url = await ref
          .read(providerVerificationRepositoryProvider)
          .getSignedUrl(path);
      if (!mounted) return;
      final uri = Uri.tryParse(url);
      if (uri == null ||
          uri.scheme != 'https' ||
          !await launchUrl(uri, mode: LaunchMode.externalApplication)) {
        throw StateError('Document unavailable');
      }
    } catch (_) {
      if (mounted) setState(() => _error = 'Could not open $label. Try again.');
    } finally {
      if (mounted) setState(() => _opening.remove(path));
    }
  }

  @override
  Widget build(BuildContext context) {
    final v = widget.verification;
    final org = v.providerType == 'organization';
    final actor = ref.watch(currentUserIdProvider);
    final canDecide =
        !_busy && v.isPending && actor != null && actor.isNotEmpty;

    final info = org
        ? [
            ('Organization type', v.orgType),
            ('Registration number (masked)', v.maskedIdNumber),
            ('Representative', v.repName),
            ('Position', v.repPosition),
            ('Email', v.repEmail),
            ('Phone', v.repPhone),
          ]
        : [
            ('Email', v.email),
            ('Phone', v.phone),
            ('Government ID type', v.govIdType),
            ('ID number (masked)', v.maskedIdNumber),
            ('Stated source of funds', v.sourceOfFunds),
            ('Proposed giving budget', v.monthlyGivingBudget),
            ('TIN (masked)', v.maskedTin),
          ];
    final docs = org
        ? [
            ('SEC certificate', v.secCertPath),
            ('BIR Form 2303', v.bir2303Path),
            ('Board resolution', v.boardResolutionPath),
          ]
        : [
            ('Government ID (front)', v.govIdFrontPath),
            ('Selfie with ID', v.selfieIdPath),
          ];

    final content = SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              WsAvatar(name: v.displayName, size: 40),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Semantics(
                      header: true,
                      child: Text(v.displayName, style: WsText.section(context.adapt(WsColors.n950))),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${org ? 'Organization' : 'Individual'} review · Submitted ${_date(v.submittedAt)}',
                      style: WsText.small(context.adapt(WsColors.n500)),
                    ),
                    const SizedBox(height: 8),
                    WsBadge(_statusLabel(v.status), tone: _statusTone(v.status)),
                  ],
                ),
              ),
              WsIconButton(
                icon: Icons.close,
                tooltip: 'Back to queue',
                onPressed: _busy
                    ? null
                    : () {
                        if (widget.embedded) {
                          widget.onClose?.call();
                        } else {
                          Navigator.pop(context);
                        }
                      },
              ),
            ],
          ),
          const SizedBox(height: WsSpace.x8),
          const WsSectionHeader(title: 'Submitted information'),
          Text(
            'These are provider declarations and uploads. Their presence does not establish authenticity or available funding.',
            style: WsText.small(context.adapt(WsColors.n500)),
          ),
          const SizedBox(height: 12),
          WsList(
            children: [
              for (final (label, value) in info)
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 10,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(label, style: WsText.small(context.adapt(WsColors.n500))),
                      const SizedBox(height: 2),
                      SelectableText(
                        value?.trim().isNotEmpty == true
                            ? value!
                            : 'Not provided',
                        style: WsText.body(context.adapt(WsColors.n900)),
                      ),
                    ],
                  ),
                ),
            ],
          ),
          const SizedBox(height: WsSpace.x8),
          const WsSectionHeader(title: 'Submitted documents'),
          Text(
            'Available files open through a temporary private link. Review their contents before deciding.',
            style: WsText.small(context.adapt(WsColors.n500)),
          ),
          const SizedBox(height: 12),
          WsList(
            children: [
              for (final (label, path) in docs)
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 10,
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(label, style: WsText.rowTitle(context.adapt(WsColors.n900))),
                            if (path == null || path.isEmpty)
                              Text('Not provided', style: WsText.small(context.adapt(WsColors.n500))),
                          ],
                        ),
                      ),
                      if (path != null && path.isNotEmpty)
                        WsButton(
                          label: _opening.contains(path)
                              ? 'Opening…'
                              : 'Open document',
                          icon: Icons.open_in_new_rounded,
                          small: true,
                          busy: _opening.contains(path),
                          onPressed: _busy || _opening.contains(path)
                              ? null
                              : () => _openDocument(label, path),
                        ),
                    ],
                  ),
                ),
            ],
          ),
          const SizedBox(height: WsSpace.x8),
          const WsSectionHeader(title: 'Decision'),
          TextField(
            controller: _note,
            enabled: !_busy && v.isPending,
            minLines: 3,
            maxLines: 6,
            maxLength: 1000,
            style: WsText.body(context.adapt(WsColors.n900)),
            decoration: wsInputDecoration(hint: 'Review note (required)', context: context),
          ),
          const SizedBox(height: 4),
          Text(
            'Required for every decision, 10–1000 characters. Explain the evidence reviewed; the note is sent to the provider.',
            style: WsText.small(context.adapt(WsColors.n500)),
          ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Semantics(
                liveRegion: true,
                child: Text(_error!, style: WsText.body(context.adapt(WsColors.red700))),
              ),
            ),
          if (actor == null || actor.isEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(
                'Sign in again before making a decision.',
                style: WsText.body(context.adapt(WsColors.red700)),
              ),
            ),
          if (!v.isPending)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(
                'This submission has already been reviewed. Decisions are available only for pending submissions.',
                style: WsText.small(context.adapt(WsColors.n500)),
              ),
            ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            alignment: WrapAlignment.end,
            children: [
              WsButton(
                label: 'Request changes',
                busy: _deciding == 'changes_requested',
                onPressed: canDecide ? () => _decide('changes_requested') : null,
              ),
              WsButton(
                label: 'Reject',
                variant: WsButtonVariant.danger,
                busy: _deciding == 'rejected',
                onPressed: canDecide ? () => _decide('rejected') : null,
              ),
              WsButton.primary(
                label: 'Approve',
                busy: _deciding == 'approved',
                onPressed: canDecide ? () => _decide('approved') : null,
              ),
            ],
          ),
        ],
      ),
    );
    return PopScope(
      canPop: !_busy,
      child: FocusTraversalGroup(
        policy: WidgetOrderTraversalPolicy(),
        child: widget.embedded
            ? Container(
                key: const ValueKey('provider-review-pane'),
                decoration: wsPanel(context: context),
                clipBehavior: Clip.antiAlias,
                child: content,
              )
            : Dialog.fullscreen(
                backgroundColor: context.adapt(Colors.white),
                child: SafeArea(child: content),
              ),
      ),
    );
  }
}
