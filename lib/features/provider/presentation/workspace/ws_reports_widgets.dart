// Shared building blocks for the Reports screens: bordered panel, direct-labelled
// bar rows (single hue, no legend), key/value footer rows and a compact select.

import 'package:scholaris/shared/theme/scholaris_colors.dart';
import 'package:flutter/material.dart';

import 'ws_components.dart';
import 'ws_tokens.dart';

/// Padded bordered panel for a chart or breakdown.
class WsReportPanel extends StatelessWidget {
  const WsReportPanel({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(20),
    decoration: wsPanel(context: context),
    child: child,
  );
}

/// Section = header + body.
class WsReportSection extends StatelessWidget {
  const WsReportSection({
    super.key,
    required this.title,
    required this.child,
    this.meta,
    this.note,
  });
  final String title;
  final String? meta;
  final String? note;
  final Widget child;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(
              child: Semantics(
                header: true,
                child: Text(title, style: WsText.section(context.adapt(WsColors.n950))),
              ),
            ),
            if (meta != null) ...[
              const SizedBox(width: 12),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 240),
                child: Text(
                  meta!,
                  textAlign: TextAlign.right,
                  style: WsText.tabular(WsText.small(context.adapt(WsColors.n400))),
                ),
              ),
            ],
          ],
        ),
      ),
      if (note != null)
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Text(note!, style: WsText.small(context.adapt(WsColors.n500))),
        ),
      child,
    ],
  );
}

String wsPct(int count, int total) =>
    total > 0 ? '${((count / total) * 100).round()}%' : '0%';

/// One horizontal bar with the label and value written on it (direct labels).
class WsBarRow extends StatelessWidget {
  const WsBarRow({
    super.key,
    required this.label,
    required this.value,
    required this.fraction,
    this.detail,
    this.color = WsColors.brand500,
    this.sublabel,
  });

  final String label;
  final String? sublabel;
  final String value;
  final double fraction;
  final String? detail;
  final Color color;

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    label: '$label: $value',
    excludeSemantics: true,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            Expanded(
              child: Text(
                label,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: WsText.rowTitle(context.adapt(WsColors.n900)),
              ),
            ),
            const SizedBox(width: 12),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 190),
              child: Text(
                value,
                textAlign: TextAlign.right,
                style: WsText.tabular(WsText.label(context.adapt(WsColors.n700))),
              ),
            ),
          ],
        ),
        if (sublabel != null) ...[
          const SizedBox(height: 2),
          Text(sublabel!, style: WsText.tabular(WsText.small(context.adapt(WsColors.n500)))),
        ],
        const SizedBox(height: 8),
        ClipRRect(
          borderRadius: BorderRadius.circular(3),
          child: SizedBox(
            height: 6,
            child: Stack(
              children: [
                Positioned.fill(child: ColoredBox(color: context.adapt(WsColors.n100))),
                FractionallySizedBox(
                  alignment: Alignment.centerLeft,
                  widthFactor: fraction.isNaN ? 0 : fraction.clamp(0.0, 1.0),
                  child: SizedBox.expand(child: ColoredBox(color: context.adapt(color))),
                ),
              ],
            ),
          ),
        ),
        if (detail != null) ...[
          const SizedBox(height: 6),
          Text(detail!, style: WsText.small(context.adapt(WsColors.n400))),
        ],
      ],
    ),
  );
}

/// Bar rows separated by a consistent gap.
class WsBarList extends StatelessWidget {
  const WsBarList({super.key, required this.rows});
  final List<Widget> rows;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (var i = 0; i < rows.length; i++) ...[
        if (i > 0) const SizedBox(height: 16),
        rows[i],
      ],
    ],
  );
}

/// Label on the left, value on the right; muted when [available] is false.
class WsKeyValue extends StatelessWidget {
  const WsKeyValue(this.label, this.value, {super.key, this.available = true});
  final String label;
  final String value;
  final bool available;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 3),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: Text(label, style: WsText.small(context.adapt(WsColors.n500)))),
        const SizedBox(width: 12),
        Flexible(
          child: Text(
            value,
            textAlign: TextAlign.right,
            style: WsText.tabular(
              WsText.label(available ? context.adapt(WsColors.n900) : context.adapt(WsColors.n400)),
            ),
          ),
        ),
      ],
    ),
  );
}

/// Hairline-separated footer block inside a panel.
class WsPanelFooter extends StatelessWidget {
  const WsPanelFooter({super.key, required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 16),
    child: DecoratedBox(
      decoration: BoxDecoration(border: Border(top: BorderSide(color: context.adapt(WsColors.n200)))),
      child: Padding(
        padding: const EdgeInsets.only(top: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: children,
        ),
      ),
    ),
  );
}

/// Compact 32px select with the field name written inside the control.
class WsSelect<T> extends StatelessWidget {
  const WsSelect({
    super.key,
    required this.label,
    required this.value,
    required this.options,
    required this.onChanged,
    this.width,
  });

  final String label;
  final T value;
  final List<(T, String)> options;
  final ValueChanged<T> onChanged;
  final double? width;

  @override
  Widget build(BuildContext context) {
    // Fixed widths grow with the user's text size so labels never clip.
    final scaled = width == null
        ? null
        : MediaQuery.textScalerOf(context).scale(width!);
    return ConstrainedBox(
      constraints: BoxConstraints(
        minHeight: 32,
        minWidth: scaled ?? 0,
        maxWidth: scaled ?? double.infinity,
      ),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: context.adapt(Colors.white),
          borderRadius: BorderRadius.circular(WsRadius.control),
          border: Border.all(color: context.adapt(WsColors.n200)),
          boxShadow: kWsControlShadow,
        ),
        child: DropdownButtonHideUnderline(
          child: DropdownButton<T>(
            value: value,
            isDense: true,
            isExpanded: true,
            dropdownColor: context.adapt(Colors.white),
            borderRadius: BorderRadius.circular(WsRadius.control),
            icon: Icon(
              Icons.expand_more_rounded,
              size: 16,
              color: context.adapt(WsColors.n400),
            ),
            style: WsText.body(context.adapt(WsColors.n900)),
            focusColor: Colors.transparent,
            items: [
              for (final o in options)
                DropdownMenuItem<T>(
                  value: o.$1,
                  child: Text(
                    o.$2,
                    overflow: TextOverflow.ellipsis,
                    style: WsText.body(context.adapt(WsColors.n900)),
                  ),
                ),
            ],
            selectedItemBuilder: (_) => [
              for (final o in options)
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        '$label  ',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: WsText.body(context.adapt(WsColors.n500)),
                      ),
                    ),
                    Flexible(
                      child: Text(
                        o.$2,
                        overflow: TextOverflow.ellipsis,
                        style: WsText.body(context.adapt(WsColors.n900)),
                      ),
                    ),
                  ],
                ),
            ],
            onChanged: (v) {
              if (v != null) onChanged(v);
            },
          ),
        ),
      ),
    );
  }
}
