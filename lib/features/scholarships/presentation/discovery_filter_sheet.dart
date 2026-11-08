// lib/features/scholarships/presentation/discovery_filter_sheet.dart
//
// Self-contained bottom sheet for the discovery filters. Reads and writes the
// shared discoveryFilterProvider directly — no local persistent state — so the
// Discover screen stays reactive while the sheet is open.

import 'package:scholaris/shared/theme/app_typography.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../shared/theme/app_motion.dart';
import '../../../shared/theme/app_theme.dart';
import '../../profile/models/student_profile.dart';
import '../providers/discovery_provider.dart';
import '../services/discovery_filters.dart';

/// Human label for an income bracket ('any' → "Any").
String incomeLabel(String? income) {
  switch (income) {
    case 'low':
      return 'Low';
    case 'mid':
      return 'Mid';
    case 'high':
      return 'High';
    default:
      return 'Any';
  }
}

Future<void> showDiscoveryFilterSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    backgroundColor: context.adapt(Colors.white),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (_) => const DiscoveryFilterSheet(),
  );
}

class DiscoveryFilterSheet extends ConsumerStatefulWidget {
  const DiscoveryFilterSheet({super.key});

  @override
  ConsumerState<DiscoveryFilterSheet> createState() =>
      _DiscoveryFilterSheetState();
}

class _DiscoveryFilterSheetState extends ConsumerState<DiscoveryFilterSheet> {
  @override
  Widget build(BuildContext context) {
    final state = ref.watch(discoveryFilterProvider);
    final notifier = ref.read(discoveryFilterProvider.notifier);

    return Material(
      color: context.adapt(Colors.white),
      borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      child: SizedBox(
        height: MediaQuery.of(context).size.height * 0.85,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 6, 12, 10),
              child: Row(
                children: [
                  Text(
                    'Filters',
                    style: AppTypography.style(
                      AppTextRole.sectionTitle,
                      fontSize: 17,
                      color: context.adapt(Color(0xFF161C27)),
                      height: 1.25,
                      letterSpacing: -0.15,
                    ),
                  ),
                  const Spacer(),
                  PressableScale(
                    child: TextButton(
                      onPressed: () {
                        HapticFeedback.lightImpact();
                        notifier.reset();
                      },
                      style: TextButton.styleFrom(
                        foregroundColor: context.adapt(Color(0xFF0F4D2E)),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 6,
                        ),
                      ),
                      child: Text(
                        'Reset',
                        style: AppTypography.style(
                          AppTextRole.button,
                          fontSize: 13,
                          color: context.adapt(Color(0xFF0F4D2E)),
                          height: 1.25,
                          letterSpacing: 0,
                        ),
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Close filters',
                    constraints: const BoxConstraints(
                      minWidth: 44,
                      minHeight: 44,
                    ),
                    padding: const EdgeInsets.all(10),
                    icon: Icon(
                      Icons.close_rounded,
                      size: 20,
                      color: context.adapt(Color(0xFF404942)),
                    ),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
            ),
            Divider(height: 1, color: context.adapt(Color(0xFFE2E8E5))),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
                children: [
                  _sectionTitle('Sort'),
                  const SizedBox(height: 10),
                  SegmentedButton<DiscoverySort>(
                    style: ButtonStyle(
                      backgroundColor: WidgetStateProperty.resolveWith((
                        states,
                      ) {
                        if (states.contains(WidgetState.selected)) {
                          return context.adapt(Color(0xFF0F4D2E));
                        }
                        return context.adapt(Colors.white);
                      }),
                      foregroundColor: WidgetStateProperty.resolveWith((
                        states,
                      ) {
                        if (states.contains(WidgetState.selected)) {
                          return context.adapt(Colors.white);
                        }
                        return context.adapt(Color(0xFF161C27));
                      }),
                      side: WidgetStatePropertyAll(
                        BorderSide(color: context.adapt(Color(0xFFE2E8E5))),
                      ),
                    ),
                    segments: [
                      ButtonSegment(
                        value: DiscoverySort.defaultSort,
                        label: Text(
                          'Default',
                          style: AppTypography.style(
                            AppTextRole.label,
                            fontSize: 13,
                            height: 1.25,
                            letterSpacing: 0,
                          ),
                        ),
                      ),
                      ButtonSegment(
                        value: DiscoverySort.highestAmount,
                        label: Text(
                          'Highest amount',
                          style: AppTypography.style(
                            AppTextRole.label,
                            fontSize: 13,
                            height: 1.25,
                            letterSpacing: 0,
                          ),
                        ),
                      ),
                    ],
                    selected: {state.sort},
                    onSelectionChanged: (selection) {
                      HapticFeedback.selectionClick();
                      notifier.setSort(selection.first);
                    },
                  ),
                  const SizedBox(height: 24),
                  _sectionTitle('Income'),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    children: ['any', 'low', 'mid', 'high'].map((bracket) {
                      final selected = bracket == 'any'
                          ? state.incomeBracket == null
                          : state.incomeBracket == bracket;
                      return PressableScale(
                        child: ChoiceChip(
                          label: Text(
                            incomeLabel(bracket == 'any' ? null : bracket),
                            style: AppTypography.style(
                              AppTextRole.label,
                              fontSize: 12.5,
                              color: selected
                                  ? context.adapt(Colors.white)
                                  : context.adapt(Color(0xFF161C27)),
                              height: 1.25,
                              letterSpacing: 0,
                            ),
                          ),
                          selected: selected,
                          selectedColor: context.adapt(Color(0xFF0F4D2E)),
                          backgroundColor: context.colors.surfaceSubtle,
                          side: BorderSide(
                            color: selected
                                ? context.adapt(Color(0xFF0F4D2E))
                                : context.colors.divider,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(20),
                          ),
                          onSelected: (_) {
                            HapticFeedback.selectionClick();
                            notifier.setIncomeBracket(
                              bracket == 'any' ? null : bracket,
                            );
                          },
                        ),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 24),
                  _sectionTitle('Deadline'),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(
                      'Closing soon',
                      style: AppTypography.style(
                        AppTextRole.label,
                        fontSize: 13,
                        color: context.adapt(Color(0xFF161C27)),
                        height: 1.25,
                        letterSpacing: 0,
                      ),
                    ),
                    subtitle: Text(
                      'Within 14 days of the deadline',
                      style: AppTypography.style(
                        AppTextRole.caption,
                        fontSize: 12,
                        color: context.adapt(Color(0xFF404942)),
                        height: 1.4,
                        letterSpacing: 0,
                      ),
                    ),
                    value: state.closingSoonOnly,
                    activeThumbColor: context.adapt(Color(0xFF0F4D2E)),
                    activeTrackColor: context.adapt(Color(0xFFB3F1C6)),
                    onChanged: (value) {
                      HapticFeedback.selectionClick();
                      notifier.setClosingSoonOnly(value);
                    },
                  ),
                  const SizedBox(height: 24),
                  _sectionTitle('Region'),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: kPhilippineRegions.map((region) {
                      final isSelected = state.regions.contains(region);
                      return PressableScale(
                        child: FilterChip(
                          label: Text(
                            region,
                            style: AppTypography.style(
                              AppTextRole.label,
                              fontSize: 12,
                              color: isSelected
                                  ? context.adapt(Colors.white)
                                  : context.adapt(Color(0xFF161C27)),
                              height: 1.25,
                              letterSpacing: 0,
                            ),
                          ),
                          selected: isSelected,
                          selectedColor: context.adapt(Color(0xFF0F4D2E)),
                          backgroundColor: context.colors.surfaceSubtle,
                          side: BorderSide(
                            color: isSelected
                                ? context.adapt(Color(0xFF0F4D2E))
                                : context.colors.divider,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(20),
                          ),
                          showCheckmark: false,
                          onSelected: (_) {
                            HapticFeedback.selectionClick();
                            notifier.toggleRegion(region);
                          },
                        ),
                      );
                    }).toList(),
                  ),
                ],
              ),
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(
                20,
                10,
                20,
                MediaQuery.paddingOf(context).bottom + 16,
              ),
              child: SizedBox(
                width: double.infinity,
                height: 48,
                child: PressableScale(
                  child: ElevatedButton(
                    onPressed: () {
                      HapticFeedback.lightImpact();
                      Navigator.of(context).pop();
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(
                        0xFF0F4D2E,
                      ), // primary-container
                      foregroundColor: context.adapt(Colors.white),
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: Text(
                      'Done',
                      style: AppTypography.style(
                        AppTextRole.button,
                        fontSize: 14.5,
                        color: context.adapt(Colors.white),
                        height: 1.25,
                        letterSpacing: 0,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _sectionTitle(String title) => Row(
    children: [
      Container(
        width: 3.5,
        height: 13,
        margin: const EdgeInsets.only(right: 7),
        decoration: BoxDecoration(
          color: context.adapt(Color(0xFF0F4D2E)),
          borderRadius: BorderRadius.circular(2),
        ),
      ),
      Text(
        title,
        style: AppTypography.style(
          AppTextRole.sectionTitle,
          fontSize: 13,
          color: context.adapt(Color(0xFF161C27)),
          height: 1.25,
          letterSpacing: 0,
        ),
      ),
    ],
  );
}
