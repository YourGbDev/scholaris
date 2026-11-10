// Workspace shell: prototype sidebar (identity card, search, grouped nav,
// active programs, settings + account footer) and the content area.
// Shared by the organization and individual provider workspaces.

import 'package:scholaris/shared/theme/scholaris_colors.dart';
import 'package:flutter/material.dart';
import 'package:scholaris/shared/theme/app_typography.dart';
import 'package:scholaris/shared/widgets/scholaris_logo.dart';

import 'ws_components.dart';
import 'ws_format.dart';
import 'ws_tokens.dart';

class WsNavItem {
  const WsNavItem({
    required this.id,
    required this.label,
    required this.icon,
    this.badge,
    this.count,
    this.tag,
  });

  final int id;
  final String label;
  final IconData icon;

  /// Emphasized count (brand pill), e.g. decisions waiting on you.
  final int? badge;

  /// Quiet trailing count.
  final int? count;

  /// Quiet trailing text, e.g. "View only".
  final String? tag;
}

class WsNavSection {
  const WsNavSection({this.title, required this.items});
  final String? title;
  final List<WsNavItem> items;
}

class WsProgramLink {
  const WsProgramLink({
    required this.id,
    required this.label,
    required this.color,
    required this.trailing,
  });
  final String id;
  final String label;
  final Color color;
  final String trailing;
}

class WsSidebar extends StatelessWidget {
  const WsSidebar({
    super.key,
    required this.workspaceName,
    required this.workspaceCaption,
    required this.sections,
    required this.selectedId,
    required this.onSelect,
    required this.userName,
    required this.userCaption,
    required this.onSignOut,
    this.onSearch,
    this.programs = const [],
    this.onProgram,
    this.onAllPrograms,
    this.footerItem,
    this.onClose,
  });

  final String workspaceName;
  final String workspaceCaption;
  final List<WsNavSection> sections;
  final int selectedId;
  final ValueChanged<int> onSelect;
  final String userName;
  final String userCaption;
  final VoidCallback onSignOut;
  final VoidCallback? onSearch;
  final List<WsProgramLink> programs;
  final ValueChanged<String>? onProgram;

  /// When set, the program shortcuts are capped and end in a "View all" row.
  final VoidCallback? onAllPrograms;
  final WsNavItem? footerItem;

  /// Shown in drawer mode.
  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: context.adapt(WsColors.sidebar),
        border: onClose == null ? Border(right: BorderSide(color: context.adapt(WsColors.n200))) : null,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 16),
              children: [
                // Identity, search and navigation scroll together so a short
                // window (landscape, 200% text) never overflows the sidebar.
                Padding(
                  padding: const EdgeInsets.fromLTRB(4, 8, 0, 12),
                  child: Row(
                    children: [
                      const ScholarisLogo(
                        badgeSize: 22,
                        iconSize: 13,
                        fontSize: 15,
                        compact: true,
                        showWordmark: false,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Scholaris',
                          style: AppTypography.style(
                            AppTextRole.sectionTitle,
                            fontSize: 15,
                            height: 1.2,
                            letterSpacing: -0.3,
                            color: context.adapt(WsColors.n950),
                          ),
                        ),
                      ),
                      if (onClose != null)
                        WsIconButton(
                          icon: Icons.close_rounded,
                          tooltip: 'Close menu',
                          onPressed: onClose,
                        ),
                    ],
                  ),
                ),
                Padding(
                  padding: EdgeInsets.zero,
                  child: _WorkspaceCard(
                    name: workspaceName,
                    caption: workspaceCaption,
                  ),
                ),
                if (onSearch != null)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(0, 10, 0, 0),
                    child: _SidebarButton(
                      icon: Icons.search_rounded,
                      label: 'Search',
                      muted: true,
                      onTap: onSearch!,
                      trailing: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [WsKbd('⌘'), SizedBox(width: 2), WsKbd('K')],
                      ),
                    ),
                  ),
                for (var s = 0; s < sections.length; s++) ...[
                  if (sections[s].title != null)
                    Padding(
                      padding: EdgeInsets.fromLTRB(10, s == 0 ? 8 : 22, 10, 6),
                      child: Text(sections[s].title!, style: WsText.eyebrow(context.adapt(WsColors.n400))),
                    ),
                  for (final item in sections[s].items)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 1),
                      child: _NavButton(
                        item: item,
                        selected: item.id == selectedId,
                        onTap: () => onSelect(item.id),
                      ),
                    ),
                ],
                if (programs.isNotEmpty) ...[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(10, 22, 10, 6),
                    child: Text('Active programs', style: WsText.eyebrow(context.adapt(WsColors.n400))),
                  ),
                  // A handful of shortcuts, not a second program index: long
                  // lists push Settings off-screen and truncate into
                  // identical-looking prefixes. The tooltip shows full names.
                  for (final p in programs.take(
                    onAllPrograms == null ? programs.length : _kSidebarProgramLimit,
                  ))
                    Tooltip(
                      message: p.label,
                      waitDuration: const Duration(milliseconds: 500),
                      child: _SidebarButton(
                        leading: WsDot(color: p.color, size: 8, square: true),
                        label: p.label,
                        onTap: () => onProgram?.call(p.id),
                        trailing: Text(
                          wsDisplayValue(p.trailing),
                          style: WsText.tabular(
                            WsText.small(context.adapt(WsColors.n400)).copyWith(fontSize: 12),
                          ),
                        ),
                      ),
                    ),
                  if (onAllPrograms != null &&
                      programs.length > _kSidebarProgramLimit)
                    _SidebarButton(
                      label: 'View all ${wsCount(programs.length)}',
                      muted: true,
                      leading: Icon(
                        Icons.more_horiz_rounded,
                        size: 14,
                        color: context.adapt(WsColors.n400),
                      ),
                      onTap: onAllPrograms!,
                    ),
                ],
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(border: Border(top: BorderSide(color: context.adapt(WsColors.n200)))),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (footerItem != null) ...[
                  _NavButton(
                    item: footerItem!,
                    selected: footerItem!.id == selectedId,
                    onTap: () => onSelect(footerItem!.id),
                  ),
                  const SizedBox(height: 4),
                ],
                _AccountRow(
                  name: userName,
                  caption: userCaption,
                  onSignOut: onSignOut,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _WorkspaceCard extends StatelessWidget {
  const _WorkspaceCard({required this.name, required this.caption});
  final String name;
  final String caption;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
    decoration: BoxDecoration(
      color: context.adapt(Colors.white),
      borderRadius: BorderRadius.circular(WsRadius.control + 2),
      border: Border.all(color: context.adapt(WsColors.n200)),
      boxShadow: kWsControlShadow,
    ),
    child: Row(
      children: [
        Container(
          width: 28,
          height: 28,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: context.adapt(WsColors.n900),
            borderRadius: BorderRadius.circular(6),
          ),
          child: Text(
            wsInitials(name),
            style: AppTypography.style(
              AppTextRole.cardTitle,
              fontSize: 11,
              height: 1,
              color: context.adapt(Colors.white),
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: WsText.rowTitle(context.adapt(WsColors.n900)).copyWith(fontSize: 13),
              ),
              Text(
                caption,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: WsText.small(context.adapt(WsColors.n500)).copyWith(fontSize: 11.5),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

class _NavButton extends StatelessWidget {
  const _NavButton({
    required this.item,
    required this.selected,
    required this.onTap,
  });
  final WsNavItem item;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    Widget? trailing;
    if (item.badge != null && item.badge! > 0) {
      trailing = Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
        decoration: BoxDecoration(
          color: context.adapt(WsColors.brand600),
          borderRadius: BorderRadius.circular(WsRadius.pill),
        ),
        child: Text(
          wsCount(item.badge!),
          style: WsText.tabular(
            AppTypography.style(
              AppTextRole.badge,
              fontSize: 11,
              height: 1.3,
              color: context.adapt(Colors.white),
            ),
          ),
        ),
      );
    } else if (item.count != null && item.count! > 0) {
      trailing = Text(
        wsCount(item.count!),
        style: WsText.tabular(
          WsText.small(context.adapt(WsColors.n400)).copyWith(fontSize: 12),
        ),
      );
    } else if (item.tag != null) {
      trailing = Text(
        item.tag!,
        style: WsText.small(context.adapt(WsColors.n400)).copyWith(fontSize: 11),
      );
    }
    return _SidebarButton(
      icon: item.icon,
      label: item.label,
      selected: selected,
      onTap: onTap,
      trailing: trailing,
    );
  }
}

const _kSidebarProgramLimit = 5;

class _SidebarButton extends StatefulWidget {
  const _SidebarButton({
    required this.label,
    required this.onTap,
    this.icon,
    this.leading,
    this.trailing,
    this.selected = false,
    this.muted = false,
  });

  final String label;
  final VoidCallback onTap;
  final IconData? icon;
  final Widget? leading;
  final Widget? trailing;
  final bool selected;
  final bool muted;

  @override
  State<_SidebarButton> createState() => _SidebarButtonState();
}

class _SidebarButtonState extends State<_SidebarButton> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final selected = widget.selected;
    final fg = selected
        ? context.adapt(WsColors.n950)
        : (_hover
              ? context.adapt(WsColors.n900)
              : (widget.muted ? context.adapt(WsColors.n500) : context.adapt(WsColors.n600)));
    final hoverFill = context.adapt(WsColors.n100);
    return Semantics(
      button: true,
      selected: selected,
      // Hover comes from the pointer itself (MouseRegion), not the focus
      // highlight mode, which flips after a click and made the row blink.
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
            // Highlight appears instantly under the pointer and only fades
            // out, so sweeping down the list leaves no gray trail.
            duration: _hover ? Duration.zero : WsMotion.hover,
            curve: WsMotion.hoverCurve,
            constraints: const BoxConstraints(minHeight: 32),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: selected
                  ? context.adapt(Colors.white)
                  : (_hover ? hoverFill : wsClear(hoverFill)),
              borderRadius: BorderRadius.circular(WsRadius.control),
              boxShadow: selected ? kWsSelectedShadow : null,
            ),
            child: Row(
              children: [
                if (widget.icon != null) ...[
                  Icon(widget.icon, size: 16, color: fg),
                  const SizedBox(width: 10),
                ] else if (widget.leading != null) ...[
                  widget.leading!,
                  const SizedBox(width: 10),
                ],
                Expanded(
                  child: Text(
                    widget.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTypography.style(
                      selected ? AppTextRole.navigation : AppTextRole.body,
                      fontSize: 13.5,
                      height: 1.3,
                      color: fg,
                    ),
                  ),
                ),
                if (widget.trailing != null) ...[
                  const SizedBox(width: 8),
                  widget.trailing!,
                ],
              ],
            ),
          ),
        ),
      ),
      ),
    );
  }
}

class _AccountRow extends StatelessWidget {
  const _AccountRow({
    required this.name,
    required this.caption,
    required this.onSignOut,
  });
  final String name;
  final String caption;
  final VoidCallback onSignOut;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(6, 4, 0, 0),
    child: Row(
      children: [
        WsAvatar(name: name, size: 28),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: WsText.rowTitle(context.adapt(WsColors.n900)).copyWith(fontSize: 13),
              ),
              Text(
                caption,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: WsText.small(context.adapt(WsColors.n500)).copyWith(fontSize: 11.5),
              ),
            ],
          ),
        ),
        WsIconButton(
          icon: Icons.logout_rounded,
          tooltip: 'Sign out',
          onPressed: onSignOut,
        ),
      ],
    ),
  );
}

/// Desktop: fixed 248px sidebar + content. Compact: app bar + drawer.
class WsShellScaffold extends StatelessWidget {
  const WsShellScaffold({
    super.key,
    required this.sidebarBuilder,
    required this.body,
    required this.compactTitle,
    this.banner,
    this.onSearch,
  });

  /// Receives an onClose callback when shown as a drawer, null on desktop.
  final Widget Function(VoidCallback? onClose) sidebarBuilder;
  final Widget body;
  final String compactTitle;
  final Widget? banner;
  final VoidCallback? onSearch;

  @override
  Widget build(BuildContext context) {
    final desktop = MediaQuery.sizeOf(context).width >= 900;
    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ?banner,
        Expanded(child: body),
      ],
    );
    if (desktop) {
      return Scaffold(
        backgroundColor: context.adapt(Colors.white),
        body: Row(
          children: [
            SizedBox(width: 248, child: sidebarBuilder(null)),
            Expanded(child: content),
          ],
        ),
      );
    }
    return Scaffold(
      backgroundColor: context.adapt(Colors.white),
      appBar: AppBar(
        backgroundColor: context.adapt(Colors.white),
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        shape: Border(bottom: BorderSide(color: context.adapt(WsColors.n200))),
        leading: Builder(
          builder: (ctx) => WsIconButton(
            icon: Icons.menu_rounded,
            tooltip: 'Open menu',
            size: 40,
            onPressed: () => Scaffold.of(ctx).openDrawer(),
          ),
        ),
        titleSpacing: 4,
        title: Text(
          compactTitle,
          style: AppTypography.style(
            AppTextRole.screenTitle,
            fontSize: 16,
            height: 1.2,
            color: context.adapt(WsColors.n950),
          ),
        ),
        actions: [
          if (onSearch != null)
            WsIconButton(
              icon: Icons.search_rounded,
              tooltip: 'Search',
              size: 40,
              onPressed: onSearch,
            ),
          const SizedBox(width: 8),
        ],
      ),
      drawer: Drawer(
        width: 280,
        backgroundColor: context.adapt(WsColors.sidebar),
        shape: const RoundedRectangleBorder(),
        child: SafeArea(
          child: Builder(
            builder: (ctx) => sidebarBuilder(() => Navigator.of(ctx).pop()),
          ),
        ),
      ),
      body: content,
    );
  }
}
