// Small table/filter helpers shared by the super-admin Programs and
// Applications screens. Built only from the workspace kit tokens.

import 'package:flutter/material.dart';
import 'package:scholaris/features/provider/presentation/workspace/ws_components.dart';
import 'package:scholaris/features/provider/presentation/workspace/ws_tokens.dart';

/// Column header label, optionally sortable.
class AdminHeaderCell extends StatelessWidget {
  const AdminHeaderCell({
    super.key,
    required this.label,
    this.onSort,
    this.sorted = false,
    this.ascending = true,
    this.alignEnd = false,
  });

  final String label;
  final VoidCallback? onSort;
  final bool sorted;
  final bool ascending;
  final bool alignEnd;

  @override
  Widget build(BuildContext context) {
    final text = Text(
      label,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: WsText.label(sorted ? WsColors.n900 : WsColors.n500),
    );
    final content = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Flexible(child: text),
        if (sorted) ...[
          const SizedBox(width: 4),
          Icon(
            ascending
                ? Icons.arrow_upward_rounded
                : Icons.arrow_downward_rounded,
            size: 12,
            color: WsColors.n700,
          ),
        ],
      ],
    );
    final aligned = Align(
      alignment: alignEnd ? Alignment.centerRight : Alignment.centerLeft,
      child: content,
    );
    if (onSort == null) return aligned;
    return Semantics(
      button: true,
      label: 'Sort by $label',
      child: InkWell(
        onTap: onSort,
        hoverColor: WsColors.n100,
        splashColor: Colors.transparent,
        mouseCursor: SystemMouseCursors.click,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 2),
          child: aligned,
        ),
      ),
    );
  }
}

class AdminMenuOption<T> {
  const AdminMenuOption(this.value, this.label);
  final T value;
  final String label;
}

PopupMenuThemeData _menuTheme() => PopupMenuThemeData(
  color: Colors.white,
  surfaceTintColor: Colors.transparent,
  elevation: 4,
  shadowColor: const Color(0x33000000),
  shape: RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(WsRadius.control + 2),
    side: kWsHairline,
  ),
  textStyle: WsText.body(WsColors.n900),
);

/// Compact outlined filter that opens a menu (for example "Provider: All").
class AdminFilterMenu<T> extends StatelessWidget {
  const AdminFilterMenu({
    super.key,
    required this.label,
    required this.value,
    required this.options,
    required this.onChanged,
  });

  final String label;
  final T value;
  final List<AdminMenuOption<T>> options;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    final current = options.firstWhere(
      (o) => o.value == value,
      orElse: () => options.first,
    );
    return Theme(
      data: Theme.of(context).copyWith(popupMenuTheme: _menuTheme()),
      child: PopupMenuButton<T>(
        tooltip: '$label filter',
        position: PopupMenuPosition.under,
        offset: const Offset(0, 4),
        onSelected: onChanged,
        itemBuilder: (_) => [
          for (final o in options)
            PopupMenuItem<T>(
              value: o.value,
              height: 36,
              child: Row(
                children: [
                  SizedBox(
                    width: 18,
                    child: o.value == value
                        ? const Icon(
                            Icons.check_rounded,
                            size: 14,
                            color: WsColors.n700,
                          )
                        : null,
                  ),
                  Flexible(
                    child: Text(
                      o.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: WsText.body(WsColors.n900),
                    ),
                  ),
                ],
              ),
            ),
        ],
        child: Container(
          constraints: const BoxConstraints(minHeight: 32, maxWidth: 280),
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(WsRadius.control),
            border: Border.all(color: WsColors.n200),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('$label:', style: WsText.small(WsColors.n500)),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  current.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: WsText.label(WsColors.n900),
                ),
              ),
              const SizedBox(width: 4),
              const Icon(
                Icons.expand_more_rounded,
                size: 16,
                color: WsColors.n400,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class AdminRowAction<T> {
  const AdminRowAction(
    this.value,
    this.label, {
    this.icon,
    this.danger = false,
    this.enabled = true,
  });
  final T value;
  final String label;
  final IconData? icon;
  final bool danger;
  final bool enabled;
}

/// Overflow menu for a table row.
class AdminRowMenu<T> extends StatelessWidget {
  const AdminRowMenu({
    super.key,
    required this.actions,
    required this.onSelected,
    this.tooltip = 'Row actions',
  });

  final List<AdminRowAction<T>> actions;
  final ValueChanged<T> onSelected;
  final String tooltip;

  @override
  Widget build(BuildContext context) => Theme(
    data: Theme.of(context).copyWith(popupMenuTheme: _menuTheme()),
    child: PopupMenuButton<T>(
      tooltip: tooltip,
      padding: EdgeInsets.zero,
      splashRadius: 16,
      position: PopupMenuPosition.under,
      constraints: const BoxConstraints(minWidth: 180),
      onSelected: onSelected,
      itemBuilder: (_) => [
        for (final a in actions)
          PopupMenuItem<T>(
            value: a.value,
            enabled: a.enabled,
            height: 36,
            child: Row(
              children: [
                if (a.icon != null) ...[
                  Icon(
                    a.icon,
                    size: 15,
                    color: a.danger ? WsColors.red600 : WsColors.n500,
                  ),
                  const SizedBox(width: 10),
                ],
                Flexible(
                  child: Text(
                    a.label,
                    style: WsText.body(
                      a.danger ? WsColors.red700 : WsColors.n900,
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
      child: const SizedBox(
        width: 28,
        height: 28,
        child: Icon(Icons.more_horiz_rounded, size: 18, color: WsColors.n500),
      ),
    ),
  );
}

/// Label / value line used in detail dialogs and panels.
class AdminDetailRow extends StatelessWidget {
  const AdminDetailRow(this.label, this.value, {super.key, this.muted = false});
  final String label;
  final String value;
  final bool muted;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 6),
    child: LayoutBuilder(
      builder: (context, c) {
        final labelText = Text(label, style: WsText.small(WsColors.n500));
        final valueText = Text(
          value,
          style: WsText.tabular(
            WsText.body(muted ? WsColors.n400 : WsColors.n900),
          ),
        );
        if (c.maxWidth < 320) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [labelText, const SizedBox(height: 2), valueText],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(width: 150, child: labelText),
            Expanded(child: valueText),
          ],
        );
      },
    ),
  );
}

/// Small section title inside panels and dialogs.
class AdminGroupTitle extends StatelessWidget {
  const AdminGroupTitle(this.title, {super.key});
  final String title;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 12, bottom: 2),
    child: Text(title, style: WsText.section()),
  );
}
