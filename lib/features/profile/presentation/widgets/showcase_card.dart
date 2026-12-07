// Optional academic showcase on the student Profile tab: a short aspiration,
// https portfolio links, and projects/achievements/organizations. Entirely
// optional: an empty showcase never lowers profile completeness. Validation
// reuses [PortfolioValidator] (mirrors migration 0053); the database stays
// authoritative.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:scholaris/shared/theme/app_theme.dart';
import 'package:scholaris/shared/theme/app_typography.dart';

import '../../models/portfolio.dart';
import '../../models/portfolio_validator.dart';
import '../../models/student_profile.dart';
import '../../providers/profile_setup_provider.dart';
import '../../repositories/profile_repository.dart';

const _validator = PortfolioValidator();

String _typeLabel(ShowcaseItemType type) => switch (type) {
  ShowcaseItemType.project => 'Project',
  ShowcaseItemType.achievement => 'Achievement',
  ShowcaseItemType.organization => 'Organization',
};

IconData _typeIcon(ShowcaseItemType type) => switch (type) {
  ShowcaseItemType.project => Icons.code_rounded,
  ShowcaseItemType.achievement => Icons.emoji_events_outlined,
  ShowcaseItemType.organization => Icons.groups_2_outlined,
};

Future<void> _openLink(BuildContext context, String url) async {
  final messenger = ScaffoldMessenger.of(context);
  final ok =
      _validator.isSafeHttpsUrl(url) &&
      await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
  if (!ok) {
    messenger.showSnackBar(const SnackBar(content: Text('Could not open link.')));
  }
}

TextStyle _body(ScholarisColors colors, {bool strong = false}) =>
    AppTypography.style(
      strong ? AppTextRole.bodyEmphasis : AppTextRole.body,
      fontSize: 13,
      color: strong ? colors.onSurface : colors.textSupporting,
      height: 1.45,
      letterSpacing: 0,
    );

class ShowcaseCard extends ConsumerWidget {
  const ShowcaseCard({super.key, required this.profile});

  final StudentProfile profile;

  bool get _isEmpty =>
      (profile.bio ?? '').trim().isEmpty &&
      profile.portfolioLinks.isEmpty &&
      profile.showcaseItems.isEmpty;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.colors;
    final bio = (profile.bio ?? '').trim();
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: colors.cardDecoration,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.auto_awesome_outlined, size: 20, color: colors.textSecondary),
              const SizedBox(width: 10),
              Expanded(
                child: Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      'Academic showcase',
                      style: AppTypography.style(
                        AppTextRole.cardTitle,
                        fontSize: 15,
                        color: colors.onSurface,
                        height: 1.4,
                        letterSpacing: 0,
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                      decoration: BoxDecoration(
                        color: colors.surfaceSubtle,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.fromBorderSide(colors.hairline),
                      ),
                      child: Text(
                        'Optional',
                        style: AppTypography.style(
                          AppTextRole.badge,
                          fontSize: 11,
                          color: colors.textSupporting,
                          height: 1.25,
                          letterSpacing: 0,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (_isEmpty)
            Text(
              'Share what you are working toward, your projects, or links to '
              'your work. This is optional and does not affect your matches or '
              'profile completeness.',
              style: _body(colors),
            )
          else ...[
            if (bio.isNotEmpty) Text(bio, style: _body(colors, strong: true)),
            if (profile.portfolioLinks.isNotEmpty) ...[
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final link in profile.portfolioLinks)
                    _LinkChip(
                      label: link.label,
                      onTap: () => _openLink(context, link.url),
                    ),
                ],
              ),
            ],
            if (profile.showcaseItems.isNotEmpty) ...[
              const SizedBox(height: 12),
              for (final item in profile.showcaseItems) _ItemRow(item: item),
            ],
          ],
          const SizedBox(height: 12),
          Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton(
              style: OutlinedButton.styleFrom(
                minimumSize: const Size(44, 44),
                foregroundColor: colors.brand,
                side: BorderSide(color: colors.divider, width: 1.2),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              onPressed: () => showShowcaseEditor(context, profile),
              child: Text(
                _isEmpty ? 'Add showcase' : 'Edit showcase',
                style: AppTypography.style(
                  AppTextRole.button,
                  fontSize: 13,
                  height: 1.25,
                  letterSpacing: 0,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _LinkChip extends StatelessWidget {
  const _LinkChip({required this.label, required this.onTap});
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Semantics(
      link: true,
      label: '$label link',
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          constraints: const BoxConstraints(minHeight: 44, maxWidth: 240),
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            color: colors.surfaceSubtle,
            borderRadius: BorderRadius.circular(12),
            border: Border.fromBorderSide(colors.hairline),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.link_rounded, size: 16, color: colors.textSecondary),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.style(
                    AppTextRole.label,
                    fontSize: 13,
                    color: colors.onSurface,
                    height: 1.25,
                    letterSpacing: 0,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ItemRow extends StatelessWidget {
  const _ItemRow({required this.item});
  final ShowcaseItem item;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final meta = [
      _typeLabel(item.type),
      if ((item.period ?? '').trim().isNotEmpty) item.period!.trim(),
    ].join(' · ');
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(_typeIcon(item.type), size: 18, color: colors.textSecondary),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.title,
                  style: AppTypography.style(
                    AppTextRole.bodyEmphasis,
                    fontSize: 13.5,
                    color: colors.onSurface,
                    height: 1.3,
                    letterSpacing: 0,
                  ),
                ),
                Text(meta, style: _body(colors)),
                if ((item.subtitle ?? '').trim().isNotEmpty)
                  Text(item.subtitle!.trim(), style: _body(colors)),
              ],
            ),
          ),
          if (item.url != null)
            IconButton(
              constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
              tooltip: 'Open link for ${item.title}',
              icon: Icon(Icons.open_in_new_rounded, size: 18, color: colors.brand),
              onPressed: () => _openLink(context, item.url!),
            ),
        ],
      ),
    );
  }
}

Future<void> showShowcaseEditor(BuildContext context, StudentProfile profile) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    useSafeArea: true,
    backgroundColor: context.colors.surface,
    builder: (_) => ShowcaseEditor(profile: profile),
  );
}

class _LinkDraft {
  _LinkDraft(PortfolioLink? link)
    : label = TextEditingController(text: link?.label ?? ''),
      url = TextEditingController(text: link?.url ?? '');
  final TextEditingController label;
  final TextEditingController url;
  PortfolioLink get value => PortfolioLink(label: label.text, url: url.text);
  void dispose() {
    label.dispose();
    url.dispose();
  }
}

class _ItemDraft {
  _ItemDraft(ShowcaseItem? item)
    : type = item?.type ?? ShowcaseItemType.project,
      title = TextEditingController(text: item?.title ?? ''),
      subtitle = TextEditingController(text: item?.subtitle ?? ''),
      period = TextEditingController(text: item?.period ?? ''),
      url = TextEditingController(text: item?.url ?? '');
  ShowcaseItemType type;
  final TextEditingController title;
  final TextEditingController subtitle;
  final TextEditingController period;
  final TextEditingController url;
  ShowcaseItem get value => ShowcaseItem(
    type: type,
    title: title.text,
    subtitle: subtitle.text,
    period: period.text,
    url: url.text.trim().isEmpty ? null : url.text,
  );
  void dispose() {
    title.dispose();
    subtitle.dispose();
    period.dispose();
    url.dispose();
  }
}

typedef _Deco = InputDecoration Function(String label, {String? error, String? helper});

class ShowcaseEditor extends ConsumerStatefulWidget {
  const ShowcaseEditor({super.key, required this.profile});
  final StudentProfile profile;

  @override
  ConsumerState<ShowcaseEditor> createState() => _ShowcaseEditorState();
}

class _ShowcaseEditorState extends ConsumerState<ShowcaseEditor> {
  late final TextEditingController _bio;
  late final List<_LinkDraft> _links;
  late final List<_ItemDraft> _items;
  bool _submitted = false;
  bool _saving = false;
  String? _saveError;

  @override
  void initState() {
    super.initState();
    _bio = TextEditingController(text: widget.profile.bio ?? '');
    _links = [for (final l in widget.profile.portfolioLinks) _LinkDraft(l)];
    _items = [for (final i in widget.profile.showcaseItems) _ItemDraft(i)];
  }

  @override
  void dispose() {
    _bio.dispose();
    for (final l in _links) {
      l.dispose();
    }
    for (final i in _items) {
      i.dispose();
    }
    super.dispose();
  }

  ShowcaseErrors _errors() => _validator.validate(
    bio: _bio.text,
    links: [for (final l in _links) l.value],
    items: [for (final i in _items) i.value],
  );

  /// Errors on a pristine empty row wait for the first save attempt.
  String? _show(String? error, TextEditingController c) =>
      error != null && (_submitted || c.text.isNotEmpty) ? error : null;

  Future<void> _save() async {
    setState(() {
      _submitted = true;
      _saveError = null;
    });
    if (!_errors().isValid) return;
    setState(() => _saving = true);
    try {
      await ref.read(profileRepositoryProvider).saveShowcase(
        bio: _bio.text,
        links: [for (final l in _links) l.value],
        items: [for (final i in _items) i.value],
      );
      ref.invalidate(currentProfileProvider);
      if (mounted) Navigator.of(context).pop();
    } on ShowcaseValidationException catch (e) {
      if (mounted) setState(() => _saveError = e.toString());
    } catch (_) {
      if (mounted) {
        setState(() => _saveError = 'Could not save your showcase. Please retry.');
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final errors = _errors();
    final bottom = MediaQuery.of(context).viewInsets.bottom;
    InputDecoration deco(String label, {String? error, String? helper}) =>
        InputDecoration(
          labelText: label,
          errorText: error,
          errorMaxLines: 3,
          helperText: helper,
          helperMaxLines: 2,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
        );
    final sectionStyle = AppTypography.style(
      AppTextRole.sectionTitle,
      fontSize: 15,
      color: colors.onSurface,
      height: 1.3,
      letterSpacing: 0,
    );

    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(20, 4, 20, 20 + bottom),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Edit showcase',
            style: AppTypography.style(
              AppTextRole.screenTitle,
              fontSize: 20,
              color: colors.onSurface,
              height: 1.25,
            ),
          ),
          const SizedBox(height: 4),
          Text('Everything here is optional. Leave anything blank.', style: _body(colors)),
          const SizedBox(height: 16),
          TextField(
            controller: _bio,
            maxLines: 4,
            minLines: 2,
            onChanged: (_) => setState(() {}),
            decoration: deco(
              'Short aspiration or bio',
              error: errors.bio,
              helper: '${_bio.text.length}/$kMaxBioLength',
            ),
          ),
          const SizedBox(height: 20),
          Text('Links', style: sectionStyle),
          const SizedBox(height: 8),
          for (var i = 0; i < _links.length; i++)
            _linkRow(i, errors.links.length > i ? errors.links[i] : null, deco),
          if (errors.linksLimit != null) _limitText(errors.linksLimit!),
          _addButton(
            'Add link',
            _links.length >= kMaxPortfolioLinks
                ? null
                : () => setState(() => _links.add(_LinkDraft(null))),
          ),
          const SizedBox(height: 20),
          Text('Projects, achievements & organizations', style: sectionStyle),
          const SizedBox(height: 8),
          for (var i = 0; i < _items.length; i++)
            _itemRow(i, errors.items.length > i ? errors.items[i] : null, deco),
          if (errors.itemsLimit != null) _limitText(errors.itemsLimit!),
          _addButton(
            'Add entry',
            _items.length >= kMaxShowcaseItems
                ? null
                : () => setState(() => _items.add(_ItemDraft(null))),
          ),
          if (_saveError != null) ...[
            const SizedBox(height: 12),
            Text(_saveError!, style: _body(colors).copyWith(color: colors.error)),
          ],
          const SizedBox(height: 20),
          FilledButton(
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(48),
              backgroundColor: colors.brand,
              foregroundColor: colors.onBrand,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            ),
            onPressed: _saving ? null : _save,
            child: Text(
              _saving ? 'Saving…' : 'Save showcase',
              style: AppTypography.style(
                AppTextRole.button,
                fontSize: 15,
                height: 1.25,
                letterSpacing: 0,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _limitText(String text) => Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: Text(
      text,
      style: _body(context.colors).copyWith(color: context.colors.error),
    ),
  );

  Widget _addButton(String label, VoidCallback? onTap) => Align(
    alignment: Alignment.centerLeft,
    child: TextButton.icon(
      style: TextButton.styleFrom(minimumSize: const Size(44, 44)),
      onPressed: onTap,
      icon: const Icon(Icons.add_rounded, size: 18),
      label: Text(label),
    ),
  );

  Widget _rowShell({
    required Widget child,
    required VoidCallback onRemove,
    required String removeLabel,
  }) {
    final colors = context.colors;
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.fromLTRB(12, 12, 4, 12),
      decoration: BoxDecoration(
        color: colors.surfaceSubtle,
        borderRadius: BorderRadius.circular(14),
        border: Border.fromBorderSide(colors.hairline),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: child),
          IconButton(
            constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
            tooltip: removeLabel,
            icon: const Icon(Icons.close_rounded, size: 18),
            onPressed: onRemove,
          ),
        ],
      ),
    );
  }

  Widget _linkRow(int i, PortfolioLinkErrors? e, _Deco deco) {
    final d = _links[i];
    return _rowShell(
      removeLabel: 'Remove link ${i + 1}',
      onRemove: () => setState(() => _links.removeAt(i).dispose()),
      child: Column(
        children: [
          TextField(
            controller: d.label,
            onChanged: (_) => setState(() {}),
            decoration: deco('Label (GitHub, Portfolio…)', error: _show(e?.label, d.label)),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: d.url,
            keyboardType: TextInputType.url,
            autocorrect: false,
            onChanged: (_) => setState(() {}),
            decoration: deco('https:// link', error: _show(e?.url, d.url)),
          ),
        ],
      ),
    );
  }

  Widget _itemRow(int i, ShowcaseItemErrors? e, _Deco deco) {
    final d = _items[i];
    return _rowShell(
      removeLabel: 'Remove entry ${i + 1}',
      onRemove: () => setState(() => _items.removeAt(i).dispose()),
      child: Column(
        children: [
          DropdownButtonFormField<ShowcaseItemType>(
            initialValue: d.type,
            isExpanded: true,
            decoration: deco('Type'),
            items: [
              for (final t in ShowcaseItemType.values)
                DropdownMenuItem(value: t, child: Text(_typeLabel(t))),
            ],
            onChanged: (t) => setState(() => d.type = t ?? d.type),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: d.title,
            onChanged: (_) => setState(() {}),
            decoration: deco('Title', error: _show(e?.title, d.title)),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: d.subtitle,
            onChanged: (_) => setState(() {}),
            decoration: deco('Role or details (optional)', error: _show(e?.subtitle, d.subtitle)),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: d.period,
            onChanged: (_) => setState(() {}),
            decoration: deco('Dates, e.g. 2024–2026 (optional)', error: _show(e?.period, d.period)),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: d.url,
            keyboardType: TextInputType.url,
            autocorrect: false,
            onChanged: (_) => setState(() {}),
            decoration: deco('https:// link (optional)', error: _show(e?.url, d.url)),
          ),
        ],
      ),
    );
  }
}
