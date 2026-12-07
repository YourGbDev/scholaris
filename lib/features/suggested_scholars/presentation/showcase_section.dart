// lib/features/suggested_scholars/presentation/showcase_section.dart
//
// Calm, neutral rendering of a student's optional showcase (bio, portfolio
// links, projects/achievements/organizations). Shared by the applicant review
// drawer and the Suggested Scholars sheet. Nothing here scores or ranks: it
// is optional context only, and callers render nothing when it is empty.

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../profile/models/portfolio.dart';
import '../../provider/presentation/workspace/ws_components.dart';
import '../../provider/presentation/workspace/ws_tokens.dart';
import '../../../shared/theme/scholaris_colors.dart';

/// Fairness note shown wherever a showcase is displayed to a sponsor.
const String kShowcaseFairnessNote =
    "Optional context — evaluate applicants against your program's published criteria.";

/// Opens [url] in the external browser, only when it is a well-formed
/// `https://` link. Returns whether it launched.
Future<bool> openShowcaseLink(String url) async {
  final uri = Uri.tryParse(url.trim());
  if (uri == null || uri.scheme != 'https' || uri.host.isEmpty) return false;
  try {
    return await launchUrl(uri, mode: LaunchMode.externalApplication);
  } catch (_) {
    return false;
  }
}

String showcaseTypeLabel(ShowcaseItemType type) => switch (type) {
  ShowcaseItemType.project => 'Project',
  ShowcaseItemType.achievement => 'Achievement',
  ShowcaseItemType.organization => 'Organization',
};

IconData _typeIcon(ShowcaseItemType type) => switch (type) {
  ShowcaseItemType.project => Icons.code_rounded,
  ShowcaseItemType.achievement => Icons.workspace_premium_outlined,
  ShowcaseItemType.organization => Icons.groups_outlined,
};

/// Bio, link chips and showcase rows. [compact] drops the fairness note
/// (the sheet shows it once at the top instead of per scholar).
class ShowcaseContent extends StatelessWidget {
  const ShowcaseContent({
    super.key,
    this.bio,
    this.links = const [],
    this.items = const [],
  });

  final String? bio;
  final List<PortfolioLink> links;
  final List<ShowcaseItem> items;

  bool get isEmpty =>
      (bio?.trim().isEmpty ?? true) && links.isEmpty && items.isEmpty;

  Future<void> _open(BuildContext context, String url) async {
    final messenger = ScaffoldMessenger.maybeOf(context);
    if (!await openShowcaseLink(url)) {
      messenger?.showSnackBar(
        const SnackBar(content: Text('Could not open this link.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    if (isEmpty) return const SizedBox.shrink();
    final trimmedBio = bio?.trim() ?? '';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (trimmedBio.isNotEmpty)
          Text(trimmedBio, style: WsText.body(context.adapt(WsColors.n700))),
        if (links.isNotEmpty) ...[
          if (trimmedBio.isNotEmpty) const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final link in links)
                _LinkChip(
                  label: link.label.trim().isEmpty ? link.url : link.label,
                  onTap: () => _open(context, link.url),
                ),
            ],
          ),
        ],
        if (items.isNotEmpty) ...[
          if (trimmedBio.isNotEmpty || links.isNotEmpty)
            const SizedBox(height: 12),
          for (var i = 0; i < items.length; i++) ...[
            if (i > 0)
              Divider(
                height: 16,
                thickness: 1,
                color: context.adapt(WsColors.n100),
              ),
            _ItemRow(
              item: items[i],
              onOpen: items[i].url == null
                  ? null
                  : () => _open(context, items[i].url!),
            ),
          ],
        ],
      ],
    );
  }
}

class _LinkChip extends StatelessWidget {
  const _LinkChip({required this.label, required this.onTap});
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: 'Open $label',
    excludeSemantics: true,
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(WsRadius.pill),
      mouseCursor: SystemMouseCursors.click,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 32),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            color: context.adapt(Colors.white),
            borderRadius: BorderRadius.circular(WsRadius.pill),
            border: Border.all(color: context.adapt(WsColors.n200)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.open_in_new_rounded,
                size: 14,
                color: context.adapt(WsColors.n500),
              ),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: WsText.label(context.adapt(WsColors.n700)),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class _ItemRow extends StatelessWidget {
  const _ItemRow({required this.item, this.onOpen});
  final ShowcaseItem item;
  final VoidCallback? onOpen;

  @override
  Widget build(BuildContext context) {
    final meta = [
      showcaseTypeLabel(item.type),
      if (item.period?.trim().isNotEmpty ?? false) item.period!.trim(),
    ].join(' · ');
    final subtitle = item.subtitle?.trim() ?? '';
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 2),
          child: Icon(
            _typeIcon(item.type),
            size: 16,
            color: context.adapt(WsColors.n400),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                item.title,
                style: WsText.rowTitle(context.adapt(WsColors.n900)),
              ),
              if (subtitle.isNotEmpty)
                Text(
                  subtitle,
                  style: WsText.small(context.adapt(WsColors.n600)),
                ),
              Text(meta, style: WsText.small(context.adapt(WsColors.n400))),
            ],
          ),
        ),
        if (onOpen != null)
          WsIconButton(
            icon: Icons.open_in_new_rounded,
            tooltip: 'Open link for ${item.title}',
            onPressed: onOpen,
          ),
      ],
    );
  }
}

/// The "Academic showcase (optional)" panel used in the review drawer.
/// Renders nothing when the applicant has no showcase.
class ApplicantShowcaseSection extends StatelessWidget {
  const ApplicantShowcaseSection({
    super.key,
    this.bio,
    this.links = const [],
    this.items = const [],
  });

  final String? bio;
  final List<PortfolioLink> links;
  final List<ShowcaseItem> items;

  @override
  Widget build(BuildContext context) {
    final content = ShowcaseContent(bio: bio, links: links, items: items);
    if (content.isEmpty) return const SizedBox.shrink();
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: context.adapt(WsColors.n50),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: context.adapt(WsColors.n200)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            header: true,
            child: Text(
              'Academic showcase (optional)',
              style: WsText.section(context.adapt(WsColors.n950)),
            ),
          ),
          const SizedBox(height: 14),
          content,
          const SizedBox(height: 14),
          Text(
            kShowcaseFairnessNote,
            style: WsText.small(context.adapt(WsColors.n500)),
          ),
        ],
      ),
    );
  }
}
