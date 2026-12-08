// Shared provider-workspace components (organization + individual).
//
// Every screen composes these instead of hand-styling text, buttons, rows and
// dialogs. Motion follows emil-design-eng: color-only hover feedback on rows
// and buttons, no entrance choreography on screens used many times a day.

import 'package:scholaris/shared/theme/scholaris_colors.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:scholaris/shared/theme/app_typography.dart';

import 'ws_format.dart';
import 'ws_tokens.dart';

// ---------------------------------------------------------------------------
// Text
// ---------------------------------------------------------------------------

abstract final class WsText {
  static TextStyle pageTitle([Color color = WsColors.n950]) =>
      AppTypography.style(
        AppTextRole.screenTitle,
        fontSize: 22,
        height: 1.25,
        color: color,
      );

  static TextStyle greeting([Color color = WsColors.n950]) =>
      AppTypography.style(
        AppTextRole.display,
        fontSize: 26,
        height: 1.2,
        color: color,
      );

  static TextStyle subtitle([Color color = WsColors.n500]) =>
      AppTypography.style(
        AppTextRole.subtitle,
        fontSize: 14,
        height: 1.45,
        color: color,
      );

  static TextStyle section([Color color = WsColors.n950]) =>
      AppTypography.style(
        AppTextRole.sectionTitle,
        fontSize: 15,
        height: 1.3,
        letterSpacing: -0.15,
        color: color,
      );

  static TextStyle rowTitle([Color color = WsColors.n900]) =>
      AppTypography.style(
        AppTextRole.bodyEmphasis,
        fontSize: 13.5,
        height: 1.35,
        color: color,
      );

  static TextStyle body([Color color = WsColors.n700]) => AppTypography.style(
    AppTextRole.body,
    fontSize: 13.5,
    height: 1.5,
    color: color,
  );

  static TextStyle small([Color color = WsColors.n500]) => AppTypography.style(
    AppTextRole.caption,
    fontSize: 12.5,
    height: 1.4,
    color: color,
  );

  static TextStyle label([Color color = WsColors.n500]) => AppTypography.style(
    AppTextRole.label,
    fontSize: 12.5,
    height: 1.3,
    color: color,
  );

  static TextStyle eyebrow([Color color = WsColors.n400]) =>
      AppTypography.style(
        AppTextRole.label,
        fontSize: 11.5,
        height: 1.3,
        color: color,
      );

  static TextStyle metric([Color color = WsColors.n950]) =>
      AppTypography.style(
        AppTextRole.metric,
        fontSize: 22,
        height: 1.2,
        color: color,
      );

  static TextStyle tabular(TextStyle s) =>
      s.copyWith(fontFeatures: const [FontFeature.tabularFigures()]);
}

// ---------------------------------------------------------------------------
// Buttons
// ---------------------------------------------------------------------------

enum WsButtonVariant { primary, secondary, ghost, danger }

/// 32px (md) / 28px (sm) button. Shows a spinner and ignores taps while busy,
/// so async actions cannot double-submit.
class WsButton extends StatefulWidget {
  const WsButton({
    super.key,
    required this.label,
    this.onPressed,
    this.variant = WsButtonVariant.secondary,
    this.icon,
    this.trailingIcon,
    this.small = false,
    this.busy = false,
    this.tooltip,
    this.autofocus = false,
  });

  const WsButton.primary({
    super.key,
    required this.label,
    this.onPressed,
    this.icon,
    this.trailingIcon,
    this.small = false,
    this.busy = false,
    this.tooltip,
    this.autofocus = false,
  }) : variant = WsButtonVariant.primary;

  final String label;
  final VoidCallback? onPressed;
  final WsButtonVariant variant;
  final IconData? icon;
  final IconData? trailingIcon;
  final bool small;
  final bool busy;
  final String? tooltip;
  final bool autofocus;

  @override
  State<WsButton> createState() => _WsButtonState();
}

class _WsButtonState extends State<WsButton> {
  bool _hover = false;
  bool _pressed = false;

  bool get _enabled => widget.onPressed != null && !widget.busy;

  @override
  Widget build(BuildContext context) {
    final v = widget.variant;
    final (Color bg, Color bgHover, Color fg, BoxBorder? border) = switch (v) {
      WsButtonVariant.primary => (
        context.adapt(WsColors.brand600),
        context.adapt(WsColors.brand700),
        context.adapt(Colors.white),
        null,
      ),
      WsButtonVariant.secondary => (
        context.adapt(Colors.white),
        context.adapt(WsColors.n50),
        context.adapt(WsColors.n800),
        Border.fromBorderSide(BorderSide(color: context.adapt(WsColors.n200))),
      ),
      WsButtonVariant.ghost => (
        // Clear version of the hover fill, so the fade has no dark flash.
        wsClear(context.adapt(WsColors.n100)),
        context.adapt(WsColors.n100),
        context.adapt(WsColors.n600),
        null,
      ),
      WsButtonVariant.danger => (
        context.adapt(Colors.white),
        context.adapt(WsColors.red50),
        context.adapt(WsColors.red700),
        Border.all(color: context.adapt(WsColors.red200)),
      ),
    };
    final height = widget.small ? 28.0 : 32.0;
    final textStyle = AppTypography.style(
      AppTextRole.button,
      fontSize: 13,
      height: 1.2,
      color: fg,
    );

    final content = Row(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (widget.busy) ...[
          SizedBox(
            width: 13,
            height: 13,
            child: CircularProgressIndicator(strokeWidth: 1.6, color: fg),
          ),
          const SizedBox(width: 7),
        ] else if (widget.icon != null) ...[
          Icon(widget.icon, size: 15, color: fg),
          const SizedBox(width: 6),
        ],
        Flexible(
          child: Text(
            widget.label,
            style: textStyle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        if (widget.trailingIcon != null) ...[
          const SizedBox(width: 6),
          Icon(widget.trailingIcon, size: 15, color: fg),
        ],
      ],
    );

    Widget button = Semantics(
      button: true,
      enabled: _enabled,
      child: FocusableActionDetector(
        enabled: _enabled,
        autofocus: widget.autofocus,
        mouseCursor: _enabled
            ? SystemMouseCursors.click
            : SystemMouseCursors.forbidden,
        onShowHoverHighlight: (h) => setState(() => _hover = h),
        actions: {
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) {
              if (_enabled) widget.onPressed!();
              return null;
            },
          ),
        },
        child: GestureDetector(
          onTapDown: _enabled ? (_) => setState(() => _pressed = true) : null,
          onTapCancel: () => setState(() => _pressed = false),
          onTapUp: (_) => setState(() => _pressed = false),
          onTap: _enabled ? widget.onPressed : null,
          child: AnimatedScale(
            scale: _pressed ? 0.97 : 1,
            duration: WsMotion.press,
            curve: WsMotion.easeOut,
            child: AnimatedContainer(
              duration: WsMotion.hover,
              curve: WsMotion.hoverCurve,
              constraints: BoxConstraints(minHeight: height),
              // The 4px vertical inset is inert at 1× (text + inset < minHeight,
              // so buttons stay 28/32px) and only gives enlarged system text
              // breathing room instead of touching the border.
              padding: EdgeInsets.symmetric(
                horizontal: widget.small ? 10 : 12,
                vertical: 4,
              ),
              decoration: BoxDecoration(
                color: _hover && _enabled ? bgHover : bg,
                borderRadius: BorderRadius.circular(WsRadius.control),
                border: border,
                boxShadow: v == WsButtonVariant.ghost ? null : kWsControlShadow,
              ),
              child: Opacity(opacity: _enabled || widget.busy ? 1 : 0.45, child: content),
            ),
          ),
        ),
      ),
    );
    if (widget.tooltip != null) {
      button = Tooltip(message: widget.tooltip!, child: button);
    }
    return button;
  }
}

/// Square icon-only button with mandatory tooltip.
class WsIconButton extends StatelessWidget {
  const WsIconButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.size = 28,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;
  final double size;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: tooltip,
    child: Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(6),
      child: InkWell(
        borderRadius: BorderRadius.circular(6),
        onTap: onPressed,
        hoverColor: context.adapt(WsColors.n100),
        splashColor: Colors.transparent,
        highlightColor: context.adapt(WsColors.n100),
        child: SizedBox(
          width: size,
          height: size,
          child: Icon(icon, size: 16, color: context.adapt(WsColors.n500)),
        ),
      ),
    ),
  );
}

// ---------------------------------------------------------------------------
// Identity: avatar, dots, badges
// ---------------------------------------------------------------------------

String wsInitials(String name) {
  final parts = name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty);
  if (parts.isEmpty) return '—';
  final letters = parts
      .map((p) => String.fromCharCode(p.runes.first).toUpperCase())
      .toList();
  return letters.length == 1 ? letters.first : '${letters.first}${letters.last}';
}

class WsAvatar extends StatelessWidget {
  const WsAvatar({super.key, required this.name, this.size = 28});

  final String name;
  final double size;

  @override
  Widget build(BuildContext context) {
    final hash = name.codeUnits.fold<int>(0, (a, c) => a + c);
    final (bgLight, fgLight) =
        WsColors.avatarTints[hash % WsColors.avatarTints.length];
    final bg = context.adapt(bgLight);
    final fg = context.adapt(fgLight);
    return ExcludeSemantics(
      child: Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(color: bg, shape: BoxShape.circle),
        child: Text(
          wsInitials(name),
          style: AppTypography.style(
            AppTextRole.label,
            fontSize: (size * 0.38).clamp(10, 18).toDouble(),
            height: 1,
            color: fg,
          ),
        ),
      ),
    );
  }
}

class WsDot extends StatelessWidget {
  const WsDot({super.key, required this.color, this.size = 6, this.square = false});

  final Color color;
  final double size;
  final bool square;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      color: color,
      shape: square ? BoxShape.rectangle : BoxShape.circle,
      borderRadius: square ? BorderRadius.circular(size * 0.38) : null,
    ),
  );
}

enum WsTone { neutral, success, warning, info, danger, muted }

/// Pill with a status dot. Color supplements the label, never replaces it.
class WsBadge extends StatelessWidget {
  const WsBadge(this.label, {super.key, this.tone = WsTone.neutral, this.dot = true});

  final String label;
  final WsTone tone;
  final bool dot;

  @override
  Widget build(BuildContext context) {
    final (Color bg, Color border, Color fg, Color dotColor) = switch (tone) {
      WsTone.success => (
        context.adapt(WsColors.brand50),
        context.adapt(WsColors.brand200),
        context.adapt(WsColors.brand700),
        context.adapt(WsColors.brand500),
      ),
      WsTone.warning => (
        context.adapt(Colors.white),
        context.adapt(WsColors.n200),
        context.adapt(WsColors.n700),
        context.adapt(WsColors.amber500),
      ),
      WsTone.info => (context.adapt(Colors.white), context.adapt(WsColors.n200), context.adapt(WsColors.n700), context.adapt(WsColors.sky500)),
      WsTone.danger => (
        context.adapt(WsColors.red50),
        context.adapt(WsColors.red200),
        context.adapt(WsColors.red700),
        context.adapt(WsColors.red600),
      ),
      WsTone.muted => (context.adapt(Colors.white), context.adapt(WsColors.n200), context.adapt(WsColors.n400), context.adapt(WsColors.n300)),
      WsTone.neutral => (context.adapt(Colors.white), context.adapt(WsColors.n200), context.adapt(WsColors.n700), context.adapt(WsColors.n400)),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(WsRadius.pill),
        border: Border.all(color: border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (dot) ...[WsDot(color: dotColor), const SizedBox(width: 6)],
          Flexible(
            child: Text(
            label,
            style: AppTypography.style(
              AppTextRole.badge,
              fontSize: 12,
              height: 1.4,
              color: fg,
            ),
          ),
          ),
        ],
      ),
    );
  }
}

class WsKbd extends StatelessWidget {
  const WsKbd(this.label, {super.key});
  final String label;

  @override
  Widget build(BuildContext context) => Container(
    constraints: const BoxConstraints(minWidth: 18, minHeight: 18),
    padding: const EdgeInsets.symmetric(horizontal: 4),
    alignment: Alignment.center,
    decoration: BoxDecoration(
      color: context.adapt(WsColors.n50),
      borderRadius: BorderRadius.circular(4),
      border: Border.all(color: context.adapt(WsColors.n200)),
    ),
    child: Text(label, style: WsText.small(context.adapt(WsColors.n500)).copyWith(fontSize: 10, height: 1)),
  );
}

// ---------------------------------------------------------------------------
// Page structure
// ---------------------------------------------------------------------------

/// Standard page header: title + muted subtitle, actions on the right.
class WsPageHeader extends StatelessWidget {
  const WsPageHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.eyebrow,
    this.actions = const [],
    this.greeting = false,
  });

  final String title;
  final String? subtitle;
  final String? eyebrow;
  final List<Widget> actions;
  final bool greeting;

  @override
  Widget build(BuildContext context) {
    final titleBlock = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (eyebrow != null) ...[
          Text(eyebrow!, style: WsText.small(context.adapt(WsColors.n500))),
          const SizedBox(height: 4),
        ],
        Semantics(
          header: true,
          child: Text(title, style: greeting ? WsText.greeting(context.adapt(WsColors.n950)) : WsText.pageTitle(context.adapt(WsColors.n950))),
        ),
        if (subtitle != null) ...[
          const SizedBox(height: 4),
          Text(subtitle!, style: WsText.subtitle(context.adapt(WsColors.n500))),
        ],
      ],
    );
    if (actions.isEmpty) return titleBlock;
    return LayoutBuilder(
      builder: (context, c) {
        final actionRow = Wrap(spacing: 8, runSpacing: 8, children: actions);
        if (c.maxWidth < 640) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [titleBlock, const SizedBox(height: 16), actionRow],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(child: titleBlock),
            const SizedBox(width: 24),
            Flexible(
              child: Align(alignment: Alignment.centerRight, child: actionRow),
            ),
          ],
        );
      },
    );
  }
}

/// Scrollable page body with standard gutters and a max content width.
///
/// Entrance (owner request, November 10, 2026; emil-design-eng): when a page
/// opens (a tab switch), its sections build in top to bottom: each rises 8px
/// and fades in over 220ms with a strong ease-out, 40ms after the one above.
/// Spacers don't take a turn and sections past the 8th share the last delay,
/// so a page settles within about half a second. It plays once per page,
/// never blocks taps, and is skipped under Reduce Motion.
class WsPage extends StatefulWidget {
  const WsPage({
    super.key,
    required this.children,
    this.maxWidth = 1240,
    this.controller,
  });

  final List<Widget> children;
  final double maxWidth;
  final ScrollController? controller;

  static const _riseMs = 180;
  static const _staggerMs = 30;
  static const _maxStaggered = 4;
  static const _totalMs = _riseMs + _staggerMs * (_maxStaggered - 1);

  @override
  State<WsPage> createState() => _WsPageState();
}

class _WsPageState extends State<WsPage> with SingleTickerProviderStateMixin {
  late final AnimationController _entrance = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: WsPage._totalMs),
  );
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) {
      _entrance.value = 1;
    } else {
      _entrance.forward();
    }
  }

  @override
  void dispose() {
    _entrance.dispose();
    super.dispose();
  }

  Widget _stagger(Widget child, int slot) {
    final interval = Interval(
      slot * WsPage._staggerMs / WsPage._totalMs,
      (slot * WsPage._staggerMs + WsPage._riseMs) / WsPage._totalMs,
      curve: WsMotion.easeOut,
    );
    return AnimatedBuilder(
      animation: _entrance,
      builder: (context, child) {
        if (_entrance.isCompleted) return child!;
        final t = interval.transform(_entrance.value);
        return Opacity(
          opacity: t,
          child: Transform.translate(
            offset: Offset(0, 8 * (1 - t)),
            child: child,
          ),
        );
      },
      child: child,
    );
  }

  @override
  Widget build(BuildContext context) {
    final gutter = wsPageGutter(context);
    var slot = 0;
    final children = <Widget>[
      for (final child in widget.children)
        if (child is SizedBox && child.child == null)
          child
        else
          _stagger(child, (slot++).clamp(0, WsPage._maxStaggered - 1)),
    ];
    return ColoredBox(
      color: context.adapt(Colors.white),
      child: SingleChildScrollView(
        controller: widget.controller,
        padding: EdgeInsets.fromLTRB(gutter, WsSpace.pageTop, gutter, 56),
        child: Align(
          alignment: Alignment.topLeft,
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: widget.maxWidth),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: children,
            ),
          ),
        ),
      ),
    );
  }
}

/// Section heading with optional trailing meta text or link.
class WsSectionHeader extends StatelessWidget {
  const WsSectionHeader({
    super.key,
    required this.title,
    this.meta,
    this.actionLabel,
    this.onAction,
  });

  final String title;
  final String? meta;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: LayoutBuilder(
      builder: (context, constraints) {
        // Trailing items keep their natural width, capped so the title always
        // keeps most of the row. They stay non-flex: a Flexible would split the
        // free space with the title and strand the meta mid-row.
        final cap = (constraints.maxWidth * 0.4).clamp(0.0, 200.0);
        return Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(
              child: Semantics(
                header: true,
                child: Text(
                  title,
                  style: WsText.section(context.adapt(WsColors.n950)),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ),
            if (meta != null) ...[
              const SizedBox(width: 8),
              ConstrainedBox(
                constraints: BoxConstraints(maxWidth: cap),
                child: Text(
                  meta!,
                  textAlign: TextAlign.end,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: WsText.tabular(WsText.small(context.adapt(WsColors.n400))),
                ),
              ),
            ],
            if (actionLabel != null) ...[
              const SizedBox(width: 8),
              ConstrainedBox(
                constraints: BoxConstraints(maxWidth: cap),
                child: WsLink(label: actionLabel!, onTap: onAction),
              ),
            ],
          ],
        );
      },
    ),
  );
}

/// Muted text link that darkens on hover.
class WsLink extends StatefulWidget {
  const WsLink({super.key, required this.label, this.onTap, this.color});
  final String label;
  final VoidCallback? onTap;
  final Color? color;

  @override
  State<WsLink> createState() => _WsLinkState();
}

class _WsLinkState extends State<WsLink> {
  bool _hover = false;
  @override
  Widget build(BuildContext context) => MouseRegion(
    cursor: SystemMouseCursors.click,
    onEnter: (_) => setState(() => _hover = true),
    onExit: (_) => setState(() => _hover = false),
    child: Semantics(
      link: true,
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedDefaultTextStyle(
          duration: WsMotion.hover,
          style: WsText.label(
            _hover ? context.adapt(WsColors.n900) : (widget.color ?? context.adapt(WsColors.n500)),
          ),
          child: Text(widget.label),
        ),
      ),
    ),
  );
}

// ---------------------------------------------------------------------------
// Metrics
// ---------------------------------------------------------------------------

class WsMetric {
  const WsMetric({
    required this.label,
    required this.value,
    this.caption,
    this.captionTone = WsTone.neutral,
    this.progress,
    this.available = true,
    this.trend,
    this.trendLabel,
  });

  final String label;
  final String value;
  final String? caption;
  final WsTone captionTone;
  final double? progress;

  /// When false the value renders muted (missing data is not emphasized).
  final bool available;

  /// Optional sparkline under the caption (e.g. a `WsSparkline`).
  final Widget? trend;

  /// What [trend] shows, for screen readers (the tile reads as one label).
  final String? trendLabel;
}

/// One bordered strip of metrics separated by hairline dividers.
class WsMetricStrip extends StatelessWidget {
  const WsMetricStrip({super.key, required this.metrics});
  final List<WsMetric> metrics;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, c) {
        // As many columns as fit: all across, else a 2×2 grid, else one
        // column. A layout is used only when every value fits its cell at the
        // current text scale, so values never shrink or break mid-number
        // ("₱100,00 / 0"). Labels and captions may wrap, but only between
        // words: their longest word must fit too ("Listed sch / olarships").
        bool fits(int columns) {
          final cellText = c.maxWidth / columns - 40;
          final scaler = MediaQuery.textScalerOf(context);
          double widthOf(String text, TextStyle style) {
            final painter = TextPainter(
              text: TextSpan(text: text, style: style),
              textDirection: TextDirection.ltr,
              textScaler: scaler,
              maxLines: 1,
            )..layout();
            final w = painter.width;
            painter.dispose();
            return w;
          }

          final wordStyle = WsText.small(context.adapt(WsColors.n500)).copyWith(fontSize: 13);
          for (final m in metrics) {
            if (widthOf(wsDisplayValue(m.value), WsText.metric(context.adapt(WsColors.n950))) > cellText) {
              return false;
            }
            for (final text in [m.label, ?m.caption]) {
              for (final word in text.split(RegExp(r'\s+'))) {
                if (word.isNotEmpty && widthOf(word, wordStyle) > cellText) {
                  return false;
                }
              }
            }
          }
          return true;
        }

        final columns = [
          if (c.maxWidth >= 140.0 * metrics.length + 40) metrics.length,
          if (metrics.length > 2) 2,
        ].firstWhere(fits, orElse: () => 1);
        final rows = <List<WsMetric>>[];
        for (var i = 0; i < metrics.length; i += columns) {
          rows.add(metrics.sublist(i, (i + columns).clamp(0, metrics.length)));
        }
        return Container(
          decoration: wsPanel(context: context),
          child: Column(
            children: [
              for (var r = 0; r < rows.length; r++)
                DecoratedBox(
                  decoration: BoxDecoration(
                    border: r == 0 ? null : Border(top: BorderSide(color: context.adapt(WsColors.n200))),
                  ),
                  child: IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (var i = 0; i < columns; i++)
                          Expanded(
                            child: i < rows[r].length
                                ? DecoratedBox(
                                    decoration: BoxDecoration(
                                      border: i == 0
                                          ? null
                                          : Border(left: BorderSide(color: context.adapt(WsColors.n200))),
                                    ),
                                    child: _MetricCell(metric: rows[r][i]),
                                  )
                                : const SizedBox.shrink(),
                          ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

class _MetricCell extends StatelessWidget {
  const _MetricCell({required this.metric});
  final WsMetric metric;

  @override
  Widget build(BuildContext context) {
    final captionColor = switch (metric.captionTone) {
      WsTone.success => context.adapt(WsColors.brand700),
      WsTone.warning => context.adapt(WsColors.amber700),
      WsTone.danger => context.adapt(WsColors.red700),
      _ => context.adapt(WsColors.n500),
    };
    return Semantics(
      container: true,
      label: '${metric.label}: ${wsDisplayValue(metric.value)}'
          '${metric.caption == null ? '' : ', ${metric.caption}'}'
          '${metric.trendLabel == null ? '' : '. ${metric.trendLabel}'}',
      excludeSemantics: true,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(metric.label, style: WsText.small(context.adapt(WsColors.n500)).copyWith(fontSize: 13)),
            const SizedBox(height: 6),
            Text(
              wsDisplayValue(metric.value),
              style: metric.available
                  ? WsText.metric(context.adapt(WsColors.n950))
                  : WsText.metric(context.adapt(WsColors.n400)),
            ),
            if (metric.progress != null) ...[
              const SizedBox(height: 10),
              ClipRRect(
                borderRadius: BorderRadius.circular(2),
                child: LinearProgressIndicator(
                  value: metric.progress!.clamp(0, 1),
                  minHeight: 4,
                  backgroundColor: context.adapt(WsColors.n100),
                  color: context.adapt(WsColors.brand500),
                ),
              ),
            ],
            if (metric.caption != null) ...[
              const SizedBox(height: 8),
              Text(metric.caption!, style: WsText.small(captionColor).copyWith(fontSize: 13)),
            ],
            if (metric.trend != null) ...[
              const SizedBox(height: 10),
              metric.trend!,
            ],
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Lists
// ---------------------------------------------------------------------------

/// Bordered container whose children are separated by hairlines.
class WsList extends StatelessWidget {
  const WsList({super.key, required this.children, this.header});
  final List<Widget> children;
  final Widget? header;

  @override
  Widget build(BuildContext context) => Container(
    decoration: wsPanel(context: context),
    clipBehavior: Clip.antiAlias,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (header != null)
          DecoratedBox(
            decoration: BoxDecoration(
              color: context.adapt(WsColors.n50),
              border: Border(bottom: BorderSide(color: context.adapt(WsColors.n200))),
            ),
            child: header,
          ),
        for (var i = 0; i < children.length; i++) ...[
          if (i > 0) Divider(height: 1, thickness: 1, color: context.adapt(WsColors.n100)),
          children[i],
        ],
      ],
    ),
  );
}

/// Clickable row with hover tint and keyboard activation.
class WsRow extends StatelessWidget {
  const WsRow({
    super.key,
    required this.child,
    this.onTap,
    this.padding = const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
    this.selected = false,
    this.semanticLabel,
  });

  final Widget child;
  final VoidCallback? onTap;
  final EdgeInsetsGeometry padding;
  final bool selected;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final body = Padding(padding: padding, child: child);
    return Material(
      color: selected ? context.adapt(WsColors.n50) : context.adapt(Colors.white),
      child: onTap == null
          ? body
          : InkWell(
              onTap: onTap,
              // n100, not n50: #FAFAFA on white is below what most desktop
              // panels show, so the row gave no visible hover response.
              // Matches the sidebar and queue hover fill.
              hoverColor: context.adapt(WsColors.n100),
              splashColor: Colors.transparent,
              highlightColor: context.adapt(WsColors.n100),
              focusColor: context.adapt(WsColors.n100),
              mouseCursor: SystemMouseCursors.click,
              child: Semantics(button: true, label: semanticLabel, child: body),
            ),
    );
  }
}

/// Quiet empty state inside a list or panel.
class WsEmpty extends StatelessWidget {
  const WsEmpty({
    super.key,
    required this.title,
    this.message,
    this.icon = Icons.inbox_outlined,
    this.action,
  });

  final String title;
  final String? message;
  final IconData icon;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 40),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: context.adapt(WsColors.n50),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: context.adapt(WsColors.n200)),
          ),
          child: Icon(icon, size: 18, color: context.adapt(WsColors.n400)),
        ),
        const SizedBox(height: 12),
        Text(title, style: WsText.rowTitle(context.adapt(WsColors.n900)), textAlign: TextAlign.center),
        if (message != null) ...[
          const SizedBox(height: 4),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 360),
            child: Text(
              message!,
              style: WsText.small(context.adapt(WsColors.n500)),
              textAlign: TextAlign.center,
            ),
          ),
        ],
        if (action != null) ...[const SizedBox(height: 16), action!],
      ],
    ),
  );
}

/// Loading placeholder rows (static, no shimmer on daily-use screens).
class WsLoadingRows extends StatelessWidget {
  const WsLoadingRows({super.key, this.count = 4});
  final int count;

  @override
  Widget build(BuildContext context) => WsList(
    children: [
      for (var i = 0; i < count; i++)
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
          child: Row(
            children: [
              WsDot(color: context.adapt(WsColors.n100), size: 28),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(width: 160, height: 10, color: context.adapt(WsColors.n100)),
                    const SizedBox(height: 8),
                    Container(width: 100, height: 8, color: context.adapt(WsColors.n100)),
                  ],
                ),
              ),
            ],
          ),
        ),
    ],
  );
}

/// Inline error with retry.
class WsError extends StatelessWidget {
  const WsError({super.key, required this.message, this.onRetry});
  final String message;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) => Container(
    decoration: wsPanel(context: context),
    child: WsEmpty(
      icon: Icons.error_outline_rounded,
      title: 'Something went wrong',
      message: message,
      action: onRetry == null
          ? null
          : WsButton(label: 'Try again', onPressed: onRetry, small: true),
    ),
  );
}

// ---------------------------------------------------------------------------
// Filters
// ---------------------------------------------------------------------------

class WsSegment<T> {
  const WsSegment(this.value, this.label, {this.count});
  final T value;
  final String label;
  final int? count;
}

/// Segmented filter: neutral track, white raised selection.
class WsSegmented<T> extends StatelessWidget {
  const WsSegmented({
    super.key,
    required this.segments,
    required this.value,
    required this.onChanged,
  });

  final List<WsSegment<T>> segments;
  final T value;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(3),
    decoration: BoxDecoration(
      color: context.adapt(WsColors.n100),
      borderRadius: BorderRadius.circular(10),
    ),
    child: Wrap(
      spacing: 2,
      runSpacing: 2,
      children: [
        for (final s in segments)
          _SegmentButton(
            label: s.label,
            count: s.count,
            selected: s.value == value,
            onTap: () => onChanged(s.value),
          ),
      ],
    ),
  );
}

class _SegmentButton extends StatefulWidget {
  const _SegmentButton({
    required this.label,
    required this.selected,
    required this.onTap,
    this.count,
  });
  final String label;
  final int? count;
  final bool selected;
  final VoidCallback onTap;

  @override
  State<_SegmentButton> createState() => _SegmentButtonState();
}

class _SegmentButtonState extends State<_SegmentButton> {
  bool _hover = false;
  @override
  Widget build(BuildContext context) {
    final selected = widget.selected;
    return Semantics(
      selected: selected,
      button: true,
      child: FocusableActionDetector(
        mouseCursor: SystemMouseCursors.click,
        onShowHoverHighlight: (h) => setState(() => _hover = h),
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
            duration: WsMotion.hover,
            curve: WsMotion.hoverCurve,
            constraints: const BoxConstraints(minHeight: 28),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: selected
                  ? context.adapt(Colors.white)
                  : wsClear(context.adapt(Colors.white)),
              borderRadius: BorderRadius.circular(7),
              boxShadow: selected ? kWsSelectedShadow : null,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  child: Text(
                  widget.label,
                  style: AppTypography.style(
                    AppTextRole.label,
                    fontSize: 13,
                    height: 1.2,
                    color: selected || _hover ? context.adapt(WsColors.n900) : context.adapt(WsColors.n500),
                  ),
                ),
                ),
                if (widget.count != null) ...[
                  const SizedBox(width: 6),
                  Text(
                    wsCount(widget.count!),
                    style: WsText.tabular(
                      WsText.small(selected ? context.adapt(WsColors.n500) : context.adapt(WsColors.n400))
                          .copyWith(fontSize: 12),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// 32px search field with neutral edge.
class WsSearchField extends StatelessWidget {
  const WsSearchField({
    super.key,
    required this.controller,
    this.hint = 'Search',
    this.onChanged,
    this.width = 260,
    this.focusNode,
  });

  final TextEditingController controller;
  final String hint;
  final ValueChanged<String>? onChanged;
  final double width;
  final FocusNode? focusNode;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: width,
    child: TextField(
      controller: controller,
      focusNode: focusNode,
      onChanged: onChanged,
      style: WsText.body(context.adapt(WsColors.n900)),
      cursorColor: context.adapt(WsColors.n900),
      decoration: wsInputDecoration(hint: hint, context: context).copyWith(
        prefixIcon: Icon(Icons.search_rounded, size: 16, color: context.adapt(WsColors.n400)),
        prefixIconConstraints: const BoxConstraints(minWidth: 34, minHeight: 32),
      ),
    ),
  );
}

InputDecoration wsInputDecoration({String? hint, BuildContext? context}) {
  Color a(Color c) => context == null ? c : context.adapt(c);
  return InputDecoration(
  isDense: true,
  hintText: hint,
  hintStyle: WsText.body(a(WsColors.n400)),
  filled: true,
  fillColor: a(Colors.white),
  contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
  border: OutlineInputBorder(
    borderRadius: BorderRadius.circular(WsRadius.control),
    borderSide: BorderSide(color: a(WsColors.n200)),
  ),
  enabledBorder: OutlineInputBorder(
    borderRadius: BorderRadius.circular(WsRadius.control),
    borderSide: BorderSide(color: a(WsColors.n200)),
  ),
  focusedBorder: OutlineInputBorder(
    borderRadius: BorderRadius.circular(WsRadius.control),
    borderSide: BorderSide(color: a(WsColors.n400)),
  ),
  );
}

// ---------------------------------------------------------------------------
// Dialogs
// ---------------------------------------------------------------------------

/// Confirmation dialog: Esc cancels, Enter confirms, danger styling for
/// destructive outcomes. Resolves true only when confirmed.
Future<bool> showWsConfirm(
  BuildContext context, {
  required String title,
  required String confirmLabel,
  String? message,
  Widget? body,
  bool danger = false,
}) async {
  final result = await showDialog<bool>(
    context: context,
    barrierColor: const Color(0x40171717),
    builder: (ctx) => WsDialog(
      title: title,
      width: 440,
      onSubmit: () => Navigator.of(ctx).pop(true),
      footer: [
        WsButton(label: 'Cancel', onPressed: () => Navigator.of(ctx).pop(false)),
        WsButton(
          label: confirmLabel,
          variant: danger ? WsButtonVariant.danger : WsButtonVariant.primary,
          autofocus: true,
          onPressed: () => Navigator.of(ctx).pop(true),
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (message != null) Text(message, style: WsText.body(context.adapt(WsColors.n600))),
          ?body,
        ],
      ),
    ),
  );
  return result == true;
}

class WsDialog extends StatelessWidget {
  const WsDialog({
    super.key,
    required this.title,
    required this.child,
    this.subtitle,
    this.footer = const [],
    this.width = 520,
    this.onSubmit,
  });

  final String title;
  final String? subtitle;
  final Widget child;
  final List<Widget> footer;
  final double width;
  final VoidCallback? onSubmit;

  @override
  Widget build(BuildContext context) {
    Widget dialog = Dialog(
      backgroundColor: context.adapt(Colors.white),
      surfaceTintColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 48),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(WsRadius.dialog),
        side: BorderSide(color: context.adapt(WsColors.n200)),
      ),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: width),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 20, 16, 0),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          style: AppTypography.style(
                            AppTextRole.sectionTitle,
                            fontSize: 17,
                            height: 1.3,
                            letterSpacing: -0.25,
                            color: context.adapt(WsColors.n950),
                          ),
                        ),
                        if (subtitle != null) ...[
                          const SizedBox(height: 4),
                          Text(subtitle!, style: WsText.small(context.adapt(WsColors.n500))),
                        ],
                      ],
                    ),
                  ),
                  WsIconButton(
                    icon: Icons.close_rounded,
                    tooltip: 'Close',
                    onPressed: () => Navigator.of(context).maybePop(),
                  ),
                ],
              ),
            ),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(24, 16, 24, 20),
                child: child,
              ),
            ),
            if (footer.isNotEmpty)
              Container(
                padding: const EdgeInsets.fromLTRB(24, 14, 24, 16),
                decoration: BoxDecoration(
                  border: Border(top: BorderSide(color: context.adapt(WsColors.n100))),
                ),
                child: Wrap(
                  alignment: WrapAlignment.end,
                  spacing: 8,
                  runSpacing: 8,
                  children: footer,
                ),
              ),
          ],
        ),
      ),
    );
    if (onSubmit != null) {
      dialog = CallbackShortcuts(
        bindings: {
          const SingleActivator(LogicalKeyboardKey.enter): onSubmit!,
        },
        child: dialog,
      );
    }
    return dialog;
  }
}

/// Neutral floating message; errors use the danger tone.
void showWsToast(BuildContext context, String message, {bool error = false}) {
  final messenger = ScaffoldMessenger.maybeOf(context);
  if (messenger == null) return;
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        width: 420,
        elevation: 0,
        backgroundColor: error ? context.adapt(WsColors.red700) : context.adapt(WsColors.n900),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        content: Text(
          message,
          style: AppTypography.style(
            AppTextRole.body,
            fontSize: 13,
            height: 1.4,
            color: context.adapt(Colors.white),
          ),
        ),
      ),
    );
}
