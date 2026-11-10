import 'package:scholaris/shared/theme/app_typography.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../shared/theme/app_theme.dart';
import '../../applications/presentation/widgets/document_upload_sheet.dart';
import '../../profile/providers/profile_setup_provider.dart';
import '../../scholarships/models/scholarship.dart';
import '../../scholarships/presentation/scholarship_qr_scanner_screen.dart';
import '../../scholarships/providers/scholarships_provider.dart';
import '../chat/student_chat_service.dart';
import 'home_screen.dart' show homeTabIndexProvider;
import 'student_chat_guide.dart';
import '../../../shared/widgets/mascot_pose_view.dart'
    show getMascotGreetingAssetPath;

class StudentChatScreen extends ConsumerStatefulWidget {
  const StudentChatScreen({super.key});
  @override
  ConsumerState<StudentChatScreen> createState() => _StudentChatScreenState();
}

class _StudentChatScreenState extends ConsumerState<StudentChatScreen> {
  String? _dismissedUser;
  String? _replayUser;
  final _draft = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    _draft.dispose();
    super.dispose();
  }

  /// Sends the draft with the student's matching listings (public data only;
  /// see student_chat_service.dart) and adds the companion's answer.
  Future<void> _send(String companion) async {
    final question = _draft.text.trim();
    if (question.isEmpty || _busy) return;
    final conversation = ref.read(studentChatConversationProvider.notifier);
    final history = ref.read(studentChatConversationProvider);
    conversation.add(ChatTurn.student(question));
    _draft.clear();
    setState(() => _busy = true);

    final matches = ref.read(matchesProvider).valueOrNull ?? const [];
    final all = ref.read(scholarshipsProvider).valueOrNull ?? const [];
    final matchIds = {for (final s in matches) s.id};
    final listings = [
      for (final s in chatListingsFor(question, matches: matches, all: all))
        chatListingJson(s, match: matchIds.contains(s.id)),
    ];
    final reply = await ref
        .read(studentChatServiceProvider)
        .ask(
          question: question,
          companion: companion,
          history: history,
          listings: listings,
        );
    if (!mounted) return;
    setState(() => _busy = false);
    conversation.add(switch (reply) {
      ChatAnswer(:final text, :final listingIds) => ChatTurn.companion(
        text,
        listingIds: listingIds,
      ),
      ChatUnavailable(:final message) => ChatTurn.companion(message),
    });
  }

  void _finish(String user) => setState(() {
    _dismissedUser = user;
    _replayUser = null;
  });

  @override
  Widget build(BuildContext context) {
    ref.listen(currentProfileProvider, (previous, next) {
      if (previous?.valueOrNull?.id != next.valueOrNull?.id) {
        _draft.clear();
        ref.read(studentChatConversationProvider.notifier).clear();
      }
    });
    final profile = ref.watch(currentProfileProvider).valueOrNull;
    final turns = ref.watch(studentChatConversationProvider);
    // Keep listings loaded so a question can be sent with them right away.
    ref.watch(matchesProvider);
    final allListings = {
      for (final s in ref.watch(scholarshipsProvider).valueOrNull ??
          const <Scholarship>[])
        s.id: s,
    };
    final companion = chatCompanionName(profile?.gender);
    final user = profile?.id;
    final guide =
        user != null && (_replayUser == user || _dismissedUser != user);
    final name = profile?.fullName.trim() ?? '';
    final first = name.isEmpty ? 'there' : name.split(RegExp(r'\s+')).first;
    return Scaffold(
      backgroundColor: context.colors.canvas,
      appBar: AppBar(
        backgroundColor: context.colors.canvas,
        surfaceTintColor: Colors.transparent,
        leading: IconButton(
          tooltip: 'Back',
          icon: Icon(Icons.arrow_back_rounded, color: context.colors.brand),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: Text(
          guide ? 'Chat guide' : 'Chat',
          style: AppTypography.style(
            AppTextRole.screenTitle,
            fontSize: 20,
            color: context.colors.onSurface,
            height: 1.4,
            letterSpacing: 0,
          ),
        ),
        actions: [
          if (!guide && user != null)
            IconButton(
              tooltip: 'Chat help',
              icon: Icon(Icons.help_outline_rounded, color: context.colors.brand),
              onPressed: () {
                FocusScope.of(context).unfocus();
                setState(() => _replayUser = user);
              },
            ),
          const SizedBox(width: 8),
        ],
      ),
      body: SafeArea(
        top: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 680),
            child:
                profile == null && ref.watch(currentProfileProvider).isLoading
                ? const Center(child: CircularProgressIndicator())
                : guide
                ? StudentChatGuide(
                    key: ValueKey(user),
                    gender: profile?.gender,
                    onFinish: () => _finish(user),
                  )
                : LayoutBuilder(
                    builder: (context, constraints) {
                      final keyboard =
                          MediaQuery.viewInsetsOf(context).bottom > 0;
                      return SingleChildScrollView(
                        reverse: true,
                        child: ConstrainedBox(
                          constraints: BoxConstraints(
                            minHeight: constraints.maxHeight,
                          ),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              if (!keyboard && turns.isEmpty)
                                Padding(
                                  padding: const EdgeInsets.fromLTRB(
                                    24,
                                    24,
                                    24,
                                    24,
                                  ),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          ChatCompanionArtwork(
                                            gender: profile?.gender,
                                            size: 56,
                                          ),
                                          const SizedBox(width: 12),
                                          Expanded(
                                            child: Text(
                                              chatCompanionName(
                                                profile?.gender,
                                              ),
                                              style: AppTypography.style(
                                                AppTextRole.cardTitle,
                                                fontSize: 17,
                                                color: context.colors.onSurface,
                                                height: 1.4,
                                                letterSpacing: 0,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 12),
                                      Text(
                                        'Hi, $first!',
                                        style: AppTypography.style(
                                          AppTextRole.screenTitle,
                                          fontSize: 20,
                                          height: 1.2,
                                          color: context.colors.onSurface,
                                          letterSpacing: 0,
                                        ),
                                      ),
                                      const SizedBox(height: 12),
                                      Text(
                                        'Ask me about scholarships, deadlines, or the documents you need. You can also use the tools below.',
                                        style: AppTypography.style(
                                          AppTextRole.body,
                                          fontSize: 14,
                                          height: 1.5,
                                          color: context.colors.textSecondary,
                                          letterSpacing: 0,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              if (turns.isNotEmpty || _busy)
                                Padding(
                                  padding: const EdgeInsets.fromLTRB(
                                    16,
                                    16,
                                    16,
                                    4,
                                  ),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      for (final t in turns) ...[
                                        _ChatBubble(
                                          turn: t,
                                          gender: profile?.gender,
                                          companion: companion,
                                          listings: allListings,
                                        ),
                                        const SizedBox(height: 12),
                                      ],
                                      if (_busy)
                                        _ChatThinking(
                                          gender: profile?.gender,
                                          companion: companion,
                                        ),
                                    ],
                                  ),
                                ),
                              Padding(
                                padding: const EdgeInsets.fromLTRB(
                                  16,
                                  8,
                                  16,
                                  12,
                                ),
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    Wrap(
                                      spacing: 8,
                                      runSpacing: 8,
                                      children: [
                                        _tool(
                                          Icons.qr_code_scanner_rounded,
                                          'Scan QR',
                                          () {
                                            FocusScope.of(context).unfocus();
                                            ScholarshipQrScannerScreen.show(
                                              context,
                                            );
                                          },
                                        ),
                                        _tool(
                                          Icons.upload_file_outlined,
                                          'Upload document',
                                          () {
                                            FocusScope.of(context).unfocus();
                                            showDocumentUploadSheet(context);
                                          },
                                        ),
                                        _tool(
                                          Icons.search_rounded,
                                          'Find scholarships',
                                          () {
                                            FocusScope.of(context).unfocus();
                                            ref
                                                .read(
                                                  homeTabIndexProvider.notifier,
                                                )
                                                .selectTab(1);
                                            context.go('/home');
                                          },
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 12),
                                    DecoratedBox(
                                      decoration: BoxDecoration(
                                        color: context.adapt(Colors.white),
                                        borderRadius: BorderRadius.circular(24),
                                        border: Border.all(
                                          color: context.colors.divider,
                                        ),
                                      ),
                                      child: Padding(
                                        padding: const EdgeInsets.fromLTRB(
                                          16,
                                          8,
                                          4,
                                          8,
                                        ),
                                        child: Row(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.end,
                                          children: [
                                            Expanded(
                                              child: TextField(
                                                key: const ValueKey(
                                                  'student-chat-input',
                                                ),
                                                controller: _draft,
                                                enabled: !_busy,
                                                maxLength: 500,
                                                minLines: 1,
                                                maxLines: keyboard ? 2 : 4,
                                                style: AppTypography.style(
                                                  AppTextRole.input,
                                                  fontSize: 14,
                                                  height: 1.4,
                                                  color: context.colors.onSurface,
                                                  letterSpacing: 0,
                                                ),
                                                cursorColor: context.colors.brand,
                                                textCapitalization:
                                                    TextCapitalization
                                                        .sentences,
                                                decoration: InputDecoration(
                                                  hintText: 'Write a scholarship question…',
                                                  hintStyle:
                                                      AppTypography.style(
                                                        AppTextRole.placeholder,
                                                        fontSize: 14,
                                                        height: 1.4,
                                                        color: context.colors.textSupporting,
                                                        letterSpacing: 0,
                                                      ),
                                                  border: InputBorder.none,
                                                  enabledBorder:
                                                      InputBorder.none,
                                                  focusedBorder:
                                                      InputBorder.none,
                                                  disabledBorder:
                                                      InputBorder.none,
                                                  counterText: '',
                                                  filled: false,
                                                  contentPadding:
                                                      const EdgeInsets.symmetric(
                                                        vertical: 8,
                                                      ),
                                                ),
                                              ),
                                            ),
                                            IconButton(
                                              key: const ValueKey(
                                                'student-chat-send',
                                              ),
                                              tooltip: 'Send',
                                              onPressed: _busy
                                                  ? null
                                                  : () => _send(companion),
                                              color: context.colors.brand,
                                              disabledColor: context.adapt(kOutline),
                                              icon: Icon(
                                                Icons.arrow_upward_rounded,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                    const SizedBox(height: 12),
                                    Text(
                                      'Check the listing before you apply. Please don\'t share personal details like your income or ID.',
                                      textAlign: TextAlign.center,
                                      style: AppTypography.style(
                                        AppTextRole.caption,
                                        fontSize: 12,
                                        height: 1.4,
                                        color: context.colors.textSupporting,
                                        letterSpacing: 0,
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
                  ),
          ),
        ),
      ),
    );
  }

  Widget _tool(IconData icon, String label, VoidCallback onPressed) =>
      OutlinedButton.icon(
        onPressed: onPressed,
        icon: Icon(icon, size: 18, color: context.colors.brand),
        label: Text(
          label,
          style: AppTypography.style(
            AppTextRole.button,
            fontSize: 13,
            color: context.colors.onSurface,
            height: 1.4,
            letterSpacing: 0,
          ),
        ),
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(44, 44),
          side: BorderSide(color: context.colors.divider),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        ),
      );
}

/// Round crop of the chat companion's greeting portrait (the opposite
/// companion, per the chat rule in student_chat_guide.dart).
class _CompanionAvatar extends StatelessWidget {
  const _CompanionAvatar({required this.companion});
  final String companion;

  @override
  Widget build(BuildContext context) => Container(
    width: 34,
    height: 34,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      color: context.colors.brandSoft,
      border: Border.all(color: context.colors.divider),
    ),
    clipBehavior: Clip.antiAlias,
    child: Image.asset(
      getMascotGreetingAssetPath(
        gender: companion == 'Ari' ? 'female' : 'male',
      ),
      fit: BoxFit.cover,
      alignment: const Alignment(0, -0.75),
      excludeFromSemantics: true,
    ),
  );
}

class _ChatBubble extends StatelessWidget {
  const _ChatBubble({
    required this.turn,
    required this.gender,
    required this.companion,
    required this.listings,
  });

  final ChatTurn turn;
  final String? gender;
  final String companion;
  final Map<String, Scholarship> listings;

  @override
  Widget build(BuildContext context) {
    final body = AppTypography.style(
      AppTextRole.body,
      fontSize: 14,
      height: 1.5,
      color: context.colors.onSurface,
      letterSpacing: 0,
    );
    if (turn.fromStudent) {
      return Align(
        alignment: Alignment.centerRight,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: context.colors.brandSoft,
              borderRadius: BorderRadius.circular(18),
            ),
            child: SelectableText(
              turn.text,
              style: body.copyWith(color: context.colors.brandSoftInk),
            ),
          ),
        ),
      );
    }
    final linked = [
      for (final id in turn.listingIds)
        if (listings[id] != null) listings[id]!,
    ];
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _CompanionAvatar(companion: companion),
        const SizedBox(width: 10),
        Flexible(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: context.adapt(Colors.white),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: context.colors.divider),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  companion,
                  style: AppTypography.style(
                    AppTextRole.label,
                    fontSize: 12,
                    height: 1.3,
                    color: context.colors.textSupporting,
                    letterSpacing: 0,
                  ),
                ),
                const SizedBox(height: 4),
                SelectableText(turn.text, style: body),
                for (final s in linked) ...[
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    onPressed: () => context.push('/scholarship/${s.id}'),
                    icon: Icon(
                      Icons.open_in_new_rounded,
                      size: 16,
                      color: context.colors.brand,
                    ),
                    label: Text(
                      s.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.style(
                        AppTextRole.button,
                        fontSize: 13,
                        height: 1.3,
                        color: context.colors.onSurface,
                        letterSpacing: 0,
                      ),
                    ),
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(44, 44),
                      alignment: Alignment.centerLeft,
                      side: BorderSide(color: context.colors.divider),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _ChatThinking extends StatelessWidget {
  const _ChatThinking({required this.gender, required this.companion});
  final String? gender;
  final String companion;

  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    label: '$companion is thinking',
    child: Row(
      children: [
        _CompanionAvatar(companion: companion),
        const SizedBox(width: 10),
        SizedBox(
          width: 16,
          height: 16,
          child: CircularProgressIndicator(
            strokeWidth: 2,
            color: context.colors.brand,
          ),
        ),
        const SizedBox(width: 8),
        Flexible(
          child: Text(
            '$companion is thinking…',
            style: AppTypography.style(
              AppTextRole.caption,
              fontSize: 13,
              height: 1.4,
              color: context.colors.textSupporting,
              letterSpacing: 0,
            ),
          ),
        ),
      ],
    ),
  );
}
