// Catalog breakdown below the Programs table (discipline and scope). The
// Analytics tab does not cover these, so they stay here, quietly.

import 'package:scholaris/shared/theme/scholaris_colors.dart';
import 'package:flutter/material.dart';
import 'package:scholaris/features/provider/presentation/workspace/ws_components.dart';
import 'package:scholaris/features/provider/presentation/workspace/ws_format.dart';
import 'package:scholaris/features/provider/presentation/workspace/ws_tokens.dart';
import 'package:scholaris/features/scholarships/models/scholarship.dart';

class _Bucket {
  _Bucket(this.label);
  final String label;
  int count = 0;
  double value = 0;
}

class ProgramsInsights extends StatelessWidget {
  const ProgramsInsights({super.key, required this.scholarships});
  final List<Scholarship> scholarships;

  @override
  Widget build(BuildContext context) {
    final stem = _Bucket('STEM');
    final health = _Bucket('Health and medicine');
    final general = _Bucket('General and humanities');
    final nationwide = _Bucket('Nationwide');
    final ncr = _Bucket('NCR');
    final regional = _Bucket('Regional');

    for (final s in scholarships) {
      final t = s.title.toLowerCase();
      final d = (t.contains('stem') ||
              t.contains('tech') ||
              t.contains('computer') ||
              t.contains('engineering'))
          ? stem
          : (t.contains('nursing') ||
                  t.contains('medical') ||
                  t.contains('health'))
              ? health
              : general;
      d.count++;
      d.value += s.amount;
      final loc = (s.locationRestriction ?? '').toLowerCase();
      final g = loc.contains('ncr')
          ? ncr
          : loc.isNotEmpty
              ? regional
              : nationwide;
      g.count++;
      g.value += s.amount;
    }

    final total = scholarships.length;
    final discipline = _panel(context, 'By discipline', [stem, health, general], total);
    final scope = _panel(context, 'By scope', [nationwide, ncr, regional], total);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        WsSectionHeader(
          title: 'Catalog breakdown',
          meta: 'Grouped from program titles and location restrictions',
        ),
        LayoutBuilder(
          builder: (context, c) {
            if (c.maxWidth >= 860) {
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: discipline),
                  const SizedBox(width: 20),
                  Expanded(child: scope),
                ],
              );
            }
            return Column(
              children: [discipline, const SizedBox(height: 16), scope],
            );
          },
        ),
      ],
    );
  }

  Widget _panel(BuildContext context, String title, List<_Bucket> buckets, int total) => WsList(
    header: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
      child: Align(
        alignment: Alignment.centerLeft,
        child: Text(title, style: WsText.label(context.adapt(WsColors.n500))),
      ),
    ),
    children: [
      for (final b in buckets)
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 12,
                runSpacing: 2,
                children: [
                  Text(b.label, style: WsText.rowTitle(context.adapt(WsColors.n900))),
                  Text(
                    '${wsPlural(b.count, 'program')} · ${wsPeso(b.value)}',
                    style: WsText.tabular(WsText.small(context.adapt(WsColors.n500))),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              ClipRRect(
                borderRadius: BorderRadius.circular(2),
                child: LinearProgressIndicator(
                  value: total == 0 ? 0 : b.count / total,
                  minHeight: 4,
                  backgroundColor: context.adapt(WsColors.n100),
                  valueColor: AlwaysStoppedAnimation(context.adapt(WsColors.brand500)),
                ),
              ),
            ],
          ),
        ),
    ],
  );
}
