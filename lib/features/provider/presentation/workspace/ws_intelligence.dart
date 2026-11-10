// lib/features/provider/presentation/workspace/ws_intelligence.dart
//
// Provider "Intelligence" tab (owner request, November 10, 2026): help with
// listings, plain-language explanations of the workspace numbers, and
// organizing the applicant list on request ("show my newest applicants").
//
// Organize requests are read on this device first (parseApplicantCommand) and
// applied to the Applications tab; only requests it can't read go to the AI.
// The AI receives the sentence, program titles and totals, never applicant
// records, and it never ranks, scores or chooses applicants.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:scholaris/shared/theme/scholaris_colors.dart';

import '../../../applications/models/application.dart';
import '../../../applications/providers/applications_provider.dart';
import '../../intelligence/applicant_view.dart';
import '../../intelligence/intelligence_service.dart';
import '../../providers/provider_scholarships_provider.dart';
import 'ws_components.dart';
import 'ws_tokens.dart';

class IntelligenceMessage {
  const IntelligenceMessage.user(this.text) : fromUser = true, view = null;
  const IntelligenceMessage.assistant(this.text, {this.view})
    : fromUser = false;

  final bool fromUser;
  final String text;

  /// Set when the answer organized the applicant list, so it can be reopened.
  final ApplicantView? view;
}

class IntelligenceConversation extends Notifier<List<IntelligenceMessage>> {
  @override
  List<IntelligenceMessage> build() => const [];

  void add(IntelligenceMessage m) => state = [...state, m];
  void clear() => state = const [];
}

/// Kept while the workspace is open, so switching tabs keeps the conversation.
final intelligenceConversationProvider =
    NotifierProvider<IntelligenceConversation, List<IntelligenceMessage>>(
      IntelligenceConversation.new,
    );

const _kSuggestions = [
  'Show my newest applicants',
  'Show applicants waiting for review',
  'Write a description for a STEM scholarship',
  'Explain my application numbers',
];

class WsIntelligencePage extends ConsumerStatefulWidget {
  const WsIntelligencePage({
    super.key,
    required this.organization,
    required this.onOrganize,
  });

  final bool organization;
  final ValueChanged<ApplicantView> onOrganize;

  @override
  ConsumerState<WsIntelligencePage> createState() =>
      _WsIntelligencePageState();
}

class _WsIntelligencePageState extends ConsumerState<WsIntelligencePage> {
  final _input = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  List<IntelligenceProgram> _programs() => [
    for (final s
        in ref.read(providerScholarshipsProvider).valueOrNull ?? const [])
      (id: s.id, title: s.title),
  ];

  IntelligenceStats _stats() {
    final apps = (ref.read(incomingApplicationsProvider).valueOrNull ??
            const <Application>[])
        .where((a) => a.status != ApplicationStatus.draft)
        .toList();
    int count(bool Function(Application) test) => apps.where(test).length;
    final scholarships =
        ref.read(providerScholarshipsProvider).valueOrNull ?? const [];
    return IntelligenceStats(
      total: apps.length,
      waiting: count((a) => a.status == ApplicationStatus.submitted),
      decision: count((a) => a.status == ApplicationStatus.underReview),
      approved: count(
        (a) =>
            a.status == ApplicationStatus.approved ||
            a.status == ApplicationStatus.awarded,
      ),
      notSelected: count(
        (a) =>
            a.status == ApplicationStatus.rejected ||
            a.status == ApplicationStatus.withdrawn,
      ),
      programs: [
        for (final s in scholarships)
          (
            title: s.title,
            open: s.isActive,
            applications: count((a) => a.scholarshipId == s.id),
          ),
      ],
    );
  }

  void _organize(ApplicantView view, {String? note}) {
    final conversation = ref.read(intelligenceConversationProvider.notifier);
    final text = note == null || note.isEmpty
        ? view.describe()
        : '$note\n${view.describe()}';
    conversation.add(IntelligenceMessage.assistant(text, view: view));
    widget.onOrganize(view);
  }

  Future<void> _send([String? preset]) async {
    final text = (preset ?? _input.text).trim();
    if (text.isEmpty || _busy) return;
    final conversation = ref.read(intelligenceConversationProvider.notifier);
    _input.clear();
    conversation.add(IntelligenceMessage.user(text));

    final programs = _programs();
    final local = parseApplicantCommand(text, programs);
    if (local != null) {
      _organize(local);
      return;
    }

    setState(() => _busy = true);
    final reply = await ref
        .read(intelligenceServiceProvider)
        .ask(
          message: text,
          organization: widget.organization,
          stats: _stats(),
          programs: programs,
        );
    if (!mounted) return;
    setState(() => _busy = false);
    switch (reply) {
      case IntelligenceOrganize(:final view, :final note):
        _organize(view, note: note);
      case IntelligenceAnswer(:final text):
        conversation.add(IntelligenceMessage.assistant(text));
      case IntelligenceUnavailable(:final message):
        conversation.add(IntelligenceMessage.assistant(message));
    }
  }

  @override
  Widget build(BuildContext context) {
    final messages = ref.watch(intelligenceConversationProvider);
    // Keep the lists loaded so totals and program names are ready to send.
    ref.watch(incomingApplicationsProvider);
    ref.watch(providerScholarshipsProvider);
    return WsPage(
      maxWidth: 820,
      children: [
        WsPageHeader(
          title: 'Intelligence',
          subtitle:
              'Help with your listings, your numbers, and organizing '
              'applicants. Decisions stay with your reviewers.',
          actions: [
            if (messages.isNotEmpty)
              WsButton(
                label: 'New conversation',
                icon: Icons.refresh_rounded,
                small: true,
                onPressed: _busy
                    ? null
                    : () => ref
                          .read(intelligenceConversationProvider.notifier)
                          .clear(),
              ),
          ],
        ),
        const SizedBox(height: WsSpace.x3),
        Text(
          'Only your program names and totals are shared with the AI (Google '
          'Gemini). Applicant names, grades, income and documents are never '
          'sent, and Intelligence never ranks or picks applicants.',
          style: WsText.small(context.adapt(WsColors.n500)),
        ),
        const SizedBox(height: WsSpace.x6),
        if (messages.isEmpty) ...[
          Text('Try asking', style: WsText.label(context.adapt(WsColors.n500))),
          const SizedBox(height: WsSpace.x2),
          Wrap(
            spacing: WsSpace.x2,
            runSpacing: WsSpace.x2,
            children: [
              for (final s in _kSuggestions)
                WsButton(
                  key: ValueKey('intelligence-suggestion-$s'),
                  label: s,
                  small: true,
                  onPressed: _busy ? null : () => _send(s),
                ),
            ],
          ),
          const SizedBox(height: WsSpace.x6),
        ],
        for (final m in messages) ...[
          _MessageBubble(
            message: m,
            onReopen: m.view == null ? null : () => widget.onOrganize(m.view!),
          ),
          const SizedBox(height: WsSpace.x3),
        ],
        if (_busy) ...[
          Row(
            children: [
              SizedBox(
                width: 14,
                height: 14,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: context.adapt(WsColors.brand600),
                ),
              ),
              const SizedBox(width: WsSpace.x2),
              Text(
                'Thinking…',
                style: WsText.small(context.adapt(WsColors.n500)),
              ),
            ],
          ),
          const SizedBox(height: WsSpace.x3),
        ],
        const SizedBox(height: WsSpace.x2),
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(
              child: TextField(
                key: const ValueKey('intelligence-input'),
                controller: _input,
                enabled: !_busy,
                minLines: 1,
                maxLines: 4,
                maxLength: 500,
                textInputAction: TextInputAction.send,
                onSubmitted: (_) => _send(),
                style: WsText.body(context.adapt(WsColors.n900)),
                decoration: wsInputDecoration(
                  hint: 'Ask Intelligence, e.g. "show approved applicants"',
                  context: context,
                ).copyWith(counterText: ''),
              ),
            ),
            const SizedBox(width: WsSpace.x2),
            WsButton.primary(
              key: const ValueKey('intelligence-send'),
              label: 'Send',
              icon: Icons.arrow_upward_rounded,
              busy: _busy,
              onPressed: _busy ? null : _send,
            ),
          ],
        ),
      ],
    );
  }
}

class _MessageBubble extends StatelessWidget {
  const _MessageBubble({required this.message, this.onReopen});

  final IntelligenceMessage message;
  final VoidCallback? onReopen;

  @override
  Widget build(BuildContext context) {
    final user = message.fromUser;
    final bubble = Container(
      padding: const EdgeInsets.symmetric(
        horizontal: WsSpace.x4,
        vertical: WsSpace.x3,
      ),
      decoration: user
          ? BoxDecoration(
              color: context.adapt(WsColors.n100),
              borderRadius: BorderRadius.circular(WsRadius.panel),
            )
          : wsPanel(context: context),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (!user) ...[
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.auto_awesome_outlined,
                  size: 14,
                  color: context.adapt(WsColors.brand600),
                ),
                const SizedBox(width: WsSpace.x1),
                Text(
                  'Intelligence',
                  style: WsText.label(context.adapt(WsColors.n500)),
                ),
              ],
            ),
            const SizedBox(height: WsSpace.x1),
          ],
          SelectableText(
            message.text,
            style: WsText.body(context.adapt(WsColors.n900)),
          ),
          if (onReopen != null) ...[
            const SizedBox(height: WsSpace.x2),
            WsButton(
              label: 'Open applications',
              icon: Icons.inbox_outlined,
              small: true,
              onPressed: onReopen,
            ),
          ],
        ],
      ),
    );
    return Align(
      alignment: user ? Alignment.centerRight : Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 620),
        child: bubble,
      ),
    );
  }
}
