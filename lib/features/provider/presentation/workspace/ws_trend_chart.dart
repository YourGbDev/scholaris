// Weekly trend chart for workspace analytics, drawn natively (no chart
// dependency) so it shares the workspace's fonts, colors and hairlines.
//
// Honesty rules this follows:
// - Points are counts of real timestamps binned into whole calendar weeks
//   (Monday start, local time). The current, unfinished week is NOT plotted:
//   a half-finished week always looks like a drop. It is reported as text
//   ("3 so far this week") and as the first row of the table view instead.
// - The curve uses monotone cubic interpolation, so it never dips below zero
//   or overshoots past the weeks on either side of it.
// - One series per chart: no legend box (the card title names it), one hue,
//   and text never wears the series color. Every value is reachable without
//   hovering, through the table view and the screen-reader summary.

import 'package:scholaris/shared/theme/scholaris_colors.dart';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'ws_components.dart';
import 'ws_format.dart';
import 'ws_tokens.dart';

/// One calendar week (Monday, local midnight) and how many events fell in it.
class WsWeekPoint {
  const WsWeekPoint(this.weekStart, this.count);
  final DateTime weekStart;
  final int count;
}

/// Complete weeks (oldest first) plus the unfinished current week's count.
class WsWeeklySeries {
  const WsWeeklySeries({required this.weeks, required this.thisWeekSoFar});
  final List<WsWeekPoint> weeks;
  final int thisWeekSoFar;

  int get total => weeks.fold(0, (sum, p) => sum + p.count);
  bool get isEmpty => total == 0 && thisWeekSoFar == 0;
}

/// Bins [dates] into the [weeks] complete calendar weeks before the current
/// one. Dates older than that window, or after the current week, are ignored.
WsWeeklySeries wsWeeklySeries(
  Iterable<DateTime> dates, {
  DateTime? now,
  int weeks = 12,
}) {
  final ref = (now ?? DateTime.now()).toLocal();
  // Calendar arithmetic (not Duration) keeps week starts at local midnight
  // across daylight-saving changes.
  final thisWeek = DateTime(ref.year, ref.month, ref.day - (ref.weekday - 1));
  DateTime weekAt(int offset) =>
      DateTime(thisWeek.year, thisWeek.month, thisWeek.day + 7 * offset);
  final starts = [for (var i = weeks; i >= 1; i--) weekAt(-i)];
  final nextWeek = weekAt(1);
  final counts = List<int>.filled(weeks, 0);
  var current = 0;
  for (final d in dates) {
    final t = d.toLocal();
    if (t.isBefore(starts.first) || !t.isBefore(nextWeek)) continue;
    if (!t.isBefore(thisWeek)) {
      current++;
      continue;
    }
    for (var i = weeks - 1; i >= 0; i--) {
      if (!t.isBefore(starts[i])) {
        counts[i]++;
        break;
      }
    }
  }
  return WsWeeklySeries(
    weeks: [for (var i = 0; i < weeks; i++) WsWeekPoint(starts[i], counts[i])],
    thisWeekSoFar: current,
  );
}

/// Counts per rolling 7-day window, oldest first; the last window is exactly
/// "the last 7 days" (after now − 7 days, up to now), matching the
/// "+N this week" captions on stat tiles.
List<int> wsRollingWeekCounts(
  Iterable<DateTime> dates, {
  DateTime? now,
  int weeks = 12,
}) {
  final end = now ?? DateTime.now();
  final counts = List<int>.filled(weeks, 0);
  for (final d in dates) {
    if (d.isAfter(end)) continue;
    // Window k holds dates in (end − (k+1)·7d, end − k·7d], i.e. an age in
    // [k·7d, (k+1)·7d). Exactly 7 days old is the previous window, matching
    // the strict "after a week ago" test the captions use.
    final back = end.difference(d).inMicroseconds ~/
        const Duration(days: 7).inMicroseconds;
    if (back < weeks) counts[weeks - 1 - back]++;
  }
  return counts;
}

/// Compact trend for a stat tile: a de-emphasis gray line with the latest
/// point in the accent. No axes or labels: the tile's number and caption
/// carry the values (and its semantics label carries the series).
class WsSparkline extends StatelessWidget {
  const WsSparkline({super.key, required this.values, this.height = 28});

  final List<int> values;
  final double height;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: height,
    width: double.infinity,
    child: CustomPaint(painter: _SparklinePainter(values, context.adapt)),
  );
}

class _SparklinePainter extends CustomPainter {
  _SparklinePainter(this.values, this.adapt);
  final List<int> values;
  final Color Function(Color) adapt;

  @override
  void paint(Canvas canvas, Size size) {
    if (values.isEmpty) return;
    const pad = 6.0; // room for the end dot and its ring
    final maxV = values.fold<int>(0, math.max);
    final w = size.width - pad * 2;
    final h = size.height - pad * 2;
    final n = values.length;
    final pts = [
      for (var i = 0; i < n; i++)
        Offset(
          pad + (n == 1 ? w / 2 : w * i / (n - 1)),
          pad + h - (maxV == 0 ? 0 : h * values[i] / maxV),
        ),
    ];
    canvas.drawPath(
      _monotonePath(pts),
      Paint()
        ..color = adapt(WsColors.n400)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
    canvas.drawCircle(pts.last, 6, Paint()..color = adapt(Colors.white));
    canvas.drawCircle(pts.last, 4, Paint()..color = adapt(WsColors.brand500));
  }

  @override
  bool shouldRepaint(_SparklinePainter old) => true;
}

/// Card holding one weekly trend: title, plain-language summary, a
/// Chart / Table switch and the chart itself.
class WsTrendCard extends StatefulWidget {
  const WsTrendCard({
    super.key,
    required this.title,
    required this.series,
    required this.unit,
    required this.unitPlural,
  });

  /// Names the single series ("Applications submitted").
  final String title;
  final WsWeeklySeries series;

  /// Count nouns for tooltips and summaries ("application", "applications").
  final String unit;
  final String unitPlural;

  @override
  State<WsTrendCard> createState() => _WsTrendCardState();
}

class _WsTrendCardState extends State<WsTrendCard> {
  bool _table = false;

  String get _summary {
    final s = widget.series;
    final weeks = s.weeks.length;
    if (s.isEmpty) return 'None in the last $weeks weeks';
    return '${wsCount(s.total)} in the last $weeks weeks · '
        '${wsCount(s.thisWeekSoFar)} so far this week';
  }

  String get _semanticSummary {
    final s = widget.series;
    final weeks = s.weeks;
    final buffer = StringBuffer(
      '${widget.title} per week, last ${weeks.length} complete weeks. ',
    );
    if (s.isEmpty) {
      buffer.write('No ${widget.unitPlural} in this period.');
      return buffer.toString();
    }
    final peak = weeks.reduce((a, b) => b.count > a.count ? b : a);
    buffer
      ..write('Total ${wsCount(s.total)}. ')
      ..write(
        'Highest ${wsCount(peak.count)} in the week of '
        '${wsShortDate(peak.weekStart)}. ',
      )
      ..write('Most recent complete week ${wsCount(weeks.last.count)}. ')
      ..write('This week so far ${wsCount(s.thisWeekSoFar)}. ')
      ..write('Switch to Table to read every week.');
    return buffer.toString();
  }

  @override
  Widget build(BuildContext context) {
    final heading = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          header: true,
          child: Text(widget.title, style: WsText.rowTitle(context.adapt(WsColors.n900))),
        ),
        const SizedBox(height: 2),
        Text(_summary, style: WsText.tabular(WsText.small(context.adapt(WsColors.n500)))),
      ],
    );
    final toggle = WsSegmented<bool>(
      segments: const [WsSegment(false, 'Chart'), WsSegment(true, 'Table')],
      value: _table,
      onChanged: (v) => setState(() => _table = v),
    );
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: wsPanel(context: context),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LayoutBuilder(
            builder: (context, c) {
              final scale = MediaQuery.textScalerOf(context).scale(1);
              // Narrow or enlarged text: the switch drops under the title.
              if (c.maxWidth / scale < 380) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [heading, const SizedBox(height: 12), toggle],
                );
              }
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: heading),
                  const SizedBox(width: 12),
                  toggle,
                ],
              );
            },
          ),
          const SizedBox(height: 20),
          if (_table)
            _TrendTable(
              series: widget.series,
              unitPlural: widget.unitPlural,
            )
          else
            WsTrendChart(
              points: widget.series.weeks,
              unit: widget.unit,
              unitPlural: widget.unitPlural,
              semanticLabel: _semanticSummary,
            ),
        ],
      ),
    );
  }
}

/// Line + soft area chart of weekly counts. Hover, tap or arrow keys move a
/// crosshair that snaps to the nearest week and shows its value.
class WsTrendChart extends StatefulWidget {
  const WsTrendChart({
    super.key,
    required this.points,
    required this.unit,
    required this.unitPlural,
    required this.semanticLabel,
  });

  final List<WsWeekPoint> points;
  final String unit;
  final String unitPlural;
  final String semanticLabel;

  @override
  State<WsTrendChart> createState() => _WsTrendChartState();
}

class _WsTrendChartState extends State<WsTrendChart> {
  int? _active;
  final _focus = FocusNode(debugLabel: 'WsTrendChart');

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  void _setActive(int? i) {
    if (i != _active) setState(() => _active = i);
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent e) {
    if (e is! KeyDownEvent && e is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    final last = widget.points.length - 1;
    final cur = _active ?? last;
    final key = e.logicalKey;
    if (key == LogicalKeyboardKey.arrowLeft) {
      _setActive(math.max(0, cur - 1));
    } else if (key == LogicalKeyboardKey.arrowRight) {
      _setActive(math.min(last, cur + 1));
    } else if (key == LogicalKeyboardKey.home) {
      _setActive(0);
    } else if (key == LogicalKeyboardKey.end) {
      _setActive(last);
    } else if (key == LogicalKeyboardKey.escape) {
      _setActive(null);
    } else {
      return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    if (widget.points.isEmpty) return const SizedBox.shrink();
    return LayoutBuilder(
      builder: (context, c) {
        final g = _TrendGeometry(
          width: c.maxWidth,
          points: widget.points,
          scaler: MediaQuery.textScalerOf(context),
        );
        final active = _active;
        return Semantics(
          container: true,
          label: widget.semanticLabel,
          child: Focus(
            focusNode: _focus,
            onKeyEvent: _onKey,
            // Keyboard focus shows the same readout as hover.
            onFocusChange: (focused) => _setActive(
              focused ? (_active ?? widget.points.length - 1) : null,
            ),
            child: MouseRegion(
              onHover: (e) => _setActive(g.nearestIndex(e.localPosition.dx)),
              onExit: (_) {
                if (!_focus.hasFocus) _setActive(null);
              },
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTapDown: (d) =>
                    _setActive(g.nearestIndex(d.localPosition.dx)),
                onHorizontalDragUpdate: (d) =>
                    _setActive(g.nearestIndex(d.localPosition.dx)),
                child: SizedBox(
                  height: g.height,
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      Positioned.fill(
                        child: CustomPaint(
                          painter: _TrendPainter(g, active, context.adapt),
                        ),
                      ),
                      if (g.maxCount == 0)
                        Positioned(
                          left: g.plot.left,
                          right: c.maxWidth - g.plot.right,
                          top: g.plot.top,
                          height: g.plot.height,
                          child: Center(
                            child: Text(
                              'No ${widget.unitPlural} in these weeks',
                              textAlign: TextAlign.center,
                              style: WsText.small(context.adapt(WsColors.n400)),
                            ),
                          ),
                        ),
                      if (active != null) _tooltip(g, active, c.maxWidth),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _tooltip(_TrendGeometry g, int i, double width) {
    final p = g.pointAt(i);
    final week = widget.points[i];
    const gap = 12.0;
    // Sit beside the crosshair, on whichever side has more room.
    final onRight = p.dx < width / 2;
    return Positioned(
      top: g.plot.top,
      left: onRight ? p.dx + gap : null,
      right: onRight ? null : width - p.dx + gap,
      child: IgnorePointer(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: math.max(120.0, width / 2 - gap * 2),
          ),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: context.adapt(Colors.white),
              borderRadius: BorderRadius.circular(8),
              border: Border.fromBorderSide(BorderSide(color: context.adapt(WsColors.n200))),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x14000000),
                  blurRadius: 12,
                  offset: Offset(0, 4),
                ),
              ],
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Value leads, label follows.
                  Text(
                    wsPlural(week.count, widget.unit, widget.unitPlural),
                    style: WsText.tabular(WsText.rowTitle(context.adapt(WsColors.n900))),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Week of ${wsShortDate(week.weekStart)}',
                    style: WsText.small(context.adapt(WsColors.n500)),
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

/// Plot layout shared by the painter and the pointer/keyboard handling, so a
/// hover always lands on the week that is drawn under it.
class _TrendGeometry {
  _TrendGeometry({
    required this.width,
    required this.points,
    required this.scaler,
  }) {
    maxCount = points.fold<int>(0, (m, p) => math.max(m, p.count));
    ticks = _niceTicks(maxCount);
    maxY = math.max(1, ticks.last).toDouble();

    final tickLabelWidths = [
      for (final t in ticks) _measure(tickLabel(t), axisStyle).width,
    ];
    final axisHeight = _measure('0', axisStyle).height;
    final endSize = _measure(wsCount(points.last.count), endStyle);
    final gutter = tickLabelWidths.fold<double>(0, math.max) + 10;
    // Room on the right for the end label beside the last dot.
    final rightRoom = endSize.width + 14;
    final top = math.max(axisHeight, endSize.height) / 2 + 2;
    plot = Rect.fromLTRB(
      gutter,
      top,
      math.max(gutter + 1, width - rightRoom),
      top + plotHeight,
    );
    xLabelTop = plot.bottom + 8;
    height = xLabelTop + axisHeight + 2;
    xLabels = _pickXLabels();
  }

  static const plotHeight = 140.0;

  final double width;
  final List<WsWeekPoint> points;
  final TextScaler scaler;

  late final int maxCount;
  late final List<int> ticks;
  late final double maxY;
  late final Rect plot;
  late final double xLabelTop;
  late final double height;
  late final List<int> xLabels;

  TextStyle get axisStyle => WsText.tabular(WsText.small(WsColors.n400));
  TextStyle get endStyle => WsText.tabular(WsText.label(WsColors.n900));

  String tickLabel(int v) {
    // In full under 10,000; compact on an axis that reaches it.
    if (ticks.last >= 10000 && v % 1000 == 0) return '${wsCount(v ~/ 1000)}K';
    return wsCount(v);
  }

  String weekLabel(int i) => wsShortDate(points[i].weekStart);

  double yFor(num value) => plot.bottom - plot.height * (value / maxY);

  Offset pointAt(int i) {
    final n = points.length;
    final x = n == 1
        ? plot.center.dx
        : plot.left + plot.width * i / (n - 1);
    return Offset(x, yFor(points[i].count));
  }

  int nearestIndex(double dx) {
    final n = points.length;
    if (n <= 1) return 0;
    final t = (dx - plot.left) / plot.width;
    return (t * (n - 1)).round().clamp(0, n - 1);
  }

  Size _measure(String text, TextStyle style) {
    final tp = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: TextDirection.ltr,
      textScaler: scaler,
      maxLines: 1,
    )..layout();
    final size = tp.size;
    tp.dispose();
    return size;
  }

  /// Evenly spaced week labels that never collide, counted back from the
  /// newest week (the one readers look for). The first and last weeks are
  /// aligned inward; the rest are centered on their week.
  List<int> _pickXLabels() {
    final n = points.length;
    if (n == 1) return const [0];
    final widest = [
      for (var i = 0; i < n; i++) _measure(weekLabel(i), axisStyle).width,
    ].fold<double>(0, math.max);
    final perWeek = plot.width / (n - 1);
    final room = widest * 1.5 + 8;
    var step = 1;
    while (step < n - 1 && perWeek * step < room) {
      step++;
    }
    final picked = <int>[for (var i = n - 1; i >= 0; i -= step) i].reversed
        .toList();
    if (picked.first != 0 && picked.first * perWeek >= room) {
      picked.insert(0, 0);
    }
    return picked;
  }

  static List<int> _niceTicks(int maxValue) {
    if (maxValue <= 0) return const [0];
    // About three intervals on 1 / 2 / 5 steps: 0, 5, 10, 15.
    final raw = maxValue / 3;
    final magnitude = math
        .pow(10, (math.log(raw) / math.ln10).floor())
        .toDouble();
    final residual = raw / magnitude;
    final nice = residual <= 1
        ? 1
        : residual <= 2
        ? 2
        : residual <= 5
        ? 5
        : 10;
    final step = math.max(1, (nice * magnitude).round());
    final top = ((maxValue + step - 1) ~/ step) * step;
    return [for (var v = 0; v <= top; v += step) v];
  }
}

class _TrendPainter extends CustomPainter {
  _TrendPainter(this.g, this.active, this.adapt);

  final _TrendGeometry g;
  final int? active;
  final Color Function(Color) adapt;

  static const _lineBase = WsColors.brand500;
  Color get _line => adapt(_lineBase);

  @override
  void paint(Canvas canvas, Size size) {
    // Recessive solid hairlines; the zero baseline one step stronger.
    final grid = Paint()
      ..color = adapt(WsColors.n100)
      ..strokeWidth = 1;
    final baseline = Paint()
      ..color = adapt(WsColors.n200)
      ..strokeWidth = 1;
    for (var k = 0; k < g.ticks.length; k++) {
      final y = g.yFor(g.ticks[k]).roundToDouble() + 0.5;
      canvas.drawLine(
        Offset(g.plot.left, y),
        Offset(g.plot.right, y),
        k == 0 ? baseline : grid,
      );
      _text(
        canvas,
        g.tickLabel(g.ticks[k]),
        g.axisStyle.copyWith(color: adapt(WsColors.n400)),
        (s) => Offset(g.plot.left - 10 - s.width, y - s.height / 2),
      );
    }

    final pts = [for (var i = 0; i < g.points.length; i++) g.pointAt(i)];
    final line = _monotonePath(pts);
    final area = Path.from(line)
      ..lineTo(pts.last.dx, g.plot.bottom)
      ..lineTo(pts.first.dx, g.plot.bottom)
      ..close();
    canvas.drawPath(area, Paint()..color = _line.withValues(alpha: 0.10));
    canvas.drawPath(
      line,
      Paint()
        ..color = _line
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );

    final a = active;
    if (a != null) {
      final x = pts[a].dx.roundToDouble() + 0.5;
      canvas.drawLine(
        Offset(x, g.plot.top),
        Offset(x, g.plot.bottom),
        Paint()
          ..color = adapt(WsColors.n300)
          ..strokeWidth = 1,
      );
      _dot(canvas, pts[a]);
    }

    // Latest complete week: dot plus its value, beside it in text ink.
    _dot(canvas, pts.last);
    _text(
      canvas,
      wsCount(g.points.last.count),
      g.endStyle.copyWith(color: adapt(WsColors.n900)),
      (s) => Offset(pts.last.dx + 10, pts.last.dy - s.height / 2),
    );

    final last = g.points.length - 1;
    for (final i in g.xLabels) {
      _text(canvas, g.weekLabel(i), g.axisStyle.copyWith(color: adapt(WsColors.n400)), (s) {
        final x = pts[i].dx;
        final left = i == 0
            ? x
            : i == last
            ? x - s.width
            : x - s.width / 2;
        return Offset(left, g.xLabelTop);
      });
    }
  }

  void _dot(Canvas canvas, Offset p) {
    // 2px surface ring keeps the marker legible where it sits on the line.
    canvas.drawCircle(p, 6, Paint()..color = adapt(Colors.white));
    canvas.drawCircle(p, 4, Paint()..color = _line);
  }

  void _text(
    Canvas canvas,
    String text,
    TextStyle style,
    Offset Function(Size size) at,
  ) {
    final tp = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: TextDirection.ltr,
      textScaler: g.scaler,
      maxLines: 1,
    )..layout();
    tp.paint(canvas, at(tp.size));
    tp.dispose();
  }

  @override
  bool shouldRepaint(_TrendPainter old) => true;
}

/// Monotone cubic (Fritsch–Butland) through the points: smooth like a wave,
/// but never above or below the weeks on either side of a segment.
Path _monotonePath(List<Offset> p) {
  final path = Path()..moveTo(p.first.dx, p.first.dy);
  final n = p.length;
  if (n == 1) return path;
  if (n == 2) return path..lineTo(p[1].dx, p[1].dy);
  final dx = [for (var i = 0; i < n - 1; i++) p[i + 1].dx - p[i].dx];
  final slope = [
    for (var i = 0; i < n - 1; i++) (p[i + 1].dy - p[i].dy) / dx[i],
  ];
  final m = List<double>.filled(n, 0);
  m[0] = slope[0];
  m[n - 1] = slope[n - 2];
  for (var i = 1; i < n - 1; i++) {
    if (slope[i - 1] * slope[i] <= 0) {
      m[i] = 0; // a peak or valley stays flat at the data point
    } else {
      final w1 = 2 * dx[i] + dx[i - 1];
      final w2 = dx[i] + 2 * dx[i - 1];
      m[i] = (w1 + w2) / (w1 / slope[i - 1] + w2 / slope[i]);
    }
  }
  for (var i = 0; i < n - 1; i++) {
    final h = dx[i] / 3;
    path.cubicTo(
      p[i].dx + h,
      p[i].dy + m[i] * h,
      p[i + 1].dx - h,
      p[i + 1].dy - m[i + 1] * h,
      p[i + 1].dx,
      p[i + 1].dy,
    );
  }
  return path;
}

/// Every week as text, newest first, starting with the unfinished week.
class _TrendTable extends StatelessWidget {
  const _TrendTable({required this.series, required this.unitPlural});

  final WsWeeklySeries series;
  final String unitPlural;

  @override
  Widget build(BuildContext context) {
    final rows = <(String, int)>[
      ('This week so far', series.thisWeekSoFar),
      for (final w in series.weeks.reversed)
        ('Week of ${wsShortDate(w.weekStart)}', w.count),
    ];
    Widget row(String label, String value, {required bool header}) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: header ? WsText.label(context.adapt(WsColors.n500)) : WsText.body(context.adapt(WsColors.n700)),
            ),
          ),
          const SizedBox(width: 12),
          Text(
            value,
            textAlign: TextAlign.end,
            style: header
                ? WsText.label(context.adapt(WsColors.n500))
                : WsText.tabular(WsText.body(context.adapt(WsColors.n900))),
          ),
        ],
      ),
    );
    final heading =
        unitPlural.isEmpty
            ? unitPlural
            : unitPlural[0].toUpperCase() + unitPlural.substring(1);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        row('Week', heading, header: true),
        for (final (label, count) in rows) ...[
          Divider(height: 1, thickness: 1, color: context.adapt(WsColors.n100)),
          row(label, wsCount(count), header: false),
        ],
      ],
    );
  }
}
