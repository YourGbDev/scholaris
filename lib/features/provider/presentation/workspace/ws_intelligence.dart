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
//
// The companion is the provider's mascot from the shared helpers (Ari for a
// female profile, Ariel otherwise; organizations usually have no gender, so
// Ariel), using the current greeting portraits like the provider Home page.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:scholaris/shared/theme/scholaris_colors.dart';

import '../../../../shared/widgets/mascot_pose_view.dart'
    show getMascotGreetingAssetPath, getMascotName;
import '../../../applications/models/application.dart';
import '../../../applications/providers/applications_provider.dart';
import '../../../profile/providers/profile_setup_provider.dart';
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

/// Starter cards on an empty conversation: the request sent, a hint, an icon.
const _kSuggestions = <({String prompt, String hint, IconData icon})>[
  (
    prompt: 'Show my newest applicants',
    hint: 'Sort the Applications list, newest first',
    icon: Icons.schedule_rounded,
  ),
  (
    prompt: 'Show applicants waiting for review',
    hint: 'Only the ones that still need a look',
    icon: Icons.hourglass_bottom_rounded,
  ),
  (
    prompt: 'Write a description for a STEM scholarship',
    hint: 'A clear listing you can edit',
    icon: Icons.edit_note_rounded,
  ),
  (
    prompt: 'Explain my application numbers',
    hint: 'What your totals are telling you',
    icon: Icons.insights_rounded,
  ),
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
    final gender = ref.watch(currentProfileProvider).valueOrNull?.gender;
    final mascot = getMascotGreetingAssetPath(gender: gender);
    final name = getMascotName(gender: gender);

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
        const SizedBox(height: WsSpace.x6),
        if (messages.isEmpty) ...[
          _Welcome(mascot: mascot, name: name),
          const SizedBox(height: WsSpace.x4),
          _SuggestionGrid(busy: _busy, onPick: _send),
          const SizedBox(height: WsSpace.x6),
        ],
        for (final m in messages) ...[
          _MessageBubble(
            message: m,
            mascot: mascot,
            name: name,
            onReopen: m.view == null ? null : () => widget.onOrganize(m.view!),
          ),
          const SizedBox(height: WsSpace.x4),
        ],
        if (_busy) ...[
          _Thinking(mascot: mascot, name: name),
          const SizedBox(height: WsSpace.x4),
        ],
        _Composer(
          controller: _input,
          busy: _busy,
          name: name,
          onSend: _send,
        ),
        const SizedBox(height: WsSpace.x3),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 1),
              child: Icon(
                Icons.shield_outlined,
                size: 14,
                color: context.adapt(WsColors.n400),
              ),
            ),
            const SizedBox(width: WsSpace.x2),
            Expanded(
              child: Text(
                'Only your program names and totals are shared with the AI '
                'service. Applicant names, grades, income and documents are '
                'never sent, and $name never ranks or picks applicants.',
                style: WsText.small(context.adapt(WsColors.n500)),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// Round crop of the mascot portrait (head and shoulders).
class _MascotAvatar extends StatelessWidget {
  const _MascotAvatar({required this.asset});

  static const double size = 32;
  final String asset;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      color: context.adapt(WsColors.brand50),
      border: Border.all(color: context.adapt(WsColors.brand100)),
    ),
    clipBehavior: Clip.antiAlias,
    child: Image.asset(
      asset,
      fit: BoxFit.cover,
      alignment: const Alignment(0, -0.75),
      excludeFromSemantics: true,
    ),
  );
}

/// Empty-conversation greeting: the provider's companion and what it can do.
class _Welcome extends StatelessWidget {
  const _Welcome({required this.mascot, required this.name});

  final String mascot;
  final String name;

  @override
  Widget build(BuildContext context) {
    final text = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text('Hi, I\'m $name.', style: WsText.section(context.adapt(WsColors.n950))),
        const SizedBox(height: WsSpace.x1),
        Text(
          'I can help write your listings, explain your numbers, and '
          'organize your applicants. Pick a starting point or ask me '
          'anything below.',
          style: WsText.body(context.adapt(WsColors.n600)),
        ),
      ],
    );
    final portrait = Image.asset(
      mascot,
      height: 112,
      fit: BoxFit.contain,
      semanticLabel: '$name, your Scholaris companion',
    );
    return Container(
      key: const ValueKey('intelligence-welcome'),
      padding: const EdgeInsets.fromLTRB(
        WsSpace.x5,
        WsSpace.x4,
        WsSpace.x5,
        0,
      ),
      decoration: wsPanel(context: context),
      clipBehavior: Clip.antiAlias,
      child: LayoutBuilder(
        builder: (context, c) {
          // Narrow screens and large text: portrait above the words.
          if (c.maxWidth < 480) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                text,
                const SizedBox(height: WsSpace.x3),
                Align(alignment: Alignment.bottomRight, child: portrait),
              ],
            );
          }
          return Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(bottom: WsSpace.x5),
                  child: text,
                ),
              ),
              const SizedBox(width: WsSpace.x4),
              portrait,
            ],
          );
        },
      ),
    );
  }
}

class _SuggestionGrid extends StatelessWidget {
  const _SuggestionGrid({required this.busy, required this.onPick});

  final bool busy;
  final Future<void> Function([String?]) onPick;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, c) {
      final columns = c.maxWidth >= 560 ? 2 : 1;
      final width = (c.maxWidth - WsSpace.x3 * (columns - 1)) / columns;
      return Wrap(
        spacing: WsSpace.x3,
        runSpacing: WsSpace.x3,
        children: [
          for (final s in _kSuggestions)
            SizedBox(
              width: width,
              child: _SuggestionCard(
                key: ValueKey('intelligence-suggestion-${s.prompt}'),
                suggestion: s,
                onTap: busy ? null : () => onPick(s.prompt),
              ),
            ),
        ],
      );
    },
  );
}

class _SuggestionCard extends StatefulWidget {
  const _SuggestionCard({super.key, required this.suggestion, this.onTap});

  final ({String prompt, String hint, IconData icon}) suggestion;
  final VoidCallback? onTap;

  @override
  State<_SuggestionCard> createState() => _SuggestionCardState();
}

class _SuggestionCardState extends State<_SuggestionCard> {
  bool _hover = false;
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final s = widget.suggestion;
    final border = context.adapt(_hover ? WsColors.n300 : WsColors.n200);
    return Semantics(
      button: true,
      label: s.prompt,
      child: MouseRegion(
        cursor: widget.onTap == null
            ? SystemMouseCursors.basic
            : SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        child: GestureDetector(
          onTap: widget.onTap,
          onTapDown: (_) => setState(() => _pressed = true),
          onTapUp: (_) => setState(() => _pressed = false),
          onTapCancel: () => setState(() => _pressed = false),
          // Press feedback (emil-design-eng): a subtle 0.97 scale.
          child: AnimatedScale(
            scale: _pressed ? 0.97 : 1,
            duration: const Duration(milliseconds: 140),
            curve: WsMotion.easeOut,
            child: AnimatedContainer(
              // Border darkens instantly on hover, eases back on leave.
              duration: _hover ? Duration.zero : WsMotion.hover,
              curve: WsMotion.hoverCurve,
              padding: const EdgeInsets.all(WsSpace.x4),
              decoration: BoxDecoration(
                color: context.adapt(Colors.white),
                borderRadius: BorderRadius.circular(WsRadius.panel),
                border: Border.all(color: border),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 32,
                    height: 32,
                    decoration: BoxDecoration(
                      color: context.adapt(WsColors.brand50),
                      borderRadius: BorderRadius.circular(WsRadius.control),
                    ),
                    child: Icon(
                      s.icon,
                      size: 17,
                      color: context.adapt(WsColors.brand600),
                    ),
                  ),
                  const SizedBox(width: WsSpace.x3),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          s.prompt,
                          style: WsText.rowTitle(context.adapt(WsColors.n900)),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          s.hint,
                          style: WsText.small(context.adapt(WsColors.n500)),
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
    );
  }
}

class _MessageBubble extends StatelessWidget {
  const _MessageBubble({
    required this.message,
    required this.mascot,
    required this.name,
    this.onReopen,
  });

  final IntelligenceMessage message;
  final String mascot;
  final String name;
  final VoidCallback? onReopen;

  @override
  Widget build(BuildContext context) {
    if (message.fromUser) {
      return Align(
        alignment: Alignment.centerRight,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: Container(
            padding: const EdgeInsets.symmetric(
              horizontal: WsSpace.x4,
              vertical: WsSpace.x3,
            ),
            decoration: BoxDecoration(
              color: context.adapt(WsColors.n100),
              borderRadius: BorderRadius.circular(WsRadius.panel),
            ),
            child: SelectableText(
              message.text,
              style: WsText.body(context.adapt(WsColors.n900)),
            ),
          ),
        ),
      );
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _MascotAvatar(asset: mascot),
        const SizedBox(width: WsSpace.x3),
        Flexible(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 620),
            child: Container(
              padding: const EdgeInsets.symmetric(
                horizontal: WsSpace.x4,
                vertical: WsSpace.x3,
              ),
              decoration: wsPanel(context: context),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(name, style: WsText.label(context.adapt(WsColors.n500))),
                  const SizedBox(height: WsSpace.x1),
                  SelectableText(
                    message.text,
                    style: WsText.body(context.adapt(WsColors.n900)),
                  ),
                  if (onReopen != null) ...[
                    const SizedBox(height: WsSpace.x3),
                    WsButton(
                      label: 'Open applications',
                      icon: Icons.inbox_outlined,
                      small: true,
                      onPressed: onReopen,
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// "Thinking" row: the companion with three softly pulsing dots.
class _Thinking extends StatefulWidget {
  const _Thinking({required this.mascot, required this.name});

  final String mascot;
  final String name;

  @override
  State<_Thinking> createState() => _ThinkingState();
}

class _ThinkingState extends State<_Thinking>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1000),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduce = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (reduce) {
      _pulse.stop();
    } else if (!_pulse.isAnimating) {
      _pulse.repeat();
    }
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dot = context.adapt(WsColors.brand600);
    return Semantics(
      liveRegion: true,
      label: '${widget.name} is thinking',
      child: Row(
        children: [
          _MascotAvatar(asset: widget.mascot),
          const SizedBox(width: WsSpace.x3),
          Container(
            padding: const EdgeInsets.symmetric(
              horizontal: WsSpace.x4,
              vertical: 14,
            ),
            decoration: wsPanel(context: context),
            child: AnimatedBuilder(
              animation: _pulse,
              builder: (context, _) => Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (var i = 0; i < 3; i++) ...[
                    if (i > 0) const SizedBox(width: 5),
                    Opacity(
                      // Each dot peaks a third of a cycle after the last.
                      opacity: 0.3 +
                          0.7 *
                              (1 -
                                  ((_pulse.value - i / 3) % 1.0 * 2 - 1)
                                      .abs()),
                      child: Container(
                        width: 6,
                        height: 6,
                        decoration: BoxDecoration(
                          color: dot,
                          shape: BoxShape.circle,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Rounded message box with the send button inside it.
class _Composer extends StatelessWidget {
  const _Composer({
    required this.controller,
    required this.busy,
    required this.name,
    required this.onSend,
  });

  final TextEditingController controller;
  final bool busy;
  final String name;
  final Future<void> Function([String?]) onSend;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.fromLTRB(WsSpace.x4, 6, 6, 6),
    decoration: BoxDecoration(
      color: context.adapt(Colors.white),
      borderRadius: BorderRadius.circular(14),
      border: Border.all(color: context.adapt(WsColors.n300)),
      boxShadow: kWsControlShadow,
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Expanded(
          child: TextField(
            key: const ValueKey('intelligence-input'),
            controller: controller,
            enabled: !busy,
            minLines: 1,
            maxLines: 5,
            maxLength: 500,
            textInputAction: TextInputAction.send,
            onSubmitted: (_) => onSend(),
            style: WsText.body(context.adapt(WsColors.n900)),
            // The rounded box around the field is the outline; switch off the
            // app-wide field outline and fill so there's no box in a box.
            decoration: InputDecoration(
              isDense: true,
              filled: false,
              border: InputBorder.none,
              enabledBorder: InputBorder.none,
              focusedBorder: InputBorder.none,
              disabledBorder: InputBorder.none,
              counterText: '',
              contentPadding: const EdgeInsets.symmetric(vertical: 10),
              hintText: 'Ask $name, e.g. "show approved applicants"',
              hintStyle: WsText.body(context.adapt(WsColors.n400)),
            ),
          ),
        ),
        const SizedBox(width: WsSpace.x2),
        WsButton.primary(
          key: const ValueKey('intelligence-send'),
          label: 'Send',
          icon: Icons.arrow_upward_rounded,
          busy: busy,
          onPressed: busy ? null : onSend,
        ),
      ],
    ),
  );
}
